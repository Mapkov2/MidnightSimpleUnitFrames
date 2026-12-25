-- Every group tab holds the buttons and drag rows of the group page, as the page showed them for every group: the four growth choices, the
-- class and role priority rows, the custom anchor's Pick and Clear, and Use MSUF. Each writes the saved key of the group its tab shows and
-- nothing else. The catalog generator once gave each of them one home, the tab whose key sorts first: Mythic raid, a tab only Mainline has.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
-- The classes a client has, as its CLASS_SORT_ORDER names them: the class priority rows are these and no other.
local classes, count = {}, ({ Mainline = 13, Mists = 11 })[client] or 9
for class in ("WARRIOR,PALADIN,HUNTER,ROGUE,PRIEST,SHAMAN,MAGE,WARLOCK,DRUID,DEATHKNIGHT,MONK,DEMONHUNTER,EVOKER"):gmatch("[^,]+") do
    if #classes < count then classes[#classes + 1] = class end
end
local w = World.Open(root, client, {
    beforeCore = function(fixture)
        World.InstallNativeUnitInputs(fixture)
        fixture.env.CLASS_SORT_ORDER = classes
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, core, db = w.M, w.core, w.env.MSUF_DB
local fields = core.ProfileFields
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
assert(M.Open("home") ~= false)
w:RunTimers()
local overlay = core.Require("MSUF_EnsureAnchorPicker", "group tab rows smoke")()
World.FireVisibilityScripts(overlay)
local groups = { "party", "raid" }
if client == "Mainline" then groups[3] = "mythicraid" end
local ui = Rows.Open(w, "raid")

local group, conf
local function Set(field, value)
    conf[field] = value
    core.GF.InvalidateConfCache()
    ui:RefreshSelection()
end
-- The shown row of a control of this tab: it sits in that part and its saved key is this group's.
local function Row(part, tail)
    local home, row = Rows.Find(ui, function(row) return row.control:sub(-#tail) == tail end)
    assert(row, "the " .. group .. " tab has no row " .. tail)
    assert(home.key == part and row.savedKey:find("gf_" .. group .. ".", 1, true) == 1,
        tail .. " on " .. group .. " is in " .. home.key .. " and names " .. row.savedKey)
    assert(ui:Reveal(group, part, row), tail .. " cannot be shown on " .. group)
    local widget = assert(ui.unitEditorWidgets[row.key], tail .. " has no row on " .. group)
    assert(widget:IsVisible() and widget:IsEnabled(), tail .. " is not live on " .. group)
    return widget
end
-- One click or pick writes that field of the shown group and nothing else in the profile, another group's field least of all.
local function Writes(field, tail, act)
    local before, old = fields.CopySnapshot(db), conf[field]
    act()
    w:RunTimers()
    local new = conf[field]
    assert(new ~= old, tail .. " did not write gf_" .. group .. "." .. field)
    conf[field] = old
    assert(fields.Equal(db, before), tail .. " on " .. group .. " wrote more than gf_" .. group .. "." .. field)
    core.GF.InvalidateConfCache()
    return new
end
local function Click(part, tail) return function() World.FireScript(Row(part, tail), "OnClick", "LeftButton") end end
-- A priority row is a position list: the entry moves to the other of the first two slots.
local function Move(tail)
    return function()
        local list = Row("Sorting", tail)
        list._msuf2OnValueChanged(list:GetValue() == 1 and 2 or 1)
    end
end
for _, name in ipairs(groups) do
    group, conf = name, db["gf_" .. name]
    Rows.Open(w, group)
    -- The group is on and sorts by role and class priority, so each of its rows is live.
    conf.enabled, conf.sortMode, conf.sortClassPriority = true, "ROLE", true
    for _, value in ipairs({ "DOWN", "UP", "RIGHT", "LEFT" }) do
        Set("growth", value == "DOWN" and "UP" or "DOWN")
        local tail = "field.growth"
        local segment = Row("Whole group", tail)
        assert(segment._msuf2ControlKind == "segment" and #segment.buttons == 4, group .. ": expected four growth choices")
        local alias = "menu2.gf_layout.group.field.growth.option." .. value:lower()
        assert(M.EditorPilot.RevealResult("gf_layout", { controlId = alias, settingKey = "gf_" .. group .. ".growth" }))
        w:RunTimers()
        assert(ui.scope == group and ui.unitEditorWidgets[alias] == segment and segment:IsVisible(), group .. ": missing growth route " .. alias)
        local function Choose()
            for _, button in ipairs(segment.buttons) do
                if button._msuf2Value == value then
                    assert(button:IsVisible() and button:IsEnabled(), group .. ": hidden growth choice " .. value)
                    return button:Click("LeftButton")
                end
            end
        end
        local history = M.GetHistoryState().undoCount
        assert(Writes("growth", tail, Choose) == value, tail .. " set another direction on " .. group)
        assert(M.GetHistoryState().undoCount == history + 1, group .. ": one direction must be one undo step")
    end
    local listed = {}
    for _, part in ipairs(ui.parts) do
        for _, row in ipairs(part.settings or {}) do
            local class = row.control:match("%.class_priority%.row%.(%a+)$")
            if class then
                assert(part.key == "Sorting", "the class row " .. class .. " is in " .. part.key .. " on " .. group)
                listed[#listed + 1] = class:upper()
            end
        end
    end
    table.sort(listed)
    local owned = { unpack(classes) }
    table.sort(owned)
    assert(table.concat(listed, ",") == table.concat(owned, ","), "the class rows on " .. group .. ": " .. table.concat(listed, ","))
    conf.classOrder = group == "party" and 42 or { "MAGE", "WARRIOR" }
    ui:RefreshSelection()
    for _, class in ipairs(classes) do Row("Sorting", "class_priority.row." .. class:lower()) end
    local order = Writes("classOrder", "class_priority.row.warrior", Move("class_priority.row.warrior"))
    assert(order:match("^[^,]+,WARRIOR,"), "the class priority row wrote " .. order .. " on " .. group)
    for _, role in ipairs({ "tank", "healer", "damager" }) do Row("Sorting", "role_priority.row." .. role) end
    order = Writes("roleOrder", "role_priority.row.tank", Move("role_priority.row.tank"))
    assert(order == "HEALER,TANK,DAMAGER", "the role priority row wrote " .. order .. " on " .. group)
    local pick = Writes("anchorToFrame", "anchor.custom.pick", function()
        World.FireScript(Row("Anchor", "anchor.custom.pick"), "OnClick", "LeftButton")
        assert(overlay:IsShown(), "Pick opened no frame picker on " .. group)
        assert(not M.frame:IsShown() and M.frame._msuf2Minimized and M.minimizedBar:IsShown(), "Pick left the window over the target")
        World.FireScript(overlay, "OnUpdate", 0.04)
        assert(overlay:IsShown() and not M.frame:IsShown(), "hover cancelled the minimized picker")
        overlay._onPick("MSUF_TestAnchorFrame")
        overlay:Hide()
    end)
    assert(M.frame:IsShown() and not M.minimizedBar:IsShown() and ui.scope == group and ui.inspectedKey == "Anchor")
    for _, cancel in ipairs({ "ESCAPE", "RightButton" }) do
        Click("Anchor", "anchor.custom.pick")()
        assert(not M.frame:IsShown() and overlay:IsShown())
        if cancel == "ESCAPE" then World.FireScript(overlay, "OnKeyDown", cancel)
        else World.FireScript(overlay, "OnEvent", "GLOBAL_MOUSE_DOWN", cancel) end
        assert(M.frame:IsShown() and not overlay:IsShown() and not overlay._onPick and not M.minimizedBar:IsShown())
        assert(ui.scope == group and ui.inspectedKey == "Anchor" and not conf.anchorToFrame)
    end
    assert(pick == "MSUF_TestAnchorFrame", "Pick wrote " .. tostring(pick) .. " on " .. group)
    Set("anchorToFrame", "MSUF_TestAnchorFrame")
    assert(Writes("anchorToFrame", "anchor.custom.clear", Click("Anchor", "anchor.custom.clear")) == nil, "Clear kept the anchor of " .. group)
    Set("anchorToFrame", nil)
    -- Use MSUF hands a group Blizzard draws to MSUF: it turns the group on.
    Set("enabled", false)
    assert(Writes("enabled", "scope.use_msuf_now", Click("Whole group", "scope.use_msuf_now")) == true, "Use MSUF left " .. group .. " off")
end
-- WoW Forever has no Salvation, Light or Sanctuary: such a saved choice shows as no choice, a blessing it has keeps its name.
if client == "Forever" then
    conf = M.GroupPage.Conf("party")
    conf.buffCoverageEnabled, conf.buffCoverageBlessingPriorities = true, true
    for _, suffix in ipairs({ "Tank1", "DPS1", "ROGUE" }) do
        local key = "buffCoverageBlessing" .. suffix
        for saved, label in pairs({ [3] = "Blessing of Kings", [4] = "Follow role / any blessing", [6] = "Follow role / any blessing" }) do
            conf[key] = saved
            local shown = Rows.Show(w, "party", "gf_party." .. key)._msuf2Label:GetText()
            assert(shown == M.Tr(label), "the saved blessing " .. saved .. " of " .. suffix .. " shows as " .. tostring(shown))
        end
        conf[key] = nil
    end
    conf.buffCoverageEnabled, conf.buffCoverageBlessingPriorities = nil, nil
end
-- A real unit pick resolves the current focus. Ignore the minibar, keep waiting on an invalid click and preserve undo.
local button, _, unitUI = Rows.Show(w, "target", function(row) return row.control:match("%.anchoring%.custom%.pick$") end)
local function StartPick()
    World.FireScript(button, "OnClick", "LeftButton")
    assert(overlay:IsShown() and not M.frame:IsShown() and M.minimizedBar:IsShown())
end
-- The group field-isolation checks above put settings back outside history. Start from that actual snapshot.
M.ClearHistory()
local before, history = db.target.anchorFrameName, M.GetHistoryState()
local focus, ctrl = M.minimizedBar, true
w.env.GetMouseFoci = function() return { focus } end
w.env.GetMouseFocus = function() return focus end
w.env.IsControlKeyDown = function() return ctrl end
StartPick()
World.FireScript(overlay, "OnEvent", "GLOBAL_MOUSE_DOWN", "LeftButton")
assert(overlay:IsShown() and not M.frame:IsShown(), "picked the minibar")
focus, ctrl = w.env.CreateFrame("Frame", "TestAnchorTarget", w.env.UIParent), false
World.FireScript(overlay, "OnEvent", "GLOBAL_MOUSE_DOWN", "LeftButton")
assert(overlay:IsShown() and not M.frame:IsShown(), "accepted a click without CTRL")
ctrl = true
World.FireScript(overlay, "OnEvent", "GLOBAL_MOUSE_DOWN", "LeftButton")
ctrl = false
w:RunTimers()
assert(M.frame:IsShown() and not overlay:IsShown() and unitUI.scope == "target" and unitUI.inspectedKey == "Anchor")
assert(db.target.anchorFrameName == "TestAnchorTarget", tostring(db.target.anchorFrameName))
local after = M.GetHistoryState()
assert(after.activeSurfaces == history.activeSurfaces and after.undoCount == history.undoCount + 1, "wrong undo scope")
assert(M.Undo() and db.target.anchorFrameName == before)
w:RunTimers()
button = Rows.Show(w, "target", function(row) return row.control:match("%.anchoring%.custom%.pick$") end)
StartPick()
M.minimizedBar.closeButton:Click()
assert(not overlay:IsShown() and not M.frame:IsShown() and not M.minimizedBar:IsShown(), "manual close reopened the menu")
assert(M.Open("home"))
button = Rows.Show(w, "target", function(row) return row.control:match("%.anchoring%.custom%.pick$") end)
StartPick()
World.FireScript(overlay, "OnEvent", "PLAYER_REGEN_DISABLED")
assert(not M.frame:IsShown() and not overlay:IsShown(), "picker restored the window on the combat edge")
w:Fire("PLAYER_REGEN_DISABLED")
assert(not M.minimizedBar:IsShown() and M.GetHistoryState().activeSurfaces == 0)
print("Group tab growth, priority, custom anchor and Use MSUF rows passed (" .. client .. ", " .. #groups .. " tabs, " .. #classes .. " classes)")
