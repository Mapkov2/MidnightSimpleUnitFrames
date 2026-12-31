--- The menu's one search field in the window header and its lazy suggestion list.
---
--- The palette is presentation-only. Query/index ownership stays in Search_IndexQuery,
--- and exact navigation stays in Search_Routing through the late-bound SearchBridge.
local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/Menu2/MSUF_Menu2_SearchPalette.lua")

local T = M.Theme
local MAX_VISIBLE_RESULTS = 6
local ROW_H = 42
local HEADER_H = 28
local FOOTER_H = 34
local PANEL_PAD = 8

local KIND_LABELS = {
    button = "Action",
    color = "Color",
    dropdown = "Dropdown",
    faq = "Help",
    page = "Page",
    section = "Section",
    segment = "Choice",
    slider = "Slider",
    textinput = "Text",
    toggle = "Toggle",
}

local TrimText = M.TrimText

local Tr = M.Tr

local function QueryReady(query)
    return M.Search.Text.QueryLength(query) >= 2
end

-- A hit's place in plain words: the rail's group titles and the Unit or Group Frames page in front of a
-- frame name tell a player nothing ("Frames > Unit Frames > Target > Castbar" reads "Target › Castbar").
local whereParts, whereSkip = {}, nil
local function PlainWhere(crumb)
    if not whereSkip then
        whereSkip = { [Tr("Unit Frames")] = true, [Tr("Group Frames")] = true }
        for _, item in ipairs(M.navItems or {}) do
            if item.title then whereSkip[Tr(item.title)] = true end
        end
    end
    local count = 0
    for part in (crumb .. " > "):gmatch("(.-) > ") do
        count = count + 1
        whereParts[count] = part
    end
    local first = 1
    while first < count and whereSkip[whereParts[first]] do first = first + 1 end
    return table.concat(whereParts, " \226\128\186 ", first, count)
end

local function ResultDetail(rec)
    if not rec.exactQueryHit then return end
    local key = rec.exactTarget and rec.exactTarget.settingKey
    if key == "gf_party.nameMaxChars" then return Tr("Party") end
    if key == "gf_raid.nameMaxChars" then return Tr("Raid") end
    if key == "general.unitTooltipMode" then
        return Tr("Only out of combat") .. " / " .. Tr("In combat only while holding a key") .. " / " .. Tr("Never")
    end
    if key and (key:find("debuffSortMethod", 1, true) or key:find(".layout.debuffAnchor", 1, true)) then return Tr("Debuffs") end
    if key and (key:find("buffSortMethod", 1, true) or key:find(".layout.buffAnchor", 1, true)) then return Tr("Buffs") end
    if key and key:find(".textCenter", 1, true) then return Tr("Percent") .. " / " .. Tr("Deficit") end
    if key and key:find(".filters.debuffs.onlyMine", 1, true) then return Tr("Debuffs") end
    if key and key:find(".filters.buffs.onlyMine", 1, true) then return Tr("Buffs") end
    if key and key:find("GroupIconSize", 1, true) then
        return key:find("debuff", 1, true) and Tr("Debuffs") or Tr("Buffs")
    end
    return rec.providerRow and rec.providerRow.searchOptions
end

local function ResultBreadcrumb(rec)
    if rec.editKey then return rec.hint end
    if rec.faq and rec.noOpen and rec.answer then return Tr(rec.answer) end
    if type(rec) ~= "table" then return "" end
    local format = M.Search and M.Search.FormatBreadcrumb
    local base = format and format(rec) or ""
    if base == "" then
        local hint = TrimText(rec.hint)
        local scope = M.EditorPilot and M.EditorPilot.ResultGroupLabel(rec.key, rec.exactTarget)
        if scope and hint ~= "" and not (" > " .. hint .. " > "):find(" > " .. scope .. " > ", 1, true) then
            base = scope .. " > " .. hint
        elseif hint ~= "" then
            base = hint
        else
            local group, title = TrimText(rec.group), TrimText(rec.title)
            if group ~= "" and title ~= "" and group ~= title then base = group .. " > " .. title
            else base = title ~= "" and title or group end
        end
    end
    base = PlainWhere(base)
    local detail = ResultDetail(rec)
    if detail then
        -- A directed aura request opens just the leading frame. Keep the
        -- complete list of alternatives for generic searches and the results page.
        if rec.foldNames and rec.key:match("^uf_") then base = rec.foldNames[1] end
        return detail .. "  -  " .. base
    end
    if rec.faq or rec.kind == "faq" or rec.kind == "easteregg" or (rec.answer and rec.answer ~= "") then
        local snippet = TrimText(rec.answer and Tr(rec.answer) or "")
        if snippet ~= "" then return base ~= "" and (base .. " - " .. snippet) or snippet end
    end
    return base
end

local function SameResult(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    if a.kind ~= b.kind or a.key ~= b.key then return false end
    local ea, eb = a.exactTarget, b.exactTarget
    -- Without a control id, Collect distinguishes results by their place and name.
    if not (ea and ea.controlId) then
        if a.hint ~= b.hint or a.label ~= b.label or a.sectionId ~= b.sectionId then return false end
    elseif a.label ~= b.label and not (a.searchIdentity and a.searchIdentity == b.searchIdentity) then return false end
    if ea == eb then return true end
    if not ea or not eb then return false end
    return ea.controlId == eb.controlId and ea.settingKey == eb.settingKey
        and ea.prepareKind == eb.prepareKind and ea.prepareValue == eb.prepareValue
end

local function MouseOver(frame)
    if not (frame and frame.IsShown and frame:IsShown()) then return false end
    if type(frame.IsMouseOver) == "function" then return frame:IsMouseOver() end
    return type(MouseIsOver) == "function" and MouseIsOver(frame) or false
end

local function SetRowBackground(row, selected, hovered)
    local bg = row and row._msuf2PaletteBg
    if not bg then return end
    local c
    if selected then
        c = T.colors.accent or { 0.10, 0.56, 0.82, 1 }
        bg:SetColorTexture(c[1], c[2], c[3], 0.20)
    elseif hovered then
        c = T.colors.panelHover or T.colors.panelSoft or { 0.06, 0.12, 0.18, 1 }
        bg:SetColorTexture(c[1], c[2], c[3], 0.72)
    else
        bg:SetColorTexture(0, 0, 0, 0)
    end
end

local function SearchBridge()
    return M.SearchBridge or {}
end

-- Row font strings translate what they are given; `typed` text (a reader's own
-- search and the composed name it opened) is shown exactly as it is.
local function PaintRow(row, rec, label, kind, breadcrumb, typed, query)
    row._msuf2PaletteResult = rec
    row._msuf2PaletteHovered = nil
    label, breadcrumb = M.ShortenUtf8(TrimText(label), 50), M.ShortenUtf8(TrimText(breadcrumb), 72)
    if typed and query and query ~= "" then
        local highlight = M.Search and M.Search.HighlightQuery
        if highlight then label = highlight(label, query) end
    end
    if typed then
        T.SetTranslatedText(row._msuf2PaletteLabel, label)
        T.SetTranslatedText(row._msuf2PaletteBreadcrumb, breadcrumb)
    else
        row._msuf2PaletteLabel:SetText(label)
        row._msuf2PaletteBreadcrumb:SetText(breadcrumb)
    end
    local reserve = M.Search.PaintSwitch(row, rec, query, true)
    if reserve > 0 then kind = "" end
    if reserve ~= (row._switchWidth or 0) then
        row._switchWidth = reserve
        row._msuf2PaletteLabel:SetPoint("TOPRIGHT", row, "TOPRIGHT", -math.max(104, reserve + 10), -6)
        row._msuf2PaletteBreadcrumb:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -(reserve + 8), 6)
    end
    if kind ~= "" then T.SetTranslatedText(row._msuf2PaletteKind, kind)
    else row._msuf2PaletteKind:SetText("") end
    if row.SetAlpha then row:SetAlpha(1) end
    row:Show()
end

local function RowKindText(rec)
    local kind = KIND_LABELS[rec.kind or ""] or rec.kind or ""
    local kindText = kind ~= "" and Tr(kind) or ""
    local isSuite = M.Search and M.Search.IsSuiteRecord and M.Search.IsSuiteRecord(rec)
    if isSuite then
        return kindText ~= "" and (Tr("Suite") .. " - " .. kindText) or Tr("Suite")
    end
    return kindText
end

local function SetMoreButtonCount(button, count)
    local text = count and count > 0 and M.Format("Show all %d matches", count) or Tr("More")
    if button._msuf2Label and T.SetTranslatedText then
        T.SetTranslatedText(button._msuf2Label, text)
    else
        button:SetText(text)
    end
end

local function HideRow(row)
    row._msuf2PaletteResult, row._msuf2PaletteHovered = nil, nil
    if row._msuf2SearchSwitch then M.Search.PaintSwitch(row) end
    if row.SetAlpha then row:SetAlpha(1) end
    row:Hide()
end

local function PaintPaletteRows(self, results, query, keepStale)
    if keepStale then
        for i = 1, #self.visibleResults do
            local row = self.rows[i]
            if row and row._msuf2SearchSwitch then M.Search.PaintSwitch(row) end
            if row and row.SetAlpha then row:SetAlpha(0.48) end
        end
        for i = #self.visibleResults + 1, MAX_VISIBLE_RESULTS do
            HideRow(self.rows[i])
        end
        return
    end
    self.visibleResults = {}
    for i = 1, MAX_VISIBLE_RESULTS do
        local row, rec = self.rows[i], results[i]
        if rec then
            self.visibleResults[i] = rec
            PaintRow(row, rec, Tr(rec.label or rec.title or ""), RowKindText(rec), ResultBreadcrumb(rec), true, query)
        else
            HideRow(row)
        end
    end
end

local function AnchorBusyFeedback(self, inFooter, pending)
    self.busyIndicator:ClearAllPoints()
    self.status:ClearAllPoints()
    if inFooter then
        self.busyIndicator:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", 12, 9)
        self.status:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", 38, 13)
        self.status:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", -12, 13)
    else
        self.busyIndicator:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 12, -(HEADER_H + 7))
        self.status:SetPoint("TOPLEFT", self.frame, "TOPLEFT", pending and 40 or 12, -(HEADER_H + 10))
        self.status:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -12, -(HEADER_H + 10))
    end
end

local function RefreshRowVisuals(self)
    for i = 1, #(self.rows or {}) do
        local row = self.rows[i]
        SetRowBackground(row, row:IsShown() and i == self.selectedIndex, row._msuf2PaletteHovered)
    end
end

-- Native rotation keeps pending feedback moving without a Lua update/timer.
-- The same indicator serves suggestions and the full results page.
function M.CreateSearchBusyIndicator(parent)
    local indicator = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    indicator:SetSize(20, 20)
    indicator:Hide()
    local icon = PixelLayoutRegion(indicator:CreateTexture(nil, "ARTWORK"))
    icon:SetAllPoints()
    icon:SetTexture("Interface\\COMMON\\StreamCircle")
    local accent = T.colors.accent
    icon:SetVertexColor(accent[1], accent[2], accent[3], 1)
    local animation = T.TrackMenuAnimationGroup(icon:CreateAnimationGroup())
    animation:SetLooping("REPEAT")
    local rotation = animation:CreateAnimation("Rotation")
    rotation:SetDegrees(-360)
    rotation:SetDuration(1)
    rotation:SetSmoothing("NONE")
    indicator.animation = animation
    indicator:SetScript("OnShow", function()
        if not T.ReducedMotionEnabled() and not animation:IsPlaying() then animation:Play() end
    end)
    indicator:SetScript("OnHide", function() animation:Stop() end)
    function indicator:SetPending(pending)
        self:SetShown(pending == true)
        if not pending or T.ReducedMotionEnabled() then
            animation:Stop()
        elseif not animation:IsPlaying() then
            animation:Play()
        end
    end
    return indicator
end

-- The list hangs under the field and is as wide as it, so it stays inside the window.
local function EnsurePalette(self, parent, searchBox)
    if self.frame then return self.frame end
    local popupParent = M.frame or parent
    local bg = T.colors.glassPopup or { 0.006, 0.016, 0.032, 0.985 }
    local palette = T.Panel(popupParent, nil, bg, T.colors.accent)
    T.ApplySurface(palette, { bg = bg, border = T.colors.accent, glass = "popup" })
    palette:SetPoint("TOPLEFT", searchBox, "BOTTOMLEFT", 0, -6)
    palette:SetPoint("TOPRIGHT", searchBox, "BOTTOMRIGHT", 0, -6)
    palette:SetHeight(HEADER_H + ROW_H + FOOTER_H + PANEL_PAD * 2)
    M.ApplyMenuPopupFramePriority(palette)
    palette:SetClampedToScreen(true)
    palette:EnableMouse(true)
    palette:Hide()

    local heading = T.Font(palette, "GameFontNormalSmall", "Best matches", T.colors.text)
    T.StyleFontString(heading, T.colors.text, 2)
    heading:SetPoint("TOPLEFT", palette, "TOPLEFT", 12, -9)
    self.heading = heading

    local keyHint = T.Font(palette, "GameFontDisableSmall", "Up/Down  Enter", T.colors.dim)
    T.StyleFontString(keyHint, T.colors.dim, 2)
    keyHint:SetPoint("TOPRIGHT", palette, "TOPRIGHT", -12, -9)

    local status = T.Font(palette, "GameFontDisableSmall", "Searching...", T.colors.muted)
    T.StyleFontString(status, T.colors.muted, 2)
    status:SetPoint("TOPLEFT", palette, "TOPLEFT", 12, -(HEADER_H + 10))
    status:SetPoint("RIGHT", palette, "RIGHT", -12, 0)
    status:SetJustifyH("LEFT")
    status:Hide()
    self.busyIndicator = M.CreateSearchBusyIndicator(palette)
    self.busyIndicator:SetPoint("TOPLEFT", palette, "TOPLEFT", 12, -(HEADER_H + 7))

    self.rows = {}
    for i = 1, MAX_VISIBLE_RESULTS do
        local rowIndex = i
        local row = PixelLayoutRegion(CreateFrame("Button", nil, palette))
        row:EnableMouse(true)
        row:RegisterForClicks("LeftButtonUp")
        row:SetFrameLevel(palette:GetFrameLevel() + 2)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", palette, "TOPLEFT", PANEL_PAD, -(HEADER_H + (i - 1) * ROW_H))
        row:SetPoint("TOPRIGHT", palette, "TOPRIGHT", -PANEL_PAD, -(HEADER_H + (i - 1) * ROW_H))
        local rowBg = PixelLayoutRegion(row:CreateTexture(nil, "BACKGROUND"))
        rowBg:SetAllPoints()
        rowBg:SetColorTexture(0, 0, 0, 0)
        row._msuf2PaletteBg = rowBg

        local label = T.Font(row, "GameFontHighlightSmall", "", T.colors.text)
        T.StyleFontString(label, T.colors.text, 2)
        label:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -6)
        label:SetPoint("TOPRIGHT", row, "TOPRIGHT", -104, -6)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)

        local kind = T.Font(row, "GameFontDisableSmall", "", T.colors.accent)
        T.StyleFontString(kind, T.colors.accent, 2)
        kind:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -6)
        kind:SetJustifyH("RIGHT")

        local breadcrumb = T.Font(row, "GameFontDisableSmall", "", T.colors.dim)
        T.StyleFontString(breadcrumb, T.colors.dim, 2)
        breadcrumb:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 6)
        breadcrumb:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 6)
        breadcrumb:SetJustifyH("LEFT")
        breadcrumb:SetWordWrap(false)

        row._msuf2PaletteLabel = label
        row._msuf2PaletteKind = kind
        row._msuf2PaletteBreadcrumb = breadcrumb
        row:SetScript("OnEnter", function(button)
            button._msuf2PaletteHovered = true
            self.selectedIndex = rowIndex
            RefreshRowVisuals(self)
        end)
        row:SetScript("OnLeave", function(button)
            button._msuf2PaletteHovered = nil
            RefreshRowVisuals(self)
        end)
        row:SetScript("OnClick", function(button)
            if self.staleMode or (M.searchResultsPending and not self.previewMode) then return end
            if self.previewMode and self.paintedQuery ~= TrimText(searchBox:GetText()) then return end
            M.Widgets.PlayMenuClickSound()
            self:OpenResult(button._msuf2PaletteResult, TrimText(searchBox:GetText() or ""))
        end)
        row:Hide()
        self.rows[i] = row
    end

    -- The footer belongs to the palette, never to the page underneath it.
    -- Registering it as a page action invalidates the index on first search.
    local moreResults = T.Button(palette, "More", 200, 24, { history = false, noSearch = true })
    moreResults:SetPoint("BOTTOMLEFT", palette, "BOTTOMLEFT", PANEL_PAD, 7)
    moreResults:SetPoint("BOTTOMRIGHT", palette, "BOTTOMRIGHT", -PANEL_PAD, 7)
    moreResults:SetScript("OnClick", function()
        if M.searchResultsPending then return end
        local query = TrimText(searchBox:GetText() or "")
        M.SearchBridge.RememberSearchQuery(query)
        self:Hide()
        if searchBox.ClearFocus then searchBox:ClearFocus() end
        local bridge = SearchBridge()
        if type(bridge.BumpSearchInputSerial) == "function" then bridge.BumpSearchInputSerial() end
        if type(bridge.RunSearchInputQuery) == "function" then bridge.RunSearchInputQuery(query, true) end
    end)

    -- Match the standard dropdown/search lifecycle: close on a global mouse-down
    -- only when the pointer is outside both the popup and its edit box.
    -- Result rows activate on mouse-up, so an inside click remains alive
    -- long enough to reach the row's OnClick handler.
    local clickOff = CreateFrame("Frame")
    clickOff:SetScript("OnEvent", function()
        if not MouseOver(palette) and not MouseOver(searchBox) then self:Hide() end
    end)
    palette:HookScript("OnShow", function() clickOff:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    palette:HookScript("OnHide", function() clickOff:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)

    self.frame = palette
    self.status = status
    self.moreResults = moreResults
    self.clickOff = clickOff
    return palette
end

local function PaletteBlocked()
    return (M.IsConfigCombatLocked and M.IsConfigCombatLocked())
        or (M.frame and M.frame.IsShown and not M.frame:IsShown())
end

-- Choosing a recent search types it into the field; the field's own text
-- handler then shows that search's suggestions in this palette.
local function UseRecent(self, rec)
    local box = self.searchBox
    box:SetText(rec.recentQuery)
    if box.SetCursorPosition then box:SetCursorPosition(#rec.recentQuery) end
    if box.SetFocus then box:SetFocus() end
    return true
end

--- Lists this session's recent searches while the field is empty.
--- Returns false (and stays hidden) when there are none to show.
local function ShowRecent(self)
    local entries = M.SearchBridge.RecentSearchQueries()
    if #entries == 0 or PaletteBlocked() then
        self:Hide()
        return false
    end
    local palette = EnsurePalette(self, self.parent, self.searchBox)
    self.query, self.recentMode, self.staleMode, self.selectedIndex = nil, true, nil, 1
    self.previewMode, self.paintedQuery = nil, nil
    self.heading:SetText("Recent searches")
    self.visibleResults = {}
    for i = 1, MAX_VISIBLE_RESULTS do
        local row, entry = self.rows[i], entries[i]
        if entry then
            local rec = { recentQuery = entry.query }
            self.visibleResults[i] = rec
            PaintRow(row, rec, entry.query, Tr("Recent"), entry.opened or "", true)
        else
            HideRow(row)
        end
    end
    palette:SetHeight(HEADER_H + #self.visibleResults * ROW_H + PANEL_PAD * 2)
    self.status:Hide()
    self.busyIndicator:SetPending(false)
    self.moreResults:Hide()
    palette:Show()
    RefreshRowVisuals(self)
    return true
end

--- Enter on an empty field: uses the selected recent search, if listed.
local function SubmitRecent(self)
    if not (self.recentMode and self:IsShown()) then return false end
    local rec = self.visibleResults[self.selectedIndex]
    return rec ~= nil and UseRecent(self, rec)
end

-- Keep the displayed order, but bind switches to this build's records. Sections inherit their first setting's identity.
local function RebindKeptResults(kept, results)
    for i = 1, #kept do
        local previous = kept[i]
        if previous ~= results[i] then
            local kind, match = previous.kind, nil
            for j = 1, #results do
                local current = results[j]
                if current.kind == kind and SameResult(current, previous) then
                    match = current
                    break
                end
            end
            if not match then return results end
            kept[i] = match
        end
    end
    return kept
end

local function OpenPaletteResult(self, rec, query)
    if type(rec) ~= "table" then return false end
    if rec.recentQuery then return UseRecent(self, rec) end
    M.SearchBridge.RememberSearchQuery(query, rec)
    -- The search stays while the menu is open: the field keeps its words and the pick comes back with the list.
    -- The list as the player saw it comes back with this search (see Refresh).
    local kept = {}
    for i, row in ipairs(self.visibleResults) do kept[i] = row end
    self.keptQuery, self.keptResult, self.keptList = TrimText(query), rec, kept
    self:Hide()
    if self.searchBox and self.searchBox.ClearFocus then self.searchBox:ClearFocus() end
    local bridge = SearchBridge()
    if rec.editKey then return M.Search.StartEdit(rec.editKey) end
    if rec.noOpen then
        if bridge.RunSearchQuery then bridge.RunSearchQuery(query) end
        return true
    end
    if not bridge.OpenSearchTarget then return false end
    local called, opened = bridge.OpenSearchTarget(rec.key, query, rec.anchorFallback or rec.label or rec.title,
        rec.anchor, rec.route, rec.exactTarget)
    return called and opened ~= false
end

-- The window hides the palette when it closes (and a menu quiesce hides it too).
local function CreatePaletteController(parent, searchBox)
    if not (parent and searchBox and T) then return nil end

    local controller = {
        parent = parent,
        searchBox = searchBox,
        selectedIndex = 1,
        visibleResults = {},
    }

    function controller:IsShown()
        return self.frame and self.frame:IsShown() or false
    end

    function controller:IsMouseOver()
        return MouseOver(self.frame) or MouseOver(self.searchBox)
    end

    function controller:Hide()
        if self.busyIndicator then self.busyIndicator:SetPending(false) end
        if self.frame then self.frame:Hide() end
        self.query, self.paintedQuery, self.visibleResults, self.recentMode, self.staleMode = nil, nil, {}, nil, nil
        for _, row in ipairs(self.rows or {}) do
            row._msuf2PaletteResult = nil
            if row._msuf2SearchSwitch then M.Search.PaintSwitch(row) end
            if row.SetAlpha then row:SetAlpha(1) end
        end
        self.selectedIndex = 1
        self.previewMode = nil
        -- Dismissing suggestions leaves the header query alive. The menu owns teardown.
    end

    function controller:Submit(query)
        local bridge = SearchBridge()
        bridge.RememberSearchQuery(query)
        if self.previewMode and self:IsShown() and self.paintedQuery == query then
            return self:OpenResult(self.visibleResults[1], query)
        end
        -- On invalidation the old row is still the user's selection. Never
        -- treat Enter on it as approval for a different, unseen destination.
        local selected = self:IsShown() and self.paintedQuery == query and self.visibleResults[self.selectedIndex]
        bridge.ScheduleSearchInputQuery(self.searchBox, query, false, function(latest)
            if not self:IsShown() or self.query ~= latest then return end
            self:Refresh(latest, false)
            if selected then
                -- A provider may have changed while the Enter press was pending.
                for _, row in ipairs(self.visibleResults) do
                    if SameResult(row, selected) then self:OpenResult(row, latest) break end
                end
            elseif not self:OpenResult(self.visibleResults[1], latest) then
                self:Hide()
                self.searchBox:ClearFocus()
                bridge.RunSearchQuery(latest)
            end
        end, true)
        if M.searchResultsPending then self:Refresh(query, true) end
    end

    function controller:MoveSelection(delta)
        local count = #self.visibleResults
        if not self:IsShown() or count == 0 then return false end
        local nextIndex = (tonumber(self.selectedIndex) or 1) + (tonumber(delta) or 0)
        if nextIndex < 1 then nextIndex = count elseif nextIndex > count then nextIndex = 1 end
        self.selectedIndex = nextIndex
        RefreshRowVisuals(self)
        return true
    end

    function controller:Refresh(query, pending, preview)
        query = TrimText(query)
        if PaletteBlocked() or not QueryReady(query) then
            self:Hide()
            return false
        end

        if self.query ~= query then
            self.query = query
            self.selectedIndex = 1
        end
        local palette = EnsurePalette(self, parent, searchBox)
        local results = type(M.searchResults) == "table" and M.searchResults or {}
        if M.searchResultsQuery ~= query then results = {} end
        pending = pending == true or M.searchResultsPending == true
        if query == self.keptQuery and self.keptList and not pending then
            results = RebindKeptResults(self.keptList, results)
        elseif query ~= self.keptQuery then self.keptQuery, self.keptResult, self.keptList = nil, nil, nil end

        -- Stale-while-revalidate: while typing refines an active list, keep the
        -- previous rows gently dimmed instead of collapsing and blanking the popup; a rebuild under the same
        -- query keeps its old list, which gets the same dimmed busy look.
        self.previewMode = preview ~= nil
        if preview then results = preview end
        local keepStale = not preview and pending and (#results == 0 or query == self.paintedQuery) and palette:IsShown()
            and not self.recentMode and #self.visibleResults > 0
        self.recentMode = nil
        self.staleMode = keepStale or nil
        if not keepStale then self.paintedQuery = query end
        self.heading:SetText("Best matches")
        PaintPaletteRows(self, results, query, keepStale)

        local visible = #self.visibleResults
        -- The result opened last stays picked when its search comes back, wherever it now ranks.
        if query == self.keptQuery and self.keptResult and not keepStale then
            for i, row in ipairs(self.visibleResults) do
                if SameResult(row, self.keptResult) then self.selectedIndex = i break end
            end
        end
        if visible == 0 then self.selectedIndex = 1
        elseif self.selectedIndex < 1 or self.selectedIndex > visible then self.selectedIndex = 1 end

        local contentRows = math.max(1, visible)
        palette:SetHeight(HEADER_H + contentRows * ROW_H + FOOTER_H + PANEL_PAD * 2)
        local showStatus = visible == 0 or keepStale or self.previewMode
        AnchorBusyFeedback(self, keepStale or self.previewMode, pending)
        self.status:SetShown(showStatus)
        self.busyIndicator:SetPending(pending and showStatus)
        if showStatus then
            self.status:SetText(pending and Tr("Searching settings...") or Tr("Try fewer words or a different spelling."))
        end

        local showMore = not pending and visible > 0
        if showMore then SetMoreButtonCount(self.moreResults, M.searchResultsQuery == query and #(M.searchResults or results) or #results) end
        self.moreResults:SetShown(showMore)
        palette:Show()
        RefreshRowVisuals(self)
        return true
    end

    controller.UseRecent, controller.ShowRecent, controller.SubmitRecent = UseRecent, ShowRecent, SubmitRecent
    controller.OpenResult = OpenPaletteResult
    -- Closing the menu ends the search: the field empties and the kept pick goes.
    M.MenuRuntime:SetQuiesceSettler(controller, function()
        controller.keptQuery, controller.keptResult, controller.keptList = nil, nil, nil
        controller:Hide()
        if searchBox == (M.nav and M.nav.searchBox) and TrimText(searchBox:GetText() or "") ~= "" then
            M.SearchBridge.EmptySearchField()
        end
    end)
    M.HideNavSearchPalette = function() controller:Hide() end
    return controller
end

M.CreateNavSearchPalette = CreatePaletteController

--- Inline clear ("x") button for Menu2 search boxes. Shown only while text is present.
function M.AttachSearchClearButton(searchBox, onClear)
    if not (searchBox and T) then return nil end
    if searchBox._msuf2ClearButton then return searchBox._msuf2ClearButton end
    local clear = T.SearchClearButton(searchBox)
    clear:SetFrameLevel((searchBox.GetFrameLevel and searchBox:GetFrameLevel() or 1) + 4)
    clear:EnableMouse(true)
    clear:RegisterForClicks("LeftButtonUp")
    clear:SetScript("OnClick", function()
        M.Widgets.PlayMenuClickSound()
        searchBox:SetText("")
        if type(onClear) == "function" then onClear(searchBox) end
        if searchBox.SetFocus then searchBox:SetFocus() end
    end)
    if M.AddTooltip then
        M.AddTooltip(clear, "Clear search", "Clears the search field.", { hook = true })
    end
    local function Sync()
        local hasText = TrimText(searchBox:GetText() or "") ~= ""
        clear:SetShown(hasText)
    end
    searchBox._msuf2ClearButton = clear
    searchBox._msuf2SyncClearButton = Sync
    Sync()
    return clear
end

-- The header field. Its scripts keep the rail field's behaviour: matches while typing, recent searches on an
-- empty field, arrows and Enter pick, Escape clears first and then closes the list and lets go of the keyboard,
-- so the next Escape closes the menu. It never takes the keyboard by itself.
local HEADER_FIELD_TEXT_BUMP = 3
local function CreateHeaderField(parent)
    -- The template's bright native search art would cover the dark MSUF surface: keep its key scripts only.
    local field = PixelLayoutRegion(CreateFrame("EditBox", nil, parent, "InputBoxScriptTemplate"))
    field:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
    field:SetFrameLevel(parent:GetFrameLevel() + 20)
    field:EnableMouse(true)
    field:SetAutoFocus(false)
    field:SetMaxLetters(120)
    field:SetTextInsets(34, 26, 0, 0)
    T.SkinEditBox(field)
    T.StyleFontString(field, T.colors.text, HEADER_FIELD_TEXT_BUMP)
    field._msuf2RoundedEditFill, field._msuf2RoundedEditEdge =
        T.CreateSuperellipseLayers(field, "_msuf2SearchEdit", 2, "BACKGROUND", "BORDER")
    local c = T.colors.coreShadow
    field._msuf2RoundedEditColor = { c[1], c[2], c[3], 0.96 }
    field:_msuf2PaintEditBox(false)
    local icon = PixelLayoutRegion(field:CreateTexture(nil, "OVERLAY"))
    icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", field, "LEFT", 12, 0)
    local placeholder = field.Instructions
    if placeholder then
        placeholder:ClearAllPoints()
    else
        placeholder = PixelLayoutRegion(field:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"))
    end
    placeholder:SetPoint("LEFT", field, "LEFT", 34, 0)
    placeholder:SetPoint("RIGHT", field, "RIGHT", -26, 0)
    placeholder:SetJustifyH("LEFT")
    placeholder:SetWordWrap(false)
    T.StyleFontString(placeholder, T.colors.searchPlaceholder or T.colors.muted, HEADER_FIELD_TEXT_BUMP)
    field._msuf2SearchPlaceholder = placeholder
    SearchBridge().UpdateSearchPlaceholder(field)
    return field
end

-- Empties the field without the typing path, and leaves the results page as Escape always did.
local function ResetHeaderField(field)
    local bridge = SearchBridge()
    field._msuf2SearchInternal = true
    field:SetText("")
    field._msuf2SearchInternal = nil
    field._msuf2SyncClearButton()
    bridge.UpdateSearchPlaceholder(field)
    bridge.BumpSearchInputSerial()
    bridge.RunSearchInputQuery("", true)
end

local function InstallHeaderFieldScripts(field, palette)
    local bridge = SearchBridge()
    local function PaintMatches(latest)
        if palette:IsShown() and palette.query == latest then palette:Refresh(latest, false) end
    end
    local function ShowMatches(query)
        bridge.ScheduleSearchInputQuery(field, query, false, PaintMatches)
        palette:Refresh(query, M.searchResultsPending == true)
    end
    field:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then self:SetFocus() end
    end)
    field:HookScript("OnEditFocusGained", function(self)
        self:HighlightText()
        bridge.UpdateSearchPlaceholder(self)
        -- The index is built while the player types, not after.
        bridge.WarmSearchIndex()
        local query = TrimText(self:GetText() or "")
        -- Coming back to a kept search shows the same list (switches repaint with their current state).
        if query == "" then palette:ShowRecent()
        elseif M.searchResultsQuery == query and #(M.searchResults or {}) > 0 and not M.searchResultsPending then
            palette:Refresh(query, false)
        else ShowMatches(query) end
    end)
    field:HookScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        bridge.UpdateSearchPlaceholder(self)
        -- Leaving the field with matches on screen finishes that search too.
        local query = TrimText(self:GetText() or "")
        if query ~= "" and M.searchResultsQuery == query and #(M.searchResults or {}) > 0 then
            bridge.RememberSearchQuery(query)
        end
    end)
    field:SetScript("OnTextChanged", function(self)
        bridge.UpdateSearchPlaceholder(self)
        self._msuf2SyncClearButton()
        if self._msuf2SearchInternal then return end
        local query = TrimText(self:GetText() or "")
        ShowMatches(query)
        if query == "" and self:HasFocus() then palette:ShowRecent() end
    end)
    field:SetScript("OnArrowPressed", function(_, key)
        if key == "UP" then palette:MoveSelection(-1)
        elseif key == "DOWN" then palette:MoveSelection(1) end
    end)
    field:SetScript("OnEnterPressed", function(self)
        local query = TrimText(self:GetText() or "")
        if query ~= "" then return palette:Submit(query) end
        if not palette:SubmitRecent() then self:ClearFocus() end
    end)
    field:SetScript("OnEscapePressed", function(self)
        if TrimText(self:GetText() or "") ~= "" then
            ResetHeaderField(self)
            palette:ShowRecent()
            return
        end
        palette:Hide()
        self:ClearFocus()
    end)
end

--- Builds the header search field on `parent` (the window's status header) and returns it. The window
--- places it; the suggestion list hangs under it.
function M.BuildHeaderSearch(parent)
    local field = CreateHeaderField(parent)
    local palette = M.CreateNavSearchPalette(parent, field)
    local clear = M.AttachSearchClearButton(field, function(box)
        ResetHeaderField(box)
        if box:HasFocus() then palette:ShowRecent() end
    end)
    M.RegisterMenuChromeControl(clear, "search.clear", "Clear menu search", "action", {
        actionKey = "menu_search_clear",
        historyMode = "none",
        help = "Clears the current settings search.",
    })
    InstallHeaderFieldScripts(field, palette)
    parent:HookScript("OnHide", function() palette:Hide() end)
    field._msuf2SearchPalette = palette
    return field
end
