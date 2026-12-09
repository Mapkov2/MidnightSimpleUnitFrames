-- The Colors page's Resource mark dropdown and the editor's Resource marks part share one selected mark. The dropdown writes it
-- through ResourceExtrasPage.SelectMark, Add and Remove move it, the selection is clamped to the list, and the page's color
-- control follows the selected rule.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { page = "opt_colors", clientScriptBindings = true })
local M = mw.M
local Extras, Bars = M.ResourceExtrasPage, M.AdvancedPage.Bars
local function Settle()
    for _ = 1, 12 do
        if #mw.world.widgets.timers == 0 then break end
        mw:RunTimers(500)
    end
end
M.ColorsSetPainterCategory("resources")
Settle()
local function Control(suffix)
    for _, widget in ipairs(M.cache.opt_colors.searchWidgets) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.controlId:match(suffix .. "$") then return widget end
    end
    error("Colors page control missing: " .. suffix)
end
local function Rules() return M.EnsureDB().bars.resourceMarks end

M.EnsureDB().bars.resourceMarks = nil
for _ = 1, 3 do Extras.AddMark(Bars) end
local first, second, third = Rules()[1], Rules()[2], Rules()[3]
assert(#Rules() == 3 and first ~= second and second ~= third, "Add did not append three separate rules")
assert(Extras.MarkIndex(Bars) == 3 and Extras.MarkRule(Bars) == third, "Add did not select the new rule")

local select = Control("resource%.extras%.marks%.select")
select._msuf2OnValueChanged(2)
Settle()
assert(Extras.MarkIndex(Bars) == 2 and Extras.MarkRule(Bars) == second, "the Colors page dropdown did not select the rule")
Extras.SelectMark(99)
assert(Extras.MarkIndex(Bars) == 3, "a selection past the list was not clamped to the last rule")
Extras.SelectMark(2)
Extras.RemoveMark(Bars)
assert(#Rules() == 2 and Rules()[1] == first and Rules()[2] == third, "Remove did not drop the selected rule")
assert(Extras.MarkIndex(Bars) == 2 and Extras.MarkRule(Bars) == third, "Remove did not keep the selection on the next rule")
Extras.RemoveMark(Bars)
Extras.RemoveMark(Bars)
assert(#Rules() == 0 and Extras.MarkRule(Bars) == nil and Extras.MarkIndex(Bars) == 1, "an empty list did not clamp the selection to 1")
assert(#mw.world.reported == 0, table.concat(mw.world.reported, "\n"))
print("resource_marks_colors_selection_smoke: passed " .. flavor)
