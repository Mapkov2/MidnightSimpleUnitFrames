-- Every group tab holds the buttons and drag rows of the group page, as the page showed them for every group: the four growth tiles, the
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
        local tail = "field.growth.option." .. value:lower()
        assert(Writes("growth", tail, Click("Whole group", tail)) == value, tail .. " set another direction on " .. group)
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
    ui:RefreshSelection()
    for _, class in ipairs(classes) do Row("Sorting", "class_priority.row." .. class:lower()) end
    local order = Writes("classOrder", "class_priority.row.warrior", Move("class_priority.row.warrior"))
    assert(order:match("^[^,]+,WARRIOR,"), "the class priority row wrote " .. order .. " on " .. group)
    for _, role in ipairs({ "tank", "healer", "damager" }) do Row("Sorting", "role_priority.row." .. role) end
    order = Writes("roleOrder", "role_priority.row.tank", Move("role_priority.row.tank"))
    assert(order == "HEALER,TANK,DAMAGER", "the role priority row wrote " .. order .. " on " .. group)
    local pick = Writes("anchorToFrame", "anchor.custom.pick", function()
        World.FireScript(Row("Anchor", "anchor.custom.pick"), "OnClick", "LeftButton")
        local overlay = core.Require("MSUF_EnsureAnchorPicker", "group tab rows smoke")()
        assert(overlay:IsShown(), "Pick opened no frame picker on " .. group)
        overlay._onPick("MSUF_TestAnchorFrame")
        overlay:Hide()
    end)
    assert(pick == "MSUF_TestAnchorFrame", "Pick wrote " .. tostring(pick) .. " on " .. group)
    Set("anchorToFrame", "MSUF_TestAnchorFrame")
    assert(Writes("anchorToFrame", "anchor.custom.clear", Click("Anchor", "anchor.custom.clear")) == nil, "Clear kept the anchor of " .. group)
    Set("anchorToFrame", nil)
    -- Use MSUF hands a group Blizzard draws to MSUF: it turns the group on.
    Set("enabled", false)
    assert(Writes("enabled", "scope.use_msuf_now", Click("Whole group", "scope.use_msuf_now")) == true, "Use MSUF left " .. group .. " off")
end
print("Group tab growth, priority, custom anchor and Use MSUF rows passed (" .. client .. ", " .. #groups .. " tabs, " .. #classes .. " classes)")
