-- search_unit_switch_smoke.lua <root> <client>
-- A unit frame switch found by search shows its state and turns on and off from the result list, through the
-- unit editor's own write (EditorSpecs.RowAccess); a folded result (several frames) offers no switch.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { page = "home", locale = "enUS" })
local M = mw.M
local api = M.Search._CoreAPI
local function Drain()
    for _ = 1, 2000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search did not finish")
end
api.GetSearchRecords()
Drain()
local field = M.Search.StaticIndex.TargetField
local row
for _, rec in ipairs(api.SearchPages("player castbar icon")) do
    if rec.key == "uf_player" and rec.kind == "toggle" and not rawget(rec, "foldMembers") then row = rec break end
end
assert(row, "no unfolded player switch among the results")
local key = assert(field(row, "settingKey"), "switch row has no saved key")
local parent = mw.env.CreateFrame("Frame", nil, M.frame)
assert(M.Search.PaintSwitch(parent, row, "player castbar icon") > 0, "editor switch offered no on/off: " .. row.label)
local button = parent._msuf2SearchSwitch
local before = button._current
M.searchResults, M.searchResultsQuery = { row }, "player castbar icon"
MenuWorld.FireScript(button, "OnClick")
assert(button._current == not before, "switch did not change " .. key)
MenuWorld.FireScript(button, "OnClick")
assert(button._current == before, "switch did not change back " .. key)
-- A switch flipped from the list is a page write: Undo gives the old value back.
local strip = assert(M.historyControls, "the menu has no undo strip")
MenuWorld.FireScript(button, "OnClick")
assert(button._current == not before and strip.undo:IsEnabled(), "the switch click left no undo step for " .. key)
Drain()
-- The strip's click is M.Undo (the stub world reports Shift down, which would take the Undo all path).
assert(M.Undo(), "Undo refused the switch step")
Drain()
M.Search.PaintSwitch(parent, row, "player castbar icon")
assert(button._current == before, "Undo did not give back " .. key)
for _, rec in ipairs(api.SearchPages("health text")) do
    if rawget(rec, "foldMembers") and rec.kind == "toggle" then
        assert(M.Search.PaintSwitch(parent, rec, "health text") == 0, "folded result offered one frame's switch")
    end
end
-- A folded provider row (Suite: the same switch on several bars) only opens: no switch, no write.
local writes = 0
local function Switch(_, value) if value ~= nil then writes = writes + 1 end return true end
M.RegisterSearchProvider("fold-switch-test", function()
    return { { pageKey = "opt_bars", kind = "toggle", label = "Zorbquix glow", foldKey = "zorbquix", foldName = "Bar 1",
        searchSwitch = Switch }, { pageKey = "opt_bars", kind = "toggle", label = "Zorbquix glow", foldKey = "zorbquix",
        foldName = "Bar 2", hint = "Bar 2", searchSwitch = Switch } }
end)
api.GetSearchRecords()
Drain()
local folded = api.SearchPages("zorbquix glow")[1]
assert(folded and rawget(folded, "foldMembers"), "two provider rows with one fold key did not fold")
assert(M.Search.PaintSwitch(parent, folded, "zorbquix glow") == 0 and writes == 0, "a folded provider row offered a switch")
M.RegisterSearchProvider("fold-switch-test", nil)
print("search_unit_switch_smoke " .. flavor .. ": " .. row.label .. " (" .. key .. ") switched from the result list")
