-- The preview beside the look cards: every frame of the tab in its current look, on the preview's own ground with its zoom
-- and Fit. A click on a frame opens that frame's tab. Cold path: built when the tab opens, painted on show and after a change.
local _, MSUF = ...
local M = MSUF.MSUF2
local LooksPreview = {}
M.LooksPreview = LooksPreview

-- Two columns per tab, top to bottom. A frame the client lacks has no size and is left out.
local COLUMNS = {
    units = { { "player", "pet", "pettarget", "focus", "focustarget", "party" }, { "target", "targettarget", "boss", "arena" } },
    groups = { { "party", "raid" }, { "mythicraid", "priority" } },
}
local LABELS = { player = "Player", target = "Target", targettarget = "Target of target", focus = "Focus",
    focustarget = "Focus target", pet = "Pet", pettarget = "Pet target", boss = "Boss", arena = "Arena", party = "Party",
    raid = "Raid", mythicraid = "Mythic raid", priority = "Priority" }
local GROUPS = { party = true, raid = true, mythicraid = true, priority = true }
local TAG_H, ROW_GAP, COLUMN_GAP, PAD, TOP, MEMBER_GAP = 20, 22, 56, 24, 56, 6
local HEADER, WRAPPED_HEADER = 10 + 40, 42 + 40

-- Who each frame of a stack shows. Party and Boss as in the picture; one entry `false` = the frame's own sample.
local UNIT_MEMBERS = {
    party = { { name = "Thrynn", hp = 0.64, class = "PALADIN" }, { name = "Kazzara", hp = 1, class = "WARRIOR" },
        { name = "Sylvia", hp = 0.35, class = "HUNTER" }, { name = "Jainara", hp = 0.88, class = "MAGE" } },
    boss = { { name = "Ragnaros", hp = 1 }, { name = "Majordomo", hp = 0.64 }, { name = "Flamewaker", hp = 0.41 } },
}
for _, member in ipairs(UNIT_MEMBERS.party) do member.player, member.reaction, member.leftName = true, "friendly", true end
local ONE = { false }
local GROUP_SIZE = 5
local groupMembers
-- The first members of the group preview: its names and classes, and the health it draws for each slot.
local function GroupMembers()
    if groupMembers then return groupMembers end
    local samples = MSUF.GF.PreviewSamples
    local classes = samples.PREVIEW_CLASSES
    groupMembers = {}
    for index = 1, GROUP_SIZE do
        groupMembers[index] = { name = samples.PREVIEW_NAMES[index], class = classes[(index - 1) % #classes + 1],
            hp = math.min(0.95, 0.34 + ((index * 13) % 55) * 0.01), player = true, reaction = "friendly" }
    end
    return groupMembers
end
LooksPreview.GroupMembers = GroupMembers
local function Members(kind, scope)
    if kind == "groups" then return GroupMembers() end
    return UNIT_MEMBERS[scope] or ONE
end

local function IsOn(scope)
    -- Priority has its own settings; the group readers fall back to Party for it.
    if scope == "priority" then return MSUF.GF.GetPriorityConf().enabled == true end
    if GROUPS[scope] then return M.GroupPage.Bool(scope, "enabled", false) end
    local conf = M.EnsureDB()[scope]
    return type(conf) ~= "table" or conf.enabled ~= false
end
local function OpenFrame(scope)
    if GROUPS[scope] then return M.GroupEditor.Open(scope) end
    return M.EditorPilot.Open(scope)
end

local function NewCell(view, scope)
    local T = M.Theme
    local cell = CreateFrame("Button", nil, view.scene)
    cell._msuf2SkipHistoryCheckpoint = true
    local tag = CreateFrame("Frame", nil, cell, T.Template())
    T.ApplyBackdrop(tag, T.colors.panel, T.colors.cardBorder)
    tag:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, 0)
    tag:SetHeight(TAG_H)
    local label = T.Font(tag, "GameFontHighlightSmall", LABELS[scope], T.colors.title, "control")
    label:SetPoint("LEFT", tag, "LEFT", 7, 0)
    tag:SetWidth(math.ceil(label:GetStringWidth() or 40) + 14)
    local off = T.Font(cell, "GameFontHighlightSmall", "Off", T.colors.muted, "control")
    off:SetPoint("LEFT", tag, "RIGHT", 8, 0)
    cell.pictures, cell.off, cell.scope, cell.tag = {}, off, scope, tag
    cell:SetScript("OnClick", function() OpenFrame(scope) end)
    local tip = "Click a frame to change only that one"
    if view.kind == "units" then
        if scope == "party" then
            tip = "These four examples show your teammates. Open Party and check Show player to include your own frame."
        else
            tip = "Open this frame to see its level, icons and other details."
        end
    end
    M.AddTooltip(cell, LABELS[scope], tip)
    return cell
end

-- The highest top of what frame and its children draw (name plaques, health text, portraits); nil without layout.
local function DrawnTop(frame, depth, most)
    for _, region in ipairs({ frame:GetRegions() }) do
        local top = region:IsVisible() and (not region.GetText or (region:GetText() or "") ~= "") and region:GetTop()
        if top and (not most or top > most) then most = top end
    end
    if depth > 0 then
        for _, child in ipairs({ frame:GetChildren() }) do
            if child:IsVisible() then most = DrawnTop(child, depth - 1, most) end
        end
    end
    return most
end
LooksPreview.DrawnTop = DrawnTop

-- Paints the cell's stack (one picture per member, kept for the next paint); returns the stack's height. Each picture
-- gets room for what it draws above the frame and below the castbar.
local function PaintStack(cell, paint, members, width, height, frameH, on, above, below)
    local pictures = cell.pictures
    local offsetY = (height - frameH) / 2
    local resize = cell.memberW ~= width or cell.memberH ~= height
    cell.memberW, cell.memberH = width, height
    local reach
    for index, member in ipairs(members) do
        local picture = pictures[index] or M.FramePicture.Create(cell, 1, 1)
        pictures[index] = picture
        if resize or not picture.stackY then picture:SetSize(width, height) end
        -- Only the first picture is measured, relative to its own top. Keep
        -- existing anchors while painting and position each member once.
        if index == 1 and not picture.stackY then picture:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, 0) end
        local _, kept = picture:Paint(paint, nil, 1, member or nil, offsetY)
        if index == 1 and kept then reach = cell.reach end
        picture:SetMuted(not on)
        picture:Show()
    end
    for index = #members + 1, #pictures do pictures[index]:Hide() end
    if not reach then
        local first, top = pictures[1], pictures[1]:GetTop()
        local drawn = top and LooksPreview.DrawnTop(first.body, 6)
        reach = drawn and math.ceil(drawn - top)
        cell.reach = reach
    end
    local over = math.max(above, reach or 0)
    local span = over + height + below
    cell.over = over
    for index = 1, #members do
        local picture = pictures[index]
        local y = -(TAG_H + 4 + over + (index - 1) * (span + MEMBER_GAP))
        if picture.stackY ~= y then
            picture:ClearAllPoints()
            picture:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, y)
            picture.stackY = y
        end
    end
    return #members * span + (#members - 1) * MEMBER_GAP
end

-- Paints every frame and stacks the columns; returns the scene's own width and height. A column also holds what its
-- attached portraits reach out of the frames (the frames keep their anchors in their cells).
local function PaintCells(view)
    local x, sceneH = PAD, 0
    for _, column in ipairs(COLUMNS[view.kind]) do
        local y, columnW, left = TOP, 0, 0
        for _, scope in ipairs(column) do
            local supported = M.SupportsFrameScope(scope)
                and (view.kind ~= "units" or not GROUPS[scope] or not M.LooksPage.Off("groups"))
            local on = supported and IsOn(scope)
            local width, height, frameH, spec
            -- A unit frame that is off has no place among all frames (only active frames show, as in the picture).
            if supported and (view.kind ~= "units" or on) then
                width, height, frameH, spec = M.FramePicture.Size(scope)
            end
            local cell = view.cells[scope]
            if width then
                local reachL, reachR, above, bottom = M.FramePicture.PortraitOutside(spec, frameH)
                local below = math.max(0, bottom - (height - frameH))
                cell = cell or NewCell(view, scope)
                view.cells[scope] = cell
                local stackH = PaintStack(cell, scope, Members(view.kind, scope), width, height, frameH, on, above, below)
                cell.off:SetShown(not on)
                local cellW = math.max(width, 80)
                cell:SetSize(cellW, stackH + TAG_H + 4)
                cell:SetHitRectInsets(-reachL, math.min(0, cellW - width - reachR), 0, 0)
                cell:Show()
                cell.y, y = y, y + stackH + TAG_H + 4 + ROW_GAP
                left, columnW = math.max(left, reachL), math.max(columnW, width + reachR)
            elseif cell then
                cell:Hide()
            end
        end
        for _, scope in ipairs(column) do
            local cell = view.cells[scope]
            if cell and cell:IsShown() then
                cell:ClearAllPoints()
                cell:SetPoint("TOPLEFT", view.scene, "TOPLEFT", x + left, -cell.y)
            end
        end
        x, sceneH = x + left + columnW + COLUMN_GAP, math.max(sceneH, y)
    end
    return x - COLUMN_GAP + PAD, sceneH + PAD
end

-- Zoom, Fit and a resize only scale the painted scene; nothing is compiled again.
local function Rescale(host, _, hostWidth, hostHeight)
    local view = host.view
    local width, height = view.sceneW, view.sceneH
    if not width or not host:IsVisible() then return end
    if view.scroll and not view.scroll:IsShown() then return end
    if not hostHeight then
        hostHeight = host:GetHeight()
        if MSUF.Util.IsSecret(hostHeight) then return end
    end
    local availableWidth = hostWidth
    if not availableWidth then
        availableWidth = host:GetWidth()
        if MSUF.Util.IsSecret(availableWidth) then return end
    end
    local roomW, roomH = availableWidth - 16, hostHeight - view.heightInset
    if view.scroll then
        local _, _, _, _, y = view.hint:GetPoint()
        local top = view.hint:GetHeight() - y + 8
        roomW, roomH = math.max(1, roomW - 8), math.max(1, roomH - top)
        view.scroll:ClearAllPoints()
        view.scroll:SetPoint("TOPLEFT", host, "TOPLEFT", 8, -top)
        view.scroll:SetSize(roomW, roomH)
        -- Long lists stay readable and scroll. Fit deliberately shows every row at once.
        local minimum = host._msuf2KeepFit and 0 or 0.85
        host._mockAutoScale = math.min(1.5, roomW / width, math.max(minimum, roomH / height))
        -- The list scrolls only up and down: zoom stops where the rows fill the column, so no icon is cut off at the side.
        if host._manualZoom then host._manualZoom = math.min(host._manualZoom, roomW / width) end
        view.child:SetSize(roomW, math.max(roomH, math.ceil(height * (host._manualZoom or host._mockAutoScale))))
        view.scroll:_msuf2RefreshScrollBar()
    else
        -- Auto-fit and the scene centre reserve the same space for the heading.
        host._mockAutoScale = math.min(1.5, math.max(1, roomW) / width, math.max(1, roomH) / height)
    end
    local scale = host._manualZoom or host._mockAutoScale
    if hostWidth and not view.scroll and scale == host._mockScale then return end
    host._mockScale = scale
    view.scene:SetScale(scale)
    view.zoom.UpdateControls(host)
end
-- Paints every frame again (on show and after a change), then scales.
local function PreviewTools(view)
    local host, T = view.host, M.Theme
    host.zoomReadout:Hide()
    host.zoomOneButton:Hide()
    host.zoomInButton:ClearAllPoints()
    host.zoomInButton:SetPoint("LEFT", host.zoomOutButton, "RIGHT", 4, 0)
    host.zoomHelpButton:ClearAllPoints()
    host.zoomHelpButton:SetPoint("LEFT", host.zoomFitButton, "RIGHT", 4, 0)
    local snap = M.PreviewSelectionBar.CreateSnapToggle(host, host, M.PreviewHelpers, true)
    local animate = T.Button(host, "Animate", 82, 24, { history = false, noSearch = true })
    animate:SetPoint("RIGHT", snap, "LEFT", -8, 0)
    animate:SetFrameLevel(snap:GetFrameLevel())
    local clock, elapsed
    local function Paint(time)
        for _, cell in pairs(view.cells) do
            for _, picture in ipairs(cell.pictures) do
                if picture:IsVisible() or not time then picture:SetClock(time, not picture:IsVisible()) end
            end
        end
    end
    local function Stop()
        if not elapsed then return end
        clock:Stop()
        elapsed = nil
        animate:SetText("Animate")
        Paint(nil)
    end
    local function Tick()
        if not elapsed or not host:IsVisible() or M.IsConfigCombatLocked() then return Stop() end
        elapsed = elapsed + 0.1
        Paint(elapsed)
    end
    animate:SetScript("OnClick", function()
        if elapsed then return Stop() end
        if M.IsConfigCombatLocked() then return end
        if not clock then
            clock = host:CreateAnimationGroup()
            clock:CreateAnimation():SetDuration(0.1)
            clock:SetLooping("REPEAT")
            clock:SetScript("OnLoop", Tick)
        end
        animate:SetText("Stop")
        elapsed = 0
        clock:Play()
    end)
    host:HookScript("OnHide", Stop)
    view.animate, view.snap = animate, snap
end

local function Refresh(host)
    local view = host.view
    if not host:IsVisible() or M.IsConfigCombatLocked() then return end
    if view.scroll and not view.scroll:IsShown() then return end
    view.sceneW, view.sceneH = view.paint(view)
    view.scene:SetSize(view.sceneW, view.sceneH)
    if not (view.OnScene and view.OnScene()) then Rescale(host) end
end

--- The preview of kind ("units" or "groups") in parent; view:Refresh() repaints it.
function LooksPreview.Create(parent, kind, paint, message)
    local H, T = M.PreviewHelpers, M.Theme
    local host = CreateFrame("Frame", nil, parent, T.Template())
    host:SetClipsChildren(true)
    if COLUMNS[kind] then host._msuf2PreviewBackground = "dark_stone" end
    H.ApplyPreviewChrome(host, "canvas", T)
    local zoom = {}
    H.InstallZoomPan(zoom, { themeButton = true })
    zoom.Configure({ T = T, TR = M.Tr })
    host._msuf2SmartEditor = true
    local _, _, fitVisible = H.BuildZoomBar(host, host, { T = T, Tr = M.Tr, themeReadout = true, CreateZoomButton = zoom.CreateButton,
        width = not message and not paint and 110 or nil, StepZoom = zoom.Step, SetZoom = zoom.SetZoom })
    -- Only the frame and group overviews have a fixed background.
    host.previewBackgroundButton:Hide()
    local hint = CreateFrame(message and "Button" or "Frame", nil, host, T.Template())
    T.ApplyBackdrop(hint, T.colors.panel, T.colors.cardBorder)
    hint:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -10)
    hint:SetHeight(message and 28 or 40)
    hint:SetFrameLevel(host:GetFrameLevel() + 60)
    local text = T.Font(hint, "GameFontNormal", message or "Sample frames. Click one to edit.", T.colors.title, message and "section" or "editorSection")
    text:SetPoint("LEFT", hint, "LEFT", message and 26 or 10, 0)
    local scroll, child
    if message then
        scroll, child = M.EditorShellPanels.ScrollPanel(host, 0)
        -- Ctrl + wheel over the rows zooms like everywhere else in the preview; the plain wheel scrolls the rows.
        local function Wheel(_, delta)
            if IsControlKeyDown() then host._msuf2PreviewZoomWheel(host, delta) else scroll._msuf2ScrollByWheel(delta) end
        end
        scroll:SetScript("OnMouseWheel", Wheel)
        child:SetScript("OnMouseWheel", Wheel)
        text:SetPoint("RIGHT", hint, "RIGHT", -10, 0)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(true)
    end
    -- Keep the heading offset in host units when the scene scales.
    local center = child or CreateFrame("Frame", nil, host)
    if not child then
        center:SetSize(1, 1)
        center:SetPoint("CENTER", host, "CENTER", 0, -HEADER / 2)
    end
    local scene = CreateFrame("Frame", nil, child or host)
    scene:SetPoint("CENTER", center, "CENTER", 0, 0)
    local view = { kind = kind, host = host, scene = scene, zoom = zoom, cells = {}, paint = paint or PaintCells,
        hint = hint, hintText = text, scroll = scroll, child = child, heightInset = child and 16 or 16 + HEADER }
    host.view, host.Refresh = view, Rescale
    if not message and not paint then PreviewTools(view) end
    -- The Looks pages paint the cards and scene together in their activation refresher.
    if paint then host:HookScript("OnShow", Refresh) end
    local natural, tools, hintWidth, hintHeight, wrapped = message and 276 or 260, nil, 0, message and 28 or 40, false
    local function LayoutHint(source, width, hostHeight)
        if source and not tools then return end
        if source ~= host then
            width, hostHeight = host:GetWidth(), nil
        elseif MSUF.Util.IsSecret(hostHeight) then return end
        if MSUF.Util.IsSecret(width) then return end
        if source ~= host then
            local measure = message and text.GetUnboundedStringWidth or text.GetStringWidth
            local measured = measure(text)
            if not MSUF.Util.IsSecret(measured) and measured and measured > 0 then
                natural = math.ceil(measured) + (message and 36 or 20)
            end
            if not source then
                local barWidth = host.zoomBar:GetWidth()
                if MSUF.Util.IsSecret(barWidth) then return end
                tools = barWidth
            end
        end
        local wrap = width > 0 and width < natural + tools + 24
        local moved = wrap ~= wrapped
        if moved then
            wrapped = wrap
            hint:ClearAllPoints()
            hint:SetPoint("TOPLEFT", host, "TOPLEFT", 12, wrap and -42 or -10)
            if not message then
                local space = wrap and WRAPPED_HEADER or HEADER
                view.heightInset = 16 + space
                center:ClearAllPoints()
                center:SetPoint("CENTER", host, "CENTER", 0, -space / 2)
            end
        end
        local target = message and math.max(60, math.min(natural, width - 24)) or natural
        local resized = target ~= hintWidth
        if resized then
            hintWidth = target
            hint:SetWidth(target)
        end
        local heightChanged = false
        if message and (resized or source ~= host) then
            local height = text:GetStringHeight()
            if not MSUF.Util.IsSecret(height) and height then
                local wanted = math.max(28, height + 10)
                if wanted ~= hintHeight then
                    hintHeight, heightChanged = wanted, true
                    hint:SetHeight(wanted)
                end
            end
        end
        if source == text then return end
        -- A stacked height change already scales via OnSizeChanged.
        if moved and not source and view.OnScene and view.sceneW and view.OnScene() then return end
        if source or moved or heightChanged then Rescale(host, nil, width, hostHeight) end
    end
    host.zoomBar._msuf2LayoutHint = LayoutHint
    host:HookScript("OnSizeChanged", LayoutHint)
    if fitVisible then LayoutHint() end
    if message then
        function view.SetHint(value)
            T.SetTranslatedText(text, value)
            LayoutHint(text)
        end
    end
    function view.Refresh() Refresh(host) end
    -- The host height at which the whole scene fits width at its largest scale up to 1 (nil before the first paint).
    function view.HeightFor(width)
        if not view.sceneW then return nil end
        local scale = math.min(1, (width - 16) / view.sceneW)
        local space = not message and tools and width < natural + tools + 24 and WRAPPED_HEADER or HEADER
        return math.ceil(view.sceneH * scale) + 16 + space
    end
    return view
end
