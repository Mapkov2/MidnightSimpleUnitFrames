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
local KINDS = {
    units = { page = "looks_units", tab = "All frames", title = "Pick a look for all your frames",
        line = "Player, Target, Focus, Party and the rest match. Size and position stay.", editor = "unitframes",
        customize = "textures, colors, text, castbar, for all frames", picture = "units", live = { "player", "target" } },
    groups = { page = "looks_groups", tab = "All groups", title = "Pick a look for all your groups",
        line = "Party, Raid, Mythic raid and Priority match. Size, position and font stay.", editor = "groupframes",
        customize = "textures, colors, text, shared with your unit frames", picture = "group", live = { "party", "party", "party" } },
}
LooksPage.KINDS = KINDS
local GAP, CARD_GAP, CARD_LINE, PAGE_BOTTOM = 16, 12, 34, 34

-- Unit Frames and Group Frames open on their looks the first time; afterwards on the tab shown last (the rail's memory of
-- the last page under each item; the Frame Defaults editor is part of the All frames tab).
-- Where "‹ Looks" goes: All groups when the page before the Frame Defaults editor was All groups, else All frames (the
-- page history's last other page: the editor's own part steps are entries of its page).
local function BackKind()
    local stack = M.pageBackStack or {}
    for i = #stack, 1, -1 do
        local page = stack[i].page
        if page ~= "frame_defaults" then return page == KINDS.groups.page and "groups" or "units" end
    end
    return "units"
end
-- The Frame Defaults editor opened from Group Frames (All groups' Customize) keeps Group Frames lit in the rail: the rail
-- item lit when it opens (M._msuf2NavActiveKey, the page navigation's last lit key).
M.navPrimaryFrom = M.navPrimaryFrom or {}
M.navPrimaryFrom.frame_defaults = function() return M._msuf2NavActiveKey == "gf_layout" and "gf_layout" or nil end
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
    for _, entry in ipairs(tabs) do list[#list + 1] = entry end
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
local EDGES = { { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 },
    { "TOPLEFT", "BOTTOMLEFT", 2 }, { "TOPRIGHT", "BOTTOMRIGHT", 2 } }
local function Ring(owner, tint)
    local ring = CreateFrame("Frame", nil, owner)
    ring:SetAllPoints(owner)
    ring:SetFrameLevel(owner:GetFrameLevel() + 20)
    for i, edge in ipairs(EDGES) do
        local texture = ring:CreateTexture(nil, "OVERLAY")
        texture:SetPoint(edge[1])
        texture:SetPoint(edge[2])
        if edge[3] then texture:SetWidth(edge[3]) else texture:SetHeight(edge[4]) end
        ring[i] = texture
    end
    ring.tint = ring:CreateTexture(nil, "ARTWORK")
    ring.tint:SetAllPoints(ring)
    function ring:Paint()
        local c = M.Theme.colors.accent
        for i = 1, #EDGES do self[i]:SetColorTexture(c[1], c[2], c[3], 1) end
        self.tint:SetColorTexture(c[1], c[2], c[3], tint)
    end
    return ring
end

local function PaintCard(ui, card)
    local T, key = M.Theme, card.key
    local selected = Looks.Selected(ui.kind) == key
    T.ApplyBackdrop(card, selected and T.colors.panel2 or T.colors.panel, selected and T.colors.accent or T.colors.cardBorder)
    card.ring:SetShown(selected)
    if selected then card.ring:Paint() end
    card.selected:SetShown(selected)
    card.before:SetShown(key == "current" and Looks.Before() ~= nil and not selected)
    if key ~= "current" then return end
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
    frame:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -8, CARD_LINE)
    card.frame = frame
    if info.key == "current" then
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
    card.ring = Ring(card, 0.08)
    local name = T.Font(card, "GameFontNormalLarge", info.name, T.colors.title, "section")
    name:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 12, 10)
    card.selected = T.Font(card, "GameFontHighlightSmall", "Selected", T.colors.accent, "control")
    card.selected:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -12, 12)
    card.before = T.Font(card, "GameFontHighlightSmall", "As it was before", T.colors.muted, "control")
    card.before:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -12, 12)
    card:SetScript("OnClick", function()
        if Looks.Apply(info.key, ui.kind) then LooksPage.Paint(ui) end
    end)
    return card
end

local function LayoutLive(ui, card)
    local frame, count = card.frame, #card.live
    local width, height = frame:GetWidth(), frame:GetHeight()
    local slot = (height - 8) / count
    local resized = false
    for i, picture in ipairs(card.live) do
        local w, h = width - 16, slot - 4
        resized = resized or picture:GetWidth() ~= w or picture:GetHeight() ~= h
        picture:SetSize(w, h)
        picture:ClearAllPoints()
        picture:SetPoint("TOP", frame, "TOP", 0, -4 - (i - 1) * slot)
    end
    -- A picture scales its frames to its size when it paints: one painted at its first 1x1 size stays tiny.
    if resized then PaintCard(ui, card) end
end

function LooksPage.DetailButton(parent, heading, subtitle, click)
    local T = M.Theme
    local row = CreateFrame("Button", nil, parent, T.Template())
    row._msuf2SkipHistoryCheckpoint = true
    T.ApplyBackdrop(row, T.colors.panel, T.colors.accent)
    row.ring = Ring(row, 0)
    row.ring:Paint()
    local title = T.Font(row, "GameFontNormalLarge", heading, T.colors.title, "heading")
    title:SetPoint("LEFT", row, "LEFT", 18, 0)
    local line = T.Font(row, "GameFontHighlightSmall", subtitle, T.colors.muted, "body")
    line:SetPoint("LEFT", title, "RIGHT", 12, 0)
    local arrow = T.Font(row, "GameFontNormalLarge", "›", T.colors.accent, "hero")
    arrow:SetPoint("RIGHT", row, "RIGHT", -18, 2)
    row.arrow, row.line = arrow, line
    line:SetPoint("RIGHT", arrow, "LEFT", -8, 0)
    line:SetJustifyH("LEFT")
    row:SetScript("OnClick", click)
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
local function Layout(ui)
    local width = math.floor(ui.body:GetWidth() or 0)
    if width < 200 then return end
    local stacked = width - math.floor((width - GAP) * 0.46) - GAP < MIN_PREVIEW
    ui.stacked = stacked
    local looksW = stacked and width or math.floor((width - GAP) * 0.46)
    local cardW = math.floor((looksW - CARD_GAP) / 2)
    local cardH = math.floor((cardW - 16) * PICTURE_H / PICTURE_W) + 16 + CARD_LINE
    local y = 70
    local rows = math.ceil(#ui.cards / 2)
    -- Side by side the column fits the visible page: cards get less high down to MIN_CARD_H, only then the page scrolls.
    local room = not stacked and VisibleRoom(ui)
    if room then cardH = math.max(MIN_CARD_H, math.min(cardH, math.floor((room - y - 4 - 64) / rows) - CARD_GAP)) end
    local pictureH = cardH - 16 - CARD_LINE
    for i, card in ipairs(ui.cards) do
        local column, row = (i - 1) % 2, math.floor((i - 1) / 2)
        card:SetSize(cardW, cardH)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", ui.looks, "TOPLEFT", column * (cardW + CARD_GAP), -(y + row * (cardH + CARD_GAP)))
        if card.live then LayoutLive(ui, card) end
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
    local height = y + 64
    ui.looks:SetSize(looksW, height)
    local previewFirst = M.EditorShell.PreviewFirst()
    ui.previewFirst = previewFirst
    local host = ui.preview.host
    ui.looks:ClearAllPoints()
    host:ClearAllPoints()
    if stacked then
        -- As high as the scene needs at the scale the width allows (a fixed height drew it at 55 % in a narrow window).
        local previewH = math.max(MIN_STACK_PREVIEW, ui.preview.HeightFor(width) or STACK_PREVIEW)
        ui.previewH = previewH
        ui.looks:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 0, previewFirst and -(previewH + GAP) or 0)
        host:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 0, previewFirst and 0 or -(height + GAP))
        host:SetSize(width, previewH)
        return ui.fit(height + GAP + previewH)
    end
    ui.looks:SetPoint("TOPLEFT", ui.body, "TOPLEFT", previewFirst and width - looksW or 0, 0)
    host:SetPoint("TOPLEFT", ui.body, "TOPLEFT", previewFirst and 0 or looksW + GAP, 0)
    host:SetPoint("BOTTOM", ui.body, "BOTTOM", 0, 0)
    host:SetWidth(width - looksW - GAP)
    ui.fit(height)
end

function LooksPage.Paint(ui)
    for _, card in ipairs(ui.cards) do PaintCard(ui, card) end
    ui.customize.ring:Paint()
    ui.preview.Refresh()
end

-- The editors' head: this tab selected, the frame tabs beside it, the Layout button at the right.
function LooksPage.Header(ctx, builder, ui, title, values, get, selectTab, layout, expanded)
    local W, T = M.Widgets, M.Theme
    local width = builder.width or ctx.width or 720
    local selector = { values = values, width = width, maxRight = width - M.EditorShell.LayoutWidth() - 3 * T.spacing.sm - 36,
        label = "", labelWidth = 0, startX = 12, gap = 4, getValue = get, setValue = function() end,
        compactWhenWrapped = true }
    local metrics = W.MeasureScopeOverrideBar(values, selector)
    local head = builder:Section(title, math.max(54, math.abs(metrics.bottomY) + 10))
    if head.title then head.title:Hide() end
    ui.selector = W.ScopeOverrideBar(ctx, head, selector)
    for i, tab in ipairs(ui.selector.buttons) do
        local entry = values[i]
        tab:SetScript("OnClick", function() selectTab(entry.value) end)
        if entry.compactText then M.AddTooltip(tab, entry.text) end
    end
    ui.layoutButton = M.EditorShell.LayoutButton(head, layout, not expanded, nil, expanded)
    ui.layoutButton:SetPoint("TOPRIGHT", head, "TOPRIGHT", -T.spacing.md, -T.spacing.lg)
    if W.AttachStickyPageHeader then W.AttachStickyPageHeader(head, { ctx = ctx, builder = builder, gap = 8 }) end
    ui.head = head
end

local function Fitter(ctx, builder, section)
    return function(height)
        local scroll = M.scrollFrame
        local visible = scroll and math.floor(scroll:GetHeight() or 0) or 0
        local want = math.max(height + 24, visible - PAGE_BOTTOM)
        local old = section:GetHeight() or 0
        if math.floor(old + 0.5) == want then return end
        section:SetHeight(want)
        builder.y = builder.y - (want - old)
        if ctx.SetContentHeight then ctx:SetContentHeight(math.abs(builder.y) + 28) end
    end
end

local function Build(ctx, kind)
    if ctx.hiddenBuild then return end
    local T, info = M.Theme, KINDS[kind]
    local ui = { kind = kind, ctx = ctx, cards = {} }
    local builder = M.Widgets.PageBuilder(ctx)
    local values = LooksPage.Tabs(kind, M.EditorShell.Module(info.editor).adapter.ScopeTabs())
    LooksPage.Header(ctx, builder, ui, info.tab, values, function() return "looks" end, function(value)
        if value == "looks" then return end
        if kind == "groups" then M.GroupEditor.Open(value) else M.EditorPilot.Open(value) end
    end, function() Layout(ui) end)
    local section = builder:Section(info.title, 640)
    if section.title then section.title:Hide() end
    local body = CreateFrame("Frame", nil, section)
    body:SetPoint("TOPLEFT", section, "TOPLEFT", 12, -12)
    body:SetPoint("BOTTOMRIGHT", section, "BOTTOMRIGHT", -12, 12)
    ui.body, ui.fit = body, Fitter(ctx, builder, section)
    ui.looks = CreateFrame("Frame", nil, body)
    local title = T.Font(ui.looks, "GameFontNormalHuge", info.title, T.colors.title, "hero")
    title:SetPoint("TOPLEFT", ui.looks, "TOPLEFT", 4, -6)
    local line = T.Font(ui.looks, "GameFontHighlight", info.line, T.colors.muted, "accordion")
    line:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    ui.title, ui.line = title, line
    local presets = Looks.Presets()
    for _, card in ipairs(Looks.CARDS) do
        local made = Looks.Available(card, presets) and NewCard(ui, card)
        if made then ui.cards[#ui.cards + 1] = made end
    end
    ui.customize = LooksPage.DetailButton(ui.looks, "Customize every detail", info.customize,
        function() M.EditorPilot.Open("all frames") end)
    ui.preview = M.LooksPreview.Create(body, kind)
    -- A stacked preview takes its height from the painted scene: lay out again once that is known or has changed.
    function ui.preview.OnScene()
        local want = ui.stacked and math.max(MIN_STACK_PREVIEW, ui.preview.HeightFor(math.floor(body:GetWidth() or 0)))
        if want and want ~= ui.previewH then Layout(ui) end
    end
    ctx.entry.looksUI = ui
    body:SetScript("OnSizeChanged", function() Layout(ui) end)
    body:HookScript("OnShow", function()
        if ui.previewFirst ~= M.EditorShell.PreviewFirst() then Layout(ui) end
    end)
    Layout(ui)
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
    button:SetScript("OnClick", function() LooksPage.Open(BackKind()) end)
    for _, text in ipairs({ ui.headerTitle, ui.headerSubtitle }) do
        local point, relative, relativePoint, x, y = text:GetPoint(1)
        text:SetPoint(point, relative, relativePoint, x + 84 + T.spacing.md, y)
    end
    ui.looksButton = button
end
