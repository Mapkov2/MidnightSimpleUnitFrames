-- The first tab of Unit Frames ("All frames") and of Group Frames ("All groups"): look cards that restyle every frame at
-- once (Model_Looks.lua) beside a preview of all frames. The Frame Defaults editor lives behind "Customize every detail"
-- and has a "‹ Looks" button back. Cold path: the page builds when its tab opens.
local _, MSUF = ...
local M = MSUF.MSUF2
local LooksPage = {}
M.LooksPage = LooksPage
local Looks = M.Looks

local MEDIA = "Interface\\AddOns\\MidnightSimpleUnitFrames_Options\\Media\\Looks\\"
-- Card pictures: <preset>-units-card / <preset>-group-card, 240 x 140 in a 256 x 256 file. A card without one is left out.
local PICTURES = { default = "msuf-default", modernDark = "modern-dark", wayfarer = "wayfarer", yulu = "yulu", blizzard = "blizzard" }
local PICTURE_W, PICTURE_H, PICTURE_FILE = 240, 140, 256
-- Forever leaves PNG pictures black (as the preview grounds): it starts from the BLP copy.
local NATIVE_FIRST = MSUF.Client.IsForever == true
-- editor is also the core's system id (MSUF.Lifecycle), which the module switch turns off and on.
local KINDS = {
    units = { page = "looks_units", tab = "All frames", title = "Pick a look for all your frames",
        line = "Player, Target, Focus, Party and the rest match. Size and position stay.", editor = "unitframes",
        customize = "textures, colors, text, castbar, for all frames", picture = "units", live = { "player", "target" },
        module = "Unit Frames", offTitle = "Unit Frames are off",
        offReload = "Unit Frames are off. A reload unloads them completely. Reload now?",
        onReload = "Unit Frames start after a reload. Reload now?" },
    groups = { page = "looks_groups", tab = "All groups", title = "Pick a look for all your groups",
        line = "Party, Raid, Mythic raid and Priority match. Size, position and font stay.", editor = "groupframes",
        customize = "textures, colors, text, shared with your unit frames", picture = "group", live = { "party", "party", "party" },
        module = "Group Frames", offTitle = "Group Frames are off",
        offReload = "Group Frames are off. A reload unloads them completely. Reload now?",
        onReload = "Group Frames start after a reload. Reload now?" },
}
LooksPage.KINDS = KINDS
local KIND_FOR_PRIMARY = { uf_player = "units", gf_layout = "groups" }
local OFF_LINE = "None of their code runs, so they cost nothing. Blizzard's frames are shown."

--- True while the kind's system is off: dead this session, or set to stay off after the next reload.
function LooksPage.Off(kind)
    local system = KINDS[kind].editor
    return MSUF.Lifecycle.SystemOff(system) or MSUF.Lifecycle.SystemWantedOff(system)
end
--- The All tab that shows instead of key while key's system is off. nil for every other key and for the All tab itself;
--- the second result names an All tab built for the other state (a profile switch changed it): it has to build again.
function LooksPage.OffPage(key)
    key = M.ALIASES[key or ""] or key
    local kind = KIND_FOR_PRIMARY[M.navPrimaryForKey[key or ""] or ""]
    if not kind then return end
    local page, off = KINDS[kind].page, LooksPage.Off(kind) and true or false
    if key ~= page then return off and page or nil end
    local built = M.cache[page] and M.cache[page].looksUI
    if built and (built.off == true) ~= off then return nil, page end
end
--- A profile change can switch a system off: its page on screen turns into the off card, and the arrows follow. The window
--- asks again when it shows: a closed or minimized menu hears of no profile change.
function LooksPage.FollowProfile()
    local offPage, stale = LooksPage.OffPage(M.activeKey)
    if offPage or stale then M.SelectPage(M.activeKey, true) end
    M.RefreshPageHistoryNav()
end
-- A search result on such a page lands on that off card.
M.RegisterSearchTargetResolver("module-off", function(pageKey)
    local page = LooksPage.OffPage(pageKey)
    if page then return page, nil, {} end
end)

-- The kind's big On/Off switch. Off stops the system now; a reload then unloads it. Both ways ask for that reload.
local function ModuleSwitch(ctx, parent, kind)
    local info = KINDS[kind]
    local switch = M.Widgets.ModuleSwitchAt(parent, info.module)
    switch._msuf2SkipHistoryCheckpoint = true
    local function Sync() switch:SetChecked(not MSUF.Lifecycle.SystemWantedOff(info.editor)) end
    Sync()
    M.TrackRefresh(ctx, Sync)
    switch:SetScript("OnClick", function(self)
        local off = not self:GetChecked()
        if M.BlockCombatAction() or MSUF.Lifecycle.SetSystemWantedOff(info.editor, off) == false then
            -- Back to the state before the click: on when the click asked for off.
            self:SetChecked(off)
            return
        end
        M.RepaintPageAfterDataChange(info.page, "module-switch", { rebuild = true })
        M.RefreshPageHistoryNav()
        M.ShowPrompt("MSUF2_MODULE_SWITCH_RELOAD", { text = M.Tr(off and info.offReload or info.onReload),
            accept = M.Tr("Reload"), cancel = M.Tr("Not now"), reload = true })
    end)
    return switch
end
local GAP, CARD_GAP, CARD_LINE, PAGE_BOTTOM = 16, 12, 34, 34

-- Unit Frames and Group Frames open on their looks the first time; afterwards on the tab shown last (the rail's memory of
-- the last page under each item; the Frame Defaults editor is part of the All frames tab).
-- Only Customize on All groups opens the shared editor under Group Frames.
local FromGroups = M.UnitEditorRows.ScopedInvoker("frameDefaultsFromGroups", true)
local function Customize(kind)
    if kind == "groups" then return FromGroups(M.EditorPilot.Open, "all frames") end
    return M.EditorPilot.Open("all frames")
end
local function PaintCustomizeAvailability(ui)
    local disabled = ui.kind == "groups" and LooksPage.Off("units")
    ui.customize:SetEnabled(not disabled)
    ui.customize:SetAlpha(disabled and 0.55 or 1)
    ui.customize.line:SetText(M.Tr(disabled and KINDS.units.offTitle or KINDS[ui.kind].customize))
end
function LooksPage.Wants(kind)
    local last = M.navLastPageForPrimary and M.navLastPageForPrimary[kind == "units" and "uf_player" or "gf_layout"]
    return last == nil or last == KINDS[kind].page or kind == "units" and last == "frame_defaults"
end

local function Select(kind)
    if M.BlockCombatAction() then return false end
    if not M.SelectPage(KINDS[kind].page) then return false end
    return M.cache[KINDS[kind].page].looksUI or true
end
--- Opens the looks of kind ("units" or "groups") as one navigation step.
function LooksPage.Open(kind) return M.NavigateMenu(Select, kind) end
LooksPage.Select = Select

-- The editors' head tabs: this tab first, then the editor's own.
local headTabs = {}
function LooksPage.Tabs(kind, tabs)
    local list = headTabs[kind]
    if list and list.source == tabs then return list end
    list = { source = tabs, { value = "looks", text = KINDS[kind].tab, page = KINDS[kind].page } }
    for _, entry in ipairs(tabs) do
        if kind == "units" and entry.value == "arena" and list[#list].value == "boss" then
            -- No text: the tab draws the dropdown chevron (EditorShell's BindTab), the menu fonts have no arrow glyph.
            list[#list + 1] = { value = entry.value, text = "", width = 24, choices = { list[#list], entry } }
        else list[#list + 1] = entry end
    end
    headTabs[kind] = list
    return list
end

local function CardTexture(texture, kind, key)
    local base = MEDIA .. PICTURES[key] .. "-" .. KINDS[kind].picture .. "-card"
    local first, second = base .. ".png", base .. ".blp"
    if NATIVE_FIRST then first, second = second, first end
    if texture:SetTexture(first) == false and texture:SetTexture(second) == false then return false end
    texture:SetTexCoord(0, PICTURE_W / PICTURE_FILE, 0, PICTURE_H / PICTURE_FILE)
    return true
end

-- A 2 px accent ring with a light tint of its own: the menu skin owns the card's backdrop and can paint over its border.
local function PaintCard(ui, card)
    local T, key = M.Theme, card.key
    local selected = Looks.Selected(ui.kind) == key
    local modified = selected and Looks.Modified(ui.kind)
    local accent = modified and T.colors.warning or T.editorAccent or T.colors.accent
    local match = selected and not modified
    T.ApplyBackdrop(card, selected and T.colors.panel2 or T.colors.panel, selected and accent or T.colors.cardBorder)
    T.SelectRing(card.ring, match, card.wasSelected)
    card.wasSelected = match
    if selected then
        card.selected:SetText(modified and "Customized" or "Selected")
        card.selected:SetTextColor(accent[1], accent[2], accent[3])
    end
    card.selected:SetShown(selected)
    if key == "current" then card.caption:SetText(Looks.Before() and "Original look" or "Current look") end
    card.before:SetShown(not selected and (key ~= "current" or Looks.Before() ~= nil))
    if key ~= "current" or not card.liveWidth then return end
    local db = Looks.BeforePicture()
    -- Group members as the group preview shows them: three people, not one sample three times.
    local members = ui.kind == "groups" and M.LooksPreview.GroupMembers()
    for _, picture in ipairs(card.live) do picture:Paint(picture.scope, db, nil, members and members[picture.slot] or nil) end
end

local function NewCard(ui, info)
    local T = M.Theme
    local card = CreateFrame("Button", nil, ui.looks, T.Template())
    card._msuf2SkipHistoryCheckpoint = true
    card.key = info.key
    local frame = CreateFrame("Frame", nil, card)
    frame:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -8)
    card.frame = frame
    if info.key == "current" then
        frame:SetClipsChildren(true)
        card.live = {}
        for i, scope in ipairs(KINDS[ui.kind].live) do
            local picture = M.FramePicture.Create(frame, 1, 1)
            picture.scope, picture.slot = scope, i
            card.live[i] = picture
        end
    else
        local texture = frame:CreateTexture(nil, "ARTWORK")
        texture:SetPoint("CENTER", frame, "CENTER")
        if not CardTexture(texture, ui.kind, info.key) then return nil end
        card.texture = texture
    end
    card.ring = M.Theme.SelectionRing(card, 0.08)
    local name = T.Font(card, "GameFontNormalLarge", info.name, T.colors.title, "editorSection")
    card.caption = name
    name:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 12, 10)
    card.selected = T.Font(card, "GameFontHighlightSmall", "Selected", T.editorAccent or T.colors.accent, "control")
    card.selected:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -12, 12)
    card.selected:SetPoint("BOTTOMLEFT", name, "BOTTOMRIGHT", 6, 2)
    card.selected:SetJustifyH("RIGHT")
    card.selected:SetMaxLines(2)
    card.before = T.Font(card, "GameFontHighlightSmall", info.key == "current" and "" or "Look only", T.colors.muted, "control")
    if info.key == "current" then T.SetTranslatedText(card.before, "|T" .. T.media.historyUndo .. ":14:14|t") end
    card.before:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -12, 9)
    card.before:SetPoint("BOTTOMLEFT", name, "BOTTOMRIGHT", 6, -1)
    card.before:SetJustifyH("RIGHT")
    card.before:SetMaxLines(2)
    card:SetScript("OnClick", function()
        -- Record the paint on the entry so a pending menu refresh can reuse it.
        local applied, alreadyMatches = Looks.Apply(info.key, ui.kind)
        if applied then
            M.RunEntryRefreshers(ui.ctx.entry, { force = true })
            M.ShowHistoryFeedback(M.Format("Look applied: %s. Size and position unchanged.", name:GetText()), 6)
        elseif alreadyMatches then
            M.ShowStatusFeedback("This look already matches your settings.", "info", 2)
        end
    end)
    return card
end

-- The inner frame's anchors can still report zero during the parent's size change.
local function LayoutLive(ui, card, width, height)
    if card.liveWidth == width and card.liveHeight == height then return end
    card.liveWidth, card.liveHeight = width, height
    local frame, slot = card.frame, (height - 8) / #card.live
    for i, picture in ipairs(card.live) do
        picture:SetSize(width - 16, slot - 4)
        picture:ClearAllPoints()
        picture:SetPoint("TOP", frame, "TOP", 0, -4 - (i - 1) * slot)
    end
    -- The activation refresher handles a hidden build.
    if ui.body:IsVisible() then PaintCard(ui, card) end
end

-- Keep the All frames action independent of the menu font's arrow glyph.
local function CustomizeArt(row, T)
    for i, x in ipairs({ 14, 7, 20 }) do
        local track = row:CreateTexture(nil, "ARTWORK")
        track:SetSize(28, 2)
        track:SetPoint("LEFT", row, "LEFT", 16, (2 - i) * 9)
        track:SetColorTexture(1, 1, 1, 0.8)
        local knob = row:CreateTexture(nil, "OVERLAY")
        knob:SetTexture(T.media.switchKnob)
        knob:SetSize(8, 8)
        knob:SetPoint("CENTER", track, "LEFT", x, 0)
    end
    local arrow = row:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture(T.media.dropdownChevron)
    arrow:SetSize(32, 32)
    arrow:SetRotation(math.pi * 0.5)
    arrow:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    return arrow
end

-- Keep the full label between the sliders and the chevron when the description needs its own line.
local function LayoutCustomize(row, width)
    local title, line = row.title, row.line
    local space = width - 58 - 48
    local measure = title.GetUnboundedStringWidth or title.GetStringWidth
    local titleW = math.ceil(measure(title))
    local stacked = titleW + 12 + math.ceil(measure(line)) > space
    title:ClearAllPoints()
    line:ClearAllPoints()
    title:SetWidth(stacked and space or titleW)
    title:SetPoint("LEFT", row, "LEFT", 58, stacked and 11 or 0)
    line:SetWidth(stacked and space or space - titleW - 12)
    line:SetPoint("LEFT", row, "LEFT", stacked and 58 or 58 + titleW + 12, stacked and -11 or 0)
end

function LooksPage.DetailButton(parent, heading, subtitle, click, primary)
    local T = M.Theme
    local row = CreateFrame("Button", nil, parent, T.Template())
    row._msuf2SkipHistoryCheckpoint = true
    T.ApplyBackdrop(row, T.colors.panel, T.colors.accent)
    row.ring = T.SelectionRing(row, primary and 0.20 or 0)
    row.ring:Paint()
    local title = T.Font(row, "GameFontNormalLarge", heading, T.colors.title, "heading")
    local line = T.Font(row, "GameFontHighlightSmall", subtitle, T.colors.muted, "body")
    line:SetJustifyH("LEFT")
    row.title, row.line = title, line
    if primary then
        row.arrow = CustomizeArt(row, T)
        title:SetJustifyH("LEFT")
        title:SetWordWrap(false)
        line:SetMaxLines(2)
    else
        local arrow = T.Font(row, "GameFontNormalLarge", "›", T.colors.accent, "hero")
        arrow:SetPoint("RIGHT", row, "RIGHT", -18, 2)
        row.arrow = arrow
        title:SetPoint("LEFT", row, "LEFT", 18, 0)
        line:SetPoint("LEFT", title, "RIGHT", 12, 0)
        line:SetPoint("RIGHT", arrow, "LEFT", -8, 0)
    end
    row:SetScript("OnClick", click)
    return row
end

-- A look card restyles; the whole layout has its own setup. Two lines, so the longer languages keep theirs.
local SETUP_H = 56
local function SetupButton(parent)
    local row = LooksPage.DetailButton(parent, "Set up the complete layout", "Opens the setup. Nothing changes until you confirm there.",
        function() M.OpenSetup() end)
    local title, line = row.title, row.line
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", row, "TOPLEFT", 18, -9)
    title:SetPoint("RIGHT", row.arrow, "LEFT", -8, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    line:ClearAllPoints()
    line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 18, 9)
    line:SetPoint("RIGHT", row.arrow, "LEFT", -8, 0)
    line:SetWordWrap(false)
    return row
end

function LooksPage.Split(width)
    local settings = math.floor((width - GAP) * 0.46)
    local first = M.EditorShell.PreviewFirst()
    return settings, width - settings - GAP, first and width - settings or 0, first and 0 or settings + GAP
end

-- Looks column and preview side by side; the Layout button's saved order puts the preview first or second. A body too
-- narrow for a preview of MIN_PREVIEW beside the cards stacks them: preview above or below the cards, STACK_PREVIEW tall.
local MIN_PREVIEW, STACK_PREVIEW, MIN_STACK_PREVIEW, MIN_CARD_H = 420, 440, 300, 130
-- The height the looks column has without scrolling: from its top to the bottom of the visible page.
local function VisibleRoom(ui)
    local scroll, child = M.scrollFrame, M.scrollChild
    local visible = scroll and scroll:GetHeight() or 0
    local childTop, top = child and child:GetTop(), ui.body:GetTop()
    if visible <= 0 or not childTop or not top then return nil end
    return visible - (childTop - top) - 16
end
-- Use the subtitle row so the cards stay under the pointer between picks.
local function LayoutUnitText(ui, width)
    local button = ui.restoreFont
    if not button or width <= 0 then return end
    LayoutCustomize(ui.customize, width)
    local show = Looks.PreviousFont() ~= nil
    ui.line:SetShown(not show)
    ui.fontNotice:SetShown(show)
    button:SetShown(show)
    if not show then return end
    local buttonW = M.Theme.MeasureButtonWidth(button, 112, math.max(1, width - 8))
    button:SetWidth(buttonW)
    local measure = ui.fontNotice.GetUnboundedStringWidth or ui.fontNotice.GetStringWidth
    ui.fontNotice:SetWidth(math.max(1, math.min(math.ceil(measure(ui.fontNotice)) + 2, width - buttonW - 20)))
end

local function ShiftPair(ui, blend)
    local host, looks = ui.preview.host, ui.looks
    local x = ui.stacked and 0 or ui.body:GetWidth() - looks:GetWidth()
    local y = ui.stacked and -(ui.previewH + GAP) or 0
    local px = ui.stacked and 0 or looks:GetWidth() + GAP
    local py = ui.stacked and -(looks:GetHeight() + GAP) or 0
    looks:ClearAllPoints()
    host:ClearAllPoints()
    looks:SetPoint("TOPLEFT", ui.body, "TOPLEFT", x * blend, y * blend)
    host:SetPoint("TOPLEFT", ui.body, "TOPLEFT", px * (1 - blend), py * (1 - blend))
    if not ui.stacked then host:SetPoint("BOTTOM", ui.body, "BOTTOM", 0, 0) end
end

local function PlaceStackedPreview(ui, height)
    ui.previewH = height
    ui.preview.host:SetSize(ui.stackedWidth, height)
    ui.resetPair()
    ui.fit(ui.stackedLooksH + GAP + height)
end

local function Layout(ui, width, bodyHeight)
    if MSUF.Util.IsSecret(width) or MSUF.Util.IsSecret(bodyHeight) or not width or width < 200 then return end
    width = math.floor(width)
    if bodyHeight and ui.fittedBodyHeight then
        local fitted = ui.fittedBodyHeight
        ui.fittedBodyHeight = nil
        if ui.stacked and ui.stackedWidth == width and math.floor(bodyHeight + 0.5) == fitted then return end
    end
    local stacked = width - math.floor((width - GAP) * 0.46) - GAP < MIN_PREVIEW
    ui.stacked = stacked
    local looksW = stacked and width or math.floor((width - GAP) * 0.46)
    local cardW = math.floor((looksW - CARD_GAP) / 2)
    local cardH = math.floor((cardW - 16) * PICTURE_H / PICTURE_W) + 16 + CARD_LINE
    ui.title:SetWidth(looksW - 8)
    ui.line:SetWidth(looksW - 8)
    -- Reserve the subtitle even while the font notice replaces it: 6 above the title, 8 between rows.
    local y = math.max(84, 6 + 8 + math.ceil(ui.title:GetStringHeight() + ui.line:GetStringHeight()) + 8)
    local rows = math.ceil(#ui.cards / 2)
    -- Side by side the column fits the visible page: cards get less high down to MIN_CARD_H, only then the page scrolls.
    local room = not stacked and VisibleRoom(ui)
    if room then cardH = math.max(MIN_CARD_H, math.min(cardH, math.floor((room - y - 4 - 64 - 8 - SETUP_H) / rows) - CARD_GAP)) end
    local pictureH = cardH - 16 - CARD_LINE
    for i, card in ipairs(ui.cards) do
        local column, row = (i - 1) % 2, math.floor((i - 1) / 2)
        card:SetSize(cardW, cardH)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", ui.looks, "TOPLEFT", column * (cardW + CARD_GAP), -(y + row * (cardH + CARD_GAP)))
        card.frame:SetSize(cardW - 16, cardH - 8 - CARD_LINE)
        if card.live then LayoutLive(ui, card, cardW - 16, cardH - 8 - CARD_LINE) end
        -- The picture keeps its proportions in a lower card.
        if card.texture then
            local w = math.min(cardW - 16, math.floor(pictureH * PICTURE_W / PICTURE_H))
            card.texture:SetSize(w, math.floor(w * PICTURE_H / PICTURE_W + 0.5))
        end
    end
    y = y + math.ceil(#ui.cards / 2) * (cardH + CARD_GAP) + 4
    ui.customize:SetSize(looksW, 64)
    ui.customize:ClearAllPoints()
    ui.customize:SetPoint("TOPLEFT", ui.looks, "TOPLEFT", 0, -y)
    ui.setup:SetSize(looksW, SETUP_H)
    ui.setup:ClearAllPoints()
    ui.setup:SetPoint("TOPLEFT", ui.customize, "BOTTOMLEFT", 0, -8)
    local height = y + 64 + 8 + SETUP_H
    ui.looks:SetSize(looksW, height)
    LayoutUnitText(ui, looksW)
    ui.previewFirst = M.EditorShell.PreviewFirst()
    local host = ui.preview.host
    if stacked then
        ui.stackedWidth, ui.stackedLooksH = width, height
        return PlaceStackedPreview(ui, math.max(MIN_STACK_PREVIEW, ui.preview.HeightFor(width) or STACK_PREVIEW))
    end
    host:SetWidth(width - looksW - GAP)
    ui.resetPair()
    ui.fit(height)
end

function LooksPage.Paint(ui)
    LayoutUnitText(ui, ui.looks:GetWidth())
    for _, card in ipairs(ui.cards) do PaintCard(ui, card) end
    PaintCustomizeAvailability(ui)
    ui.customize.ring:Paint()
    ui.preview.Refresh()
end

-- The editors' head: this tab selected, the frame tabs beside it, the Layout button at the right. ui.switchKind puts that
-- kind's module switch at the right edge, the Layout button left of it; the tabs wrap or shorten before either.
function LooksPage.Header(ctx, builder, ui, title, values, get, selectTab, shift)
    local W, T = M.Widgets, M.Theme
    local width = builder.width or ctx.width or 720
    local kind = ui.switchKind
    local switchRoom = kind and W.ModuleSwitchWidth(KINDS[kind].module) + T.spacing.sm or 0
    local selector = { values = values, width = width,
        maxRight = width - M.EditorShell.LayoutWidth() - 3 * T.spacing.sm - 36 - switchRoom,
        label = "", labelWidth = 0, startX = 12, gap = 4, getValue = get, setValue = function() end,
        compactWhenWrapped = true }
    local metrics = W.MeasureScopeOverrideBar(values, selector)
    local head = builder:Section(title, math.max(54, math.abs(metrics.bottomY) + 10))
    if head.title then head.title:Hide() end
    ui.selector = W.ScopeOverrideBar(ctx, head, selector)
    for i = 1, #ui.selector.buttons do M.EditorShell.BindTab(ui.selector, i, selectTab) end
    ui.layoutButton, ui.resetPair = M.EditorShell.PairLayoutButton(head, function()
        ui.previewFirst = M.EditorShell.PreviewFirst()
    end, function(blend)
        if ui.preview then (shift or ShiftPair)(ui, blend) end
    end)
    ui.layoutButton:SetPoint("TOPRIGHT", head, "TOPRIGHT", -T.spacing.md - switchRoom, -T.spacing.lg)
    if kind then
        ui.moduleSwitch = ModuleSwitch(ctx, head, kind)
        -- Level with the middle of the 24 px Layout button.
        ui.moduleSwitch:SetPoint("RIGHT", head, "TOPRIGHT", -T.spacing.md, -T.spacing.lg - 12)
    end
    if W.AttachStickyPageHeader then W.AttachStickyPageHeader(head, { ctx = ctx, builder = builder, gap = 8 }) end
    ui.head = head
end

local function Fitter(ui, builder, section)
    local ctx = ui.ctx
    return function(height)
        local scroll = M.scrollFrame
        local visible, old = scroll and scroll:GetHeight(), section:GetHeight()
        if MSUF.Util.IsSecret(visible) or MSUF.Util.IsSecret(old) then return end
        local want = math.max(height + 24, math.floor(visible or 0) - PAGE_BOTTOM)
        old = old or 0
        if math.floor(old + 0.5) == want then return end
        -- The two body anchors report this height back, sometimes after SetHeight returns.
        ui.fittedBodyHeight = ui.stacked and want - 24 or nil
        section:SetHeight(want)
        builder.y = builder.y - (want - old)
        if ctx.SetContentHeight then ctx:SetContentHeight(math.abs(builder.y) + 28) end
    end
end

-- Everything the page shows while its system is off: no tabs, no editor, no preview, so no MSUF frame gets made.
local function BuildOff(ctx, builder, kind)
    local T, info = M.Theme, KINDS[kind]
    local section = builder:Section(info.offTitle, 170)
    if section.title then section.title:Hide() end
    local title = T.Font(section, "GameFontNormalHuge", info.offTitle, T.colors.title, "editorHero")
    title:SetPoint("TOPLEFT", section, "TOPLEFT", 16, -20)
    title:SetPoint("RIGHT", section, "RIGHT", -16, 0)
    title:SetJustifyH("LEFT")
    local line = T.Font(section, "GameFontHighlight", OFF_LINE, T.colors.muted, "editorLabel")
    line:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    line:SetPoint("RIGHT", section, "RIGHT", -16, 0)
    line:SetJustifyH("LEFT")
    line:SetMaxLines(2)
    local switch = ModuleSwitch(ctx, section, kind)
    -- Its label starts under the text.
    switch:SetPoint("TOPRIGHT", line, "BOTTOMLEFT", M.Widgets.ModuleSwitchWidth(info.module), -20)
    ctx.entry.looksUI = { kind = kind, ctx = ctx, off = true, title = title, line = line, moduleSwitch = switch }
end

local function Build(ctx, kind)
    if ctx.hiddenBuild then return end
    local T, info = M.Theme, KINDS[kind]
    local builder = M.Widgets.PageBuilder(ctx)
    if LooksPage.Off(kind) then return BuildOff(ctx, builder, kind) end
    local ui = { kind = kind, ctx = ctx, cards = {}, switchKind = kind }
    local values = LooksPage.Tabs(kind, M.EditorShell.Module(info.editor).adapter.ScopeTabs())
    LooksPage.Header(ctx, builder, ui, info.tab, values, function() return "looks" end, function(value)
        if value == "looks" then return end
        if kind == "groups" then M.GroupEditor.Open(value) else M.EditorPilot.Open(value) end
    end)
    local section = builder:Section(info.title, 640)
    if section.title then section.title:Hide() end
    local body = CreateFrame("Frame", nil, section)
    body:SetPoint("TOPLEFT", section, "TOPLEFT", 12, -12)
    body:SetPoint("BOTTOMRIGHT", section, "BOTTOMRIGHT", -12, 12)
    ui.body, ui.fit = body, Fitter(ui, builder, section)
    ui.looks = CreateFrame("Frame", nil, body)
    local title = T.Font(ui.looks, "GameFontNormalHuge", info.title, T.colors.title, "editorHero")
    title:SetPoint("TOPLEFT", ui.looks, "TOPLEFT", 4, -6)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    local line = T.Font(ui.looks, "GameFontHighlight", info.line, T.colors.muted, "editorLabel")
    line:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    line:SetJustifyH("LEFT")
    line:SetMaxLines(2)
    ui.title, ui.line = title, line
    if kind == "units" then
        local notice = T.Font(ui.looks, "GameFontHighlight", "Global font changed.", T.editorAccent or T.colors.accent, "control")
        notice:SetPoint("LEFT", ui.looks, "TOPLEFT", 4, -57)
        notice:SetJustifyH("LEFT")
        notice:SetMaxLines(2)
        local button = M.Widgets.RoleButton(ui.looks, "Restore my font", "normal", 150, 28)
        button._msuf2SkipHistoryCheckpoint = true
        button:SetPoint("LEFT", notice, "RIGHT", 12, 0)
        button:SetScript("OnClick", function()
            if Looks.RestoreFont() then M.RunEntryRefreshers(ctx.entry, { force = true }) end
        end)
        ui.fontNotice, ui.restoreFont = notice, button
    end
    local presets = Looks.Presets(true)
    for _, card in ipairs(Looks.CARDS) do
        local made = Looks.Available(card, presets) and NewCard(ui, card)
        if made then ui.cards[#ui.cards + 1] = made end
    end
    ui.customize = LooksPage.DetailButton(ui.looks, "Customize every detail", info.customize,
        function() Customize(kind) end, kind == "units")
    ui.setup = SetupButton(ui.looks)
    PaintCustomizeAvailability(ui)
    ui.preview = M.LooksPreview.Create(body, kind)
    -- Only the preview height changes when its scene or heading changes.
    function ui.preview.OnScene()
        if not ui.stacked then return end
        local want = math.max(MIN_STACK_PREVIEW, ui.preview.HeightFor(ui.stackedWidth))
        if want == ui.previewH then return end
        PlaceStackedPreview(ui, want)
        return true
    end
    ctx.entry.looksUI = ui
    body:SetScript("OnSizeChanged", function(_, width, height) Layout(ui, width, height) end)
    body:HookScript("OnShow", function()
        if ui.previewFirst ~= M.EditorShell.PreviewFirst() then Layout(ui, body:GetWidth()) end
    end)
    Layout(ui, body:GetWidth())
    M.TrackRefresh(ctx, function()
        if M.activeKey == info.page and body:IsVisible() then LooksPage.Paint(ui) end
    end)
end

for kind, info in pairs(KINDS) do
    M.RegisterPage(info.page, { title = info.tab, build = function(ctx) Build(ctx, kind) end, refreshInPlace = true })
end

--- The Frame Defaults editor's way back: "‹ Looks" left of its title.
function LooksPage.AttachBack(ui)
    local T = M.Theme
    local button = M.Widgets.RoleButton(ui.head, "‹ Looks", "normal", 84, 24)
    button._msuf2SkipHistoryCheckpoint = true
    button:SetPoint("TOPLEFT", ui.head, "TOPLEFT", 12, -14)
    button:SetScript("OnClick", function()
        LooksPage.Open(M._msuf2NavActiveKey == "gf_layout" and "groups" or "units")
    end)
    for _, text in ipairs({ ui.headerTitle, ui.headerSubtitle }) do
        local point, relative, relativePoint, x, y = text:GetPoint(1)
        text:SetPoint(point, relative, relativePoint, x + 84 + T.spacing.md, y)
    end
    ui.looksButton = button
end
