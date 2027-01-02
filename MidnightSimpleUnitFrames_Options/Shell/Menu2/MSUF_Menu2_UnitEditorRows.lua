local _, MSUF = ...
local M = MSUF.MSUF2
local W, Row = M.Widgets, M.Theme.editorRow
local Rows = {}
M.UnitEditorRows = Rows

-- A row call sets editor state that no code keeps across frames: a scope field here, the aura view and read profile
-- (UnitEditorAuraRows), a saved key read as absent (UnitEditorReset). A call that raises leaves it set, so each call
-- shows this guard's frame, once per frame with one test, and on the next frame the frame puts back what a raising
-- call left and hides again.
local Guard, FIELDS = { on = false }, {}
local function Heal(frame)
    Guard.on = false
    frame:Hide()
    for i = 1, #FIELDS do M[FIELDS[i]] = nil end
    M.UnitEditorReset.Heal()
    M.UnitEditorAuraRows.Heal()
end
function Guard.Watch()
    local frame = Guard.frame
    if not frame then
        -- Parentless, so hiding the UI cannot stop its OnUpdate.
        frame = CreateFrame("Frame")
        frame:Hide()
        frame:SetScript("OnUpdate", Heal)
        -- A logout in the frame of a raise comes before that OnUpdate: heal there too, before the profile is saved.
        MSUF.Lifecycle.AddLogoutHeal(function() if Guard.on then Heal(frame) end end)
        -- Combat/menu quiesce heals synchronously so this parentless OnUpdate never runs in combat.
        if M.MenuRuntime and M.MenuRuntime.SetQuiesceSettler then
            M.MenuRuntime:SetQuiesceSettler("unit-editor-guard", function()
                if Guard.on then Heal(frame) end
            end)
        end
        Guard.frame = frame
    end
    Guard.on = true
    frame:Show()
end
Rows.Guard = Guard

local function ScopedInvoker(field, scope)
    if not field then return end
    -- Listed by number as well, so the guard's frame clears the fields without an iterator call.
    if not FIELDS[field] then
        FIELDS[field] = true
        FIELDS[#FIELDS + 1] = field
    end
    return function(fn, ...)
        local previous = M[field]
        M[field] = scope
        if not Guard.on then Guard.Watch() end
        local a, b, c, d = fn(...)
        M[field] = previous
        return a, b, c, d
    end
end

Rows.ScopedInvoker = ScopedInvoker

-- Resolve on click. Cached links outlive a unit tab, but row objects belong to one scope.
function Rows.PartField(part, field)
    if not part then return end
    for _, row in ipairs(part.settings) do
        if row.savedKey and row.savedKey:match("([^.]+)$") == field and not row.editorTwin then return row end
    end
end

function Rows.SlotLabel(slot, label)
    local side = slot == "left" and "Left" or slot == "right" and "Right" or "Center"
    -- The dropdown changes what is displayed. The slider beside it only changes font size.
    if label == "HP value" or label == "Power value" then
        return M.Format("%s - %s / %% / %s", M.Tr(side), M.Tr(label), M.Tr("None"))
    end
    return M.Format("%s - %s", M.Tr(side), M.Tr(label))
end

function Rows.AddTextSlots(part, setting)
    if not setting.control:match("%.text%.%a+%.slot%.") or not setting.savedKey:find("Center", 1, true) then return end
    local label = setting.control:match("%.slot%.size$") and "Font size" or setting.label
    for _, name in ipairs({ "Left", "Right", "Center" }) do
        local row = setting
        if name ~= "Center" then
            row = {}
            for k, v in pairs(setting) do row[k] = v end
            row.savedKey = setting.savedKey:gsub("Center", name, 1)
            row.key = setting.key .. "/" .. name
            part.settings[#part.settings + 1] = row
        end
        row.textSlot = name:lower()
        row.label = Rows.SlotLabel(row.textSlot, label)
        row.localizedLabel = true
    end
end

-- A context-color shortcut row (the page's three-dot button): the row's name with the painter button at its right edge.
function Rows.StylePainterButton(holder, button, label, options)
    W.StyleColorActionButton(button)
    -- Name and button stand in the middle of the row's line, as a color row's label and swatch do.
    button:ClearAllPoints()
    button:SetPoint("RIGHT", holder, "TOPRIGHT", 0, -Row.single / 2)
    button:SetSize(36, M.Theme.controlHeights.button)
    local title = M.Theme.Font(holder, "GameFontNormal", label, M.Theme.colors.text, "body")
    title:SetPoint("LEFT", holder, "TOPLEFT", 0, -Row.single / 2)
    title:SetPoint("RIGHT", button, "LEFT", -M.Theme.spacing.sm, 0)
    title:SetJustifyH("LEFT")
    M.AddTooltip(button, options.title or label, nil, { hook = true })
end
-- Opens the painter with the targets the row's options name, every function of a target wrapped by the editor's guard
-- (Guard(fn, writes) is told which ones write).
function Rows.OpenPainter(holder, options, Guard)
    local targets = {}
    for i, t in ipairs(options.getTargets()) do
        local dest = {}
        for field, value in pairs(t) do
            local writes = field == "set" or field == "setRGB" or field == "setColorMode" or field == "restoreState"
            dest[field] = type(value) == "function" and Guard(value, writes, field == "restoreState") or value
        end
        targets[i] = dest
    end
    return W.OpenContextColors(holder, options, targets)
end

-- Who may write a row: an owner flag asks the part's override state, an opacity control the Opacity switch.
function Rows.CanWrite(setting, scope)
    if setting.opacityControl then
        local group = scope:match("^gf_(.+)$")
        if group then return function() return M.GroupPage.Bool(group, "opacityEnabled", true) end end
        return function() return M.UnitPage.ReadBool(scope, "opacityEnabled", true) end
    end
    return setting.ownerFlag and function() return M.UnitEditorOverrides and M.UnitEditorOverrides.CanEdit(scope, setting) end
end
-- Whether the part's own switch reads off, and whether its click could turn it on (Rows.CanTurnOn), read once per control revision
-- and scope: a write bumps the revision (RefreshSelection, SetPart), so the greyed rows of a refresh and the actions note do not
-- each read it again.
function Rows.PartOff(ui, part)
    if part.offScope ~= ui.scope or part.offRevision ~= ui.controlRevision then
        local read = part.presence and ui.mod.adapter.Presence
        part.off, part.canToggle = read and read(part, ui.scope) == false or false, nil
        part.offScope, part.offRevision = ui.scope, ui.controlRevision
    end
    return part.off
end
function Rows.CanTurnOn(ui, part)
    if part.canToggle == nil then
        local adapter = ui.mod.adapter
        part.canToggle = (not adapter.CanToggle or adapter.CanToggle(part, ui.scope)) and true or false
    end
    return part.canToggle
end
-- A row no page reason speaks for waits for its part's own switch (the list checkbox) while that switch is off.
function Rows.PartSwitchReason(ui, scope, setting)
    -- A home lists rows of several parts: each waits for its own part's switch.
    local part = ui.homeRowPart and ui.homeRowPart[setting] or ui.partByKey[ui.inspectedKey]
    local switch = part.presence
    if not switch or switch == setting or setting.outsidePart or not Rows.PartOff(ui, part) then return end
    -- The switch is on the part in the sidebar. Its catalog name ("Visible", "Enable", ...)
    -- still identifies the link, but several parts can have that same name.
    local label = ui.mod.adapter.PartLabel
    local name = label and label(part, ui.scope) or part.label or part.key
    return M.Format('Turn on "%s" to change this.', M.Tr(name)), switch.label
end
-- A greyed row names the switch it waits for at the right end of its own label line ("needs Health gradient ›"). The name is
-- a link that reveals that switch; the page's own reason (W.TurnOnReason / TurnOffReason) hands it back as data: the label
-- as the page wrote it and true when the switch must be off ("value" when a dropdown value gates the row), whatever language
-- the reason text is in.
local function NeedsGate(old, invoke)
    -- The page's own reason closures read their scope through the editor's invoke, like every other native gate.
    if invoke then return invoke(W.DisabledReasonText, old, true) end
    return W.DisabledReasonText(old, true)
end
-- The page names a switch by its full label ("Enable slanted bars"), the editor lists it shortened ("Slanted bars").
-- Also matches dropdowns and segments that act as mode/on-off gates (e.g. Dispel border, Text shadow, Width mode).
local SHORTENED = { "Show ", "Enable " }
local function Names(setting, label, anyKind)
    local name, kind = setting.label, setting.kind
    if type(name) ~= "string" then return end
    if anyKind then
        if kind ~= "dropdown" and kind ~= "segment" then return end
        return M.Tr(name) == label
    end
    if kind ~= "toggle" then return end
    if M.Tr(name) == label then return true end
    if not setting.plainLabel or setting.searchAlias then return end
    local lower = name:sub(1, 1):lower() .. name:sub(2)
    for _, verb in ipairs(SHORTENED) do
        if M.Tr(verb .. name) == label or M.Tr(verb .. lower) == label then return true end
    end
end
local function Find(parts, label, anyKind, deferred)
    for _, part in ipairs(parts) do
        if deferred or rawget(part, "settings") ~= nil or not part.hasDefaults then
            for _, setting in ipairs(part.settings) do
                if Names(setting, label, anyKind) then return part, setting end
            end
        end
    end
end
-- Where the switch or selector a reason names lives: the local part, the scope's other parts, then All frames (a unit's
-- Cut direction waits for a switch that exists only there). Kept on the part (the scope's parts are cached); false when none matches.
local function SwitchNamed(ui, label, framesOnly, valueGate, home)
    -- Expanded parts can share switch and selector labels. Search and cache on the row's part.
    home = home or ui.partByKey[ui.inspectedKey]
    local goals = home.reasonGoals
    if not goals then goals = {} home.reasonGoals = goals end
    local cache = framesOnly and "\031" .. label or valueGate and "\030" .. label or label
    local goal = goals[cache]
    if goal == nil then
        local scope = ui.scope
        local part, setting
        -- A value link normally points at a local selector. Resolve it
        -- before searching toggles and loading the Frame Defaults catalog.
        -- Passes 3 and 4 also read the All frames status catalog that is not built yet (FrameDefaults builds it on first need), so
        -- a row of the first step does not build it.
        for pass = 1, 4 do
            local anyKind, deferred = (pass - 1) % 2 + 1 == (valueGate and 1 or 2), pass > 2
            if not part and not framesOnly then part, setting = Find({ home }, label, anyKind, deferred) end
            if not part and not framesOnly then part, setting = Find(ui.parts, label, anyKind, deferred) end
            if not part and scope ~= "all frames" then
                local defaultsParts = M.EditorShell.Module("framedefaults").adapter.Parts("all frames")
                part, setting = Find(defaultsParts, label, anyKind, deferred)
                if part then scope = "all frames" end
            end
            if part then break end
        end
        -- A hidden twin (same saved key, no row in the list) is named and revealed as the row that stands for it.
        local shown = part and type(setting.editorTwin) == "table" and setting.editorTwin or setting
        goal = part and { scope = scope, part = part.key, key = shown.key, name = M.Tr(shown.label) } or false
        goals[cache] = goal
    end
    return goal
end
-- Where the switch is when it is not in the row's own part: "(All frames)", or the part of this scope.
local function Where(ui, goal)
    if goal.scope ~= ui.scope then return M.Tr("All frames") end
    if goal.part ~= ui.inspectedKey then
        local label = ui.mod.adapter.PartLabel
        return M.Tr(label and label(ui.partByKey[goal.part], ui.scope) or goal.part)
    end
end
-- The switch heads the block the row sits in (entry.block, set by the part's block table): the muted look says enough there.
local function UnderHead(ui, setting, key)
    local head
    for _, entry in ipairs(ui.entries or {}) do
        if entry.block == "head" then head = entry.setting end
        if entry.setting == setting then return entry.block == "row" and head and head.key == key end
    end
end
-- The line of a greyed row, and the switch or selector it names. Nothing where the muted look says enough: the part's override
-- switch (its row says it once), the part's own list switch (the actions note says it once: Actions in EditorShellPanels) and the
-- head of the block the row sits in. A label that names no switch stays plain text.
function Rows.NeedsText(ui, setting, old, invoke)
    -- The switch and the only two color modes sit directly above this swatch.
    if setting.savedKey == "general.playerCastbarOverrideB" and ui.inspectedKey == "Castbar" then return end
    local reason, label, off, choice = NeedsGate(old, invoke)
    -- A row set in Frame Defaults (Specs.SetInFrameDefaults) links to its switch there.
    if label and off == "home" then
        local goal = ui.scope ~= "all frames" and SwitchNamed(ui, M.Tr(label), true)
        if goal then return M.Format("Set in %s", M.Tr("All frames")) .. " ›", goal end
        return reason
    end
    -- The page words the unit/group scope lock as "Use custom settings for this scope": the editor's override switch.
    if not label then return reason end
    if label == "Use custom settings for this scope" then return end
    label = M.Tr(label)
    local goal = SwitchNamed(ui, label, false, off == "value", ui.homeRowPart and ui.homeRowPart[setting])
    if off == "value" then
        if not goal then return reason end
        -- Empty positions still need a shortcut when the selector heads their block.
        if setting.textSlot and setting.control:match("%.slot%.size$") then return M.Tr("Choose text first") .. " ›", goal end
        if goal.part == ui.inspectedKey and goal.scope == ui.scope and UnderHead(ui, setting, goal.key) then return end
        local name = goal.name or label
        local where = Where(ui, goal)
        if where then name = M.Format("%s (%s)", name, where) end
        if type(choice) == "string" and choice ~= "" then
            return M.Format("Needs %s: %s", name, M.Tr(choice)) .. " ›", goal
        end
        return M.Format("Needs %s", name) .. " ›", goal
    end
    if goal and goal.part == ui.inspectedKey and goal.scope == ui.scope then
        local switch = ui.partByKey[ui.inspectedKey].presence
        if switch and goal.key == switch.key and not off or UnderHead(ui, setting, goal.key) then return end
    end
    local name = goal and goal.name or label
    if off then name = M.Format("%s off", name) end
    local where = goal and Where(ui, goal)
    if where then name = M.Format("%s (%s)", name, where) end
    return M.Format("Needs %s", name) .. (goal and " ›" or ""), goal
end
-- The line ends where the row's own control at the right edge begins (the outline gear, a color swatch, an anchor grid, a layer
-- button), else at the row's edge.
local function LineEnd(widget)
    if widget._msuf2OutlineGear then return widget._msuf2OutlineGear, 6 end
    if widget._msuf2ControlKind == "color" then return widget, 8 end
    if widget._msuf2AnchorGrid then return widget, 6 end
    return widget._msuf2LayerShortcutButton, 6
end
-- The room left of that end, from the end of the row's label, and where that label starts. Both come from the row's own anchors,
-- as a row is fitted before it is placed: a switch's label follows the switch, every other label starts with the row, and the
-- control at the right edge ends with it. A row without a label of its own keeps the old 60% cap; a button as wide as its row
-- carries its label on its face, so nothing fits beside it.
local function LineRoom(holder, widget)
    local label, stop = widget._msuf2Title or widget._msuf2Label, LineEnd(widget)
    local width, gap = holder:GetWidth() or 0, M.Theme.spacing.sm
    if not label then return width * 0.6 end
    if not widget._msuf2Title and widget._msuf2ControlKind ~= "toggle" and widget:GetWidth() >= width then return 0, 0 end
    local left = widget._msuf2ControlKind == "toggle" and widget:GetWidth() + gap or 0
    local right = stop and width - stop:GetWidth() - 6 or width
    return right - left - (label:GetStringWidth() or 0) - gap, left
end
local function RevealReason(ui, target)
    local owner = target.scope == ui.scope and ui or M.EditorPilot.Open(target.scope)
    if owner and owner:Reveal(target.scope, target.part, target.key) then
        local widget = owner.unitEditorWidgets and owner.unitEditorWidgets[target.key]
        if widget then M.EditorPilot.Flash(widget, "warning") end
    end
end
-- The line stands beside the row's label. One that does not fit there takes a line of its own, spacing.xs under the row's
-- content, starting where the label starts; it wraps if it must, and the row grows by it (link.grown), so no label and no
-- reason is cut.
function Rows.NeedsLine(holder, link, text, goal, ui, widget)
    if not text then
        if link then
            link:Hide()
            if link.grown then
                holder:SetHeight(holder:GetHeight() - link.grown)
                link.grown, link.room = nil, nil
            end
        end
        return link
    end
    local T = M.Theme
    if not link then
        link = CreateFrame("Button", nil, holder)
        link:SetFrameLevel(holder:GetFrameLevel() + 8)
        link:SetScript("OnMouseDown", T.CommitFocusedInput)
        link.caption = T.Font(link, "GameFontHighlightSmall", "", T.colors.muted, "control")
        link.caption:SetPoint("RIGHT", link, "RIGHT", 0, 0)
        link:SetScript("OnEnter", function(self) if self.goal then self.caption:SetTextColor(1, 1, 1, 1) end end)
        link:SetScript("OnLeave", function(self) local c = self.color self.caption:SetTextColor(c[1], c[2], c[3], c[4] or 1) end)
        link:SetScript("OnClick", function(self)
            local target = self.goal
            if not target or M.BlockCombatAction() then return end
            M.NavigateMenu(RevealReason, ui, target)
        end)
    end
    link.goal, link.color = goal, goal and T.colors.accent or T.colors.muted
    link:EnableMouse(goal ~= nil)
    link.caption:SetTextColor(link.color[1], link.color[2], link.color[3], link.color[4] or 1)
    local font = link.caption._msuf2AppliedFontKey
    if link.needs ~= text or link.font ~= font or not link.need then
        -- Measured unbounded, once per text and font: a caption that wraps reports its widest line.
        link.caption:SetWidth(0)
        if link.needs ~= text then T.SetTranslatedText(link.caption, text) end
        link.needs, link.font, link.room = text, font, nil
        local wide = link.caption:GetStringWidth() or 0
        link.need = wide > 0 and wide + 6 or nil
    end
    local room, left = LineRoom(holder, widget)
    -- The line is fitted when its text or the room beside the label changes, not on every refresh of the row.
    if link.room ~= room or link.left ~= left then
        link.room, link.left = room, left
        local need = link.need or 6
        local own = left ~= nil and room < need
        if link.own ~= own then
            link.own = own
            link:ClearAllPoints()
            link.caption:SetJustifyH(own and "LEFT" or "RIGHT")
            link.caption:SetWordWrap(own)
            local stop, gap = LineEnd(widget)
            -- A single-line row's label sits in the middle of its line; the other rows carry their title at the top, and the line
            -- stands in the middle of that title's.
            if own then link:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", left, Row.pad)
            elseif stop then link:SetPoint("RIGHT", stop, "LEFT", -gap, 0)
            elseif widget._msuf2ControlKind == "toggle" then link:SetPoint("RIGHT", holder, "TOPRIGHT", 0, -Row.single / 2)
            else link:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, (Row.needs - Row.text) / 2 - Row.pad) end
        end
        local width = own and math.min(need, holder:GetWidth() - left) or math.max(24, math.min(need, room))
        link:SetWidth(width)
        link.caption:SetWidth(width)
        local grown = own and math.max(Row.needs, math.ceil(link.caption:GetStringHeight() or 0) + 2) + T.spacing.xs or nil
        if grown ~= link.grown then
            holder:SetHeight(holder:GetHeight() - (link.grown or 0) + (grown or 0))
            link.grown = grown
        end
        local tall = grown and grown - T.spacing.xs or Row.needs
        if link.tall ~= tall then
            link.tall = tall
            link:SetHeight(tall)
        end
    end
    link:Show()
    return link
end
-- A frame page's own row carries its All frames button on its title line, where the reason link stands, never on a line of its
-- own: the row keeps its height. Returns the room beside the label (the caller shows the icon alone when the caption does not fit).
function Rows.TitleButton(holder, widget, button)
    local stop, gap = LineEnd(widget)
    button:ClearAllPoints()
    if stop then button:SetPoint("RIGHT", stop, "LEFT", -gap, 0)
    elseif widget._msuf2ControlKind == "toggle" then button:SetPoint("RIGHT", holder, "TOPRIGHT", 0, -Row.single / 2)
    else button:SetPoint("RIGHT", holder, "TOPRIGHT", 0, -Row.pad - Row.text / 2) end
    return (LineRoom(holder, widget))
end
-- Where a click on anything a turned-off frame greys leads: that frame's own switch, revealed and flashed as the reason link does.
function Rows.PointToFrameSwitch(ui, scope)
    if M.BlockCombatAction() then return end
    local group = scope:match("^gf_(.+)$")
    local target = group or scope
    -- A Focus Target waits for Focus too (UnitPage.FrameEnabled), so its covers lead to the Focus switch while Focus is the one off.
    if target == "focustarget" and not M.UnitPage.FrameEnabled("focus") then target = "focus" end
    if not ui:SetScope(target) then return end
    local whole = ui.partByKey[ui.mod.spec.global]
    if whole and ui:Reveal(target, whole.key, whole.presence) then M.EditorPilot.Flash(ui.unitEditorWidgets[whole.presence.key], "warning") end
end
-- The frame a cover speaks for is the one its row names, else the editor's own (ui.frameOffScope, read when the editor last painted):
-- a companion tab (Pet Frames) has rows of the group's scope but no whole-group part to read it from.
local function CoverClick(self)
    M.NavigateMenu(Rows.PointToFrameSwitch, self.ui, self.scope or self.ui.frameOffScope)
end
local function CoverEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(M.EditorSpecs.FrameReason(self.scope or self.ui.frameOffScope), 1, 0.82, 0.35, true)
    GameTooltip:Show()
end
-- A turned-off frame leaves nothing live but its own switch: a cover over a greyed row, list switch or action button catches the click
-- and leads there, and its hover says why. It is made the first time its frame is found off, so a frame that stays on never pays for
-- one. over: what the cover lies on, inside host. dim: the host holds a composite control that keeps no greyed state of its own.
-- scope: the frame the host's row waits for, when the editor does not hold it.
function Rows.FrameCover(host, over, ui, locked, dim, scope)
    local cover = host.frameCover
    locked = locked and true or false
    host.coverOn = locked
    if not cover then
        if not locked then return end
        cover = CreateFrame("Button", nil, host)
        cover:SetAllPoints(over)
        cover:SetFrameLevel(host:GetFrameLevel() + 30)
        cover:SetScript("OnClick", CoverClick)
        cover:SetScript("OnEnter", CoverEnter)
        cover:SetScript("OnLeave", W.HideDisabledReason)
        cover:SetScript("OnHide", W.HideDisabledReason)
        host.frameCover = cover
    end
    cover.ui, cover.scope = ui, scope
    cover:SetShown(locked)
    dim = locked and dim or nil
    if host.dimmed ~= dim then
        host.dimmed = dim
        host:SetAlpha(dim and 0.45 or 1)
    end
end
-- The refresh every unit-editor row shares: the row's refreshers, then the reason link. Runs once now
-- and on every show. old/invoke give the disabled reason for the reason link; frameScope is the scope whose frame gate speaks for
-- the row: while that frame is off its reason is the only one and names no switch, so there is no link to build, and the row's own
-- scope puts a cover over the row that leads to the frame's switch, and so does a row that names its frame (ownFrame, decl.frame).
function Rows.WireRefresh(holder, ctx, setting, scope, ui, Active, widget, old, invoke, frameScope, ownFrame)
    local needs
    -- All frames: a row frames can own (or tiles that stand for such rows) has the own values learned again after its write, and a
    -- plain row is marked while frames own it (FrameDefaultsSteps). A frame page's own row has its mark and All frames button
    -- (UnitEditorOverrides.StyleActions).
    local steps = ui.scope == "all frames" and (M.FrameDefaultsOwn.Key(setting) or setting.twins) and M.FrameDefaultsSteps
    local function Refresh()
        if not Active() then return end
        for _, refresh in ipairs(ctx.refreshers) do refresh() end
        if holder.RefreshStyleActions then holder.RefreshStyleActions() end
        local locked = frameScope and widget._msuf2AppliedEnabled ~= true and not M.EditorSpecs.FrameOn(frameScope, ui) or false
        if frameScope == (ownFrame or scope) and locked ~= (holder.coverOn or false) then
            Rows.FrameCover(holder, holder, ui, locked, widget._msuf2AppliedEnabled == nil, frameScope)
        end
        local greyed = widget._msuf2AppliedEnabled == false and not locked
        local text, goal
        -- Remember the focus even when the switch directly above makes the link redundant.
        holder.editorReasonPart = greyed and old and ui.inspectedKey or nil
        if greyed and old then text, goal = Rows.NeedsText(ui, setting, old, invoke) end
        if text or needs then
            needs = Rows.NeedsLine(holder, needs, text, goal, ui, widget)
            holder.needsLine = needs
        end
        if steps and not widget._msuf2Picture and M.FrameDefaultsOwn.Key(setting) then steps.Mark(ui, holder, setting) end
        if steps and not holder.RefreshDefaultNote then
            holder.RefreshDefaultNote = function()
                if Active() and widget._msuf2AppliedEnabled ~= false then steps.Wrote(ui) end
            end
        end
        -- PaintEntry can immediately reuse the values read by construction or OnShow.
        holder.editorControlRevision = ui.controlRevision
    end
    Refresh()
    holder:SetScript("OnShow", Refresh)
    holder.RefreshEditorRow = Refresh
end

-- A switch row reads as the thing it turns on: "Show heal prediction" becomes "Heal prediction".
function Rows.SwitchLabel(row)
    if row.savedKey == "general.playerCastbarOverrideMode" then return "Color mode" end
    if row.key == "general.castbarPlayerAnchorToUtility" then
        return M.Format("%s - %s", M.Tr("Below"), M.Tr("Utility cooldown viewer"))
    end
    local label = row.label
    -- Search reads unplaced rows, before the anchor inspector is built.
    if label == "Anchor To" and (row.key:match("%.anchorToUnitframe$") or row.key:match("%.anchorToFrame$")) then
        row.searchAlias = label
        return "Attach to"
    end
    if label == "Anchor Point" and (row.key:match("%.point$") or row.key:match("%.anchorPoint$")) then
        row.searchAlias = label
        return "Anchor"
    end
    if label == "Position" and row.control and row.control:match("%.portrait%.position$") then return "Side (left/right)" end
    if label == "Size" and row.key:match("%.nameFontSize$") then return "Name font size" end
    if label == "Background" then
        if row.key:match("%.hpBgAlpha$") then return "Health bar background" end
        if row.key:match("%.powerBarBgAlpha$") then return "Power bar background" end
    end
    if label == "Foreground" then
        if row.key:match("%.hpBarAlpha$") then return "Health bar opacity" end
        if row.key:match("%.powerBarAlpha$") then return "Power bar opacity" end
    end
    if row.key == "player.detachedPowerBarHeight" then return "Detached height" end
    if row.kind ~= "toggle" or type(label) ~= "string" then return label end
    if row.key == "bars.resourceExtraHideOOC" then
        row.searchAlias = label
        return "Hide out of combat (helpers)"
    end
    if row.key == "bars.resourceExtraIndependentVisibility" then
        row.searchAlias = label
        return "Independent of Player Frame visibility (helpers)"
    end
    local rest = label:match("^Show (.+)$") or label:match("^Enable (.+)$")
    return rest and (rest:sub(1, 1):upper() .. rest:sub(2)) or label
end
function Rows.PlainSwitchLabel(widget, setting)
    local shortening = setting.control == "menu2.opt.fonts.global.name.shortening.format"
        or setting.control == "menu2.opt.fonts.global.name.shortening.enabled"
        or setting.control == "menu2.opt.castbar.global.name.shortening.shorten"
    if not widget or not (setting.plainLabel or shortening) then return end
    -- A dropdown's button label is the selection, its title names the field.
    local label = setting.kind == "dropdown" and widget._msuf2Title or widget._msuf2Label or widget._msuf2Title
    if not label then return end
    -- History and undo keep the full wording the page row writes under.
    if not widget._msuf2EditorHistoryWidget then
        local full = label:GetText()
        widget._msuf2EditorHistoryWidget = { _msuf2Label = { GetText = function() return full end } }
    end
    M.Theme.SetTranslatedText(label, (shortening and M.Theme.nameShorteningIcon or "") .. M.Tr(setting.label))
    -- A swatch's picker names the color as its row does (the dead tint is not a second "Background color").
    if widget._msuf2ColorLabel then widget._msuf2ColorLabel = setting.label end
end

-- Every row is built once from its spec (Specs/MSUF_Menu2_Specs_*.lua); a setting without a spec is a missing spec, not a fallback.
function Rows.BuildRow(parent, setting, ui, width, groupScope)
    local scope = groupScope or ui.scope
    local widget, holder = M.EditorSpecRows.Build(parent, setting, ui, width, scope, M.EditorSpecs.Row(setting, scope))
    Rows.PlainSwitchLabel(widget, setting)
    ui.unitEditorWidgets = ui.unitEditorWidgets or {}
    ui.unitEditorWidgets[setting.key], ui.unitEditorWidgets[setting.control] = widget, widget
    for _, alias in ipairs(setting.aliases or {}) do ui.unitEditorWidgets[alias] = widget end
    if setting.anchorActions then
        for name, action in pairs(setting.anchorActions) do
            local button = widget._msuf2AnchorEditor[name]
            ui.unitEditorWidgets[action.key], ui.unitEditorWidgets[action.control] = button, button
        end
    end
    return widget, holder
end

local barSwitchDefaults = { healthGlossEnabled = false, powerGlossEnabled = false, enableAbsorbBar = true, healAbsorbEnabled = true }
function Rows.ReadPresence(setting, scope)
    -- A group scope ("gf_<group>") has no unit: its status switch reads like any saved value below.
    local isUnit = not scope:find("^gf_")
    if setting.section == "timer_bars" and setting.control:match("%.enabled$") then
        return MSUF.TimerBars.Get(setting.prepareValue, "enabled") == true
    end
    if isUnit and setting.status and setting.control:match("%.status%.selected%.enabled$") then
        return M.UnitPage.StatusEnabled(scope, M.UnitPage.FindStatusSpec(scope, setting.status))
    end
    if setting.page == "opt_bars" then
        local field = setting.savedKey:match("%.([%w]+)$")
        if scope == "all frames" and (field == "roundedFramesEnabled" or field == "slantedBarsEnabled") then
            local value = MSUF_DB.bars and MSUF_DB.bars[field]
            if type(value) == "boolean" then return value end
        end
        local default = barSwitchDefaults[field]
        if field == "healPredEnabled" then default = M.GlobalBarsParts.ReadGBool("showSelfHealPrediction", false) end
        if default ~= nil then
            return M.EditorSpecs.Bars.Invoker(M.EditorSpecs.UnitOf(setting, scope))(M.GlobalPage.BarScopeGet, field, default) == true
        end
    elseif setting.control:match("%.unit%.text%.%a+%.show$") then
        local field = setting.savedKey:match("%.([%w]+)$")
        local default = field ~= "showPowerText" or M.UnitPage.PowerTextDefault(scope)
        return M.UnitPage.ReadBool(scope, field, default)
    end
    if setting.prepareKind == "unitAuraWorkspace" then
        local lane = setting.control:match("%.lane%.(%a+)%.layout%.visible$")
        local slot = (setting.prepareValue or ""):match("^custom(%d+)_setup$")
        if lane or slot then
            local read = M.UnitEditorAuraRows.Invoker(setting)
            if lane then
                local unit = setting.savedKey:match("^auras3%.perUnit%.([^.]+)") or scope
                return read(M.AurasParts.UnitLaneShown, unit, lane)
            end
            local item = read(M.AurasParts.Model.CustomContainer, scope, tonumber(slot), true)
            return item and item.enabled == true or false
        end
    end
    local value = MSUF_DB
    for key in setting.savedKey:gmatch("[^.]+") do
        if type(value) ~= "table" then value = nil break end
        value = value[tonumber(key) or key]
    end
    local scoped = setting.page == "opt_bars" or setting.page == "opt_fonts"
    local composite = setting.control:match("%.castbar%.enabled$") or setting.control:match("%.lane%.%a+%.layout%.visible$")
        or setting.page == "gf_auras" and setting.control:match("%.lane%.%a+%.enabled$")
    if type(value) == "boolean" and not scoped and not composite then return value end
    if setting.prepareKind == "unitTextureLayer" and setting.control:match("%.texture_layer%.enabled$") then return value == true end
    if not scoped and not composite and value == nil and type(setting.factoryValue) == "boolean" then return setting.factoryValue end
    local spec = M.EditorSpecs.PresenceFor(setting, scope)
    if spec and spec.read then return spec.read(M.EditorSpecs.UnitOf(setting, scope)) end
    local access = M.EditorSpecs.Access(setting, scope)
    -- The aggro heading is a switch over the existing numeric Off/On command. Zero is truthy in Lua.
    if access and setting.barField == "aggroOutlineMode" then return tonumber(access.get()) == 1 end
    return access and access.get()
end

function Rows.PresenceEnabled(setting, scope)
    if not M.UnitEditorOverrides.CanEdit(scope, setting) then return false end
    if setting.section == "timer_bars" and setting.control:match("%.enabled$") then
        return MSUF.TimerBars.IsAvailable(setting.prepareValue)
    end
    if setting.page == "opt_bars" then
        local field = setting.savedKey:match("%.([%w]+)$")
        if barSwitchDefaults[field] ~= nil or field == "healPredEnabled" then
            return M.EditorSpecs.FrameOn(scope)
                and M.EditorSpecs.Bars.Invoker(M.EditorSpecs.UnitOf(setting, scope))(M.GlobalBarsParts.ScopedControls)
        end
    end
    if not scope:find("^gf_") and (setting.prepareKind == "unitTextureLayer" or setting.control:match("%.unit%.text%.%a+%.show$")
        or setting.status and setting.control:match("%.status%.selected%.enabled$")) then
        return M.UnitPage.FrameEnabled(scope)
    end
    local spec = M.EditorSpecs.PresenceFor(setting, scope)
    if spec and spec.enabled then return spec.enabled(M.EditorSpecs.UnitOf(setting, scope)) end
    local access = M.EditorSpecs.Access(setting, scope)
    return access and access.enabled and access.enabled()
end

function Rows.SetPresence(setting, scope, enabled)
    local group = scope:match("^gf_(.+)$")
    local page = group and "gf_editor" or scope == "all frames" and "frame_defaults" or "uf_editor"
    if M.activeKey ~= page or M.IsConfigCombatLocked() then return false end
    if not group and (not M.cache[page] or M.cache[page].editorUI.scope ~= scope) then return false end
    if group and (not M.cache[page] or M.cache[page].editorUI.scope ~= group) then return false end
    if not M.UnitEditorOverrides.CanEdit(scope, setting) then return false end
    if setting.prepareKind == "unitTextureLayer" and setting.control:match("%.texture_layer%.enabled$") then
        local slot = tonumber(setting.prepareValue:match("^(%d)_"))
        return M.UnitPage.SetTextureLayerShown(scope, slot, enabled, M.cache[page].editorUI.ctx)
    end
    local access = M.EditorSpecs.Access(setting, scope)
    if not access or not Rows.PresenceEnabled(setting, scope) then return false end
    local value = enabled
    if setting.barField == "aggroOutlineMode" then value = enabled and 1 or 0 end
    if access.get() ~= value then access.write(value) end
    local applied = Rows.ReadPresence(setting, scope) == enabled
    if applied and scope == "all frames" then
        local ui = M.cache[page].editorUI
        if ui.sharedSample then ui.sharedSample:RequestRefresh() end
        local field = setting.savedKey and setting.savedKey:match("%.([%w]+)$")
        if field == "roundedFramesEnabled" or field == "slantedBarsEnabled" then
            ui:Paint()
            ui:RefreshSelection()
        end
    end
    return applied
end

function Rows.BindPresence(ui, part, check)
    local setting, scope = part.presence, ui.scope
    if not setting then return end
    local function Active()
        local hit = check:GetParent().hit
        return M.activeKey == ui.ctx.key and ui.scope == scope and check:IsVisible() and hit and hit.part == part and not hit.setting
    end
    if not M.EditorSpecs.BindPresence(setting, scope, check, Active) then return end
    ui.unitEditorWidgets = ui.unitEditorWidgets or {}
    ui.unitEditorWidgets[setting.key], ui.unitEditorWidgets[setting.control] = check, check
    return check
end
