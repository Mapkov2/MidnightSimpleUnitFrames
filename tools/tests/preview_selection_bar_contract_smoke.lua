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
-- Every individual text has the exact size binding of its inspector row, even when the slot starts empty.
local function CheckFonts(editor, box, prefix)
    for _, handle in pairs(box.handles or box._handles) do
        local key = handle._key
        local kind, side = key:match("^(%l+)(%u%l+)$")
        if handle._cfgTextKind then
            kind, side = handle._cfgTextKind, handle._cfgTextSlot
            if side then side = side:gsub("^%l", string.upper) end
        end
        if (side == "Left" or side == "Center" or side == "Right") and (kind == "hp" or kind == "power") then
            local row = M.EditorPreview.FontSizeSetting(editor, handle)
            Check(row and row.savedKey == prefix .. "." .. kind .. "Text" .. side .. "FontSize", prefix .. " wrong size binding for " .. key)
        end
    end
end
CheckFonts(ui, editorBox, "player")
-- W/H are the frame's own fields beside X/Y: visible only while the frame is the selection.
local function FrameLive(b)
    return b.axisW:IsShown() and b.axisH:IsShown() and b.editW:IsEnabled() and b.editH:IsEnabled() and b.axisX.title:GetText() == "X"
        and b.axisW.title:GetText() == (b.frameSize.Reset and "Width" or "W") and b.axisH.title:GetText() == (b.frameSize.Reset and "Height" or "H")
        and not b.editX:IsEnabled() and b.editX:GetText() == ""
end
-- X/Y are back in the slot W/H leave free, also after a size bar (Health bar) hid the frame's position hint.
local function FrameIdle(b)
    return not b.axisW:IsShown() and not b.axisH:IsShown() and not b.editW:IsEnabled() and not b.editH:IsEnabled()
        and b.axisX:IsShown() and b.axisY:IsShown()
        and b.editW:GetText() == "" and b.editH:GetText() == ""
end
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
    Check(box._msuf2SmartEditor and not box._msuf2LayersButton, what .. " still uses manual Preview Layers")
    -- The bar sits on the bottom edge and the canvas ends above it.
    local canvas, bar, onBar = box.canvas or box._stage, box._msuf2SelectionBar, 0
    for _, key in ipairs({ "zoomInButton", "zoomOutButton", "zoomFitButton", "zoomOneButton", "zoomHelpButton" }) do
        local tool = box[key] or box["_" .. key]
        Check(tool and tool:IsShown() and tool:GetParent() == box and tool:GetFrameLevel() > canvas:GetFrameLevel(),
            what .. " lost " .. key .. " above its canvas")
    end
    local hint = assert(box._msuf2GroupHint)
    local left, anchor, edge, inset = hint:GetPoint(1)
    local right, tool, side, gap = hint:GetPoint(2)
    Check(hint:IsShown() and hint:GetText() == M.Tr("Shift-click several, then drag")
        and left == "TOPLEFT" and anchor == canvas and edge == "TOPLEFT" and inset == 10
        and right == "TOPRIGHT" and tool == (box.zoomFitButton or box._zoomFitButton) and side == "TOPLEFT" and gap == -10,
        what .. " lost the instruction or its space beside Fit")
    if box._stage then Check(hint:GetParent() == canvas, "group hint moved off its stage") end
    for i = 1, canvas:GetNumPoints() do
        local _, relative = canvas:GetPoint(i)
        if relative == bar then onBar = onBar + 1 end
    end
    Check(onBar == 1 and canvas:GetNumPoints() == 2 and bar:GetNumPoints() == 2 and select(2, bar:GetPoint(1)) == box,
        what .. " canvas is not stacked above the selection bar")
end
FrameOnly(editorBox, { "title", "hint", "zoomBar", "_msuf2PreviewControlsHint", "sidebar" }, "the unit editor")
-- Animate stays in the unit editor's window, beside Snap.
local animate, snap = editorBox.animateCombatButton, editorBox._msuf2SelectionBar.snap
Check(animate:IsShown() and select(2, animate:GetPoint(1)) == snap, "the unit editor lost Animate beside Snap")
-- The bar never jumps: W/H keep their place and the bar its height whatever part is picked.
local barHeight
for _, key in ipairs({ "Health", "Anchor", "Opacity", "Visibility", "Name and texts", "Whole frame", "Health" }) do
    assert(ui:SelectPart(key) ~= false)
    Settle()
    barHeight = barHeight or editorBar:GetHeight()
    Check(editorBar:GetHeight() == barHeight, "the bar changed its height on " .. key)
    -- The frame is the selection whenever no element is.
    local sized = editorBox._selectedHandle == nil
    Check(sized and FrameLive(editorBar) or not sized and FrameIdle(editorBar),
        "W/H do not follow the frame selection on " .. key)
end
-- UX12 E18: a part without a handle of its own (Health draws on a region) is named on the bar, not "No element selected";
-- in the home list the bar names its home.
local named = editorBar.label:GetText()
Check(ui.homeKey == "Health bar" and named == "Size (only " .. M.CopyPlan.Label(ui.scope) .. ")"
    and editorBar.sizeLook and editorBar.resetButton._msuf2Label:GetText() == "Reset size",
    "the Health bar needs the Size caption and Reset size action")
-- Whole frame makes the frame the selection: a selected element does not stay behind it.
local element = SB.PlacedHandles(editorBox)[1]
assert(element and SB.SelectHandle(editorBox, element), "the unit editor preview has no element to select")
Settle()
Check(FrameIdle(editorBar) and editorBar.label:GetText() ~= "Whole frame", "a selected element left W/H live")
assert(ui:SelectPart("Whole frame") ~= false)
Settle()
Check(editorBox._selectedHandle == nil and FrameLive(editorBar) and editorBar.label:GetText() == "Size (only " .. M.CopyPlan.Label(ui.scope) .. ")"
    and ui.homeKey == "Whole frame",
    "Whole frame kept the element selected or did not show Size")

-- Side answers where a free portrait stands and moves it to the other side; the preview strip sizes the selected portrait.
local function CheckPortrait()
    -- The offline world computes no anchor-driven size: rows are built in a body that has one.
    local bodyWidth, bodyHeight = ui.body:GetSize()
    local panelWidth, panelHeight = ui.inspectorPanel:GetSize()
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    assert(ui:SetScope("target"))
    local conf, saved = env.MSUF_DB.target, {}
    local fields = { portraitMode = "LEFT", portraitPlacement = "DETACHED", portraitDetachedPoint = "RIGHT", portraitDetachedTo = "LEFT",
        portraitOffsetX = 275, portraitOffsetY = 4, portraitSizeMode = "UNIFORM", portraitSizeOverride = 40, portraitWidth = 112,
        portraitHeight = 52, width = 132, height = 33 }
    for key, value in pairs(fields) do saved[key], conf[key] = conf[key] == nil and saved or conf[key], value end
    ui:RefreshSelection()
    local function SideRow()
        for _, part in ipairs(ui.parts) do
            for _, row in ipairs(part.settings) do
                if row.control == "menu2.uf_target.unit.portrait.position" then
                    assert(ui:Reveal("target", part.key, row))
                    Settle()
                    return assert(ui.unitEditorWidgets[row.key])
                end
            end
        end
    end
    local side = SideRow()
    assert(side:IsEnabled() and side:GetValue() == "RIGHT", "a free portrait right of its frame reads " .. tostring(side:GetValue()))
    M.CheckpointHistory("fixture", "test:portrait_fixture")
    local steps = #M.historyUndo
    Click(side.buttons[1])
    assert(conf.portraitMode == "LEFT" and conf.portraitDetachedPoint == "LEFT" and conf.portraitDetachedTo == "RIGHT"
        and conf.portraitOffsetX == -275 and conf.portraitOffsetY == 4 and side:GetValue() == "LEFT",
        "Left did not mirror the free portrait")
    assert(#M.historyUndo == steps + 1 and M.Undo(), "the mirrored portrait is not one undo step")
    Settle()
    conf = env.MSUF_DB.target
    assert(conf.portraitDetachedPoint == "RIGHT" and conf.portraitDetachedTo == "LEFT" and conf.portraitOffsetX == 275,
        "undo left the portrait half mirrored")
    conf.portraitDetachedPoint, conf.portraitDetachedTo, conf.portraitOffsetX = "CENTER", "CENTER", 0
    side = SideRow()
    Click(side.buttons[2])
    assert(conf.portraitDetachedPoint == "LEFT" and conf.portraitDetachedTo == "RIGHT" and side:GetValue() == "RIGHT",
        "a centered portrait did not go to the right")
    conf.portraitPlacement = "OVERLAY"
    ui:RefreshSelection()
    side = SideRow()
    assert(not side:IsEnabled(), "a portrait on the bar offers a side")
    conf.portraitPlacement = "DETACHED"

    local box = ui.unitBox
    local bar, handle = box._msuf2SelectionBar, box.handlePortrait
    local function Size(text)
        assert(SB.SelectHandle(box, handle))
        SB.Refresh(box)
        assert(bar.axisSize:IsShown() and bar.editSize:IsEnabled(), "the strip has no Size for the portrait")
        if not text then return bar.editSize:GetText() end
        bar.editSize:GetScript("OnEditFocusGained")(bar.editSize)
        bar.editSize:SetText(text)
        bar.editSize:GetScript("OnEnterPressed")(bar.editSize)
        Settle()
        conf = env.MSUF_DB.target
    end
    assert(Size() == "40", "the strip shows another portrait size")
    steps = #M.historyUndo
    Size("44")
    assert(conf.portraitSizeOverride == 44 and conf.portraitWidth == 112 and #M.historyUndo == steps + 1, "Size missed the uniform size")
    conf.portraitSizeOverride = 0
    assert(Size() == "29", "an automatic portrait does not show the size it has")
    conf.portraitSizeMode = "SEPARATE"
    assert(Size() == "52")
    steps = #M.historyUndo
    Size("26")
    assert(conf.portraitWidth == 56 and conf.portraitHeight == 26 and #M.historyUndo == steps + 1, "Size lost the portrait's proportions")
    Size("256")
    assert(conf.portraitWidth == 256 and conf.portraitHeight == 119, "Size left the width limit or the proportions")
    conf.portraitPlacement, conf.portraitOverlayAlign = "OVERLAY", "FULL"
    SB.Refresh(box)
    assert(not bar.axisSize:IsShown(), "a portrait that fills the bar offers a size")
    conf.portraitOverlayAlign = nil
    for key, value in pairs(saved) do
        if value == saved then conf[key] = nil else conf[key] = value end
    end
    SB.SelectHandle(box, nil)
    ui.body:SetSize(bodyWidth, bodyHeight)
    ui.inspectorPanel:SetSize(panelWidth, panelHeight)
    ui:Layout()
    assert(ui:SetScope("player"))
    Settle()
    checks = checks + 1
end
CheckPortrait()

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
    function fake:GetPoint() return "CENTER", screen, "CENTER", conf.offsetX or 0, conf.offsetY or 0 end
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
        Check(FrameLive(editorBar) and editorBar.label:GetText() == "Size (only " .. M.CopyPlan.Label(scope) .. ")"
            and ui.homeKey == "Whole frame", scope .. ": Whole frame lost its W/H fields")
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
            Type(axis == "w" and editorBar.editW or editorBar.editH, text)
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
        Type(editorBar.editW, "300")
        Check(#M.historyUndo == steps + 1 and conf.width == 300, scope .. ": a W commit is not one undo step")
        Check(M.Undo() and conf.width == 200 and conf.offsetX == -300, scope .. ": one undo did not restore width and offset")
        Settle()
        -- The frame's own X/Y stand beside its size without a second readout.
        Reset(-300, 200, 40)
        local place, barWidth = editorBar.place, editorBar:GetWidth()
        Check(place and not place.x:IsShown() and not place.y:IsShown(), scope .. ": a narrow bar shows the frame's X/Y")
        editorBar:SetWidth(613)
        editorBar:LayoutFields()
        SB.Refresh(editorBox)
        local rows = editorBar:GetHeight()
        Check( place.x:IsShown() and place.y:IsShown() and place.x.edit:GetText() == "-300"
            and place.y.edit:GetText() == "-80", scope .. ": the size bar has no X/Y of the frame")
        local rightmost = 10 + editorBar.axisW:GetWidth() + editorBar.axisH:GetWidth() + place.x:GetWidth() + place.y:GetWidth() + 36
        Check(rightmost <= editorBar:GetWidth(), scope .. ": the frame's X/Y leave the bar")
        -- The longest offset fits with its sign and decimal: a digit is 8.2 wide in the field's font, "-" 5 and "." 4 (measured at
        -- 1080p), beside 5 of insets. Seven letters hold it: a field that cuts it would save the cut value on blur.
        for _, edit in ipairs({ place.x.edit, place.y.edit }) do
            Check(edit:GetWidth() >= 5 + 5 * 8.2 + 5 + 4 and (edit.maxLetters or 0) >= 7, scope .. ": -4095.5 is cut in the frame's X/Y")
        end
        Check(editorBar.editW:GetWidth() == 44 and editorBar.editX:GetWidth() <= 46, scope .. ": another field changed its width")
        -- One decimal is shown; a visit that types nothing keeps the exact value.
        conf.offsetX, conf.offsetY = -269.54321, -1234.5
        SB.Refresh(editorBox)
        Check(place.x.edit:GetText() == "-269.5" and place.y.edit:GetText() == "-1234.5", scope .. ": wrong decimals in the frame's X/Y")
        steps = #M.historyUndo
        Type(place.x.edit, "-269.5")
        Type(place.y.edit, "-1234.5")
        Check(conf.offsetX == -269.54321 and conf.offsetY == -1234.5 and #M.historyUndo == steps, scope .. ": leaving X/Y untouched saved a value")
        -- A bar one unit too narrow leaves X/Y out instead of cutting them.
        local need = 46 + editorBar.axisW:GetWidth() + editorBar.axisH:GetWidth() + place.x:GetWidth() + place.y:GetWidth()
        for _, case in ipairs({ { need - 1, false }, { need, true }, { 613, true } }) do
            editorBar:SetWidth(case[1])
            SB.Refresh(editorBox)
            Check(place.x:IsShown() == case[2] and place.y:IsShown() == case[2], scope .. ": wrong X/Y at bar width " .. case[1])
        end
        Reset(-300, 200, 40)
        SB.Refresh(editorBox)
        steps = #M.historyUndo
        Type(place.x.edit, "-217,5")
        Check(conf.offsetX == -217.5 and conf.offsetY == -80 and conf.width == 200 and #M.historyUndo == steps + 1,
            scope .. ": X did not write one undo step of its own field")
        Type(place.y.edit, "9999")
        Check(conf.offsetY == -80 and place.y.edit:GetText() == "-80" and #M.historyUndo == steps + 1, scope .. ": Y left its limits")
        Click(place.y.plusButton)
        Check(conf.offsetY == -79 and conf.offsetX == -217.5, scope .. ": the Y step missed its field")
        Check(M.Undo() and conf.offsetY == -80 and M.Undo() and conf.offsetX == -300, scope .. ": undo did not restore X/Y")
        Settle()
        Reset(-300, 200, 40)
        Check(not place.text, scope .. ": redundant size and position readout")
        assert(SB.SelectHandle(editorBox, SB.PlacedHandles(editorBox)[1]))
        Settle()
        Check(not place.x:IsShown() and not place.y:IsShown(), scope .. ": the frame's X/Y stay on an element")
        Check(editorBar:GetHeight() == rows, scope .. ": the frame's X/Y changed the bar's rows")
        editorBar:SetWidth(barWidth)
        editorBar:LayoutFields()
        assert(ui:SelectPart("Whole frame") ~= false)
        Settle()
        Reset(-300, 200, 40)
        M.IsConfigCombatLocked("PLAYER_REGEN_DISABLED")
        SB.Refresh(editorBox)
        steps = #M.historyUndo
        Type(editorBar.editW, "300")
        Check(conf.width == 200 and #M.historyUndo == steps and not editorBar.editW:IsEnabled(), scope .. ": W was written in combat")
        M.IsConfigCombatLocked("PLAYER_REGEN_ENABLED")
    end
end
Check(moved, "no W/H case moved the anchored edge, so the comparison with Edit Mode proves nothing")
-- Frame Defaults (the shared scope, a page of its own) shows no single frame's preview. The stub's IsVisible reads only the
-- widget's own flag, so the walk up the parents stands in for it.
assert(mw:Select("frame_defaults") ~= false)
Settle()
local shownChain = editorBox
while shownChain and shownChain:IsShown() do shownChain = shownChain:GetParent() end
Check(shownChain ~= nil, "Frame Defaults shows a single frame's preview")
assert(mw:Select("uf_player") ~= false)
Settle()
assert(ui:SetScope("player"))
Settle()

------------------------------------------------------------------ unit editor: deselect, zoom to the part, sample states
local Preview, ZoomPan = core.UFPreview, core.UFPreviewZoomPan
-- Counts the calls the widgets get to one method while run() executes.
local function CountCalls(widgets, method, run)
    local counts, total, own = {}, 0, {}
    for _, widget in ipairs(widgets) do
        own[widget] = rawget(widget, method)
        local original = widget[method]
        widget[method] = function(self, ...)
            counts[widget], total = (counts[widget] or 0) + 1, total + 1
            return original(self, ...)
        end
    end
    run()
    for _, widget in ipairs(widgets) do widget[method] = own[widget] end
    return total, counts
end
local function Fit()
    ZoomPan.SetZoom(editorBox, nil)
    Settle()
end
local function Pick(part)
    assert(ui:SelectPart(part) ~= false, part)
    Settle()
end
local function Zoomed() return editorBox._manualZoom ~= nil and editorBox._msuf2PartZoom == true end
local function AtFit() return editorBox._manualZoom == nil and editorBox._msuf2PartZoom == nil end

-- The world's canvas is a 100 x 20 stub, where the frame fits at 5 %. An editor's preview is about 640 x 330: the frame fits at
-- 100 % there, and the part zoom used to show nothing at any Fit of 75 % or more.
local canvas = editorBox.canvas
local stubWidth, stubHeight = canvas:GetWidth(), canvas:GetHeight()
local function Canvas(width, height)
    canvas:SetSize(width, height)
    ZoomPan.SetZoom(editorBox, nil)
    Preview.Refresh(editorBox, "SELECTION_BAR_CANVAS")
    Settle()
end
Canvas(640, 330)
Check(editorBox._mockAutoScale == 1, "the frame does not fit the 640 x 330 test canvas at 100 %")
Fit()
-- A deselect repaints the handle that was selected and its layer chip, not the ~49 other handles.
Pick("Portrait")
local portrait = editorBox._selectedHandle
Check(portrait and portrait._key == "portrait" and #editorBox.handles > 40, "Portrait selected no element, or too few handles to show the saving")
local chipCalls
local painted, who = CountCalls(editorBox.handles, "SetAlpha", function()
    chipCalls = CountCalls(editorBox.layerButtons, "Refresh", function()
        Check(SB.SelectHandle(editorBox, nil), "the deselect was refused")
    end)
end)
Check(editorBox._selectedHandle == nil, "the deselect kept the handle")
Check(painted == 1 and who[portrait] == 1, ("the deselect repainted %d handles, not only the one that was selected"):format(painted))
Check(chipCalls <= 1, ("the deselect refreshed %d layer chips, not only the one that changed"):format(chipCalls))

-- A part with an element shows the preview zoomed in, centred on it, whatever Fit is. The view is a transform of what is
-- already drawn: it runs no zoom action and no render, and a render or a drag draws the same view for real.
local renders, zooms, refresh, setZoom = 0, 0, Preview.Refresh, ZoomPan.SetZoom
Preview.Refresh = function(...) renders = renders + 1; return refresh(...) end
ZoomPan.SetZoom = function(...) zooms = zooms + 1; return setZoom(...) end
local function Counted(run)
    renders, zooms = 0, 0
    run()
    return renders, zooms
end
local function Near(left, right) return math.abs(left - right) < 1e-6 end
local mock = editorBox.mock
local function MockView()
    local _, _, _, x, y = mock:GetPoint(1)
    return mock:GetScale(), x, y
end
local function ShownHandle()
    for _, handle in ipairs(editorBox.handles) do
        if handle:IsShown() then return handle end
    end
end
local function Overlay() return editorBox._msuf2Overlay == true end
local function Drawn(part)
    local drawn, actions = Counted(function() Pick(part) end)
    return drawn == 0 and actions == 0, drawn, actions
end

Fit()
local fitScale, fitX, fitY = MockView()
local sample = assert(ShownHandle(), "the unit preview shows no handle")
local sampleScale = sample:GetScale()
local fit = editorBox._mockScale
-- The frame and its handles show at the part's zoom: that zoom over what Fit drew, from Fit again for every part.
local function ShowsAt(what)
    local k = editorBox._manualZoom / fit
    Check(Near((MockView()), fitScale * k) and Near(sample:GetScale(), sampleScale * k),
        what .. " did not scale the frame and its handles to its zoom")
end
local free, drawn, actions = Drawn("Health")
Check(Zoomed() and Overlay(), "a bar part did not zoom the preview at a Fit of 100 %")
Check(free, ("the part zoom drew the preview %d times and ran %d zoom actions"):format(drawn, actions))
ShowsAt("the bar part")
local healthZoom = editorBox._manualZoom
free, drawn, actions = Drawn("Portrait")
Check(Zoomed() and Overlay() and editorBox._selectedHandle == portrait, "a part with an element did not keep the zoom")
Check(free, ("moving the view to the next part drew the preview %d times and ran %d zoom actions"):format(drawn, actions))
ShowsAt("the next part")
Check(editorBox._manualZoom ~= healthZoom, "a small element got the zoom of a wide bar: every part has its own zoom")
-- A part without an element keeps the view: only Whole frame, Esc and another scope end it.
free = Drawn("Visibility")
Check(Zoomed() and Overlay() and free, "a part without an element changed the view")
free = Drawn("Health")
Check(Zoomed() and Overlay() and free, "Health did not keep the zoom")
-- Whole frame hands the frame and the handles back as the last render drew them, without drawing.
free, drawn, actions = Drawn("Whole frame")
local backScale, backX, backY = MockView()
Check(AtFit() and not Overlay() and free, "Whole frame left the preview zoomed or drew it")
Check(Near(backScale, fitScale) and backX == fitX and backY == fitY and Near(sample:GetScale(), sampleScale),
    "Whole frame did not put the frame and its handles back")

-- A stand-in element: its size in its own units, at its own effective scale.
local function Target(x, y, scale, width, height)
    return { _msufPlaced = true, IsShown = function() return true end, GetCenter = function() return x, y end,
        GetEffectiveScale = function() return scale end, GetWidth = function() return width end, GetHeight = function() return height end }
end
local viewX, viewY = canvas:GetCenter()
local ratio = 3 / canvas:GetEffectiveScale()
Fit()
local _, startX, startY = MockView()
-- The zoom the numbers promise: the larger side takes 55 % of the canvas, but at least 1.5 times Fit and at most the zoom bar's end.
local function Wanted(width, height)
    local side = math.max(width * ratio / canvas:GetWidth(), height * ratio / canvas:GetHeight())
    return ZoomPan.Clamp(math.max(fit * 1.5, fit * 0.55 / side))
end
-- A text, timer or icon shares the bar's view, even on a detached bar.
-- Moving the mouse from one of those controls to another should not hide its neighbours.
do
    local old = editorBox.handleCastbar
    local scale = canvas:GetEffectiveScale()
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local bx, by = viewX + w * .12, viewY - h * .1
    editorBox.handleCastbar = Target(bx, by, scale, w * .48, 30)
    for _, key in ipairs({ "handleCastbarText", "handleCastbarTime", "handleCastbarIcon", "handleCastbarTarget" }) do
        local saved = editorBox[key]
        local offset = key == "handleCastbarIcon" and -.46 or key == "handleCastbarTime" and .21 or -.21
        local x = bx + offset * w
        local item = Target(x * 2, by * 2, scale / 2, .08 * w, 24)
        editorBox[key] = item
        local before = renders
        Check(M.EditorPreview.Focus(editorBox, item) == item, key .. ": part selection moved to its bar")
        Check(Zoomed() and Overlay() and editorBox._msuf2OverlayData.target == item, key .. ": missing close-up")
        local k = editorBox._manualZoom / fit
        local dx = editorBox._zoomPanX + k * (bx - viewX - startX)
        Check(math.abs(dx) + k * .24 * w <= w / 2, key .. ": the close-up clips one end of the bar")
        Check(math.abs(dx + k * offset * w) + k * .02 * w <= w / 2, key .. ": selected detail fell outside the canvas")
        M.EditorPreview.Fit(editorBox)
        Check(before == renders, key .. ": extra render for a cast detail")
        editorBox[key] = saved
    end
    editorBox.handleCastbar = old
end
local narrow, wide = Wanted(60, 30), Wanted(500, 30)
Check(narrow > wide and wide == ZoomPan.Clamp(fit * 1.5), "the stand-in elements do not tell the zoom of a small and of a wide element apart")
M.EditorPreview.Focus(editorBox, Target(300, 200, 3, 60, 30))
Check(editorBox._manualZoom == narrow, ("a 60 x 30 element zoomed to %s, not to %s"):format(tostring(editorBox._manualZoom), tostring(narrow)))
local centredX = math.floor(narrow / fit * (startX - (300 * ratio - viewX)) + 0.5)
local centredY = math.floor(narrow / fit * (startY - (200 * ratio - viewY)) + 0.5)
Check(editorBox._zoomPanX == centredX and editorBox._zoomPanY == centredY,
    ("the zoom did not centre the element: pan %s, %s"):format(tostring(editorBox._zoomPanX), tostring(editorBox._zoomPanY)))
-- The next element has its own zoom, and is centred from Fit again: the stub's centre does not follow the view. No render for it.
renders = 0
M.EditorPreview.Focus(editorBox, Target(300, 200, 3, 500, 30))
Check(renders == 0 and Zoomed() and Overlay(), ("a second part at the part zoom drew the preview %d times"):format(renders))
Check(editorBox._manualZoom == wide, ("a 500 x 30 element zoomed to %s, not to %s"):format(tostring(editorBox._manualZoom), tostring(wide)))
Check(editorBox._zoomPanX == math.floor(wide / fit * (startX - (300 * ratio - viewX)) + 0.5)
    and editorBox._zoomPanY == math.floor(wide / fit * (startY - (200 * ratio - viewY)) + 0.5),
    ("the second element was not centred at its own zoom: %s, %s"):format(tostring(editorBox._zoomPanX), tostring(editorBox._zoomPanY)))

-- A render draws the view the zoom state names, from the layout it drew before.
local panX, panY = editorBox._zoomPanX, editorBox._zoomPanY
Preview.Refresh(editorBox, "SELECTION_BAR_ZOOM_TEST")
Settle()
Check(not Overlay() and Zoomed() and editorBox._mockScale == editorBox._manualZoom and editorBox._zoomPanX == panX
    and editorBox._zoomPanY == panY,
    "a render did not draw the part zoom for real")
-- That render drew the view of the part's element, so the part picked again keeps it: no render, not a Fit render first.
Fit()
Pick("Health")
Preview.Refresh(editorBox, "SELECTION_BAR_ZOOM_TEST")
Settle()
local healthLook = editorBox._manualZoom
drawn = Counted(function() Pick("Health") end)
Check(Zoomed() and not Overlay() and editorBox._manualZoom == healthLook and drawn == 0,
    ("a part picked again after a render drew the preview %d times"):format(drawn))
-- A handle drag, a canvas drag and a pan call need the real layout: they render it first.
local cursor, control = rawget(env, "GetCursorPosition"), rawget(env, "IsControlKeyDown")
env.GetCursorPosition, env.IsControlKeyDown = function() return 360, 240 end, function() return false end
Fit()
Pick("Health")
local grab = assert(ShownHandle(), "the zoomed preview shows no handle")
drawn = Counted(function() grab:GetScript("OnMouseDown")(grab, "LeftButton") end)
grab:GetScript("OnDragStop")(grab, "LeftButton")
Check(drawn == 1 and not Overlay() and Zoomed(), ("a handle press at the part zoom drew the preview %d times"):format(drawn))
Fit()
Pick("Health")
drawn = Counted(function() ZoomPan.Start(editorBox.canvas, editorBox, "RightButton") end)
ZoomPan.Stop(editorBox.canvas)
Check(drawn == 1 and not Overlay() and Zoomed(), ("a canvas drag at the part zoom drew the preview %d times"):format(drawn))
Fit()
Pick("Health")
drawn = Counted(function() ZoomPan.SetPan(editorBox, 12, 7) end)
Check(drawn == 1 and not Overlay() and editorBox._zoomPanX == 12 and editorBox._zoomPanY == 7, "a pan call at the part zoom did not draw the real view")
env.GetCursorPosition, env.IsControlKeyDown = cursor, control
-- Esc on the canvas and a new scope end the part zoom.
Fit()
Pick("Health")
editorBox:GetScript("OnKeyDown")(editorBox, "ESCAPE")
Check(AtFit() and not Overlay(), "Esc on the canvas left the preview zoomed")
-- The part is still selected after Esc: picking it from the list zooms onto it again.
Pick("Portrait")
editorBox:GetScript("OnKeyDown")(editorBox, "ESCAPE")
Check(AtFit(), "Esc on the canvas left a handle part zoomed")
Pick("Portrait")
Check(Zoomed() and Overlay(), "a selected part picked again from the list did not zoom")
Pick("Health")
local switched = Counted(function() assert(ui:SetScope("target")); Settle() end)
Check(AtFit() and not Overlay() and editorBox._mockScale == editorBox._mockAutoScale, "another scope kept or drew the part zoom of the last one")
assert(ui:SetScope("player"))
Settle()
-- The scope's own render takes the zoom back, and the part select that follows draws none: it costs what a scope switch costs at Fit.
Fit()
local plain = Counted(function() assert(ui:SetScope("target")); Settle() end)
Check(switched == plain, ("a scope switch at the part zoom drew the preview %d times, one at Fit %d"):format(switched, plain))
assert(ui:SetScope("player"))
Settle()
-- A zoom the player set is theirs: a part switch and Esc leave it alone, and a zoom action takes the part zoom over.
ZoomPan.SetZoom(editorBox, 2)
Settle()
Pick("Portrait")
editorBox:GetScript("OnKeyDown")(editorBox, "ESCAPE")
Check(editorBox._manualZoom == 2 and not editorBox._msuf2PartZoom and not Overlay(), "a part switch or Esc replaced the zoom the player chose")
Fit()
Pick("Health")
local partZoom = editorBox._manualZoom
ZoomPan.Step(editorBox, 1)
Settle()
local stepped = editorBox._manualZoom
Check(stepped > partZoom and not editorBox._msuf2PartZoom and not Overlay(), "a zoom step did not take the part zoom over")
Pick("Portrait")
Check(editorBox._manualZoom == stepped, "a part switch took back a zoom the player stepped")
Fit()
-- The position fields use frame units. Only an edit that would take the selection out of the automatic view should end it.
do
    Pick("HP Text")
    local h = assert(editorBox._selectedHandle)
    Check(h._fields.text, "HP Text did not select a text handle")
    local x, y = Preview.ReadSelectionCoordinates(editorBox, h)
    local function Move(px, py)
        assert(Preview.WriteSelectionCoordinates(editorBox, h, px, py, "PREVIEW_EXACT_OFFSET"))
        Settle()
    end
    local icons = editorBox.mock.icons
    local old, label = icons.statusGhostText, mock:CreateFontString()
    icons.statusGhostText = label
    label:SetAlpha(0.8)
    label:SetSize(48, 16)
    label.GetEffectiveScale = function() return h:GetEffectiveScale() end
    label.GetCenter = function() return h:GetCenter() end
    label:Show()
    SB.SelectHandle(editorBox, h)
    Check(label:GetAlpha() < 0.25 and label:IsShown(), "a status sample covers selected text")
    SB.Deselect(editorBox)
    Check(label:GetAlpha() == 0.8, "leaving text lost the status sample opacity")
    SB.SelectHandle(editorBox, h)
    label:SetAlpha(0.05)
    SB.Deselect(editorBox)
    Check(label:GetAlpha() == 0.05, "deselect undid the status renderer's new opacity")
    label:SetAlpha(0.8)
    label.GetCenter = function() return 5000, 5000 end
    SB.SelectHandle(editorBox, h)
    Check(label:GetAlpha() == 0.8, "a distant status sample dimmed")
    icons.statusGhostText = old
    local body = mock._body
    local lanes, pool = body._msufGFFrameAuraPreviewHosts, body._msufGFFrameAuraPreviews
    local host, icon = env.CreateFrame("Frame", nil, body), env.CreateFrame("Frame", nil, body)
    body._msufGFFrameAuraPreviewHosts, body._msufGFFrameAuraPreviews = { defensivePortrait = host }, { icon }
    icon:SetPoint("CENTER", host)
    icon:SetSize(48, 48)
    icon:CreateTexture():SetAllPoints(icon)
    icon:SetAlpha(0.8)
    icon.GetCenter = function() return h:GetCenter() end
    icon.GetEffectiveScale = label.GetEffectiveScale
    icon:Show()
    SB.SelectHandle(editorBox, h)
    Check(icon:GetAlpha() < 0.25, "defensive aura sample covers the selected value")
    SB.Deselect(editorBox)
    Check(icon:GetAlpha() == 0.8, "deselect lost the aura sample opacity")
    icon:Hide()
    host:Hide()
    body._msufGFFrameAuraPreviewHosts, body._msufGFFrameAuraPreviews = lanes, pool
    SB.SelectHandle(editorBox, h)
    Move(x + 1, y)
    Check(Zoomed(), "a small X edit dropped the part zoom")
    Move(x + 300, y)
    Check(AtFit(), "a large X edit left the selection outside the automatic zoom")
    Move(x, y)
    Pick("HP Text")
    Move(x, y - 180)
    Check(AtFit(), "a large Y edit left the selection outside the automatic zoom")
    Pick("HP Text")
    assert(ZoomPan.SetPan(editorBox, 12, 7))
    Move(x + 300, y)
    Check(Zoomed(), "a position edit reset a hand-panned preview")
    ZoomPan.SetZoom(editorBox, 2)
    Settle()
    Move(x + 300, y)
    Move(x, y)
    Check(editorBox._manualZoom == 2, "an exact edit reset the player's zoom")
    Fit()
end
-- In combat a part change leaves the view as it is, and Esc still ends the part zoom.
Pick("Health")
M.IsConfigCombatLocked("PLAYER_REGEN_DISABLED")
ui:SelectPart("Visibility")
Settle()
Check(Zoomed() and Overlay(), "a part change in combat took the part zoom back")
-- The keyboard propagation of the box is combat-restricted: Esc in combat must not call it, and out of combat it takes the key.
local propagated, nativePropagate = {}, editorBox.SetPropagateKeyboardInput
editorBox.SetPropagateKeyboardInput = function(_, value) propagated[#propagated + 1] = value end
local nativeLockdown = env.InCombatLockdown
env.InCombatLockdown = function() return true end
editorBox:GetScript("OnKeyDown")(editorBox, "ESCAPE")
env.InCombatLockdown = nativeLockdown
Check(AtFit() and not Overlay(), "Esc did not end the part zoom in combat")
Check(#propagated == 0, "Esc in combat called SetPropagateKeyboardInput")
ui:SelectPart("Health")
Settle()
Check(AtFit(), "a part change in combat zoomed the preview")
M.IsConfigCombatLocked("PLAYER_REGEN_ENABLED")
Pick("Health")
Check(Zoomed(), "Health did not zoom after the combat")
editorBox:GetScript("OnKeyDown")(editorBox, "ESCAPE")
Check(AtFit() and #propagated == 1 and propagated[1] == false, "Esc out of combat did not take the key")
editorBox.SetPropagateKeyboardInput = nativePropagate
Fit()

-- Every part with an element zooms until the element is clearly readable, at any size a preview takes: its larger side fills 55 % of
-- the canvas, but at least 1.5 times Fit and at most the zoom bar's end.
do
    local a3, data = core.MSUF_Auras3, env.MSUF_DB
    local own = data.auras3.perUnit.player
    local was = { data.auras3.showPlayer, own.overrideLayout, own.layoutShared.showBuffs }
    data.auras3.showPlayer, own.overrideLayout, own.layoutShared.showBuffs = true, true, true
    a3.BumpRuntimeConfig()
    local function Side(target)
        local ratio = target:GetEffectiveScale() / canvas:GetEffectiveScale()
        return math.max(target:GetWidth() * ratio / canvas:GetWidth(), target:GetHeight() * ratio / canvas:GetHeight())
    end
    local cases = { { "Health", "the health bar", function() return editorBox.mock._body.hpBar end },
        { "Power", "the power bar", function() return editorBox.mock._body.powerBar end },
        { "HP Text", "a text part", function() return editorBox._selectedHandle end },
        { "Buffs", "an aura part", function() return editorBox._selectedHandle end },
        { "Portrait", "an icon part", function() return editorBox._selectedHandle end } }
    for _, size in ipairs({ { 320, 200 }, { 640, 330 }, { 1100, 600 } }) do
        Canvas(size[1], size[2])
        local fitScale = editorBox._mockScale
        for _, case in ipairs(cases) do
            Fit()
            Pick("Whole frame")
            local what = ("%s at %d x %d"):format(case[2], size[1], size[2])
            local drawn = Counted(function() Pick(case[1]) end)
            local target = case[3]()
            if case[1] == "Buffs" then
                Check(target and AtFit() and not Overlay(), what .. " must keep the frame at Fit")
                Check(drawn == 1 and Side(editorBox.mock._body) <= 1, what .. " redrew repeatedly or cropped the frame")
                Check(editorBar.auraSizeShown and editorBar.axisSize:IsShown(), what .. " lost the size stepper")
            else
                Check(target and Zoomed(), what .. " did not zoom")
                -- The aura part's samples draw the preview once, before the zoom (they are what the part changes), which then is the
                -- transform of that render; every other zoom draws nothing.
                Check(Overlay() and drawn == 0, ("%s drew the preview %d times"):format(what, drawn))
                local zoom, share = editorBox._manualZoom, Side(target)
                Check(zoom >= fitScale * 1.5 - 0.006 and zoom <= ZoomPan.MAX, ("%s zoomed to %s from a Fit of %s"):format(what, zoom, fitScale))
                Check(share >= 0.53 or zoom >= ZoomPan.MAX, ("%s fills %.2f of the canvas at zoom %s: not readable"):format(what, share, zoom))
                Check(share <= 0.57 or zoom <= fitScale * 1.5 + 0.006,
                    ("%s fills %.2f of the canvas at zoom %s: more zoom than it needs"):format(what, share, zoom))
            end
        end
    end
    data.auras3.showPlayer, own.overrideLayout, own.layoutShared.showBuffs = was[1], was[2], was[3]
    a3.BumpRuntimeConfig()
end

-- The first part picked after the editor opened zooms. The open's own part select draws none, and its flag used to stay set until a
-- pick had used it, which also happened after a scope switch whose part select returned early (an aura list).
Canvas(640, 330)
Fit()
MenuWorld.FireScript(ui.body, "OnHide")
MenuWorld.FireScript(ui.body, "OnShow")
Settle()
Pick("Health")
Check(Zoomed(), "the first part picked after the editor opened did not zoom")
Fit()
if ui.partByKey["Aura lists"] then
    assert(ui:SetScope("target"))
    Settle()
    Pick("Aura lists")
    assert(ui:SetScope("player"))
    Settle()
    assert(ui:SetScope("target"))
    Settle()
    Check(ui.inspectedKey == "Aura lists", "the target scope did not come back on its aura list")
    Pick("Health")
    Check(Zoomed(), "the first part picked after a scope switch that ended on an aura list did not zoom")
    assert(ui:SetScope("player"))
    Settle()
end
-- The zoomed sample can cross the instruction even when the text still fits beside the tools.
do
    local hint = editorBox._msuf2GroupHint
    local function CheckHint(what)
        local holder = hint:GetParent()
        local top = mock._body:GetFrameLevel() + core.UF.Layers.ElementLevel(30, 30, core.UF.Layers.ELEMENT_DETAIL_MAX)
        Check(Zoomed() and Overlay(), what .. " did not enter the automatic close-up")
        Check(holder:GetFrameLevel() > top and holder:GetFrameLevel() > mock.cast:GetFrameLevel(),
            what .. " draws the sample above the multi-select instruction")
        Check(holder:GetParent() == canvas and holder:IsShown() and not holder:IsMouseEnabled()
            and hint == editorBox._msuf2GroupHint and hint:IsShown(), what .. " lost the click-through hint")
        local back
        for _, region in ipairs({ holder:GetRegions() }) do
            if region:GetObjectType() == "Texture" and region:GetDrawLayer() == "BACKGROUND" then back = region end
        end
        Check(back and back:IsShown() and select(4, back:GetVertexColor()) >= 0.5
            and select(2, back:GetPoint(1)) == hint and select(2, back:GetPoint(2)) == hint,
            what .. " has no contrast behind the instruction")
    end
    Fit()
    Pick("Whole frame")
    Pick("HP Text")
    CheckHint("Player")
    local function Visible(widget, rootFrame)
        -- The stub's IsVisible only checks the region itself.
        while widget and widget:IsShown() do
            if widget == rootFrame then return true end
            widget = widget:GetParent()
        end
        return false
    end
    local W, editActive, create = M.Widgets, M.IsMSUFEditModeActive, env.CreateFrame
    MenuWorld.InstallColorSelect(mw)
    local function Modal(edit)
        M.IsMSUFEditModeActive = function() return edit end
        M.RefreshMenuFramePriority()
        local panel, open = nil, W.OpenColorContextPicker
        W.OpenColorContextPicker = function(...)
            panel = open(...)
            return panel
        end
        assert(W.OpenContextColors(editorBox, { title = "Health bar" }, { M.EditorRows.FrameGradient("player", "health") }))
        W.OpenColorContextPicker = open
        MenuWorld.FireVisibilityScripts(panel)
        local holder, blocker = hint:GetParent(), panel.blocker
        -- The stub stores anchors without resolving rectangles. Coincident centres force overlap.
        panel:ClearAllPoints()
        panel:SetPoint("CENTER", hint, "CENTER", 0, 0)
        local point, target, relative = panel:GetPoint(1)
        Check(point == "CENTER" and target == hint and relative == "CENTER" and panel:GetWidth() > 0 and panel:GetHeight() > 0
            and hint:GetWidth() > 0 and hint:GetHeight() > 0 and panel:IsMovable(), "picker did not overlap the instruction")
        Check(Visible(panel, env.UIParent) and Visible(blocker, env.UIParent) and Visible(hint, M.frame)
            and W.IsColorContextPickerOpen(), "picker or underlying instruction is hidden")
        Check(blocker.allPoints == env.UIParent and blocker:IsMouseEnabled() and panel:IsMouseEnabled()
            and not holder:IsMouseEnabled(), "picker lost its input shield")
        -- The stub does not propagate the menu's strata to children.
        local strata = edit and "FULLSCREEN_DIALOG" or "DIALOG"
        Check(M.frame:GetFrameStrata() == strata and panel:GetFrameStrata() == strata
            and blocker:GetFrameStrata() == strata, "picker left the menu priority")
        local top = mock._body:GetFrameLevel() + core.UF.Layers.ElementLevel(30, 30, core.UF.Layers.ELEMENT_DETAIL_MAX)
        local level, shield, dialog = holder:GetFrameLevel(), blocker:GetFrameLevel(), panel:GetFrameLevel()
        print("picker overlap", flavor, strata, Zoomed() and "focus" or "Fit", top, level, shield, dialog)
        Check(level > top and level > mock.cast:GetFrameLevel(), "instruction under the highest preview layer")
        local ordered = level < shield and shield == dialog - 1
        Click(blocker)
        Check(not panel:IsShown() and not blocker:IsShown() and not W.IsColorContextPickerOpen()
            and Visible(hint, M.frame) and hint == editorBox._msuf2GroupHint, "closing picker lost the instruction or left a blocker")
        return ordered
    end
    local normal = Modal(false)
    CheckHint("Player after picker")
    Click(editorBox.zoomFitButton)
    Check(AtFit() and not Overlay(), "Fit after the picker did not restore the scene")
    local elevated = Modal(true)
    M.IsMSUFEditModeActive, env.CreateFrame = editActive, create
    M.RefreshMenuFramePriority()
    Check(normal and elevated, "the preview instruction draws over the modal picker or blocker")
    assert(ui:SetScope("target"))
    Settle()
    Fit()
    Pick("Whole frame")
    Pick("HP Text")
    CheckHint("Target")
    local shift = env.IsShiftKeyDown
    env.IsShiftKeyDown = function() return true end
    Check(M.PreviewHelpers.PreviewGroupPress(editorBox, editorBox.handleName), "Shift-click no longer starts a selection")
    env.IsShiftKeyDown = shift
    Click(editorBox.zoomFitButton)
    Check(AtFit() and not Overlay() and hint == editorBox._msuf2GroupHint and hint:IsShown(), "Fit lost the instruction")
    assert(ui:SetScope("player"))
    Settle()
end
Canvas(stubWidth, stubHeight)
Preview.Refresh, ZoomPan.SetZoom = refresh, setZoom

-- The sample states: auras follow the lane's max, the pvp and marker sample start as the player's own and cycle.
local auras, db = core.MSUF_Auras3, env.MSUF_DB
local player = db.auras3.perUnit.player
local kept = { show = db.auras3.showPlayer, override = player.overrideLayout, buffs = player.layoutShared.showBuffs,
    max = player.layoutShared.maxBuffs }
db.auras3.showPlayer, player.overrideLayout = true, true
player.layoutShared.showBuffs = true
local function Redraw()
    Preview.Refresh(editorBox, "SELECTION_BAR_SAMPLE_TEST")
    Settle()
end
-- Lanes drawn from a container's own entries (Custom 4) keep their count; the buff lane follows its max, up to 40.
local function BuffSamples(max)
    player.layoutShared.maxBuffs = max
    auras.BumpRuntimeConfig()
    Redraw()
    local shown = 0
    for _, visual in ipairs(editorBox.mock._body._msufGFFrameAuraPreviews) do
        if visual:IsShown() then shown = shown + 1 end
    end
    return shown
end
-- Only an aura part draws the extra icons: every other part keeps the quick cap, so a cold open and a render do not pay them.
Pick("Health")
local quick12, quick6 = BuffSamples(12), BuffSamples(6)
Check(quick12 == quick6, ("a part that is not an aura part drew %d aura samples for a lane of 12 and %d for a lane of 6"):format(quick12, quick6))
Pick("Buffs")
Check(editorBox._msuf2AuraSamples == true, "the Buffs part did not ask for the aura samples")
local twelve, six = BuffSamples(12), BuffSamples(6)
Check(editorBox.mock._body._msufSceneAuraLanes.buff.max == 6 and twelve - six == 6 and twelve >= 12,
    ("%d aura samples for a lane of 12 and %d for a lane of 6; the preview shows as many as the lane's max"):format(twelve, six))
Pick("Health")
Check(editorBox._msuf2AuraSamples == nil, "leaving the aura part kept the aura samples")
local function ShownSamples()
    local shown = 0
    for _, visual in ipairs(editorBox.mock._body._msufGFFrameAuraPreviews) do
        if visual:IsShown() then shown = shown + 1 end
    end
    return shown
end
Check(ShownSamples() == quick6,
    ("leaving the aura part left %d aura samples on screen, a part that is not an aura part draws %d"):format(ShownSamples(), quick6))
-- A click on an element in the preview picks its part without the adapter's Select: the samples follow that pick as well, both ways.
local function ClickHandle(key)
    for _, handle in ipairs(editorBox.handles) do
        if handle._key == key and handle:IsShown() then
            Check(M.EditorPreview.Open(editorBox, handle, "click"), "the preview refused a click on " .. key)
            Settle()
            return
        end
    end
    error("the preview shows no handle " .. key)
end
Pick("Buffs")
Check(BuffSamples(6) == six, "the Buffs part did not draw its samples again")
ClickHandle("portrait")
Check(ui.inspectedKey == "Portrait" and editorBox._msuf2AuraSamples == nil, "a click on another element kept the aura samples")
Check(ShownSamples() == quick6, ("a click on another element left %d aura samples on screen, not %d"):format(ShownSamples(), quick6))
ClickHandle("auraBuffs")
Check(ui.inspectedKey == "Buffs" and editorBox._msuf2AuraSamples == true, "a click on the aura lane did not ask for the aura samples")
Check(ShownSamples() == six, ("a click on the aura lane drew %d aura samples, not %d"):format(ShownSamples(), six))
-- The Glow effect of the picked lane shows on the sample, also from one aura part to the next and while the lane is off.
local shared = player.layoutShared
local container = auras.MenuModel.CustomContainer("player", 1, true)
local style = auras.MenuModel.CustomContainerStyleItem("player", 1, true)
local effects = { buff = shared.buffFrameEffectType, enabled = container.enabled, frame = style.frame }
shared.buffFrameEffectType, container.enabled, style.frame = "border", false, { type = "border", thickness = 4 }
auras.BumpRuntimeConfig()
Pick("Health")
for _, step in ipairs({ { "Buffs", true, "buff" }, { "Debuffs", false, "debuff" }, { "Custom container 1", true, "custom1" },
    { "Health", false } }) do
    Pick(step[1])
    local body = editorBox.mock._body
    local owner = body._msufSceneEffectOwner
    -- Classic hides the drawn root, the native clients its owner.
    local drawn = owner ~= nil and owner:IsShown() == true and owner._msufA3SpellIndicatorEffectRoot:IsShown() == true
    Check(drawn == step[2], step[1] .. (step[2] and " shows no glow effect" or " keeps the glow effect of the last part"))
    local lane = step[3] and body._msufSceneAuraLanes[step[3]]
    Check(not step[3] or lane and lane.enabled, step[1] .. " draws no sample lane")
end
shared.buffFrameEffectType, container.enabled, style.frame = effects.buff, effects.enabled, effects.frame
Pick("Health")
db.auras3.showPlayer, player.overrideLayout = kept.show, kept.override
player.layoutShared.showBuffs, player.layoutShared.maxBuffs = kept.buffs, kept.max
auras.BumpRuntimeConfig()

local faction = env.UnitFactionGroup
local function Faction(name)
    env.UnitFactionGroup = function() return name end
    Redraw()
    return editorBox._unitSample.pvp
end
Check(Faction("Horde") == "Horde" and Faction("Alliance") == "Alliance" and Faction("Neutral") == "Alliance" and Faction(nil) == "Alliance",
    "the pvp sample does not start as the player's own faction")
env.UnitFactionGroup = faction
Redraw()
local sampleBar = editorBox._msuf2SelectionBar
local sampleButton
local function SampleShown()
    sampleButton = sampleBar.sampleButton
    return sampleButton and sampleButton:IsShown()
end
Check(not SampleShown(), "the sample control shows while no status icon is selected")
local function Snapshot(value, seen)
    if type(value) ~= "table" then return type(value) .. ":" .. tostring(value) end
    seen = seen or {}
    if seen[value] then return "cycle" end
    seen[value] = true
    local out = {}
    for key, item in pairs(value) do out[#out + 1] = tostring(key) .. "=" .. Snapshot(item, seen) end
    table.sort(out)
    seen[value] = nil
    return "{" .. table.concat(out, ",") .. "}"
end
-- Classic clients list fewer status icons; each variant control is checked where its icon exists.
if ui.partByKey["status:statusPvp"] then
    Pick("status:statusPvp")
    Check(SampleShown() and sampleButton:GetText() == "Sample: " .. env.UnitFactionGroup("player"),
        "the pvp sample control does not name the player's faction: " .. tostring(sampleButton:GetText()))
    local saved, seen = Snapshot(db), {}
    for _ = 1, 3 do
        Click(sampleButton)
        seen[editorBox._unitSample.pvp] = true
        Check(sampleButton:GetText() == "Sample: " .. editorBox._unitSample.pvp, "the sample control does not name the pvp sample it shows")
    end
    Check(seen.Alliance and seen.Horde and seen.FFA, "three clicks did not show Alliance, Horde and FFA")
    Check(Snapshot(db) == saved, "the pvp sample control wrote a saved key")
end
if ui.partByKey["status:raidmarker"] then
    Pick("status:raidmarker")
    Check(SampleShown() and editorBox._unitSample.raidTarget == 8, "the marker sample does not start at 8")
    local saved, markers, walked = Snapshot(db), {}, 0
    for _ = 1, 8 do
        Click(sampleButton)
        markers[editorBox._unitSample.raidTarget] = true
    end
    for marker = 1, 8 do walked = walked + (markers[marker] and 1 or 0) end
    Check(walked == 8 and editorBox._unitSample.raidTarget == 8, "eight clicks did not walk the markers 1 to 8")
    Check(Snapshot(db) == saved, "the marker sample control wrote a saved key")
end
Preview.statusSample.pvp, Preview.statusSample.raidTarget = nil, nil
if ui.partByKey["status:statusCombat"] then
    Pick("status:statusCombat")
    Check(not SampleShown(), "the sample control shows for an icon without variants")
    local shift, focus, highlighted, oldShift = false, nil, nil, env.IsShiftKeyDown
    env.IsShiftKeyDown = function() return shift end
    for _, field in ipairs({ sampleBar.editY, sampleBar.editSize }) do
        field.SetFocus = function(self) focus = self MenuWorld.FireScript(self, "OnEditFocusGained") end
        field.HighlightText = function(self) highlighted = self end
    end
    sampleBar.editY:SetFocus()
    MenuWorld.FireScript(sampleBar.editY, "OnTabPressed")
    Check(focus == sampleBar.editSize and highlighted == focus, "Tab from Y missed status size")
    shift = true
    MenuWorld.FireScript(sampleBar.editSize, "OnTabPressed")
    Check(focus == sampleBar.editY and highlighted == focus, "Shift-Tab from status size missed Y")
    MenuWorld.FireScript(sampleBar.editY, "OnEscapePressed")
    env.IsShiftKeyDown = oldShift
    for _, field in ipairs({ sampleBar.editY, sampleBar.editSize }) do field.SetFocus, field.HighlightText = nil, nil end
    for _, width in ipairs({ 400, 490, 740, 830, 900 }) do
        sampleBar:SetWidth(width)
        sampleBar:LayoutFields()
        local h = sampleBar:GetHeight()
        for _, key in ipairs({ "status:raidmarker", "Texture layer", "Whole frame", "status:statusCombat" }) do
            if ui.partByKey[key] then
                Pick(key)
                Check(sampleBar:GetHeight() == h, key .. " moved the canvas at width " .. width)
            end
        end
    end
end
Pick("Health")
Check(not SampleShown(), "the sample control shows for a bar")

-- The power type follows the live unit; a unit that does not exist keeps its stylized sample.
local live = { UnitExists = env.UnitExists, UnitPowerType = env.UnitPowerType }
env.UnitExists = function(unit) return unit == "player" or unit == "pet" end
env.UnitPowerType = function(unit) if unit == "pet" then return 3, "ENERGY" end return 19, "ESSENCE" end
local function PowerSample(scope)
    assert(ui:SetScope(scope))
    Redraw()
    return editorBox._unitSample.powerType, editorBox._unitSample.powerToken
end
local playerType, playerToken = PowerSample("player")
Check(playerType == 19 and playerToken == "ESSENCE", "the player's power sample ignores UnitPowerType")
local petType = PowerSample("pet")
Check(petType == 3, "the pet's power sample ignores the live pet")
env.UnitExists = function() return false end
Check(PowerSample("pet") == 2, "a pet that does not exist lost its stylized sample")
Check(PowerSample("target") == 0, "a unit that does not exist lost its stylized sample")
env.UnitExists, env.UnitPowerType = live.UnitExists, live.UnitPowerType
assert(ui:SetScope("player"))
Redraw()
Fit()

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
local tips, addTooltip = {}, M.AddTooltip
M.AddTooltip = function(widget, title, body, ...)
    tips[widget] = { title, body }
    return addTooltip(widget, title, body, ...)
end
local bar = assert(SB.Create(box, deps), "the selection bar was not built")
M.AddTooltip = addTooltip
-- UX12 L33 / C8-27: the bar's reset says what it resets (N9). L38: X/Y speak of the part, not of a local offset (N16).
-- The reset's tooltip follows the bar: a unit frame's size bar resets the size (its title is read when the tip shows).
local resetTitle = tips[bar.resetButton][1]
if type(resetTitle) == "function" then resetTitle = resetTitle() end
Check(bar.resetButton._msuf2Label:GetText() == "Reset position" and resetTitle == "Reset position",
    "the bar's reset button is not labelled Reset position")
Check(tips[bar.editX][2]:find("^Moves the selected part left or right%. Positive values move right%.")
    and tips[bar.editY][2]:find("^Moves the selected part up or down%. Positive values move up%."),
    "the X/Y tooltips do not say what they move")
local function TipText(value) if type(value) == "function" then return value() end return value end
for _, tip in pairs(tips) do
    local title, body = TipText(tip[1]), TipText(tip[2])
    Check(not (title .. " " .. body):lower():find("offset"), "a bar tooltip still says offset: " .. title)
end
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

-- On first focus the client places the caret again on release. Keep a
-- subsequent click available to place it for editing individual digits.
do
    local edit, count, previous = bar.editX, 0, env.IsMouseButtonDown
    env.IsMouseButtonDown = function(button) return button == "LeftButton" end
    edit.HasFocus = function() return true end
    edit.HighlightText = function() count = count + 1 end
    MenuWorld.FireScript(edit, "OnEditFocusGained")
    Check(count == 1, "first click did not select the current value")
    MenuWorld.FireScript(edit, "OnMouseUp", "LeftButton")
    MenuWorld.FireScript(edit, "OnMouseUp", "LeftButton")
    Check(count == 2, "first click lost the selection or a later click reset the caret")
    MenuWorld.FireScript(edit, "OnEscapePressed")
    env.IsMouseButtonDown = previous
    edit.HighlightText, edit.HasFocus = nil, nil
    Check(#writes == 0, "focus wrote an unchanged position")
end
-- Tab commits one coordinate and selects the other without cycling to another element.
do
    local oldShift, focus, selected = env.IsShiftKeyDown
    local shift = false
    env.IsShiftKeyDown = function() return shift end
    for _, field in ipairs({ bar.editX, bar.editY }) do
        field.SetFocus = function(self) focus = self self:GetScript("OnEditFocusGained")(self) end
        field.HighlightText = function(self) selected = self end
    end
    bar.editX:SetFocus()
    bar.editX:SetText("-3")
    assert(bar.editX:GetScript("OnTabPressed"), "Tab did not bind X")(bar.editX)
    Check(focus == bar.editY and selected == focus and offsets.map[1] == -3 and offsets.map[2] == -2, "Tab did not commit X then select Y")
    shift = true
    bar.editY:SetText("4")
    assert(bar.editY:GetScript("OnTabPressed"), "Shift-Tab did not bind Y")(bar.editY)
    Check(focus == bar.editX and selected == focus and offsets.map[2] == 4, "Shift-Tab did not commit Y then select X")
    bar.editX:GetScript("OnEscapePressed")(bar.editX)
    Check(#writes == 2 and box._selectedHandle == map, "coordinate Tab cycled selection or wrote multiple times")
    env.IsShiftKeyDown = oldShift
    for _, field in ipairs({ bar.editX, bar.editY }) do field.SetFocus, field.HighlightText = nil, nil end
    writes, offsets.map = {}, {4, -2}
    Select(map)
end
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

-- UX12 E18: a part the surface picked without a handle of its own is named, with X/Y and Reset off, until a handle takes the bar.
Select(nil)
SB.NamePart(box, "Shadow")
Check(bar.label:GetText() == "Shadow" and Axes(false) and not bar.resetButton:IsEnabled(),
    "a part without a handle is not named, or it offers X/Y or Reset")
Select(map)
Check(bar.label:GetText() == "Map" and Axes(true), "a selected handle did not take the bar from the named part")
SB.NamePart(box, "Shadow")
Check(bar.label:GetText() == "Map", "a part named while a handle holds the bar took the handle's name")
SB.NamePart(box, nil)
Select(nil)
Check(bar.label:GetText() == NONE, "the part's name came back after a handle took the selection")

-- Frame size: a provider gives the bar W/H fields of their own beside X/Y (the editors' Whole frame and member frame); they
-- answer while the frame is the selection and reserve their space without showing empty inputs while an element is.
local frame = { label = "Whole frame", w = 200, h = 40, enabled = true, writes = {} }
function frame.Read() return frame.w, frame.h, frame.enabled end
function frame.Limits(axis) return axis == "w" and 40 or 8, axis == "w" and 800 or 200 end
function frame.Write(_, axis, value)
    frame.writes[#frame.writes + 1] = axis .. value
    frame[axis] = value
end
Check(bar.axisW == nil and bar.editW == nil, "W/H exist before a surface asks for them")
SB.SetFrameSize(box, frame)
Select(nil)
Check(FrameLive(bar) and bar.axisY.title:GetText() == "Y" and bar.editW.isSize and not bar.editX.isSize,
    "a frame-size provider did not add W/H beside X/Y")
Check(bar.label:GetText() == "Whole frame" and bar.editW:GetText() == "200" and bar.editH:GetText() == "40",
    "W/H do not show the provider's label and values")
SB.NamePart(box, "Absorbs", true)
Check(bar.label:GetText() == "Absorbs (off)" and FrameLive(bar), "inactive selection missing beside frame dimensions")
SB.NamePart(box, "Absorbs")
Check(bar.label:GetText() == "Absorbs" and FrameLive(bar), "inactive selection persisted after enabling")
SB.NamePart(box, nil)
Check(bar.label:GetText() == "Whole frame", "clearing region did not restore frame title")
Check(not bar.resetButton:IsShown(), "Reset shows while the frame is the selection")
Check(bar.positionHint and bar.positionHint:IsShown() and not bar.axisX:IsShown() and not bar.axisY:IsShown(),
    "a whole frame needs the Edit Mode route in place of empty offsets")
Commit(bar.editW, "300")
Check(frame.w == 300 and bar.editW:GetText() == "300" and #frame.writes == 1, "W did not write through the provider")
Commit(bar.editH, "999")
Check(frame.h == 200, "H was not clamped to the provider's maximum")
Commit(bar.editH, "1")
Check(frame.h == 8, "H was not clamped to the provider's minimum")
Commit(bar.editW, "300")
Check(#frame.writes == 3, "an unchanged W was written again")
Click(bar.axisW.plusButton)
Check(frame.w == 301 and bar.editW:GetText() == "301", "the W step did not write one more")
Commit(bar.editX, "50")
Check(frame.w == 301 and frame.h == 8 and #frame.writes == 4, "X wrote the frame size")
frame.enabled = false
SB.Refresh(box)
Check(not bar.editW:IsEnabled() and not bar.axisH.plusButton:IsEnabled(), "a disabled frame left W/H editable")
Commit(bar.editW, "400")
Check(frame.w == 301, "a disabled frame accepted W")
frame.enabled = true
M.IsConfigCombatLocked("PLAYER_REGEN_DISABLED")
SB.Refresh(box)
Commit(bar.editW, "400")
Check(frame.w == 301 and not bar.editW:IsEnabled(), "W was written in combat")
M.IsConfigCombatLocked("PLAYER_REGEN_ENABLED")
SB.Refresh(box)
Select(map)
Check(FrameIdle(bar) and bar.label:GetText() == "Map" and bar.editX:GetText() == "7" and Axes(true) and bar.resetButton:IsShown(),
    "a selected element did not take the bar back from the frame")
Check(bar.positionHint and not bar.positionHint:IsShown() and bar.axisX:IsShown() and bar.axisY:IsShown(),
    "selecting an element must restore both offsets in the same space")
local before = #writes
Commit(bar.editX, "5")
Commit(bar.editW, "500")
Click(bar.axisH.plusButton)
Check(#writes == before + 1 and frame.w == 301 and frame.h == 8, "X lost its offset, or W/H wrote while an element is selected")
Select(nil)
Check(FrameLive(bar) and bar.editW:GetText() == "301", "W/H did not return with the selection cleared")
-- The fields never shrink: W/H share the second row where it holds four fields, else they take a row of their own.
local function FrameRow(width)
    bar:SetWidth(width)
    bar:LayoutFields()
    local _, relative, _, _, y = bar.axisW:GetPoint(1)
    return relative == bar.axisX and (select(2, bar.axisX:GetPoint(1)) == bar and 2 or 1) or relative == bar and y == -52 and 3,
        bar:GetHeight()
end
local row1, high1 = FrameRow(900)
local row2, high2 = FrameRow(600)
local row3, high3 = FrameRow(400)
Check(row1 == 1 and row2 == 2 and row3 == 3 and high2 == high1 + 26 and high3 == high1 + 52,
    ("W/H rows at 900/600/400: %s/%s/%s, heights %s/%s/%s"):format(tostring(row1), tostring(row2), tostring(row3), high1, high2, high3))
SB.SetFrameSize(box, false)
Select(nil)
Check(FrameIdle(bar) and bar.label:GetText() == NONE, "a frame that is not the selection left W/H live or named")
SB.SetFrameSize(box, nil)
Select(nil)
Check(not bar.axisW:IsShown() and not bar.axisH:IsShown() and bar.label:GetText() == NONE, "removing the provider left W/H")
local _, hiddenHigh = FrameRow(400)
Check(hiddenHigh == high1 + 26, "hidden W/H still take a row")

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

do
    local before = tonumber(unitBar.editSize:GetText())
    Check(unitBar.axisSize:IsShown() and before and unitBar.editSize:IsEnabled(), "no size for Name")
    M.ClearHistory()
    Click(unitBar.axisSize.plusButton)
    Check(tonumber(unitBar.editSize:GetText()) == before + 1 and #M.historyUndo == 1, "name stepper missed its undo step")
    Check(M.Undo(), "name size undo failed")
    Settle()
    Check(tonumber(unitBar.editSize:GetText()) == before, "name size not refreshed after undo")
    Check(M.Redo(), "name size redo failed")
    Settle()
    Check(tonumber(unitBar.editSize:GetText()) == before + 1, "name size not refreshed after redo")
    if unit.handleCastbarText:IsShown() then
        SB.SelectHandle(unit, unit.handleCastbarText)
        local font = tonumber(unitBar.editSize:GetText())
        Check(font and font >= 6, "castbar size did not reflect the inherited font")
        Click(unitBar.axisSize.plusButton)
        Check(M.EnsureDB().general.castbarPlayerSpellNameFontSize == font + 1, "castbar step started at zero")
        local change = M.historyUndo[#M.historyUndo].change
        Check(change and change:find("Castbar text", 1, true) and change:find("Inherited (" .. font .. ")", 1, true),
            "castbar undo hides the element or its inherited size")
        MenuWorld.FireScript(unitBar.editSize, "OnEditFocusGained")
        unitBar.editSize:SetText("0")
        MenuWorld.FireScript(unitBar.editSize, "OnEnterPressed")
        Settle()
        Check(tonumber(unitBar.editSize:GetText()) == font, "castbar did not restore the inherited size")
    end
end
-- An exponent beyond every number leaves the offset and the field alone; the next real number still counts.
do
    Click(name)
    local function Type(text, event)
        MenuWorld.FireScript(unitBar.editX, "OnEditFocusGained")
        unitBar.editX:SetText(text)
        MenuWorld.FireScript(unitBar.editX, event)
        Settle()
    end
    local stored, shown = M.EnsureDB().player.nameOffsetX, unitBar.editX:GetText()
    Type("1e999", "OnEnterPressed")
    Check(M.EnsureDB().player.nameOffsetX == stored and unitBar.editX:GetText() == shown, "1e999 was taken as an offset")
    Type("-1e999", "OnEditFocusLost")
    Check(M.EnsureDB().player.nameOffsetX == stored and unitBar.editX:GetText() == shown, "-1e999 was taken as an offset")
    Type("-12", "OnEnterPressed")
    Check(unitBar.editX:GetText() == "-12" and M.EnsureDB().player.nameOffsetX ~= stored, "a typed offset was refused")
    -- Leaving X of an element that was never moved is no move: no undo step, and Redo stays.
    M.ClearHistory()
    Type("9", "OnEnterPressed")
    Check(#M.historyUndo == 1 and M.Undo() and #M.historyRedo == 1, "the typed offset has no undo step to redo")
    Settle()
    local leader
    for _, handle in ipairs(unit.handles) do if handle._key == "leader" then leader = handle end end
    SB.SelectHandle(unit, assert(leader, "the unit preview has no leader handle"))
    Settle()
    local player = M.EnsureDB().player
    Check(player.leaderIconOffsetX == nil and tonumber(unitBar.editX:GetText()), "the leader icon is not at its default place")
    Type(unitBar.editX:GetText(), "OnEditFocusLost")
    Check(player.leaderIconOffsetX == nil and #M.historyUndo == 0 and #M.historyRedo == 1, "an unchanged X made an undo step")
    Check(M.Redo(), "leaving an unchanged X took the redo step away")
    Settle()
    Click(name)
    Check(unitBar.editX:GetText() == "9", "redo did not bring the typed offset back")
end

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
FrameOnly(groupEditor, { "_title", "_hint", "_zoomBar", "_previewRoleButton",
    "_msuf2PreviewControlsHint", "_layers" }, "the group editor")
-- The group editor keeps its Fit: its zoom starts above 100 %, so a part never starts a part zoom there.
local groupAnimate = groupEditor._previewAnimationButton
Check(groupAnimate:IsShown() and select(2, groupAnimate:GetPoint(1)) == groupEditor._msuf2SelectionBar.snap,
    "the group editor needs Animate beside Snap")
local groupUI = M.cache.gf_editor.editorUI
local function GroupPick(part)
    groupEditor._mockAutoScale = 0.5
    assert(groupUI:SelectPart(part) ~= false, part)
    Settle()
end
GroupPick("Buffs")
do
    local icon = env.CreateFrame("Frame", nil, groupEditor)
    icon:SetSize(20, 20)
    local cfg = { showCooldownText = true, showStacks = true }
    for _, size in ipairs({ 12, 20 }) do
        cfg.cooldownSize, cfg.stackSize = size, size
        core.GF.PreviewStyle.PaintIconLayers(icon, cfg, 20, false, true, "8", 1, nil, true)
        Check(icon._timer._msufGFPreviewFontSize == size and icon._stack._msufGFPreviewFontSize == size, "editor capped aura text at " .. size)
    end
end
do
    local bar, rows = groupEditor._msuf2SelectionBar, groupEditor._msuf2Members
    Check(rows and #rows == 5 and rows[2]:IsShown(), "the Buffs preview needs its five member bars")
    Click(rows[1])
    Settle()
    Check(groupEditor._msuf2Member == rows[1].member and M.GroupPreviewModel.PreviewRole("party") == "TANK",
        "the member chooser did not select its tank")
    Check(groupUI:SetScope("raid"), "Raid tab missing")
    GroupPick("Buffs")
    Check(groupEditor._msuf2Member == rows[2].member and M.GroupPreviewModel.PreviewRole("raid") == "HEALER",
        "Party's selected sample leaked into Raid")
    Click(rows[4])
    Check(groupUI:SetScope("party"), "Party tab missing")
    GroupPick("Buffs")
    Check(groupEditor._msuf2Member == rows[1].member and rows[1]:GetAlpha() == 1, "Party forgot its tank")
    Check(groupUI:SetScope("raid"), "Raid tab missing")
    GroupPick("Buffs")
    Check(groupEditor._msuf2Member == rows[4].member and rows[4]:GetAlpha() == 1, "Raid forgot the chosen damage dealer")
    Check(groupUI:SetScope("party"), "Party tab missing")
    GroupPick("Buffs")
    Click(rows[2])
    Settle()
    Check(groupEditor._msuf2Member[1] == "Newhealer" and groupEditor._msuf2Member[4] == 0.86, "the healer sample was not restored")
    Check(bar.label:GetText() == "Buffs" and bar.auraSizeShown and bar.axisSize:IsShown(), "party Buffs lost its Size field")
    Check(SB.SelectHandle(groupEditor, groupEditor._handles.nameText, "click"), "Name click failed")
    Settle()
    Check(groupUI.inspectedKey == "Name" and not rows[1]:IsShown() and not groupEditor._msuf2AuraHome, "Name click kept the member picker")
    Check(SB.SelectHandle(groupEditor, groupEditor._handles.buff, "click"), "Buff click failed")
    Settle()
    Check(groupUI.inspectedKey == "Buffs" and rows[2]:IsVisible() and groupEditor._msuf2AuraHome, "Buff click hid the member picker")
    local access = groupEditor._msuf2AuraSize
    local before = access.get()
    local party = M.EnsureDB().gf_party
    local enabled = party.enabled
    if not enabled then
        Check(not bar.axisSize.plusButton:IsEnabled(), "the size stepper bypassed a disabled party frame")
        party.enabled = true
        SB.Refresh(groupEditor)
    end
    Check(bar.axisSize.plusButton:IsEnabled(), "the party Buffs stepper is locked")
    Click(bar.axisSize.plusButton)
    Settle()
    Check(access.get() == before + 1, "the party Buffs stepper did not increase the icon size")
    Click(bar.axisSize.minusButton)
    Settle()
    Check(access.get() == before, "the party Buffs stepper did not restore the icon size")
    party.enabled = enabled
    SB.Refresh(groupEditor)
end
GroupPick("Name")
CheckFonts(groupUI, groupEditor, "gf_party")
Check(groupEditor._msuf2SelectionBar.axisSize:IsShown(), "Party name has no size beside X/Y")
Check(not groupEditor._msuf2Members[1]:IsShown(), "the member chooser remained on Name")
Check(groupEditor._manualZoom == nil and groupEditor._msuf2PartZoom == nil, "a group part started a part zoom")
GroupPick("Whole group")
-- Party frames start turned off in the test profile: W/H show the member frame's size and stay off like its other rows.
-- The group frame has one size, so its bar is the unit homes' size bar: Size, Width, Height and Reset size, no X/Y hint.
local memberBar = groupEditor._msuf2SelectionBar
Check(memberBar.label:GetText() == "Size (only Party)" and memberBar.axisW:IsShown() and memberBar.editW:GetText() ~= ""
    and memberBar.editH:GetText() ~= "" and memberBar.editX:GetText() == "", "the group editor's member frame lost its W/H fields: "
    .. tostring(memberBar.label:GetText()))
Check(memberBar.sizeLook and memberBar.axisW.title:GetText() == "Width" and memberBar.axisH.title:GetText() == "Height"
    and not memberBar.positionHint:IsShown() and memberBar.resetButton._msuf2Label:GetText() == "Reset size",
    "the group editor's member frame shows the X/Y hint with W and H, not the size bar")
-- A cached preview may repaint before the anchored bar has a resolved width.
for _, width in ipairs({ 0, 100, 400, 740 }) do
    memberBar:SetWidth(width)
    memberBar:LayoutFields()
    Check(memberBar.label:GetWidth() >= 132, "Whole group truncated at " .. width)
end
groupEditor:GetScript("OnKeyDown")(groupEditor, "ESCAPE")
Check(groupEditor._manualZoom == nil and groupEditor._msuf2PartZoom == nil, "Esc on the group canvas started a zoom")
group:Hide()
mw.M.HideSlashMenuAndMinibar(mw.win)
print(("PASS preview selection bar %s: %d checks (IsMovable, naming any selection, frame size, host previews)")
    :format(flavor, checks))
