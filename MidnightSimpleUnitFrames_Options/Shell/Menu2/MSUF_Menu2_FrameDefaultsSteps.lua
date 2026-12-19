local _, MSUF = ...
local M = MSUF.MSUF2
local T, Tr = M.Theme, M.TranslateText
local Space, Heights = T.spacing, T.controlHeights
local Homes, Panels, Symbols = M.UnitEditorHomes, M.EditorShellPanels, M.PartSymbols
-- The All frames page as ten steps (FrameDefaultsStepsData, listed as homes by UnitEditorHomes). A step row shows its number, or a
-- check mark once the step was open and was left in any way (UnitEditorHomes.Place calls Leave), the step's symbol and its name;
-- the foot of a step leads to the step before and after it. What was done is the character's menu state (allFramesSteps), never
-- the profile. The Portrait step's first row is one row of tiles for two saved settings (Steps.Attach).
local Steps = {}
M.FrameDefaultsSteps = Steps

local function Done() return Homes.StateTable("allFramesSteps") end
function Steps.Leave(ui, home)
    Done()[home.key] = true
    -- A pick moves only the list's highlight (EditorShellPanels' List.Select): the row of the step left takes its check here.
    for _, row in ipairs(ui.listRows or {}) do
        if row.stepHome == home then Steps.PaintRow(row, home, row._msuf2Label) end
    end
end
function Steps.IsDone(key) return Done()[key] == true end

-- The step symbols (PartSymbols, shared with the parts lists), what a step sets as a picture, between the number and the name.
local NUMBER, SYMBOL = 20, 34
local SYMBOL_X, INDENT = 8 + NUMBER + SYMBOL / 2, 8 + NUMBER + SYMBOL + 6
-- A pooled list row: the step marks while it shows a step, none for a search hit or a heading. The check is made when a step is
-- first done. The name stands after the symbol and ends where the row's count goes; another row in its place gets the width back.
function Steps.PaintRow(row, home, label)
    local step = home and home.step
    if row.stepHome ~= home then
        row.stepHome, row.stepDone = home, nil
        if step and not row.stepNumber then
            row.stepNumber = T.Font(row, "GameFontHighlightSmall", "", T.colors.muted, "control")
            row.stepNumber:SetPoint("CENTER", row, "LEFT", 8 + NUMBER / 2, 0)
        end
        if step then
            row.stepNumber:SetText(tostring(step))
            label:ClearAllPoints()
            label:SetPoint("LEFT", row, "LEFT", INDENT, 0)
        elseif row.stepRoom then
            label:SetWidth(row.labelRoom or row.stepRoom)
            row.stepRoom = nil
        end
        Symbols.Paint(row, step and home.key, SYMBOL_X)
    end
    -- The list sets the room (EditorShellPanels' PaintListRow) before this paint; a step takes the symbol's place from it.
    if step and row.labelRoom and row.stepRoom ~= row.labelRoom then
        row.stepRoom = row.labelRoom
        label:SetWidth(math.max(40, row.labelRoom - (INDENT - 8)))
    end
    if not row.stepNumber then return end
    local done = step and Steps.IsDone(home.key) or false
    if row.stepDone ~= done then
        row.stepDone = done
        row.stepNumber:SetShown(step ~= nil and not done)
        if done and not row.stepCheck then
            local c = T.colors.ok
            row.stepCheck = row:CreateTexture(nil, "OVERLAY")
            row.stepCheck:SetTexture(T.media.checkTickMedium)
            row.stepCheck:SetSize(12, 12)
            row.stepCheck:SetPoint("CENTER", row.stepNumber, "CENTER", 0, 0)
            row.stepCheck:SetVertexColor(c[1], c[2], c[3], 1)
        end
        if row.stepCheck then row.stepCheck:SetShown(done) end
    end
end

local function Go(button)
    T.CommitFocusedInput()
    local ui = button.ui
    M.NavigateMenu(Homes.Open, ui, button.key)
    T.ScrollToTop(ui.inspectorPanel)
end
-- The foot of a step: "‹ <step before>" on the left, "<step after> ›" on the right.
function Steps.Foot(ui, home)
    local back, ahead
    for index, other in ipairs(ui.homes) do
        if other == home then back, ahead = ui.homes[index - 1], ui.homes[index + 1] end
    end
    local height = Heights.tab + Space.md
    local function Button(frame, target, text, point)
        local button = Panels.Button(frame, M.Format(text, Tr(target.label)), Go, 68)
        button.ui, button.key = ui, target.key
        button:SetPoint(point, frame, point, 0, 0)
        return button
    end
    local function Build(child)
        local frame = CreateFrame("Frame", nil, child)
        frame:SetHeight(height)
        frame.back = back and Button(frame, back, "‹ %s", "BOTTOMLEFT")
        frame.ahead = ahead and Button(frame, ahead, "%s ›", "BOTTOMRIGHT")
        return frame
    end
    -- The column's width follows the window layout (the six orders and the stacked one).
    local function Paint(frame) frame:SetWidth(ui.inspectWidth) end
    -- An action row (as the home's action strip): a fold of the last section above it never takes it along (EditorShellPanels).
    return { custom = { key = "steps:" .. home.key, height = height, build = Build, onPaint = Paint, actions = true } }
end

-- Portrait: Off, 2D, 3D and Class as one row of tiles, each a small frame (the portrait box beside a health bar, none for Off). Off
-- hides the portrait, a type shows it as that type: both saved settings in one undo step. Show portrait and Portrait type stay
-- settings (search, reason links, the part reset) that stand for the tiles: a search or a route to either lands on them.
local BAR = { { false, 62, 24, 0, 0, { 0, 0, 0 } }, { false, 60, 22, 0, 0, { .06, .07, .08 } }, { false, 42, 22, -9, 0, { .25, .6, .29 } } }
local function Mini(col, row)
    local shift, pieces = col and 12 or 0, {}
    for i, p in ipairs(BAR) do pieces[i] = { p[1], p[2], p[3], p[4] + shift, p[5], p[6] } end
    if col then
        pieces[4], pieces[5] = { false, 24, 24, -31, 0, { .35, .38, .42 } }, { false, 22, 22, -31, 0, { .17, .19, .21 } }
        pieces[6] = Symbols.Nav(col, row, -31)
    end
    return pieces
end
local MINI = { OFF = Mini(), ["2D"] = Mini(1, 0), ["3D"] = Mini(5, 1), CLASS = Mini(6, 4) }
local function PaintPortrait(tile, value)
    if tile.portraitPieces then return end
    tile.portraitPieces = {}
    Symbols.Draw(tile, tile.portraitPieces, MINI[value] or MINI["2D"], "TOP", 0, -Space.sm - 12)
end
-- A shape tile is the portrait's own mask; the shape's name is the tile's tip (and names its undo step).
local function PaintShape(tile, value)
    if tile.shapePieces then return end
    tile.shapePieces = {}
    local visuals = MSUF.UFVisuals
    local mask = visuals and visuals.PORTRAIT_MASKS[value]
    if not mask then return end
    Symbols.Draw(tile, tile.shapePieces, { { mask, 22, 22, 0, 0 } }, "CENTER", 0, 0)
    tile._msuf2Label:Hide()
    tile._msuf2Label._msuf2AlwaysHidden = true
    M.AddTooltip(tile, tile:GetText(), nil, { hook = true })
end
local PICK = "menu2.frame.defaults.shared.portrait.pick"
local function PortraitPick(mode, render)
    -- twins: the hidden rows whose widget the tiles are (UnitEditorHomes' TileGroup); originOf: the row whose All frames note the
    -- tiles show (UnitEditorRows.WireRefresh: the frames that differ). Its saved key is the switch's, the row it stands for first.
    local pick = { id = "portraitPick", kind = "dropdown", key = PICK, control = PICK, page = "frame_defaults", section = "frame_defaults",
        savedKey = mode.savedKey, label = "Portrait", group = "look", detailGroup = "Portrait", basicRank = 1, twins = { mode, render }, originOf = mode,
        tileOptions = { cols = 4, paint = PaintPortrait } }
    local values, Normalize = M.ValueTextPairs("OFF=Off|2D=2D|3D=3D|CLASS=Class"), MSUF.UF.Shared.NormalizePortraitRender
    M.EditorSpecs.AddRow(PICK, function()
        local function Access(field) return M.EditorSpecs.RowAccess(field, "all frames") end
        local row = { "dropdown", pick.id, "OFF", { pick.label, values },
            meta = M.ControlMeta("frame_defaults", "shared", pick.id, "setting", { historyScope = false }),
            setting = { keys = { mode.savedKey, render.savedKey } },
            get = function() return Access(mode).get() == true and Normalize(Access(render).get()) or "OFF" end,
            set = function(value)
                local shown, kind = Access(mode), Access(render)
                if value ~= "OFF" and kind.get() ~= value then kind.set(value) end
                if shown.get() ~= (value ~= "OFF") then shown.set(value ~= "OFF") end
            end,
            customSetReason = "One tile shows or hides the portrait and sets its type in one undo step." }
        return { kind = "dropdown", row = row, alwaysOn = true }
    end)
    mode.editorTwin, mode.revealAs, render.editorTwin, render.revealAs = pick, pick, pick, pick
    return pick
end
-- After FrameDefaults.Attach (UnitEditor's Parts): the portrait tiles after Show portrait, the shapes as pictures.
function Steps.Attach(parts)
    for _, part in ipairs(parts) do
        if part.key == "Portrait" then
            local settings, by, at = part.settings, {}, nil
            for i, s in ipairs(settings) do
                by[s.id or ""] = s
                if s.id == "portraitMode" then at = i end
            end
            table.insert(settings, at + 1, PortraitPick(by.portraitMode, by.portraitRender))
            by.portraitShape.tileOptions = { cols = 6, height = 44, paint = PaintShape }
            return
        end
    end
end
