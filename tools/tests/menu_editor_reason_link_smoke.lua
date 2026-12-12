-- A greyed editor row names the switch it waits for at the right end of its own label line, as a link that reveals that
-- switch (any scope or part of the editor). No reason shows where the muted look says enough: the part's override switch, and
-- the switch that heads the block the row sits in (entry.block, set by the part's block table).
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
        local meta, units = getmetatable(env), { target=true, player=true }
        local index = meta.__index
        meta.__index = function(t, key)
            if units[key:match("^MSUF_(.+)$")] then return nil end
            return index(t, key)
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})

local M, db = mw.M, mw.env.MSUF_DB
local ui = assert(M.EditorPilot.Open("player"))
mw:RunTimers()
ui.body:SetSize(1250, 540)
-- Tall enough that every row of the part is painted at once.
ui.inspectorPanel:SetSize(380, 6000)
ui:Layout()

local flashed = {}
M.Theme.PlayNeonFlash = function(frame) flashed[#flashed + 1] = frame end
-- The test tags the entries itself, so each case is independent of the parts' block tables (menu_editor_blocks_smoke covers those).
local tags
local Entries = M.UnitEditorSections.Entries
function M.UnitEditorSections.Entries(...)
    local entries = Entries(...)
    for _, entry in ipairs(entries) do entry.block = tags and entry.setting and tags[entry.setting.label] or nil end
    return entries
end

local function Show(scope, part)
    assert(ui:SetScope(scope) and ui:SelectPart(part, true, nil, "all"))
    ui:RefreshSelection()
    World.OpenSections(ui)
    mw:RunTimers()
end
local function Row(label)
    for _, entry in ipairs(ui.entries) do
        if entry.setting and entry.setting.label == label then
            return ui.currentRows.widgets[entry.setting.key], entry.setting
        end
    end
    error("no row labelled " .. label .. " in " .. ui.scope .. " > " .. ui.inspectedKey)
end
local function Line(label)
    local holder = Row(label)
    local line = holder.needsLine
    return line and line:IsShown() and line or nil, holder
end
local function Click(link)
    World.FireScript(link, "OnClick", "LeftButton")
    mw:RunTimers()
end

db.player.hlOverride = true
Show("player", "Health")

-- 1. The reason sits in the row's own label line: right-aligned in the row, no line of its own, the row keeps its height.
local strength, holder = Line("Health strength")
assert(strength and strength:GetParent() == holder, "a greyed row shows no reason")
assert(strength.needs == "needs Health gradient ›" and strength.caption:GetText() == strength.needs, "unexpected reason: " .. tostring(strength.needs))
local point, relative, _, x, y = strength:GetPoint(1)
assert(point == "TOPRIGHT" and relative == holder and x == 0 and y > -holder:GetHeight() / 2, "the reason is not at the right end of the label line")
local height = holder:GetHeight()
assert(height == 48, "the reason changed the row height: " .. height)
local switch = ui.unitEditorWidgets[select(2, Row("Health gradient")).key]
World.FireScript(switch, "OnClick", "LeftButton")
mw:RunTimers()
assert(not Line("Health strength") and holder:GetHeight() == height, "an open row still names a switch or changed its height")
World.FireScript(switch, "OnClick", "LeftButton")
mw:RunTimers()
assert(Line("Health strength") and holder:GetHeight() == height, "the reason did not come back with the gate")
-- A reason that does not fit beside the label takes a line of its own under the row's content, from the label's left edge, and
-- the row grows by that line and the gap above it; the short reason puts both back.
local slider = ui.unitEditorWidgets[select(2, Row("Health strength")).key]
M.UnitEditorRows.NeedsLine(holder, strength, "needs " .. ("Health gradient "):rep(8) .. "›", strength.goal, ui, slider)
point, relative, _, x = strength:GetPoint(1)
assert(point == "BOTTOMLEFT" and relative == holder and x == 0 and holder:GetHeight() == height + strength:GetHeight() + 4,
    "a reason too long for the label line took no line of its own: " .. point .. " " .. holder:GetHeight())
assert(strength:GetWidth() <= holder:GetWidth(), "the reason's own line is wider than its row")
M.UnitEditorRows.NeedsLine(holder, strength, "needs Health gradient ›", strength.goal, ui, slider)
assert(strength:GetPoint(1) == "TOPRIGHT" and holder:GetHeight() == height, "the short reason did not go back beside the label")

-- 2. A click reveals the switch: same scope, same part.
flashed = {}
Click(strength)
local gradient = select(2, Row("Health gradient"))
assert(ui.scope == "player" and ui.inspectedKey == "Health" and ui.inspectedSetting == gradient, "the link missed the switch in its own part")
assert(flashed[#flashed] == ui.unitEditorWidgets[gradient.key] and flashed[#flashed]:IsVisible(), "the switch was not flashed")

-- 3. A switch that exists only in another scope: Cut direction waits for Frame Defaults > Frame shape > Slanted bars.
local defaults = assert(M.EditorPilot.Open("all frames"))
defaults.body:SetSize(1250, 540)
defaults.inspectorPanel:SetSize(380, 470)
defaults:Layout()
Show("player", "Health")
local cut = assert(Line("Cut direction"), "Cut direction names no switch")
assert(cut.needs == "needs Slanted bars (Frame Defaults) ›", "unexpected reason: " .. tostring(cut.needs))
flashed = {}
Click(cut)
assert(M.activeKey == "frame_defaults" and defaults.scope == "all frames" and defaults.inspectedKey == "Frame shape",
    "the link did not reach Frame Defaults > Frame shape")
assert(defaults.inspectedSetting.control == "menu2.opt.bars.global.slanted.enabled", "the link opened another setting")
assert(flashed[#flashed] == defaults.unitEditorWidgets[defaults.inspectedSetting.key] and flashed[#flashed]:IsVisible(),
    "the switch was not flashed")
assert(M.EditorPilot.Open("player"))

-- 4. No reason under the part's override switch; the row says it once. Up leads the gradient pad (Down/Left/Right are its stubs).
db.player.hlOverride = false
Show("player", "Health")
assert(Line("Health strength") and Line("Up"), "the actual gradient prerequisite is missing")
db.player.hlOverride = true
Show("player", "Health")
assert(Line("Health strength") and Line("Up"), "the reasons did not return with the override switch")

-- 5. No reason under the head of its own block: the head directly above is the gate.
tags = { ["Health gradient"] = "head", ["Health strength"] = "row", ["Health gloss strength"] = "row" }
Show("player", "Health")
assert(not Line("Health strength"), "a block row repeats its own head")
assert(Line("Health gloss strength"), "a block row hid a reason that names another switch than its head")
assert(Line("Up"), "an untagged row lost its reason")
tags = nil
Show("player", "Health")
assert(Line("Health strength"), "the reason depends on a block field that is absent")

print("PASS reason link in the label line, reveal across scopes, none under an override switch or its block head: " .. client)
