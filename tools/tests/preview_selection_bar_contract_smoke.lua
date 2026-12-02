-- The shared preview selection bar (Shell/Menu2/MSUF_Menu2_PreviewSelectionBar.lua)
-- on a surface whose elements cannot all move:
--   * deps.IsMovable(box, handle) false keeps X/Y off (empty, disabled, no write,
--     no nudge) while the name, Reset and Tab keep working;
--   * a bar set by MSUF2SetNamesAnySelection names a shown selection the surface
--     does not place (a whole window), with X/Y and Reset off;
--   * without either the bar behaves as before: the real group preview still
--     reads "No element selected" for its locked handles, the unit preview names
--     and edits its handles.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { page = "uf_player" })
local M, env = mw.M, mw.env
local SB = assert(M.PreviewSelectionBar, "Menu2 has no preview selection bar")
local NONE = "No element selected"
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Settle()
    mw:RunTimers(20000)
    M.Theme.StopAllMenuAnimations()
end
local function Click(widget)
    assert(widget and widget:GetScript("OnClick"), "clickable control missing")(widget, "LeftButton")
    Settle()
end

------------------------------------------------------------------ a surface
local box = env.CreateFrame("Frame", nil, env.UIParent)
local function Handle(key, label)
    local handle = env.CreateFrame("Frame", nil, box)
    handle._key, handle._label = key, label
    return handle
end
local map, ring, window = Handle("map", "Map"), Handle("ring", "Ring"), Handle("window", "Loot window")
local handles = { map, ring, window }
local offsets, writes = { map = { 4, -2 }, ring = { 9, 9 } }, {}
local nudges, resets = 0, 0
local deps = {
    HandleList = function() return handles end,
    IsPlaced = function(handle) return handle ~= window and handle:IsShown() end,
    IsMovable = function(owner, handle)
        assert(owner == box, "IsMovable did not receive the box")
        return handle ~= ring
    end,
    ReadOffsets = function(_, handle) return offsets[handle._key][1], offsets[handle._key][2] end,
    WriteOffsets = function(_, handle, x, y)
        writes[#writes + 1] = handle._key
        offsets[handle._key] = { x, y }
        return true
    end,
    NudgeDelta = function()
        nudges = nudges + 1
        return true
    end,
    ResetOffsets = function()
        resets = resets + 1
        return true
    end,
    SelectHandle = function(_, handle)
        box._selectedHandle = handle
        return true
    end,
}
local bar = assert(SB.Create(box, deps), "the selection bar was not built")
local function Select(handle)
    box._selectedHandle = handle
    SB.Refresh(box)
    Settle()
end
local function Axes(enabled)
    for _, axis in ipairs({ bar.axisX, bar.axisY }) do
        if axis.edit:IsEnabled() ~= enabled or axis.minusButton:IsEnabled() ~= enabled
            or axis.plusButton:IsEnabled() ~= enabled or (axis:GetAlpha() == 1) ~= enabled then
            return false
        end
    end
    return true
end
local function Commit(edit, text)
    edit:SetText(text)
    edit:GetScript("OnEditFocusGained")(edit)
    edit:GetScript("OnEnterPressed")(edit)
    Settle()
end

Select(map)
Check(bar.label:GetText() == "Map" and bar.editX:GetText() == "4" and bar.editY:GetText() == "-2",
    "a movable element lost its name or X/Y")
Check(Axes(true) and bar.resetButton:IsEnabled(), "a movable element's X/Y or Reset are off")

-- An element without offsets: named, Reset and Tab work, X/Y stay off.
Select(ring)
Check(bar.label:GetText() == "Ring", "an element without offsets lost its name")
Check(bar.editX:GetText() == "" and bar.editY:GetText() == "", "an element without offsets shows X/Y values")
Check(Axes(false), "an element without offsets offers X/Y")
Check(bar.resetButton:IsEnabled() and bar.openButton:IsEnabled(), "an element without offsets lost Reset or Open settings")
Commit(bar.editX, "12")
Click(bar.axisY.plusButton)
Check(#writes == 0 and nudges == 0, "X/Y wrote or nudged an element without offsets")
Click(bar.resetButton)
Check(resets == 1, "Reset did not reach an element without offsets")
Check(SB.CycleHandle(box) and box._selectedHandle == map, "Tab skipped past the element without offsets")
Check(SB.CycleHandle(box) and box._selectedHandle == ring, "Tab did not reach the element without offsets")
Settle()
Select(map)
Commit(bar.editX, "7")
Check(#writes == 1 and offsets.map[1] == 7 and bar.editX:GetText() == "7", "X no longer writes a movable element")

-- A selection the surface does not place: unnamed by default.
Select(window)
Check(bar.label:GetText() == NONE, "a default bar named a selection the surface does not place")
Check(Axes(false) and not bar.resetButton:IsEnabled(), "an unplaced selection left X/Y or Reset on")

-- Named on a bar set to name any selection; no position, so no X/Y or Reset.
bar:MSUF2SetNamesAnySelection(true)
Check(bar.label:GetText() == "Loot window", "the bar did not name the selected window")
Check(bar.editX:GetText() == "" and Axes(false) and not bar.resetButton:IsEnabled(),
    "a selection without a position offered X/Y or Reset")
Click(bar.resetButton)
Commit(bar.editY, "3")
Check(resets == 1 and #writes == 1, "a selection without a position was written")
window:Hide()
SB.Refresh(box)
Check(bar.label:GetText() == NONE, "a hidden selection is still named")
window:Show()
Select(map)
Check(bar.label:GetText() == "Map" and bar.editX:GetText() == "7" and Axes(true), "naming any selection changed a movable one")
bar:MSUF2SetNamesAnySelection(false)
Select(window)
Check(bar.label:GetText() == NONE, "the bar kept naming after the option was cleared")

-- Without IsMovable every placed element keeps its X/Y (the previous behaviour).
local plain = env.CreateFrame("Frame", nil, env.UIParent)
local plainDeps = {}
for key, value in pairs(deps) do plainDeps[key] = value end
plainDeps.IsMovable = nil
local plainBar = SB.Create(plain, plainDeps)
plain._selectedHandle = ring
SB.Refresh(plain)
Check(plainBar.label:GetText() == "Ring" and plainBar.editX:GetText() == "9" and plainBar.editX:IsEnabled(),
    "a surface without IsMovable lost X/Y")

------------------------------------------------------------------ host previews
local unit = mw.core.UFPreview.active
local name = unit.handleName
M.ControlSchema.SetUnit("layout", "player", "showName", true, "PREVIEW_SELECTION_BAR_TEST", "toggle")
Settle()
Click(name)
local unitBar = unit._msuf2SelectionBar
Check(unit._selectedHandle == name and unitBar.label:GetText() ~= NONE and unitBar.editX:IsEnabled()
    and unitBar.editX:GetText() ~= "", "the unit preview lost its named, editable selection")

assert(mw:Select("gf_layout") ~= false)
Settle()
M.gfScope = "party"
mw.core.GF.EnsureDB()
local group = M.GroupPreview.CreateNative(env.UIParent, { width = 760, key = "gf_layout" })
group:Show()
group._stage:SetSize(600, 220)
group:Refresh("SETTINGS")
Settle()
local locked
for _, handle in ipairs(group._handleList or {}) do
    if handle._locked and handle:IsShown() then
        locked = handle
        break
    end
end
assert(locked, "the group preview shows no locked handle")
Click(locked)
local groupBar = group._msuf2SelectionBar
Check(group._selectedHandle == locked, "a click did not select the locked group handle")
Check(groupBar.label:GetText() == NONE and not groupBar.editX:IsEnabled() and not groupBar.resetButton:IsEnabled(),
    "the group preview's locked handle changed its selection bar")
group:Hide()
mw.M.HideSlashMenuAndMinibar(mw.win)
print(("PASS preview selection bar %s: %d checks (IsMovable, naming any selection, host previews unchanged)")
    :format(flavor, checks))
