--- Shell/Menu2/MSUF_Menu2_GroupFrameSize.lua
--- Frame width and height of the group editor's Member frame part, edited from the preview selection bar.
--- A commit goes through the size write Edit Mode's group popup calls, as one undo step of the menu's history.
--- The bar takes this table as its frame-size provider.
local _, MSUF = ...
local FILE = "Shell/Menu2/MSUF_Menu2_GroupFrameSize.lua"
local M = MSUF.MSUF2

local PART = "Member frame"
local Size = { label = PART }
M.GroupFrameSize = Size

-- The group editor the bar belongs to (set when it selects a part), and Edit Mode's group size surface (Read, Limits, Write),
-- resolved when first used.
local editor, EditMode
local function Surface()
    EditMode = EditMode or MSUF.Require("MSUF_GF_EM2_GroupSize", FILE)
    return EditMode
end

-- The member count the menu's own sample is drawn for, so the bar edits the size tier the preview shows.
local function Count(scope)
    return MSUF.GF.GetLayoutGroupCount(scope)
end

function Size.Read()
    local scope = M.GroupEditor.CurrentScope()
    if not scope then return end
    local width, height = Surface().Read(scope, Count(scope))
    return tonumber(width), tonumber(height), M.GroupPage.Bool(scope, "enabled", false)
end

function Size.Limits(axis)
    local scope = M.GroupEditor.CurrentScope()
    return Surface().Limits(scope, axis, Count(scope))
end

function Size.Write(_, axis, value)
    local scope = M.GroupEditor.CurrentScope()
    local label = M.Tr(axis == "w" and "Width" or "Height")
    M.CaptureHistory(label, "group:" .. scope .. ":frame_size:" .. label, function()
        return Surface().Write(scope, axis == "w" and value or nil, axis == "h" and value or nil, false, Count(scope))
    end, "gf_" .. scope)
    M.RefreshGFNativePreviews("GROUP_FRAME_SIZE")
    -- The Member frame sliders on screen read the new size.
    if editor then editor:RefreshSelection() end
end

--- The group editor selected the Member frame part, or the part after it: the bar shows W/H on the Member frame part while
--- no element is selected. Answers true for the Member frame, which has no preview element for the editor to select.
function Size.Select(ui, part)
    local SB, box, frame = M.PreviewSelectionBar, ui.groupBox, part.key == PART
    editor = ui
    SB.SetFrameSize(box, frame and Size or nil)
    if not box or not box:IsVisible() or M.IsConfigCombatLocked() then return end
    if not frame then return SB.Refresh(box) end
    box._msuf2SelectionBar.inspectedStatus = nil
    -- Clearing a selected element refreshes the bar; otherwise it refreshes when W/H come.
    if box._selectedHandle then SB.SelectHandle(box, nil) else SB.Refresh(box) end
    return true
end
