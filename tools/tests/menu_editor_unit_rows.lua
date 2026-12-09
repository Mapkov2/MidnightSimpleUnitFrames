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

-- No title of the inspector is cut. The title of a dropdown, a segment, a text input or a slider sits above its control. One with no
-- width of its own keeps the width its text had before the menu font applied (the test world gives a FontString 100, whatever its
-- text) and the client cuts it, so such a title is sized as W.MoveWidget sized it on the 7.0 pages: as wide as its control, and wide
-- enough for its text. The "-" and "+" label of a slider's step buttons is the same case: centred in a 20 px button it needs its
-- button's width. The test world's 100 would hide a missing width from a >= check, so that width is compared for equality.
-- Returns how many titles and step labels it checked.
local TITLED = { dropdown = true, segment = true, textinput = true, slider = true }
function Rows.AssertTitlesFit(mw, ui, where)
    local checked = 0
    for _, frame in ipairs(mw.world.widgets.frames) do
        local title = TITLED[frame._msuf2ControlKind] and frame._msuf2Title
        local inside, parent = false, frame
        while parent and not inside do
            inside, parent = parent == ui.inspectorChild, parent.parent
        end
        local text = inside and title and title.objectType == "FontString" and title:GetNumPoints() == 1 and title:GetText()
        if text and text ~= "" then
            checked = checked + 1
            local width, textWidth = title:GetWidth() or 0, title:GetStringWidth()
            assert(width >= frame:GetWidth() and width >= textWidth, where .. ": the title \"" .. text .. "\" is cut: its width "
                .. width .. " is not its control's " .. frame:GetWidth() .. " and its text's " .. textWidth)
        end
        for _, button in ipairs(inside and frame._msuf2StepButtons or {}) do
            local label = button._msuf2Label
            checked = checked + 1
            assert(label:GetWidth() == button:GetWidth() and label:GetWidth() >= label:GetStringWidth(), where .. ": the \""
                .. label:GetText() .. "\" step label has width " .. label:GetWidth() .. ", not its button's " .. button:GetWidth())
        end
    end
    return checked
end

return Rows
