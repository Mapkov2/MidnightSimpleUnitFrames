local _, MSUF = ...
local M = MSUF.MSUF2
local W, T, Tr = M.Widgets, M.Theme, M.TranslateText
local Row, Space, Heights = T.editorRow, T.spacing, T.controlHeights
local Pixel = MSUF.Require("MSUF_PixelLayoutRegion", "MSUF_Menu2_EditorShellPanels.lua")
local List, Inspector = {}, {}
local Panels = { List = List, Inspector = Inspector }
M.EditorShellPanels = Panels

function Panels.Button(parent, label, click, width)
    local button = T.StyleTabButton(T.Button(parent, label, width or 68, 24, { history = false, noSearch = true }))
    -- The width is a minimum: 51 cut "Active" by three units.
    if label ~= "" then button:SetWidth(T.MeasureTabWidth(button:GetText(), width or 68, button._msuf2Label)) end
    button:SetScript("OnClick", click)
    return button
end
local function Title(parent, text, role)
    local label = T.Font(parent, "GameFontNormal", text, T.colors.text, role or "body")
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    return label
end
local function NewPanel(body)
    local panel = Pixel(CreateFrame("Frame", nil, body, "BackdropTemplate"))
    panel:SetClipsChildren(true)
    M.PreviewHelpers.ApplyPreviewChrome(panel, "sidebar", T)
    -- Match the Nameplates rails even when the host skin uses a translucent sidebar.
    local fill = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
    local color = T.colors.coreShadow
    fill:SetAllPoints(panel)
    fill:SetColorTexture(color[1], color[2], color[3], 1)
    return panel
end
function Panels.ScrollPanel(parent, top, barX)
    local scroll = Pixel(CreateFrame("ScrollFrame", nil, parent))
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", Space.xs, -top)
    scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 6)
    local child = Pixel(CreateFrame("Frame", nil, scroll))
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    T.StyleScrollFrame(scroll, scroll, barX or T.SCROLLBAR_IN_LANE)
    scroll:HookScript("OnSizeChanged", function(self, width) child:SetWidth(math.max(1, width)) end)
    return scroll, child
end
local function PartLabel(ui, part)
    local label = ui.mod.adapter.PartLabel
    return (label and label(part, ui.scope)) or part.label or part.key
end
-- Use the sidebar's locale normalization, synonyms and spelling matcher on this scope's records only.
local function Match(ui, label, query, clauses, fuzzy, localized)
    local engine = M.Search.Text
    local record = ui.searchRecords[label]
    if not record then
        local norm = engine.NormalizeSearchText(localized and label or Tr(label))
        local source = engine.NormalizeSearchText(label)
        record = { labelNorm = norm, sourceLabelNorm = source, titleNorm = "", groupNorm = "", haystack = norm .. " " .. source }
        ui.searchRecords[label] = record
    end
    if record.labelNorm == query or record.sourceLabelNorm == query then return 10000 end
    if record.haystack:find(query, 1, true) then return 5000 end
    if #clauses == 0 then return end
    local score = 0
    for _, clause in ipairs(clauses) do
        local found, clauseScore = engine.ClauseScore(record, clause, fuzzy)
        if not found then return end
        score = score + clauseScore
    end
    return score
end
local function SettingLabel(setting)
    local label = setting.label or setting.key
    return setting.localizedLabel and label or Tr(label)
end
local function AddHit(hits, part, setting, score, switch)
    hits[#hits + 1] = { part = part, setting = setting, switch = switch, score = score, order = #hits + 1 }
end
local function BestMatch(a, b)
    if a.score == b.score then return a.order < b.order end
    return a.score > b.score
end
local function PartOrder(a, b)
    if a.rank == b.rank then return a.order < b.order end
    return a.rank < b.rank
end
-- The open groups of the scope, each with the order it was opened in (0: opened for a picked part, not by hand). They live on the
-- module for the session with a revision, so a page that a resize builds anew, or its other window layout, shows the same folds. A new
-- session and List.Enter start from the one group the menu state remembers for the scope; List.Enter also keeps the group that
-- showed the inspected part's row.
local opened = 0
local function RememberedGroup(ui)
    return M.GetPersistentMenuStateTable("editorOpenGroup"), ui.ctx.key .. "/" .. ui.scope
end
-- The group whose rows hold the part; the pinned part is in none.
local function GroupOf(ui, part)
    if not part or (part.key == ui.mod.spec.global and not ui.mod.adapter.NoPinGlobal) then return end
    local group = ui.mod.adapter.PartGroup
    return group and group(part, ui.scope)
end
local function OpenGroups(ui)
    local mod = ui.mod
    local byScope = mod.openGroups
    if not byScope then byScope = {} mod.openGroups = byScope end
    local open = byScope[ui.scope]
    if not open then
        open = {}
        byScope[ui.scope] = open
        local saved, key = RememberedGroup(ui)
        if saved[key] then
            opened = opened + 1
            open[saved[key]] = opened
        end
        -- Entering never hides the row of the part the inspector shows: its group, open when the editor was left (List.Enter),
        -- stays open as after a pick. Entering opens no group by itself, so the first open builds no rows for it.
        local left = mod.leftGroups and mod.leftGroups[ui.scope]
        if left then
            mod.leftGroups[ui.scope] = nil
            local group = GroupOf(ui, ui.partByKey[ui.inspectedKey])
            if group and left[group] and not open[group] then open[group] = 0 end
        end
    end
    return open
end
local function SetGroupOpen(ui, heading, on, byHand)
    local open = OpenGroups(ui)
    if on and not byHand and open[heading] then return end
    if byHand and on then opened = opened + 1 end
    open[heading] = on and (byHand and opened or 0) or nil
    ui.mod.foldRevision = (ui.mod.foldRevision or 0) + 1
    if not byHand then return end
    -- The menu state keeps one group per scope: the one the player opened last that is still open.
    local last
    for name, order in pairs(open) do
        if order > 0 and (not last or order > open[last]) then last = name end
    end
    local saved, key = RememberedGroup(ui)
    saved[key] = last
end
local function PartState(ui, part)
    local adapter = ui.mod.adapter
    local on = adapter.Presence and adapter.Presence(part, ui.scope)
    local known, enabled = on ~= nil and 1 or 0, on and 1 or 0
    local children, switchState = {}, {}
    if part.presence then switchState[part.presence] = on end
    for _, switch in ipairs(part.switches or {}) do
        if not adapter.IsAvailable or adapter.IsAvailable(switch, ui.scope) then
            local shown = adapter.Presence(part, ui.scope, switch)
            if shown ~= nil then
                known = known + 1
                if shown then enabled = enabled + 1 end
            end
            switchState[switch] = shown == true
            if not ui.onOnly or shown then
                children[#children + 1] = { part = part, setting = switch, switch = switch }
            end
        end
    end
    local main = not ui.onOnly or part.alwaysOn or part.key == ui.mod.spec.global
        or on == true or on == nil and (known == 0 or enabled > 0)
    return { main = main, known = known, enabled = enabled, children = children, switchState = switchState }
end
local function CanInspect(state, setting)
    return (state.main or #state.children > 0) and not (setting and state.switchState[setting] == false)
end
function List.AllowsPart(ui, part, setting)
    if part.sidebarParent then part, setting = ui.partByKey[part.sidebarParent], nil end
    return not ui.onOnly or part.utility or CanInspect(PartState(ui, part), setting)
end
local function GroupParts(ui, hits, states)
    local adapter = ui.mod.adapter
    if not adapter.PartGroup then return hits end
    local output, groups, order = {}, {}, {}
    local function Group(key)
        if not groups[key] then
            local bucket = { heading = key, enabled = 0, known = 0 }
            groups[key], order[#order + 1] = bucket, bucket
        end
        return groups[key]
    end
    if adapter.GroupOrder then
        local keys = type(adapter.GroupOrder) == "function" and adapter.GroupOrder(ui.scope) or adapter.GroupOrder
        for _, key in ipairs(keys) do Group(key) end
    end
    for _, hit in ipairs(hits) do
        if hit.part.key == ui.mod.spec.global and not ui.mod.adapter.NoPinGlobal then output[1] = hit
        else
            local key = adapter.PartGroup(hit.part, ui.scope)
            local group = Group(key or "")
            group[#group + 1] = hit
            local state = states[hit.part]
            group.known = group.known + state.known
            group.enabled = group.enabled + state.enabled
            group.hasRows = group.hasRows or CanInspect(state)
        end
    end
    local open, fold = OpenGroups(ui), ui.listFold
    -- A group of one part is that part's plain row, with no header or fold. Those rows come first, right under
    -- the pinned part, so they never read as members of the group above them.
    local plain, grouped = {}, {}
    local keepOrder = adapter.KeepGroupOrder == true
    for _, group in ipairs(order) do
        if group.hasRows then
            local single = not keepOrder and #group == 1 and group.heading ~= ""
            group.folded = not single and group.heading ~= "" and not open[group.heading]
            local target = single and plain or grouped
            if group.heading ~= "" and not single then target[#target + 1] = group end
            -- A group that is closing keeps its rows until the fold has shut.
            if not group.folded or fold and fold.heading == group.heading then
                -- Only the rows that are listed are ranked and put in order: most groups are closed.
                if adapter.PartRank and #group > 1 then
                    for _, hit in ipairs(group) do hit.rank = adapter.PartRank(hit.part, ui.scope) or 99 end
                    table.sort(group, PartOrder)
                end
                for _, hit in ipairs(group) do
                    local state = states[hit.part]
                    if state.main then target[#target + 1] = hit end
                    for _, child in ipairs(state.children) do target[#target + 1] = child end
                end
            end
        end
    end
    for _, list in ipairs({ plain, grouped }) do
        for _, entry in ipairs(list) do output[#output + 1] = entry end
    end
    return output
end
-- Scores from LITERAL up are label matches (a part-and-label context match caps there); a synonym or typo scores far below.
local LITERAL, SYNONYM_CAP = 4500, 3
-- A search lists its hits under the part that holds them: a heading names the part, its literal matches come first (the hits
-- arrive best first) and its synonym-only matches stop at SYNONYM_CAP. A part that matched alone stays a plain row.
-- Returns the hits in list order (the arrow keys walk these, so a heading is never picked) and the list entries.
local function GroupHits(ui, hits)
    local groups, byPart = {}, {}
    for _, hit in ipairs(hits) do
        local group = byPart[hit.part]
        if not group then
            group = { part = hit.part, synonyms = 0 }
            byPart[hit.part], groups[#groups + 1] = group, group
        end
        if not hit.setting then table.insert(group, 1, hit)
        elseif hit.score >= LITERAL then group[#group + 1] = hit
        elseif group.synonyms < SYNONYM_CAP then
            group.synonyms = group.synonyms + 1
            group[#group + 1] = hit
        end
    end
    -- Every hit was handed to a group above, so `hits` itself takes the list order.
    local entries, count = {}, 0
    for _, group in ipairs(groups) do
        if group[1].setting or group[2] then
            entries[#entries + 1] = { heading = PartLabel(ui, group.part), partKey = group.part.key }
        end
        for _, hit in ipairs(group) do
            entries[#entries + 1] = hit
            count = count + 1
            hits[count] = hit
            hit.row = #entries
        end
    end
    for i = #hits, count + 1, -1 do hits[i] = nil end
    return hits, entries
end
local function Search(ui)
    local query, hits, states = ui.query or "", {}, {}
    local adapter = ui.mod.adapter
    -- With no query the homes list has its own entries and switches. No part filter or groups are displayed.
    if ui.homes and query == "" and not ui.onOnly then
        ui.matches, ui.listEntries, ui.matchesDirty = hits, M.UnitEditorHomes.ListEntries(ui), false
        ui.partStates, ui.foldRevision = states, ui.mod.foldRevision
        return states
    end
    local clauses, fuzzy, requested
    if query ~= "" then
        query, clauses, requested = M.Search.Text.ScopedQuery(query, ui.homes and ui.scope)
        fuzzy = {}
    end
    for _, part in ipairs(ui.parts) do
        if not part.utility and (query ~= "" or not part.sidebarParent) then
            local state = PartState(ui, part)
            states[part] = state
            -- An empty query lists every part: it reads no label and matches nothing.
            local partLabel, partScore = nil, 0
            if query ~= "" then
                partLabel = PartLabel(ui, part)
                partScore = Match(ui, partLabel, query, clauses, fuzzy)
                if not partScore and part.searchAlias then partScore = Match(ui, part.searchAlias, query, clauses, fuzzy) end
            end
            if partScore and (state.main or query == "" and adapter.PartGroup) then
                AddHit(hits, part, nil, partScore)
            end
            if query ~= "" and CanInspect(state) then
                -- A unit part that was never read keeps its rows in part.pending: a search places no part (UnitEditorSections).
                local presence = part.presence
                for _, setting in ipairs(part.pending or part.settings or {}) do
                    local available = not adapter.IsAvailable or adapter.IsAvailable(setting, ui.scope)
                    if available and (not ui.onOnly or CanInspect(state, setting)) then
                        local switch = setting ~= presence and state.switchState[setting] ~= nil and setting
                        local score = requested and setting.savedKey == requested and 12000
                            or Match(ui, switch and setting.switchLabel or setting.label or setting.key,
                                query, clauses, fuzzy, not (switch and setting.switchLabel) and setting.localizedLabel)
                        if setting.searchAlias then
                            local alias = Match(ui, setting.searchAlias, query, clauses, fuzzy)
                            if alias and (not score or alias > score) then score = alias end
                        end
                        if not score and not partScore and #clauses > 1 then
                            local context = Tr(partLabel) .. " " .. (switch and Tr(setting.switchLabel) or SettingLabel(setting))
                            local match = Match(ui, context, query, clauses, fuzzy, true)
                            if match then score = math.min(match, LITERAL) end
                        end
                        if score then AddHit(hits, part, setting, score, switch) end
                    end
                end
            end
        end
    end
    local entries
    local homes = ui.homes and M.UnitEditorHomes
    if ui.query and ui.query ~= "" then
        table.sort(hits, BestMatch)
        hits, entries = (homes and homes.GroupHits or GroupHits)(ui, hits, query)
        ui.cursor = math.min(ui.cursor or 1, math.max(1, #hits))
    elseif homes then entries = homes.ListEntries(ui)
    else entries = GroupParts(ui, hits, states) end
    ui.matches, ui.listEntries, ui.matchesDirty = hits, entries, false
    ui.partStates, ui.foldRevision = states, ui.mod.foldRevision
    return states
end

local function OpenHit(row)
    local hit, ui = row.hit, row.ui
    if not hit or hit.heading then return end
    W.PlayMenuClickSound()
    local part = hit.part
    if hit.foldKey then return List.ToggleFold(ui, row)
    elseif hit.home and not hit.setting then
        M.NavigateMenu(M.UnitEditorHomes.Open, ui, hit.home.key, hit.matched)
        part = ui.partByKey[ui.inspectedKey]
    elseif hit.setting then
        M.NavigateMenu(ui.Reveal, ui, ui.scope, part.key, hit.setting)
        if ui.homes then M.EditorPilot.Flash(ui.unitEditorWidgets and ui.unitEditorWidgets[hit.setting.key]) end
    else M.NavigateMenu(ui.SelectPart, ui, part.key) end
    if not hit.setting and ui.query and ui.query ~= "" and row.hit == hit then M.EditorPilot.Flash(row) end
    if part and ui.inspectedKey == part.key then M.EditorPreview.PreferPart(ui, part) end
end
-- A list switch or the actions note's "Turn on" writes the part's switch; the part's rows repaint in `mode`.
local function SetPart(ui, part, switch, on, mode)
    ui.mod.adapter.SetPresence(part, ui.scope, on, switch)
    ui.matchesDirty = ui.onOnly or ui.mod.adapter.PartGroup ~= nil
    if (part.unitSection or part.sharedSection) and List.AllowsPart(ui, part) then
        ui.controlRevision = (ui.controlRevision or 0) + 1
        ui.refreshEditorControls = true
        -- A switch is no pick: a home keeps its sections as they are (UnitEditorHomes.Place).
        ui.switchSelect = true
        ui:SelectPart(part.key, true, nil, mode)
        ui.switchSelect = nil
        if on and not switch then M.EditorPreview.AfterEnable(ui, part) end
    else
        -- The switch row is the one that changed: the list is not current any more.
        ui.controlRevision = (ui.controlRevision or 0) + 1
        ui.refreshEditorControls = true
        ui.listRevision = nil
        ui:Paint()
    end
end
local function ToggleHit(button)
    local row = button:GetParent()
    local ui = row.ui
    if M.IsConfigCombatLocked() or not row.hit or (row.hit.setting and not row.hit.switch) or not button:IsVisible() then return end
    if row.entry and row.entry.summaryAccess then
        if button:IsEnabled() then
            W.PlayMenuClickSound()
            M.UnitEditorHomes.ToggleSummary(ui, row.entry)
        end
        return
    end
    local part, switch = row.hit.part, row.hit.switch
    local on = ui.mod.adapter.Presence(part, ui.scope, switch)
    if on == nil then return end
    W.PlayMenuClickSound()
    SetPart(ui, part, switch, not on, "basics")
end
-- Is the editor's frame (or group) switched off, and the scope that switch lives in. The whole-frame part holds the switch; the answer
-- is read once per editor refresh, as the parts' own off state is (Rows.PartOff).
local function FrameOff(ui)
    local revision = ui.controlRevision or 0
    if ui.frameOffRevision ~= revision or ui.frameOffFor ~= ui.scope then
        local whole = ui.partByKey[ui.mod.spec.global]
        local scope = whole and whole.presence and M.EditorSpecs.ScopeOf(ui, whole.presence)
        ui.frameOffRevision, ui.frameOffFor, ui.frameOffScope, ui.frameWhole = revision, ui.scope, scope, whole
        ui.frameOffNow = scope and not M.EditorSpecs.FrameOn(scope, ui) or false
    end
    return ui.frameOffNow, ui.frameOffScope
end
local LIST_SWITCH_BG_ON = { 0.020, 0.090, 0.135, 0.96 }
local LIST_SWITCH_BG_OFF = { 0.085, 0.105, 0.145, 0.96 }
local LIST_SWITCH_EDGE_ON = { 0.160, 0.560, 0.760, 0.86 }
local LIST_SWITCH_EDGE_OFF = { 0.250, 0.310, 0.420, 0.90 }
local LIST_SWITCH_KNOB_ON = { 0.380, 0.760, 0.900, 1.00 }
local LIST_SWITCH_KNOB_OFF = { 0.720, 0.780, 0.900, 1.00 }
local LIST_ACCENT_BG, LIST_ACCENT_EDGE, LIST_ACCENT_KNOB = { 0, 0, 0, 0.96 }, { 0, 0, 0, 0.86 }, { 0, 0, 0, 1.00 }
local LIST_SKIN_BG_OFF, LIST_SKIN_EDGE_OFF = { 0, 0, 0, 0.96 }, { 0, 0, 0, 0.90 }
local function PrepareListSwitchTexture(tex, path)
    if not path then return false end
    tex:SetTexture(path)
    if tex.SetTexCoord then tex:SetTexCoord(0, 1, 0, 1) end
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    return true
end
local function ListSwitchColors(on, enabled)
    if not enabled then
        return T.colors.disabledSurface or LIST_SWITCH_BG_OFF, T.colors.disabledEdge or LIST_SWITCH_EDGE_OFF,
            T.colors.disabled or LIST_SWITCH_KNOB_OFF
    end
    if MSUF.MenuSkin and MSUF.MenuSkin.IsActive() then
        if on then
            return T.colors.checkActive or LIST_SWITCH_BG_ON,
                T.colors.checkActiveEdge or LIST_SWITCH_EDGE_ON,
                T.colors.title or LIST_SWITCH_KNOB_ON
        end
        local bg = T.colors.checkInactive or LIST_SWITCH_BG_OFF
        local br = T.colors.checkInactiveEdge or LIST_SWITCH_EDGE_OFF
        LIST_SKIN_BG_OFF[1], LIST_SKIN_BG_OFF[2], LIST_SKIN_BG_OFF[3], LIST_SKIN_BG_OFF[4] =
            math.min(bg[1] or 0, 0.055), math.min(bg[2] or 0, 0.062), math.min(bg[3] or 0, 0.075), math.max(bg[4] or 1, 0.95)
        LIST_SKIN_EDGE_OFF[1], LIST_SKIN_EDGE_OFF[2], LIST_SKIN_EDGE_OFF[3], LIST_SKIN_EDGE_OFF[4] =
            math.max(br[1] or 0, 0.24), math.max(br[2] or 0, 0.26), math.max(br[3] or 0, 0.30), math.max(br[4] or 1, 0.82)
        return LIST_SKIN_BG_OFF, LIST_SKIN_EDGE_OFF, T.colors.dim or T.colors.muted or LIST_SWITCH_KNOB_OFF
    end
    if not on then return LIST_SWITCH_BG_OFF, LIST_SWITCH_EDGE_OFF, LIST_SWITCH_KNOB_OFF end
    if T.MenuAccentActive and T.MenuAccentActive() then
        local a = T.colors.accent or LIST_SWITCH_EDGE_ON
        LIST_ACCENT_BG[1], LIST_ACCENT_BG[2], LIST_ACCENT_BG[3] = a[1] * 0.16, a[2] * 0.16, a[3] * 0.16
        LIST_ACCENT_EDGE[1], LIST_ACCENT_EDGE[2], LIST_ACCENT_EDGE[3] = a[1] * 0.78, a[2] * 0.78, a[3] * 0.78
        LIST_ACCENT_KNOB[1] = math.min(a[1] + (1 - a[1]) * 0.35, 1)
        LIST_ACCENT_KNOB[2] = math.min(a[2] + (1 - a[2]) * 0.35, 1)
        LIST_ACCENT_KNOB[3] = math.min(a[3] + (1 - a[3]) * 0.35, 1)
        return LIST_ACCENT_BG, LIST_ACCENT_EDGE, LIST_ACCENT_KNOB
    end
    return LIST_SWITCH_BG_ON, LIST_SWITCH_EDGE_ON, LIST_SWITCH_KNOB_ON
end
local function PaintListSwitch(check, on, enabled, force)
    on, enabled = on == true, enabled ~= false
    if not force and check.on == on and check.paintedEnabled == enabled then return end
    check.on, check.paintedEnabled = on, enabled
    local bg, br, kb = ListSwitchColors(on, enabled)
    local mul = enabled and check.hovered and 1.10 or 1
    local alpha = enabled and 1 or 0.58
    if check.hasPill then
        check.edge:SetVertexColor(math.min(br[1] * mul, 1), math.min(br[2] * mul, 1), math.min(br[3] * mul, 1), (br[4] or 1) * alpha)
        check.track:SetVertexColor(math.min(bg[1] * mul, 1), math.min(bg[2] * mul, 1), math.min(bg[3] * mul, 1), (bg[4] or 1) * alpha)
    else
        check.edge:SetColorTexture(br[1], br[2], br[3], (br[4] or 1) * alpha)
        check.track:SetColorTexture(bg[1], bg[2], bg[3], (bg[4] or 1) * alpha)
    end
    check.knob:ClearAllPoints()
    check.knob:SetPoint(on and "RIGHT" or "LEFT", check, on and "RIGHT" or "LEFT", on and -2 or 2, 0)
    if check.hasKnob then
        check.knob:SetVertexColor(kb[1], kb[2], kb[3], (kb[4] or 1) * alpha)
    else
        check.knob:SetColorTexture(kb[1], kb[2], kb[3], (kb[4] or 1) * alpha)
    end
end
local function OnListSwitchEnter(self)
    self.hovered = true
    PaintListSwitch(self, self.on, self.paintedEnabled, true)
    local row = self:GetParent()
    local hit = row.hit
    local tip = self._msuf2HeadingTip
    if tip or hit and hit.allTextWidth then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(row._msuf2Label:GetText(), 1, 1, 1)
        if tip then GameTooltip:AddLine(Tr(tip), 0.8, 0.86, 1, true) end
        if hit.allTextWidth then
            GameTooltip:AddLine(M.Tr("This switch affects all three positions. To change one, click its text in the preview."), 0.8, 0.86, 1, true)
        end
        GameTooltip:Show()
    end
end
local function OnListSwitchLeave(self)
    if not self.hovered then return end
    if GameTooltip.IsOwned and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    self.hovered = nil
    PaintListSwitch(self, self.on, self.paintedEnabled, true)
end
local function ListSwitch(row, click)
    local media = T.media
    local trackTex = media and (media.switchTrack or media.superellipse) or nil
    local knobTex = media and (media.switchKnob or media.sliderThumb or media.superellipse) or nil
    local switch = Pixel(CreateFrame("CheckButton", nil, row))
    switch:SetSize(30, 16)
    switch:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    switch.edge = switch:CreateTexture(nil, "BACKGROUND", nil, 0)
    switch.edge:SetAllPoints(switch)
    switch.track = switch:CreateTexture(nil, "BACKGROUND", nil, 1)
    switch.track:SetPoint("TOPLEFT", switch, "TOPLEFT", 1, -1)
    switch.track:SetPoint("BOTTOMRIGHT", switch, "BOTTOMRIGHT", -1, 1)
    switch.knob = switch:CreateTexture(nil, "ARTWORK", nil, 1)
    switch.knob:SetSize(12, 12)
    switch.hasPill = PrepareListSwitchTexture(switch.edge, trackTex) and PrepareListSwitchTexture(switch.track, trackTex)
    switch.hasKnob = PrepareListSwitchTexture(switch.knob, knobTex)
    switch:SetScript("OnMouseDown", T.CommitFocusedInput)
    switch:SetScript("OnClick", click or ToggleHit)
    switch:SetScript("OnEnter", OnListSwitchEnter)
    switch:SetScript("OnLeave", OnListSwitchLeave)
    switch:SetScript("OnHide", OnListSwitchLeave)
    row.presence = switch
    return switch
end
Panels.ListSwitch, Panels.PaintListSwitch = ListSwitch, PaintListSwitch
-- Leave the full label clickable and keep the owning button's input, tooltip and history handlers.
function Panels.SwitchButton(button)
    local check = ListSwitch(button)
    check:EnableMouse(false)
    check:SetScript("OnClick", nil)
    local label = button._msuf2Label
    label:ClearAllPoints()
    label:SetPoint("LEFT", button, "LEFT", 8, 0)
    label:SetPoint("RIGHT", check, "LEFT", -6, 0)
    label:SetJustifyH("LEFT")
    return check
end
-- The parts list starts spacing.sm under its head: the filters (spacing.xs from the panel's top), spacing.xs, the search field (22).
local LIST_ROW, FRAME_ROW, LIST_SEARCH = 24, 33, 2 * Space.xs + Heights.tab
local LIST_TOP = LIST_SEARCH + 22 + Space.sm
-- A heading keeps air above it. The rows of the parts list touch, so its headings stand LIST_HEAD_AIR under the row above and
-- on the row below. In the inspector a row's content stands Row.pad inside its frame and the frames Row.gap apart: with
-- HEAD_AIR above and HEAD_BELOW under a heading, it is spacing.md from the content above and spacing.xs from the content below.
local LIST_HEAD_AIR, HEAD_AIR, HEAD_BELOW = Space.sm, Space.md - Row.pad - Row.gap, Space.xs - Row.pad
-- What the layout and paint loops read for every entry, taken from the tokens once. Inspector: a row's x, pad, gap and heights,
-- and a heading's slot (its frame, HEAD_AIR above, HEAD_BELOW under). Parts list: both side insets, a setting row's indent, the
-- grid a wrapped label's row grows on, and the air of a label (spacing.xs over and under it).
local ROW_INSET, ROW_PAD, ROW_GAP, ROW_SINGLE, ROW_TITLED = Row.inset, Row.pad, Row.gap, Row.single, Row.titled
local HEAD_SLOT, HOME_HEAD_SLOT = LIST_ROW + HEAD_AIR + HEAD_BELOW, 48
local LIST_SIDES, LIST_INDENT, GRID, LABEL_AIR = Space.xs + Space.md, Row.indent, Space.xs, 2 * Space.xs
-- Label width in a list `width` wide: a part or switch row keeps the switch column free, a plain search hit uses it.
local function LabelRoom(hit, width)
    return width - (hit.setting and LIST_INDENT or 0) - ((hit.switch or not hit.setting) and 44 or 14) - (hit.allTextWidth or 0)
end
local function HitLabel(ui, hit)
    if hit.home and not hit.setting then return Tr(hit.home.label) end
    return hit.switch and hit.switch.switchLabel and Tr(hit.switch.switchLabel)
        or hit.setting and SettingLabel(hit.setting) or Tr(PartLabel(ui, hit.part))
end
-- An unseen twin of the row or heading text measures a label at the list's width. It is a real, shown text, so it stays
-- transparent AND far off the panel: at the panel's corner (where it sat) it drew over "Parts" as soon as its alpha was lost.
local MEASURE_X = -20000
local function Measurer(panel, template, role)
    local text = T.Font(panel, template, "", T.colors.text, role)
    text:SetPoint("TOPLEFT", panel, "TOPLEFT", MEASURE_X, 0)
    text:SetAlpha(0)
    text:SetJustifyH("LEFT")
    return text
end
-- An entry is as tall as its label needs at this width: a long name wraps instead of ending in "...".
local function EntryHeight(ui, hit, width, frameRoom)
    if hit.home and not hit.compact then return M.UnitEditorHomes.RowHeight(ui, hit, width) end
    local measure, text, room = ui.rowMeasure, nil, nil
    if hit.compact then
        room, hit.labelRoom = frameRoom, frameRoom
        if room <= 40 then return FRAME_ROW end
        if not ui.homeMeasure then ui.homeMeasure = Measurer(ui.elementPanel, "GameFontNormal", "editorLabel") end
        measure, text = ui.homeMeasure, hit.text or HitLabel(ui, hit)
        hit.text = text
    elseif hit.heading then measure, text, room = ui.headingMeasure, Tr(hit.heading), width - 34
    else
        -- A text switch controls all three slots. Reserve its caption before measuring line wraps.
        local key = not hit.setting and not hit.switch and ui.scope ~= "all frames" and hit.part.key
        local all = key == "HP Text" or key == "Health text" or key == "Power Text" or key == "Power text"
        local caption = all and ui.allFilter._msuf2Label
        local size = caption and (caption.GetUnboundedStringWidth and caption:GetUnboundedStringWidth() or caption:GetStringWidth())
        hit.allTextWidth = all and math.max(38, math.ceil(size or 0) + 8) or nil
        text, room = HitLabel(ui, hit), LabelRoom(hit, width - ui.nameIndent)
        hit.text = text
    end
    -- No room to wrap in. A list that is not sized yet leaves a part row exactly 40 (its panel's creation width, less the list's
    -- insets and the switch column): it measures nothing either.
    if room <= 40 then
        if not hit.allTextWidth or room + hit.allTextWidth <= 40 then return LIST_ROW end
        room = 40 -- Match the minimum used by PaintListRow for a long localized caption.
    end
    local heights = measure.heights
    if not heights or heights.font ~= measure._msuf2AppliedFontKey then
        heights = { font = measure._msuf2AppliedFontKey }
        measure.heights = heights
    end
    local known = heights[room]
    if not known then
        known = {}
        heights[room] = known
    end
    local height = known[text]
    if not height then
        measure:SetWidth(room)
        T.SetTranslatedText(measure, text)
        local lines = measure:GetStringHeight()
        if lines <= 0 then
            -- A font that is not ready measures 0: one line now, measured again on the next layout.
            ui.listY.entries = nil
            return hit.compact and FRAME_ROW or LIST_ROW
        end
        -- The lines with spacing.xs over and under them: one row if they fit it, else the next step of the 4 grid (36 for two lines).
        local tall = lines + LABEL_AIR
        height = tall <= LIST_ROW and LIST_ROW or GRID * math.ceil(tall / GRID)
        known[text] = height
    end
    return hit.compact and math.max(FRAME_ROW, height) or height
end
-- A part row's hover shows its part in the preview through the adapter's optional Hover (none: no hover). Leaving
-- clears the part it showed, even when the pooled row holds another part by then.
local function HoverRow(row)
    local ui, hit = row.ui, row.hit
    local hover = hit and hit.part and not hit.heading and not hit.foldKey and ui.mod.adapter.Hover
    if not hover then return end
    -- From the inspector the preview highlight is hidden; the list is not the inspector.
    if ui._msuf2OnPartSelected then ui._msuf2OnPartSelected() end
    row._msuf2HoverPart = hit.part
    hover(ui, hit.part, true)
end
local function LeaveRow(row)
    local part = row._msuf2HoverPart
    if not part then return end
    row._msuf2HoverPart = nil
    row.ui.mod.adapter.Hover(row.ui, part, false)
end
local function MakeRow(ui, parent)
    local row = Pixel(CreateFrame("Button", nil, parent))
    row:SetHeight(LIST_ROW)
    row.ui = ui
    row._msuf2Label = Title(row, "", ui.homes and "editorLabel")
    -- PaintListRow sets the width: a long label wraps inside the row, whose height came from the same width.
    row._msuf2Label:SetPoint("LEFT", row, "LEFT", 8, 0)
    row._msuf2Label:SetWordWrap(true)
    row:SetScript("OnMouseDown", T.CommitFocusedInput)
    row:SetScript("OnClick", OpenHit)
    row:HookScript("OnEnter", HoverRow)
    row:HookScript("OnLeave", LeaveRow)
    row.selected = row:CreateTexture(nil, "BACKGROUND")
    row.selected:SetAllPoints(row)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(row)
    hover:SetColorTexture(1, 1, 1, 0.06)
    return row
end
local function ReleasePresence(row)
    local check = row and row.presence
    if not check or not check._msuf2ControlSchema then return end
    local widgets = row.ui.unitEditorWidgets
    local setting = row.hit and row.hit.part and row.hit.part.presence
    if widgets and setting then
        if widgets[setting.key] == check then widgets[setting.key] = nil end
        if widgets[setting.control] == check then widgets[setting.control] = nil end
        for _, alias in ipairs(setting.aliases or {}) do if widgets[alias] == check then widgets[alias] = nil end end
    end
    check._msuf2ControlSchema, check._msuf2CommandAction = nil, nil
end
-- A pooled row flips between the two colours as parts come and go, so this skips the page registration T.StyleFontString
-- repeats; the skin still repaints the label with the colour it was last given. A tone names a theme colour (the warning note).
function Panels.TintLabel(label, off, tone)
    local roles = T.fontRoleColors
    local c = tone and T.colors[tone] or off and T.colors.muted or roles and roles[label._msuf2FontRole] or T.colors.text
    MSUF.MenuSkin.TrackText(label, c)
    label:SetTextColor(c[1], c[2], c[3], c[4] or 1)
end
local function PaintSelection(row, value, done)
    local fill, edge = row.selected, row.selectedEdge
    if done then
        if row._msuf2HighlightMotion then fill:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0) end
        fill:SetShown(value == 1)
        if edge then edge:SetAlpha(1) edge:SetShown(value == 1) end
    else
        fill:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", math.max(0.01, row:GetWidth() * value), 0)
        fill:Show()
        edge:SetAlpha(value)
        edge:Show()
    end
end
List.selectionFrom, List.selectionTo = { 0, 0, 0, 0.36 }, { 0, 0, 0, 0.12 }
local function SetActive(row, active, recycled)
    local before = row.active
    if before == active and (not recycled or not row._msuf2HighlightMotion or row._msuf2HighlightMotion.idle) then return end
    row.active = active
    -- Keep the accent textures between picks. Recolour them only when the skin changes.
    local c, edge = T.editorAccent or T.colors.accent, row.selectedEdge
    if active and not edge then
        edge = row:CreateTexture(nil, "ARTWORK")
        edge:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        edge:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        edge:SetWidth(3)
        row.selectedEdge = edge
    end
    if active and (row.red ~= c[1] or row.green ~= c[2] or row.blue ~= c[3]) then
        row.red, row.green, row.blue = c[1], c[2], c[3]
        -- Keep the solid selection edge, with less tint behind the switches at the far end of the row.
        local selectionFrom, selectionTo = List.selectionFrom, List.selectionTo
        selectionFrom[1], selectionFrom[2], selectionFrom[3] = c[1], c[2], c[3]
        selectionTo[1], selectionTo[2], selectionTo[3] = c[1], c[2], c[3]
        T.ApplyTextureGradient(row.selected, "HORIZONTAL", selectionFrom, selectionTo, false)
        edge:SetColorTexture(c[1], c[2], c[3], 1)
    end
    W.HighlightMotion(row, before, active, PaintSelection, recycled)
end
-- A button repaints its whole surface on every SetActive, so an unchanged state skips the call.
local Lit = T.SelectTab
local function PaintListRow(ui, row, hit, active, inPlace)
    if not inPlace and row.hit and (row.hit.part ~= hit.part or row.scope ~= ui.scope or hit.setting) then ReleasePresence(row) end
    local label = row._msuf2Label
    -- The layout measured the text of this entry; an unchanged row keeps it.
    if not inPlace and (row.hit ~= hit or row.scope ~= ui.scope) then
        T.SetTranslatedText(label, hit.text or HitLabel(ui, hit))
        ui.lockDirty = true
        local recycled = row.scope ~= ui.scope or not row.hit or row.hit.part ~= hit.part
            or row.hit.setting ~= hit.setting or row.hit.home ~= hit.home
        row.hit, row.scope = hit, ui.scope
        SetActive(row, active, recycled)
    elseif row.active ~= active then
        SetActive(row, active)
    end
    local adapter, on = ui.mod.adapter, nil
    local singleAura = hit.home and hit.home.auraTabs and not hit.home.tabs[2]
    if (hit.switch or not hit.setting) and (not hit.noSwitch or singleAura) and adapter.Presence and adapter.SetPresence then
        on = adapter.Presence(hit.part, ui.scope, hit.switch)
    end
    -- Keep off symbols and switches distinct. Only blocked options mute their labels.
    local locked = ui.frameOff and hit.part ~= ui.frameWhole and not hit.part.outsideFrame
    row.off = on == false or locked or nil
    local disabled = locked or nil
    if on ~= nil then
        local check = row.presence or ListSwitch(row)
        -- A turned-off frame locks every switch of the parts but its own, so those are not asked (LockListRows covers them).
        local enabled = false
        if not locked then enabled = (not adapter.CanToggle or adapter.CanToggle(hit.part, ui.scope, hit.switch)) and true or false end
        if not enabled then disabled = true end
        -- A new switch is enabled already; the shared gate state runs only when the answer changes.
        if (check._msuf2AppliedEnabled ~= false) ~= enabled then
            W.SetControlEnabled(check, enabled)
        end
        if hit.allTextWidth and not check.allText then
            local caption = T.Font(check, "GameFontHighlightSmall", Tr("All"), T.colors.text, "control")
            caption:SetPoint("RIGHT", check, "LEFT", -4, 0)
            check.allText = caption
        end
        if check.allText then check.allText:SetShown(hit.allTextWidth ~= nil) end
        check:SetChecked(on)
        PaintListSwitch(check, on, enabled)
        check:Show()
    elseif row.presence then row.presence:Hide() end
    if row.labelDisabled ~= disabled then
        row.labelDisabled = disabled
        Panels.TintLabel(label, disabled)
    end
    if not inPlace then
        local room = hit.labelRoom or math.max(40, LabelRoom(hit, ui.listWidth - ui.nameIndent))
        if row.labelRoom ~= room then
            label:SetWidth(room)
            row.labelRoom = room
        end
    end
    -- A row a home drew last (its grey line, its count) is cleared by the same painter.
    if ui.homes or row.homeShown then M.UnitEditorHomes.PaintListRow(ui, row, hit) end
    M.PartSymbols.PaintListRow(ui, row, hit)
    if not inPlace then row:Show() end
end
local function SetPin(ui, pin, height)
    if ui.hasPin == pin and ui.pinHeight == height then return end
    ui.hasPin, ui.pinHeight = pin, height
    local top = ui.listTop or LIST_TOP
    ui.listScroll:SetPoint("TOPLEFT", ui.elementPanel, "TOPLEFT", Space.xs, -top - (height or 0))
    if pin and not ui.pinned then
        ui.pinned = MakeRow(ui, ui.elementPanel)
        ui.pinned:SetPoint("TOPLEFT", ui.elementPanel, "TOPLEFT", Space.xs, -top)
        ui.pinned:SetPoint("TOPRIGHT", ui.elementPanel, "TOPRIGHT", -Space.md, -top)
    end
    if ui.pinned then
        if pin then ui.pinned:SetHeight(height) else ReleasePresence(ui.pinned) end
        ui.pinned:SetShown(pin)
    end
end
-- A heading of the parts list or of the inspector: its title over a rule. One that folds has a caret before the title and
-- the rule in the accent colour, so it reads as a section that opens and closes, never as a row or a plain label. A section of
-- the inspector's full list that has one row (SetFolds `section`) looks the same without the caret.
local function HeadingFrame(parent, heading, role)
    local frame = CreateFrame("Button", nil, parent)
    frame:SetScript("OnMouseDown", T.CommitFocusedInput)
    frame:SetHeight(16)
    -- One unit is under a pixel at small menu scales: the Pixel region snaps the rule to whole pixels, so none is lost.
    frame.rule = Pixel(frame:CreateTexture(nil, "BORDER"))
    frame.rule:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    frame.rule:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    frame.rule:SetHeight(1)
    frame.title = T.Font(frame, "GameFontNormalSmall", heading, T.colors.title, role or "accordion")
    frame.title:SetJustifyH("LEFT")
    local hover = frame:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(frame)
    hover:SetColorTexture(1, 1, 1, 0.06)
    frame.heading = heading
    return frame
end
local function SetFolds(frame, folds, section)
    if frame.folds == folds and frame.section == section then return end
    frame.folds, frame.section = folds, section
    if frame.sharedFold and not folds then
        if frame.direct then frame:SetHeight(section and LIST_ROW or 16) end
        frame.title:SetPoint("RIGHT", frame, "RIGHT", section and -24 or 0, 1)
    end
    if folds and not frame.arrow then
        frame.arrow = Pixel(frame:CreateTexture(nil, "OVERLAY"))
        frame.arrow:SetSize(10, 10)
        frame.arrow:SetPoint("LEFT", frame, "LEFT", 2, 1)
        frame.arrow:SetTexture(T.media.collapseArrow)
    end
    if frame.arrow then frame.arrow:SetShown(folds) end
    local marked = folds or section
    local c = marked and T.colors.accent or T.colors.borderSoft
    frame.rule:SetColorTexture(c[1], c[2], c[3], marked and 0.55 or 0.65)
    frame.title:SetPoint("LEFT", frame, "LEFT", marked and 14 or 2, 1)
end
-- Navigation links in a home use the same title, rule and vertical spacing as its settings.
function Panels.HomeLink(parent)
    local button = HeadingFrame(parent, "", "editorLabel")
    SetFolds(button, false, true)
    button:SetHeight(HOME_HEAD_SLOT - HEAD_AIR - HEAD_BELOW)
    button.title:SetPoint("RIGHT", button, "RIGHT", -4, 1)
    button.title:SetWordWrap(false)
    button._msuf2Label = button.title
    button.SetEnabled = T.ApplyButtonEnabled
    return button, HOME_HEAD_SLOT
end
-- Groups of the parts list and sections of the inspector open and close with the menu's fold motion: the accordion curve of
-- W.PlayLayoutMotion, which "Reduce menu motion" snaps. The driver comes with the first click and has no OnUpdate at rest; while
-- it runs, fold.heading names what moves and fold.at.value is how far it is open (0 to 1). What folds is laid out open, once
-- (fold.entries: the entries that layout is for): its rows show as the fold passes them, and what follows hangs under a tail whose
-- height is the open part. So a motion frame sizes the tail and shows or hides the rows at the fold's edge; it lays nothing out.
local function PlayFold(ui, slot, parent, paint, heading, opening)
    local fold = ui[slot]
    if not fold then
        fold = { driver = W.CreateLayoutMotion(parent, paint), at = { value = 0, velocity = 0, target = 0 } }
        fold.driver.ui, fold.driver.channels[1], ui[slot] = ui, fold.at, fold
    end
    -- A second click on the heading that still moves turns it around where it is.
    if fold.heading ~= heading then fold.at.value = opening and 0 or 1 end
    fold.heading, fold.at.target, fold.entries = heading, opening and 1 or 0, nil
    W.PlayLayoutMotion(fold.driver)
    if fold.heading then paint(fold.driver) end
end
-- The tail is plain geometry: it keeps its logical height (the rows under it round to pixels themselves).
local function Tail(ui, slot, child)
    local tail = ui[slot]
    if not tail then
        tail = CreateFrame("Frame", nil, child)
        ui[slot] = tail
    end
    return tail
end
-- The rows of the list's moving group: fold.first to fold.last of these entries (none when no heading of the list moves).
local function FoldRange(fold, entries)
    local n = #entries
    fold.entries, fold.first, fold.last = entries, n + 1, n
    for index = 1, n do
        local entry = entries[index]
        if (entry.heading or entry.foldKey) == fold.heading and not entry.partKey then
            fold.first, fold.last = index + 1, index
            while fold.last < n and not entries[fold.last + 1].heading do fold.last = fold.last + 1 end
            return
        end
    end
end
local function FoldStep(ui, fold)
    local offsets, rows, scroll = ui.listY, ui.listRows, ui.listScroll
    local full = offsets[fold.last + 1] - offsets[fold.first]
    local open = full * fold.at.value
    local edge = offsets[fold.first] + open + 0.01
    ui.listTail:SetHeight(math.max(0.01, open))
    -- A row of the group shows once the fold has passed it.
    for slot = fold.rowFrom, fold.rowTo do
        local row = rows[slot]
        local shown = offsets[row.index + 1] <= edge
        if row:IsShown() ~= shown then row:SetShown(shown) end
    end
    local height = math.max(1, offsets[#fold.entries + 1] - full + open)
    ui.listChild:SetHeight(height)
    local limit = math.max(0, height - scroll:GetHeight())
    if scroll:GetVerticalScroll() > limit then scroll:SetVerticalScroll(limit) end
end
-- What a list paint keeps: none (a layout) paints every entry in view. A fold's own paint and a scroll keep the last layout's entries,
-- whose rows and headings stay bound to them while they are in view, so only an entry that comes into view is painted; a fold also
-- paints the headings again (the caret of the group that moves turns).
local FOLD_PAINT, SCROLL_PAINT = 1, 2
local RenderList
-- Expanding the last visible heading must expose its choices too. Move
-- only as far as needed, once the new scroll range is known.
local function ShowGroupStart(ui, heading)
    local scroll, offsets, entries = ui.listScroll, ui.listY, ui.listEntries
    local top, height = scroll:GetVerticalScroll(), scroll:GetHeight()
    if height <= 0 or ui.query and ui.query ~= "" then return end
    for i, entry in ipairs(entries) do
        if (entry.heading or entry.foldKey) == heading then
            local y = offsets[i]
            if y < top or y >= top + height then return end
            local last = i
            while last < i + 5 and entries[last + 1] and not entries[last + 1].heading do last = last + 1 end
            local start = math.min(y, offsets[last + 1] - height)
            if start > top then
                scroll:_msuf2RefreshScrollBar()
                scroll:SetVerticalScroll(start)
                RenderList(ui, SCROLL_PAINT)
            end
            return
        end
    end
end
-- The first paint after the click lays the list out for the fold, every later one is a step of it; at rest a closed group leaves
-- the list.
local function PaintListFold(driver)
    local ui = driver.ui
    local fold = ui.listFold
    -- Every menu animation is stopped at once (T.StopAllMenuAnimations): a driver at rest has nothing to paint.
    if not fold.heading then return end
    local rest = not driver:GetScript("OnUpdate")
    local opening = rest and driver.channels[1].target == 1 and fold.heading
    if rest then
        fold.heading = nil
        if not opening then
            if ui.homes then ui.matchesDirty = true else ui.foldRevision = nil end
        end
    end
    if ui.matchesDirty or ui.foldRevision ~= ui.mod.foldRevision then
        List.Layout(ui.elementPanel)
    elseif rest or fold.entries ~= ui.listEntries then
        RenderList(ui, FOLD_PAINT)
    else
        FoldStep(ui, fold)
    end
    if opening then ShowGroupStart(ui, opening) end
end
-- A homes fold has a regular list row instead of a group heading. Both share the list driver.
function List.ToggleFold(ui, row)
    local opening = not ui.morePartsOpen
    ui.morePartsOpen = opening
    if opening then ui.matchesDirty = true end
    T.ApplyCollapseVisual(row.foldArrow, nil, opening, false)
    PlayFold(ui, "listFold", ui.listScroll, PaintListFold, row.hit.foldKey, opening)
end
local function ListHeading(ui)
    local header = HeadingFrame(ui.listChild, "")
    header:SetScript("OnClick", function(self)
        W.PlayMenuClickSound()
        -- A search heading names a part and opens it; it never folds the list's own groups.
        if self.homeKey then return M.NavigateMenu(M.UnitEditorHomes.Open, ui, self.homeKey) end
        if self.partKey then return M.NavigateMenu(ui.SelectPart, ui, self.partKey) end
        local mod, fold = ui.mod, ui.listFold
        -- The rows of a group that closes are in the list already: its entry says "closed" while the fold shuts, and the list is
        -- built once, at rest. A list that is not current, or one another group still moves in, is built now.
        local listed = not self.folded and not ui.matchesDirty and ui.foldRevision == mod.foldRevision
            and ui.listRevision == (ui.controlRevision or 0) and not (fold and fold.heading and fold.heading ~= self.heading)
        SetGroupOpen(ui, self.heading, self.folded, true)
        if listed then self.group.folded, ui.foldRevision = true, mod.foldRevision end
        PlayFold(ui, "listFold", ui.listScroll, PaintListFold, self.heading, self.folded)
    end)
    return header
end
-- held: the group of the inspected part. Entering the editor opens no group, so that part's row may not be listed: its closed
-- group then reads in the accent (ui.litHeader, the one heading that does).
local function PaintHeading(ui, header, group, held)
    local room = math.max(40, ui.listWidth - 34)
    if header.titleRoom ~= room then
        header.title:SetWidth(room)
        header.titleRoom = room
    end
    if header.heading ~= group.heading then T.SetTranslatedText(header.title, Tr(group.heading)) end
    local changed = not header.folds or header.folded ~= group.folded
    header.heading, header.folded, header.partKey, header.group = group.heading, group.folded, group.partKey, group
    header.homeKey = group.homeKey
    -- A pooled heading flips between a group that folds and a search heading that names a part (or a home).
    SetFolds(header, group.partKey == nil and group.homeKey == nil)
    local fold = ui.listFold
    if header.folds and (changed or fold and fold.heading == group.heading) then
        T.ApplyCollapseVisual(header.arrow, nil, not group.folded, not (fold and fold.heading == group.heading))
    end
    local lit = group.folded and group.heading == held or nil
    if header.lit ~= lit then
        header.lit = lit
        Panels.TintLabel(header.title, nil, lit and "accent" or "title")
    end
    if lit then ui.litHeader = header end
    header:Show()
    return header
end
local function SelectedKey(ui)
    if ui.homes then return ui.homeKey end
    local selected = ui.partByKey[ui.inspectedKey]
    return selected and (selected.sidebarParent or selected.key)
end
-- The list switches of a turned-off frame are covered, so a click on one leads to the frame's own switch (Rows.FrameCover). It runs
-- when the frame goes off or on and when a row is given another entry, so an editor whose frame stays on pays nothing per row.
local function LockListRows(ui, used)
    local off = ui.frameOff
    for i = ui.hasPin and 0 or 1, off and used or #ui.listRows do
        local row = i == 0 and ui.pinned or ui.listRows[i]
        local hit, check = row and row.hit, row and row.presence
        if hit then
            local locked = off and check and check:IsShown() and hit.part ~= ui.frameWhole or false
            if locked ~= (row.coverOn or false) then M.UnitEditorRows.FrameCover(row, check, ui, locked) end
        end
    end
    ui.frameLocked, ui.lockDirty = off, nil
end
-- The covers follow the frame when it went off or on, or when a row of a turned-off frame was given another entry.
local function Relock(ui)
    return ui.frameOff ~= (ui.frameLocked or false) or ui.lockDirty and ui.frameOff
end
-- A scroll that keeps the entries of the last paint in view (from `index` to the first one at or past `bottom`) finds every row
-- and heading as that paint left them.
local function SameView(ui, hits, index, bottom)
    if hits ~= ui.listDrawn or index ~= ui.listFrom or Relock(ui) then return false end
    local offsets = ui.listY
    while index <= #hits and offsets[index] < bottom do index = index + 1 end
    return index == ui.listTo
end
-- The row or heading that showed an entry (ui.listAt[index]) keeps it while the entry stays in view: it moves to `slot` of its
-- pool, and the frame there takes its old slot. A frame that shows another entry is free.
local function Claim(ui, hit, index, slot)
    local frame = ui.listAt[index]
    if not frame or (hit.heading and frame.group or frame.hit) ~= hit then return end
    local pool, from = hit.heading and ui.listHeaders or ui.listRows, frame.slot
    if from ~= slot then
        pool[from], pool[slot] = pool[slot], frame
        if pool[from] then pool[from].slot = from end
        frame.slot = slot
    end
    return frame
end
-- The frame in `slot` of the entry's pool, or a new one past its end.
local function Take(ui, hit, slot)
    local pool = hit.heading and ui.listHeaders or ui.listRows
    local frame = pool[slot] or (hit.heading and ListHeading(ui) or MakeRow(ui, ui.listChild))
    pool[slot], frame.slot = frame, slot
    return frame
end
-- A row is lit for the search hit under the cursor, else for the inspected part.
local function PaintEntry(ui, frame, hit, held, searched, selectedKey)
    if hit.heading then return PaintHeading(ui, frame, hit, held) end
    local key = hit.home and hit.home.key or hit.part.key
    local active = (searched and ui.matches[ui.cursor or 1] == hit) or (not searched and not hit.setting and selectedKey == key)
    PaintListRow(ui, frame, hit, active == true)
end
-- An entry's place in the list: past the rows of the group that folded last (`last`) it hangs under the tail, `under` units down.
local function PlaceEntry(ui, frame, hit, index, last, under, tail)
    local offsets = ui.listY
    -- A heading sits low in its slot, clear of the group above it.
    local air = hit.heading and LIST_HEAD_AIR or hit.captionHeight or 0
    local indent, y = hit.setting and LIST_INDENT or 0, -offsets[index] - air
    local height = offsets[index + 1] - offsets[index] - air
    if index > last then
        y = y + under
        if frame.indent ~= indent or frame.tailY ~= y then
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", tail, "BOTTOMLEFT", indent, y)
            frame:SetPoint("TOPRIGHT", tail, "BOTTOMRIGHT", 0, y)
            frame.indent, frame.tailY, frame.rowY = indent, y, nil
        end
    elseif frame.indent ~= indent or frame.rowY ~= y then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", ui.listChild, "TOPLEFT", indent, y)
        frame:SetPoint("TOPRIGHT", ui.listChild, "TOPRIGHT", 0, y)
        frame.indent, frame.rowY, frame.tailY = indent, y, nil
    end
    if frame.rowHeight ~= height then
        frame:SetHeight(height)
        frame.rowHeight = height
    end
    frame.index, ui.listAt[index] = index, frame
    if hit.part and not hit.setting then ui.visibleByKey[hit.home and hit.home.key or hit.part.key] = frame end
end
-- moved: FOLD_PAINT or SCROLL_PAINT (what a paint keeps), nil for a layout's paint.
function RenderList(ui, moved, sameLayout)
    if not ui.listScroll then return end
    local hits, offsets = ui.listEntries or {}, ui.listY
    local top = math.max(0, ui.listScroll:GetVerticalScroll())
    -- Two rows past the view, as the fixed-height list drew.
    local bottom = top + ui.listScroll:GetHeight() + 2 * LIST_ROW
    local index = ui.hasPin and 2 or 1
    while index < #hits and offsets[index + 1] <= top do index = index + 1 end
    local from, fold = index, ui.listFold
    ui.frameOff = FrameOff(ui)
    local pinned = ui.hasPin and hits[1]
    if pinned and not (moved and ui.pinned.hit == pinned and ui.pinned:IsShown()) then
        PaintListRow(ui, ui.pinned, pinned, ui.inspectedKey == pinned.part.key)
    end
    if moved == SCROLL_PAINT and not (fold and fold.heading) and SameView(ui, hits, index, bottom) then
        -- A group at rest still holds the scroll within the list's height, as every paint does last.
        if fold and fold.entries == hits then FoldStep(ui, fold) end
        return
    end
    -- An unchanged homes layout can refresh its switches in place. Nothing changed the slots, anchors or lookup map.
    if sameLayout and ui.homes and not (fold and fold.heading) and hits == ui.homeEntries and SameView(ui, hits, index, bottom) then
        ui.litKey = ui.homeKey
        for i = index, ui.listTo - 1 do
            local hit = hits[i]
            PaintListRow(ui, ui.listAt[i], hit, hit.home.key == ui.homeKey, true)
        end
        return
    end
    if ui.visibleByKey then wipe(ui.visibleByKey) else ui.visibleByKey = {} end
    local used, headers, holes, open = 0, 0, ui.listHoles, 0
    local searched = ui.query and ui.query ~= ""
    local selectedKey = SelectedKey(ui)
    ui.litKey = selectedKey
    local held = GroupOf(ui, ui.partByKey[selectedKey])
    ui.litHeader = nil
    -- The group that folded last in these entries: what follows its rows (past `last`) hangs under the tail, `under` units down the
    -- list. The tail stays where it settled until the entries change.
    local first, last, under, tail, reach = 1, #hits, 0, nil, nil
    if fold and fold.heading and fold.entries ~= hits then FoldRange(fold, hits) end
    if fold and fold.entries == hits then
        first, last, under, tail = fold.first, fold.last, offsets[fold.last + 1], Tail(ui, "listTail", ui.listChild)
        fold.rowFrom, fold.rowTo = 1, 0
        -- While the group moves, the rows it pulls into view are painted as well: `reach` is how far down they start.
        if fold.heading then reach = bottom + under - offsets[first] end
    else fold = nil end
    repeat
        while index <= #hits and offsets[index] < bottom do
            local hit, frame, slot = hits[index], nil, nil
            if hit.heading then headers, slot = headers + 1, headers + 1 else used, slot = used + 1, used + 1 end
            if not moved then
                -- A layout paints every entry in view, on the frames in list order.
                frame = Take(ui, hit, slot)
                PaintEntry(ui, frame, hit, held, searched, selectedKey)
            else
                frame = Claim(ui, hit, index, slot)
                -- A bound row that shows keeps its paint; a bound heading keeps it on a scroll (a fold turns the carets) and, if it
                -- is the lit one (only a heading is), stays lit.
                local keeps = frame and frame:IsShown() and (moved == SCROLL_PAINT or not hit.heading)
                if keeps and frame.lit then ui.litHeader = frame
                elseif frame and not keeps then PaintEntry(ui, frame, hit, held, searched, selectedKey) end
            end
            -- fold.first to fold.last are rows of the moving group.
            if fold and index >= first and index <= last then
                if fold.rowTo < fold.rowFrom then fold.rowFrom = used end
                fold.rowTo = used
            end
            if frame then PlaceEntry(ui, frame, hit, index, last, under, tail)
            else
                -- No frame showed this entry: one is free once every entry in view has taken back its own.
                holes[open + 1], holes[open + 2] = index, slot
                open = open + 2
            end
            index = index + 1
        end
        -- The view ended in the moving group or under it: its rows below the view stay unpainted, what hangs under them goes on.
        local on = reach and index >= first
        if on then index, bottom, reach = math.max(index, last + 1), reach, nil end
    until not on
    for k = 1, open, 2 do
        local at, slot = holes[k], holes[k + 1]
        local hit = hits[at]
        local frame = Take(ui, hit, slot)
        PaintEntry(ui, frame, hit, held, searched, selectedKey)
        PlaceEntry(ui, frame, hit, at, last, under, tail)
    end
    for i = headers + 1, #ui.listHeaders do ui.listHeaders[i]:Hide() end
    for i = used + 1, #ui.listRows do
        ReleasePresence(ui.listRows[i])
        ui.listRows[i]:Hide()
    end
    if Relock(ui) then LockListRows(ui, used) end
    -- Kept before the fold's step: its hold on the scroll can paint the list again, and that paint's view is the one shown.
    ui.listDrawn, ui.listFrom, ui.listTo = hits, from, index
    if fold then
        local y = -offsets[first]
        if tail.at ~= y then
            tail:ClearAllPoints()
            tail:SetPoint("TOPLEFT", ui.listChild, "TOPLEFT", 0, y)
            tail:SetPoint("TOPRIGHT", ui.listChild, "TOPRIGHT", 0, y)
            tail.at = y
        end
        FoldStep(ui, fold)
    end
end
local function RestoreInspection(ui, states)
    local part = ui.partByKey[ui.inspectedKey]
    local state = states[part]
    if part and (not ui.onOnly or not state or CanInspect(state, ui.inspectedSetting)) then return end
    if part and state and CanInspect(state) then return ui:SelectPart(part.key) end
    local fallback = ui.partByKey[ui.mod.spec.global]
    if not fallback then
        for _, candidate in ipairs(ui.parts) do
            if states[candidate] and CanInspect(states[candidate]) then
                fallback = candidate
                break
            end
        end
    end
    if fallback then return ui:SelectPart(fallback.key) end
    if part then
        ui.inspectedKey, ui.inspectedSetting, ui.revealSetting = nil, nil, nil
        Inspector.Refresh(ui)
    end
end
-- Frame titles have a taller line than the filters on a parts list.
local HOMES_TOP = 2 * Space.sm + 38
local function PlaceListSearch(ui, y)
    local search, panel = ui.search, ui.elementPanel
    ui.listTop = y + search:GetHeight() + Space.sm
    search:ClearAllPoints()
    search:SetPoint("TOPLEFT", panel, "TOPLEFT", Space.md, -y)
    search:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -Space.md, -y)
end
local function HomesLook(ui)
    local on = ui.homes ~= nil
    ui.homesLook, ui.hasPin = on, nil
    local role = on and "editorTitle" or "body"
    T.ApplyMenuFont(ui.partsTitle, nil, role)
    if ui.partTitle then T.ApplyMenuFont(ui.partTitle, nil, role) end
    PlaceListSearch(ui, on and HOMES_TOP or LIST_SEARCH)
    if not on and ui.homesHintChip then ui.homesHintChip:Hide() end
    -- A parts filter or a search from Pets must not hide the frame's homes.
    if on then
        ui.onOnly = false
        if ui.search:GetText() ~= "" then ui.search:SetText("") end
        ui.query, ui.cursor, ui.matchesDirty = "", 1, true
    end
end
-- The frame list has up to five passive captions. Keep them on the scroll child, outside the buttons'
-- hit rectangles. Scrolling and changing the selection only recycle the buttons.
local function PlaceCaption(ui, slot, caption, y, width)
    if not ui.listCaptions then ui.listCaptions = {} end
    local title = ui.listCaptions[slot]
    if not title then
        local color = T.colors.accent
        title = T.Font(ui.listChild, "GameFontNormalSmall", "", color, "control")
        title:SetJustifyH("LEFT")
        title:SetWordWrap(true)
        local rule = Pixel(ui.listChild:CreateTexture(nil, "BORDER"))
        -- A single layout unit can round away at a fractional menu scale.
        rule:SetHeight(2)
        rule:SetColorTexture(color[1], color[2], color[3], 0.22)
        title.rule = rule
        ui.listCaptions[slot] = title
    end
    if title.at ~= y then
        title:SetPoint("TOPLEFT", ui.listChild, "TOPLEFT", Space.sm, -y - Space.xs)
        title.at = y
    end
    local show = slot > (ui.captionCount or 0)
    if show then title:Show() end
    if title.caption ~= caption or title.room ~= width or title.fontKey ~= title._msuf2AppliedFontKey then
        local room = math.max(40, width - 2 * Space.sm)
        title:SetWidth(room)
        T.SetTranslatedText(title, Tr(caption))
        local line = math.ceil(title:GetStringWidth()) + Space.sm
        title.ruleWidth = room - line
        if title.ruleWidth > 0 then
            title.rule:SetPoint("LEFT", title, "LEFT", line, 0)
            title.rule:SetWidth(title.ruleWidth)
        end
        local lines = title:GetStringHeight()
        title.slotHeight = math.max(LIST_ROW, math.ceil(lines) + LABEL_AIR)
        title.caption, title.room, title.fontKey = caption, width, title._msuf2AppliedFontKey
        if lines <= 0 then ui.listY.entries, title.room = nil, nil end
        show = true
    end
    if show then title.rule:SetShown(title.ruleWidth > 0) end
    return title.slotHeight
end
function List.Layout(panel)
    local ui = panel.ui
    if ui.homesLook ~= (ui.homes ~= nil) then HomesLook(ui) end
    -- The names give up the frame's symbol column, if it has one (ui.nameIndent).
    M.PartSymbols.Indent(ui)
    -- The scroll frame is inset by spacing.xs and, for the scroll bar's lane, spacing.md.
    local width = math.floor(panel:GetWidth() + 0.5) - LIST_SIDES
    ui.listWidth = width
    if ui.matchesDirty then
        if RestoreInspection(ui, Search(ui)) then return end
    elseif ui.foldRevision ~= ui.mod.foldRevision then
        -- A fold changes the entries only: the hits and part states of the last search hold, and a search ignores the folds.
        ui.foldRevision = ui.mod.foldRevision
        if (ui.query or "") == "" and not ui.homes then ui.listEntries = GroupParts(ui, ui.matches, ui.partStates) end
    end
    local entries = ui.listEntries
    local n = #entries
    local first = entries[1]
    if ui.homes then M.UnitEditorHomes.ListChrome(ui)
    elseif ui.homesChrome then
        -- Out of the homes (Pets after Party): the list's own head, search hint and filters again.
        ui.homesChrome = nil
        T.SetTranslatedText(ui.partsTitle, Tr("Parts"))
        T.SetTranslatedText(ui.searchHint, Tr("Search this page"))
        ui.allFilter:Show()
        ui.onFilter:Show()
    end
    local pin = (not ui.query or ui.query == "") and not ui.homes and not ui.mod.adapter.NoPinGlobal and first and first.part
        and first.part.key == ui.mod.spec.global or false
    local offsets = ui.listY
    local rowFont, headFont = ui.rowMeasure._msuf2AppliedFontKey, ui.headingMeasure._msuf2AppliedFontKey
    -- The offsets hold while the entries, the width and the fonts stay: an unchanged layout measures nothing.
    local same = offsets.entries == entries and offsets.width == width and offsets.rowFont == rowFont and offsets.headFont == headFont
        and (not ui.homeMeasure or offsets.homeFont == ui.homeMeasure._msuf2AppliedFontKey)
    if not same then
        offsets.entries, offsets.width, offsets.rowFont, offsets.headFont = entries, width, rowFont, headFont
        offsets.pin = pin and EntryHeight(ui, first, width) or nil
        -- Every compact frame row reserves the same symbol and switch columns.
        local frameRoom = first and first.compact and math.max(40, LabelRoom(first, width - ui.nameIndent))
        local y, captions = 0, 0
        for index = pin and 2 or 1, n do
            local entry = entries[index]
            offsets[index] = y
            if entry.caption then
                captions = captions + 1
                entry.captionHeight = PlaceCaption(ui, captions, entry.caption, y, width)
                y = y + entry.captionHeight
            end
            y = y + EntryHeight(ui, entry, width, frameRoom)
            if entry.heading then y = y + LIST_HEAD_AIR end
        end
        if ui.listCaptions then
            for i = captions + 1, ui.captionCount or 0 do
                ui.listCaptions[i]:Hide()
                ui.listCaptions[i].rule:Hide()
            end
            ui.captionCount = captions
        end
        offsets.homeFont = ui.homeMeasure and ui.homeMeasure._msuf2AppliedFontKey
        offsets[n + 1] = y
        ui.listChild:SetHeight(math.max(1, y))
    end
    SetPin(ui, pin, offsets.pin)
    ui.empty:SetShown(n == 0)
    ui.searchEverywhere:SetShown(n == 0 and ui.query ~= "" and M.nav and M.nav.searchBox ~= nil)
    local keys, bottom = ui.searchKeys, 6
    if keys:IsShown() then
        keys:SetWidth(math.max(40, width + 2))
        bottom = math.ceil(keys:GetStringHeight()) + 10
    end
    if ui.listBottom ~= bottom then
        ui.listScroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -Space.md, bottom)
        ui.listBottom = bottom
    end
    local limit = math.max(0, ui.listChild:GetHeight() - ui.listScroll:GetHeight())
    if ui.listScroll:GetVerticalScroll() > limit then ui.listScroll:SetVerticalScroll(limit) end
    Lit(ui.allFilter, not ui.onOnly)
    Lit(ui.onFilter, ui.onOnly)
    RenderList(ui, nil, same)
    ui.listRevision, offsets.height = ui.controlRevision or 0, ui.listScroll:GetHeight()
end
-- A repaint or a part pick moves the highlight only. The last layout painted every label and switch for this width, height
-- and font, and no write, refresh, filter or search has changed them since; false leaves the full layout to the caller.
function List.Select(ui)
    local offsets = ui.listY
    if ui.matchesDirty or ui.foldRevision ~= ui.mod.foldRevision or ui.listRevision ~= (ui.controlRevision or 0) or ui.query and ui.query ~= ""
        or offsets.entries ~= ui.listEntries or offsets.height ~= ui.listScroll:GetHeight()
        or offsets.width ~= math.floor(ui.elementPanel:GetWidth() + 0.5) - LIST_SIDES
        or ui.homeMeasure and offsets.homeFont ~= ui.homeMeasure._msuf2AppliedFontKey
        or offsets.rowFont ~= ui.rowMeasure._msuf2AppliedFontKey or offsets.headFont ~= ui.headingMeasure._msuf2AppliedFontKey then
        return false
    end
    local key, pinned = SelectedKey(ui), ui.hasPin and ui.pinned.hit
    if pinned then SetActive(ui.pinned, ui.inspectedKey == pinned.part.key) end
    -- A pick on this path is the pinned part or a row of an open group (any other pick opens its group and lays the list out): the
    -- accent of a closed group can only go.
    local accented = ui.litHeader
    if accented and accented.heading ~= GroupOf(ui, ui.partByKey[key]) then
        accented.lit, ui.litHeader = nil, nil
        Panels.TintLabel(accented.title, nil, "title")
    end
    if key ~= ui.litKey then
        local rows = ui.visibleByKey
        if rows[ui.litKey] then SetActive(rows[ui.litKey], false) end
        if rows[key] then SetActive(rows[key], true) end
        ui.litKey = key
    end
    return true
end
local function Arrow(ui, key)
    if (key ~= "UP" and key ~= "DOWN") or not ui.query or ui.query == "" or #ui.matches == 0 then return end
    local i = math.min(#ui.matches, math.max(1, (ui.cursor or 1) + (key == "UP" and -1 or 1)))
    ui.cursor = i
    -- The hit's own entry, plus the heading right above it so the part's name scrolls into view with its first hit.
    local row = ui.matches[i].row
    local above = ui.listEntries[row - 1]
    local y, rowBottom = ui.listY[above and above.heading and row - 1 or row], ui.listY[row + 1]
    local offset, height = ui.listScroll:GetVerticalScroll(), ui.listScroll:GetHeight()
    if y < offset then ui.listScroll:SetVerticalScroll(y)
    elseif rowBottom > offset + height then ui.listScroll:SetVerticalScroll(math.max(0, rowBottom - height)) end
    RenderList(ui)
end
-- Navigation takes precedence over a click still in flight. Paint a fresh list for the destination.
function List.CancelFold(ui)
    local fold = ui.listFold
    if not (fold and fold.heading) then return end
    fold.heading, fold.entries = nil, nil
    fold.driver:Stop()
    ui.homeEntriesOf, ui.matchesDirty = nil, true
end
-- Entering the editor (the menu opens, another page is left for it, the scope changes) closes every group but the one the player
-- opened last in the scope and the one that showed the inspected part's row (OpenGroups reads what was open from leftGroups). A
-- resize, a minimized window, a re-layout and a page refresh are no entry: they never come here.
function List.Enter(ui)
    local mod = ui.mod
    -- A group still moving belongs to the list that is left: its rows go at once.
    List.CancelFold(ui)
    -- The homes' "More parts" fold closes as the groups do; a folded home that opens shows it again (UnitEditorHomes.Place).
    if ui.morePartsOpen then ui.morePartsOpen, ui.matchesDirty = nil, true end
    local open = mod.openGroups and mod.openGroups[ui.scope]
    if open then
        mod.leftGroups = mod.leftGroups or {}
        mod.leftGroups[ui.scope], mod.openGroups[ui.scope], mod.foldRevision = open, nil, (mod.foldRevision or 0) + 1
    end
end
function List.OpenGroup(ui, part)
    if ui.homes then return end
    local group = GroupOf(ui, part)
    if group then SetGroupOpen(ui, group, true) end
end
function List.ShowPart(ui, part)
    if part.sidebarParent then part = ui.partByKey[part.sidebarParent] end
    List.OpenGroup(ui, part)
    if ui.search:GetText() ~= "" then ui.search:SetText("") end
    ui.query, ui.cursor, ui.matchesDirty = "", 1, true
    if not List.AllowsPart(ui, part) then ui.onOnly = false end
    List.Layout(ui.elementPanel)
    local row = ui.hasPin and ui.pinned.hit.part == part and ui.pinned
    if not row then
        for index, hit in ipairs(ui.listEntries) do
            if hit.part == part and not hit.setting then
                local y, rowBottom = ui.listY[index], ui.listY[index + 1]
                local offset, height = ui.listScroll:GetVerticalScroll(), ui.listScroll:GetHeight()
                if y < offset or rowBottom > offset + height then
                    -- A direct jump can arrive before WoW delivers the new scroll range.
                    ui.listScroll:_msuf2RefreshScrollBar()
                    ui.listScroll:SetVerticalScroll(math.min(y, math.max(0, ui.listChild:GetHeight() - height)))
                    RenderList(ui)
                end
                break
            end
        end
        for _, button in ipairs(ui.listRows) do
            if button:IsShown() and button.hit.part == part and not button.hit.setting then row = button break end
        end
    end
    return row
end
function List.RevealPresence(ui, part)
    local row = List.ShowPart(ui, part)
    if not row or not row.presence then return false end
    if ui.mod.adapter.BindPresence then ui.mod.adapter.BindPresence(ui, part, row.presence) end
    return true
end
local function Filter(ui, value)
    ui.onOnly, ui.matchesDirty, ui.cursor = value, true, 1
    ui.listScroll:SetVerticalScroll(0)
    List.Layout(ui.elementPanel)
end

function List.SearchEverywhere(ui)
    local query, field = ui.search:GetText(), M.nav and M.nav.searchBox
    if not field or ui.query == "" or M.IsConfigCombatLocked() then return end
    ui.search:SetText("")
    ui.search:ClearFocus()
    field:SetText(query)
    field:SetFocus()
    return true
end

local function FindKey(self, key)
    if M.IsConfigCombatLocked() then return end
    local find = key == "F" and IsControlKeyDown()
    self:SetPropagateKeyboardInput(not find)
    if find then
        local field = self.ui.search
        field:SetFocus()
        field:HighlightText()
        M.MenuTimer.After(0, function() if not M.IsConfigCombatLocked() then self:SetPropagateKeyboardInput(true) end end)
    end
end
function List.Build(body, ui)
    local panel = NewPanel(body)
    ui.elementPanel, panel.ui = panel, ui
    ui.partsTitle = Title(panel, "Parts")
    ui.partsTitle:SetPoint("TOPLEFT", Space.md, -Space.sm)
    -- The search field and the filters end where the rows do, at the scroll bar's lane.
    local search = W.PickerInput(panel, 140)
    search:SetMaxLetters(120)
    search:SetJustifyH("LEFT")
    -- The field ended at spacing.sm before: its click target still reaches there.
    search:SetHitRectInsets(0, Space.sm - Space.md, 0, 0)
    local hint = Title(search, "")
    T.SetTranslatedText(hint, Tr("Search this page"))
    ui.searchHint = hint
    hint:SetPoint("LEFT", search, "LEFT", 22, 0)
    hint:SetPoint("RIGHT", search, "RIGHT", -3, 0)
    M.AddTooltip(search, "Search parts and settings", "Ctrl+F", { hook = true })
    search:SetTextInsets(22, 20, 0, 0)
    local icon = search:CreateTexture(nil, "OVERLAY")
    icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    icon:SetSize(12, 12)
    icon:SetPoint("LEFT", search, "LEFT", 5, 0)
    local clear = T.SearchClearButton(search)
    M.AddTooltip(clear, "Clear search", "Clears the search field.", { hook = true })
    clear:SetScript("OnClick", function() search:SetText("") search:SetFocus() end)
    clear:Hide()
    ui.search = search
    ui.allFilter = Panels.Button(panel, "All", function() Filter(ui, false) end, 42)
    ui.onFilter = Panels.Button(panel, "On", function() Filter(ui, true) end, 42)
    M.AddTooltip(ui.onFilter, "Show only parts that are on", nil, { hook = true })
    ui.onFilter:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -Space.md, -Space.xs)
    ui.allFilter:SetPoint("RIGHT", ui.onFilter, "LEFT", -Space.xs, 0)
    ui.listScroll, ui.listChild = Panels.ScrollPanel(panel, LIST_TOP)
    ui.listScroll._msuf2WheelToPage = true
    ui.homesLook = false
    PlaceListSearch(ui, LIST_SEARCH)
    ui.listRows, ui.listHeaders, ui.listY, ui.listAt, ui.listHoles = {}, {}, {}, {}, {}
    ui.rowMeasure = Measurer(panel, "GameFontNormal", "body")
    ui.headingMeasure = Measurer(panel, "GameFontNormalSmall", "accordion")
    ui.empty = Title(panel, "No setting matches.")
    ui.empty:SetPoint("TOPLEFT", ui.listScroll, "TOPLEFT", 4, -4)
    ui.empty:Hide()
    local everywhere = Panels.Button(ui.listScroll, "Search all settings", function() List.SearchEverywhere(ui) end)
    everywhere:SetPoint("TOPLEFT", ui.empty, "BOTTOMLEFT", 0, -6)
    T.FitButtonWidth(everywhere, 84, 138)
    everywhere:Hide()
    ui.searchEverywhere = everywhere
    local keys = T.Font(panel, "GameFontHighlightSmall", "Up/Down, Enter, Esc", T.colors.muted, "control")
    -- List.Layout gives it the list's width and ends the rows above its lines.
    keys:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 8, 5)
    keys:SetJustifyH("LEFT")
    keys:Hide()
    ui.searchKeys = keys
    search:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        hint:SetShown(text == "")
        clear:SetShown(text ~= "")
        keys:SetShown(text ~= "")
        local query = text:lower():match("^%s*(.-)%s*$")
        if query ~= "" and (not ui.query or ui.query == "") then
            ui.beforeSearch, ui.beforeScope = ui.listScroll:GetVerticalScroll(), ui.scope
        end
        ui.query, ui.matchesDirty, ui.cursor = query, true, 1
        if query ~= "" then ui.listScroll:SetVerticalScroll(0) end
        List.Layout(panel)
        if query == "" and ui.beforeSearch then
            if ui.scope == ui.beforeScope then
                local limit = math.max(0, ui.listChild:GetHeight() - ui.listScroll:GetHeight())
                ui.listScroll:SetVerticalScroll(math.min(limit, ui.beforeSearch))
            end
            ui.beforeSearch, ui.beforeScope = nil, nil
        end
    end)
    search:SetScript("OnArrowPressed", function(_, key) Arrow(ui, key) end)
    search:SetScript("OnEnterPressed", function(self)
        local hit = ui.matches and ui.matches[ui.cursor or 1]
        if hit then OpenHit({ ui = ui, hit = hit })
        elseif List.SearchEverywhere(ui) then return end
        self:ClearFocus()
    end)
    search:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    panel:EnableKeyboard(true)
    panel:SetPropagateKeyboardInput(true)
    panel:SetScript("OnKeyDown", FindKey)
    ui.listScroll:HookScript("OnVerticalScroll", function() RenderList(ui, SCROLL_PAINT) end)
end

-- The inspector's head, down from the panel's top: the part title (and any Row 1 tools at TOPRIGHT), then optional
-- scope badge and mode buttons spacing.sm apart; rows start as far under the last visible row. The title's line is 13 high.
-- The rows start level with the head: their inset from the scroll area and the scroll area's own make spacing.sm. The buttons
-- over the rows (Actions) stand spacing.xs apart; a line of them is a tab's height and that gap.
local InspectorLayout = {
    titleToolOffset = math.floor((Heights.tab - 13) / 2),
    panelLeft = Space.sm - Row.inset,
    actionGap = Space.xs,
    actionLine = Heights.tab + Space.xs,
}
local function Mode(ui, mode, localOnly)
    if not localOnly and ui.scope ~= "all frames" then M.EditorShell.RememberMode(mode) end
    ui.modeByScope[ui.scope][ui.inspectedKey] = mode
    ui.inspectorMode = mode
    T.ScrollToTop(ui.inspectorPanel)
    Inspector.Refresh(ui)
end
local function ModeButton(ui, mode, label, prev, width)
    local button = Panels.Button(ui.inspector, label, function() M.NavigateMenu(Mode, ui, mode) end, width)
    if prev then button:SetPoint("LEFT", prev, "RIGHT", Space.xs, 0)
    else button:SetPoint("TOPLEFT", ui.inspector, "TOPLEFT", Space.sm, -Space.sm) end
    return button
end
local function PackHeaderTool(panel, tool, prev)
    if not (tool and tool:IsShown()) then return prev end
    tool:ClearAllPoints()
    if prev then tool:SetPoint("RIGHT", prev, "LEFT", -Space.xs, 0)
    else tool:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -Space.sm, -Space.sm) end
    return tool
end
local function AnchorInspectorPanel(ui)
    local panel = ui.inspector
    if not (panel and ui.inspectorPanel) then return end
    local top = ui.inspectorPanelTop or Space.sm
    if ui.anchoredTop ~= top then
        ui.anchoredTop = top
        ui.inspectorPanel:ClearAllPoints()
        ui.inspectorPanel:SetPoint("TOPLEFT", panel, "TOPLEFT", InspectorLayout.panelLeft, -top)
    end
    local bottom = ui.previewHintShown and 22 or 6
    if ui.moreButton and ui.moreButton:IsShown() then
        ui.moreButton:ClearAllPoints()
        ui.moreButton:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", Space.sm, bottom)
        bottom = bottom + Heights.tab + Space.xs
    end
    ui.inspectorPanel:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -6, bottom)
end
local function LayoutInspectorHeader(ui)
    local panel = ui.inspector
    if not (panel and ui.partTitle and ui.inspectorPanel) then return end
    -- Anchors already follow width changes. Only repack when a row or tool changes.
    -- Reset stays anchored at the right edge from creation, even when it is hidden.
    local reset = ui.resetPart and ui.resetPart:IsShown() and ui.resetPart
    local mask = (ui.homes and 16 or 0) + (reset and 1 or 0)
        + (ui.layerButton and ui.layerButton:IsShown() and 2 or 0)
        + (ui.scopeBadge and ui.scopeBadge:IsShown() and 4 or 0)
        + (ui.basicButton:IsShown() and 8 or 0)
    if ui.headerMask == mask and ui.packedPalette == ui.headerPalette then return end
    local oldMask = ui.headerMask
    ui.headerMask, ui.packedPalette = mask, ui.headerPalette
    local prev = PackHeaderTool(panel, ui.headerPalette, reset)
    if not ui.layerInHome then prev = PackHeaderTool(panel, ui.layerButton, prev) end
    -- A stable title height keeps the tabs and rows still as header tools appear or disappear.
    local titleY = Space.sm + InspectorLayout.titleToolOffset
    ui.partTitle:ClearAllPoints()
    ui.partTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", Space.sm, -titleY)
    if prev then ui.partTitle:SetPoint("TOPRIGHT", prev, "TOPLEFT", -Space.xs, -InspectorLayout.titleToolOffset)
    else ui.partTitle:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -Space.sm, -titleY) end
    local y = ui.homes and HOMES_TOP or Space.sm + Heights.tab + Space.sm
    -- All frames keeps a row for the way to one frame (UnitEditorHomes.PaintScope).
    if ui.homes and ui.scope == "all frames" then y = y + Heights.tab + Space.xs end
    if oldMask and math.floor(oldMask / 4) == math.floor(mask / 4) then return end
    if ui.scopeBadge and ui.scopeBadge:IsShown() then
        ui.scopeBadge:ClearAllPoints()
        ui.scopeBadge:SetPoint("TOPLEFT", panel, "TOPLEFT", Space.sm, -y)
        y = y + Heights.tab + Space.sm
    end
    if ui.basicButton:IsShown() then
        ui.basicButton:ClearAllPoints()
        ui.basicButton:SetPoint("TOPLEFT", panel, "TOPLEFT", Space.sm, -y)
        y = y + Heights.tab + Space.sm
    end
    if ui.inspectorPanelTop ~= y then
        ui.inspectorPanelTop = y
        AnchorInspectorPanel(ui)
    end
end
-- A wheel step ends on the top of an entry, so the first visible row always shows its label: down to the next top at or
-- past the target, up to the last top at or before it.
local function SnapScroll(ui, target, delta)
    if ui.sectionFold and ui.sectionFold.heading then ui.sectionFold.wheeled = true end
    local snapped = target
    for _, top in ipairs(ui.entryTops or {}) do
        if delta < 0 then
            if top >= target - 0.01 then return top end
        elseif top <= target + 0.01 then snapped = top
        else break end
    end
    return snapped
end
-- A live preview whose row was hidden inside the shown part (scrolled out, or off the Basics list) keeps running and is remembered
-- in ui.hiddenPreviews (Specs.DispelPreviewLifecycle): that row never hides again, so the shell ends the preview where the part or the
-- scope is left (the row cache swaps) or the inspector hides. keepPart and keepScope name what stays shown.
local function StopHiddenPreviews(ui, keepPart, keepScope)
    local hidden = ui.hiddenPreviews
    if not hidden then return end
    -- A stop can reach back into the editor, so none runs while the table is walked.
    local stops
    for control, record in pairs(hidden) do
        -- A folded row cannot run its own refresher when undo or reset turns the mode off.
        if record.part ~= keepPart or record.scope ~= keepScope or record.home ~= ui.homeKey or not record.isOn(record.unit) then
            hidden[control] = nil
            stops = stops or {}
            stops[control] = record.stop
        end
    end
    if not next(hidden) then ui.hiddenPreviews = nil end
    if stops then for control, stop in pairs(stops) do stop(control) end end
end
function Inspector.Build(ui)
    local panel = NewPanel(ui.body)
    ui.inspector = panel
    panel:HookScript("OnHide", function() StopHiddenPreviews(ui) end)
    ui.partTitle = Title(panel, "")
    ui.partTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", T.spacing.sm, -T.spacing.sm)
    ui.partTitle:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -T.spacing.sm, -T.spacing.sm)
    local badge = Pixel(CreateFrame("Frame", nil, panel))
    badge:SetPoint("TOPLEFT", panel, "TOPLEFT", Space.sm, -Space.sm)
    badge:SetHeight(Heights.tab)
    local fill = badge:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(badge)
    local c = T.colors.accent
    fill:SetColorTexture(c[1], c[2], c[3], 0.18)
    badge.label = T.Font(badge, "GameFontHighlightSmall", "", T.colors.text, "control")
    badge.label:SetPoint("LEFT", badge, "LEFT", T.spacing.xs, 0)
    badge.label:SetPoint("RIGHT", badge, "RIGHT", -T.spacing.xs, 0)
    badge.label:SetJustifyH("LEFT")
    badge.label:SetWordWrap(false)
    ui.scopeBadge = badge
    ui.basicButton = ModeButton(ui, "basics", "Basics", nil, 68)
    ui.allButton = ModeButton(ui, "all", "Full list", ui.basicButton, 80)
    -- The inspector's scroll area ends 6 before the panel's edge (Layout below), not 12: six further left keeps the bar inside.
    ui.inspectorPanel, ui.inspectorChild = Panels.ScrollPanel(panel, Space.sm, T.SCROLLBAR_IN_LANE - 6)
    ui.inspectorPanel._msuf2WheelToPage = true
    local hint = T.Font(panel, "GameFontDisableSmall", "", T.colors.muted, "control")
    hint:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", T.spacing.sm, 6)
    hint:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -T.spacing.sm, 6)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    hint:Hide()
    ui.previewFootHint = hint
    ui.rowCaches = {}
    ui.inspectorPanel:HookScript("OnVerticalScroll", function() Inspector.PaintRows(ui) end)
    ui.inspectorPanel._msuf2SnapScroll = function(target, delta) return SnapScroll(ui, target, delta) end
end
-- A lane has two independent layers: the icons and, on units, the full-frame effect.
-- The latter has a row spec but no global layer provider. Keep its writes in the same scope and history.
local function AuraLayerFocus(ui, part, primary, effect)
    local scope, path = ui.scope, primary.savedKey
    local focus = { settingKeys = { path }, lanePaths = { path } }
    if not effect then return focus end
    focus.lanePaths[2] = effect.savedKey
    if not effect.control:match("%.full%-frame%.layer$") then return focus end
    local specs = M.EditorSpecs
    local access = specs.RowAccess(effect, specs.ScopeOf(ui, effect))
    if not access then return focus end
    local function Set(_, value)
        if value < 0 or ui.scope ~= scope or ui.inspectedKey ~= part.key or not access.enabled() then return false end
        access.write(value)
        return access.get() == value
    end
    local function Resolve()
        focus.related = { { id = effect.savedKey, settingKey = effect.savedKey, area = "Unit Auras",
            scope = ui.mod.spec.scopeLabels[scope], label = M.Format("%s Full-Frame Effect", Tr(part.key)),
            value = access.get(), enabled = access.enabled(), edit = { kind = "external", set = Set } } }
        return focus
    end
    focus.resolve = Resolve
    return focus
end
local function LayerButton(ui)
    ui.layerButton = Panels.Button(ui.inspector, "", function(self)
        local part = ui.partByKey[ui.inspectedKey]
        local setting, primary, effect = ui.inspectedSetting
        for _, item in ipairs(part.settings or {}) do
            if item.layer and (not ui.mod.adapter.IsAvailable or ui.mod.adapter.IsAvailable(item, ui.scope)) then
                if item.control and item.control:match("%.layout%.layer$") then primary = item
                else effect = effect or item end
            end
        end
        local focus
        if primary and (part.auraLane or part.lane) then
            focus = AuraLayerFocus(ui, part, primary, effect)
            if effect and setting == effect then focus.settingKeys = { effect.savedKey } end
        else
            local row = setting and setting.layer and setting or primary or effect
            focus = row and { settingKeys = { row.savedKey } }
        end
        M.ShowLayerOverview(self, focus)
    end, 28)
    MSUF.UI.AddLayerSymbol(ui.layerButton)
    ui.layerButton:HookScript("OnHide", function(self) M.HideLayerOverviewForAnchor(self) end)
    M.AddTooltip(ui.layerButton, "Layer overview", nil, { hook = true })
end

local function RowsForPart(ui, part, width, home)
    local byScope = ui.rowCaches[ui.scope] or {}
    ui.rowCaches[ui.scope] = byScope
    local id = home or part.key
    local byPart = byScope[id] or {}
    byScope[id] = byPart
    if not byPart[width] then
        -- The sections of a part the player opened (true) or folded (false) are the menu state's, one set for every scope, width
        -- and window layout of the part, and they last past the session; unset, a section keeps its list's default.
        local open
        if home then open = M.UnitEditorHomes.OpenState(ui, home)
        else
            local folded, key = M.GetPersistentMenuStateTable("editorSections"), ui.ctx.key .. "/" .. id
            folded[key] = folded[key] or {}
            open = folded[key]
        end
        byPart[width] = { scope = ui.scope, widgets = {}, headers = {}, heights = {}, visible = {}, openDetails = open }
    end
    return byPart[width]
end
-- Headings only help a part of more than six rows, and only over two or more of them; single rows stay loose on top.
local function TrimHeadings(entries)
    -- Nothing to trim (the common repaint) returns the list untouched, without allocating.
    local count, headings, length, thin = 0, 0, 0, false
    for _, entry in ipairs(entries) do
        if entry.heading then
            thin = thin or headings > 0 and length < 2
            headings, length = headings + 1, 0
        else
            count, length = count + 1, length + 1
        end
    end
    if headings == 0 or not (thin or length < 2 or count <= 6) then return entries end
    local rows, loose, headed, run = 0, {}, {}, nil
    for _, entry in ipairs(entries) do
        if entry.setting then rows = rows + 1 end
        if entry.heading then run = { entry } headed[#headed + 1] = run
        elseif run then run[#run + 1] = entry
        else loose[#loose + 1] = entry end
    end
    local out = {}
    for _, entry in ipairs(rows <= 6 and entries or loose) do
        if entry.setting then out[#out + 1] = entry end
    end
    if rows <= 6 then return out end
    for _, group in ipairs(headed) do
        if #group == 2 then out[#out + 1] = group[2] end
    end
    for _, group in ipairs(headed) do
        if #group > 2 then for _, entry in ipairs(group) do out[#out + 1] = entry end end
    end
    return out
end
-- "Full list" keeps the total row count on _msuf2AllTotal ("All settings" read like the All frames scope);
-- the width is the one the button was fitted to.
function Panels.AllCount(ui, total)
    local button = ui.allButton
    button._msuf2AllTotal = total
    if button._msuf2AllWidth == ui.inspectWidth then return end
    button._msuf2AllWidth = ui.inspectWidth
    T.SetTranslatedText(button._msuf2Label, ui.scope == "all frames" and M.Tr("Customize") or M.Tr("Full list"))
    T.FitButtonWidth(button, 72, ui.inspectWidth - 80)
end
-- An aura lane keeps its layers off the rows: the layer button next to the title opens them.
function Inspector.UnitLayerButton(ui, part)
    local layers = false
    if part.auraLane or part.lane then
        for _, item in ipairs(part.settings) do
            if item.layer and ui.mod.adapter.IsAvailable(item, ui.scope) then layers = true break end
        end
    end
    if layers and not ui.layerButton then LayerButton(ui) end
    if ui.layerButton then
        local heading
        if layers and ui.homes and ui.headingActions then
            for _, entry in ipairs(ui.entries) do
                if entry.homeSection and entry.homeSection.name == "Show as" then heading = entry.heading break end
            end
        end
        if heading and (not ui.headingActions[heading] or ui.headingActions[heading] == ui.layerButton) then
            ui.headingActions[heading] = ui.layerButton
            ui.layerInHome = true
            ui.layerButton:SetParent(ui.inspectorChild)
        elseif ui.layerInHome then
            ui.layerInHome, ui.headerMask = nil, nil
            ui.layerButton:SetParent(ui.inspector)
        end
        ui.layerButton:SetShown(layers)
    end
end
local function BuildEntries(ui, part, mode)
    if part.unitSection then
        Inspector.UnitLayerButton(ui, part)
        return M.UnitEditorSections.Entries(ui, part, mode)
    end
    local entries, lastGroup, basics = {}, nil, 0
    local eligible, ordinary, previewFields = {}, {}, {}
    local explicit, layers, count = false, false, 0
    local adapter, offered = ui.mod.adapter, ui.inPalette
    local hidden = offered and (offered.dots or offered)
    local IsAvailable, scope, presence, size = adapter.IsAvailable, ui.scope, part.presence, 0
    for _, setting in ipairs(part.settings or {}) do
        if not (hidden and hidden[setting]) and (not IsAvailable or IsAvailable(setting, scope)) then
            size = size + 1
            eligible[size] = setting
            local inPreview = setting.previewPlacement or setting.previewSize
                or setting.geometry and ui.preview and adapter.PreviewField and adapter.PreviewField(ui, part, setting)
            if inPreview then previewFields[setting] = inPreview end
            if setting ~= presence and not (setting.layer or inPreview) then
                ordinary[setting], count = true, count + 1
                explicit = explicit or setting.basics
            end
            layers = layers or setting.layer
        end
    end
    local compact = #eligible <= M.EditorShell.BasicLimit
    local showModes = count > M.EditorShell.BasicLimit
    ui.basicButton:SetShown(showModes)
    ui.allButton:SetShown(showModes)
    if not part.sharedSection and not showModes and (mode == "basics" or compact) then mode = "all" end
    if compact and not part.lane then layers = false end
    if layers and not ui.layerButton then LayerButton(ui) end
    if ui.layerButton then ui.layerButton:SetShown(layers == true) end
    if mode == "layer" and not layers then mode = "all" end
    if part.sharedSection then return M.UnitEditorSections.Entries(ui, part, mode, eligible, previewFields) end
    ui.inspectorMode = mode
    for _, s in ipairs(eligible) do
        local inList = ordinary[s] or compact and not previewFields[s]
        local basic = ordinary[s] and (s.basics or not explicit) and basics < 8
        if basic then basics = basics + 1 end
        local chip = mode == "layer" and s.layer
        if (mode == "all" and inList) or (mode == "basics" and basic) or chip then
            if s.group and s.group ~= lastGroup then
                entries[#entries + 1] = { heading = M.UnitEditorSections.GroupTitle(s.group) }
                lastGroup = s.group
            end
            entries[#entries + 1] = { setting = s }
        end
    end
    Panels.AllCount(ui, count)
    return TrimHeadings(entries)
end
local function HideVisible(cache)
    if cache then
        for frame in pairs(cache.visible) do frame:Hide() cache.visible[frame] = nil end
    end
end
-- A block row sits BLOCK_INDENT under its switch, and a switch that heads a block takes BLOCK_GAP above it.
local BLOCK_INDENT, BLOCK_GAP = Row.indent, Space.lg
local SectionFold = {}
-- A child heading can follow independent sections. Each contiguous block gets one reusable
-- tail, anchored below the previous one so the intervening rows keep their own height.
function SectionFold.BeginRange(ui, fold, first, top, previous)
    local slot = fold.count + 1
    local range = fold.ranges[slot]
    if not range then
        range = {}
        fold.ranges[slot] = range
    end
    fold.count = slot
    range.first, range.top = first, top
    local tail = Tail(range, "tail", ui.inspectorChild)
    local anchor = previous and previous.tail or ui.inspectorChild
    local offset = (previous and previous.bottom or 0) - top
    tail:ClearAllPoints()
    tail:SetPoint("TOPLEFT", anchor, previous and "BOTTOMLEFT" or "TOPLEFT", 0, offset)
    tail:SetPoint("TOPRIGHT", anchor, previous and "BOTTOMRIGHT" or "TOPRIGHT", 0, offset)
    return range
end
function SectionFold.RowFrame(cache, entry)
    local item = entry.setting or entry.custom
    if item then return cache.widgets[item.key] end
    local store = entry.section and cache.disclosures or cache.headers
    local frame = store and store[entry.heading]
    return frame and frame.entry == entry and frame or nil
end
function SectionFold.Step(ui, fold)
    local cache, entries, tops = ui.currentRows, ui.entries, ui.entryTops
    local height = fold.height
    for i = 1, fold.count do
        local range = fold.ranges[i]
        local full = range.bottom - range.top
        local open = full * fold.at.value
        local edge = range.top + open + 0.01
        range.tail:SetHeight(math.max(0.01, open))
        height = height - full + open
        for index = range.first, range.last do
            local entry = entries[index]
            local frame = SectionFold.RowFrame(cache, entry)
            if frame and cache.visible[frame] then
                local shown = (index < range.last and tops[index + 2] or range.bottom) <= edge
                if frame:IsShown() ~= shown then frame:SetShown(shown) end
                local dots = entry.heading and ui.headingActions and ui.headingActions[entry.heading]
                if dots and cache.visible[dots] and dots:IsShown() ~= shown then dots:SetShown(shown) end
            end
        end
    end
    ui.inspectorChild:SetHeight(math.max(1, height))
end
-- The first paint after the click lists and lays out the rows for the fold, every later one is a step of it; at rest a closed
-- section leaves the entries.
function SectionFold.Paint(driver)
    local ui = driver.ui
    local fold = ui.sectionFold
    -- Every menu animation is stopped at once (T.StopAllMenuAnimations): a driver at rest has nothing to paint.
    if not fold.heading then return end
    local moving = driver:GetScript("OnUpdate") ~= nil
    if not moving then
        if driver.channels[1].target == 0 then ui.refreshEditorControls = true
        elseif not ui.revealSetting and not fold.wheeled then
            -- Use the same measured, range-clamped reveal as a direct setting pick. Only the last fold can settle.
            ui.revealSetting, ui.revealSoft = fold.heading, nil
        end
        fold.heading = nil
    end
    if ui.refreshEditorControls then Inspector.Refresh(ui)
    elseif moving and fold.entries == ui.entries then SectionFold.Step(ui, fold)
    else Inspector.PaintRows(ui) end
end
-- Shift-click on a section folds every section of the part when one is open, else opens every one. It snaps (no fold motion),
-- and the clicked heading keeps its place on screen.
local function SnapSections(ui, header)
    local open, scroll, tops, any, at = ui.currentRows.openDetails, ui.inspectorPanel, ui.entryTops, false, 0
    for _, entry in ipairs(ui.entries) do any = any or entry.disclosure and entry.expanded end
    -- Folded parents omit their children from ui.entries until the next refresh.
    local home = ui.homes and ui.homes.byKey[ui.homeKey]
    if home then
        local tab = M.UnitEditorHomes.Tab(ui, home)
        for _, owner in ipairs({ home, tab and tab.owner }) do
            for _, section in ipairs(owner.sections) do
                if section.parent then open[section.id] = not any end
            end
        end
    end
    for index, entry in ipairs(ui.entries) do
        if entry.disclosure then open[entry.heading] = not any end
        if header and entry == header.entry then at = tops[index + 1] - scroll:GetVerticalScroll() end
    end
    if ui.sharedSample then ui.sharedSample:FocusSection(nil, false) end
    local fold = ui.sectionFold
    if fold and fold.heading then
        fold.heading = nil
        fold.driver:Stop()
    end
    ui.refreshEditorControls = true
    Inspector.Refresh(ui)
    if not header then return T.ScrollToTop(scroll) end
    for index, entry in ipairs(ui.entries) do
        if entry.section and entry.heading == header.heading then
            scroll:_msuf2RefreshScrollBar()
            scroll:SetVerticalScroll(math.max(0, math.min(tops[index + 1] - at, ui.inspectorChild:GetHeight() - scroll:GetHeight())))
            return Inspector.PaintRows(ui)
        end
    end
end
local function UpdateDisclosure(ui)
    local all = ui.allButton
    local any, available = false, false
    if ui.inspectorMode == "all" and all:IsShown() then
        for _, entry in ipairs(ui.entries) do
            if entry.disclosure then
                available = true
                if entry.expanded then any = true break end
            end
        end
    end
    if not available then
        if ui.disclosure then ui.disclosure:Hide() end
        return
    end
    if not ui.disclosure then ui.disclosure = M.EditorShell.FoldButton(ui.inspector, all, function() SnapSections(ui) end) end
    M.EditorShell.FoldLabel(ui.disclosure, any, ui.inspectWidth - ui.basicButton:GetWidth() - all:GetWidth())
end
local function ToggleSection(self)
    W.PlayMenuClickSound()
    local ui = self.ui
    if IsShiftKeyDown and IsShiftKeyDown() then return SnapSections(ui, self) end
    -- A section folded by default has no saved state yet. Use its visible state.
    local entry, heading, fold = self.entry, self.heading, ui.sectionFold
    local opening = not entry.expanded
    if fold then fold.wheeled = nil end
    ui.currentRows.openDetails[heading] = opening
    if ui.sharedSample then ui.sharedSample:FocusSection(entry, opening) end
    if opening then
        ui.revealSetting, ui.revealSoft, ui.pendingSearchHit = nil, nil, nil
        M.UnitEditorHomes.Focus(ui, entry.focusPart or ui.partByKey[ui.inspectedKey], entry)
    end
    -- A closing section keeps its rows until the animation ends, unless another fold was interrupted.
    if opening or fold and fold.heading and fold.heading ~= heading then ui.refreshEditorControls = true
    else entry.expanded = false end
    PlayFold(ui, "sectionFold", ui.inspectorPanel, SectionFold.Paint, heading, opening)
end
-- A folded section names how many rows it holds, at its right end.
local function SectionCount(frame, count)
    if frame.counted == count then return end
    frame.counted = count
    if count and not frame.count then
        frame.count = T.Font(frame, "GameFontDisableSmall", "", T.colors.muted, "control")
        frame.count:SetPoint("RIGHT", frame, "RIGHT", -4, 1)
    end
    if frame.count then
        frame.count:SetText(count and tostring(count) or "")
        frame.count:SetShown(count ~= nil)
    end
end
-- A heading of the full list is a section (entry.section) and has the parts list's heading anatomy; every section with at least
-- one row folds (entry.disclosure). A heading of Basics is a label.
function Inspector.SetHeadingTitle(frame, entry)
    if entry.localizedLabel then T.SetTranslatedText(frame.title, entry.label)
    else frame.title:SetText(entry.label or entry.heading) end
end
-- Only clickable headings get the menu's open gradient. The frames are shared across cached homes.
SectionFold.fromBlue, SectionFold.toBlue = { 0, 0, 0, 0.62 }, { 0, 0, 0, 0.56 }
function SectionFold.Style(frame, entry, immediate)
    local open = entry.disclosure and entry.expanded or false
    if frame.open == open then return end
    frame.open = open
    if entry.disclosure then T.ApplyCollapseVisual(frame.arrow, nil, open, immediate) end
    local highlight = frame.openHighlight
    if open then
        local glow, blue = T.colors.coreGlow, T.colors.coreBlue
        local fromBlue, toBlue = SectionFold.fromBlue, SectionFold.toBlue
        fromBlue[1], fromBlue[2], fromBlue[3] = glow[1], glow[2], glow[3]
        toBlue[1], toBlue[2], toBlue[3] = blue[1], blue[2], blue[3]
        if highlight then highlight:SetColors(fromBlue, toBlue)
        else
            highlight = W.CreateAccordionOpenHighlight(frame, fromBlue, toBlue)
            frame.openHighlight = highlight
        end
    end
    if highlight then highlight:SetProgress(open and 1 or 0) end
end
local function InspectorHeading(ui, cache, entry)
    -- Sections keep their own frames, the table the editor tests read: a label of Basics may have the same name.
    local section, store = entry.section, cache.headers
    if section then
        cache.disclosures = cache.disclosures or {}
        store = cache.disclosures
    end
    local frame = store[entry.heading]
    -- Only one home is visible. Pool clickable headings separately from labels and captions.
    local pool, slot
    if not frame and ui.homes and ui.mod.id == "unitframes" then
        local key = entry.switch and not entry.disclosure and "homeSwitches" or entry.disclosure and "homeFolds" or "homeCaptions"
        pool = ui[key] or {}
        ui[key] = pool
        slot = (cache[key] or 0) + 1
        cache[key], frame = slot, pool[slot]
        cache.shared = cache.shared or {}
    end
    if not frame then
        local role = ui.homes and not ui.homes.direct and ((entry.disclosure or entry.switch) and "editorLabel" or "editorSection")
        frame = HeadingFrame(ui.inspectorChild, "", role)
        frame.heading = nil
        if not pool and (not entry.disclosure or not ui.homes) then frame.title:SetPoint("RIGHT", frame, "RIGHT", section and -24 or 0, 1) end
        frame.title:SetWordWrap(false)
        if ui.homes and not ui.homes.direct then frame:SetHeight(HOME_HEAD_SLOT - HEAD_AIR - HEAD_BELOW)
        elseif section then frame:SetHeight(LIST_ROW) end
    end
    -- A pooled caption can become a section on its next use.
    if section and not frame.ui then
        frame.ui = ui
        frame:SetScript("OnClick", ToggleSection)
        M.AddTooltip(frame, "Click: fold or open this section", "Shift-click: fold or open all sections")
    end
    if pool then pool[slot], frame.sharedFold, frame.direct = frame, true, ui.homes.direct end
    store[entry.heading] = frame
    if frame.entry ~= entry then
        if frame.sharedFold then frame._msuf2PartOffDimmed = nil end
        if frame.heading ~= entry.heading then Inspector.SetHeadingTitle(frame, entry) end
        frame.heading, frame.valueRevision, frame.entry = entry.heading, nil, entry
    end
    local folds = entry.disclosure or false
    if frame.folds ~= folds or frame.section ~= section then
        SetFolds(frame, folds, section)
        frame:EnableMouse(folds)
    end
    local fold = ui.sectionFold
    if folds or frame.open then SectionFold.Style(frame, entry, not (fold and fold.heading == entry.heading)) end
    if section then SectionCount(frame, folds and not entry.expanded and entry.count or nil) end
    if entry.decorate then entry.decorate(frame, entry, ui) end
    local shortcut = ui.headingActions and ui.headingActions[entry.heading]
    local reserved = shortcut and shortcut:GetWidth() + Space.xs or 0
    local gear = shortcut and shortcut._msuf2OutlineGear
    if gear and gear:IsShown() then reserved = reserved + gear:GetWidth() + Space.xs end
    local width = ui.inspectWidth - reserved
    frame:SetWidth(width)
    if frame.sharedFold and frame.titleRoom then frame.title:SetWidth(width - 14 - frame.titleRoom) end
    return frame
end
-- The lock of rows that wait for a switch (declared before PaintEntry, which covers a home's rows with it).
local OffLock = {}
local function SyncRowDim(frame, dim)
    if frame._msuf2PartOffDimmed == dim then return end
    frame._msuf2PartOffDimmed = dim
    frame:SetAlpha((dim or frame.dimmed) and 0.45 or 1)
end
local function PaintEntry(ui, entry, top, cache)
    local child, frame = ui.inspectorChild
    if entry.setting then
        local s = entry.setting
        frame = cache.widgets[s.key]
        local controls = cache.controls
        if frame == nil then
            -- A block row is built narrower by its indent, so its right edge stays in the common column.
            local indent = entry.block == "row" and BLOCK_INDENT or 0
            local widget, holder = ui.mod.adapter.BuildRow(child, s, ui, ui.inspectWidth - indent)
            frame = holder or widget or false
            if frame then frame._msuf2RowX = ROW_INSET + indent end
            cache.widgets[s.key] = frame
            controls = controls or {}
            cache.controls, controls[s.key] = controls, widget
        elseif controls and controls[s.key] and ui.unitEditorWidgets then
            -- The same control key exists in other scopes; a reused row must become the one the editor looks up again.
            local map, widget = ui.unitEditorWidgets, controls[s.key]
            map[s.key] = widget
            if s.control then map[s.control] = widget end
            local aliases = s.aliases
            if aliases then for _, alias in ipairs(aliases) do map[alias] = widget end end
        end
    elseif entry.custom then
        -- A row the editor makes itself (a home's tabs, actions or tile group), kept with the rows by its key.
        local c = entry.custom
        frame = cache.widgets[c.key]
        if frame == nil then
            frame = c.build(child, ui, ui.inspectWidth) or false
            if frame then frame._msuf2RowX = ROW_INSET end
            cache.widgets[c.key] = frame
        end
        if frame and c.onPaint then c.onPaint(frame) end
    else
        -- A home's heading still shown as painted for this entry and editor refresh (a scroll within the home) is read again.
        local store = entry.section and cache.disclosures or cache.headers
        frame = ui.homes and store and store[entry.heading]
        -- An editor refresh with no saved setting written since (a reopen) keeps it as well.
        if not (frame and frame.paintedFor == entry and (frame.paintedRev == ui.controlRevision or M.UnitEditorHomes.SameWrite(ui, frame.paintedWrite))
            and frame.paintedOpen == entry.expanded and frame.paintedWidth == ui.inspectWidth and frame:IsShown()
            and not (ui.sectionFold and ui.sectionFold.heading)) then
            frame = InspectorHeading(ui, cache, entry)
            frame.paintedFor, frame.paintedRev, frame.paintedOpen, frame.paintedWidth = entry, ui.controlRevision, entry.expanded, ui.inspectWidth
            frame.paintedWrite = ui.homeWrite
        end
    end
    if not frame then return 0 end
    -- A heading sits low in its slot: the air is above it, and the rows below read as its own.
    local x, y = frame._msuf2RowX or ROW_INSET, entry.setting and top or top + HEAD_AIR
    -- Only PaintEntry anchors a row or heading to the child, so a row that comes back to the same spot keeps its anchor.
    if frame._msuf2AtX ~= x or frame._msuf2AtY ~= y then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
        frame._msuf2AtX, frame._msuf2AtY = x, y
    end
    if frame.sharedFold then
        cache.shared[frame] = entry
        entry.top, entry.room, entry.width = y, frame.titleRoom, frame:GetWidth()
        entry.value = frame.value and frame.value:IsShown() and frame.value:GetText() or nil
    end
    frame:Show()
    -- A disabled row can stay on screen as focus moves within its home, with no write or OnShow.
    if frame.RefreshEditorRow and (frame.editorControlRevision ~= ui.controlRevision
        or frame.editorReasonPart and frame.editorReasonPart ~= ui.inspectedKey) then
        frame._msuf2PartOffDimmed = nil
        frame:RefreshEditorRow()
        frame.editorControlRevision = ui.controlRevision
    end
    -- A home's entry of a part outside the frame (UnitEditorHomes Outside) stays bright while the frame is off.
    local dim, offPart = ui.partOffNow == true and not entry.outside, entry.offPart
    -- Keep one opacity cache for the column and the row's own part, even when a refresh reuses its cover.
    SyncRowDim(frame, dim or offPart ~= nil)
    if ui.homes and (offPart or frame._msuf2OffCover) then OffLock.Cover(frame, ui, offPart ~= nil, offPart) end
    local shortcut = entry.heading and ui.headingActions and ui.headingActions[entry.heading]
    if shortcut then
        -- Level with the middle of its heading, at the rows' right edge. Still there, it keeps its anchor as a row does (a fold's hang
        -- and the header's tool row anchor it elsewhere).
        local sx, sy = ROW_INSET + ui.inspectWidth, -y - (frame:GetHeight() - shortcut:GetHeight()) / 2
        local _, to = shortcut:GetPoint(1)
        if to ~= child or shortcut._msuf2AtX ~= sx or shortcut._msuf2AtY ~= sy then
            shortcut:ClearAllPoints()
            shortcut:SetPoint("TOPRIGHT", child, "TOPLEFT", sx, sy)
            shortcut._msuf2AtX, shortcut._msuf2AtY = sx, sy
        end
        SyncRowDim(shortcut, dim or shortcut._msuf2Enabled == false)
        shortcut:Show()
        cache.visible[shortcut] = true
    end
    cache.visible[frame] = true
    return (frame:GetHeight() or 0) + ROW_GAP
end
-- An entry after a moving block hangs from its tail (under.bottom is its lower edge).
-- PaintEntry places it anew once the fold is over.
function SectionFold.Hang(ui, cache, entry, under)
    local frame = SectionFold.RowFrame(cache, entry)
    if not (frame and cache.visible[frame]) then return end
    local tail, y = under.tail, frame._msuf2AtY
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", tail, "BOTTOMLEFT", frame._msuf2AtX, under.bottom - y)
    frame._msuf2AtY = nil
    local shortcut = entry.heading and ui.headingActions and ui.headingActions[entry.heading]
    if shortcut then
        shortcut:ClearAllPoints()
        shortcut:SetPoint("TOPRIGHT", tail, "BOTTOMLEFT", ROW_INSET + ui.inspectWidth, under.bottom - y - (frame:GetHeight() - shortcut:GetHeight()) / 2)
    end
end
function OffLock.State(ui, part)
    if FrameOff(ui) then
        return true, ui.frameWhole or ui.partByKey[ui.mod.spec.global] or part
    end
    local cur = part
    while cur do
        if cur.presence and M.UnitEditorRows.PartOff(ui, cur) then return true, cur end
        cur = cur.sidebarParent and ui.partByKey[cur.sidebarParent] or nil
    end
    return false, part
end
function OffLock.Enter(self)
    local ui, target = self.ui, self.targetPart
    if not (ui and target) then return end
    local label = Tr(PartLabel(ui, target))
    GameTooltip:SetOwner(self, self == ui.offPartCover and "ANCHOR_CURSOR" or "ANCHOR_RIGHT")
    GameTooltip:SetText(label, 1, 1, 1)
    GameTooltip:AddLine(M.Format("Turn on \"%s\" to change this.", label), 1, 0.82, 0.35, true)
    GameTooltip:Show()
end
function OffLock.Click(self)
    local ui, target = self.ui, self.targetPart
    if not (ui and target) or M.IsConfigCombatLocked() then return end
    if ui.homes then return M.UnitEditorHomes.FlashSwitch(ui, target) end
    if ui.turnOnButton and ui.turnOnButton:IsShown() and T.PlayNeonFlash then
        T.PlayNeonFlash(ui.turnOnButton, "warning", { beacon = true })
    end
    local row = List.ShowPart(ui, target)
    if row and T.PlayNeonFlash then
        T.PlayNeonFlash(row, "warning", { beacon = true })
        if row.presence and row.presence:IsShown() then
            T.PlayNeonFlash(row.presence, "warning", { beacon = true })
        end
    end
end
function OffLock.Wheel(self, delta)
    local scroll = self.ui and self.ui.inspectorPanel
    local scrollBy = scroll and scroll._msuf2ScrollByWheel
    if scrollBy then scrollBy(delta) end
end
function OffLock.Cover(host, ui, locked, targetPart, dim)
    if not host then return end
    local cover = host._msuf2OffCover
    locked = locked and true or false
    if not cover then
        if not locked then return end
        cover = CreateFrame("Button", nil, host)
        cover:SetAllPoints(host)
        cover:SetFrameLevel(host:GetFrameLevel() + 30)
        cover:SetScript("OnEnter", OffLock.Enter)
        cover:SetScript("OnLeave", W.HideDisabledReason)
        cover:SetScript("OnHide", W.HideDisabledReason)
        cover:SetScript("OnClick", OffLock.Click)
        host._msuf2OffCover = cover
    end
    cover.ui, cover.targetPart = ui, targetPart
    cover:SetShown(locked)
    dim = locked and dim or nil
    if host._msuf2OffDimmed ~= dim then
        host._msuf2OffDimmed = dim
        host:SetAlpha(dim and 0.45 or 1)
    end
end
function OffLock.PaintBody(ui)
    local cover = ui.offPartCover
    local active = ui.partOffNow == true and ui.entries and #ui.entries > 0 or false
    if not active then
        if cover then cover:Hide() end
        return
    end
    local child = ui.inspectorChild
    if not cover then
        cover = CreateFrame("Button", nil, child)
        cover:EnableMouseWheel(true)
        cover:SetScript("OnMouseWheel", OffLock.Wheel)
        cover:SetScript("OnEnter", OffLock.Enter)
        cover:SetScript("OnLeave", W.HideDisabledReason)
        cover:SetScript("OnHide", W.HideDisabledReason)
        cover:SetScript("OnClick", OffLock.Click)
        ui.offPartCover = cover
    end
    cover:SetFrameLevel((child:GetFrameLevel() or 0) + 50)
    local top = ui.actionsHeight or 0
    -- The entries of parts outside the frame (UnitEditorHomes entries.outsideAt: Player's timer bars) stay live: the cover ends above.
    local at = ui.entries.outsideAt
    local bottom = at and ui.entryTops[at + 1] or false
    if cover._msuf2Top ~= top or cover._msuf2Bottom ~= bottom then
        cover:ClearAllPoints()
        cover:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -top)
        if bottom then cover:SetPoint("BOTTOMRIGHT", child, "TOPRIGHT", 0, -bottom)
        else cover:SetPoint("BOTTOMRIGHT", child, "BOTTOMRIGHT", 0, 0) end
        cover._msuf2Top, cover._msuf2Bottom = top, bottom
    end
    cover.ui, cover.targetPart = ui, ui.partOffTarget
    cover:Show()
end
function OffLock.SyncAction(b, ui, isHeader, locked)
    if isHeader and not locked then
        if b.coverOn then M.UnitEditorRows.FrameCover(b, b, ui, false) end
        OffLock.Cover(b, ui, ui.partOffNow, ui.partOffTarget, true)
    else
        if b._msuf2OffCover or b._msuf2OffDimmed then OffLock.Cover(b, ui, false) end
        if locked ~= (b.coverOn or false) then M.UnitEditorRows.FrameCover(b, b, ui, locked) end
    end
end
function OffLock.SyncLayer(ui)
    local layer = ui.layerButton
    if not layer then return end
    local locked = layer:IsShown() and ui.partOffNow or false
    if layer._msuf2Enabled ~= not locked then layer:SetEnabled(not locked) end
    OffLock.Cover(layer, ui, locked, ui.partOffTarget, true)
end
-- Whether an entry is the one a reveal asks for. A home's section is revealed by its id (a preview pick shows the section it
-- opened) or by the switch in its heading.
function Inspector.Reveals(entry, s, key)
    if s then return s.key == key or s.keys ~= nil and s.keys[key] ~= nil end
    return entry.section and (entry.heading == key or entry.switch ~= nil and entry.switch.key == key) or false
end
-- A home's reveal scrolls before the paint, from the heights known so far (as the paint's own layout): the rows are painted
-- once, where they will be seen. A height that changes while painting still moves the scroll after it (PaintRows).
function Inspector.PreScroll(ui, cache, scroll)
    local key, heights, entries = ui.revealSetting, cache.heights, ui.entries
    local y, at = (ui.actionsHeight or 0) + ROW_PAD, nil
    for index, entry in ipairs(entries) do
        local s = entry.setting or entry.custom
        local size = s and (heights[s.key] or s.height or s.kind == "toggle" and ROW_SINGLE or ROW_TITLED)
            or ui.homes and not ui.homes.direct and HOME_HEAD_SLOT or entry.section and HEAD_SLOT or LIST_ROW
        if not at and Inspector.Reveals(entry, s, key) then at = y end
        y = y + (entry.block == "head" and index > 1 and entries[index - 1].setting and BLOCK_GAP or 0) + size
    end
    if not at then return end
    local offset, height = scroll:GetVerticalScroll(), scroll:GetHeight()
    if ui.revealSoft == key and at >= offset and at + HEAD_SLOT <= offset + height then return end
    local desired = math.max(0, math.min(at, y + 6 - height))
    if math.abs(desired - offset) < 1 then return end
    ui.inspectorChild:SetHeight(math.max(1, y + 6))
    scroll:_msuf2RefreshScrollBar()
    scroll:SetVerticalScroll(desired)
end
local function RestoreHeading(frame, entry, ui)
    -- The heading is shared across views. Restore its opacity even when the cached entry itself did not change.
    frame._msuf2PartOffDimmed = nil
    SyncRowDim(frame, ui.partOffNow == true and not entry.outside)
    if frame.entry == entry then return end
    frame.entry, frame.heading, frame.paintedFor = entry, entry.heading, entry
    frame.valueRevision, frame.paintedRev, frame.paintedWrite = nil, nil, nil
    Inspector.SetHeadingTitle(frame, entry)
    if not entry.disclosure and not entry.switch then
        SetFolds(frame, false, entry.section)
    elseif frame.switchShown or entry.switch then
        M.UnitEditorHomes.Decorate(frame, entry, frame.ui, true)
        frame.title:SetWidth(entry.width - 14 - frame.titleRoom)
    elseif frame.value then
        frame.value:SetShown(entry.value ~= nil)
        if entry.value then T.SetTranslatedText(frame.value, entry.value) end
        frame.titleRoom = entry.room
        frame.title:SetWidth(entry.width - 14 - entry.room)
    end
    if entry.disclosure or frame.open then SectionFold.Style(frame, entry, true) end
    frame:SetWidth(entry.width)
    frame._msuf2AtY = entry.top
    frame:SetPoint("TOPLEFT", ui.inspectorChild, "TOPLEFT", ROW_INSET, -entry.top)
end
-- The bar and the wheel read the range the engine reports a frame after a height change. A paint that read the range for an
-- interim height (PreScroll's estimate) and then set one the engine knew already gets no report: the column kept that range and
-- would not scroll. So a paint ends on the range of the height it leaves.
local function SyncScrollRange(ui)
    local scroll = ui.inspectorPanel
    if scroll._msuf2MaxScroll ~= math.max(0, ui.inspectorChild:GetHeight() - scroll:GetHeight()) then scroll:_msuf2RefreshScrollBar() end
end
function Inspector.RestoreStashedRows(ui, cache, stash, last)
    for frame in pairs(stash) do
        if frame.sharedFold then RestoreHeading(frame, cache.shared[frame], ui) end
        frame:Show()
        cache.visible[frame], stash[frame] = true, nil
    end
    ui.inspectorChild:SetHeight(last.child)
end
function Inspector.PaintRows(ui, settling)
    local cache = ui.currentRows
    -- ScrollToTop can fire OnVerticalScroll after the scope changes but before its rows replace the old ones.
    if not cache or cache.scope ~= ui.scope or ui.paintingRows then return end
    local scroll = ui.inspectorPanel
    -- A view swapped back to as it was left (same entries, scroll, size, editor refresh and off state): its rows show again as they
    -- were painted, with no row read.
    -- A pick's soft reveal of the section that paint ended on lands where that paint left the scroll.
    local soft = ui.revealSetting ~= nil and ui.revealSetting == ui.revealSoft and ui.revealSetting or nil
    local last, stash = cache.painted, cache.stashed
    -- A home's unchanged repaint (its rows still shown) is the same case with nothing to show again.
    local stashed = stash and next(stash) ~= nil
    if last and (stashed or ui.homes and next(cache.visible) ~= nil) and not settling
        and (soft and last.soft == soft or not ui.revealSetting and last.offset == scroll:GetVerticalScroll())
        and not (ui.sectionFold and ui.sectionFold.heading) and last.entries == ui.entries and last.height == scroll:GetHeight()
        and last.stamp == ui.controlRevision and last.focus == ui.inspectedKey
        and last.width == ui.inspectWidth and last.off == ui.partOffNow
        and last.frameOff == ui.frameOff and last.actions == ui.actionsHeight then
        ui.paintingRows = true
        if stashed then
            Inspector.RestoreStashedRows(ui, cache, stash, last)
        end
        if scroll:GetVerticalScroll() ~= last.offset then scroll:SetVerticalScroll(last.offset) end
        ui.entryTops, ui.homeActionButtons, ui.revealSetting = last.tops, last.buttons, nil
        OffLock.PaintBody(ui)
        ui.paintingRows = nil
        return SyncScrollRange(ui)
    end
    if stash then for frame in pairs(stash) do stash[frame] = nil end end
    ui.paintingRows = true
    if ui.homes and ui.revealSetting and not settling and not (ui.sectionFold and ui.sectionFold.heading) then
        Inspector.PreScroll(ui, cache, scroll)
    end
    -- The first row's content starts spacing.xs under the scroll area's top: the row's own pad and as much above it.
    local y = (ui.actionsHeight or 0) + ROW_PAD
    local offset, height = scroll:GetVerticalScroll(), scroll:GetHeight()
    local oldVisible = cache.visible
    cache.visible = cache.spare or {}
    cache.spare = oldVisible
    local revealAt
    -- The top of every entry, where a wheel step may land (see SnapScroll); the toolbar above the first entry is one too.
    local tops, count, entries = cache.tops or {}, 1, ui.entries
    ui.entryTops, cache.tops, tops[1] = tops, tops, 0
    local trim = ui.homes and ui.mod.id == "unitframes" and not (ui.sectionFold and ui.sectionFold.heading)
    local margin = ui.inspectedKey == "Anchor" and 128 or trim and 0 or 64
    local ahead = margin == 0 and 3 * HOME_HEAD_SLOT or 0
    local above, below = offset - margin, offset + height + margin
    -- A section that opens or closes is laid out open (PlayFold): SectionFold.Step shows its rows and moves what hangs under it.
    local fold, inside, under = ui.sectionFold, nil, nil
    if fold and fold.heading then
        fold.entries, fold.count, fold.ranges = entries, 0, fold.ranges or {}
    else fold = nil end
    local heights, revealKey = cache.heights, ui.revealSetting
    for index, entry in ipairs(entries) do
        local s = entry.setting or entry.custom
        local size = s and (heights[s.key] or s.height or s.kind == "toggle" and ROW_SINGLE or ROW_TITLED)
            or ui.homes and not ui.homes.direct and HOME_HEAD_SLOT or entry.section and HEAD_SLOT or LIST_ROW
        local top = y + (entry.block == "head" and index > 1 and entries[index - 1].setting and BLOCK_GAP or 0)
        local reveal = revealKey and Inspector.Reveals(entry, s, revealKey)
        count = count + 1
        tops[count] = y
        if reveal then revealAt = y end
        -- The home's action strip stays in the list even when the last open section closes.
        if fold and (not s or entry.custom and entry.custom.actions) then
            -- Also paint what the closing section pulls into view.
            if entry.foldParent == fold.heading then
                inside = inside or SectionFold.BeginRange(ui, fold, index, y, under)
            else
                if inside then
                    inside.last, inside.bottom = index - 1, y
                    under, below, inside = inside, below + y - inside.top, nil
                end
                if entry.heading == fold.heading then inside = SectionFold.BeginRange(ui, fold, index + 1, y + size, under) end
            end
        end
        -- Keep the next wheel step of headings ready without building off-screen controls.
        if reveal or (top + size >= above and y <= below + (not s and ahead or 0)) then
            local actual = PaintEntry(ui, entry, top, cache)
            if s then heights[s.key], size = actual, actual end
            -- A tile group lands on the revealed row inside it.
            local group = reveal and entry.custom and cache.widgets[s.key]
            if group and group.OffsetOf then revealAt = top + group:OffsetOf(revealKey) end
            if under then SectionFold.Hang(ui, cache, entry, under) end
        end
        y = top + size
    end
    if inside then inside.last, inside.bottom = #entries, y end
    for i = #tops, count + 1, -1 do tops[i] = nil end
    for frame in pairs(oldVisible) do
        if not cache.visible[frame] then frame:Hide() end
        oldVisible[frame] = nil
    end
    -- A refresh inside this paint (a resize that a row's build resolved) swapped these rows out, and could not paint the rows
    -- that replaced them while this paint ran: hide what this paint showed after the swap, forget the paint, paint the new rows.
    if ui.currentRows ~= cache then
        for frame in pairs(cache.visible) do frame:Hide() cache.visible[frame] = nil end
        cache.painted, cache.stashed = nil, nil
        ui.paintingRows = nil
        return Inspector.PaintRows(ui)
    end
    -- The end of the list is an entry top as well: pad below the last row up to the next top, so a list scrolled to its end
    -- still starts on a row's label.
    local last = y + 6
    if last > height then
        local need, pick = last - height - 0.01, nil
        for i = count, 1, -1 do
            if tops[i] < need then break end
            pick = tops[i]
        end
        if pick then last = pick + height end
    end
    if fold then
        fold.height = last
        SectionFold.Step(ui, fold)
    else
        ui.inspectorChild:SetHeight(math.max(1, last))
    end
    -- A soft reveal (a pick's section, UnitEditorHomes.Place) leaves a section already in view where it is.
    if revealAt and ui.revealSoft == revealKey and revealAt >= offset and revealAt + HEAD_SLOT <= offset + height then
        revealAt, ui.revealSetting = nil, nil
    end
    if revealAt then
        local desired = math.max(0, math.min(revealAt, last - height))
        if math.abs(desired - offset) < 1 then
            ui.revealSetting = nil
        elseif not settling then
            -- A programmatic scroll can deliver its OnVerticalScroll after the navigation call returns. The range is still the
            -- one of the list shown before: read it again, or the jump stops where that list ended.
            scroll:_msuf2RefreshScrollBar()
            scroll:SetVerticalScroll(desired)
            ui.paintingRows = nil
            Inspector.PaintRows(ui, true)
            return
        end
    end
    OffLock.PaintBody(ui)
    ui.paintingRows = nil
    -- What this paint showed, for a swap back to the view (above); a fold or a reveal still under way leaves no mark.
    local mark = cache.painted or {}
    cache.painted = mark
    -- A reason link can appear, disappear or wrap differently for the same entries in another focus.
    mark.focus = ui.inspectedKey
    mark.entries = not fold and not ui.revealSetting and entries or nil
    mark.offset, mark.height, mark.stamp, mark.width = scroll:GetVerticalScroll(), height, ui.controlRevision, ui.inspectWidth
    mark.off, mark.frameOff, mark.actions, mark.child = ui.partOffNow, ui.frameOff, ui.actionsHeight, ui.inspectorChild:GetHeight()
    mark.tops, mark.buttons, mark.soft = tops, ui.homeActionButtons, soft
    SyncScrollRange(ui)
end
local function ActionClick(button) if button.action then button.action.click(button) end end
-- Both states are made together, so the first switch to a part in the other state does not pay for a button.
local function NewTurnOn(ui, canToggle)
    local buttons = {}
    for _, enabled in ipairs({ true, false }) do
        local button = Panels.Button(ui.inspectorChild, "", function(self)
            if not M.BlockCombatAction() then SetPart(ui, self.part, nil, true, ui.inspectorMode) end
        end)
        T.SetTranslatedText(button._msuf2Label, Tr("Turn on"))
        button:SetEnabled(enabled)
        button:Hide()
        buttons[enabled] = button
    end
    ui.turnOnButtons = buttons
    return buttons[canToggle]
end
-- A part without actions walks this one table at every paint; nothing ever writes it.
local NO_ACTIONS = {}
-- Offer the same destination from contextually related parts. Keep the setting and reset in their original part.
local function OpenRelated(ui, key, field)
    local row = field and M.UnitEditorRows.PartField(ui.partByKey[key], field)
    if row and ui:Reveal(ui.scope, key, row) then
        M.EditorPilot.Flash(ui.unitEditorWidgets and ui.unitEditorWidgets[row.key])
        return
    end
    local size = key == "Whole frame" or key == "Member frame"
    if ui:SelectPart(key, size, nil, "basics") and size then
        if ui.scope == "priority" then
            local width = M.UnitEditorRows.PartField(ui.partByKey[key], "width")
            local slider = width and ui.unitEditorWidgets[width.key]
            local edit = slider and slider.editBox
            if edit and edit:IsVisible() and edit:IsEnabled() then
                edit:SetFocus()
                edit:HighlightText()
            end
        else
            M.PreviewSelectionBar.FocusFrameSize(ui.unitBox or ui.groupBox)
        end
    end
end
function Panels.RelatedAction(ui, key, field, label)
    local dest = ui.partByKey[key]
    if not dest then return end
    local links, id = ui.relatedActions, field or key
    if not links then links = {} ui.relatedActions = links end
    if not links[id] then
        links[id] = { label = label or ui.mod.adapter.PartLabel(dest, ui.scope),
            click = function() M.NavigateMenu(OpenRelated, ui, key, field) end }
    end
    return links[id]
end
-- The part's actions: its adapter's, and the colors palette of a part whose adapter names none. They are known before the rows
-- are listed: a color a palette sets now (the second result names the palette's colors) is not listed a second time as a row.
local function PartActions(ui, part, built)
    local hook = ui.mod.adapter.Actions
    local actions = hook and hook(part, ui.scope, ui)
    if ui.scope ~= "all frames" and (ui.mod.id == "unitframes" or ui.mod.id == "groupframes") then
        local unit = ui.mod.id == "unitframes"
        local related
        if part.key == "Health" then related = Panels.RelatedAction(ui, "Opacity", "hpBarAlpha", "Health bar opacity")
        elseif unit and part.key == "Power" then related = Panels.RelatedAction(ui, "Opacity", "powerBarAlpha", "Power bar opacity")
        elseif unit and (part.key == "Whole frame" or part.key == "Anchor") then
            related = Panels.RelatedAction(ui, "Stack spacing")
        elseif part.key == "Text settings" then
            related = Panels.RelatedAction(ui, unit and "Name and texts" or "Name", "nameFontSize", "Name font size")
        end
        local size = (part.key == "Health" or part.key == "Anchor" or part.key == "Whole group")
            and Panels.RelatedAction(ui, unit and "Whole frame" or "Member frame", nil, "Width & height")
        if related or size then
            actions = actions or {}
            if related then actions[#actions + 1] = related end
            if size then actions[#actions + 1] = size end
        end
    end
    local hasPalette, colors
    for _, action in ipairs(actions or NO_ACTIONS) do
        hasPalette, colors = hasPalette or action.palette, action.colors or colors
    end
    local palette
    if not hasPalette then
        -- A default palette has the same lifetime as the rows that use its colors.
        if built and built.palette ~= nil then palette = built.palette
        else palette = M.EditorRows.PartPalette(ui, part) or false end
        if palette then
            actions = actions or {}
            actions[#actions + 1], colors = palette, palette.colors
        end
    end
    return actions, colors, palette
end
-- The jump map includes waiting colors. Only the usable ones in ui.inPalette become picker targets.
local function HeaderColors(ui, button, action, enabled)
    local dots = ui.inPalette and ui.inPalette.dots
    if dots then
        for row in pairs(dots) do dots[row] = button end
        ui.colorDots = dots
        if action.targets and not ui.inPalette[1] then enabled = false end
    end
    if not enabled then
        button.reason = ui.partOffNow and M.Format("%s is off.", Tr(PartLabel(ui, ui.partOffTarget)))
            or "None of these colors is in use with the current settings."
    end
    return enabled
end
function Panels.ActionTooltip(b)
    if not b.action.tip or b._msuf2ActionTipHooked then return end
    b._msuf2ActionTipHooked = true
    M.AddTooltip(b, function(self) return self.action and self.action.tip and self.action.tip[1] end,
        function(self) return self.action and self.action.tip and self.action.tip[2] end,
        { hook = true, enabled = function(self) return self.action and self.action.tip ~= nil end })
end
local function Actions(ui, part, actions)
    local buttons = ui.actionButtons or {}
    ui.actionButtons, ui.headingActions, ui.headerPalette, ui.colorDots = buttons, nil, nil, nil
    -- A part whose own list switch is off says so once, in place of a reason line on every greyed row (Rows.NeedsText). The hook may
    -- hand back a table it keeps across paints (the group editor's status text), so the off note is held in locals, never written to it.
    local noteText, noteKey, tone = actions and actions.note
    if noteText then noteKey, tone = actions.noteKey, actions.tone end
    local off = part.presence and not noteText and M.UnitEditorRows.PartOff(ui, part)
    if off then
        -- The words depend on the part and its scope only (the locale is fixed for the session).
        if part.offNoteScope ~= ui.scope then
            part.offNote, part.offNoteScope = M.Format("%s is off.", Tr(PartLabel(ui, part))), ui.scope
        end
        noteText, noteKey = part.offNote, part
    end
    -- Read once for all buttons: the rows' left edge, the buttons' gap and line, and the width they and the note share.
    local inset, gap, line, room = ROW_INSET, InspectorLayout.actionGap, InspectorLayout.actionLine, ui.inspectWidth
    local x, y, toolbar = inset, gap, false
    local bar = ui.actionsBar
    -- A turned-off frame leaves only its own switch live: every button waits for it, the "Turn on" of the frame itself apart.
    local locked
    if off or actions and actions[1] then locked = FrameOff(ui) end
    if noteText then
        -- An off part keeps its own line (noteKey), so a switch between two of them only shows one and hides the other.
        local lines, key = ui.noteLines, noteKey or "shared"
        if not lines then lines = {} ui.noteLines = lines end
        local note = lines[key]
        if not note then
            note = Title(ui.inspectorChild, "")
            lines[key] = note
        end
        if ui.actionsNote and ui.actionsNote ~= note then ui.actionsNote:Hide() end
        ui.actionsNote = note
        -- Laid out once per text, width and tone.
        if note.laidText ~= noteText or note.laidWidth ~= room or note.laidTone ~= tone then
            -- A toned note (a warning) carries a bar at its left, so it does not read as one more link line.
            local indent = tone and Row.indent or 0
            note:SetPoint("TOPLEFT", ui.inspectorChild, "TOPLEFT", inset + indent, -gap)
            note:SetWidth(room - indent)
            note:SetWordWrap(true)
            T.SetTranslatedText(note, Tr(noteText))
            Panels.TintLabel(note, nil, tone)
            note.laidText, note.laidWidth, note.laidTone = noteText, room, tone
            note.laidHeight = math.ceil(note:GetStringHeight() or 0)
        end
        note:Show()
        local height = note.laidHeight
        y = gap + height + Space.sm
        if tone then
            if not bar then
                bar = Pixel(ui.inspectorChild:CreateTexture(nil, "ARTWORK"))
                bar:SetPoint("TOPLEFT", ui.inspectorChild, "TOPLEFT", inset, -gap)
                bar:SetWidth(2)
                ui.actionsBar = bar
            end
            local c = T.colors[tone]
            bar:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
            bar:SetHeight(height)
            bar:Show()
        end
    elseif ui.actionsNote then ui.actionsNote:Hide() end
    if bar and not (noteText and tone) then bar:Hide() end
    for i, action in ipairs(actions or NO_ACTIONS) do
        local b = buttons[i] or Panels.Button(ui.inspectorChild, "", ActionClick)
        buttons[i] = b
        b.action = action
        local home = action.header and ui.inspector or ui.inspectorChild
        if b:GetParent() ~= home then b:SetParent(home) end
        Lit(b, action.active and action.active() or false)
        -- The locale is fixed for the session, so a button that keeps its label keeps its text.
        if b.labelOf ~= action.label then b.labelOf = action.label T.SetTranslatedText(b._msuf2Label, Tr(action.label)) end
        if action.palette and not b._msuf2ThreeDotTextures then
            M.Widgets.StyleColorActionButton(b)
            M.AddTooltip(b, function(self) return self.action.label end, function(self) return self.reason end, {
                hook = true, enabled = function(self) return self.action and self.action.palette end })
        end
        Panels.ActionTooltip(b)
        if b._msuf2ThreeDotTextures then
            for _, dot in ipairs(b._msuf2ThreeDotTextures) do dot:SetShown(action.palette == true) end
            b._msuf2Label._msuf2AlwaysHidden = action.palette
            b._msuf2Label:SetShown(not action.palette)
        end
        -- An outline color the palette lists in place of its row keeps that row's gear, beside the button.
        if action.colors or b._msuf2OutlineGear then M.PaletteOutlineGear(b, action.colors and ui.inPalette) end
        local width = action.palette and 36 or T.MeasureButtonWidth(b, 44, room)
        b:SetWidth(width)
        local headerLocked = action.header and ui.partOffNow or locked
        local enabled = not headerLocked and action.enabled ~= false and (type(action.enabled) ~= "function" or action.enabled()) and true or false
        b.reason = nil
        if ui.scope == "all frames" and W.IsColorAction(action) then enabled = HeaderColors(ui, b, action, enabled) end
        if b._msuf2Enabled ~= enabled then b:SetEnabled(enabled) end
        OffLock.SyncAction(b, ui, action.header, locked)
        if action.advancedOnly and ui.inspectorMode == "basics" and ui.basicButton:IsShown() then
            b:Hide()
        elseif action.header then
            b:Show()
            ui.headerPalette = b
        elseif action.heading then
            ui.headingActions = ui.headingActions or {}
            ui.headingActions[action.heading] = b
            b:Hide()
        else
            if x > inset and x + width > room then x, y = inset, y + line end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", ui.inspectorChild, "TOPLEFT", x, -y)
            b:Show()
            x, toolbar = x + width + gap, true
        end
    end
    for i = #(actions or NO_ACTIONS) + 1, #buttons do buttons[i]:Hide() end
    -- "Turn on" is not an action slot, and one button per enabled state: a button whose state flips between two parts repaints its
    -- gradient on every flip, so a part switch only shows one and hides the other.
    if off or ui.turnOnButton then
        local canToggle = off and M.UnitEditorRows.CanTurnOn(ui, part)
        local turnOn = off and (ui.turnOnButtons and ui.turnOnButtons[canToggle] or NewTurnOn(ui, canToggle)) or nil
        if ui.turnOnButton and ui.turnOnButton ~= turnOn then ui.turnOnButton:Hide() end
        ui.turnOnButton = turnOn
        if turnOn then
            turnOn.part = part
            if turnOn.fitWidth ~= room then
                turnOn.fitWidth = room
                turnOn:SetWidth(T.MeasureButtonWidth(turnOn, 44, room))
            end
            local width = turnOn:GetWidth()
            if x > inset and x + width > room then x, y = inset, y + line end
            if turnOn.atX ~= x or turnOn.atY ~= y then
                turnOn.atX, turnOn.atY = x, y
                turnOn:ClearAllPoints()
                turnOn:SetPoint("TOPLEFT", ui.inspectorChild, "TOPLEFT", x, -y)
            end
            local lock = locked and part.key ~= ui.mod.spec.global or false
            if lock ~= (turnOn.coverOn or false) then M.UnitEditorRows.FrameCover(turnOn, turnOn, ui, lock) end
            turnOn:Show()
            toolbar = true
        end
    end
    -- Where the rows start (PaintRows): spacing.sm under the buttons or the note, less the pads above the first row's content.
    ui.actionsHeight = toolbar and y + line or noteText and y - gap or 0
end
local MAX_RESET_TOOLTIP_ITEMS = 10
local function ResetItems(ui)
    local api, part = ui and ui.mod.adapter.ResetPart, ui and ui.partByKey[ui.inspectedKey]
    if not (api and part and api.List) or (not part.outsideFrame and FrameOff(ui)) then return nil end
    return api.List(ui, part)
end
local function ResetTooltipTitle() return "Reset to default" end
local function ResetTooltipBody(button)
    local items = ResetItems(button.ui)
    if not (items and #items > 0) then return nil end
    local lines = {}
    local shown = math.min(#items, MAX_RESET_TOOLTIP_ITEMS)
    for i = 1, shown do lines[i] = "- " .. items[i].label end
    if #items > shown then lines[shown + 1] = M.Format("and %d more", #items - shown) end
    return table.concat(lines, "\n")
end
local function ClearResetHover(ui)
    local tracked = ui and ui._msufResetHoverFrames
    if not tracked then return end
    for frame in pairs(tracked) do
        if frame._msufResetHoverFill then frame._msufResetHoverFill:Hide() end
        tracked[frame] = nil
    end
end
local function MarkResetHover(ui, frame, isHeader)
    local tracked = ui._msufResetHoverFrames
    if not tracked then
        tracked = {}
        ui._msufResetHoverFrames = tracked
    end
    if tracked[frame] then return end
    tracked[frame] = true
    local fill = frame._msufResetHoverFill
    if not fill then
        fill = Pixel(frame:CreateTexture(nil, "BACKGROUND"))
        if isHeader then
            fill:SetAllPoints(frame)
        else
            fill:SetPoint("TOPLEFT", frame, "TOPLEFT", -4, 0)
            fill:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 4, 0)
        end
        frame._msufResetHoverFill = fill
    end
    local c = T.colors.warning or T.colors.accent
    fill:SetColorTexture(c[1], c[2], c[3], isHeader and 0.14 or 0.16)
    fill:Show()
end
local function SettingSectionHeading(ui, part, item)
    local s = item.setting
    if ui.homes and s then
        local section = M.UnitEditorHomes.SectionOf(ui.homes, part, s)
        if section then return section.id end
    end
    local block = s and part and part.blockOf and part.blockOf[s]
    if block and block.title then return block.title end
    if ui.basicButton:IsShown() and not part.keepHeadings and s and s.basicRank then return nil end
    if s and s.color then return "Colors" end
    return item.group or "Other settings"
end
local function ShowResetHover(button)
    local ui = button.ui
    ClearResetHover(ui)
    local cache, part = ui and ui.currentRows, ui and ui.partByKey[ui.inspectedKey]
    local items = ResetItems(ui)
    if not (cache and part and items and #items > 0) then return end
    local widgets, visible, disclosures = cache.widgets, cache.visible, cache.disclosures
    for i = 1, #items do
        local item = items[i]
        local row = widgets and widgets[item.key]
        if row and visible and visible[row] and row:IsShown() then
            MarkResetHover(ui, row, false)
        elseif disclosures and visible then
            local heading = SettingSectionHeading(ui, part, item)
            local header = heading and disclosures[heading]
            if header and visible[header] and header:IsShown() and header.entry and header.entry.disclosure and not header.entry.expanded then
                MarkResetHover(ui, header, true)
            end
        end
    end
end
local function ResetLeave(button) ClearResetHover(button.ui) end
local function ResetClick(button)
    local ui = button.ui
    ClearResetHover(ui)
    local api, part = ui.mod.adapter.ResetPart, ui.partByKey[ui.inspectedKey]
    if api and part then api.Prompt(ui, part) end
end
function Inspector.RefreshReset(ui)
    local api, part = ui.mod.adapter.ResetPart, ui.partByKey[ui.inspectedKey]
    -- A turned-off frame resets nothing (its rows refuse every write), so the button is not offered; a part outside the frame keeps it.
    -- A count the adapter reads on a later frame (Pending) is painted by the adapter then.
    local changed = api and part and not (FrameOff(ui) and not part.outsideFrame) and not (api.Pending and api.Pending(ui))
        and api.Count(ui, part) or 0
    if changed == 0 then
        ClearResetHover(ui)
        if ui.resetPart then ui.resetPart:Hide() end
        LayoutInspectorHeader(ui)
        return
    end
    if not ui.resetPart then
        local button = Panels.Button(ui.inspector, "", ResetClick)
        button.ui = ui
        button:SetPoint("TOPRIGHT", ui.inspector, "TOPRIGHT", -Space.sm, -Space.sm)
        button._msuf2Label:SetWordWrap(false)
        T.SetTranslatedText(button._msuf2Label, M.Tr("Reset"))
        T.FitButtonWidth(button, 60, 120)
        M.AddTooltip(button, ResetTooltipTitle, ResetTooltipBody, { hook = true })
        button:HookScript("OnEnter", ShowResetHover)
        button:HookScript("OnLeave", ResetLeave)
        button:HookScript("OnHide", ResetLeave)
        ui.resetPart = button
    end
    local button = ui.resetPart
    local fontKey = button._msuf2Label._msuf2AppliedFontKey
    if button._msufResetFitFont ~= fontKey then
        T.FitButtonWidth(button, 60, 120)
        button._msufResetFitFont = fontKey
    end
    button.count = changed
    button:Show()
    LayoutInspectorHeader(ui)
end
-- Rows whose place is a handle of the preview are listed by what that preview shows, which no refresh announces.
function Inspector.FollowsPreview(ui, part)
    local adapter = ui.mod.adapter
    if not adapter.PreviewField or adapter.PreviewBound and not adapter.PreviewBound(ui) then return false end
    local has = part._msufHasGeometry
    if has == nil then
        has = false
        for _, setting in ipairs(part.settings or {}) do
            if setting.geometry then has = true break end
        end
        part._msufHasGeometry = has
    end
    return has
end
-- The part reset and the rows under it: rows start directly under the last visible header row.
function Inspector.PaintReset(ui)
    Inspector.RefreshReset(ui)
    local more = ui.scope ~= "all frames" and ui.inspectorMode == "basics" and ui.allButton:IsShown()
    if more and not ui.moreButton then
        ui.moreButton = M.EditorShell.MoreButton(ui.inspector, function()
            M.NavigateMenu(Mode, ui, "all", true)
        end)
        M.AddTooltip(ui.moreButton, "More in Full list", function()
            local current = ui.partByKey[ui.inspectedKey]
            if current and (current.auraLane or current.lane) then return M.Tr("Decimals, spacing, growth, filters and layers") end
        end, { hook = true })
        ui.moreButton:Hide()
    end
    local moved = ui.moreButton and ui.moreButton:IsShown() ~= more
    if moved then ui.moreButton:SetShown(more) end
    if ui.previewFootHint then
        local part = ui.partByKey and ui.partByKey[ui.inspectedKey]
        local key = part and part.key
        local size = key == "Whole frame" and ui.scope ~= "all frames" and M.UnitPage.FrameEnabled(ui.scope)
            or key == "Member frame" and ui.scope ~= "priority" and ui.groupBox and ui.groupBox:IsVisible()
                and M.EditorSpecs.FrameOn("gf_" .. ui.scope, ui)
        -- Only frame size has W/H fields. Other parts may expose just X/Y
        -- and the selection bar already identifies Edit Mode when relevant.
        local slots = key == "HP Text" or key == "Power Text" or key == "Health text" or key == "Power text"
        local showHint = not ui.homes and size or slots and Inspector.FollowsPreview(ui, part)
        if showHint then
            -- A preset can move the Center slot to either edge without changing its name.
            local hint = size and "Width (W) and height (H) below the preview."
                or "Center is a slot. Drag text in the preview."
            if ui.previewHintKey ~= hint then
                ui.previewHintKey = hint
                T.SetTranslatedText(ui.previewFootHint, Tr(hint))
            end
        end
        if ui.previewHintShown ~= showHint then
            ui.previewHintShown = showHint
            ui.previewFootHint:SetShown(showHint)
            moved = true
        end
    end
    if moved then AnchorInspectorPanel(ui) end
end
-- Whatever re-reads the saved state (a refresh, a scope change, the page showing again) ends the entries kept for the parts.
function Inspector.Invalidate(ui) ui.entriesEpoch = (ui.entriesEpoch or 0) + 1 end
-- A part picked again lists the entries it listed last time: the build's marks on the tab buttons are replayed. A revealed or
-- inspected setting, and a part whose rows follow the preview (geometry), always build anew. A menu data change no refresh reached
-- (the Suite loading after the menu, a write that only marks the menu dirty) ends them too. The colors the part's palette sets
-- (ui.inPalette, of the palette's `colors`) follow the same saved state: they are asked with the build and kept with the entries.
local function PartEntries(ui, part, cache)
    local mode, epoch, built, rev = ui.inspectorMode, ui.entriesEpoch or 0, cache.built, M._msuf2MenuDataRevision
    local plain = not (ui.revealSetting or ui.inspectedSetting)
    if not (plain and built and built.part == part and built.epoch == epoch and built.mode == mode and built.rev == rev) then built = nil end
    local actions, colors, palette = PartActions(ui, part, built)
    if built then
        ui.inspectorMode, ui.inPalette = built.shownMode, built.offered
        ui.basicButton:SetShown(built.basic)
        ui.allButton:SetShown(built.all)
        if ui.layerButton then ui.layerButton:SetShown(built.layer) end
        if built.total then Panels.AllCount(ui, built.total) end
        return built.entries, actions
    end
    local offered = colors and M.EditorRows.InPalette(ui, colors, ui.scope == "all frames" and {} or nil) or nil
    ui.inPalette = offered
    local entries = BuildEntries(ui, part, mode)
    cache.built = nil
    if plain and not Inspector.FollowsPreview(ui, part) then
        cache.built = { part = part, epoch = epoch, rev = rev, mode = mode, entries = entries, offered = offered,
            palette = palette, shownMode = ui.inspectorMode,
            basic = ui.basicButton:IsShown(), all = ui.allButton:IsShown(),
            layer = ui.layerButton and ui.layerButton:IsShown() or false, total = ui.allButton._msuf2AllTotal }
    end
    return entries, actions
end
-- The rows shown change to another part, home, scope or width: a section still moving belongs to the rows that are left, and its
-- fold ends there. Those rows are listed anew when they come back, and the rows shown now list their own sections at rest.
function Inspector.SwapRows(ui, cache)
    if ui.currentRows == cache then return end
    local fold = ui.sectionFold
    if fold and fold.heading then
        fold.heading = nil
        fold.driver:Stop()
        if ui.currentRows then ui.currentRows.built = nil end
    end
    -- The rows that leave are kept as they were painted: a swap back to the same view shows them again (Inspector.PaintRows).
    local old = ui.currentRows
    if old then
        local stash = old.stashed or {}
        for frame in pairs(old.visible) do frame:Hide() old.visible[frame], stash[frame] = nil, true end
        old.stashed = stash
    end
    if ui.hiddenPreviews then StopHiddenPreviews(ui, ui.inspectedKey, ui.scope) end
end
function Inspector.HideActions(ui)
    for _, button in ipairs(ui.actionButtons or NO_ACTIONS) do button:Hide() end
    if ui.actionsNote then ui.actionsNote:Hide() end
    if ui.actionsBar then ui.actionsBar:Hide() end
    if ui.turnOnButton then ui.turnOnButton:Hide() end
    ui.headingActions, ui.headerPalette, ui.actionsHeight, ui.inPalette = nil, nil, 0, nil
end
-- A unit frame shows a whole home (UnitEditorHomes): its title, its tabs and sections, the focused part's reset and layer button.
-- Only a turned-off frame locks the whole column. A row of a part that is off waits for that part's switch (UnitEditorHomes'
-- offPart), so the tabs and the parts that stay on keep working while the home's own part is off.
function Inspector.RefreshHome(ui, part, width)
    local Homes = M.UnitEditorHomes
    local home = ui.homes.byKey[ui.homeKey] or ui.homes.primary[part]
    ui.homeKey = home.key
    ui.homeWrite = Homes.WriteStamp()
    local wasOff = ui.homeOffNow and ui.shownPart == part
    local homeOff, target = OffLock.State(ui, home.switchPart)
    ui.homeOffNow, ui.partOffNow, ui.partOffTarget = homeOff, FrameOff(ui) and true or false, target
    -- The part in focus turned on again from its own row or heading (a home holds parts with switches of their own): the preview
    -- shows it, as after its list switch.
    local focusWasOff, offBefore = ui.focusOffPart == part, ui.focusOffPart
    ui.focusOffPart = part.presence and M.UnitEditorRows.PartOff(ui, part) and part or nil
    if wasOff and not homeOff or focusWasOff and not ui.focusOffPart then M.EditorPreview.AfterEnable(ui, part) end
    T.SetTranslatedText(ui.partTitle, Tr(home.label))
    Homes.PaintScope(ui, part)
    -- All frames' steps name the frames the part in focus reaches under the page title, as its parts list did.
    if ui.scope == "all frames" and ui.headerSubtitle then
        local applies = ui.mod.adapter.AppliesTo and ui.mod.adapter.AppliesTo(part, ui.scope, ui.inspectedSetting)
        T.SetTranslatedText(ui.headerSubtitle, Tr(applies or "All supported frames"))
    end
    ui.scopeBadge:Hide()
    ui.basicButton:Hide()
    ui.allButton:Hide()
    ui.inspectorMode = "all"
    local view, tab = Homes.View(ui, home)
    if ui.refreshEditorControls or ui.shownView ~= view or ui.inspectWidth ~= width or ui.shownPart ~= part or ui.homeOpened then
        local rebuild = ui.refreshEditorControls or ui.shownView ~= view or ui.inspectWidth ~= width or ui.homeOpened
        ui.homeOpened = nil
        if ui.refreshEditorControls then Inspector.Invalidate(ui) end
        ui.refreshEditorControls = nil
        if rebuild then
            local cache = RowsForPart(ui, part, width, home)
            Inspector.SwapRows(ui, cache)
            ui.shownView, ui.inspectWidth, ui.currentRows = view, width, cache
            Inspector.HideActions(ui)
            ui.entries = Homes.Entries(ui, home, cache, view, tab)
        end
        -- The focus left a part inside the same home: its scrolled-out preview ends as if the rows had swapped.
        if ui.hiddenPreviews then StopHiddenPreviews(ui, ui.inspectedKey, ui.scope) end
        ui.shownPart, ui.shownMode = part, "all"
        -- Rows that show the part in focus (the Status icons' tiles) follow it. A row that moved, or an off note that comes or goes
        -- with the focus (the action strip's), needs a paint that measures again: no cached repaint.
        local moved = false
        for row in pairs(ui.focusRows or {}) do
            if row:IsVisible() and row.Follow and row:Follow(ui.inspectedKey) then moved = true end
        end
        if not rebuild and ui.currentRows and (moved or offBefore or ui.focusOffPart) then ui.currentRows.painted = nil end
        Inspector.UnitLayerButton(ui, part)
        UpdateDisclosure(ui)
        Inspector.PaintReset(ui)
    end
    OffLock.SyncLayer(ui)
    if ui.layerButton then Lit(ui.layerButton, false) end
    Inspector.PaintRows(ui)
    local jump = ui.pendingSearchHit
    if jump and ui.body:IsVisible() then
        ui.pendingSearchHit = nil
        jump()
    end
end
function Inspector.Refresh(ui)
    if not (ui.columns and ui.inspectorPanel) then return end
    if ui.auraListEntry then
        ui.inspector:Hide()
        return
    end
    local part = ui.partByKey[ui.inspectedKey]
    local column = ui.columns.inspector
    local width = column >= 432 and 402 or column >= 400 and 370 or column >= 360 and 330 or 290
    ui.inspector:SetShown(part ~= nil)
    if not part then
        if ui.offPartCover then ui.offPartCover:Hide() end
        HideVisible(ui.currentRows)
        return
    end
    if ui.homes then return Inspector.RefreshHome(ui, part, width) end
    local wasOff = ui.partOffNow and ui.partOffTarget == part and ui.shownPart == part
    ui.partOffNow, ui.partOffTarget = OffLock.State(ui, part)
    -- Undo/redo can restore the inspected part without clicking its switch.
    if wasOff and not ui.partOffNow then M.EditorPreview.AfterEnable(ui, part) end
    if ui.scopeLine then ui.scopeLine:SetText("") end
    local scopeLabels = ui.mod.spec.scopeLabels
    local scope = type(scopeLabels) == "function" and scopeLabels(ui.scope) or scopeLabels and scopeLabels[ui.scope] or ui.scope
    local path = Tr(PartLabel(ui, part))
    if part.sidebarParent then path = Tr(PartLabel(ui, ui.partByKey[part.sidebarParent])) .. "  ›  " .. path end
    local setting = ui.inspectedSetting
    if setting and setting.textSlot and setting.detailGroup then path = path .. "  ›  " .. Tr(setting.detailGroup) end
    T.SetTranslatedText(ui.partTitle, Tr(scope) .. "  ›  " .. path)
    local applies = ui.mod.adapter.AppliesTo and ui.mod.adapter.AppliesTo(part, ui.scope, ui.inspectedSetting)
    if ui.scope == "all frames" and ui.headerSubtitle then
        T.SetTranslatedText(ui.headerSubtitle, Tr(applies or "All supported frames"))
        applies = nil
    end
    local showBadge = applies ~= nil and applies ~= "" and applies ~= scope and Tr(applies) ~= Tr(scope)
    local badge = ui.scopeBadge
    local badgeChanged = (badge:IsShown() == true) ~= showBadge
    badge:SetShown(showBadge)
    if showBadge and (badge.applies ~= applies or badge.column ~= column) then
        local badgeText = Tr("Applies to: %s"):format(Tr(applies))
        T.SetTranslatedText(badge.label, badgeText)
        badge:SetWidth(math.min(column - 2 * Space.sm, T.MeasureTabWidth(badgeText, 72, badge.label)))
        badge.applies, badge.column = applies, column
    end
    local refresh = ui.refreshEditorControls
    if refresh or ui.shownPart ~= part or ui.inspectWidth ~= width or ui.shownMode ~= ui.inspectorMode then
        if refresh then Inspector.Invalidate(ui) end
        ui.refreshEditorControls = nil
        local cache = RowsForPart(ui, part, width)
        Inspector.SwapRows(ui, cache)
        ui.shownPart, ui.shownView, ui.inspectWidth, ui.currentRows = part, nil, width, cache
        local actions
        ui.entries, actions = PartEntries(ui, part, cache)
        ui.shownMode = ui.inspectorMode
        UpdateDisclosure(ui)
        Actions(ui, part, actions)
        Inspector.PaintReset(ui)
    elseif badgeChanged then
        LayoutInspectorHeader(ui)
    end
    OffLock.SyncLayer(ui)
    Lit(ui.basicButton, ui.inspectorMode == "basics")
    Lit(ui.allButton, ui.inspectorMode == "all")
    if ui.layerButton then Lit(ui.layerButton, ui.inspectorMode == "layer") end
    Inspector.PaintRows(ui)
end
