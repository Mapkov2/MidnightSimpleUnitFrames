local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs

-- Tool rows: a row that is not a saved value but a button that opens a tool (the aura list editor, the preview
-- selection bar). The row and its click come from the spec, so neither builds the unit's hidden 7.0 page: the row
-- is a plain tool button and the click calls spec.open(ui, setting), the same call Pilot.OpenTool made after it
-- had built the page. tools/tests/menu_editor_spec_equiv.lua clicks each and compares the outcome.

-- The whitelist button of a custom container opens that container's list in the aura list tool, with the page button's tip.
for index = 1, 3 do
    local value = "custom" .. index .. "_whitelist"
    Specs.AddRow(("auras.custom-container.custom%d.whitelist.add\031%s"):format(index, value), function()
        return { kind = "tool", open = function(ui, setting) return M.AuraLists.OpenSetting(ui, setting) or false end,
            tip = Specs.Tip("Add buff", "Adds this exact buff to the custom container.", Specs.TipOpts.aura) }
    end)
end

-- The buttons that ended the 7.0 aura pages (UnitEditorAuraRows): a click opens the screen the old button led to.
for _, key in ipairs(M.UnitEditorAuraRows.LinkKeys()) do
    Specs.AddRow(key, function()
        return { kind = "tool", alwaysOn = true, open = function(_, setting) return M.UnitEditorAuraRows.OpenLink(setting) end }
    end)
end

-- The "Editing:" scope bar of the Bars, Colors and Fonts pages is a composite the editor never clones (its own header holds the
-- scope selector): the row is a tool that flashes the editor's tab of the scope being edited. Specs.AddRow(key, Specs.ScopeSelectorTool).
local function FlashScopeTab(ui)
    if not ui.selector then return false end
    for _, button in ipairs(ui.selector.buttons) do
        if button._msuf2Value == ui.scope then return M.EditorPilot.Flash(button) end
    end
    return M.EditorPilot.Flash(ui.selector)
end
function Specs.ScopeSelectorTool() return { kind = "tool", open = FlashScopeTab } end

-- The dispel symbol offsets are edited in the preview: the row selects the symbol's handle and flashes its field.
for _, axis in ipairs({ "x", "y" }) do
    Specs.AddRow("unit.preview.selection.dispel_symbol_offset_" .. axis, function()
        return { kind = "tool", open = function(ui)
            local box = ui.unitBox
            local handle = box and MSUF.UFPreviewSelection.FindHandle(box, "dispelSymbol")
            if not handle then return false end
            M.PreviewSelectionBar.SelectHandle(box, handle)
            local bar = box._msuf2SelectionBar
            return M.EditorPilot.Flash(axis == "x" and bar.editX or bar.editY)
        end }
    end)
end
