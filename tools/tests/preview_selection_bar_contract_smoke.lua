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
-- The world answers every unknown global with an opaque stub; the unit frames' global names stay empty so a unit
-- apply finds no frame (the W/H section answers its own through UF.GetFrame).
local mw = MenuWorld.Open(root, flavor, { page = "uf_player", beforeCore = function(world)
    MenuWorld.InstallNativeUnitInputs(world)
    local meta, unitFrames = getmetatable(world.env), { player = true, boss1 = true, boss2 = true, boss3 = true, boss4 = true, boss5 = true }
    local index = meta.__index
    meta.__index = function(t, key)
        if unitFrames[key:match("^MSUF_(.+)$")] then return nil end
        return index(t, key)
    end
end, tocMetadata = true })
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

------------------------------------------------------------------ unit editor: Whole frame
-- The W/H commit writes what Edit Mode's size popup writes. Both run on one fake frame that grows around its center.
local core = mw.core
local EM2 = core.EditModeController
local Bounds = core.PublicGlobals.MSUF_UnitFrameSizeBounds
local ui = assert(M.cache.uf_editor.editorUI, "the unit editor is not open")
local editorBox = assert(ui.unitBox)
local editorBar = editorBox._msuf2SelectionBar
-- W/H are the X/Y axes relabelled while no element is selected: no widget of their own.
local function FrameAxes(b) return b.axisX.title:GetText() == "W" and b.axisY.title:GetText() == "H" end
-- The editors show the frame only: the host's compact presentation, the selection bar back on the bottom edge.
local function ChromeShown(box, fields)
    local shown = {}
    for _, field in ipairs(fields) do
        if box[field] and box[field]:IsShown() then shown[#shown + 1] = field end
    end
    return table.concat(shown, ",")
end
local function FrameOnly(box, fields, what)
    Check(ChromeShown(box, fields) == "", what .. " kept chrome: " .. ChromeShown(box, fields))
    Check(box._msuf2SelectionBar:IsShown() and box._msuf2SelectionBar.openButton == nil and box._msuf2ElementPicker == nil,
        what .. " lost its selection bar or kept Open settings or the element picker")
    Check(box._msuf2LayersButton and box._msuf2LayersButton:IsShown(), what .. " lost its Preview Layers button")
    -- The bar sits on the bottom edge and the canvas ends above it.
    local canvas, bar, onBar = box.canvas or box._stage, box._msuf2SelectionBar, 0
    Check(box._msuf2LayersButton:GetFrameLevel() > canvas:GetFrameLevel(), what .. " hid its Preview Layers button behind the canvas")
    for i = 1, canvas:GetNumPoints() do
        local _, relative = canvas:GetPoint(i)
        if relative == bar then onBar = onBar + 1 end
    end
    Check(onBar == 1 and canvas:GetNumPoints() == 2 and bar:GetNumPoints() == 2 and select(2, bar:GetPoint(1)) == box,
        what .. " canvas is not stacked above the selection bar")
end
FrameOnly(editorBox, { "title", "hint", "zoomBar", "animateCombatButton", "_msuf2PreviewControlsHint", "sidebar" }, "the unit editor")
for _, key in ipairs({ "Health", "Anchor", "Opacity", "Visibility", "Name and texts" }) do
    assert(ui:SelectPart(key) ~= false)
    Settle()
    Check(not FrameAxes(editorBar) and editorBar.axisW == nil, "W/H showed on " .. key)
end

local function FindFrame(name)
    for _, candidate in ipairs(mw.world.widgets.frames) do
        if candidate.frameName == name then return candidate end
    end
end
local function FakeFrame(conf)
    local fake = { w = 0, h = 0 }
    local screen = env.UIParent
    function fake:GetLeft() return screen:GetWidth() / 2 + (conf.offsetX or 0) - self.w / 2 end
    function fake:GetRight() return screen:GetWidth() / 2 + (conf.offsetX or 0) + self.w / 2 end
    function fake:GetTop() return screen:GetHeight() / 2 + (conf.offsetY or 0) + self.h / 2 end
    function fake:GetBottom() return screen:GetHeight() / 2 + (conf.offsetY or 0) - self.h / 2 end
    function fake:GetEffectiveScale() return 1 end
    function fake:GetWidth() return self.w end
    function fake:GetHeight() return self.h end
    function fake:SetSize(w, h) self.w, self.h = w, h end
    function fake:IsShown() return true end
    return fake
end

local moved = false
for _, pair in ipairs({ { "player", "player" }, { "boss", "boss1" } }) do
    local scope, token = pair[1], pair[2]
    if M.SupportsFrameScope(scope) then
        local conf = env.MSUF_DB[scope]
        local fake = FakeFrame(conf)
        assert(ui:SetScope(scope))
        assert(ui:SelectPart("Whole frame") ~= false)
        Settle()
        Check(FrameAxes(editorBar) and editorBar.axisX:IsShown() and editorBar.axisY:IsShown() and editorBar.axisW == nil
            and editorBar.label:GetText() == "Whole frame", scope .. ": Whole frame lost its W/H axes")
        -- UF.GetFrame answers the fake only while a size is typed; the runtime's own frame table never sees it.
        local function Type(edit, text)
            local getFrame = core.UF.GetFrame
            core.UF.GetFrame = function(unit) return (unit == scope or unit == token) and fake or getFrame(unit) end
            edit:SetText(text)
            edit:GetScript("OnEditFocusGained")(edit)
            edit:GetScript("OnEnterPressed")(edit)
            core.UF.GetFrame = getFrame
            Settle()
        end
        local function Reset(x, w, h)
            conf.offsetX, conf.offsetY, conf.width, conf.height = x, -80, w, h
            fake.w, fake.h = w, h
            SB.Refresh(editorBox)
        end
        for _, case in ipairs({ { -300, 200, 40, "w", "300" }, { 300, 200, 40, "w", "260" }, { -300, 200, 40, "h", "60" },
            { 0, 200, 40, "w", "320" }, { -300, 200, 40, "w", "999" }, { 300, 200, 40, "w", "1" },
            { -300, 200, 40, "h", "999" }, { 300, 200, 60, "h", "1" } }) do
            local x, w, h, axis, text = case[1], case[2], case[3], case[4], case[5]
            Reset(x, w, h)
            EM2.UnitPopup.Open(scope, fake)
            local popup = assert(FindFrame("MSUF_EM2_UnitPopup"))
            Type(axis == "w" and popup.wBox or popup.hBox, text)
            EM2.UnitPopup.Close()
            local expectW, expectH, expectX = conf.width, conf.height, conf.offsetX
            Reset(x, w, h)
            Type(axis == "w" and editorBar.editX or editorBar.editY, text)
            Check(conf.width == expectW and conf.height == expectH and conf.offsetX == expectX,
                ("%s %s %s: the bar wrote %s x %s at %s, Edit Mode wrote %s x %s at %s"):format(scope, axis, text,
                    tostring(conf.width), tostring(conf.height), tostring(conf.offsetX), tostring(expectW),
                    tostring(expectH), tostring(expectX)))
            Check(conf.width >= Bounds.minW and conf.width <= Bounds.maxW and conf.height >= Bounds.minH
                and conf.height <= Bounds.maxH, scope .. ": the size left the Edit Mode bounds")
            moved = moved or conf.offsetX ~= x
        end

        Reset(-300, 200, 40)
        M.CheckpointHistory("fixture", "test:frame_size_fixture")
        local steps = #M.historyUndo
        Type(editorBar.editX, "300")
        Check(#M.historyUndo == steps + 1 and conf.width == 300, scope .. ": a W commit is not one undo step")
        Check(M.Undo() and conf.width == 200 and conf.offsetX == -300, scope .. ": one undo did not restore width and offset")
        Settle()
        Reset(-300, 200, 40)
        M.IsConfigCombatLocked("PLAYER_REGEN_DISABLED")
        SB.Refresh(editorBox)
        steps = #M.historyUndo
        Type(editorBar.editX, "300")
        Check(conf.width == 200 and #M.historyUndo == steps and not editorBar.editX:IsEnabled(), scope .. ": W was written in combat")
        M.IsConfigCombatLocked("PLAYER_REGEN_ENABLED")
    end
end
Check(moved, "no W/H case moved the anchored edge, so the comparison with Edit Mode proves nothing")
assert(ui:SetScope("all frames"))
Settle()
Check(not editorBox:IsVisible(), "All frames shows a single frame's preview")
assert(ui:SetScope("player"))
Settle()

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
Check(bar.resetButton:IsEnabled(), "an element without offsets lost Reset")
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

-- Frame size: a provider trades X/Y for W/H while nothing is selected (the unit editor's Whole frame part).
local frame = { label = "Whole frame", w = 200, h = 40, enabled = true, writes = {} }
function frame.Read() return frame.w, frame.h, frame.enabled end
function frame.Limits(axis) return axis == "w" and 40 or 8, axis == "w" and 800 or 200 end
function frame.Write(_, axis, value)
    frame.writes[#frame.writes + 1] = axis .. value
    frame[axis] = value
end
Check(bar.axisW == nil and bar.editW == nil and not FrameAxes(bar), "W/H exist before a surface asks for them")
SB.SetFrameSize(box, frame)
Select(nil)
Check(FrameAxes(bar) and bar.axisX:IsShown() and bar.axisY:IsShown() and bar.axisW == nil and bar.editX.isSize,
    "a frame-size provider did not relabel X/Y as W/H")
Check(bar.label:GetText() == "Whole frame" and bar.editX:GetText() == "200" and bar.editY:GetText() == "40",
    "W/H do not show the provider's label and values")
Commit(bar.editX, "300")
Check(frame.w == 300 and bar.editX:GetText() == "300" and #frame.writes == 1, "W did not write through the provider")
Commit(bar.editY, "999")
Check(frame.h == 200, "H was not clamped to the provider's maximum")
Commit(bar.editY, "1")
Check(frame.h == 8, "H was not clamped to the provider's minimum")
Commit(bar.editX, "300")
Check(#frame.writes == 3, "an unchanged W was written again")
Click(bar.axisX.plusButton)
Check(frame.w == 301 and bar.editX:GetText() == "301", "the W step did not write one more")
frame.enabled = false
SB.Refresh(box)
Check(not bar.editX:IsEnabled() and not bar.axisY.plusButton:IsEnabled(), "a disabled frame left W/H editable")
Commit(bar.editX, "400")
Check(frame.w == 301, "a disabled frame accepted W")
frame.enabled = true
M.IsConfigCombatLocked("PLAYER_REGEN_DISABLED")
SB.Refresh(box)
Commit(bar.editX, "400")
Check(frame.w == 301 and not bar.editX:IsEnabled(), "W was written in combat")
M.IsConfigCombatLocked("PLAYER_REGEN_ENABLED")
SB.Refresh(box)
Select(map)
Check(not FrameAxes(bar) and bar.axisX.title:GetText() == "X" and bar.axisY.title:GetText() == "Y" and not bar.editX.isSize
    and bar.label:GetText() == "Map", "a selected element did not take X/Y back from W/H")
local before = #writes
Commit(bar.editX, "5")
Check(#writes == before + 1, "X did not write an offset again after W/H")
Select(nil)
Check(FrameAxes(bar), "W/H did not return with the selection cleared")
SB.SetFrameSize(box, nil)
Select(nil)
Check(not FrameAxes(bar) and bar.label:GetText() == NONE, "removing the provider left W/H")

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
Check(not plainBar.openButton:IsShown(), "a surface without OpenSettings shows Open settings")

-- The Suite's previews pass OpenSettings and read bar.openButton: the button shows, Reset sits left of it, a click opens the element.
local suite = env.CreateFrame("Frame", nil, env.UIParent)
local suiteDeps, opened = {}, nil
for key, value in pairs(deps) do suiteDeps[key] = value end
suiteDeps.IsMovable = nil
suiteDeps.OpenSettings =function(_, handle, source) opened = source == "selectionbar" and handle end
local suiteBar = SB.Create(suite, suiteDeps)
suite._selectedHandle = ring
SB.Refresh(suite)
local _, resetAnchor = suiteBar.resetButton:GetPoint(1)
Check(suiteBar.openButton:IsShown() and resetAnchor == suiteBar.openButton, "a Suite preview lost Open settings beside Reset")
Click(suiteBar.openButton)
Check(opened == ring, "Open settings did not open the selected element")

------------------------------------------------------------------ host previews
local unit = mw.core.UFPreview.active
local name = unit.handleName
M.ControlSchema.SetUnit("layout", "player", "showName", true, "PREVIEW_SELECTION_BAR_TEST", "toggle")
Settle()
Click(name)
local unitBar = unit._msuf2SelectionBar
Check(unit._selectedHandle == name and unitBar.label:GetText() ~= NONE and unitBar.editX:IsEnabled()
    and unitBar.editX:GetText() ~= "", "the unit preview lost its named, editable selection")

Check(unitBar.openButton == nil and unit._msuf2ElementPicker == nil, "the unit preview kept Open settings or the element picker")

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
Check(groupBar.openButton == nil and group._msuf2ElementPicker == nil, "the group preview kept Open settings or the element picker")
-- The group editor's box, which the page open above never built.
assert(M.Open("party") ~= false)
Settle()
local groupEditor = assert(M.cache.gf_editor.editorUI.groupBox, "the group editor has no preview")
FrameOnly(groupEditor, { "_title", "_hint", "_zoomBar", "_previewAnimationButton", "_previewRoleButton",
    "_msuf2PreviewControlsHint", "_layers" }, "the group editor")
group:Hide()
mw.M.HideSlashMenuAndMinibar(mw.win)
print(("PASS preview selection bar %s: %d checks (IsMovable, naming any selection, frame size, host previews)")
    :format(flavor, checks))
