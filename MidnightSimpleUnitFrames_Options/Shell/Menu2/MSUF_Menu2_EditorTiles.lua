local _, MSUF = ...
local M = MSUF.MSUF2
local W, T = M.Widgets, M.Theme
local Space, Row = T.spacing, T.editorRow

-- Picture tiles, chips, icon tiles and the group buff filter of the settings editor. A tile is the bound control of its
-- setting: the editor's own row builder (adapter.BuildRow -> EditorSpecRows.Build) builds the row with a face that draws the
-- control as a tile, so the control id, schema row, setter, gate, reason, undo step and search reveal stay the row's own.
--   holder = M.EditorTiles.BuildGroup(parent, ui, settings, width, style)
-- returns one frame for a whole section: holder.widgets[setting.key] is the bound control of every setting handed in, the frame
-- has its height, and holder:RefreshEditorRow() refreshes it as every editor row does. style: color, texture, pick, chips, icons,
-- groupfilter.
local Tiles = {}
M.EditorTiles = Tiles

local GAP, PAD, SINGLE = Space.xs, Row.pad, Row.single
local TILE_H, TEXT_TILE_H, CHIP_H, ART_H = 76, 36, 34, 24
local ICON_TILE_H = 84 -- icon, padding and a two-line caption
local WHITE = "Interface\\Buttons\\WHITE8x8"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

-- ---------------------------------------------------------------------------------------------------------------
-- Tile parts
-- ---------------------------------------------------------------------------------------------------------------

-- A choice button with its name at the bottom and room for a picture above it.
local function Tile(parent, text, height, deferVisual)
    local role = height == CHIP_H and "control" or "editorTile"
    local tile = T.Button(parent, text or "", 80, height, { history = false, noSearch = true, tab = true, fontRole = role, deferVisual = deferVisual })
    tile._msuf2Picture = true
    local label = tile._msuf2Label
    label:ClearAllPoints()
    label:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", Space.xs, Space.sm)
    label:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -Space.xs, Space.sm)
    label:SetWordWrap(true)
    return tile
end
Tiles.Picture = Tile
-- Anchor a real text width. On small grids the font can clip long single lines even with word wrap on.
local function TwoLineCaption(tile, text, width)
    local label = tile._msuf2Label
    local usable = width - 2 * Space.xs
    label:ClearAllPoints()
    label:SetPoint("BOTTOM", tile, "BOTTOM", 0, Space.xs)
    label:SetSize(usable, 40)
    label:SetJustifyV("BOTTOM")
    label:SetWordWrap(true)
    if label.SetNonSpaceWrap then label:SetNonSpaceWrap(true) end
    T.SetTranslatedText(label, text)
    if T.MeasureTabWidth(text, 0, label) <= width then return end
    local split, best
    for at in text:gmatch("() ") do
        local score = math.abs(#text + 1 - 2 * at)
        if not best or score < best then split, best = at, score end
    end
    if split then T.SetTranslatedText(label, text:sub(1, split - 1) .. "\n" .. text:sub(split + 1)) end
end
-- A visual part of a bound control: no catalog record of its own, and its hover says why the control is greyed.
local function Part(part, owner)
    M.MarkRuntimeControlComponent(part, owner)
    part._msuf2ReasonOwner = owner
    if part.SetMotionScriptsWhileDisabled then part:SetMotionScriptsWhileDisabled(true) end
    part:HookScript("OnEnter", W.ShowDisabledReason)
    part:HookScript("OnLeave", W.HideDisabledReason)
end
-- The label the old row carried, kept hidden: history and undo name the step with it.
local function HiddenLabel(owner, label, field)
    local fs = T.Font(owner, "GameFontHighlightSmall", label or "", T.colors.text, "control")
    fs:Hide()
    fs._msuf2AlwaysHidden = true
    owner[field] = fs
    return fs
end
local function Texture(parent, layer)
    local tex = parent:CreateTexture(nil, layer or "ARTWORK")
    tex:SetTexture(WHITE)
    return tex
end
-- A row of spell icons centred on the tile's top (the group preview's own icon lookup).
local ICON_PATHS = {
    [871] = "Ability_Warrior_ShieldWall", [6673] = "Ability_Warrior_BattleShout", [1126] = "Spell_Nature_Regeneration",
    [21562] = "Spell_Holy_WordFortitude", [642] = "Spell_Holy_DivineIntervention", [102342] = "Spell_Nature_StoneClawTotem",
    [33206] = "Spell_Holy_PainSupression", [2825] = "Spell_Nature_BloodLust", [774] = "Spell_Nature_Rejuvenation",
    [6940] = "Spell_Holy_SealOfSacrifice", [47788] = "Spell_Holy_GuardianSpirit", [10060] = "Spell_Holy_PowerInfusion",
    [589] = "Spell_Shadow_ShadowWordPain", [172] = "Spell_Shadow_AbominationExplosion", [118] = "Spell_Nature_Polymorph",
    [8122] = "Spell_Shadow_PsychicScream", [980] = "Spell_Shadow_CurseOfSargeras", [853] = "Spell_Holy_SealOfMight",
    [6788] = "Spell_Holy_AshesToAshes", [740] = "Spell_Nature_Tranquility", [12042] = "Spell_Nature_Lightning",
    [1459] = "Spell_Holy_MagicalSentry", [1022] = "Spell_Holy_SealOfProtection", [22812] = "Spell_Nature_StoneClawTotem",
    [527] = "Spell_Holy_DispelMagic", [4987] = "Spell_Holy_Renew", [88423] = "Spell_Nature_RemoveCurse",
    [2782] = "Spell_Nature_NullifyPoison", [475] = "Spell_Nature_RemoveCurse", [370] = "Spell_Nature_Purge",
    [30449] = "Spell_Arcane_Arcane02", [17] = "Spell_Holy_PowerWordShield", [139] = "Spell_Holy_Renew",
    [526] = "Spell_Nature_NullifyPoison", [77130] = "Spell_Nature_RemoveCurse", [115450] = "Spell_Holy_DispelMagic",
    [360823] = "Spell_Nature_RemoveCurse", [19740] = "Spell_Holy_FistOfJustice",
}
local function SpellIcons(tile, spells, size, anchor, x, y)
    local total = #spells * size + (#spells - 1) * 2
    for i, spell in ipairs(spells) do
        local icon = tile:CreateTexture(nil, "ARTWORK")
        icon:SetSize(size, size)
        local art = spell and M.GroupPreviewModel.MockSpellTexture(spell)
        if (not art or art == QUESTION or art == 134400) and ICON_PATHS[spell] then art = "Interface\\Icons\\" .. ICON_PATHS[spell] end
        icon:SetTexture(art or QUESTION)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local left = anchor == "TOP" and -total / 2 or 0
        icon:SetPoint(anchor == "TOP" and "TOPLEFT" or "LEFT", tile, anchor, left + x + (i - 1) * (size + 2), y)
    end
end
-- Grid cells: how many columns of at least `least` fit, and how wide each is.
local function Columns(width, least, most)
    local cols = math.max(1, math.min(most or 99, math.floor((width + GAP) / (least + GAP))))
    return cols, (width - GAP * (cols - 1)) / cols
end
local function Place(frame, holder, x, y, w, h)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -y)
    frame:SetSize(w, h)
end
local function Caption(holder, text)
    local fs = T.Font(holder, "GameFontHighlightSmall", text, T.colors.title, "editorSection")
    fs:SetJustifyH("LEFT")
    return fs
end

-- ---------------------------------------------------------------------------------------------------------------
-- Faces: the controls a tile row binds (EditorSpecRows ValueRow calls face(row, kind, label, traits, width, invoke, Active)).
-- ---------------------------------------------------------------------------------------------------------------

-- One of N values as tiles: the bound segment or dropdown. opts: order (values first and in this order; any other value of the
-- control follows, so every saved value stays reachable), names, cols, follow, height, paint(tile, value) for the picture.
-- follow: the value that follows All frames has no tile (the group's All frames button sets it); while the row holds it, the
-- tile of the value All frames uses is lit.
local function ChoiceFace(opts)
    return function(row, kind, label, traits, width, invoke)
        if kind ~= "segment" and kind ~= "dropdown" then return end
        local values = traits.values
        if type(values) == "function" then values = invoke and invoke(values) or values() end
        -- More choices than the layout holds (a media list) stay the row's own dropdown.
        if type(values) ~= "table" or opts.max and #values > opts.max then return end
        local widget = CreateFrame("Frame", nil, row)
        widget._msuf2ControlKind, widget._msuf2TileFace, widget.values, widget.buttons = kind, true, values, {}
        HiddenLabel(widget, label, "_msuf2Title")
        -- Values match in any case: a group's bar mode saves "CLASS" where a unit frame's saves "class".
        local function Key(value) return type(value) == "string" and value:lower() or value end
        local listed, ordered = {}, {}
        for _, value in ipairs(opts.order or {}) do
            for _, item in ipairs(values) do
                if Key(item.value) == value then ordered[#ordered + 1], listed[item] = item, true end
            end
        end
        for _, item in ipairs(values) do if not listed[item] then ordered[#ordered + 1] = item end end
        local height = opts.height or TILE_H
        for _, item in ipairs(ordered) do
            if not (opts.follow and Key(item.value) == opts.follow) then
                local name = opts.names and (opts.names[item.value] or opts.names[Key(item.value)])
                -- The first bound value paints both the choice and its sample.
                local tile = Tile(widget, name or item.text or tostring(item.value), height, true)
                tile._msuf2Value = item.value
                Part(tile, widget)
                -- A dropdown hands its pick to the binding; a segment's binding sets each button's click itself (BindSegment).
                tile:SetScript("OnClick", function(self)
                    if widget._msuf2OnOption then widget._msuf2OnOption(self._msuf2Value) end
                    if widget._msuf2OnValue then widget._msuf2OnValue(self._msuf2Value) end
                end)
                widget.buttons[#widget.buttons + 1] = tile
            end
        end
        function widget:SetOnValueChanged(fn) self._msuf2OnValue = fn end
        function widget:SetOnOptionSelected(fn) self._msuf2OnOption = fn end
        function widget:GetValue() return self.value end
        -- The tile's name for a value, as the dropdown's TextFor (an undo step names a pick with it).
        function widget:TextFor(value)
            for _, tile in ipairs(self.buttons) do
                if tile._msuf2Value == value then return tile:GetText() end
            end
        end
        function widget:SetValue(value)
            -- The sample can change while the choice stays put. Repaint only the selection surfaces that changed.
            local first = self.value == nil
            local cache = opts.follow and MSUF.UF.Config.GetSettingsCache()
            local inherited = cache and Key(value) == opts.follow and cache.barMode
            self.value = value
            for _, tile in ipairs(self.buttons) do
                local active = tile._msuf2Value == value
                if inherited then active = Key(tile._msuf2Value) == inherited end
                if first or tile._msuf2Active ~= active then tile:SetActive(active) end
                if opts.paint then opts.paint(tile, tile._msuf2Value, self, cache) end
            end
        end
        -- Two columns of tiles (opts.cols).
        local cols, cell = Columns(width, 0, opts.cols or 2)
        cell = (width - GAP * (cols - 1)) / cols
        local x, y = 0, 0
        for _, tile in ipairs(widget.buttons) do
            if x > 0 and x + cell > width + 0.5 then x, y = 0, y + height + GAP end
            Place(tile, widget, x, y, cell, height)
            x = x + cell + GAP
        end
        local tall = (x > 0 and y + height or y - GAP)
        widget:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -PAD)
        widget:SetSize(width, tall)
        row:SetHeight(tall + 2 * PAD)
        return widget
    end
end
Tiles.Choices = ChoiceFace

-- A switch drawn as two tiles (Icons / Bars): the bound toggle. pair = { off = { name, paint }, on = { name, paint } }.
local function PairFace(pair)
    return function(row, kind, label, _, width)
        if kind ~= "toggle" then return end
        local widget = CreateFrame("Button", nil, row)
        widget._msuf2ControlKind, widget._msuf2TileFace, widget.buttons = "toggle", true, {}
        HiddenLabel(widget, label, "_msuf2Label")
        local cell = (width - GAP) / 2
        for i, state in ipairs({ false, true }) do
            local side = state and pair.on or pair.off
            local tile = Tile(widget, side[1], 90)
            tile._msuf2Value = state
            Part(tile, widget)
            if side[2] then side[2](tile) end
            Place(tile, widget, (i - 1) * (cell + GAP), 0, cell, 90)
            tile:SetScript("OnClick", function(self)
                if self._msuf2Value ~= (widget:GetChecked() == true) then widget:Click() end
            end)
            widget.buttons[i] = tile
        end
        function widget:SetChecked(value)
            self.checked = value and true or false
            self.buttons[1]:SetActive(not self.checked)
            self.buttons[2]:SetActive(self.checked)
        end
        function widget:GetChecked() return self.checked end
        widget:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -PAD)
        widget:SetSize(width, 90)
        row:SetHeight(90 + 2 * PAD)
        return widget
    end
end

-- A chip: a tile one line tall with its name in the middle (a switch chip; All frames' own frames, FrameDefaultsSteps).
function Tiles.Chip(parent, text)
    local chip = Tile(parent, text, CHIP_H)
    chip._msuf2Label:ClearAllPoints()
    chip._msuf2Label:SetPoint("LEFT", chip, "LEFT", Space.xs, 0)
    chip._msuf2Label:SetPoint("RIGHT", chip, "RIGHT", -Space.xs, 0)
    chip._msuf2Label:SetWordWrap(false)
    return chip
end
-- A switch as a chip, or a switch as a tile with a picture (paint(tile)): the bound toggle is the button itself.
local function ChipFace(height, paint, name)
    return function(row, kind, label, _, width)
        if kind ~= "toggle" then return end
        local chip
        if not paint then
            chip = Tiles.Chip(row, name or label)
        else
            chip = Tile(row, name or label, height)
            HiddenLabel(chip, label, "_msuf2HistoryLabel")
            chip._msuf2EditorHistoryWidget = { _msuf2Label = chip._msuf2HistoryLabel }
            paint(chip)
        end
        chip._msuf2ControlKind, chip._msuf2TileFace = "toggle", true
        function chip:SetChecked(value)
            self.checked = value and true or false
            self:SetActive(self.checked)
        end
        function chip:GetChecked() return self.checked end
        Place(chip, row, 0, PAD, width, height)
        row:SetHeight(height + 2 * PAD)
        return chip
    end
end

-- A switch as a small check box on a status tile; the tile around it only selects (StatusTile).
local function CheckFace(row, kind, label)
    if kind ~= "toggle" then return end
    local check = W.ToggleAt(row, label, 0, 0)
    check._msuf2Label:Hide()
    check._msuf2Label._msuf2AlwaysHidden = true
    if check._msuf2LabelHit then
        check._msuf2LabelHit:Hide()
        check._msuf2LabelHit:EnableMouse(false)
        check._msuf2LabelHit = nil
    end
    if check._msuf2ToggleRowHover then
        check._msuf2ToggleRowHover:Hide()
        check._msuf2ToggleRowHover = nil
    end
    -- CreateControlLabelHit disabled mouse on the CheckButton itself; restore direct clicks on the box.
    check._msuf2UseProxyMouse = nil
    check:EnableMouse(true)
    check._msuf2TileFace = true
    return check
end

-- The "Only cast by me" switch: the bound toggle of one by-me filter, with its own words in front of it.
local function SwitchFace(row, kind, label, _, width)
    if kind ~= "toggle" then return end
    local switch = W.SwitchAt(row, label, 0, 0, 40, "HIDDEN")
    switch:ClearAllPoints()
    switch:SetPoint("RIGHT", row, "TOPRIGHT", 0, -SINGLE / 2)
    switch._msuf2TileFace = true
    local name = T.Font(row, "GameFontHighlightSmall", "Only cast by me", T.colors.text, "control")
    name:SetPoint("LEFT", row, "TOPLEFT", 0, -SINGLE / 2)
    name:SetJustifyH("LEFT")
    local note = T.Font(row, "GameFontHighlightSmall", "", T.colors.muted, "control")
    note:SetPoint("LEFT", name, "RIGHT", Space.sm, 0)
    note:SetPoint("RIGHT", switch, "LEFT", -Space.sm, 0)
    note:SetJustifyH("LEFT")
    note:SetWordWrap(false)
    switch._msuf2TileName, switch._msuf2TileNote = name, note
    row:SetHeight(SINGLE)
    row:SetWidth(width)
    return switch
end

-- A color as "Pick color": the swatch on the left opens the color picker; a shared color says so on the right.
local function SwatchFace(name, shared)
    return function(row, kind, label, traits, width, invoke, Active)
        if kind ~= "color" then return end
        local swatch = M.EditorRows.factories.color(row, label, traits, width, invoke, Active)
        swatch._msuf2Title:Hide()
        swatch._msuf2Title._msuf2AlwaysHidden = true
        swatch:ClearAllPoints()
        swatch:SetPoint("LEFT", row, "TOPLEFT", Space.sm, -SINGLE / 2)
        swatch._msuf2TileFace = true
        local text = T.Font(row, "GameFontHighlightSmall", name or label, T.colors.text, "control")
        text:SetPoint("LEFT", swatch, "RIGHT", Space.sm, 0)
        text:SetJustifyH("LEFT")
        if shared then
            local note = T.Font(row, "GameFontHighlightSmall", "Same on all frames", T.colors.muted, "control")
            note:SetPoint("RIGHT", row, "TOPRIGHT", -Space.sm, -SINGLE / 2)
            note:SetPoint("LEFT", text, "RIGHT", Space.sm, 0)
            note:SetJustifyH("RIGHT")
            note:SetWordWrap(false)
        end
        -- The whole line opens the picker, as the swatch does.
        local hit = CreateFrame("Button", nil, row)
        hit:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        hit:SetPoint("BOTTOMRIGHT", row, "TOPRIGHT", 0, -SINGLE)
        hit:SetFrameLevel(swatch:GetFrameLevel() - 1)
        Part(hit, swatch)
        hit:SetScript("OnClick", function() if swatch:IsEnabled() then swatch:Click("LeftButton") end end)
        swatch._msuf2TileHit = hit
        row:SetHeight(SINGLE)
        return swatch
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- The group
-- ---------------------------------------------------------------------------------------------------------------

local STYLES = {}
-- One row of the group: built by the editor's own row builder, with a face where the style draws the control as a tile.
local function Add(holder, setting, width, face, tile)
    local ui = holder.ui
    local widget, frame
    if face then
        widget, frame = M.UnitEditorRows.ScopedInvoker("editorRowFace", face)(ui.mod.adapter.BuildRow, holder, setting, ui, width)
    else
        widget, frame = ui.mod.adapter.BuildRow(holder, setting, ui, width)
    end
    frame = frame or widget
    -- A spec that keeps its own control (a button, a composite) stays a row.
    local entry = { setting = setting, widget = widget, frame = frame, tile = tile and widget and widget._msuf2TileFace and true or nil }
    holder.widgets[setting.key], holder.built[setting] = widget, true
    holder.entries[#holder.entries + 1] = entry
    if not entry.tile and frame then frame:HookScript("OnSizeChanged", function() if holder.laidOut then holder:Layout() end end) end
    return entry
end
-- A tile's reason line would stand inside the grid: the tile keeps its hover, and the group shows the first greyed tile's line once.
local function HideSelf(self) self:Hide() end
local function QuietTiles(holder)
    local first
    for _, entry in ipairs(holder.entries) do
        local link = entry.tile and entry.frame.needsLine
        if link then
            if not link.tileQuiet then
                link.tileQuiet = true
                link:HookScript("OnShow", HideSelf)
            end
            link:Hide()
            if not first and entry.frame:IsShown() and entry.widget._msuf2AppliedEnabled == false and link.needs then first = link end
        end
    end
    local note = holder.note
    if not first then
        if note then note:Hide() end
        return 0
    end
    if not note then
        note = CreateFrame("Button", nil, holder)
        note.text = T.Font(note, "GameFontHighlightSmall", "", T.colors.accent, "control")
        note.text:SetAllPoints(note)
        note.text:SetJustifyH("LEFT")
        note:SetScript("OnClick", function(self)
            local link = self.link
            if link and link.goal then link:GetScript("OnClick")(link) end
        end)
        holder.note = note
    end
    note.link = first
    T.SetTranslatedText(note.text, first.needs)
    note:EnableMouse(first.goal ~= nil)
    note:Show()
    return Row.needs + GAP
end
-- Normal rows stacked under the tiles from y on; returns the new bottom.
local function Stack(holder, y, list)
    for _, entry in ipairs(list) do
        local frame = entry.frame
        if frame and frame:IsShown() then
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -y)
            y = y + frame:GetHeight() + Row.gap
        end
    end
    return y
end
local function RefreshShown(holder, pass)
    for _, entry in ipairs(holder.entries) do
        local frame = entry.frame
        if frame and frame.RefreshEditorRow and entry.pass ~= pass and frame:IsShown() then
            entry.pass = pass
            frame:RefreshEditorRow()
        end
    end
end
-- A frame page's tile rows the frame owns (their state: UnitEditorOverrides.StyleActions) put the orange dot and the All frames
-- button of the group on the section's heading line, at the right where its dots leave room; a click brings back them all.
-- A row whose face kept its own control (a media list) carries its own. The status group also carries the settings the preview
-- holds (holder.held: an indicator's size, no row); its button sits on its own first caption line, no section heading is over it.
local function TileFrame(entry)
    local widget = entry.widget
    return widget and widget._msuf2TileFace and entry.frame
end
local function OwnTiles(holder)
    local own, live, entries, ui = nil, nil, holder.entries, holder.ui
    for i = 1, #entries do
        local frame = TileFrame(entries[i])
        if frame and frame.styleOwn and frame:IsShown() then own, live = true, live or frame.styleActionsShown end
    end
    if holder.held then
        for _, setting in ipairs(holder.held) do
            if M.FrameDefaultsOwn.Side(setting, M.EditorSpecs.ScopeOf(ui, setting)) then
                own, live = true, true
                M.UnitEditorHomes.NoteOwn(ui, setting)
            end
        end
    end
    local button = holder.ownBack
    if not own and not button then return end
    if not button then
        button = M.UnitEditorOverrides.AllFramesButton(holder, function()
            local list, scope = {}, nil
            for _, entry in ipairs(holder.entries) do
                local frame = TileFrame(entry)
                if frame and frame.styleActionsShown then list[#list + 1], scope = entry.setting, M.EditorSpecs.ScopeOf(ui, entry.setting) end
            end
            -- Own.Back takes the ones the frame owns.
            for _, setting in ipairs(holder.held or {}) do list[#list + 1], scope = setting, M.EditorSpecs.ScopeOf(ui, setting) end
            if scope and M.FrameDefaultsOwn.Back(list, scope) then ui:RefreshSelection() end
        end, nil, "Click: this frame follows All frames again.")
        -- The section's own heading keeps the left half of the line.
        M.UnitEditorOverrides.FitAllFramesButton(button, holder.width / 2)
        button:SetFrameLevel(holder:GetFrameLevel() + 8)
        if holder.captions then button:SetPoint("RIGHT", holder, "TOPRIGHT", 0, -Row.text / 2)
        else button:SetPoint("RIGHT", holder, "TOPRIGHT", -52, 30 - PAD) end
        holder.ownBack, holder.ownDot = button, M.UnitEditorOverrides.OwnDot(holder)
        holder.ownDot:SetPoint("RIGHT", button, "LEFT", -Space.xs, 0)
    end
    button:SetShown(live == true)
    holder.ownDot:SetShown(own == true)
end
-- The rows shown are read, then the group shows what they say (a mode picks its colors), and the rows that came into view are
-- read as well: a row hidden at the last refresh shows its current value and state, not the one it was built with.
local function Refresh(holder)
    local pass = (holder.pass or 0) + 1
    holder.pass = pass
    RefreshShown(holder, pass)
    if holder.Update then
        holder:Update()
        RefreshShown(holder, pass)
    end
    OwnTiles(holder)
    holder:Layout()
end
-- Where a setting's row starts inside the group: a search scrolls to it, not to the group's top (a Role icon's DPS switch).
local function OffsetOf(holder, key)
    local widget = holder.widgets[key]
    for _, entry in ipairs(holder.entries) do
        local frame = entry.frame
        if (entry.setting.key == key or widget and widget == entry.widget) and frame and frame:IsShown() then
            local _, relative, _, _, y = frame:GetPoint(1)
            if relative == holder then return -(y or 0) end
        end
    end
    return 0
end

function Tiles.BuildGroup(parent, ui, settings, width, style)
    local build = assert(STYLES[style], "unknown tile style " .. tostring(style))
    local holder = CreateFrame("Frame", nil, parent)
    M.EditorRows.MarkRow(holder, parent)
    holder:SetSize(width, 1)
    holder.ui, holder.width, holder.style, holder.widgets, holder.entries, holder.built = ui, width, style, {}, {}, {}
    holder.RefreshEditorRow = Refresh
    holder.OffsetOf = OffsetOf
    build(holder, settings, width)
    -- A setting the style draws no tile for is still a row of the group.
    for _, setting in ipairs(settings) do
        if not holder.built[setting] then holder.rest[#holder.rest + 1] = Add(holder, setting, width) end
    end
    holder.laidOut = true
    Refresh(holder)
    holder:SetScript("OnShow", Refresh)
    return holder
end
-- Each style fills holder.rest (rows after the tiles) and sets holder.Layout (and holder.Update, run before each layout).
local function RestLayout(holder, y)
    y = Stack(holder, y, holder.rest)
    holder:SetHeight(math.max(1, y - (y > 0 and Row.gap or 0)))
end

-- ---------------------------------------------------------------------------------------------------------------
-- color: the health color mode as tiles with a sample, then the color the mode uses.
-- ---------------------------------------------------------------------------------------------------------------

local MODE_NAMES = { class = "Class color", unified = "One color", dark = "Dark", gradient = "By health",
    healthclassic = "Green to red", classred = "Class to red" }
local MODE_ORDER = { "class", "unified", "dark", "gradient", "healthclassic", "classred" }
-- Use the same sample as the picture, including the selected party or raid member.
local function SampleClass(holder)
    if not holder then return "WARRIOR" end
    local ui, sample = holder.ui
    if ui.scope == "all frames" then
        sample = ui.sharedSample and ui.sharedSample.unit.sample
    elseif ui.mod.id == "groupframes" then
        sample = ui.groupBox and ui.groupBox._msufGFCellSample
    elseif ui.unitBox and ui.unitBox.key == ui.scope then
        sample = ui.unitBox._unitSample
    end
    local token = sample and sample.class
    if not MSUF.Util.IsSecret(token) and token then return token end
    local samples = MSUF.UF.UnitScene.SAMPLES
    return (samples[ui.scope] or samples.player).class or "WARRIOR"
end
local function Lower(value) return type(value) == "string" and value:lower() or value end
-- The mode a color row belongs to: the gradient stops, the dark tone, else the one color. A group's one health color row edits the
-- color of whichever of its modes is picked (Dark, One color, Custom: the provider's GroupHealthColorEditable).
local GROUP_COLOR_MODES = { dark = true, unified = true, custom = true }
local function ModeOf(setting)
    local key = setting.savedKey or ""
    if key:find("healthGradient", 1, true) then return "gradient" end
    if key:find("gfDark", 1, true) then return "group" end
    if key:find("darkBar", 1, true) then return "dark" end
    if setting.kind == "color" then return "unified" end
end
local function SharedMode() return MSUF.UF.Config.GetSettingsCache().barMode end
local function AnchorBarLayers(s)
    s.rest:SetPoint("TOPRIGHT", s.fill, "TOPRIGHT")
    s.rest:SetPoint("BOTTOMRIGHT", s.fill, "BOTTOMRIGHT")
    s.rest:SetPoint("LEFT", s.fill, "RIGHT", -18, 0)
    s.low:SetPoint("TOPLEFT", s.fill, "TOPLEFT")
    s.low:SetPoint("BOTTOMRIGHT", s.fill, "BOTTOM")
    s.high:SetPoint("TOPLEFT", s.fill, "TOP")
    s.high:SetPoint("BOTTOMRIGHT", s.fill, "BOTTOMRIGHT")
end
local function SampleBars(tile)
    if tile.sample then return tile.sample end
    local s = { fill = Texture(tile), rest = Texture(tile), low = Texture(tile), high = Texture(tile) }
    s.fill:SetPoint("TOPLEFT", tile, "TOPLEFT", Space.sm, -Space.sm)
    s.fill:SetPoint("BOTTOMRIGHT", tile, "TOPRIGHT", -Space.sm, -Space.sm - ART_H)
    AnchorBarLayers(s)
    tile.sample = s
    return s
end
-- A group's own health colors: its channels, else the shared ones the group frames fall back to (Group_Config's
-- ApplyFixedBarColor: Dark and One color), else the defaults.
local GROUP_SAMPLE = { dark = { "gfDark", "darkBar", 0, 0, 0 }, unified = { "gfUnified", "unifiedBar", .10, .60, .90 },
    custom = { "healthCustom", nil, .20, .80, .20 } }
local function GroupRGB(conf, mode, cache)
    local spec = GROUP_SAMPLE[mode]
    local p, shared = spec[1], spec[2] and cache
    return tonumber(conf[p .. "R"]) or shared and tonumber(cache[spec[2] .. "R"]) or spec[3],
        tonumber(conf[p .. "G"]) or shared and tonumber(cache[spec[2] .. "G"]) or spec[4],
        tonumber(conf[p .. "B"]) or shared and tonumber(cache[spec[2] .. "B"]) or spec[5]
end
-- A gradient stop: the group's own channel, else the shared one.
local function Stop(conf, cache, key) return conf and tonumber(conf[key]) or cache[key] end
local function PaintMode(tile, value, widget, cache)
    cache = cache or MSUF.UF.Config.GetSettingsCache()
    local mode = Lower(value)
    local inherited = mode == "global"
    if inherited then mode = cache.barMode end
    local s = SampleBars(tile)
    local holder = widget and widget._msuf2TileHolder
    -- Group_Config inherits fixed colors with the mode, but still uses the group's gradient stops.
    local conf = holder and holder.ui.mod.id == "groupframes"
        and (not inherited or mode ~= "dark" and mode ~= "unified")
        and MSUF_DB and MSUF_DB["gf_" .. tostring(holder.ui.scope)] or nil
    local preset = mode == "healthclassic" or mode == "classred"
    local gradient = preset or mode == "gradient"
    s.fill:SetShown(not gradient)
    s.rest:SetShown(mode == "dark")
    s.low:SetShown(gradient)
    s.high:SetShown(gradient)
    if preset then
        local class = mode == "classred" and SampleClass(holder) or nil
        if class and widget then widget._msuf2SampleClass = class end
        local p = MSUF.UFBarTextCommon.HealthBarPalette(mode, class)
        local mid = CreateColor(p.gradientMidR, p.gradientMidG, p.gradientMidB, 1)
        s.low:SetGradient("HORIZONTAL", CreateColor(p.gradientLowR, p.gradientLowG, p.gradientLowB, 1), mid)
        s.high:SetGradient("HORIZONTAL", mid, CreateColor(p.gradientHighR, p.gradientHighG, p.gradientHighB, 1))
    elseif gradient then
        local function C(stop)
            local key = "healthGradient" .. stop
            return CreateColor(Stop(conf, cache, key .. "R"), Stop(conf, cache, key .. "G"), Stop(conf, cache, key .. "B"), 1)
        end
        s.low:SetGradient("HORIZONTAL", C("Low"), C("Mid"))
        s.high:SetGradient("HORIZONTAL", C("Mid"), C("High"))
    elseif mode == "dark" then
        local r, g, b = cache.darkBarR, cache.darkBarG, cache.darkBarB
        if conf then r, g, b = GroupRGB(conf, "dark", cache) end
        s.fill:SetVertexColor(r, g, b, 1)
        s.rest:SetVertexColor(r * 0.5, g * 0.5, b * 0.5, 1)
    elseif conf and (mode == "unified" or mode == "custom") then
        s.fill:SetVertexColor(GroupRGB(conf, mode, cache))
    elseif mode == "unified" or mode == "custom" then
        -- The frame's own color (its swatch when the group shows one, else its saved color), else the shared one.
        local swatch = widget and widget._msuf2TileUnified
        local own = not swatch and widget and widget._msuf2TileScope and M.EnsureDB()[widget._msuf2TileScope]
        if swatch then s.fill:SetVertexColor(swatch:GetRGB())
        elseif own and type(own.healthBarColorR) == "number" and type(own.healthBarColorG) == "number" and type(own.healthBarColorB) == "number" then
            s.fill:SetVertexColor(own.healthBarColorR, own.healthBarColorG, own.healthBarColorB, 1)
        else s.fill:SetVertexColor(cache.unifiedBarR, cache.unifiedBarG, cache.unifiedBarB, 1) end
    elseif holder then
        local class = SampleClass(holder)
        widget._msuf2SampleClass = class
        local r, g, b = MSUF.UF.Config.ClassColor(class)
        s.fill:SetVertexColor(r, g, b, 1)
    else
        s.fill:SetVertexColor(0.78, 0.61, 0.43, 1)
    end
end
Tiles.PaintMode = PaintMode
local MODE_FACE = ChoiceFace({ order = MODE_ORDER, names = MODE_NAMES, follow = "global", paint = PaintMode })
local GROUP_MODE_FACE = ChoiceFace({ order = MODE_ORDER, names = MODE_NAMES, follow = "global", paint = PaintMode })
-- Repaint only the samples that use the changed color.
local REPAINTS = { gradient = { gradient = true }, group = GROUP_COLOR_MODES, dark = { dark = true },
    unified = { unified = true, custom = true }, class = { class = true, classred = true } }
local function RepaintMode(face, kind)
    local wanted = REPAINTS[kind]
    for _, tile in ipairs(face.buttons or {}) do
        local value = Lower(tile._msuf2Value)
        if wanted and wanted[value] then PaintMode(tile, tile._msuf2Value, face) end
    end
end

-- All frames' dark tone also serves the frames whose own mode is Dark (Model_Colors_Frames' DarkToneUsed): a color its row's gate
-- says is in use stays shown under another shared mode.
local function Used(entry, scope)
    if scope ~= "all frames" then return false end
    if entry.access == nil then entry.access = M.EditorSpecs.RowAccess(entry.setting, scope) or false end
    local enabled = entry.access and entry.access.enabled
    return enabled and enabled() == true or false
end
function STYLES.color(holder, settings, width)
    holder.rest = {}
    local mode, colors, scope = nil, {}, holder.ui.scope
    -- The bar mode first (a group's gfBarMode), else the frame's color mode; a group's fallback mode stays a row.
    for _, pattern in ipairs({ "[bB]arMode$", "ColorMode$" }) do
        for _, setting in ipairs(settings) do
            if not mode and (setting.kind == "dropdown" or setting.kind == "segment") and setting.savedKey
                and setting.savedKey:find(pattern) then
                mode = Add(holder, setting, width, holder.ui.mod.id == "groupframes" and GROUP_MODE_FACE or MODE_FACE, true)
                -- The samples read the group's own colors, a unit frame's its own saved color (PaintMode).
                if mode.widget then mode.widget._msuf2TileHolder = holder end
                if mode.widget and scope ~= "all frames" then mode.widget._msuf2TileScope = scope end
                -- A gradient stop's swatch (Gradient and gloss) repaints the By health samples only: Specs_ColorsGlobal's mirror. The
                -- holder keeps it; the homes' TileGroup puts it back on the editor when this holder is the one shown.
                local face = mode.widget
                if face then
                    holder.repaintGradient = function() RepaintMode(face, "gradient") end
                    holder.repaintHealth = function() RepaintMode(face, "group") end
                    holder.ui._msuf2RepaintGradientTile = holder.repaintGradient
                end
            end
        end
    end
    for _, setting in ipairs(settings) do
        local belongs = ModeOf(setting)
        if belongs and not holder.built[setting] then
            local shared = scope ~= "all frames" and not (setting.page or ""):find("^[ug]f_")
            local name = belongs == "unified" and "Pick color" or nil
            local entry = Add(holder, setting, width, belongs ~= "dark" and belongs ~= "group" and SwatchFace(name, shared) or nil)
            entry.mode = belongs
            colors[#colors + 1] = entry
            if belongs == "unified" and mode and mode.widget then mode.widget._msuf2TileUnified = entry.widget end
            -- A color the swatch takes (a pick, a drag, Cancel) repaints the samples that show it; the tile picked stays.
            if mode and mode.widget and entry.widget and entry.widget.SetRGB then
                local mirrors = entry.widget._msuf2ColorMirrors or {}
                entry.widget._msuf2ColorMirrors = mirrors
                local face = mode.widget
                mirrors[#mirrors + 1] = function() RepaintMode(face, belongs) end
            end
        end
    end
    function holder:Update()
        if mode then self.ui._msuf2ClassFace = mode.widget end
        local current = mode and mode.widget and Lower(mode.widget:GetValue())
        if current == nil or current == "global" then current = SharedMode() end
        for _, entry in ipairs(colors) do
            entry.frame:SetShown(entry.mode == current or entry.mode == "group" and GROUP_COLOR_MODES[current] or Used(entry, scope))
        end
        -- The binding paints the mode tiles. Each swatch repaints its own sample through its color mirror.
    end
    function holder:Layout()
        local y = 0
        if mode then
            Place(mode.frame, self, 0, 0, width, mode.frame:GetHeight())
            y = mode.frame:GetHeight() + Row.gap
        end
        RestLayout(self, Stack(self, y, colors))
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- texture: the bar texture's field shows the texture itself in the frame's health color, its name on it.
-- ---------------------------------------------------------------------------------------------------------------

local function FieldBars(field)
    if field._msuf2TileBars then return field._msuf2TileBars end
    local s = {}
    for _, key in ipairs({ "fill", "rest", "low", "high" }) do s[key] = field:CreateTexture(nil, "ARTWORK", nil, 1) end
    s.fill:SetPoint("TOPLEFT", field, "TOPLEFT", 3, -3)
    s.fill:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -26, 3)
    AnchorBarLayers(s)
    field._msuf2TileBars, field.sample = s, s
    return s
end
-- The frame's health texture (its own, else the one compiled for it) in its color mode, read from the saved values: compiling the
-- frame here would cost a cold open a whole config refresh. The field keeps its text alone while no texture is known.
local function PaintTextureField(holder, field)
    local ui = holder.ui
    local group = ui.mod.id == "groupframes"
    local conf, specs = M.EnsureDB()[group and "gf_" .. ui.scope or ui.scope], MSUF.UF.Config.specs
    local spec = specs and (specs[ui.scope] or specs[ui.scope .. "1"])
    local key = conf and conf.healthBarTexture
    local texture = group and MSUF.GF.ResolveBarTexture(ui.scope)
        or key and key ~= "" and MSUF.Media.ResolveTextureCandidate(key) or spec and spec.health and spec.health.texture
        -- All frames sets the shared texture, the one a frame without its own draws.
        or ui.scope == "all frames" and MSUF.Media.GetBarTexture()
    if not texture then return end
    local s = FieldBars(field)
    if field._msuf2BarTexture ~= texture then
        field._msuf2BarTexture = texture
        for _, tex in pairs(s) do tex:SetTexture(texture) end
    end
    local mode = Lower(conf and conf[group and "gfBarMode" or "healthColorMode"]) or "global"
    field._msuf2TileHolder, field._msuf2SampleClass = holder, nil
    ui._msuf2HealthField = field
    local cache = MSUF.UF.Config.GetSettingsCache()
    PaintMode(field, mode, field, cache)
    -- A frame's own One color, as the frame draws it (UF Config's OwnHealthColor).
    local unified = mode == "unified" or mode == "global" and cache.barMode == "unified"
    if not group and unified and conf and type(conf.healthBarColorR) == "number"
        and type(conf.healthBarColorG) == "number" and type(conf.healthBarColorB) == "number" then
        s.fill:SetVertexColor(conf.healthBarColorR, conf.healthBarColorG, conf.healthBarColorB, 1)
    end
    -- Its own small sample at the left would stand on the bar.
    if field._msuf2TexturePreview then
        field._msuf2TexturePreview:Hide()
        if field._msuf2TexturePreviewBorder then field._msuf2TexturePreviewBorder:Hide() end
        field._msuf2Label:SetPoint("LEFT", field, "LEFT", Space.sm + 3, 0)
    end
end
-- The preview can switch members without rebinding a setting. Only update visible class-dependent samples.
function Tiles.PreviewReady(box)
    local ui = box._msuf2TextEditor
    local face, field = ui._msuf2ClassFace, ui._msuf2HealthField
    if face and face:IsVisible() and face._msuf2SampleClass ~= SampleClass(face._msuf2TileHolder) then
        RepaintMode(face, "class")
    end
    if field and field._msuf2SampleClass and field:IsVisible() and field._msuf2SampleClass ~= SampleClass(field._msuf2TileHolder) then
        PaintTextureField(field._msuf2TileHolder, field)
    end
end
-- The bar texture as one tall field under the section's name: the field is the bound dropdown, its title only names the step.
local TEXTURE_FIELD_H = 46
local function TextureFace(row, kind, label, traits, width, invoke, Active)
    if kind ~= "dropdown" then return end
    local field = M.EditorRows.factories.dropdown(row, label, traits, width, invoke, Active)
    T.ApplyMenuFont(field._msuf2Label, nil, "editorTile")
    field._msuf2Title:Hide()
    field._msuf2Title._msuf2AlwaysHidden = true
    field:ClearAllPoints()
    field:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -PAD)
    field:SetSize(width, TEXTURE_FIELD_H)
    row:SetHeight(TEXTURE_FIELD_H + 2 * PAD)
    return field
end
local function IsTexture(setting)
    local field = setting.savedKey and setting.savedKey:match("([^.]+)$")
    return setting.kind == "dropdown" and (field == "healthBarTexture" or field == "barTexture" and setting.page ~= "gf_priority")
end
function STYLES.texture(holder, settings, width)
    holder.rest = {}
    for _, setting in ipairs(settings) do holder.rest[#holder.rest + 1] = Add(holder, setting, width, IsTexture(setting) and TextureFace or nil) end
    function holder:Update()
        for _, entry in ipairs(self.rest) do
            local field = entry.widget
            if IsTexture(entry.setting) and field and field._msuf2Label then
                PaintTextureField(self, field)
            end
        end
    end
    function holder:Layout() RestLayout(self, 0) end
end

-- ---------------------------------------------------------------------------------------------------------------
-- pick: the section's choices with pictures of their own (setting.tileOptions) as tiles, each on its lines, else its first two to
-- four way choice (Icons / Bars); the rest as rows.
-- ---------------------------------------------------------------------------------------------------------------

local AURA_ICONS = { 871, 6673, 1126, 21562 }
local function PaintIcons(tile) SpellIcons(tile, AURA_ICONS, 30, "TOP", 0, -Space.sm) end
local function PaintBars(tile)
    for i, fill in ipairs({ 0.85, 0.5 }) do
        local back, bar = Texture(tile, "BACKGROUND"), Texture(tile)
        back:SetPoint("TOPLEFT", tile, "TOPLEFT", 2 * Space.md, -Space.sm - (i - 1) * 12)
        back:SetPoint("BOTTOMRIGHT", tile, "TOPRIGHT", -2 * Space.md, -Space.sm - (i - 1) * 12 - 9)
        back:SetVertexColor(0.08, 0.08, 0.08, 0.9)
        bar:SetPoint("TOPLEFT", back, "TOPLEFT")
        bar:SetPoint("BOTTOM", back, "BOTTOM")
        bar:SetWidth(1)
        tile:HookScript("OnSizeChanged", function(self) bar:SetWidth(math.max(1, (self:GetWidth() - 4 * Space.md) * fill)) end)
        bar:SetVertexColor(0.85, 0.66, 0.47, 1)
    end
end
-- Switches that read as a pair of pictures, by the end of their control id.
local PAIRS = { ["layout%.show%-as%-bars$"] = PairFace({ off = { "Icons", PaintIcons }, on = { "Bars", PaintBars } }) }
local function PickFace(setting)
    if setting.tileOptions then return ChoiceFace(setting.tileOptions) end
    for pattern, face in pairs(PAIRS) do if (setting.control or ""):find(pattern) then return face end end
    if setting.kind == "segment" or setting.kind == "dropdown" then
        return ChoiceFace({ cols = 4, height = TEXT_TILE_H, max = 4 })
    end
end

function STYLES.pick(holder, settings, width)
    holder.rest = {}
    local picks, pictured = {}, false
    for _, setting in ipairs(settings) do pictured = pictured or setting.tileOptions ~= nil end
    for _, setting in ipairs(settings) do
        local face
        if pictured then face = setting.tileOptions and PickFace(setting)
        elseif not picks[1] then face = PickFace(setting) end
        if face then
            local entry = Add(holder, setting, width, face, true)
            local list = entry.tile and picks or holder.rest
            list[#list + 1] = entry
        end
    end
    function holder:Layout()
        local y, note = 0, pictured and QuietTiles(self) or 0
        for _, pick in ipairs(picks) do
            -- A quiet tile's reason line takes no height of its own.
            local height = pictured and pick.widget:GetHeight() + 2 * PAD or pick.frame:GetHeight()
            Place(pick.frame, self, 0, y, width, height)
            y = y + height + Row.gap
        end
        if note > 0 then
            Place(self.note, self, 0, y, width, Row.needs)
            y = y + note
        end
        RestLayout(self, y)
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- chips: many independent switches as chips ("Show only"); the section's master switch stays a row above them.
-- ---------------------------------------------------------------------------------------------------------------

local CHIP_FACE, CHIP_LEAST = ChipFace(CHIP_H), 86
local function ChipLayout(holder, chips, width, y)
    local cols, cell = Columns(width, CHIP_LEAST, 3)
    local col, line = 0, 0
    for _, entry in ipairs(chips) do
        local label = entry.widget._msuf2Label
        local need = T.MeasureTabWidth(label:GetText(), 0, label)
        local span = math.min(cols, math.max(1, math.ceil((need + GAP) / (cell + GAP))))
        if col > 0 and col + span > cols then col, line = 0, line + 1 end
        Place(entry.frame, holder, col * (cell + GAP), y + line * (CHIP_H + GAP), span * cell + (span - 1) * GAP, CHIP_H)
        Place(entry.widget, entry.frame, 0, 0, span * cell + (span - 1) * GAP, CHIP_H)
        col = col + span
    end
    if #chips == 0 then return y end
    return y + (line + 1) * (CHIP_H + GAP)
end

function STYLES.chips(holder, settings, width)
    holder.rest = {}
    local heads, chips = {}, {}
    for _, setting in ipairs(settings) do
        if setting.kind == "toggle" and (setting.control or ""):find("%.filters%.enabled$") then
            heads[#heads + 1] = Add(holder, setting, width)
        end
    end
    for _, setting in ipairs(settings) do
        if setting.kind == "toggle" and not holder.built[setting] then
            local entry = Add(holder, setting, CHIP_LEAST, CHIP_FACE, true)
            if entry.tile then chips[#chips + 1] = entry else holder.rest[#holder.rest + 1] = entry end
        end
    end
    function holder:Layout()
        local y = ChipLayout(self, chips, width, Stack(self, 0, heads))
        local note = QuietTiles(self)
        if note > 0 then
            Place(self.note, self, 0, y, width, Row.needs)
            y = y + note
        end
        RestLayout(self, y)
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- icons: status icons and texts as tiles. A click on the tile selects it (its settings show below), its check turns it on or off.
-- ---------------------------------------------------------------------------------------------------------------

-- Game textures of the indicators (the runtime's own, MSUF_UF_Elements_Status.lua), by status value or saved field.
local STATE = "Interface\\CharacterFrame\\UI-StateIcon"
local STATUS_ART = {
    leader = { "Interface\\GroupFrame\\UI-Group-LeaderIcon" }, leaderIcon = { "Interface\\GroupFrame\\UI-Group-LeaderIcon" },
    assist = { "Interface\\GroupFrame\\UI-Group-AssistantIcon" }, assistIcon = { "Interface\\GroupFrame\\UI-Group-AssistantIcon" },
    raidmarker = { "Interface\\TargetingFrame\\UI-RaidTargetingIcons", 0.75, 1, 0.25, 0.5 },
    raidMarker = { "Interface\\TargetingFrame\\UI-RaidTargetingIcons", 0.75, 1, 0.25, 0.5 },
    statusCombat = { STATE, 0.5, 1, 0, 0.5 }, statusResting = { STATE, 0, 0.5, 0, 0.5 },
    statusIncomingRes = { "Interface\\RaidFrame\\Raid-Icon-Rez" }, resurrectIcon = { "Interface\\RaidFrame\\Raid-Icon-Rez" },
    statusPvp = { "Interface\\TargetingFrame\\UI-PVP-FFA" }, pvpIcon = { "Interface\\TargetingFrame\\UI-PVP-FFA" },
    eliteicon = { "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" },
    readyCheckIcon = { "Interface\\RaidFrame\\ReadyCheck-Ready" }, summonIcon = { "Interface\\RaidFrame\\Raid-Icon-SummonPending" },
    phaseIcon = { "Interface\\TargetingFrame\\UI-PhasingIcon" },
    roleIcon = { "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES", 0.3125, 0.625, 0, 0.3125 },
    statusPetHappiness = { "Interface\\PetPaperDollFrame\\UI-PetHappiness", 0, 0.1875, 0, 0.359375 },
}
-- The sample a text indicator shows on its tile.
local STATUS_TEXT = { level = "80", levelText = "80", raceText = "Dwarf", classText = "Warrior", raidgroupname = "G2", groupNumber = "G2",
    showGroupNumber = "G2", statusText = "Dead", statusGhostText = "Ghost", statusAFKText = "AFK", statusAFKTimer = "3:20", statusAFKTimerText = "3:20",
    statusDNDText = "DND", stance = "Battle", bossNumber = "1", statusThreat = "45%", threatText = "45%", statusConsumptionText = "Drinking" }
local function StatusKey(setting) return setting.status end
local function StatusField(setting)
    local status = setting.status
    if type(status) == "string" then return status end
    return (setting.savedKey or ""):match("([^.]+)$")
end
local STATUS_LABELS = {
    leader = "Leader", assist = "Assist", raidmarker = "Raid marker", statusCombat = "Combat", statusResting = "Rested",
    statusIncomingRes = "Incoming rez", statusPvp = "PvP flag", level = "Level", raceText = "Race", classText = "Class",
    raidgroupname = "Raid group", statusText = "Dead / offline", statusGhostText = "Ghost", statusAFKText = "AFK",
    statusAFKTimer = "AFK timer", statusDNDText = "DND", stance = "Stance",
}
local function StatusName(holder, presence)
    local short = STATUS_LABELS[StatusField(presence)]
    if short then return short end
    local ui = holder.ui
    local part = type(presence.status) == "string" and ui.partByKey and ui.partByKey["status:" .. presence.status]
    local label = part and ui.mod.adapter.PartLabel and ui.mod.adapter.PartLabel(part, ui.scope)
    -- A group indicator's status is its spec: its name is the spec's.
    return label or (part and part.label) or type(presence.status) == "table" and presence.status.text or presence.label
end
local function PaintStatus(tile, field)
    local art = STATUS_ART[field]
    if art then
        local icon = tile:CreateTexture(nil, "ARTWORK")
        icon:SetSize(26, 26)
        icon:SetPoint("TOP", tile, "TOP", 0, -Space.sm)
        icon:SetTexture(art[1])
        if art[2] then icon:SetTexCoord(art[2], art[3], art[4], art[5]) end
        return true
    end
    local text = T.Font(tile, "GameFontHighlight", STATUS_TEXT[field] or "Text", T.colors.title, "body")
    text:SetPoint("TOP", tile, "TOP", 0, -Space.sm)
    text:SetPoint("LEFT", tile, "LEFT", Space.xs, 0)
    text:SetPoint("RIGHT", tile, "RIGHT", -Space.xs, 0)
    text:SetWordWrap(false)
    return false
end
-- The tile is the row's own frame grown to a grid cell: the select button fills it and the bound check stands on top, so a
-- turned-off frame's cover lies over the whole tile.
local function StatusTile(holder, entry, name, caption, width)
    local frame = entry.frame
    local tile = Tile(frame, name, ICON_TILE_H)
    TwoLineCaption(tile, caption, width)
    tile:SetAllPoints(frame)
    entry.icon = PaintStatus(tile, StatusField(entry.setting))
    local check = entry.widget
    -- Undo and history name the indicator, as its list and heading switch do, not the page row's generic "Enabled".
    local named = entry.setting.label
    check._msuf2EditorHistoryWidget = { _msuf2Label = { GetText = function() return M.Tr(named) end } }
    check:ClearAllPoints()
    check:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -Space.xs, -Space.xs)
    check:SetFrameLevel(tile:GetFrameLevel() + 2)
    -- As the part's list switch: the editor reads the new state (the home's count, rows that wait for it), and the preview shows
    -- the part it turned on (EditorPreview.AfterEnable, once: the focus' own off mark is spent here).
    check:HookScript("OnClick", function()
        local ui = holder.ui
        local part = holder.partOf[entry.status] or (ui.partByKey and ui.partByKey["status:" .. tostring(entry.status)])
        if not part then return end
        ui.focusOffPart = nil
        ui:RefreshSelection()
        if ui.mod.adapter.Presence(part, ui.scope) == true then M.EditorPreview.AfterEnable(ui, part) end
    end)
    tile:SetScript("OnClick", function()
        holder.selected = entry.status
        -- The indicator picked is the part in focus: the reset and the preview follow it, as a pick on the preview does.
        local part = holder.partOf[entry.status]
        if part and M.UnitEditorHomes then M.UnitEditorHomes.Focus(holder.ui, part) end
        holder.focusOf = holder.ui.inspectedKey
        holder:RefreshEditorRow()
        if holder.onSelect then holder.onSelect(holder, entry.setting) end
    end)
    entry.body = tile
end

-- The part each indicator is (a unit frame's "status:<id>", a group's part whose switch carries the spec), and the owner of every
-- other row of that part: a group's Role icon keeps its DPS / Healer / Tank switches without a status of their own. A part of the
-- section whose switch has no status (a group's Group Number) is an indicator of its own, named by its key.
local function StatusParts(ui, settings)
    local partOf, owner, wanted, listed = {}, {}, {}, {}
    for _, setting in ipairs(settings) do
        listed[setting] = true
        if StatusKey(setting) then wanted[StatusKey(setting)] = true end
    end
    for key, part in pairs(ui.partByKey or {}) do
        local spec = type(key) == "string" and (key:match("^status:(.+)$") or part.presence and part.presence.status)
        if not spec and type(key) == "string" and part.presence and not part.presence.status and listed[part.presence] then
            spec, wanted[key] = key, true
        end
        if spec and wanted[spec] then
            partOf[spec] = part
            for _, s in ipairs(part.settings) do owner[s] = spec end
        end
    end
    return partOf, owner
end
local anchorOrder = { "topleft", "top", "topright", "left", "center", "right", "bottomleft", "bottom", "bottomright" }
local function AnchorGrid(row, kind, label, traits, width, invoke)
    local values = traits.values
    if type(values) == "function" then values = invoke and invoke(values) or values() end
    if type(values) ~= "table" or #values ~= 9 then return end
    local points = {}
    for _, item in ipairs(values) do points[item.value] = item end
    local names = {}
    for _, point in ipairs(anchorOrder) do
        if not points[point:upper()] or points[point:upper()].disabled then return end
        names[point] = "•"
    end
    local grid = ChoiceFace({ cols = 3, height = 28, order = anchorOrder, names = names })(row, kind, label, { values = values }, 96)
    grid:ClearAllPoints()
    grid:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -PAD)
    -- The row's All frames note stands left of the grid, not over its top row (UnitEditorRows' LineEnd).
    grid._msuf2AnchorGrid = true
    for _, button in ipairs(grid.buttons) do M.AddTooltip(button, points[button._msuf2Value].text, nil, { hook = true }) end
    local title = T.Font(row, "GameFontHighlight", "Anchor", T.colors.text, "editorLabel")
    title:SetPoint("LEFT", row, "LEFT", 0, 0)
    return grid
end

local function LayerStepper(row, kind, label, traits, width)
    local slider = M.EditorRows.factories.slider(row, "Layer", traits, width)
    slider:EnableMouse(false)
    slider:SetAlpha(0)
    return slider
end

local function CrownIcon(row, kind, label, traits, width, invoke, active)
    local values = traits.values
    traits.values = function()
        local items = type(values) == "function" and values() or values
        local choices = {}
        for i, item in ipairs(items or {}) do
            if item.value == "" then
                local copy = {}
                for key, value in pairs(item) do copy[key] = value end
                copy.text = M.Tr("Crown")
                item = copy
            end
            choices[i] = item
        end
        return choices
    end
    return M.EditorRows.factories.dropdown(row, "Icon", traits, width, invoke, active)
end

local function StatusAliases(settings, owner, switch)
    local first, alias, merged = {}, {}, {}
    for _, setting in ipairs(settings) do
        local status, key = StatusKey(setting) or owner[setting], setting.savedKey
        if key and switch(setting, status) then
            local lead = first[key]
            if lead and lead ~= status then
                alias[status], merged[lead] = lead, true
            else
                first[key] = status
            end
        end
    end
    return alias, merged
end

-- The heading names the selected indicator, so its rows drop the page's "Raid Marker - Custom icon" label: the icon row reads
-- "Icon". A merged tile (Leader / Assist) keeps each marker's icon and Reset: they name the marker ("Leader icon"), and Reset is a
-- compact button, not a full-width bar.
local function DetailRow(entry, setting, id, merged)
    local name = merged and setting.marker and M.UnitEditorSections.Sentence(setting.marker)
    local marker = name and M.Tr(name)
    if id:match("%.selected%.customicon$") and entry.widget._msuf2Title then
        T.SetTranslatedText(entry.widget._msuf2Title, marker or M.Tr("Icon"))
    elseif marker and id:match("%.selected%.reset$") then
        entry.widget:SetText(M.Format("Reset %s (button)", marker == name and marker:lower() or marker))
        T.FitButtonWidth(entry.widget, 88)
    end
end

function STYLES.icons(holder, settings, width)
    holder.rest = {}
    local tiles, byStatus, order = {}, {}, {}
    local partOf, owner = StatusParts(holder.ui, settings)
    holder.partOf = partOf
    local function Switch(setting, status)
        local own = status and partOf[status] and partOf[status].presence == setting and not setting.status
        return status and setting.kind == "toggle" and (own or (setting.control or ""):find("%.status%.selected%.enabled$"))
    end
    -- Indicators that share one saved switch (a unit's Leader and Assist icon: one icon, showLeaderIcon) are one tile; the later
    -- ones are aliases of the first (alias[status]), their rows under it.
    local alias, merged = StatusAliases(settings, owner, Switch)
    local cols, cell = Columns(width, 88, 3)
    holder.alias = alias
    for _, setting in ipairs(settings) do
        local status = StatusKey(setting) or owner[setting]
        if Switch(setting, status) and not byStatus[status] and not alias[status] then
            local entry = Add(holder, setting, 20, CheckFace, true)
            if entry.tile then
                local name = merged[status] and "Leader / Assist" or StatusName(holder, setting)
                -- Only the tile omits the bracketed note. Reuse its translation when the heading has the same key.
                local short = name:gsub("%s*%b()", "")
                local caption = M.Tr(short)
                entry.status, byStatus[status] = status, { entry = entry, rows = {}, name = short == name and caption or M.Tr(name) }
                order[#order + 1] = status
                StatusTile(holder, entry, short, caption, cell)
                tiles[#tiles + 1] = entry
            end
        end
    end
    for _, setting in ipairs(settings) do
        local status = StatusKey(setting) or owner[setting]
        status = alias[status] or status
        local group = byStatus[status or false]
        -- An alias' own switch is the merged tile's: the same saved key, found there by a search.
        if group and Switch(setting, StatusKey(setting) or owner[setting]) and setting.savedKey == group.entry.setting.savedKey
            and not holder.built[setting] then
            holder.built[setting], holder.widgets[setting.key] = true, group.entry.widget
        end
        -- A row of an alias that writes what a row of the tile writes already (one size, anchor, layer) is that row. A button is not:
        -- each marker's Reset resets its own custom icon (menu_editor_native_handoff_cold_smoke).
        local same = group and setting.savedKey and setting.kind ~= "button" and group.rowOf
            and group.rowOf[setting.savedKey .. "\031" .. tostring(setting.kind)]
        if same and not holder.built[setting] then holder.built[setting], holder.widgets[setting.key] = true, same.widget end
        if group and not holder.built[setting] then
            local id = setting.control or ""
            local face = id:match("%.selected%.anchor$") and AnchorGrid or setting.layer and setting.kind == "slider" and LayerStepper
                or setting.status == "leader" and id:match("%.selected%.customicon$") and CrownIcon
            local entry = Add(holder, setting, width, face)
            DetailRow(entry, setting, id, merged[status])
            if not merged[status] and id:match("%.selected%.reset$") then
                entry.widget:SetText(M.Tr("Reset"))
                entry.widget:SetWidth(88)
                group.reset = entry
            end
            entry.status = status
            if entry ~= group.reset then group.rows[#group.rows + 1] = entry end
            if setting.savedKey then
                group.rowOf = group.rowOf or {}
                group.rowOf[setting.savedKey .. "\031" .. tostring(setting.kind)] = entry
            end
        end
    end
    -- The tile of the part in focus (a group's Group Number is its own part, not a "status:" key).
    local function Focused(ui)
        local part = ui.partByKey and ui.partByKey[ui.inspectedKey]
        for status, p in pairs(partOf) do
            if p == part and (byStatus[status] or alias[status]) then return alias[status] or status end
        end
    end
    holder.selected = Focused(holder.ui) or order[1]
    holder.focusOf = holder.ui.inspectedKey
    -- A focus change inside the home repaints no rows: the inspector asks this one to follow it (EditorShellPanels' RefreshHome).
    local follow = holder.ui.focusRows or setmetatable({}, { __mode = "k" })
    holder.ui.focusRows, follow[holder] = follow, true
    -- A pick of another indicator (the preview, the list, a tile's click) selects its tile; Update reads the focus again.
    function holder:Follow(key)
        if key == self.focusOf then return false end
        self:Update()
        self:Layout()
        return true
    end
    holder.heading = Caption(holder, "")
    holder.captions = { icons = Caption(holder, "Icons"), texts = Caption(holder, "Texts") }
    function holder:Update()
        -- Another part in focus (a pick on the preview) selects its tile; a search hit on an indicator's setting does too.
        if self.focusOf ~= self.ui.inspectedKey then
            self.focusOf = self.ui.inspectedKey
            self.selected = Focused(self.ui) or self.selected
        end
        local reveal = self.ui.revealSetting
        for _, entry in ipairs(self.entries) do
            if entry.status and reveal == entry.setting.key then self.selected = entry.status end
        end
        for status, group in pairs(byStatus) do
            local on = status == self.selected
            group.entry.body:SetActive(on)
            group.entry.body:SetAlpha(group.entry.widget:GetChecked() and 1 or 0.45)
            if group.reset then group.reset.frame:SetShown(on) end
            for _, entry in ipairs(group.rows) do entry.frame:SetShown(on) end
            if on then T.SetTranslatedText(self.heading, group.name) end
        end
    end
    function holder:Layout()
        local y = 0
        for pass = 1, 2 do
            local caption, col = self.captions[pass == 1 and "icons" or "texts"], 0
            local any = false
            for _, entry in ipairs(tiles) do
                if (entry.icon == true) == (pass == 1) then
                    if not any then
                        Place(caption, self, 0, y, width, Row.text)
                        y, any = y + Row.text + GAP, true
                    end
                    if col == cols then col, y = 0, y + ICON_TILE_H + GAP end
                    Place(entry.frame, self, col * (cell + GAP), y, cell, ICON_TILE_H)
                    col = col + 1
                end
            end
            caption:SetShown(any)
            if any then y = y + ICON_TILE_H + Space.md end
        end
        local group = byStatus[self.selected or false]
        self.heading:SetShown(group ~= nil)
        if group then
            Place(self.heading, self, 0, y, width, Row.text)
            -- The caption of the selected tile carries what its owner puts at its right (a home's color dots).
            if self.onHeading then self:onHeading(self.selected) end
            local height = Row.text
            if group.reset then
                local reset = group.reset.frame
                reset:ClearAllPoints()
                reset:SetPoint("TOPLEFT", self, "TOPLEFT", width - (self.ui.homeStatusDots and 132 or 88), -y)
                reset:SetWidth(88)
                height = math.max(height, reset:GetHeight())
            end
            y = Stack(self, y + height + GAP, group.rows)
        end
        local note = QuietTiles(self)
        if note > 0 then
            Place(self.note, self, 0, y, width, Row.needs)
            y = y + note
        end
        RestLayout(self, y)
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Unit and group aura filters share pictures and layout. Groups store a token, units store flags. MSUF Highlights first and
-- large, plus "Only cast by me" for the kinds that have a by-me value. Every value keeps its own bound switch and write.
-- ---------------------------------------------------------------------------------------------------------------

local HIGHLIGHTS = "MSUF_GROUP_HIGHLIGHTS_V1"
local BY_ME = {
    buff = { ALL = "Player", BigDefensive = "BigDefensivePlayer", ExternalDefensive = "ExternalDefensivePlayer", Raid = "RaidPlayer",
        IMPORTANT = "ImportantPlayer", RaidInCombat = "RaidInCombatPlayer" },
    debuff = { ALL = "Player", IMPORTANT = "ImportantPlayer", RaidInCombat = "RaidInCombatPlayer", CROWD_CONTROL = "CrowdControlPlayer" },
}
local FILTER_NAMES = {
    buff = { ALL = "All buffs", Raid = "Applicable by me", RaidInCombat = "Raid combat", BigDefensive = "Big defensive",
        ExternalDefensive = "External defensive", RAID_PLAYER_DISPELLABLE = "Dispellable by group", DISPELLABLE = "Any dispel / steal type" },
    debuff = { ALL = "All debuffs", Raid = "Dispellable by me", RaidInCombat = "Raid combat", CROWD_CONTROL = "Crowd control",
        RAID_PLAYER_DISPELLABLE = "Dispellable by group", DISPELLABLE = "Any dispel type", NonPlayer = "Non-player auras" },
}
local UNIT_FILTER = {
    highlights = HIGHLIGHTS, onlymine = "Player", onlyimportant = "IMPORTANT", raid = "Raid", raidincombat = "RaidInCombat",
    includedispellable = "RAID_PLAYER_DISPELLABLE", dispellableany = "DISPELLABLE", externaldefensive = "ExternalDefensive",
    bigdefensive = "BigDefensive", cancelable = "Cancelable", notcancelable = "NotCancelable", crowdcontrol = "CROWD_CONTROL",
    nonplayer = "NonPlayer", ["only-mine"] = "Player", ["non-player"] = "NonPlayer",
}
local FILTER_ORDER = { buff = { HIGHLIGHTS, "ALL", "IMPORTANT", "Raid", "BigDefensive", "ExternalDefensive", "RaidInCombat",
    "RAID_PLAYER_DISPELLABLE", "DISPELLABLE", "Cancelable", "NotCancelable" },
    debuff = { "ALL", "IMPORTANT", "CROWD_CONTROL", "Raid", "RAID_PLAYER_DISPELLABLE", "DISPELLABLE", "NonPlayer", "RaidInCombat" } }
local function FilterRank(lane, value)
    for i, key in ipairs(FILTER_ORDER[lane]) do if key == value then return i end end
    return 99
end

-- These examples illustrate the filter, not the current unit. Keep Highlights examples in the client's own catalog.
local forever = MSUF.Client.IsForever
local class = UnitClass and select(2, UnitClass("player")) or "WARRIOR"
local BUFF_EXAMPLE = { MAGE = 1459, WARRIOR = 6673, PRIEST = 21562, DRUID = 1126, PALADIN = forever and 19740 or 1022 }
local DISPEL_EXAMPLE = { PRIEST = 527, PALADIN = 4987, DRUID = forever and 2782 or 88423, MAGE = 475,
    MONK = 115450, EVOKER = 360823, SHAMAN = forever and 526 or 77130 }
local FILTER_SPELLS = {
    [HIGHLIGHTS] = forever and { 871, 740, 12042, 6940, 10060 } or { 871, 102342, 33206, 47788, 10060 },
    ALL = { 6673, 1126, 21562 }, IMPORTANT = { 642, 10060 }, BigDefensive = { 871, 642 },
    ExternalDefensive = forever and { 1022, 6940 } or { 102342, 33206 }, Raid = { BUFF_EXAMPLE[class] },
    RaidInCombat = { 774, 139 }, RAID_PLAYER_DISPELLABLE = forever and { 370, 527 } or { 370, 30449 },
    DISPELLABLE = { 17, 1459 }, Cancelable = { 1459 },
    debuff = { ALL = { 589, 172 }, IMPORTANT = { 8122, 853 }, Raid = { DISPEL_EXAMPLE[class] },
        RaidInCombat = { 8122 }, RAID_PLAYER_DISPELLABLE = { 527, 4987, forever and 2782 or 88423 },
        CROWD_CONTROL = { 118, 853 } },
}
local function FilterArt(tile, lane, value)
    if lane == "debuff" and value == "DISPELLABLE" then
        for i, kind in ipairs({ "Magic", "Curse", "Poison", "Disease" }) do
            local mark = tile:CreateTexture(nil, "ARTWORK")
            mark:SetAtlas("RaidFrame-Icon-Debuff" .. kind, false)
            mark:SetSize(20, 20)
            mark:SetPoint("TOP", tile, "TOP", (i - 2.5) * 21, -Space.sm - 2)
        end
    elseif value == "NonPlayer" or value == "NotCancelable" then
        local mark = tile:CreateTexture(nil, "ARTWORK")
        mark:SetTexture(value == "NonPlayer" and "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" or "Interface\\Buttons\\LockButton-Locked-Up")
        if value == "NotCancelable" then mark:SetTexCoord(0.23, 0.77, 0.23, 0.77) end
        mark:SetSize(24, 24)
        mark:SetPoint("TOP", tile, "TOP", 0, -Space.sm)
    else
        local spells = (lane == "debuff" and FILTER_SPELLS.debuff or FILTER_SPELLS)[value]
        if value == "Raid" and not spells[1] then
            local mark = tile:CreateTexture(nil, "ARTWORK")
            mark:SetAtlas("classicon-" .. class:lower(), false)
            mark:SetSize(24, 24)
            mark:SetPoint("TOP", tile, "TOP", 0, -Space.sm)
            return
        end
        SpellIcons(tile, spells, 24, "TOP", 0, -Space.sm)
        if value == "Cancelable" then
            local mark = tile:CreateTexture(nil, "OVERLAY")
            mark:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
            mark:SetSize(18, 18)
            mark:SetPoint("TOP", tile, "TOP", 12, -Space.sm - 10)
        end
    end
end
-- The value a filter switch stands for: a native filter (filters.native.<token>) or a Classic ownership filter.
local OWNERSHIP = { ["only-mine"] = "Player", ["non-player"] = "NonPlayer" }
local function FilterValue(setting)
    local control = setting.control or ""
    local lane = control:match("%.lane%.(%a+)%.filters%.")
    if not lane then return end
    local native = control:match("%.filters%.native%.(.+)$")
    if native then
        for _, item in ipairs(M.AuraGroupSettings.GroupFilterValues(lane)) do
            if M.AuraCatalogToken(item.value) == native then return lane, item.value end
        end
        return
    end
    local own = OWNERSHIP[control:match("%.filters%.([%a%-]+)$") or false]
    if own then return lane, own end
end
local function PaintFilter(value, lane, large)
    local spells = FILTER_SPELLS[HIGHLIGHTS]
    return function(tile)
        if large then
            local size = tile:GetParent():GetParent():GetWidth() < 340 and 18 or 24
            SpellIcons(tile, spells, size, "LEFT", Space.sm, 0)
            local label, sub = tile._msuf2Label, T.Font(tile, "GameFontHighlightSmall", "Major cooldowns", T.colors.muted, "control")
            local left = Space.sm + #spells * (size + 2) + Space.sm
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", tile, "TOPLEFT", left, -Space.sm)
            label:SetPoint("RIGHT", tile, "RIGHT", -Space.xs, 0)
            label:SetJustifyH("LEFT")
            sub:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -2)
            sub:SetPoint("RIGHT", tile, "RIGHT", -Space.xs, 0)
            sub:SetJustifyH("LEFT")
            return
        end
        FilterArt(tile, lane, value)
    end
end
-- The "Only cast by me" switch of a kind that is not the picked one waits; its note says why ("Not with MSUF Highlights").
local PICK_GATE = "groupFilterPick"
local function PickReason(control, linkOnly)
    local text = not linkOnly and control._msuf2TileNote and control._msuf2TileNote:GetText()
    if text and text ~= "" then return text end
end
-- Is a filter's own value the saved one, and press that switch as a click on its old row did. A pressed tile stays: a tile is
-- no off switch. The read is the row's own (Specs.RowAccess): the bound read answers nil while its row hides.
local function Saved(entry) return entry.access.get() == true end
-- A row writes only while it shows (EditorSpecRows Active), so a by-me switch the lane hides shows and refreshes its gate first;
-- the group's refresh after the write shows the switches the new pick wants.
local function Press(holder, entry)
    if not entry or Saved(entry) then return end
    if not entry.frame:IsShown() then
        entry.frame:Show()
        entry.frame:RefreshEditorRow()
    end
    if entry.widget:IsEnabled() then entry.bound(entry.widget, "LeftButton") end
    holder:RefreshEditorRow()
end

-- The switches of one lane. Classic has no All switch (only ownership filters): All is a tile that turns the picked one off.
local function FilterLane(holder, lane, list, width)
    local state = { lane = lane, tiles = {}, switches = {}, byValue = {}, variants = {} }
    local offered = {}
    for _, item in ipairs(list) do offered[item.value] = true end
    state.virtual = not offered.ALL
    for base, variant in pairs(BY_ME[lane] or {}) do
        if offered[base] and offered[variant] then state.variants[variant] = base end
    end
    local names = FILTER_NAMES[lane] or {}
    local _, cell = Columns(width, 92, 3)
    if state.virtual then
        local all = Tile(holder, names.ALL or "All", ICON_TILE_H)
        all._msuf2TileAll = lane
        PaintFilter("ALL", lane)(all)
        TwoLineCaption(all, M.Tr(names.ALL), cell)
        all:SetScript("OnClick", function()
            for _, entry in pairs(state.byValue) do
                if (entry.tile or holder.style == "groupfilter") and Saved(entry) and entry.widget:IsEnabled() then
                    entry.bound(entry.widget, "LeftButton")
                end
            end
        end)
        state.tiles[1] = { value = "ALL", body = all, virtual = true }
    end
    local function Rank(value) return FilterRank(lane, value) end
    table.sort(list, function(a, b)
        if Rank(a.value) ~= Rank(b.value) then return Rank(a.value) < Rank(b.value) end
        return a.index < b.index
    end)
    for _, item in ipairs(list) do
        local value, setting, entry = item.value, item.setting, nil
        if state.variants[value] or state.virtual and value == "Player" then
            entry = Add(holder, setting, width, SwitchFace)
            state.switches[#state.switches + 1] = entry
        else
            local large, name = value == HIGHLIGHTS, value == HIGHLIGHTS and "MSUF Highlights" or names[value] or setting.label
            entry = Add(holder, setting, width, ChipFace(large and 64 or ICON_TILE_H, PaintFilter(value, lane, large), name), true)
            -- The tile keeps its picture's name; the hidden label keeps the row's for its undo step.
            if entry.tile then
                entry.caption = M.Tr(name)
                if large then T.SetTranslatedText(entry.widget._msuf2Label, entry.caption)
                else TwoLineCaption(entry.widget, entry.caption, cell) end
            end
            entry.large = large
            state.tiles[#state.tiles + 1] = entry
        end
        entry.value = value
        state.byValue[value] = entry
        entry.bound = entry.widget._msuf2OnClickHandler or entry.widget:GetScript("OnClick")
        entry.access = M.EditorSpecs.RowAccess(setting, M.EditorSpecs.ScopeOf(holder.ui, setting))
    end
    -- A tile picks its kind; with "Only cast by me" on, a kind that has a by-me value takes that one.
    for _, entry in ipairs(state.tiles) do
        if not entry.virtual and entry.tile then
            entry.widget:SetScript("OnClick", function()
                local variant = state.byMe and BY_ME[lane][entry.value]
                Press(holder, variant and state.byValue[variant] or entry)
            end)
        end
    end
    if state.virtual then
        -- Unit and Classic ownership switches already write their own value. Keep the original bound click.
        if offered[HIGHLIGHTS] then table.insert(state.tiles, 2, table.remove(state.tiles, 1)) end
        return state
    end
    -- The switch turns the picked kind's by-me value on, or back to the kind itself.
    for _, entry in ipairs(state.switches) do
        entry.widget:SetScript("OnClick", function(self)
            -- Only the picked kind's switch writes: another kind's (where a search lands) would replace the pick under its label.
            if state.base ~= nil and state.variants[entry.value] ~= state.base then return self:SetChecked(Saved(entry)) end
            if Saved(entry) then Press(holder, state.byValue[state.variants[entry.value]]) else Press(holder, entry) end
            self:SetChecked(Saved(entry))
        end)
    end
    return state
end
-- Which kind is picked, and whether its by-me value is: read from the filters' own saved state.
local function UpdateIndependent(holder, state)
    local selected, first, all
    for _, entry in ipairs(state.tiles) do
        if entry.virtual then all = entry.body
        else
            first = first or entry.widget
            if Saved(entry) then selected = entry end
        end
    end
    local mine = state.byValue.Player
    local reason
    if mine then
        if selected and (selected.value == HIGHLIGHTS or selected.value == "NonPlayer") then
            reason = M.Format("Not with %s", selected.caption)
        end
        mine.widget._msuf2TileNote:SetText(reason or "")
        W.SetControlGateEnabled(mine.widget, PICK_GATE, not reason)
        first = first or mine.widget
    end
    all:SetActive(not selected and (holder.style == "unitfilter" or not mine or not Saved(mine)))
    W.SetControlEnabled(all, not first or first._msuf2AppliedEnabled ~= false)
end
local function UpdateLane(holder, state)
    if state.virtual then return UpdateIndependent(holder, state) end
    state.byMe, state.base = false, nil
    for value, entry in pairs(state.byValue) do
        if Saved(entry) then state.base, state.byMe = state.variants[value] or value, state.variants[value] ~= nil end
    end
    for _, entry in ipairs(state.tiles) do
        if entry.tile then entry.widget:SetActive(entry.value == state.base) end
    end
    -- One switch shows: the one a search lands on, the picked kind's, else All's, greyed with the reason.
    local reveal, shown, reason, own = holder.ui.revealSetting, nil, nil, nil
    for _, entry in ipairs(state.switches) do
        if entry.setting.key == reveal then shown = entry end
        if state.variants[entry.value] == state.base then own = entry end
    end
    -- A search on another kind's by-me value: the switch reads "Only cast by me", so it stays the picked kind's (All buffs has one)
    -- and the searched kind's tile flashes; a picked kind without one shows the searched switch greyed.
    local picked = state.byValue[state.base or false]
    if shown and state.variants[shown.value] ~= state.base then
        local searched = state.byValue[state.variants[shown.value]]
        if searched and searched.tile and holder.flashed ~= reveal then
            holder.flashed = reveal
            T.PlayNeonFlash(searched.widget)
        end
        if own then shown = own
        elseif picked and picked.tile then reason = M.Format("Not with %s", picked.caption) end
    end
    shown = shown or own
    if not shown and #state.switches > 0 then
        shown = state.byValue[BY_ME[state.lane].ALL] or state.switches[1]
        if picked and picked.tile then reason = M.Format("Not with %s", picked.caption) end
    end
    for _, entry in ipairs(state.switches) do
        entry.frame:SetShown(entry == shown)
        if entry == shown then entry.widget._msuf2TileNote:SetText(reason or "") end
        -- A gate of its own: the row refresh of a switch that just came into view runs after this and would make it live again.
        W.SetControlGateEnabled(entry.widget, PICK_GATE, entry ~= shown or not reason)
    end
end
local function LayoutLane(holder, state, width, y)
    local cols, cell = Columns(width, 92, 3)
    local col = 0
    for _, entry in ipairs(state.tiles) do
        local frame = entry.body or entry.frame
        if entry.large then
            if col > 0 then col, y = 0, y + ICON_TILE_H + GAP end
            Place(frame, holder, 0, y, width, 64)
            Place(entry.widget, frame, 0, 0, width, 64)
            y = y + 64 + GAP
        else
            if col == cols then col, y = 0, y + ICON_TILE_H + GAP end
            Place(frame, holder, col * (cell + GAP), y, cell, ICON_TILE_H)
            if not entry.virtual then Place(entry.widget, frame, 0, 0, cell, ICON_TILE_H) end
            col = col + 1
        end
    end
    if col > 0 then y = y + ICON_TILE_H + GAP end
    return Stack(holder, y, state.switches)
end

local function FilterTiles(holder, settings, width)
    W.SetGateDisabledReason(PICK_GATE, PickReason)
    holder.rest = {}
    local lanes, order = {}, {}
    for index, setting in ipairs(settings) do
        local lane, value
        if holder.style == "unitfilter" then
            local field
            lane, field = setting.control:match("%.lane%.(%a+)%.filters%.([%a%-]+)$")
            value = UNIT_FILTER[field]
        else
            lane, value = FilterValue(setting)
        end
        if lane and value and setting.kind == "toggle" then
            if not lanes[lane] then lanes[lane], order[#order + 1] = {}, lane end
            table.insert(lanes[lane], { value = value, setting = setting, index = index })
        end
    end
    local states = {}
    for i, lane in ipairs(order) do states[i] = FilterLane(holder, lane, lanes[lane], width) end
    function holder:Update()
        for _, state in ipairs(states) do UpdateLane(self, state) end
    end
    function holder:Layout()
        local y = 0
        for _, state in ipairs(states) do y = LayoutLane(self, state, width, y) end
        local note = QuietTiles(self)
        if note > 0 then
            Place(self.note, self, 0, y, width, Row.needs)
            y = y + note
        end
        RestLayout(self, y)
    end
end
STYLES.groupfilter = FilterTiles
STYLES.unitfilter = FilterTiles
