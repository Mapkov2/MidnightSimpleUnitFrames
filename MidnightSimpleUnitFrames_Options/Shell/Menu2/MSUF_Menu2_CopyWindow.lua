-- The Copy window of the unit and group editors: "Copy from…" (this frame takes the look of another) and "Copy to…"
-- (other frames take this frame's look). Count private trials once per selection and spread them over frames.
local _, MSUF = ...
local M = MSUF.MSUF2
local T = M.Theme
local W = M.Widgets
local Plan = M.CopyPlan
local Window = {}
M.CopyWindow = Window

local WIDTH, PAD, GAP = 456, 13, 4
local RUNS_PER_FRAME = 3
local BUTTON_OPTS = { history = false, noSearch = true }
local RUN_OPTS = { history = false, noSearch = true, role = "success" }

-- shares: the counted chip shares by src, dst and chip, for the player's ticks (manual) they were counted with.
local state = { tab = "to", manual = {}, picked = {}, choice = {}, shares = {} }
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

-- Shared compact selector. The current editor scope never changes when direction changes.
local D = {}
M.CopyDialog = D
local function Place(widget, parent, x, y)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
end
D.Place = Place
local function Rule(panel, y)
    local rule = panel:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(0.52, 0.60, 0.70, 0.32)
    rule:SetSize(panel:GetWidth() - 2 * PAD, 1)
    Place(rule, panel, PAD, y)
    return rule
end
local function Action(panel, name, width, fn, options)
    local btn = Button(panel, width, 23, options)
    local text = btn._msuf2Label
    text:ClearAllPoints()
    text:SetPoint("LEFT", btn, "LEFT", 3, 0)
    text:SetPoint("RIGHT", btn, "RIGHT", -3, 0)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    btn:SetText(M.Tr(name))
    btn:SetScript("OnClick", fn)
    return btn
end
D.Action = Action
-- When labels need more space, the second section moves down one row.
local function LabelWidth(fs)
    return math.ceil(fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth())
end
local function Pair(panel, a, b, change, right, y, min)
    local first = Action(panel, a, min, function() change(false) end)
    local second = Action(panel, b, min, function() change(true) end)
    local w1 = math.max(min, LabelWidth(first._msuf2Label) + 18)
    local w2 = math.max(min, LabelWidth(second._msuf2Label) + 18)
    first:SetWidth(w1)
    second:SetWidth(w2)
    Place(second, panel, right - w2, y)
    Place(first, panel, right - w2 - w1 - GAP, y)
    return first, second, right - w2 - w1 - GAP
end
local function Label(panel, muted)
    return Text(panel, muted and "GameFontHighlightSmall" or "GameFontNormal", muted and T.colors.muted or T.colors.title,
        muted and "small" or "control")
end
function D.Close()
    if D.active then D.active:Hide() end
end
function D.New(panel, width, handlers)
    panel:SetSize(width, 300)
    panel:SetClampedToScreen(true)
    panel.title = Label(panel)
    Place(panel.title, panel, PAD, 14)
    panel.close = Action(panel, "x", 21, function() panel:Hide() end)
    Place(panel.close, panel, width - PAD - 21, 10)
    local tabX
    panel.to, panel.from, tabX = Pair(panel, "Copy to", "Copy from", handlers.direction, width - PAD - 28, 10, 78)
    panel.title:SetWidth(tabX - PAD - GAP)
    Rule(panel, 42)
    panel.heading = Label(panel)
    Place(panel.heading, panel, PAD, 50)
    if handlers.targets then
        panel.all, panel.none, panel.targetLeft = Pair(panel, "All", "None", handlers.targets, width - PAD, 46, 45)
    end
    panel.what = Label(panel)
    panel.what:SetText(M.Tr("What to copy"))
    panel.divider = Rule(panel, 104)
    panel.modes = {}
    if handlers.single then
        panel.modes.parts, panel.modes.single, panel.modeX = Pair(panel, "Categories", "Single setting",
            handlers.single, width - PAD, 0, 100)
    end
    panel.checkAll = Action(panel, "All", 65, function() handlers.checks(true) end)
    panel.checkNone = Action(panel, "None", 70, function() handlers.checks(false) end)
    panel.counter = Label(panel, true)
    panel.counter:SetJustifyH("RIGHT")
    panel.footer = Rule(panel, 240)
    panel.run = Action(panel, "Copy", 144, handlers.run, RUN_OPTS)
    panel.run:SetHeight(28)
    panel.path, panel.detail = Label(panel), Label(panel, true)
    panel.run:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -PAD, 12)
    panel.path:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PAD, 27)
    panel.detail:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PAD, 10)
    M.AddTooltip(panel.run, function() return panel.path:GetText() end, function() return panel.detail:GetText() end, { hook = true })
    panel:EnableKeyboard(true)
    panel:SetPropagateKeyboardInput(true)
    panel:SetScript("OnKeyDown", function(self, key)
        local escape = key == "ESCAPE" and not W.IsDropdownOpen()
        if not InCombatLockdown() then self:SetPropagateKeyboardInput(not escape) end
        if escape then self:Hide() end
    end)
    panel:SetScript("OnShow", function(self)
        if D.active ~= self then D.Close() end
        D.active = self
        if W.IsDropdownOpen() then W.CloseDropdown() end
        self:RegisterEvent("GLOBAL_MOUSE_DOWN")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
    end)
    panel:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" or not self:IsMouseOver() and not W.IsDropdownOpen()
            and not (self.ownerButton and self.ownerButton:IsMouseOver()) then self:Hide() end
    end)
    panel:SetScript("OnHide", function(self)
        if D.active == self then D.active = nil end
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        self:UnregisterEvent("PLAYER_REGEN_DISABLED")
        if handlers.closed then handlers.closed() end
    end)
end
function D.Top(panel, title, from, multiple, count)
    panel.title:SetText(title)
    panel.from:SetActive(from)
    panel.to:SetActive(not from)
    local label = M.Tr(from and "Source" or multiple and "Destinations" or "Destination")
    panel.heading:SetText(not from and multiple and (label .. "  (" .. count .. ")") or label)
    if panel.all then panel.all:SetShown(not from) panel.none:SetShown(not from) end
end
function D.What(panel, y, single)
    Place(panel.divider, panel, PAD, y)
    Place(panel.what, panel, PAD, y + 13)
    if not panel.modeX then return y + 36 end
    local offset = LabelWidth(panel.what) + PAD + GAP > panel.modeX and 28 or 8
    for key, btn in pairs(panel.modes) do
        btn:SetActive((key == "single") == single)
        local _, _, _, x = btn:GetPoint()
        Place(btn, panel, x, y + offset)
    end
    return y + offset + 30
end
function D.Bottom(panel, y, selected, total, path, detail, action, enabled)
    local categories = total ~= nil and total > 0
    panel.checkAll:SetShown(categories)
    panel.checkNone:SetShown(categories)
    panel.counter:SetShown(categories)
    if categories then
        Place(panel.checkAll, panel, PAD, y + 3)
        Place(panel.checkNone, panel, PAD + 70, y + 3)
        panel.counter:SetText(M.Format("%d of %d selected", selected, total))
        panel.counter:ClearAllPoints()
        panel.counter:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD, -(y + 8))
        y = y + 29
    end
    Place(panel.footer, panel, PAD, y + 7)
    panel:SetHeight(y + 59)
    panel.run:SetText(action)
    local wide = math.min(panel:GetWidth() * .52, math.max(128, LabelWidth(panel.run._msuf2Label) + 24))
    panel.run:SetWidth(wide)
    local room = panel:GetWidth() - 2 * PAD - wide - 10
    panel.path:SetWidth(room)
    panel.detail:SetWidth(room)
    panel.path:SetText(path)
    panel.detail:SetText(detail)
    W.SetControlEnabled(panel.run, enabled)
end
-- Shared single-field summary for frame dimensions and the Suite's bar picker.
function D.Comparison(panel, y, lines)
    local text = panel.comparison
    if not lines or not lines[1] then
        if text then text:Hide() end
        return y
    end
    if not text then
        text = Text(panel)
        text:SetWordWrap(true)
        panel.comparison = text
    end
    Place(text, panel, PAD, y)
    text:SetWidth(panel:GetWidth() - 2 * PAD)
    text:SetText(table.concat(lines, "    ·    "))
    text:Show()
    return y + math.ceil(text:GetStringHeight()) + GAP
end

local function PreviewFixed(check, old, new, on)
    local text = check.compare
    local value = old or ""
    if on and new then
        value = old and old ~= new and old .. " -> " .. new or new
    end
    text:SetText(value)
    local label = check._msuf2Label
    local wide = math.min(173, LabelWidth(text))
    local below = value ~= "" and LabelWidth(label) + wide + GAP > 173
    label:SetWidth(below and 173 or math.max(1, 173 - wide - GAP))
    text:ClearAllPoints()
    text:SetPoint("RIGHT", check, "RIGHT", 181, below and -16 or 0)
    text:SetWidth(math.max(1, wide))
    local c = on and T.colors.accent or T.colors.muted
    text:SetTextColor(c[1], c[2], c[3])
    return below
end

-- For a row's Copy action the field is fixed. Keep disabled frames visible with their
-- reason. Only a frame that actually overrides that field can serve as its source.
function D.Fixed(opts)
    local box, from, source
    local api, checks = {}, {}
    local function Refresh()
        local picked, current, other = 0, nil, nil
        local label = opts.setting()
        local here, below = opts.value(opts.scope()), false
        for i, item in ipairs(opts.targets) do
            local check = checks[i]
            local valid, why = opts.available(item.key, from)
            W.SetControlEnabled(check, valid)
            W.SetControlDisabledReason(check, not valid and why or nil)
            local on = valid and (from and item.key == source or not from and opts.selected[item.key])
            check:SetChecked(on == true)
            local value = valid and opts.value(item.key) or nil
            local old, new = value, here
            if from and on then old, new = here, value end
            if PreviewFixed(check, valid and old or nil, new, on) then below = true end
            if on then picked, other = picked + 1, M.Tr(item.label) end
            if item.key == opts.scope() then current = M.Tr(item.label) end
        end
        current = current or M.CopyPlan.Label(opts.scope())
        D.Top(box, M.Tr("Single setting") .. "  /  " .. current, from, true, picked)
        local step = below and 42 or 28
        for i, check in ipairs(checks) do
            Place(check, box, PAD + (i - 1) % 2 * 217, 74 + math.floor((i - 1) / 2) * step)
            check:_msuf2UpdateToggleProxyBounds()
            check._msuf2LabelHit:SetWidth(213)
        end
        local y = D.What(box, 78 + math.ceil(#checks / 2) * step, false)
        local incoming = here
        if from then incoming = picked > 0 and opts.value(source) or nil end
        box.what:SetText(M.Tr("What to copy") .. "    " .. label .. (incoming and "  " .. incoming or ""))
        local action = picked == 0 and M.Tr("Copy") or from and M.Format("Copy from %s", other)
            or picked == 1 and M.Format("Copy to %s", other) or M.Format("Copy to %d frames", picked)
        local path = picked > 1 and M.Format("Copy %s to %d frames", current, picked)
            or from and (other or M.Tr("None")) .. "  >  " .. current or current .. "  >  " .. (other or M.Tr("None"))
        D.Bottom(box, y, 0, nil, path, label, action, picked > 0)
    end
    local function Build()
        box = M.CreateMenuPopupPanel(UIParent, { solid = true })
        box:Hide()
        D.New(box, WIDTH, {
            direction = function(reverse) from = reverse Refresh() end,
            targets = function(none)
                for _, t in ipairs(opts.targets) do opts.selected[t.key] = not none and opts.available(t.key) or nil end
                Refresh()
            end,
            run = function() if box:IsShown() and (not from or source) then opts.run(api, from and source or nil) end end,
        })
        box.what:SetWidth(WIDTH - 2 * PAD)
        box._runBtn, box._checks = box.run, checks
        for i, item in ipairs(opts.targets) do
            local check = W.ToggleAt(box, item.label, PAD + (i - 1) % 2 * 217, -74 - math.floor((i - 1) / 2) * 28, 173)
            check._msuf2SkipHistoryCheckpoint = true
            check.compare = Text(box)
            check.compare:SetJustifyH("RIGHT")
            check:SetScript("OnClick", function(self)
                if from then source = item.key else opts.selected[item.key] = self:GetChecked() == true end
                Refresh()
            end)
            M.AddTooltip(check, item.label, nil, { hook = true, labelHit = true })
            checks[i] = check
        end
    end
    function api.GetPopup() return box end
    function api.Hide() if box then box:Hide() end end
    function api.Show(button)
        if M.BlockCombatAction() then return end
        if not box then Build() end
        box.ownerButton, from, source = button, false, nil
        Refresh()
        M.ApplyPopupFramePriority(box)
        if M.frame then box:SetScale(M.frame:GetEffectiveScale() / UIParent:GetEffectiveScale()) end
        box:ClearAllPoints()
        local bottom = button:GetBottom()
        if bottom and bottom < box:GetHeight() + 8 then
            box:SetPoint("BOTTOMRIGHT", button, "TOPRIGHT", 0, 8)
        else
            box:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -8)
        end
        box:Show()
    end
    return api
end

local SHORT = { targettarget = "ToT", focustarget = "FT", pettarget = "PT" }
local function NewCard(index)
    local card = Button(popup, 60, 25)
    card.name = card._msuf2Label
    card.mark, card.dot = Mark(card, false), Mark(card, true)
    card.mark:SetPoint("LEFT", card, "LEFT", 6, 0)
    card.dot:SetPoint("LEFT", card, "LEFT", 6, 0)
    card:SetScript("OnClick", function(self) Window.Pick(self.scope) end)
    M.AddTooltip(card, function() return Plan.Label(card.scope) end, function() return card.detail end, { hook = true })
    popup.cards[index] = card
    return card
end
local function NewChip(index)
    local chip = W.ToggleAt(popup, "", PAD, -120, (WIDTH - 2 * PAD - GAP) / 2 - 38)
    chip._msuf2SkipHistoryCheckpoint = true
    chip.partial = chip:CreateTexture(nil, "OVERLAY")
    chip.partial:SetSize(11, 3)
    chip.partial:SetPoint("CENTER")
    chip.partial:SetColorTexture(T.colors.accent[1], T.colors.accent[2], T.colors.accent[3], 1)
    chip.name = chip._msuf2Label
    chip.name:SetWordWrap(false)
    chip:SetScript("OnClick", function(self) Window.Tick(self.chip) end)
    M.AddTooltip(chip, function() return M.Tr(chip.chip.label) end, function() return chip.detail end,
        { hook = true, labelHit = true })
    popup.chips[index] = chip
    return chip
end
local function Build()
    popup = M.CreateMenuPopupPanel(UIParent, { solid = true })
    popup:Hide()
    popup.cards, popup.chips, popup.fields = {}, {}, {}
    D.New(popup, WIDTH, {
        direction = function(from) Window.SetTab(from and "from" or "to") end,
        single = function(on) Window.SetField(on and (state.lastField or "width") or "parts") end,
        targets = function(none) Window.PickAll(not none) end,
        checks = function(on)
            if on then
                for _, button in ipairs(popup.chips) do
                    if button:IsShown() then state.manual[button.chip.id] = true end
                end
            else
                for _, chip in ipairs(Plan.CHIPS) do state.manual[chip.id] = false end
            end
            state.shares = {}
            Window.Paint()
        end,
        run = function() Window.Run() end,
        closed = function()
            if state.timer then state.timer:Cancel() end
            state.timer = nil
            Plan.Begin()
        end,
    })
    popup.family = Action(popup, "", 130, function()
        state.expanded = not state.expanded
        Window.Paint()
    end)
    for _, key in ipairs({ "width", "height" }) do
        local field = Action(popup, "", (WIDTH - 2 * PAD - GAP) / 2, function() Window.SetField(key) end)
        popup.fields[key] = field
    end
    popup.note = Label(popup, true)
end
local function HideFrom(list, first)
    for i = first, #list do W.SetControlShown(list[i], false) end
end
local function Candidates()
    local list, others = {}, {}
    local source = state.tab == "from" and state.choice[state.scope]
    for _, scope in ipairs(Plan.Frames()) do
        if scope ~= state.scope then
            if Plan.Family(scope, state.scope) == "cross" then
                -- Keep explicit picks visible and included in the copy when collapsing the alternatives.
                local picked = source == scope or state.tab == "to" and state.picked[scope]
                if (state.expanded or picked) and not state.manual.field then others[#others + 1] = scope end
            else list[#list + 1] = scope end
        end
    end
    list.split = #list
    for _, other in ipairs(others) do list[#list + 1] = other end
    return list
end
local function ToLine(dst, n, part)
    local line = Changes(n)
    if n and n > 0 then
        if part then line = Join(line, M.Tr(part.label)) end
        line = Join(line, Plan.Note(state.scope, dst, state.manual))
    end
    return Join(line, not Plan.FrameOn(dst) and M.Tr("Off") or nil)
end
local function PaintRow(list, first, last, y, from)
    local total, count = 0, last - first + 1
    if count <= 0 then return y end
    local marks = count <= 4
    for i = first, last do
        local scope = list[i]
        local card = popup.cards[i] or NewCard(i)
        local label = SHORT[scope] and M.Tr(SHORT[scope]) or Plan.Label(scope)
        if card.scope ~= scope or card.marks ~= marks then
            card.scope, card.marks = scope, marks
            card:SetText(label)
            card.name:ClearAllPoints()
            card.name:SetJustifyH("CENTER")
            card.name:SetWordWrap(false)
            card.name:SetPoint("LEFT", card, "LEFT", marks and 24 or 2, 0)
            card.name:SetPoint("RIGHT", card, "RIGHT", -2, 0)
            card.width = math.max(32, LabelWidth(card.name) + (marks and 33 or 11))
        end
        total = total + card.width
    end
    local per = total + GAP * (count - 1) > WIDTH - 2 * PAD and math.ceil(count / 2) or count
    for start = first, last, per do
        local stop = math.min(start + per - 1, last)
        local sum, x = 0, PAD
        for i = start, stop do sum = sum + popup.cards[i].width end
        local extra = (WIDTH - 2 * PAD - GAP * (stop - start) - sum) / (stop - start + 1)
        for i = start, stop do
            local card = popup.cards[i]
            local scope = card.scope
            local on = from and state.choice[state.scope] == scope or not from and state.picked[scope] == true
            card.dot:SetShown(marks and from)
            card.mark:SetShown(marks and not from)
            if marks then PaintMark(from and card.dot or card.mark, on) end
            card:SetActive(on)
            card:SetWidth(card.width + extra)
            Place(card, popup, x, y)
            x = x + card.width + extra + GAP
            W.SetControlShown(card, true)
            if from then
                card.detail = Join(Changes(Try(scope, state.scope)), not Plan.FrameOn(scope) and M.Tr("Off") or nil)
            else card.changes = Try(state.scope, scope) end
        end
        y = y + 29
    end
    return y
end
local function Targets(list, from)
    local choice = state.choice[state.scope]
    local known, count = false, 0
    for _, peer in ipairs(list) do
        if peer == choice then known = true end
        if state.picked[peer] then count = count + 1 end
    end
    if from and not known then state.choice[state.scope] = list[1] end
    local cross = false
    for i = list.split + 1, #list do
        if from and state.choice[state.scope] == list[i] or not from and state.picked[list[i]] then cross = true end
    end
    W.SetControlEnabled(popup.modes.single, not cross)
    W.SetControlDisabledReason(popup.modes.single, cross and M.Tr("Select frames of the same type to copy one dimension.") or nil)
    local group = Plan.IsGroup(state.scope)
    local name = M.Tr(group and "Group Frames" or "Unit Frames")
    D.Top(popup, name .. "  /  " .. Plan.Label(state.scope), from, true, count)
    local family = popup.family
    family:SetShown(not state.manual.field)
    local y = 73
    if not state.manual.field then
        family:SetText((state.expanded and "- " or "+ ") .. M.Tr(group and "Unit Frames" or "Group Frames"))
        local width = math.max(110, LabelWidth(family._msuf2Label) + 18)
        local right = from and WIDTH - PAD or popup.targetLeft - GAP
        local fold = right - width < PAD + LabelWidth(popup.heading) + GAP
        family:SetWidth(width)
        Place(family, popup, right - width, fold and y or 46)
        if fold then y = y + 27 end
    end
    y = PaintRow(list, 1, list.split, y, from)
    y = PaintRow(list, list.split + 1, #list, y, from)
    HideFrom(popup.cards, #list + 1)
    return D.What(popup, y + 6, state.manual.field ~= nil)
end

-- The chips of the copies the window would run ({ src, dst } each): a chip shows where it would change something (the
-- size chips and the player's ticks always), ticked when a copy takes it. Its count is its share of the copies' counts
-- (the ticked chips' counts add up to them), or what ticking it would add; and the size chip it holds sizes back for.
local function ChipStates(copies, parts)
    if state.manual.field then return {} end
    local states = {}
    for _, chip in ipairs(Plan.CHIPS) do
        local raidPaths, raidTakes
        local included, eligible, targets = 0, 0, nil
        local offered, on, potential, effective, counting, holder = false, false, 0, 0, false, nil
        for _, pair in ipairs(copies) do
            if Plan.Offers(pair[1], pair[2], chip) then
                offered = true
                local takes = Plan.ChipOn(chip, Plan.SizeClass(pair[1], pair[2]) == "same", state.manual)
                eligible = eligible + 1
                if takes then
                    included = included + 1
                    if #copies > 1 then
                        targets = targets or {}
                        targets[included] = Plan.Label(pair[2])
                    end
                end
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
        if #copies == 0 and Plan.Offers(state.scope, state.scope, chip) then
            offered, on = true, Plan.ChipOn(chip, false, state.manual)
        end
        if offered then
            local partial = included > 0 and included < eligible
            if included == #copies then targets = nil end
            states[#states + 1] = { chip, on, not counting and (on and effective or potential) or nil, holder,
                partial = partial, targets = targets }
        end
    end
    return states
end
local function Options(y, src, copies, parts, sharedAuras)
    local field = state.manual.field
    for key, btn in pairs(popup.fields) do
        btn:SetShown(field ~= nil)
        if field then
            local left = key == "width"
            btn:SetActive(field == key)
            btn:SetText(M.Tr(left and "Frame width" or "Frame height") .. "   " .. M.Format("%s px", Plan.Dimension(src, key)))
            Place(btn, popup, PAD + (left and 0 or btn:GetWidth() + GAP), y)
        end
    end
    if field then
        HideFrom(popup.chips, 1)
        popup.note:SetText(M.Tr(field == "width" and "Height and position stay unchanged." or "Width and position stay unchanged."))
        popup.note:Show()
        Place(popup.note, popup, PAD, y + 30)
        local lines = {}
        for _, pair in ipairs(copies) do
            local dst = pair[2]
            local old, new = Plan.Dimension(dst, field), Plan.ProjectedDimension(src, dst, state.manual)
            local value = M.Format("%s px", old)
            if new and new ~= old then value = value .. " -> " .. M.Format("%s px", new) end
            lines[#lines + 1] = Plan.Label(dst) .. "  " .. value
        end
        local label = M.Tr(field == "width" and "Frame width" or "Frame height")
        return D.Comparison(popup, y + 49, lines), 0, 0, label .. "  " .. M.Format("%s px", Plan.Dimension(src, field))
    end
    D.Comparison(popup, y)
    local states = ChipStates(copies, parts)
    local selected, size = 0, false
    for i, item in ipairs(states) do
        local button = popup.chips[i] or NewChip(i)
        local chip, on, n, holder = item[1], item[2], item[3], item[4]
        button.chip, button.on, button.changes = chip, on, n
        local label = M.Tr(chip.label)
        if item.targets then label = label .. "  " .. #item.targets .. "/" .. #copies end
        button.name:SetText(label)
        button.detail = holder and M.Format("%s · sizes with %s", Changes(n), M.Tr(holder.label)) or Changes(n)
        if on then selected = selected + 1 size = size or chip.size end
        if item.targets then button.detail = Join(button.detail, table.concat(item.targets, ", ")) end
        button.mixed = item.partial
        button.partial:SetShown(item.partial)
        button:SetChecked(on and not item.partial)
        local width = (WIDTH - 2 * PAD - GAP) / 2
        if button.copyY ~= y then
            button.copyY = y
            W.MoveWidget(button, popup, PAD + ((i - 1) % 2) * (width + GAP), -y - math.floor((i - 1) / 2) * 28)
        end
        W.SetControlShown(button, true)
    end
    HideFrom(popup.chips, #states + 1)
    y = y + math.ceil(#states / 2) * 28
    popup.note:SetShown(sharedAuras == true)
    if sharedAuras then
        popup.note:SetText(M.Tr("Raid and Mythic Raid share aura settings."))
        Place(popup.note, popup, PAD, y + 3)
        y = y + 20
    end
    return y, selected, #states, M.Tr(size and "Frame size" or "Frame size unchanged")
end
local function PaintFrom(list, y)
    local scope = state.scope
    local choice = state.choice[scope]
    local n, sharedAuras = Try(choice, scope)
    local bottom, selected, total, detail = Options(y, choice, { { choice, scope } }, nil, sharedAuras)
    local note = Plan.Note(choice, scope, state.manual)
    local path = Plan.Label(choice) .. "  >  " .. Plan.Label(scope)
    D.Bottom(popup, bottom, selected, total, path, note or Join(Changes(n), detail),
        M.Format("Copy from %s", Plan.Label(choice)), n ~= nil and n > 0)
end

-- Copy to…: the picked frames ({ src, dst } each), those of them the copy would change (what the button names and Run
-- copies), and whether a picked frame is still being counted.
local function PickedCopies(list)
    local picked, changed, counting, sharedAuras = {}, {}, false, false
    for _, dst in ipairs(list) do
        if state.picked[dst] then
            local pair = { state.scope, dst }
            picked[#picked + 1] = pair
            local n, mirrored = Plan.Try(state.scope, dst, state.manual, nil, true)
            if mirrored then sharedAuras = true end
            pair.total = n
            if n == nil then
                counting = true
            elseif n > 0 then
                -- Resolve Priority against the same base as its trial, before a second pick can change that group.
                if dst == "priority" then table.insert(changed, 1, pair) else changed[#changed + 1] = pair end
            end
        end
    end
    return picked, changed, counting, sharedAuras
end

local function PaintTo(list, y)
    local copies, changed, counting, sharedAuras = PickedCopies(list)
    local parts, labels = {}, {}
    local bottom, selected, total, detail = Options(y, state.scope, copies, parts, sharedAuras)
    for i, scope in ipairs(list) do
        local card = popup.cards[i]
        card.detail = ToLine(scope, card.changes, parts[scope])
        if state.picked[scope] and (counting or #changed == 0 or card.changes > 0) then
            labels[#labels + 1] = Plan.Label(scope)
        end
    end
    local count = #changed
    local path = #labels > 2 and M.Format("Copy %s to %d frames", Plan.Label(state.scope), #labels)
        or Plan.Label(state.scope) .. "  >  " .. (#labels == 0 and M.Tr("None") or table.concat(labels, ", "))
    local run = count == 1 and M.Format("Copy to %s", Plan.Label(changed[1][2])) or M.Format("Copy to %d frames", count)
    if not counting and count > 0 and count < #copies then
        detail = M.Format("%d unchanged", #copies - count) .. "  ·  " .. detail
    end
    if #copies > 0 and (counting or count == 0) then
        detail, run = counting and M.Tr("Counting…") or M.Tr("Nothing would change"), M.Tr("Copy")
    end
    D.Bottom(popup, bottom, selected, total, path, detail, #copies > 0 and run or M.Tr("Copy"), count > 0 and not counting)
end

--- Paints the window from the counts it has; counts still missing come on the next frames.
function Window.Paint()
    if not (popup and popup:IsShown()) then return end
    spent, pending = 0, false
    local from, list = state.tab == "from", Candidates()
    local y = Targets(list, from)
    if from then PaintFrom(list, y) else PaintTo(list, y) end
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
function Window.SetField(key)
    state.manual.field = (key == "width" or key == "height") and key or nil
    if state.manual.field then state.lastField = key end
    state.shares = {}
    Window.Paint()
end
function Window.SetTab(key)
    state.tab = key
    Window.Paint()
end
function Window.Pick(scope)
    if scope == state.scope then return end
    if Plan.Family(scope, state.scope) == "cross" then
        if state.manual.field then return end
        state.expanded = true
    end
    if state.tab == "from" then state.choice[state.scope] = scope else state.picked[scope] = not state.picked[scope] or nil end
    Window.Paint()
end
function Window.PickAll(selected)
    if selected == false then
        state.picked = {}
    else
        local list = Candidates()
        state.picked = {}
        for _, dst in ipairs(list) do state.picked[dst] = true end
    end
    Window.Paint()
end
function Window.Tick(chip)
    for _, button in ipairs(popup.chips) do
        if button:IsShown() and button.chip == chip then state.manual[chip.id] = button.mixed or not button.on end
    end
    state.shares = {}
    Window.Paint()
end

-- PickedCopies has already excluded unchanged destinations. A shared old size fits on
-- the strip. For different sizes each destination gets its own undo/redo tooltip line.
local function CopyHistory(copies, label, field)
    local names, forward, reverse = {}, {}, {}
    local first, mixed, value
    for i, pair in ipairs(copies) do
        local name = Plan.Label(pair[2])
        names[i] = name
        if field then
            local old = M.Format("%s px", Plan.Dimension(pair[2], field))
            -- The destination's own limits can stop short of the source's size.
            local new = M.Format("%s px", Plan.ProjectedDimension(pair[1], pair[2], state.manual) or Plan.Dimension(pair[1], field))
            first, value = first or old, value or new
            if old ~= first or new ~= value then mixed = true end
            forward[i] = name .. " · " .. old .. " -> " .. new
            reverse[i] = name .. " · " .. new .. " -> " .. old
        end
    end
    local targets = table.concat(names, ", ")
    if #copies > 1 and #copies <= 3 then label = M.Format("Copy %s to %s", Plan.Label(copies[1][1]), targets) end
    local details = #copies > 3 and targets or nil
    if not field then
        return M.HistoryStepLabel(function() end, label, nil, function() return nil, nil, details end)
    end
    local setting = M.Tr(field == "width" and "Frame width" or "Frame height")
    return M.HistoryStepLabel(function() return label end, setting, nil, function()
        if mixed then return value, nil, table.concat(forward, "\n"), table.concat(reverse, "\n") end
        return value, first, details
    end)
end

function Window.Run()
    if not popup or not popup:IsShown() or M.BlockCombatAction() then return end
    if state.serial ~= MSUF.ApplyService.writeSerial then
        -- An edit through a shortcut invalidated the displayed values and counts.
        popup:Hide()
        return
    end
    local scope, copies, label = state.scope, {}, nil
    if state.tab == "from" then
        local choice = state.choice[scope]
        if not choice or (Plan.Try(choice, scope, state.manual, nil, true) or 0) == 0 then return end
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
    local copied = Plan.Run(copies, state.manual, CopyHistory(copies, label, state.manual.field))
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
    state.ui, state.anchor, state.scope, state.tab = ui, anchor, scope, "to"
    state.manual, state.picked, state.shares, state.expanded = {}, {}, {}, false
    state.serial = MSUF.ApplyService.writeSerial
    popup.ownerButton = anchor
    Plan.Begin()
    M.ApplyPopupFramePriority(popup)
    -- On UIParent, at the menu's scale.
    if M.frame then popup:SetScale(M.frame:GetEffectiveScale() / UIParent:GetEffectiveScale()) end
    popup:ClearAllPoints()
    popup:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -8)
    popup:Show()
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
