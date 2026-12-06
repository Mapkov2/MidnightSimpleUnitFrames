-- menu_editor_unit_rows.lua: open a unit or group editor scope, find a row by saved key and reveal it in the inspector.
-- The 7.0 pages these smokes used to scan (M.cache[page].sections and .searchWidgets) are gone; the editor rows are the controls now.
-- Not a smoke itself.
--   local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
--   local widget, row, ui, part = Rows.Show(mw, "player", "player.nameTextAnchor")
local Rows = {}
local groups = { party = true, raid = true, mythicraid = true, priority = true }

function Rows.Open(mw, scope, part)
    local M = mw.M
    local ui = assert(groups[scope] and M.GroupEditor.Open(scope, part) or not groups[scope] and M.EditorPilot.Open(scope, part),
        "editor did not open " .. scope)
    if ui.body:GetWidth() < 1250 then
        ui.body:SetSize(1250, 540)
        ui.inspectorPanel:SetSize(380, 470)
        ui:Layout()
    end
    mw:RunTimers()
    return ui
end

-- match is a saved key or a function(row, part); returns the part and row of the first hit in the open editor.
function Rows.Find(ui, match)
    for _, part in ipairs(ui.parts) do
        for _, row in ipairs(part.settings) do
            if match == row.savedKey or type(match) == "function" and match(row, part) then return part, row end
        end
    end
end

function Rows.Show(mw, scope, match)
    local ui = Rows.Open(mw, scope)
    local part, row = Rows.Find(ui, match)
    assert(row, "the " .. scope .. " editor has no row " .. tostring(match))
    assert(ui:Reveal(scope, part.key, row), "the " .. scope .. " editor did not reveal " .. tostring(row.savedKey or row.control))
    mw:RunTimers()
    local widget = ui.unitEditorWidgets[row.key]
    assert(widget and widget:IsVisible(), "the inspector shows no control for " .. tostring(row.savedKey or row.control))
    return widget, row, ui, part
end

return Rows
