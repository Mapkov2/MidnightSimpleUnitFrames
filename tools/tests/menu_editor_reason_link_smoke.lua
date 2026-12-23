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
local function Tag(entries)
    for _, entry in ipairs(entries) do entry.block = tags and entry.setting and tags[entry.setting.label] or nil end
    return entries
end
local Entries = M.UnitEditorSections.Entries
function M.UnitEditorSections.Entries(...) return Tag(Entries(...)) end
-- A unit frame lists a home's entries (UnitEditorHomes), tagged the same way.
local HomeEntries = M.UnitEditorHomes and M.UnitEditorHomes.Entries
if HomeEntries then function M.UnitEditorHomes.Entries(...) return Tag(HomeEntries(...)) end end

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
do
    local why = "This option requires a compatible bar."
    local row = { _msuf2AppliedEnabled = false, _msuf2DisabledReason = why }
    local text, goal = M.UnitEditorRows.NeedsText(ui, {}, row)
    assert(text == why and not goal, "a reason without a switch was hidden")
    row._msuf2DisabledReason = function() return why, "Unknown bar type", "value", "Text" end
    text, goal = M.UnitEditorRows.NeedsText(ui, {}, row)
    assert(text == why and not goal, "a missing link swallowed the reason")
end

-- 1. The reason sits in the row's own label line: right-aligned in the row, no line of its own, the row keeps its height.
local strength, holder = Line("Health strength")
assert(strength and strength:GetParent() == holder, "a greyed row shows no reason")
assert(strength.needs == "Needs Health gradient ›" and strength.caption:GetText() == strength.needs, "unexpected reason: " .. tostring(strength.needs))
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
M.UnitEditorRows.NeedsLine(holder, strength, "Needs " .. ("Health gradient "):rep(8) .. "›", strength.goal, ui, slider)
point, relative, _, x = strength:GetPoint(1)
assert(point == "BOTTOMLEFT" and relative == holder and x == 0 and holder:GetHeight() == height + strength:GetHeight() + 4,
    "a reason too long for the label line took no line of its own: " .. point .. " " .. holder:GetHeight())
assert(strength:GetWidth() <= holder:GetWidth(), "the reason's own line is wider than its row")
M.UnitEditorRows.NeedsLine(holder, strength, "Needs Health gradient ›", strength.goal, ui, slider)
assert(strength:GetPoint(1) == "TOPRIGHT" and holder:GetHeight() == height, "the short reason did not go back beside the label")

local function Step(button, page, editor, scope, part, setting)
    assert(button:IsEnabled(), "history button is disabled for " .. page .. " > " .. part)
    Click(button)
    assert(M.activeKey == page, "expected " .. page .. " > " .. part .. ", got " .. tostring(M.activeKey))
    assert(editor.scope == scope and editor.inspectedKey == part, "expected " .. scope .. " > " .. part
        .. ", got " .. tostring(editor.scope) .. " > " .. tostring(editor.inspectedKey))
    assert(editor.inspectedSetting == setting, "history missed the exact row of " .. scope .. " > " .. part)
end
local back, forward = M.pageHistoryBackButton, M.pageHistoryForwardButton
local start = M.GetPageHistoryState().backCount

-- 2. A click reveals the switch: same scope, same part.
flashed = {}
Click(strength)
local gradient = select(2, Row("Health gradient"))
assert(ui.scope == "player" and ui.inspectedKey == "Health" and ui.inspectedSetting == gradient, "the link missed the switch in its own part")
assert(flashed[#flashed] == ui.unitEditorWidgets[gradient.key] and flashed[#flashed]:IsVisible(), "the switch was not flashed")

assert(M.GetPageHistoryState().backCount == start + 1, "same-part link skipped its source in history")
Step(back, "uf_editor", ui, "player", "Health")
assert(ui.inspectorMode == "all" and Line("Health strength"), "Back lost the link's original list")
Step(forward, "uf_editor", ui, "player", "Health", gradient)
Step(back, "uf_editor", ui, "player", "Health")

-- 3. A switch that exists only in another scope: Cut direction waits for Frame Defaults > Frame shape > Slanted bars.
local defaults = assert(M.EditorPilot.Open("all frames"))
defaults.body:SetSize(1250, 540)
defaults.inspectorPanel:SetSize(380, 470)
defaults:Layout()
assert(M.EditorPilot.Open("player"))
Show("player", "Health")
local cut = assert(Line("Cut direction"), "Cut direction names no switch")
assert(cut.needs == "Needs Slanted bars (All frames) ›", "unexpected reason: " .. tostring(cut.needs))
flashed = {}
Click(cut)
assert(M.activeKey == "frame_defaults" and defaults.scope == "all frames" and defaults.inspectedKey == "Frame shape",
    "the link did not reach Frame Defaults > Frame shape")
assert(defaults.inspectedSetting.control == "menu2.opt.bars.global.slanted.enabled", "the link opened another setting")
assert(flashed[#flashed] == defaults.unitEditorWidgets[defaults.inspectedSetting.key] and flashed[#flashed]:IsVisible(),
    "the switch was not flashed")
local slanted = defaults.inspectedSetting
Step(back, "uf_editor", ui, "player", "Health")
Step(forward, "frame_defaults", defaults, "all frames", "Frame shape", slanted)
Step(back, "uf_editor", ui, "player", "Health")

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

-- A failed reveal can visit an editor before a fallback opens its destination.
-- The intermediate tab must not become an extra step.
local beforeFallback = M.GetPageHistoryState().backCount
M.NavigateMenu(function()
    M.EditorPilot.Open("target", "Power")
    M.SelectPage("opt_colors")
end)
assert(M.GetPageHistoryState().backCount == beforeFallback + 1)
Step(back, "uf_editor", ui, "player", "Health")

-- The same physical editor can occur repeatedly, with another tab and part at each visit.
local function Tab(editor, value)
    for i, item in ipairs(editor.selector.values) do
        if item.value == value then return Click(editor.selector.buttons[i]) end
    end
    error("missing editor tab " .. value)
end
Tab(ui, "target")
assert(ui.scope == "target")
Step(back, "uf_editor", ui, "player", "Health")
assert(M.GoForwardPage() and ui.scope == "target")
assert(M.EditorPilot.Open("target", "Power"))
assert(M.EditorPilot.Open("player", "Buffs"))
assert(M.SelectPage("opt_bars") and M.SelectPage("opt_castbar"))
local group = assert(M.SelectPage("party"))
assert(group.scope == "party" and M.SelectPage("raid") and group.scope == "raid")
assert(M.SelectPage("gf_auras"))
Step(back, "gf_editor", group, "raid", "Whole group")
Step(back, "gf_editor", group, "party", "Whole group")
Step(back, "frame_defaults", defaults, "all frames", "Castbar")
Step(back, "frame_defaults", defaults, "all frames", "Health")
Step(back, "uf_editor", ui, "player", "Buffs")
Step(back, "uf_editor", ui, "target", "Power")
local history = M.GetPageHistoryState()
assert(history.forwardCount == 6 and history.nextPage == "uf_editor")
assert(M.SelectPage("search"))
-- RebuildActivePageForResize clears the active page while selecting the new layout.
M.activeKey = nil
assert(M.SelectPage("search"))
M.SearchBridge.RunSearchInputQuery("", true)
assert(M.activeKey == "uf_editor" and ui.scope == "target" and ui.inspectedKey == "Power")
assert(M.GetPageHistoryState().backCount == history.backCount and M.GetPageHistoryState().forwardCount == 6,
    "clearing search changed the previous or next location")
Step(forward, "uf_editor", ui, "player", "Buffs")
Step(forward, "frame_defaults", defaults, "all frames", "Health")
Step(forward, "frame_defaults", defaults, "all frames", "Castbar")
assert(M.SelectPage("opt_castbar") and M.GetPageHistoryState().forwardCount == 3, "reopening the same part lost Forward")
Step(forward, "gf_editor", group, "party", "Whole group")
Step(forward, "gf_editor", group, "raid", "Whole group")
Step(forward, "gf_editor", group, "raid", "Auras")
Step(back, "gf_editor", group, "raid", "Whole group")
assert(M.EditorPilot.Open("target", "Buffs"))
assert(not forward:IsEnabled() and not M.GoForwardPage(), "a new branch retained the old Forward destination")
assert(M.AuraLists.Open("target", "Buffs", "buff") and ui.auraListEntry)
Step(back, "uf_editor", ui, "target", "Buffs")
assert(not ui.auraListEntry, "Back left the full aura list on top of the editor")
Step(forward, "uf_editor", ui, "target", "Buffs")
assert(ui.auraListEntry and ui.auraListLane == "buff", "Forward missed the full aura list")

Click(ui.auraListTool.back)
assert(not ui.auraListEntry and forward:IsEnabled(), "the list's own Back stranded a second tool visit")
Step(forward, "uf_editor", ui, "target", "Buffs")
assert(ui.auraListEntry, "Forward did not reopen the list after using local Back")

-- Search results may resolve to the editor that launched the search. Skip the transient results page
-- and check both stacks before and after a blocked attempt.
assert(M.SelectPage("search"))
local called, opened = M.SearchBridge.OpenSearchTarget("uf_player", "Player")
assert(called and opened and ui.scope == "player" and M.activeKey == "uf_editor")
local count = M.GetPageHistoryState().backCount
local block = M.BlockCombatAction
M.BlockCombatAction = function() return true end
assert(not M.GoBackPage() and M.GetPageHistoryState().backCount == count and ui.scope == "player")
M.BlockCombatAction = block
Step(back, "uf_editor", ui, "target", "Buffs")
assert(ui.auraListEntry and ui.auraListLane == "buff" and M.GetPageHistoryState().nextPage == "uf_editor")
assert(M.GoForwardPage() and ui.scope == "player")
assert(M.SelectPage("home"))
local selectPage = M.SelectPage
function M.SelectPage(key, ...)
    if key == "uf_editor" then return false end
    return selectPage(key, ...)
end
assert(not M.GoBackPage() and M.activeKey == "home" and M.GetPageHistoryState().previousPage == "uf_editor",
    "failed restore silently consumed a visit")
M.SelectPage = selectPage
assert(M.GoBackPage() and ui.scope == "player" and M.activeKey == "uf_editor")
-- An exception must remain visible to the caller but must not disable later navigation.
local ok = pcall(M.NavigateMenu, function() error("simulated editor failure") end)
assert(not ok)
World.FireScript(M.UnitEditorRows.Guard.frame, "OnUpdate", 0)
assert(M.SelectPage("home") and M.GoBackPage() and M.activeKey == "uf_editor")
for i = 1, 33 do assert(M.SelectPage(i % 2 == 1 and "home" or "uf_player")) end
assert(M.GetPageHistoryState().backCount == 30, "history grew past its session budget")

-- A Dashboard link opens an anchor on the very same page, with its scroll deferred.
-- The first-load wizard has no scaling link, so build the regular Dashboard.
M.BuildFirstLoadDashboardScene = function() return false end
M.InvalidatePage("home")
assert(M.SelectPage("home"))
mw:RunTimers()
local scale = { controlId = "menu2.home.dashboard.scaling.msuf.frames.percent", pageKey = "home", classification = "setting" }
local function ScaleLink()
    local _, shown, focused, exact = M.SearchBridge.OpenSearchTarget("home", "MSUF Frame Scale", nil, nil,
        { state = { dashboardScalingOpen = true } }, scale)
    assert(shown and focused and exact and M.GetPageHistoryState().previousPage == "home")
end
ScaleLink()
assert(M.GoBackPage() and M.activeKey == "home")
mw:RunTimers()
assert(M.scrollFrame:GetVerticalScroll() == 0, "delayed focus moved a restored page")
ScaleLink()
mw:RunTimers()
local focusOffset = M.scrollFrame:GetVerticalScroll()
assert(focusOffset > 0 and M.GoBackPage() and M.activeKey == "home" and M.scrollFrame:GetVerticalScroll() == 0)
assert(M.GoForwardPage() and M.scrollFrame:GetVerticalScroll() == focusOffset)

-- Extra Health Bar dependencies resolve within their own part, rather than to
-- the similarly named Player portrait or All frames controls.
db.bars.playerHPBarEnabled = true
db.bars.playerHPBarShape = "BAR"
db.bars.playerHPBarUsePlayerText = true
db.bars.playerHPBarTextEnabled = true
local hpPart = "Extra health bar"
Show("player", hpPart)
local shapeLine = Line("Orb size")
assert(shapeLine and shapeLine.goal and shapeLine.goal.part == hpPart
    and shapeLine.goal.name == "HP shape", "Orb size points to a different shape control")
Click(shapeLine)
assert(ui.inspectedKey == hpPart and ui.inspectedSetting.key == shapeLine.goal.key,
    "Orb size's Needs link did not open the Extra Health Bar shape control")
Show("player", hpPart)
local textLine = Line("Text size")
assert(textLine and textLine.goal and textLine.goal.part == hpPart
    and textLine.goal.name == "Use Player HP text", "custom text points to another frame's health text switch")
Click(textLine)
assert(ui.inspectedKey == hpPart and ui.inspectedSetting.key == textLine.goal.key,
    "custom text's Needs link did not open the Extra Health Bar text source switch")

print("PASS reason link in the label line, reveal across scopes, none under an override switch or its block head: " .. client)
