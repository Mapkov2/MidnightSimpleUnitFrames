-- Embedded samples use the gameplay painter without native timers or DB writes.
local _, MSUF = ...
if not MSUF.Client.IsForever then return end
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/Menu2/Pages/MSUF_Menu2_SwingTimersPreview.lua")
local M, Swing = MSUF.MSUF2, MSUF.SwingTimer
local H, T = M.PreviewHelpers, M.Theme
local Preview = {}
M.SwingTimerPreview = Preview
local HANDS = { "main", "off", "ranged" }
local SB = M.PreviewSelectionBar
local AXES = { "width", "height", "scale", "x", "y" }
local CAPTIONS = { "W", "H", "%", "X", "Y" }
local SCENES = { "Fighting", "Next swing", "Out of range", "Waiting" }
local LAYERS = {
    { key = "bar", label = "Bar", setting = "texture", section = "appearance" },
    { key = "background", label = "Background texture", setting = "backgroundTexture", section = "appearance" },
    { key = "border", label = "Border thickness", setting = "borderSize", section = "appearance" },
    { key = "title", label = "Show bar title", setting = "title", section = "text" },
    { key = "time", label = "Remaining time", setting = "time", section = "text" },
    { key = "lane", label = "Off Hand", setting = "offhandLane", section = "behavior" },
    { key = "guides", label = "Guides", color = { 0.42, 0.72, 1.00 } },
}
local CUE = { key = "cue", label = "Next swing", setting = "nextSwingCue" }
-- The element a part row's hover outlines (ui.HoverPart); the border target's guide is the whole bar.
local PART_LAYER = { ["Whole bar"] = "border", Bar = "bar", Time = "time", ["Next swing"] = "cue" }
local RANGE = { label = "Out of range", setting = "reachOpacity" }
local BORDERS = { "TOP", "BOTTOM", "LEFT", "RIGHT" }
-- The menu's opacity while a sample drags its real bar, which lies behind the menu.
local MOVING_ALPHA = 0.12

local function FocusSetting(ui, layer)
    if M.BlockCombatAction() then return end
    local editor = ui.editor
    local setting = ui.fields[editor.scope][layer.setting]
    if not setting then return end
    for _, part in ipairs(editor.parts) do
        for _, row in ipairs(part.settings) do
            if row == setting then
                editor:Reveal(editor.scope, part.key, row)
                M.EditorPilot.Flash(editor.unitEditorWidgets[row.key])
                return
            end
        end
    end
end

local function RefreshGuide(ui)
    local target = ui.hoverTarget
    local visible = ui.layerVisibility.guides and target and target:IsVisible()
    local key = visible and target.layer.key or nil
    if ui._msuf2SelectedPreviewLayerKey ~= key then
        ui._msuf2SelectedPreviewLayerKey = key
        for _, chip in ipairs(ui.layerButtons) do chip:Refresh() end
    end
    local guide = ui.guide
    if visible then
        local anchor = target.guideAnchor or target
        guide:ClearAllPoints()
        guide:SetPoint("TOPLEFT", anchor, "TOPLEFT", -1, 1)
        guide:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 1, -1)
    end
    guide:SetShown(visible == true)
end

local function SetHover(ui, source, target)
    ui.hoverSource, ui.hoverTarget = source, target
    RefreshGuide(ui)
end

local function BindHover(widget, ui, targetForWidget)
    widget:HookScript("OnEnter", function(self) SetHover(ui, self, targetForWidget(self)) end)
    local function Leave(self)
        if ui.hoverSource == self then SetHover(ui) end
    end
    widget:HookScript("OnLeave", Leave)
    widget:HookScript("OnHide", Leave)
end

local function HoverLayerTarget(ui, key)
    local targets = ui.samples[ui.selected].hitTargets
    if key == "border" then return targets.borders[1] end
    return targets[key]
end

local function ToggleLayer(chip, ui)
    local key = chip.key
    if ui.available[key] then
        ui.layerVisibility[key] = not ui.layerVisibility[key]
        ui.Paint()
    else
        FocusSetting(ui, chip.layer)
    end
end

local function BuildLayers(ui, rail)
    local opts = H.LayerChipButtonOpts(M.Tr, T.colors, H.PreviewChromePalette(T), {
        IsAvailable = function(owner, key) return owner.available[key] == true end,
        IsOn = function(owner, key) return owner.layerVisibility[key] end,
        OnClick = ToggleLayer,
    })
    for i, layer in ipairs(LAYERS) do
        ui.layerVisibility[layer.key] = true
        local chip = H.CreateLayerButton(rail, ui, layer, i, nil, opts)
        chip.layer = layer
        if layer.setting then
            chip:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            chip:SetScript("OnClick", function(self, button)
                if button == "RightButton" then FocusSetting(ui, layer) else ToggleLayer(self, ui) end
            end)
            if M.AddTooltip then
                M.AddTooltip(chip, layer.label, "Right-click a frame part to open its settings.", { hook = true })
            end
            BindHover(chip, ui, function() return HoverLayerTarget(ui, layer.key) end)
        end
        ui.layerButtons[i] = chip
        if layer.key == "lane" then ui.laneChip = chip end
    end
end

-- Dragging a part of a sample moves that hand's real bar by the same way; hand is nil for the selected one.
local function BindMove(button, ui, hand)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function()
        if M.BlockCombatAction() then return end
        local window, alpha = M.frame, M.frame:GetAlpha()
        local function Ended(dropped)
            window:SetAlpha(alpha)
            if dropped and hand and hand ~= ui.selected then ui.editor:SetScope(hand) end
        end
        if not Swing.StartMove(hand or ui.selected, Ended) then return end
        window:SetAlpha(MOVING_ALPHA)
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    end)
    button:SetScript("OnDragStop", function() Swing.StopMove() end)
end

local function SelfTarget(button) return button end

local function HitTarget(parent, ui, layer, level)
    local button = PixelLayoutRegion(CreateFrame("Button", nil, parent))
    button:SetFrameLevel(level)
    button:EnableMouse(true)
    button.layer, button.part, button._label = layer, layer.key, layer.label
    local pick = ui.pick
    pick.handles[#pick.handles + 1] = button
    button:SetScript("OnClick", function()
        if not H.PickPreviewOverlap(pick, button, pick.handles, nil, function(hit)
            FocusSetting(ui, hit.layer)
        end) then FocusSetting(ui, layer) end
    end)
    if M.AddTooltip then M.AddTooltip(button, layer.label, "Open settings") end
    BindHover(button, ui, SelfTarget)
    BindMove(button, ui)
    return button
end

local function BuildTargets(frame, ui, hand)
    local level = frame.Bar:GetFrameLevel()
    frame.Text:SetFrameLevel(level + 5)
    local targets = {
        bar = HitTarget(frame.targets, ui, LAYERS[1], level + 2),
        background = HitTarget(frame.targets, ui, LAYERS[2], level + 1),
        title = HitTarget(frame.targets, ui, LAYERS[4], level + 6),
        time = HitTarget(frame.targets, ui, LAYERS[5], level + 7),
        borders = {},
    }
    targets.background:SetAllPoints(frame.Bar.Background)
    targets.time:SetPoint("LEFT", frame.Time, "LEFT")
    for i, edge in ipairs(BORDERS) do
        local button = HitTarget(frame.targets, ui, LAYERS[3], level)
        button:SetPoint(edge, frame, edge)
        button.guideAnchor = frame.PreviewBorder
        targets.borders[i] = button
    end
    if hand == "main" then
        targets.lane = HitTarget(frame.targets, ui, LAYERS[6], level + 4)
        targets.cue = HitTarget(frame.targets, ui, CUE, level + 8)
    end
    return targets
end

local function ShowTextTarget(button, text, width, height, visible)
    button:SetSize(math.max(1, width), height + 4)
    button:SetShown(visible and text:IsShown())
end

local function PaintLayers(ui, frame)
    local layers, available, cfg = ui.layerVisibility, ui.available, frame.config
    local targets, bar = frame.hitTargets, frame.Bar
    local lane = ui.samples.off.Lane
    local visible = frame:GetAlpha() > 0
    local hasBar = cfg.display == "bar"
    available.bar, available.background = hasBar, hasBar
    available.border = hasBar and cfg.borderSize > 0
    available.title, available.time = frame.Title:IsShown(), frame.Time:IsShown()
    available.lane = lane and lane:IsShown() or false

    bar:SetShown(available.bar and layers.bar)
    bar.Background:SetShown(available.background and layers.background)
    frame.PreviewBorder:SetShown(available.border and layers.border)
    frame.Title:SetShown(available.title and layers.title)
    frame.Time:SetShown(available.time and layers.time)
    if lane then lane:SetShown(available.lane and layers.lane) end

    local fill = bar:GetStatusBarTexture()
    if fill then targets.bar:SetAllPoints(fill) end
    targets.bar:SetShown(visible and fill ~= nil and bar:IsShown())
    targets.background:SetShown(visible and cfg.backgroundOpacity > 0 and bar.Background:IsShown())
    local edge = math.max(frame.inset, 4)
    for i, button in ipairs(targets.borders) do
        if i <= 2 then button:SetSize(cfg.width, edge) else button:SetSize(edge, cfg.height) end
        button:SetShown(visible and frame.PreviewBorder:IsShown())
    end
    if targets.lane then
        targets.cue:SetAllPoints(frame.Cue)
        targets.cue:SetShown(visible and frame.Cue:IsShown())
        if lane then targets.lane:SetAllPoints(lane) end
        targets.lane:SetShown(visible and lane and lane:IsShown() or false)
    end
    local side = frame.titleSide
    if targets.titleSide ~= side then
        if targets.titleSide then targets.title:ClearAllPoints() end
        targets.title:SetPoint(side, frame.Title, side)
        targets.titleSide = side
    end
    ShowTextTarget(targets.title, frame.Title, math.min(frame.Title:GetStringWidth(), frame.Title:GetWidth()), cfg.fontSize, visible)
    ShowTextTarget(targets.time, frame.Time, frame.Time:GetStringWidth(), cfg.fontSize, visible)
    for _, chip in ipairs(ui.layerButtons) do chip:Refresh() end
end


-- The shared selection bar's numeric fields follow the hand, even while the inspector shows another part.
local function RefreshAxes(ui)
    local editor, hand = ui.editor, ui.selected
    local map = editor.unitEditorWidgets or {}
    editor.unitEditorWidgets = map
    for _, key in ipairs(AXES) do
        local axis, setting = ui.axes[key], ui.fields[hand][key]
        local access = M.EditorSpecs.RowAccess(setting, hand)
        local edit = axis.edit
        if edit._msuf2Focused and edit.unit ~= hand then edit:ClearFocus() end
        if edit._msuf2CommandAction ~= access.command then
            edit._msuf2ControlSchema, edit._msuf2CommandAction = access.declaration, access.command
        end
        map[setting.key] = edit
        SB.ShowValue(axis, access.get(), true, edit._msuf2Focused and edit)
    end
end

local function BuildAxes(ui, reset)
    local box = ui.frame
    local bar = PixelLayoutRegion(CreateFrame("Frame", nil, box, "BackdropTemplate"))
    box._msuf2SelectionBar = bar
    H.ApplyPreviewChrome(bar, "sidebar", T)
    bar:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0)
    bar.label = T.Font(bar, "GameFontNormal", "Bar", T.colors.text, "body")
    bar.label:SetPoint("LEFT", bar, "LEFT", 10, 0)
    local provider = {}
    function provider.Commit(key, raw)
        if M.activeKey ~= "swingtimers" or not box:IsVisible() then return end
        local hand = ui.selected
        local setting = ui.fields[hand][key]
        local range, value = setting.spec.range, tonumber(raw)
        if value and hand == ui.editor.scope and not M.IsConfigCombatLocked() then
            value = math.max(range[1], math.min(range[2], math.floor(value + 0.5)))
            local access = M.EditorSpecs.RowAccess(setting, hand)
            if value ~= access.get() then access.write(value) end
        end
        RefreshAxes(ui)
    end
    function provider.Step(key, delta) provider.Commit(key, Swing.Get(ui.selected, key) + delta) end
    function provider.Tab(key, backwards)
        for i, field in ipairs(AXES) do
            if field == key then
                local edit = ui.axes[AXES[(i - 1 + (backwards and -1 or 1)) % #AXES + 1]].edit
                if edit:IsEnabled() then edit:SetFocus() edit:HighlightText() end
                return
            end
        end
    end
    for i, key in ipairs(AXES) do
        local edit, axis = SB.BuildAxis(box, bar, key, CAPTIONS[i], bar.label, 4, provider)
        ui.axes[key] = axis
        M.AddTooltip(edit, ui.fields[ui.selected][key].label, nil, { hook = true })
    end
    bar.resetButton = T.Button(bar, "Reset", 68, 22, { history = false })
    bar.resetButton:SetScript("OnClick", reset)
    ui.bar = bar
end

local function Layout(ui, width)
    if ui.layoutWidth == width then return end
    ui.layoutWidth = width
    local bar = ui.bar
    local cols = width >= 660 and 6 or width >= 330 and 3 or 2
    local showLabel = width >= 660 or width >= 390 and cols == 3
    bar.label:SetShown(showLabel)
    local start = showLabel and 50 or 4
    local gap = (width - start - 4) / cols
    local rows = 6 / cols
    bar:SetHeight(rows * 26 + 14)
    for i = 1, 6 do
        local axis = i == 6 and bar.resetButton or ui.axes[AXES[i]]
        axis:ClearAllPoints()
        axis:SetPoint("CENTER", bar, "TOPLEFT", start + ((i - 1) % cols + 0.5) * gap, -20 - 26 * math.floor((i - 1) / cols))
    end
    local x, y = 8, 39
    ui.showMe:SetShown(width >= 488)
    if width >= 488 then x = 70 end
    for _, button in ipairs(ui.sceneButtons) do
        if x + button:GetWidth() > width - 6 then x, y = 8, y + 26 end
        button:ClearAllPoints()
        button:SetPoint("BOTTOMLEFT", ui.canvas, "BOTTOMLEFT", x, y)
        x = x + button:GetWidth() + 4
    end
    ui.bottom = y + 32
    ui.rail:SetHeight(H.FlowLayerChips(ui.rail, ui.layerButtons, { width = math.max(140, width - 16), padY = 4 }) + 8)
end

local function Bounds(frame)
    local cfg = frame.config
    local left, right, bottom, top = -cfg.width / 2, cfg.width / 2, -cfg.height / 2, cfg.height / 2
    if frame.Title:IsShown() then bottom, top = math.min(bottom, -cfg.fontSize), math.max(top, cfg.fontSize) end
    if frame.Cue and frame.Cue:IsShown() then left = left - frame.Cue:GetWidth() - 2 end
    if frame.Time:IsShown() then
        local align = cfg.textAlign
        if align == "AUTO" then align = cfg.display == "text" and "CENTER" or "RIGHT" end
        local textWidth = frame.Time:GetStringWidth()
        local padding = cfg.display == "bar" and (align == "LEFT" and 5 or align == "RIGHT" and -5 or 0) or 0
        local anchor = align == "LEFT" and -cfg.width / 2 or align == "RIGHT" and right - textWidth or -textWidth / 2
        local x = cfg.textX + padding + anchor
        left, right = math.min(left, x), math.max(right, x + textWidth)
        bottom, top = math.min(bottom, cfg.textY - cfg.fontSize), math.max(top, cfg.textY + cfg.fontSize)
    end
    frame.span = math.max(-left, right) * 2
    frame.depth = math.max(-bottom, top) * 2
end

local function Fit(ui)
    local width, height = ui.frame:GetWidth(), ui.frame:GetHeight()
    if width < 100 then width = ui.editor.columns and ui.editor.columns.preview or 420 end
    Layout(ui, width)
    local margin = ui.rail:IsShown() and ui.rail:GetHeight() + 44 or 42
    local note = ui.offNote
    if note and note:IsShown() then
        if note.topMargin ~= margin then
            note.topMargin = margin
            note:ClearAllPoints()
            note:SetPoint("TOPLEFT", ui.canvas, "TOPLEFT", 24, -margin)
            note:SetPoint("TOPRIGHT", ui.canvas, "TOPRIGHT", -24, -margin)
        end
        margin = margin + note:GetHeight() + 8
    end
    local usable = math.max(48, height - ui.bar:GetHeight() - 6 - ui.bottom - margin)
    local span, depth = 1, 0
    for _, hand in ipairs(HANDS) do
        local frame = ui.samples[hand]
        Bounds(frame)
        local scale = frame.config.scale / 100
        span, depth = math.max(span, frame.span * scale), depth + frame.depth * scale
    end
    local factor = math.min(ui.zoom or 1.5, (width - 146) / span, (usable - 24) / depth)
    factor = math.max(0.01, factor)
    local y = margin + (usable - depth * factor - 24) / 2
    for _, hand in ipairs(HANDS) do
        local frame = ui.samples[hand]
        local scale = factor * frame.config.scale / 100
        local h = frame.depth * scale
        frame:SetScale(scale)
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", ui.canvas, "TOP", 0, -(y + h / 2) / scale)
        local name = frame.handButton
        name:ClearAllPoints()
        name:SetPoint("RIGHT", frame.Cue and frame.Cue:IsShown() and frame.Cue or frame, "LEFT", -9, 0)
        name:SetShown(hand ~= ui.selected)
        frame.selectButton:SetShown(hand ~= ui.selected)
        y = y + h + 12
    end
    ui.canvasHeight = usable
    local frame = ui.samples[ui.selected]
    ui.outline:ClearAllPoints()
    ui.outline:SetPoint("TOPLEFT", frame, "TOPLEFT", -4, 4)
    ui.outline:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 4, -4)
    ui.grip:SetShown(Swing.CanMove(ui.selected))
end

local function Scene(ui)
    local main, off, ranged = ui.samples.main, ui.samples.off, ui.samples.ranged
    off.Bar:SetValue(off.config.fill == "elapsed" and 0.35 or 0.65)
    off.Time:SetText("0.9")
    if off.Lane then off.Lane:SetValue(main.config.fill == "elapsed" and 0.35 or 0.65) end
    -- An idle ranged bar is empty; a number-only one keeps its number, or nothing of it would show.
    if ui.selected ~= "ranged" and ranged.config.display == "bar" then
        ranged.Bar:SetValue(0)
        ranged.Time:SetText("")
    end
    if ui.scene == "Waiting" then
        for _, frame in pairs(ui.samples) do
            frame.Bar:SetValue(0)
            frame.Time:SetText("0.0")
        end
        if off.Lane then off.Lane:SetValue(0) end
    elseif ui.scene == "Next swing" and main.config.display == "bar" and main.config.nextSwingCue then
        local cfg, attack = main.config, ui.attack
        local color = cfg.nextSwingAttackColors and cfg[attack.colorKey] or cfg.nextSwingColor
        main.Cue:SetTexture(M.GroupPreviewModel.MockSpellTexture(attack.id))
        main.Cue:Show()
        main.PreviewBorder:SetBackdropBorderColor(unpack(color))
        if cfg.nextSwingText then
            local name = cfg[attack.key]
            main.Title:SetText(name ~= "" and name or attack.name or tostring(attack.id))
            main.Title:SetTextColor(unpack(color))
            main.Title:SetShown(main.titleFits)
        end
    end
end

local function Paint(ui, showing)
    -- A newly shown parent can report IsVisible one frame late. Its OnShow still needs the first paint.
    if M.activeKey ~= "swingtimers" or showing ~= true and not ui.frame:IsVisible() then return end
    local hand = ui.editor.scope
    if ui.selected ~= hand then
        SetHover(ui)
        ui.selected, ui.frame.key = hand, hand
        ui.laneChip:SetShown(hand == "main")
        ui.layoutWidth = nil
    end
    Swing.PaintMenuPreview(ui.samples, ui.scene == "Out of range" and hand or nil)
    Scene(ui)
    for _, key in ipairs(HANDS) do
        local frame = ui.samples[key]
        frame:Show()
        if key ~= hand then frame.PreviewBorder:SetShown(frame.config.display == "bar" and frame.config.borderSize > 0) end
        frame.targets:SetShown(key == hand)
    end
    PaintLayers(ui, ui.samples[hand])
    local on = Swing.GetEnabled() == true
    ui.offNote:SetShown(not on)
    Fit(ui)
    RefreshGuide(ui)
    RefreshAxes(ui)
    ui.editor.inspector:SetAlpha(on and 1 or 0.48)
    -- PaintMenuPreview set each bar's own opacity just now.
    if not on then
        for _, frame in pairs(ui.samples) do frame:SetAlpha(frame:GetAlpha() * 0.35) end
    end
    M.Widgets.SetControlEnabled(ui.drag, on)
    for i, button in ipairs(ui.sceneButtons) do button:MSUF2RefreshPreviewPill(SCENES[i] == ui.scene) end
end

local function BuildTools(ui)
    local canvas = ui.canvas
    local function Tool(text, width, nextButton, click)
        local button = T.Button(canvas, text, width, 22, { history = false, noSearch = true })
        T.FitButtonWidth(button, width)
        if nextButton then
            button:SetPoint("RIGHT", nextButton, "LEFT", -4, 0)
        else
            button:SetPoint("TOPRIGHT", canvas, "TOPRIGHT", -10, -10)
        end
        button:SetScript("OnClick", click)
        return button
    end
    local fit = Tool("Fit", 52, nil, function() ui.zoom = nil ui.Paint() end)
    local plus = Tool("+", 36, fit, function() ui.zoom = math.min(4, (ui.zoom or 1.5) + 0.25) ui.Paint() end)
    Tool("-", 36, plus, function() ui.zoom = math.max(0.25, (ui.zoom or 1.5) - 0.25) ui.Paint() end)
    canvas:EnableMouse(true)
    canvas:SetScript("OnMouseUp", function(_, mouse)
        if mouse ~= "RightButton" then return end
        ui.rail:SetShown(not ui.rail:IsShown())
        ui.Paint()
    end)
    ui.showMe = T.Font(canvas, "GameFontHighlightSmall", "Show me", T.colors.muted, "control")
    ui.showMe:SetPoint("BOTTOMLEFT", canvas, "BOTTOMLEFT", 10, 44)
    for i, scene in ipairs(SCENES) do
        local button = T.Button(canvas, scene, 80, 22, { history = false, noSearch = true })
        H.StylePreviewPillButton(button, T, { fontField = "_msuf2Label" })
        T.FitButtonWidth(button, 60)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:SetScript("OnClick", function(_, mouse)
            if mouse == "RightButton" and scene == "Out of range" then FocusSetting(ui, RANGE)
            else ui.ShowScene(scene) end
        end)
        ui.sceneButtons[i] = button
    end
end

local function Outline(canvas, hover)
    local guide = PixelLayoutRegion(CreateFrame("Frame", nil, canvas, "BackdropTemplate"))
    guide:SetFrameLevel(canvas:GetFrameLevel() + 30)
    guide:EnableMouse(false)
    PixelLayoutRegion(guide, "SetBackdrop", { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    guide:SetBackdropColor(0.30, 0.58, 0.95, hover and 0.14 or 0)
    guide:SetBackdropBorderColor(unpack(hover and T.colors.muted or T.colors.accent))
    guide:Hide()
    return guide
end

-- The four-way arrow beside the selected sample shows that it can be dragged, and drags it too.
local function BuildGrip(ui)
    local grip = PixelLayoutRegion(CreateFrame("Button", nil, ui.canvas))
    grip:SetSize(24, 24)
    grip:SetPoint("LEFT", ui.outline, "RIGHT", 4, 0)
    grip:SetFrameLevel(ui.outline:GetFrameLevel() + 1)
    local icon = PixelLayoutRegion(grip:CreateTexture(nil, "ARTWORK"))
    icon:SetTexture("Interface\\Cursor\\UI-Cursor-Move")
    icon:SetAllPoints()
    if M.AddTooltip then M.AddTooltip(grip, "Move on screen") end
    BindMove(grip, ui)
    return grip
end

function Preview.Build(editor, parent, fields, labels, reset)
    M.EditorShell.PreviewHeight(editor, 370)
    local box = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    local canvas = PixelLayoutRegion(CreateFrame("Frame", nil, box, "BackdropTemplate"))
    local rail = PixelLayoutRegion(CreateFrame("Frame", nil, canvas, "BackdropTemplate"))
    rail:SetPoint("TOPLEFT", canvas, "TOPLEFT", 8, -38)
    rail:SetPoint("TOPRIGHT", canvas, "TOPRIGHT", -8, -38)
    H.ApplyPreviewLayerRail(rail)
    rail:Hide()
    canvas:SetClipsChildren(true)
    H.ApplyPreviewChrome(canvas, "canvas", T)
    local attacks = Swing.CueAttacks()
    local ui = { editor = editor, frame = box, canvas = canvas, hintParent = canvas, rail = rail,
        fields = fields, axes = {}, selected = editor.scope,
        samples = {}, layerButtons = {}, layerVisibility = {}, available = { guides = true }, sceneButtons = {},
        guide = Outline(canvas, true), outline = Outline(canvas), scene = "Fighting", attack = attacks[1] }
    box.key = ui.selected
    ui.outline:Show()
    ui.grip = BuildGrip(ui)
    ui.pick = { host = canvas, handles = {}, pickScope = function() return ui.selected end,
        pickFocus = function(hit) SetHover(ui, canvas, hit) end }
    function ui.Paint(showing) Paint(ui, showing) end
    -- The list's hover takes the pointer's guide with ui as its source, so leaving clears only its own.
    function ui.HoverPart(partKey, entering)
        local key = entering and PART_LAYER[partKey]
        local target = key and HoverLayerTarget(ui, key)
        if target then SetHover(ui, ui, target)
        elseif ui.hoverSource == ui then SetHover(ui) end
    end
    function ui.ShowScene(scene, id)
        if id then
            for _, attack in ipairs(attacks) do if attack.id == tonumber(id) then ui.attack = attack end end
        end
        ui.scene = scene
        ui.Paint()
    end
    function ui.SetRangePreview(hand, value)
        if hand == ui.selected then ui.ShowScene(value and "Out of range" or "Fighting") end
    end
    for _, hand in ipairs(HANDS) do
        local sample = Swing.CreateMenuPreview(canvas, hand)
        sample.targets = PixelLayoutRegion(CreateFrame("Frame", nil, sample))
        sample.targets:SetAllPoints()
        sample.hitTargets = BuildTargets(sample, ui, hand)
        local function Select()
            if not M.BlockCombatAction() then editor:SetScope(hand) end
        end
        sample.selectButton = CreateFrame("Button", nil, sample)
        sample.selectButton:SetAllPoints()
        sample.selectButton:SetScript("OnClick", Select)
        BindMove(sample.selectButton, ui, hand)
        sample.handButton = T.Button(canvas, labels[hand], 62, 20, { history = false, noSearch = true })
        sample.handButton:SetScript("OnClick", Select)
        ui.samples[hand] = sample
    end
    BuildLayers(ui, rail)
    ui.laneChip:SetShown(ui.selected == "main")
    BuildAxes(ui, reset)
    canvas:SetPoint("TOPLEFT", box, "TOPLEFT")
    canvas:SetPoint("BOTTOMRIGHT", ui.bar, "TOPRIGHT", 0, 6)
    BuildTools(ui)
    box:HookScript("OnHide", function()
        SetHover(ui)
        Swing.StopMove(true)
    end)
    box:HookScript("OnSizeChanged", function()
        if box:IsVisible() and ui.samples.main.config then Fit(ui) end
    end)
    return ui
end
