local _, MSUF = ...
local M = MSUF.MSUF2
local T, Tr = M.Theme, M.TranslateText
local Space, Heights = T.spacing, T.controlHeights
local Homes, Panels, Symbols, Own = M.UnitEditorHomes, M.EditorShellPanels, M.PartSymbols, M.FrameDefaultsOwn
-- The All frames page as ten steps (FrameDefaultsStepsData, listed as homes by UnitEditorHomes). A step row shows its number, or a
-- check mark once the step was open and was left in any way (UnitEditorHomes.Place calls Leave), the step's symbol, its name and
-- the number of frames that keep their own values in it; the foot of a step leads to the step before and after it. What was done
-- is the character's menu state (allFramesSteps), never the profile. The Portrait step's first row is one row of tiles for two
-- saved settings (Steps.Attach).
local Steps = {}
M.FrameDefaultsSteps = Steps
local EMPTY = {}

local function Done() return Homes.StateTable("allFramesSteps") end
local function PaintRows(ui, home)
    for _, row in ipairs(ui.listRows or EMPTY) do
        if row.stepHome and (row.stepHome == home or not home) then Steps.PaintRow(row, row.stepHome, row._msuf2Label, ui) end
    end
end
function Steps.Leave(ui, home)
    Done()[home.key] = true
    -- A pick moves only the list's highlight (EditorShellPanels' List.Select): the row of the step left takes its check here.
    PaintRows(ui, home)
end
function Steps.IsDone(key) return Done()[key] == true end

------------------------------------------------------------------ own values
-- The frames that keep their own values (FrameDefaultsOwn), learned in timer slices after the page opened, never while it opens:
-- the step row's orange count, an open section's chips with "All the same", an orange mark on a row. A value not learned yet
-- shows what it showed last while the page stayed open; after the page opened, nothing until it is learned.
-- The rows of a step that frames can own, read once (the first warm reads them): all of them, and those of each section.
local function Lists(ui, home)
    local lists = home.ownLists
    if lists then return lists end
    lists = { all = {}, byId = {} }
    local seen, inSection, adapter = {}, {}, ui.mod.adapter
    for _, record in ipairs(Homes.Settings(ui, home)) do
        local s = record.setting
        local key = Own.Key(s)
        if key and adapter.IsAvailable(s, ui.scope) then
            if not seen[key] then seen[key], lists.all[#lists.all + 1] = true, s end
            local id = record.section.id
            local list, has = lists.byId[id], inSection[id]
            if not list then
                list, has = {}, {}
                lists.byId[id], inSection[id] = list, has
            end
            if not has[key] then has[key], list[#list + 1] = true, s end
        end
    end
    home.ownLists = lists
    return lists
end
-- A step whose rows are not read yet (the status catalog, FrameDefaults' DeferStatus) is learned last.
local function Deferred(home)
    for _, part in ipairs(home.parts) do
        if rawget(part, "settings") == nil then return true end
    end
    return false
end
local function Want(ui)
    if ui.ownTask and ui.ownTask.active or Own.Busy() then return end
    ui.ownWarm = ui.ownWarm or function() Steps.Warm(ui) end
    ui.ownTask = M.MenuTimer.After(0, ui.ownWarm)
end
-- A row's own frames as last shown (kept per Own.Key: twins share it); false while asked but not learned.
local function Seen(ui, s)
    local key = Own.Key(s)
    if not key then return EMPTY end
    local seen = ui.ownSeen or {}
    ui.ownSeen = seen
    local known = Own.Known(s)
    if known then seen[key] = known
    else
        if seen[key] == nil then seen[key] = false end
        Want(ui)
    end
    return seen[key] or EMPTY
end
local function Same(a, b)
    if #a ~= #b then return false end
    for i, frame in ipairs(a) do
        local other = b[i]
        if frame.scope ~= other.scope or frame.own ~= other.own or frame.total ~= other.total then return false end
    end
    return true
end
-- The frames in the editors' order with their names: the unit frames' tabs, then the group frames.
local names
local function Names()
    if names then return names end
    names = {}
    local at = 0
    for _, list in ipairs({ M.EditorShell.Module("unitframes").adapter.ScopeTabs(), M.GroupSpecs.SCOPE_VALUES }) do
        for _, entry in ipairs(list) do
            at = at + 1
            names[entry.value] = { at = at, text = entry.text }
        end
    end
    return names
end
local function Earlier(a, b) return Names()[a.scope].at < Names()[b.scope].at end
-- The own frames of a section's rows, each once: own / total add up over the rows it owns.
local function Merge(ui, list)
    local frames, by = {}, {}
    for _, s in ipairs(list) do
        for _, frame in ipairs(Seen(ui, s)) do
            local merged = by[frame.scope]
            if not merged then
                merged = { scope = frame.scope, own = 0, total = 0 }
                by[frame.scope], frames[#frames + 1] = merged, merged
            end
            merged.own, merged.total = merged.own + frame.own, merged.total + frame.total
        end
    end
    table.sort(frames, Earlier)
    return frames
end

-- After a step's own values were learned: the step rows show the counts, the column what changed in the open step (or any own
-- frame of it, when its rows were listed before the step's rows were read: ui.ownBlind).
local function Learned(ui)
    PaintRows(ui)
    if ui.sharedSample then ui.sharedSample:Learned() end
    local home = ui.homes.byKey[ui.homeKey or ""]
    local lists, seen, blind = home and home.ownLists, ui.ownSeen or EMPTY, ui.ownBlind == home
    for _, s in ipairs(lists and lists.all or EMPTY) do
        local was, now = seen[Own.Key(s)], Own.Known(s)
        if now and (blind and now[1] or was ~= nil and not Same(was or EMPTY, now)) then
            ui.ownBlind = nil
            Homes.Relist(ui)
            ui:RefreshSelection()
            break
        end
    end
    Want(ui)
end
-- One step at a time while the page stays open: the open step first, then the others in order.
function Steps.Warm(ui)
    if M.activeKey ~= ui.ctx.key or not ui.homes then return end
    local function Unknown(home) return home.step and Own.StepCount(Lists(ui, home).all) == nil end
    local pick = ui.homes.byKey[ui.homeKey or ""]
    if not (pick and Unknown(pick)) then
        pick = nil
        for pass = 1, 2 do
            for _, home in ipairs(ui.homes) do
                if not pick and Deferred(home) == (pass == 2) and Unknown(home) then pick = home end
            end
        end
    end
    if pick then Own.Warm(Lists(ui, pick).all, function() Learned(ui) end) end
end
-- The page hides: nothing is learned while it is closed, and what it showed is not kept for the next open.
function Steps.Stop(ui)
    if ui.ownTask then ui.ownTask:Cancel() end
    ui.ownTask, ui.ownSeen, ui.ownCounts, ui.ownBlind = nil, nil, nil, nil
    Own.Stop()
end
-- A row of the page wrote: its own frames are learned again.
Steps.Wrote = Want

-- An orange mark in a row's left inset while frames keep their own value of it (UnitEditorRows.WireRefresh).
function Steps.Mark(ui, holder, setting)
    local own = Seen(ui, setting)[1] ~= nil
    if own and not holder.ownMark then
        local c, Row = T.colors.warning, T.editorRow
        local mark = holder:CreateTexture(nil, "OVERLAY")
        mark:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
        mark:SetWidth(2)
        mark:SetPoint("TOPLEFT", holder, "TOPLEFT", -Row.inset, -Row.pad)
        mark:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", -Row.inset, Row.pad)
        holder.ownMark = mark
    end
    if holder.ownMark then holder.ownMark:SetShown(own) end
end

-- A chip brings its frame's own values of the section back to All frames, "All the same" every frame's: one undo step each.
local function Release(ui, list, scope)
    if not Own.Release(list, scope) then return end
    -- Learned again at once, so the refresh shows the frames released.
    for _, s in ipairs(list) do Own.Frames(s) end
    ui:RefreshSelection()
    if ui.sharedSample then ui.sharedSample:RequestRefresh() end
    PaintRows(ui)
end
local function HideTip(button)
    if GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == button then GameTooltip:Hide() end
end
local function ChipClick(button)
    HideTip(button)
    Release(button.ui, button.list, button.scope)
end
-- Describe the affected rows on hover only, using the same snapshot that painted the chips.
local function ReleaseTip(button)
    local lines, seen = { button:GetText(), button.part }, button.ui.ownSeen or EMPTY
    for _, setting in ipairs(button.list) do
        for _, frame in ipairs(seen[Own.Key(setting)] or EMPTY) do
            if not button.scope or frame.scope == button.scope then
                lines[#lines + 1] = setting.localizedLabel and setting.label or Tr(setting.label)
                break
            end
        end
    end
    return table.concat(lines, "\n")
end
local ICON_SPACE = 15
local function ReturnButton(button)
    local icon, color = button:CreateTexture(nil, "ARTWORK"), T.colors.warning
    icon:SetTexture(T.media.historyUndo)
    icon:SetDesaturated(true)
    icon:SetVertexColor(color[1], color[2], color[3])
    icon:SetSize(12, 12)
    icon:SetPoint("LEFT", button, "LEFT", Space.xs, 0)
    local label = button._msuf2Label
    label:ClearAllPoints()
    label:SetPoint("LEFT", icon, "RIGHT", 3, 0)
    label:SetPoint("RIGHT", button, "RIGHT", -Space.xs, 0)
    M.AddTooltip(button, "Use All frames", ReleaseTip, { hook = true })
    button:HookScript("OnHide", HideTip)
end
local function BuildOwn(child)
    local frame = CreateFrame("Frame", nil, child)
    frame.chips = {}
    frame.same = Panels.Button(frame, "All the same", ChipClick, 68)
    frame.sameWidth = frame.same:GetWidth() + ICON_SPACE
    ReturnButton(frame.same)
    return frame
end
-- Only the first line shares its width with the button. Even the first chip may need a new line.
local function LayoutOwn(frame, ui, list, frames)
    local width = ui.inspectWidth
    if frame.frames == frames and frame.width == width then return end
    frame.frames, frame.width = frames, width
    local same, chips, gap = frame.same, frame.chips, Space.xs
    same.ui, same.list = ui, list
    same:SetWidth(math.min(width, frame.sameWidth))
    local room = width - same:GetWidth() - Space.sm
    local x, y, height = 0, 0, 0
    for i, own in ipairs(frames) do
        local chip = chips[i]
        if not chip then
            chip = M.EditorTiles.Chip(frame, "")
            chip._msuf2LabelColor = T.colors.warning
            chip:SetScript("OnClick", ChipClick)
            ReturnButton(chip)
            chips[i] = chip
        end
        chip.ui, chip.list, chip.scope = ui, list, own.scope
        chip.part = own.own < own.total and M.Format("%d of %d", own.own, own.total) or nil
        chip:SetText(Names()[own.scope].text)
        chip:RefreshVisual()
        local w, h = math.min(width, T.MeasureTabWidth(chip:GetText(), 56, chip._msuf2Label) + ICON_SPACE), chip:GetHeight()
        if x + w > room then x, y, room = 0, y + h + gap, width end
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
        chip:SetWidth(w)
        chip:Show()
        x, height = x + w + gap, y + h
    end
    for i = #frames + 1, #chips do chips[i]:Hide() end
    same:ClearAllPoints()
    same:SetPoint("RIGHT", frame, "TOPRIGHT", 0, -chips[1]:GetHeight() / 2)
    frame:SetSize(width, height)
end
-- After an open section's rows (UnitEditorHomes' Build): its own frames, when it has any.
function Steps.Own(ui, home, section, entries)
    local lists = home.ownLists
    if not lists then
        ui.ownBlind = home
        return Want(ui)
    end
    local list = lists.byId[section.id]
    local frames = list and Merge(ui, list)
    if not (frames and frames[1]) then return end
    entries[#entries + 1] = { custom = { key = "ownframes:" .. section.id, height = Heights.tab + Space.md, build = BuildOwn,
        onPaint = function(frame) LayoutOwn(frame, ui, list, frames) end } }
end
-- The count on a step row: learned, else the last one shown while the page stayed open.
local function Count(ui, home)
    local counts = ui.ownCounts or {}
    ui.ownCounts = counts
    local count = home.ownLists and Own.StepCount(home.ownLists.all)
    if count then counts[home] = count else Want(ui) end
    return counts[home]
end

-- The step symbols (PartSymbols, shared with the parts lists), what a step sets as a picture, between the number and the name:
-- PartSymbols.PaintListRow paints them at SYMBOL_X.
local NUMBER, SYMBOL = 20, Symbols.COLUMN
local INDENT = 8 + NUMBER + SYMBOL + 6
Steps.SYMBOL_X = 8 + NUMBER + SYMBOL / 2
-- A pooled list row: the step marks while it shows a step, none for a search hit or a heading. The check is made when a step is
-- first done. The name stands after the symbol and ends 36 px before the row's right edge, where the count of own frames goes;
-- another row in its place gets the width back.
function Steps.PaintRow(row, home, label, ui)
    local step = home and home.step
    local count = step and Count(ui, home)
    count = count and count > 0 and count or nil
    if count and not row.stepCount then
        row.stepCount = T.Font(row, "GameFontHighlightSmall", "", T.colors.warning, "control")
        row.stepCount:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    end
    if row.stepCount then
        if count and row.ownCount ~= count then row.stepCount:SetText(tostring(count)) end
        row.ownCount = count
        row.stepCount:SetShown(count ~= nil)
    end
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
-- The portrait at x beside, off or on a bar of width w at barX: a frame page's side and placement.
local function PlacedMini(x, barX, w)
    local fill = math.floor(w * .7)
    return { { false, w + 2, 24, barX, 0, { 0, 0, 0 } }, { false, w, 22, barX, 0, { .06, .07, .08 } },
        { false, fill, 22, barX - (w - fill) / 2, 0, { .25, .6, .29 } }, { false, 24, 24, x, 0, { .35, .38, .42 } },
        { false, 22, 22, x, 0, { .17, .19, .21 } }, Symbols.Nav(1, 0, x) }
end
local PLACED = { LEFT = PlacedMini(-25, 12, 48), RIGHT = PlacedMini(25, -12, 48), ATTACHED = PlacedMini(-25, 12, 48),
    DETACHED = PlacedMini(-32, 14, 48), OVERLAY = PlacedMini(-13, 0, 50) }
local function PaintPlaced(tile, value)
    if tile.portraitPieces then return end
    tile.portraitPieces = {}
    Symbols.Draw(tile, tile.portraitPieces, PLACED[value], "TOP", 0, -Space.sm - 12)
end
local GOLD = { .86, .68, .28 }
-- A shape tile is the portrait's own mask; the shape's name is the tile's tip (and names its undo step).
local function PaintShape(tile, value)
    if tile.shapePieces then return end
    tile.shapePieces = {}
    local visuals = MSUF.UFVisuals
    local masks = visuals and visuals.PORTRAIT_MASKS
    local ring = masks and value == "BLIZZARD"
    local mask = masks and masks[ring and "CIRCLE" or value]
    if not mask then return end
    local pieces = { { mask, 22, 22, 0, 0, ring and GOLD or nil } }
    -- The Blizzard ring: gold around the round picture.
    if ring then pieces[2] = { mask, 15, 15, 0, 0, { .17, .19, .21 } } end
    Symbols.Draw(tile, tile.shapePieces, pieces, "CENTER", 0, 0)
    tile._msuf2Label:Hide()
    tile._msuf2Label._msuf2AlwaysHidden = true
    M.AddTooltip(tile, tile:GetText(), nil, { hook = true })
end
local PICK = "menu2.frame.defaults.shared.portrait.pick"
local function PortraitPick(mode, render)
    -- twins: the hidden rows whose widget the tiles are (UnitEditorHomes' TileGroup). Its saved key is the switch's, the row it
    -- stands for first.
    local pick = { id = "portraitPick", kind = "dropdown", key = PICK, control = PICK, page = "frame_defaults", section = "frame_defaults",
        savedKey = mode.savedKey, label = "Portrait", group = "look", detailGroup = "Portrait", basicRank = 1, twins = { mode, render },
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
-- A frame page's portrait choices as the same pictures: type, shape, side and placement stay their own settings.
local UNIT_TILES = {
    portraitrender = { cols = 3, names = { ["2D"] = "2D", ["3D"] = "3D", CLASS = "Class" }, paint = PaintPortrait },
    portraitshape = { cols = 5, height = 44, paint = PaintShape },
    position = { cols = 2, paint = PaintPlaced },
    -- Leave two caption lines below the miniature, e.g. "An Leiste angedockt".
    portraitplacement = { cols = 3, height = 90, paint = PaintPlaced },
}
function Steps.AttachUnit(parts)
    for _, part in ipairs(parts) do
        for _, s in ipairs(part.key == "Portrait" and part.settings or {}) do
            s.tileOptions = UNIT_TILES[(s.control or ""):match("%.unit%.portrait%.([%w]+)$") or ""]
        end
    end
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
