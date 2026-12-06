-- menu_editor_ops_budget_smoke.lua <repoRoot> <flavor> [report|budgets]
--
-- Cost of the 8.0 options editor's everyday operations, pinned with deterministic measures (never wall-clock time) on
-- the flavor's real core and Options graph (tools/tests/menu_core_world.lua). One fresh world per scope:
--   coldOpen     the first editor open of the scope (cold build), the editor panels sized as the editor smokes size them;
--   reopen       another page, then the cached editor again;
--   scopeSwitch  the scope tab away and back (two switches, to the scope listed as "other");
--   partSwitch   a part of the list and back (two switches); partCold is the first select of that part (fresh only);
--   handleClick  one preview handle clicked, then back to the first part (none where the scope has no preview handle);
--   toggle       one visible on/off setting written and restored (two clicks);
--   repaint      an unchanged ui:Paint().
-- Every operation but coldOpen runs in two states: "fresh" (right after the cold open) and "browsed" (after every part
-- of the scope was selected once). Today an unchanged repaint grows with every part browsed on the unit scopes
-- (R0 baseline H1), so the browsed rows carry the cost the editor refactor removes.
-- Units: Lua VM instructions in thousands (100-instruction count hook) and KB allocated with the collector stopped,
-- deferred timers the operation queued included. Each number is the minimum of two runs (coldOpen: two fresh worlds,
-- the other rows: the operation repeated in one world).
-- Budgets are the 2026-12-04 measurement of the 8.0 tree (largest of three runs per flavor) plus 2%, rounded up to
-- 0.1: a ceiling, not a target. The refactor lowers them; "budgets" prints the table to paste after a deliberate
-- re-measure. Instructions repeat exactly between runs; KB repeats within 0.6 KB for one build and carries KB_SLACK.
-- Re-pinned downward only (a number the new measurement exceeded stayed within KB_SLACK) after the unit editor rows and
-- the Opacity palette stopped building hidden pages.
--
-- Plain Lua 5.1. Pass "report" to print every measurement next to its budget.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2], "flavor required (Mainline or Forever)")
local mode = arg[3]
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()

local SCOPES = {
    { name = "all frames", other = "target" },
    { name = "player", other = "target" },
    { name = "target", other = "player" },
    { name = "focus", other = "target" },
    { name = "boss", other = "target" },
    { name = "party", group = true, other = "raid" },
    { name = "raid", group = true, other = "party" },
}
local ROWS = { "coldOpen", "fresh.reopen", "fresh.partCold", "fresh.partSwitch", "fresh.handleClick", "fresh.toggle",
    "fresh.scopeSwitch", "fresh.repaint", "browsed.reopen", "browsed.partSwitch", "browsed.handleClick",
    "browsed.toggle", "browsed.scopeSwitch", "browsed.repaint" }

-- Budgets per flavor and scope: { thousand instructions, KB } per row. Filled by the "budgets" mode.
local BUDGETS = {
    Mainline = {
        ["all frames"] = {
            ["coldOpen"] = { 1813.8, 7657.1 },
            ["fresh.reopen"] = { 146.9, 145.3 },
            ["fresh.partCold"] = { 68.1, 184.7 },
            ["fresh.partSwitch"] = { 58.0, 35.7 },
            ["fresh.toggle"] = { 1118.8, 863.6 },
            ["fresh.scopeSwitch"] = { 716.5, 643.8 },
            ["fresh.repaint"] = { 14.6, 9.3 },
            ["browsed.reopen"] = { 147.5, 145.7 },
            ["browsed.partSwitch"] = { 59.0, 36.5 },
            ["browsed.toggle"] = { 1199.9, 933.4 },
            ["browsed.scopeSwitch"] = { 925.1, 1003.7 },
            ["browsed.repaint"] = { 15.0, 9.6 },
        },
        ["player"] = {
            ["coldOpen"] = { 2876.7, 12866.7 },
            ["fresh.reopen"] = { 32.1, 31.3 },
            ["fresh.partCold"] = { 88.7, 385.8 },
            ["fresh.partSwitch"] = { 37.6, 28.8 },
            ["fresh.handleClick"] = { 27.0, 31.7 },
            ["fresh.toggle"] = { 1309.1, 1025.0 },
            ["fresh.scopeSwitch"] = { 671.6, 550.2 },
            ["fresh.repaint"] = { 5.1, 1.9 },
            ["browsed.reopen"] = { 43.5, 44.0 },
            ["browsed.partSwitch"] = { 60.2, 44.7 },
            ["browsed.handleClick"] = { 38.3, 42.9 },
            ["browsed.toggle"] = { 1337.1, 1039.6 },
            ["browsed.scopeSwitch"] = { 951.2, 930.2 },
            ["browsed.repaint"] = { 16.5, 9.5 },
        },
        ["target"] = {
            ["coldOpen"] = { 2208.9, 9565.0 },
            ["fresh.reopen"] = { 31.9, 31.3 },
            ["fresh.partCold"] = { 46.4, 140.5 },
            ["fresh.partSwitch"] = { 33.8, 22.0 },
            ["fresh.handleClick"] = { 26.7, 31.7 },
            ["fresh.toggle"] = { 1277.5, 983.5 },
            ["fresh.scopeSwitch"] = { 668.6, 549.8 },
            ["fresh.repaint"] = { 4.9, 1.9 },
            ["browsed.reopen"] = { 44.1, 38.0 },
            ["browsed.partSwitch"] = { 58.2, 35.4 },
            ["browsed.handleClick"] = { 38.8, 38.3 },
            ["browsed.toggle"] = { 1283.3, 986.2 },
            ["browsed.scopeSwitch"] = { 950.0, 928.6 },
            ["browsed.repaint"] = { 17.1, 8.5 },
        },
        ["focus"] = {
            ["coldOpen"] = { 2107.9, 9327.1 },
            ["fresh.reopen"] = { 31.9, 31.3 },
            ["fresh.partCold"] = { 44.8, 132.8 },
            ["fresh.partSwitch"] = { 30.9, 22.0 },
            ["fresh.handleClick"] = { 25.2, 31.7 },
            ["fresh.toggle"] = { 1200.6, 914.0 },
            ["fresh.scopeSwitch"] = { 498.6, 470.2 },
            ["fresh.repaint"] = { 4.9, 1.9 },
            ["browsed.reopen"] = { 43.0, 42.1 },
            ["browsed.partSwitch"] = { 53.0, 35.4 },
            ["browsed.handleClick"] = { 36.3, 38.3 },
            ["browsed.toggle"] = { 1204.4, 914.3 },
            ["browsed.scopeSwitch"] = { 774.9, 844.9 },
            ["browsed.repaint"] = { 16.0, 8.5 },
        },
        ["boss"] = {
            ["coldOpen"] = { 2656.2, 10660.9 },
            ["fresh.reopen"] = { 64.5, 39.1 },
            ["fresh.partCold"] = { 45.2, 136.5 },
            ["fresh.partSwitch"] = { 32.2, 23.5 },
            ["fresh.handleClick"] = { 26.0, 32.5 },
            ["fresh.toggle"] = { 3018.8, 2902.2 },
            ["fresh.scopeSwitch"] = { 3780.5, 4115.8 },
            ["fresh.repaint"] = { 5.6, 2.8 },
            ["browsed.reopen"] = { 2785.9, 3124.1 },
            ["browsed.partSwitch"] = { 55.9, 36.8 },
            ["browsed.handleClick"] = { 37.8, 39.1 },
            ["browsed.toggle"] = { 3024.1, 2901.5 },
            ["browsed.scopeSwitch"] = { 4137.2, 4610.4 },
            ["browsed.repaint"] = { 17.3, 9.4 },
        },
        ["party"] = {
            ["coldOpen"] = { 2509.9, 10980.3 },
            ["fresh.reopen"] = { 171.8, 135.3 },
            ["fresh.partCold"] = { 303.7, 1255.7 },
            ["fresh.partSwitch"] = { 27.7, 14.1 },
            ["fresh.handleClick"] = { 15.8, 4.7 },
            ["fresh.toggle"] = { 1181.1, 999.5 },
            ["fresh.scopeSwitch"] = { 766.8, 1030.8 },
            ["fresh.repaint"] = { 6.0, 3.2 },
            ["browsed.reopen"] = { 178.4, 138.2 },
            ["browsed.partSwitch"] = { 32.1, 14.4 },
            ["browsed.handleClick"] = { 17.8, 5.0 },
            ["browsed.toggle"] = { 1183.8, 1010.4 },
            ["browsed.scopeSwitch"] = { 919.3, 1247.1 },
            ["browsed.repaint"] = { 8.2, 3.5 },
        },
        ["raid"] = {
            ["coldOpen"] = { 2487.0, 10972.4 },
            ["fresh.reopen"] = { 172.2, 135.3 },
            ["fresh.partCold"] = { 399.8, 1718.3 },
            ["fresh.partSwitch"] = { 27.1, 14.9 },
            ["fresh.handleClick"] = { 15.5, 4.7 },
            ["fresh.toggle"] = { 1184.9, 995.5 },
            ["fresh.scopeSwitch"] = { 753.2, 1012.8 },
            ["fresh.repaint"] = { 5.9, 3.2 },
            ["browsed.reopen"] = { 179.2, 138.2 },
            ["browsed.partSwitch"] = { 32.4, 15.6 },
            ["browsed.handleClick"] = { 17.8, 5.0 },
            ["browsed.toggle"] = { 1187.4, 1006.5 },
            ["browsed.scopeSwitch"] = { 852.6, 1152.6 },
            ["browsed.repaint"] = { 8.2, 3.5 },
        },
    },
    Forever = {
        ["all frames"] = {
            ["coldOpen"] = { 1810.0, 7552.9 },
            ["fresh.reopen"] = { 149.8, 145.6 },
            ["fresh.partCold"] = { 68.2, 184.8 },
            ["fresh.partSwitch"] = { 58.0, 35.8 },
            ["fresh.toggle"] = { 1129.1, 867.5 },
            ["fresh.scopeSwitch"] = { 724.2, 649.3 },
            ["fresh.repaint"] = { 14.6, 9.3 },
            ["browsed.reopen"] = { 150.4, 149.1 },
            ["browsed.partSwitch"] = { 59.0, 40.3 },
            ["browsed.toggle"] = { 1214.6, 948.0 },
            ["browsed.scopeSwitch"] = { 933.1, 1008.0 },
            ["browsed.repaint"] = { 15.0, 9.7 },
        },
        ["player"] = {
            ["coldOpen"] = { 2854.6, 12748.2 },
            ["fresh.reopen"] = { 33.1, 29.3 },
            ["fresh.partCold"] = { 89.1, 385.6 },
            ["fresh.partSwitch"] = { 37.7, 28.8 },
            ["fresh.handleClick"] = { 27.4, 32.5 },
            ["fresh.toggle"] = { 1291.3, 993.4 },
            ["fresh.scopeSwitch"] = { 659.4, 526.1 },
            ["fresh.repaint"] = { 5.1, 1.9 },
            ["browsed.reopen"] = { 44.5, 41.8 },
            ["browsed.partSwitch"] = { 60.4, 44.6 },
            ["browsed.handleClick"] = { 38.7, 40.0 },
            ["browsed.toggle"] = { 1319.1, 1010.2 },
            ["browsed.scopeSwitch"] = { 937.9, 906.7 },
            ["browsed.repaint"] = { 16.5, 9.5 },
        },
        ["target"] = {
            ["coldOpen"] = { 2248.8, 9670.1 },
            ["fresh.reopen"] = { 32.9, 29.3 },
            ["fresh.partCold"] = { 46.8, 136.6 },
            ["fresh.partSwitch"] = { 34.6, 22.1 },
            ["fresh.handleClick"] = { 27.5, 32.5 },
            ["fresh.toggle"] = { 1293.3, 996.4 },
            ["fresh.scopeSwitch"] = { 656.3, 526.8 },
            ["fresh.repaint"] = { 4.9, 1.9 },
            ["browsed.reopen"] = { 45.2, 40.0 },
            ["browsed.partSwitch"] = { 59.0, 35.4 },
            ["browsed.handleClick"] = { 39.6, 39.1 },
            ["browsed.toggle"] = { 1299.1, 998.1 },
            ["browsed.scopeSwitch"] = { 936.8, 904.4 },
            ["browsed.repaint"] = { 17.1, 8.6 },
        },
        ["focus"] = {
            ["coldOpen"] = { 2147.1, 9427.9 },
            ["fresh.reopen"] = { 33.0, 29.3 },
            ["fresh.partCold"] = { 45.3, 136.6 },
            ["fresh.partSwitch"] = { 31.8, 22.1 },
            ["fresh.handleClick"] = { 26.1, 32.5 },
            ["fresh.toggle"] = { 1216.5, 921.9 },
            ["fresh.scopeSwitch"] = { 505.2, 475.1 },
            ["fresh.repaint"] = { 4.9, 1.9 },
            ["browsed.reopen"] = { 44.0, 36.8 },
            ["browsed.partSwitch"] = { 53.8, 35.4 },
            ["browsed.handleClick"] = { 37.0, 40.1 },
            ["browsed.toggle"] = { 1220.3, 923.7 },
            ["browsed.scopeSwitch"] = { 780.7, 850.9 },
            ["browsed.repaint"] = { 16.0, 8.6 },
        },
        ["boss"] = {
            ["coldOpen"] = { 2695.0, 10749.8 },
            ["fresh.reopen"] = { 65.6, 36.8 },
            ["fresh.partCold"] = { 45.7, 133.1 },
            ["fresh.partSwitch"] = { 33.0, 23.5 },
            ["fresh.handleClick"] = { 26.8, 33.3 },
            ["fresh.toggle"] = { 3069.1, 2925.7 },
            ["fresh.scopeSwitch"] = { 3868.0, 4169.9 },
            ["fresh.repaint"] = { 5.6, 2.8 },
            ["browsed.reopen"] = { 2856.7, 3167.1 },
            ["browsed.partSwitch"] = { 56.8, 36.8 },
            ["browsed.handleClick"] = { 38.5, 39.9 },
            ["browsed.toggle"] = { 3074.3, 2930.3 },
            ["browsed.scopeSwitch"] = { 4227.0, 4672.3 },
            ["browsed.repaint"] = { 17.3, 9.4 },
        },
        ["party"] = {
            ["coldOpen"] = { 2553.6, 11126.8 },
            ["fresh.reopen"] = { 174.4, 132.6 },
            ["fresh.partCold"] = { 305.7, 1258.0 },
            ["fresh.partSwitch"] = { 28.3, 14.2 },
            ["fresh.handleClick"] = { 16.3, 4.8 },
            ["fresh.toggle"] = { 1191.2, 1003.0 },
            ["fresh.scopeSwitch"] = { 769.1, 1031.0 },
            ["fresh.repaint"] = { 6.1, 3.2 },
            ["browsed.reopen"] = { 179.1, 136.3 },
            ["browsed.partSwitch"] = { 32.2, 14.5 },
            ["browsed.handleClick"] = { 18.2, 5.1 },
            ["browsed.toggle"] = { 1193.7, 1013.3 },
            ["browsed.scopeSwitch"] = { 921.8, 1249.0 },
            ["browsed.repaint"] = { 8.3, 3.5 },
        },
        ["raid"] = {
            ["coldOpen"] = { 2530.5, 11119.0 },
            ["fresh.reopen"] = { 174.9, 132.9 },
            ["fresh.partCold"] = { 401.0, 1718.4 },
            ["fresh.partSwitch"] = { 27.3, 14.9 },
            ["fresh.handleClick"] = { 15.7, 4.8 },
            ["fresh.toggle"] = { 1194.8, 998.5 },
            ["fresh.scopeSwitch"] = { 755.7, 1013.1 },
            ["fresh.repaint"] = { 5.9, 3.2 },
            ["browsed.reopen"] = { 179.7, 136.3 },
            ["browsed.partSwitch"] = { 32.2, 15.6 },
            ["browsed.handleClick"] = { 18.1, 5.1 },
            ["browsed.toggle"] = { 1197.1, 1009.4 },
            ["browsed.scopeSwitch"] = { 855.2, 1155.6 },
            ["browsed.repaint"] = { 8.2, 3.5 },
        },
    },
}

-- KB is exact only up to table rehash timing: where a rehash lands depends on object addresses, which shift with any
-- change to the process (even the size of this file). Observed spread between builds of the same code: up to 8 KB on
-- a row, in either flavor. The instruction count is the exact gate; KB catches real allocation growth above the slack.
local KB_SLACK = 10

local ticks = 0
local function Tick() ticks = ticks + 1 end
local function Count(fn)
    -- Two full collects: one can leave the string table and finalizer state of the previous operation behind.
    collectgarbage("collect")
    collectgarbage("collect")
    collectgarbage("stop")
    ticks = 0
    local before = collectgarbage("count")
    debug.sethook(Tick, "", 100)
    local ok, err = pcall(fn)
    debug.sethook()
    local kb = collectgarbage("count") - before
    collectgarbage("restart")
    if not ok then error(err, 0) end
    return ticks / 10, kb
end

local function Boot()
    local mw = MenuWorld.Open(root, flavor, {
        clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true, open = false,
        beforeCore = function(world)
            MenuWorld.InstallNativeUnitInputs(world)
            local env = world.env
            env.GetCurrentKeyBoardFocus = function() return nil end
            env.IsControlKeyDown = function() return false end
            env.IsShiftKeyDown = function() return false end
            env.IsAltKeyDown = function() return false end
            env.GetCursorPosition = function() return 360, 240 end
        end,
    })
    assert(mw:OpenNativePage("home") ~= false, "the menu did not open")
    mw:RunTimers()
    MenuWorld.FireVisibilityScripts(assert(mw.M.frame))
    if mw.M.minimizedBar then MenuWorld.FireVisibilityScripts(mw.M.minimizedBar) end
    return mw
end

local function Click(widget) return MenuWorld.FireScript(widget, "OnClick", "LeftButton") end

-- The fixture computes no anchor sizes; the editor smokes give the panels these.
local function SizeEditor(ui)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui.listScroll:SetSize(220, 470)
    ui:Layout()
end

local function VisibleToggle(ui)
    for _, entry in ipairs(ui.entries or {}) do
        local setting = entry.setting
        local widget = setting and setting.kind == "toggle" and ui.unitEditorWidgets and ui.unitEditorWidgets[setting.key]
        if widget and widget.IsVisible and widget:IsVisible() and widget:GetScript("OnClick")
            and (not widget.IsEnabled or widget:IsEnabled()) and not widget._msuf2EditorTool
            and widget._msuf2CommandAction and widget._msuf2CommandAction.kind == "toggle" then
            return widget
        end
    end
end

local function PlacedHandle(box, group)
    local list = group and box._handleList or box.handles
    for _, handle in ipairs(list or {}) do
        if handle._msufPlaced ~= false and handle.IsShown and handle:IsShown() then return handle end
    end
    return list and list[1]
end

-- One scope in a fresh world. coldOnly stops after the cold open (the second run of that row).
local function Measure(scope, coldOnly)
    local mw = Boot()
    local M = mw.M
    local function Timers() mw:RunTimers() end
    local function Open(name)
        if scope.group then return M.GroupEditor.Open(name) end
        return M.EditorPilot.Open(name)
    end
    local result = {}
    -- One operation: the call and the timers it queued. Op2 repeats it and keeps the minimum of each number.
    local function Op(fn)
        local sync, kb = Count(fn)
        local deferred, kbDeferred = Count(Timers)
        return { sync + deferred, kb + kbDeferred }
    end
    local function Op2(row, fn)
        local a, b = Op(fn), Op(fn)
        result[row] = { math.min(a[1], b[1]), math.min(a[2], b[2]) }
    end

    local ui
    result.coldOpen = Op(function() ui = assert(Open(scope.name), scope.name .. ": the editor did not open"); SizeEditor(ui) end)
    if coldOnly then return result end

    local first = ui.inspectedKey
    local parts = {}
    for _, part in ipairs(ui.parts) do if not part.utility then parts[#parts + 1] = part.key end end
    local function HideList() if ui.auraListEntry and M.AuraLists then M.AuraLists.Hide(ui) end end
    local function Second()
        for _, part in ipairs(ui.parts) do
            if not part.utility and part.key ~= first and part.key ~= "Aura lists" and #(part.settings or {}) > 3 then return part.key end
        end
    end
    local function FindToggle()
        for _, key in ipairs(parts) do
            ui:SelectPart(key)
            Timers()
            local widget = VisibleToggle(ui)
            if widget then return widget end
            HideList()
        end
    end
    local function State(tag)
        local function Row(name) return tag .. "." .. name end
        ui = Open(scope.name)
        ui:SelectPart(first)
        Timers()
        Op2(Row("reopen"), function()
            M.SelectPage("home")
            Timers()
            Open(scope.name)
        end)
        ui = Open(scope.name)
        Timers()
        Op2(Row("repaint"), function() ui:Paint() end)
        local second = Second()
        if second then
            if tag == "fresh" then
                result[Row("partCold")] = Op(function() ui:SelectPart(second) end)
                ui:SelectPart(first)
                Timers()
            end
            Op2(Row("partSwitch"), function() ui:SelectPart(second); Timers(); ui:SelectPart(first) end)
        end
        local box = ui.unitBox or ui.groupBox
        local handle = box and box:IsShown() and PlacedHandle(box, ui.groupBox ~= nil)
        if handle then
            Op2(Row("handleClick"), function()
                if handle:GetScript("OnClick") then Click(handle) else M.PreviewSelectionBar.SelectHandle(box, handle, "click") end
                Timers()
                ui:SelectPart(first)
            end)
        end
        ui:SelectPart(first)
        Timers()
        local toggle = FindToggle()
        if toggle then Op2(Row("toggle"), function() Click(toggle); Timers(); Click(toggle) end) end
        ui:SelectPart(first)
        Timers()
        Op2(Row("scopeSwitch"), function() ui:SetScope(scope.other); Timers(); ui:SetScope(scope.name) end)
    end

    State("fresh")
    ui:SelectPart(first)
    Timers()
    for _, key in ipairs(parts) do
        ui:SelectPart(key)
        Timers()
        HideList()
    end
    State("browsed")
    return result
end

local function Min(a, b)
    return { math.min(a[1], b[1]), math.min(a[2], b[2]) }
end
local function Up(x) return math.max(0, math.ceil(x * 1.02 * 10 - 1e-9)) / 10 end

local failures, lines = {}, {}
local pins = BUDGETS[flavor] or {}
for _, scope in ipairs(SCOPES) do
    local result = Measure(scope)
    result.coldOpen = Min(result.coldOpen, Measure(scope, true).coldOpen)
    local budgets = pins[scope.name] or {}
    if mode == "budgets" then lines[#lines + 1] = string.format("        [%q] = {", scope.name) end
    for _, row in ipairs(ROWS) do
        local value, budget = result[row], budgets[row]
        if mode == "budgets" and value then
            lines[#lines + 1] = string.format("            [%q] = { %.1f, %.1f },", row, Up(value[1]), Up(value[2]))
        elseif mode ~= "budgets" then
            if mode == "report" then
                lines[#lines + 1] = string.format("%-8s %-10s %-20s %9.1fk %9.1f KB   budget %s", flavor, scope.name, row,
                    value and value[1] or 0, value and value[2] or 0,
                    budget and string.format("%9.1fk %9.1f KB", budget[1], budget[2]) or "-")
            end
            if value and not budget then failures[#failures + 1] = scope.name .. " " .. row .. " has no budget"
            elseif budget and not value then failures[#failures + 1] = scope.name .. " " .. row .. " was not measured"
            elseif value and (value[1] > budget[1] or value[2] > budget[2] + KB_SLACK) then
                failures[#failures + 1] = string.format("%s %s: %.1fk %.1f KB over budget %.1fk %.1f KB (+%d KB slack)",
                    scope.name, row, value[1], value[2], budget[1], budget[2], KB_SLACK)
            end
        end
    end
    if mode == "budgets" then lines[#lines + 1] = "        }," end
end
if mode == "report" or mode == "budgets" then print(table.concat(lines, "\n")) end
if #failures > 0 then
    error("menu_editor_ops_budget_smoke: " .. flavor .. " editor operation cost regressed:\n  " .. table.concat(failures, "\n  "), 0)
end
print(string.format("menu_editor_ops_budget_smoke: ok (%s, %d scopes: cold open, reopen, scope and part switch, handle click, toggle and repaint within budget)",
    flavor, #SCOPES))
