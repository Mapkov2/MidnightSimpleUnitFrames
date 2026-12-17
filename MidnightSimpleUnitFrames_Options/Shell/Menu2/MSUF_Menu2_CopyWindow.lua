-- The Copy window of the unit and group editors: "Copy from…" (this frame takes the look of another) and "Copy to…"
-- (other frames take this frame's look). Cards picture each frame (FramePicture) and say what the copy would change;
-- counts and the after-picture come from CopyPlan, which runs the copy engines on a private profile. The engine runs a
-- paint needs are spread over frames (RUNS_PER_FRAME); the counts are kept while the window is open, dropped on close.
local _, MSUF = ...
local M = MSUF.MSUF2
local T = M.Theme
local W = M.Widgets
local Plan = M.CopyPlan
local Window = {}
M.CopyWindow = Window

local WIDTH, PAD, GAP = 760, 16, 8
local TAB_H, CARD_H, PIC_H, RESULT_H, CHIP_H, BUTTON_H = 44, 104, 46, 64, 38, 26
-- A frame's engine budget in plain unit copies; a picture costs 1, an engine run what CopyPlan says (an aura copy the
-- whole frame).
local RUNS_PER_FRAME = 3
local BUTTON_OPTS = { history = false, noSearch = true }
local RUN_OPTS = { history = false, noSearch = true, role = "primary" }

-- shares: the counted chip shares by src, dst and chip, for the player's ticks (manual) they were counted with.
local state = { tab = "from", manual = {}, picked = {}, choice = {}, shares = {} }
local popup

local function Text(parent, template, color, role)
    local fs = T.Font(parent, template or "GameFontHighlightSmall", "", color or T.colors.text, role)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end
local function Button(parent, width, height, opts)
    local button = T.Button(parent, "", width, height, opts or BUTTON_OPTS)
    button._msuf2SkipHistoryCheckpoint = true
    return button
end
local DISC = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Masks\\circle_mask.tga"
-- A tick box (square, the menu's check art) or a choice dot (round): one frame, so hiding it hides its tick too.
local function Mark(parent, round)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(14, 14)
    box.rim = box:CreateTexture(nil, "ARTWORK")
    box.rim:SetAllPoints(box)
    box.rim:SetTexture(round and DISC or T.media.checkBoxFill)
    local tick = box:CreateTexture(nil, "OVERLAY")
    tick:SetTexture(round and DISC or T.media.checkTick)
    if round then tick:SetSize(6, 6) tick:SetPoint("CENTER", box, "CENTER") else tick:SetAllPoints(box) end
    box.tick = tick
    return box
end
local function PaintMark(box, on, enabled)
    local c = on and T.colors.checkActive or T.colors.checkInactive
    box.rim:SetVertexColor(c[1], c[2], c[3], enabled == false and 0.5 or 1)
    box.tick:SetShown(on)
end

local function Changes(n)
    if n == nil then return M.Tr("Counting…") end
    if n == 0 then return M.Tr("Nothing would change") end
    return n == 1 and M.Tr("1 change") or M.Format("%d changes", n)
end
local function Join(line, extra)
    if not extra then return line end
    return line .. " · " .. extra
end

-- Engine runs this paint may still make; a count it may not make waits for the next frame.
local spent, pending = 0, false
local function Budget(count, src, dst, only)
    local manual = state.manual
    local n, trial, paths, cost = count(src, dst, manual, only, true)
    if n then return n, trial, paths end
    -- What the run the count needs costs (its categories, with the chips a share counts before this one).
    cost = cost or 1
    if spent > 0 and spent + cost > RUNS_PER_FRAME then
        pending = true
        return nil
    end
    spent = spent + cost
    n, trial, paths = count(src, dst, manual, only)
    -- A chip's share may need a second run.
    if n == nil then pending = true end
    return n, trial, paths
end
local function Try(src, dst, only) return Budget(Plan.Try, src, dst, only) end
-- A chip's share of the copy from src to dst and the sizes it holds back (Plan.Share), counted once per set of ticks.
local function Share(src, dst, chip)
    local bySrc = state.shares[src]
    if not bySrc then
        bySrc = {}
        state.shares[src] = bySrc
    end
    local byDst = bySrc[dst]
    if not byDst then
        byDst = {}
        bySrc[dst] = byDst
    end
    local share = byDst[chip]
    if share then return share[1], share[2], share[3] end
    -- Past the budget even asking what is counted costs too much over all chips and frames: next frame.
    if spent >= RUNS_PER_FRAME then
        pending = true
        return nil
    end
    local n, back, paths = Budget(Plan.Share, src, dst, chip)
    if n then byDst[chip] = { n, back, paths } end
    return n, back, paths
end

local function NewCard(index)
    local card = Button(popup.content, 100, CARD_H)
    card.picture = M.FramePicture.Create(card, 92, PIC_H)
    card.picture:SetPoint("TOP", card, "TOP", 0, -4)
    card.mark = Mark(card, false)
    card.dot = Mark(card, true)
    card.mark:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -(PIC_H + 12))
    card.dot:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -(PIC_H + 12))
    card.name = Text(card, "GameFontNormal", T.colors.title, "control")
    card.name:SetPoint("LEFT", card.mark, "RIGHT", 6, 0)
    card.name:SetPoint("RIGHT", card, "RIGHT", -6, 0)
    -- Leave room for a second line when the frame lacks a selected part.
    card.line = Text(card, "GameFontHighlightSmall", T.colors.muted)
    card.line:SetPoint("TOPLEFT", card, "TOPLEFT", 28, -(PIC_H + 30))
    card.line:SetPoint("RIGHT", card, "RIGHT", -6, 0)
    card.line:SetJustifyV("TOP")
    card.line:SetWordWrap(true)
    card.line:SetMaxLines(2)
    card:SetScript("OnClick", function(self) Window.Pick(self.scope) end)
    popup.cards[index] = card
    return card
end
local function NewChip(index)
    local chip = Button(popup, 80, CHIP_H)
    chip.mark = Mark(chip, false)
    chip.mark:SetPoint("LEFT", chip, "LEFT", 8, 0)
    chip.name = Text(chip, "GameFontHighlightSmall", T.colors.text, "control")
    chip.name:SetPoint("TOPLEFT", chip, "TOPLEFT", 28, -3)
    chip.count = Text(chip, "GameFontHighlightSmall", T.colors.muted)
    chip.count:SetPoint("BOTTOMLEFT", chip, "BOTTOMLEFT", 28, 3)
    chip:SetScript("OnClick", function(self) Window.Tick(self.chip) end)
    popup.chips[index] = chip
    return chip
end

local function Tab(key, title)
    local tab = T.StyleTabButton(Button(popup, (WIDTH - 2 * PAD - GAP) / 2, TAB_H))
    tab.title = Text(tab, "GameFontNormal", T.colors.title, "section")
    tab.title:SetPoint("TOPLEFT", tab, "TOPLEFT", 14, -7)
    tab.title:SetText(M.Tr(title))
    tab.sub = Text(tab, "GameFontHighlightSmall", T.colors.muted)
    tab.sub:SetPoint("TOPLEFT", tab, "TOPLEFT", 14, -25)
    tab:SetScript("OnClick", function() Window.SetTab(key) end)
    return tab
end

local function Build()
    popup = M.CreateMenuPopupPanel(UIParent, { solid = true })
    -- Created shown: hidden first, so the first Show runs OnShow (which listens for clicks outside).
    popup:Hide()
    popup:SetSize(WIDTH, 400)
    popup:SetClampedToScreen(true)
    popup:EnableKeyboard(true)
    popup:SetPropagateKeyboardInput(true)
    popup:SetScript("OnKeyDown", function(self, key)
        local escape = key == "ESCAPE"
        if not InCombatLockdown() then self:SetPropagateKeyboardInput(not escape) end
        if escape then self:Hide() end
    end)
    popup.cards, popup.chips, popup.heads = {}, {}, {}
    popup.from = Tab("from", "Copy from…")
    popup.from:SetPoint("TOPLEFT", popup, "TOPLEFT", PAD, -PAD)
    popup.to = Tab("to", "Copy to…")
    popup.to:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -PAD, -PAD)
    popup.heading = Text(popup, "GameFontNormal", T.colors.title, "section")
    popup.heading:SetPoint("TOPLEFT", popup, "TOPLEFT", PAD, -(PAD + TAB_H + 12))
    popup.all = Button(popup, 96, 22)
    popup.all:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -PAD, -(PAD + TAB_H + 8))
    popup.all.mark = Mark(popup.all, false)
    popup.all.mark:SetPoint("LEFT", popup.all, "LEFT", 8, 0)
    popup.all._msuf2Label:ClearAllPoints()
    popup.all._msuf2Label:SetPoint("LEFT", popup.all.mark, "RIGHT", 6, 0)
    popup.all:SetText(M.Tr("All frames"))
    popup.all:SetScript("OnClick", function() Window.PickAll() end)
    local scroll = CreateFrame("ScrollFrame", nil, popup)
    scroll:SetPoint("TOPLEFT", popup, "TOPLEFT", PAD, -(PAD + TAB_H + 36))
    scroll:SetPoint("RIGHT", popup, "RIGHT", -PAD, 0)
    scroll:SetClipsChildren(true)
    popup.content = CreateFrame("Frame", nil, scroll)
    popup.content:SetSize(WIDTH - 2 * PAD, 1)
    scroll:SetScrollChild(popup.content)
    T.StyleScrollFrame(scroll, popup)
    popup.scroll = scroll
    popup.result = Text(popup, "GameFontNormal", T.colors.title, "section")
    popup.result:SetText(M.Tr("Result"))
    local half = (WIDTH - 2 * PAD - 24) / 2
    popup.now = M.FramePicture.Create(popup, half, RESULT_H)
    popup.after = M.FramePicture.Create(popup, half, RESULT_H)
    for _, picture in ipairs({ popup.now, popup.after }) do
        local back = popup:CreateTexture(nil, "ARTWORK")
        back:SetAllPoints(picture)
        back:SetColorTexture(0, 0, 0, 0.35)
        picture.back = back
    end
    popup.arrow = Text(popup, "GameFontNormal", T.colors.accent)
    popup.arrow:SetText(">")
    popup.arrow:SetPoint("LEFT", popup.now, "RIGHT", 9, 0)
    popup.after:SetPoint("LEFT", popup.now, "RIGHT", 24, 0)
    popup.nowName = Text(popup, "GameFontHighlightSmall", T.colors.text)
    popup.nowName:SetPoint("TOP", popup.now, "BOTTOM", 0, -4)
    popup.afterName = Text(popup, "GameFontHighlightSmall", T.colors.accent)
    popup.afterName:SetPoint("TOP", popup.after, "BOTTOM", 0, -4)
    popup.what = Text(popup, "GameFontNormal", T.colors.title, "section")
    popup.what:SetText(M.Tr("What to copy"))
    popup.note = Text(popup, "GameFontHighlightSmall", T.colors.warning)
    popup.run = Button(popup, 150, BUTTON_H, RUN_OPTS)
    popup.run._msuf2Label:SetJustifyH("CENTER")
    popup.run:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -PAD, PAD)
    popup.run:SetScript("OnClick", function() Window.Run() end)
    popup.cancel = Button(popup, 90, BUTTON_H)
    popup.cancel._msuf2Label:SetJustifyH("CENTER")
    popup.cancel:SetText(M.Tr("Cancel"))
    popup.cancel:SetPoint("RIGHT", popup.run, "LEFT", -GAP, 0)
    popup.cancel:SetScript("OnClick", function() popup:Hide() end)
    -- Click outside closes, as the menu's dropdowns do; combat start closes too.
    popup:SetScript("OnEvent", function(self, event)
        -- The Copy… button toggles the window itself.
        if event == "PLAYER_REGEN_DISABLED" or not self:IsMouseOver() and not (state.anchor and state.anchor:IsMouseOver()) then
            self:Hide()
        end
    end)
    popup:SetScript("OnShow", function(self)
        self:RegisterEvent("GLOBAL_MOUSE_DOWN")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
    end)
    popup:SetScript("OnHide", function(self)
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        self:UnregisterEvent("PLAYER_REGEN_DISABLED")
        -- Nothing of the window listens, waits or keeps private profiles while it is closed.
        if state.timer then state.timer:Cancel() end
        state.timer = nil
        for _, card in ipairs(self.cards) do card.picture:Rest() end
        self.now:Rest()
        self.after:Rest()
        self.after.trial = nil
        Plan.Begin()
    end)
end

-- A picture still showing what the window cached: a hidden picture rests (its scene stops) and must paint again.
local function Painted(picture, scope) return picture.painted == scope and picture.root:IsActive() end
-- A card's picture: painted once per open (the frame as it is now) and when the card's width changes.
local function PaintPicture(card, scope, width)
    if Painted(card.picture, scope) and card.paintedWidth == width then return end
    if spent >= RUNS_PER_FRAME then
        -- A recycled card shows no other frame's picture while its own waits.
        if card.picture.painted ~= scope then card.picture:Hide() end
        pending = true
        return
    end
    spent = spent + 1
    card.picture:SetSize(width - 8, PIC_H)
    card.picture:Show()
    card.picture:Paint(scope)
    card.picture.painted, card.paintedWidth = scope, width
end
local function PlaceCard(index, scope, x, y, width)
    local card = popup.cards[index] or NewCard(index)
    card.scope = scope
    card:SetSize(width, CARD_H)
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", popup.content, "TOPLEFT", x, -y)
    card:Show()
    card.name:SetText(Plan.Label(scope))
    PaintPicture(card, scope, width)
    return card
end
local function HideFrom(list, first)
    for i = first, #list do list[i]:Hide() end
end
-- The section heads of Copy to… from index first on, each with its rest text.
local function HideHeads(first)
    for i = first, #popup.heads do
        popup.heads[i]:Hide()
        popup.heads[i].rest:Hide()
    end
end
local function Candidates()
    local list = {}
    for _, scope in ipairs(Plan.Frames()) do
        if scope ~= state.scope then list[#list + 1] = scope end
    end
    return list
end

-- Copy from…: one card per frame, one choice. Returns the cards' height and the chosen frame.
local function PaintFromCards(list, choice)
    local columns = 5
    local width = (WIDTH - 2 * PAD - (columns - 1) * GAP) / columns
    for i, src in ipairs(list) do
        local col, row = (i - 1) % columns, math.floor((i - 1) / columns)
        local card = PlaceCard(i, src, col * (width + GAP), row * (CARD_H + GAP), width)
        local n = Try(src, state.scope)
        card.mark:Hide()
        card.dot:Show()
        PaintMark(card.dot, src == choice)
        card:SetActive(src == choice)
        card.line:SetText(Join(Changes(n), not Plan.FrameOn(src) and M.Tr("Off") or nil))
        card.picture:SetMuted(n == 0)
    end
    HideFrom(popup.cards, #list + 1)
    HideHeads(1)
    return math.ceil(#list / columns) * (CARD_H + GAP) - GAP
end

-- The card line of Copy to…: what the frame gets, what it cannot take, whether it is off.
local function ToLine(dst, n, part)
    local line = Changes(n)
    if n and n > 0 then
        if part then line = M.Tr(part.label) end
        line = Join(line, Plan.Note(state.scope, dst, state.manual))
    end
    return Join(line, not Plan.FrameOn(dst) and M.Tr("Off") or nil)
end
local function Head(index, title, rest, y)
    local head = popup.heads[index]
    if not head then
        head = Text(popup.content, "GameFontNormal", T.colors.title, "section")
        head.rest = Text(popup.content, "GameFontHighlightSmall", T.colors.muted)
        head.rest:SetPoint("LEFT", head, "RIGHT", 8, 0)
        popup.heads[index] = head
    end
    head:ClearAllPoints()
    head:SetPoint("TOPLEFT", popup.content, "TOPLEFT", 0, -y)
    head:SetText(title)
    head.rest:SetText(rest)
    head:Show()
    head.rest:Show()
end
-- Copy to…: cards with ticks, the same size first (wide cards), then the other sizes. Returns the cards' height.
local function PaintToCards(list)
    local same, rest, smaller = {}, {}, true
    for _, dst in ipairs(list) do
        local class = Plan.SizeClass(state.scope, dst)
        if class == "same" then same[#same + 1] = dst else rest[#rest + 1] = dst end
        if class == "other" then smaller = false end
    end
    local columns = 4
    local width = (WIDTH - 2 * PAD - (columns - 1) * GAP) / columns
    local y, index, heads = 0, 0, 0
    for group = 1, 2 do
        local scopes = group == 1 and same or rest
        if #scopes > 0 then
            heads = heads + 1
            if group == 1 then
                Head(heads, M.Format("Same size as %s", Plan.Label(state.scope)), "", y)
            else
                Head(heads, M.Tr(smaller and "Smaller frames" or "Other sizes"), "", y)
            end
            y = y + 22
            local span = group == 1 and 2 or 1
            local perRow = columns / span
            for i, dst in ipairs(scopes) do
                index = index + 1
                local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
                local cardWidth = span * width + (span - 1) * GAP
                local card = PlaceCard(index, dst, col * (cardWidth + GAP), y + row * (CARD_H + GAP), cardWidth)
                local n = Try(state.scope, dst)
                card.dot:Hide()
                card.mark:Show()
                PaintMark(card.mark, state.picked[dst] == true)
                card:SetActive(state.picked[dst] == true)
                card.changes = n
                card.picture:SetMuted(n == 0)
            end
            y = y + math.ceil(#scopes / perRow) * (CARD_H + GAP) + 4
        end
    end
    HideFrom(popup.cards, index + 1)
    HideHeads(heads + 1)
    return y - GAP - 4
end

-- The chips of the copies the window would run ({ src, dst } each): a chip shows where it would change something (the
-- size chips and the player's ticks always), ticked when a copy takes it. Its count is its share of the copies' counts
-- (the ticked chips' counts add up to them), or what ticking it would add; and the size chip it holds sizes back for.
local function ChipStates(copies, parts)
    local states = {}
    for _, chip in ipairs(Plan.CHIPS) do
        local raidPaths, raidTakes
        local offered, on, potential, effective, counting, holder = false, false, 0, 0, false, nil
        for _, pair in ipairs(copies) do
            if Plan.Offers(pair[1], pair[2], chip) then
                offered = true
                local takes = Plan.ChipOn(chip, Plan.SizeClass(pair[1], pair[2]) == "same", state.manual)
                on = on or takes
                local n, back, paths = 0, 0
                if takes or not chip.size then n, back, paths = Share(pair[1], pair[2], chip) end
                if parts and takes and n and n > 0 and n == pair.total then parts[pair[2]] = chip end
                if paths then
                    if raidPaths and raidTakes == takes then
                        for path in pairs(paths) do
                            if raidPaths[path] then n = n - 1 end
                        end
                    end
                    raidPaths, raidTakes = paths, takes
                end
                counting = counting or n == nil
                potential = potential + (n or 0)
                if takes then
                    effective = effective + (n or 0)
                    -- The size chip of the pair's family takes them (Frame size, Size and layout); between a unit frame
                    -- and a group none does.
                    if (back or 0) > 0 then
                        for _, size in ipairs(Plan.CHIPS) do
                            if size.size and Plan.Offers(pair[1], pair[2], size) then holder = size end
                        end
                    end
                end
            end
        end
        -- Keep the current selection in place while recounting. Append newly relevant parts after the existing ones.
        local slots = state.slots
        local slot = slots and slots[chip]
        if offered and (slot or chip.size or not slots and counting or potential ~= 0 or state.manual[chip.id] ~= nil) then
            if slots and not slot then
                slots.count = slots.count + 1
                slot, slots[chip] = slots.count, slots.count
            end
            states[slot or #states + 1] = { chip, on, not counting and (on and effective or potential) or nil, holder }
        end
    end
    return states
end
-- Lays the chips out in rows from y; returns the rows' height.
local function PaintChips(states, y)
    local width = math.floor((WIDTH - 2 * PAD - 12) / 3)
    local x, rowY = 0, 0
    for i, item in ipairs(states) do
        local button = popup.chips[i] or NewChip(i)
        local chip, on, n, holder = item[1], item[2], item[3], item[4]
        button.chip, button.on = chip, on
        button.name:SetText(M.Tr(chip.label))
        -- An unticked size chip has no count: ticked, it takes the frame size and every chip's sizes and positions.
        local counted = on or not chip.size
        local count = counted and (n and tostring(n) or "…") or ""
        -- Sizes the chip would copy wait for the size chip: said on the chip, not dropped silently.
        if holder then count = M.Format("%s · sizes with %s", count, M.Tr(holder.label)) end
        button.count:SetText(count)
        PaintMark(button.mark, on)
        button:SetActive(on)
        -- Count digits and the optional size hint must not move any button under the pointer.
        if i > 1 and (i - 1) % 3 == 0 then x, rowY = 0, rowY + CHIP_H + 4 end
        button:SetWidth(width)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", popup, "TOPLEFT", PAD + x, -(y + rowY))
        button:Show()
        x = x + width + 6
    end
    HideFrom(popup.chips, #states + 1)
    return #states > 0 and rowY + CHIP_H or 0
end

-- The window's height may reach from its button down to the menu's undo strip (or the menu window's bottom, or the
-- screen's).
local function MaxHeight()
    local anchor, strip, frame = state.anchor, M.historyControls, M.frame
    local scale = popup:GetEffectiveScale()
    local top = anchor:GetBottom() and anchor:GetBottom() * anchor:GetEffectiveScale() / scale or UIParent:GetHeight()
    local bottom = 0
    if strip and strip:IsShown() and strip:GetTop() then
        bottom = strip:GetTop() * strip:GetEffectiveScale() / scale
    elseif frame and frame:IsShown() and frame:GetBottom() then
        bottom = frame:GetBottom() * frame:GetEffectiveScale() / scale
    end
    return math.max(300, top - bottom - 16)
end
local CARDS_TOP = PAD + TAB_H + 36

-- Lays out Result, What to copy, the note and the buttons under the cards; the cards get the height that is left.
local function Layout(cardsHeight, from, states, note)
    local resultH = from and 22 + RESULT_H + 26 or 0
    -- The chip rows' height depends only on the chips, so lay them out once at 0 to measure.
    local chipsH = PaintChips(states, 0)
    local below = 12 + resultH + 22 + chipsH + (note and 22 or 0) + 12 + BUTTON_H + PAD
    local visible = math.max(math.min(cardsHeight, CARD_H + 30), math.min(cardsHeight, MaxHeight() - CARDS_TOP - below))
    popup.scroll:SetHeight(math.max(1, visible))
    popup.content:SetHeight(math.max(1, cardsHeight))
    local y = CARDS_TOP + visible + 12
    popup.result:SetShown(from)
    popup.now:SetShown(from)
    popup.after:SetShown(from)
    popup.now.back:SetShown(from)
    popup.after.back:SetShown(from)
    popup.arrow:SetShown(from)
    popup.nowName:SetShown(from)
    popup.afterName:SetShown(from)
    if from then
        popup.result:ClearAllPoints()
        popup.result:SetPoint("TOPLEFT", popup, "TOPLEFT", PAD, -y)
        popup.now:ClearAllPoints()
        popup.now:SetPoint("TOPLEFT", popup, "TOPLEFT", PAD, -(y + 22))
        y = y + resultH
    end
    popup.what:ClearAllPoints()
    popup.what:SetPoint("TOPLEFT", popup, "TOPLEFT", PAD, -y)
    PaintChips(states, y + 22)
    y = y + 22 + chipsH
    popup.note:SetShown(note ~= nil)
    if note then
        popup.note:SetText(note)
        popup.note:ClearAllPoints()
        popup.note:SetPoint("TOPLEFT", popup, "TOPLEFT", PAD, -(y + 6))
        popup.note:SetPoint("RIGHT", popup, "RIGHT", -PAD, 0)
        y = y + 22
    end
    popup:SetHeight(y + 12 + BUTTON_H + PAD)
end

local function PaintResult(choice, n, trial)
    local scope = state.scope
    if not Painted(popup.now, scope) then
        popup.now:Paint(scope)
        popup.now.painted = scope
    end
    local after = n and n > 0 and trial or false
    if not Painted(popup.after, scope) or popup.after.trial ~= after then
        popup.after:Paint(scope, after or nil)
        popup.after.painted, popup.after.trial = scope, after
    end
    popup.nowName:SetText(M.Format("%s now", Plan.Label(scope)))
    popup.afterName:SetText(M.Format("%s like %s", Plan.Label(scope), Plan.Label(choice)))
end

local function PaintFrom(list)
    local scope = state.scope
    local choice = state.choice[scope]
    local known = false
    for _, src in ipairs(list) do known = known or src == choice end
    if not known then choice = list[1] end
    state.choice[scope] = choice
    popup.heading:SetText(M.Format("Which frame should %s look like?", Plan.Label(scope)))
    -- The chosen copy's private profile first (the after-picture); its card then reads the count.
    local n, trial = Budget(Plan.Trial, choice, scope)
    local height = PaintFromCards(list, choice)
    PaintResult(choice, n, trial)
    local note = Plan.Note(choice, scope, state.manual)
    Layout(height, true, ChipStates({ { choice, scope } }), note and Plan.Label(scope) .. ": " .. note or nil)
    popup.run:SetText(M.Format("Copy from %s", Plan.Label(choice)))
    W.SetControlEnabled(popup.run, n ~= nil and n > 0)
end

-- Copy to…: the picked frames ({ src, dst } each), those of them the copy would change (what the button names and Run
-- copies), and whether a picked frame is still being counted.
local function PickedCopies(list)
    local picked, changed, counting = {}, {}, false
    for _, dst in ipairs(list) do
        if state.picked[dst] then
            local pair = { state.scope, dst }
            picked[#picked + 1] = pair
            local n = Plan.Try(state.scope, dst, state.manual, nil, true)
            pair.total = n
            if n == nil then
                counting = true
            elseif n > 0 then
                -- Resolve Priority against the same base as its trial, before a second pick can change that group.
                if dst == "priority" then table.insert(changed, 1, pair) else changed[#changed + 1] = pair end
            end
        end
    end
    return picked, changed, counting
end

local function PaintTo(list)
    popup.heading:SetText("")
    local height = PaintToCards(list)
    local copies, changed, counting = PickedCopies(list)
    local parts = {}
    Layout(height, false, ChipStates(copies, parts), nil)
    for _, card in ipairs(popup.cards) do
        if card:IsShown() then card.line:SetText(ToLine(card.scope, card.changes, parts[card.scope])) end
    end
    local copied = #changed
    popup.run:SetText(copied == 1 and M.Format("Copy to %s", Plan.Label(changed[1][2])) or M.Format("Copy to %d frames", copied))
    W.SetControlEnabled(popup.run, copied > 0 and not counting)
    local all = #copies == #list
    PaintMark(popup.all.mark, all)
end

--- Paints the window from the counts it has; counts still missing come on the next frames.
function Window.Paint()
    if not (popup and popup:IsShown()) then return end
    spent, pending = 0, false
    local from, label = state.tab == "from", Plan.Label(state.scope)
    popup.from:SetActive(from)
    popup.to:SetActive(not from)
    popup.from.sub:SetText(M.Format("%s gets the look of another frame", label))
    popup.to.sub:SetText(M.Format("Other frames get the look of %s", label))
    popup.all:SetShown(not from)
    local list = Candidates()
    if from then PaintFrom(list) else PaintTo(list) end
    -- Quiesce cancels the task (and Schedule refuses one in combat): a task that is not active is gone.
    if pending and not (state.timer and state.timer.active) then
        state.timer = M.MenuTimer.After(0, function()
            state.timer = nil
            Window.Paint()
        end)
    end
end

function Window.Hide()
    if popup then popup:Hide() end
end
function Window.SetTab(key)
    state.slots = nil
    state.tab = key
    Window.Paint()
end
--- A card click: the choice of Copy from…, a tick of Copy to….
function Window.Pick(scope)
    state.slots = nil
    if state.tab == "from" then state.choice[state.scope] = scope else state.picked[scope] = not state.picked[scope] or nil end
    Window.Paint()
end
function Window.PickAll()
    state.slots = nil
    local list = Candidates()
    local all = true
    for _, dst in ipairs(list) do all = all and state.picked[dst] == true end
    for _, dst in ipairs(list) do state.picked[dst] = not all or nil end
    Window.Paint()
end
--- A chip click: the player's own tick, for every frame of the copy.
function Window.Tick(chip)
    local on
    state.slots = { count = 0 }
    for i, button in ipairs(popup.chips) do
        if button:IsShown() then
            state.slots[button.chip], state.slots.count = i, i
            if button.chip == chip then on = button.on end
        end
    end
    state.manual[chip.id] = not on
    state.shares = {}
    Window.Paint()
end

function Window.Run()
    if M.BlockCombatAction() then return end
    local scope, copies, label = state.scope, {}, nil
    if state.tab == "from" then
        local choice = state.choice[scope]
        copies[1] = { choice, scope }
        label = M.Format("Copy from %s to %s", Plan.Label(choice), Plan.Label(scope))
    else
        -- Exactly the frames the button names; nothing while a picked frame is still being counted.
        local _, changed, counting = PickedCopies(Candidates())
        if counting or #changed == 0 then return end
        copies = changed
        label = #copies == 1 and M.Format("Copy %s to %s", Plan.Label(scope), Plan.Label(copies[1][2]))
            or M.Format("Copy %s to %d frames", Plan.Label(scope), #copies)
    end
    local copied = Plan.Run(copies, state.manual, label)
    if copied > 0 then
        M.ShowStatusFeedback(#copies == 1 and M.Format("Copied to %s", Plan.Label(copies[1][2])) or M.Format("Copied to %d frames", copied),
            "ok", 1.8, true)
    else
        M.ShowStatusFeedback(M.Tr("Nothing was copied."), "warning", 2.0)
    end
    local ui = state.ui
    popup:Hide()
    if ui then ui:RefreshSelection() end
end

--- Opens the window of scope under anchor (the editor's Copy… button), or closes it when it is open there.
function Window.Toggle(anchor, ui, scope)
    if popup and popup:IsShown() and state.anchor == anchor and state.scope == scope then
        popup:Hide()
        return false
    end
    if M.BlockCombatAction() then return false end
    if not popup then Build() end
    if not anchor._msuf2CopyWindowHook then
        anchor._msuf2CopyWindowHook = true
        anchor:HookScript("OnHide", function() if state.anchor == anchor then Window.Hide() end end)
    end
    state.ui, state.anchor, state.scope, state.tab = ui, anchor, scope, "from"
    state.manual, state.picked, state.shares, state.slots = {}, {}, {}, nil
    Plan.Begin()
    for _, card in ipairs(popup.cards) do card.picture.painted = nil end
    popup.now.painted, popup.after.painted = nil, nil
    M.ApplyPopupFramePriority(popup)
    -- On UIParent, at the menu's scale.
    if M.frame then popup:SetScale(M.frame:GetEffectiveScale() / UIParent:GetEffectiveScale()) end
    popup:ClearAllPoints()
    popup:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -8)
    popup:Show()
    T.ScrollToTop(popup.scroll)
    Window.Paint()
    return true
end
--- What the editors keep as ui.copyPopup.
Window.api = {
    GetPopup = function() return popup end,
    Hide = Window.Hide,
    Show = function(anchor) return Window.Toggle(anchor, state.ui, state.scope) end,
}
--- The window's state, for the menu's smoke tests.
function Window.State() return state end
