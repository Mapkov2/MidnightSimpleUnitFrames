local _, MSUF = ...
local M = MSUF.MSUF2
local W = M.Widgets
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

function Rows.AddTextSlots(part, setting)
    if not setting.control:match("%.text%.%a+%.slot%.") or not setting.savedKey:find("Center", 1, true) then return end
    local label = M.Tr(setting.control:match("%.slot%.size$") and "Font size" or setting.label)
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
        row.label = label .. " · " .. M.Tr(name)
        row.localizedLabel = true
    end
end

-- A context-color shortcut row (the page's three-dot button): the row's name with the painter button at its right edge.
function Rows.StylePainterButton(holder, button, label, options)
    W.StyleColorActionButton(button)
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT")
    button:SetSize(36, 22)
    local title = M.Theme.Font(holder, "GameFontNormal", label, M.Theme.colors.text, "body")
    title:SetPoint("LEFT", holder, "LEFT", 4, 0)
    title:SetPoint("RIGHT", button, "LEFT", -4, 0)
    title:SetJustifyH("LEFT")
    M.AddTooltip(button, options.title or label)
end
-- Opens the painter with the targets the row's options name, every function of a target wrapped by the editor's guard
-- (Guard(fn, writes) is told which ones write).
function Rows.OpenPainter(holder, options, Guard)
    local targets = {}
    for i, t in ipairs(options.getTargets()) do
        local dest = {}
        for field, value in pairs(t) do
            local writes = field == "set" or field == "setRGB" or field == "setColorByClass" or field == "restoreState"
            dest[field] = type(value) == "function" and Guard(value, writes) or value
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
local partSwitchReasons = setmetatable({}, { __mode = "k" })
function Rows.PartSwitchReason(ui, scope, setting)
    local part = ui.partByKey[ui.inspectedKey]
    local switch = part.presence
    if not switch or switch == setting or not Rows.PartOff(ui, part) then return end
    local reason = partSwitchReasons[switch]
    if not reason then
        reason = W.TurnOnReason(switch.label)
        partSwitchReasons[switch] = reason
    end
    return reason()
end
-- An override switch says under its own label what its state means: off, where the greyed settings are set (a link that opens
-- the shared row); on, that the scope keeps its own style (plain text in the color of the lines that lead nowhere).
-- Returns the line's refresh.
function Rows.OwnLookLink(holder, ui, Active, setting, scope)
    local rowHeight, T = holder:GetHeight(), M.Theme
    local link = CreateFrame("Button", nil, holder)
    local text = T.Font(link, "GameFontHighlightSmall", "", T.colors.accent, "control")
    text:SetPoint("LEFT", link, "LEFT", 0, 0)
    link:SetHeight(18)
    local own
    link:SetScript("OnEnter", function() text:SetTextColor(1, 1, 1, 1) end)
    link:SetScript("OnLeave", function() local c = T.colors.accent text:SetTextColor(c[1], c[2], c[3], c[4] or 1) end)
    link:SetScript("OnClick", function()
        if Active() and not own and not M.BlockCombatAction() then M.UnitEditorOverrides.OpenShared(ui) end
    end)
    -- Under the switch's label (the 36 unit track and its 8 unit gap) and close to it: the line reads as that switch's, not as
    -- a heading of the rows below.
    link:SetPoint("TOPLEFT", holder, "TOPLEFT", 44, 10 - rowHeight)
    holder:SetHeight(rowHeight + 10)
    holder.inheritedSource = link
    return function()
        local now = M.GlobalPage.ScopeHasOverride(scope, setting.overrideSwitch) and true or false
        if now == own then return end
        own = now
        local color = own and T.colors.muted or T.colors.accent
        T.SetTranslatedText(text, M.Tr(M.UnitEditorOverrides.Line(setting.overrideSwitch, scope, own)))
        text:SetTextColor(color[1], color[2], color[3], color[4] or 1)
        link:SetWidth(math.max(24, (text:GetStringWidth() or 0) + 6))
        link:EnableMouse(not own)
    end
end
-- A greyed row names the switch it waits for at the right end of its own label line ("needs Health gradient ›"). The name is
-- a link that reveals that switch; the page's own reason (W.TurnOnReason / TurnOffReason) hands it back as data: the label
-- as the page wrote it and true when the switch must be off ("value" when a dropdown value gates the row), whatever language
-- the reason text is in.
local function NeedsGate(old, invoke)
    -- The page's own reason closures read their scope through the editor's invoke, like every other native gate.
    local _, label, off
    if invoke then _, label, off = invoke(W.DisabledReasonText, old, true) else _, label, off = W.DisabledReasonText(old, true) end
    return label, off
end
-- The page names a switch by its full label ("Enable slanted bars"), the editor lists it shortened ("Slanted bars").
local SHORTENED = { "Show ", "Enable " }
local function Names(setting, label)
    local name = setting.label
    if setting.kind ~= "toggle" or setting.ownLookCopy or type(name) ~= "string" then return end
    if M.Tr(name) == label then return true end
    if not setting.plainLabel then return end
    local lower = name:sub(1, 1):lower() .. name:sub(2)
    for _, verb in ipairs(SHORTENED) do
        if M.Tr(verb .. name) == label or M.Tr(verb .. lower) == label then return true end
    end
end
local function Find(parts, label)
    for _, part in ipairs(parts) do
        for _, setting in ipairs(part.settings) do
            if Names(setting, label) then return part, setting end
        end
    end
end
-- Where the switch a reason names lives: the inspected part, the scope's other parts, then All frames (a unit's Cut direction
-- waits for a switch that exists only there). Kept on the part (the scope's parts are cached); false when no switch has that name.
local function SwitchNamed(ui, label)
    local home = ui.partByKey[ui.inspectedKey]
    local goals = home.reasonGoals
    if not goals then goals = {} home.reasonGoals = goals end
    local goal = goals[label]
    if goal == nil then
        local scope = ui.scope
        local part, setting = Find({ home }, label)
        if not part then part, setting = Find(ui.parts, label) end
        if not part and scope ~= "all frames" then
            -- The unit and group editors share Frame Defaults; its switches live in the framedefaults module.
            scope = "all frames"
            part, setting = Find(M.EditorShell.Module("framedefaults").adapter.Parts(scope), label)
        end
        -- A hidden twin (same saved key, no row in the list) is named and revealed as the row that stands for it.
        local shown = part and type(setting.editorTwin) == "table" and setting.editorTwin or setting
        goal = part and { scope = scope, part = part.key, key = shown.key, name = M.Tr(shown.label) } or false
        goals[label] = goal
    end
    return goal
end
-- Where the switch is when it is not in the row's own part: "(All frames)", or the part of this scope.
local function Where(ui, goal)
    if goal.scope ~= ui.scope then return M.Tr("Frame Defaults") end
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
-- The line of a greyed row, and the switch it names. Nothing where the muted look says enough: the part's override switch
-- (its row says it once), the part's own list switch (the actions note says it once: Actions in EditorShellPanels) and the
-- head of the block the row sits in. A label that names no switch stays plain text.
function Rows.NeedsText(ui, setting, old, invoke)
    local label, off = NeedsGate(old, invoke)
    -- The page words the unit/group scope lock as "Use custom settings for this scope": the editor's override switch.
    -- A value gate (W.SetValueReason) names a dropdown value, not a switch: its words stay on the hover.
    if not label or off == "value" or label == "Use custom settings for this scope" then return end
    label = M.Tr(label)
    local goal = SwitchNamed(ui, label)
    if goal and goal.part == ui.inspectedKey and goal.scope == ui.scope then
        local switch = ui.partByKey[ui.inspectedKey].presence
        if switch and goal.key == switch.key and not off or UnderHead(ui, setting, goal.key) then return end
    end
    local name = goal and goal.name or label
    if off then name = M.Format("%s off", name) end
    local where = goal and Where(ui, goal)
    if where then name = M.Format("%s (%s)", name, where) end
    return M.Format("needs %s", name) .. (goal and " ›" or ""), goal
end
-- The line ends where the row's own control at the right edge begins (the outline gear, a color swatch, a layer button), else at
-- the row's edge.
local function LineEnd(widget)
    if widget._msuf2OutlineGear then return widget._msuf2OutlineGear, 6 end
    if widget._msuf2ControlKind == "color" then return widget, 8 end
    return widget._msuf2LayerShortcutButton, 6
end
-- The room left of that end, from the end of the row's label; unknown before the row is laid out (then the old 60% cap holds).
local function LineRoom(holder, widget)
    local label, stop = widget._msuf2Title or widget._msuf2Label, LineEnd(widget)
    local holderLeft, labelLeft = holder:GetLeft(), label and label:GetLeft()
    if not (holderLeft and labelLeft) then return (holder:GetWidth() or 0) * 0.6 end
    local right = stop and stop:GetLeft() and stop:GetLeft() - holderLeft - 6 or (holder:GetWidth() or 0) - 4
    return right - (labelLeft - holderLeft + (label:GetStringWidth() or 0)) - 8
end
function Rows.NeedsLine(holder, link, text, goal, ui, widget)
    if not text then
        if link then link:Hide() end
        return link
    end
    local T = M.Theme
    if not link then
        link = CreateFrame("Button", nil, holder)
        link:SetFrameLevel(holder:GetFrameLevel() + 8)
        link:SetHeight(16)
        link.caption = T.Font(link, "GameFontHighlightSmall", "", T.colors.muted, "control")
        link.caption:SetPoint("RIGHT", link, "RIGHT", 0, 0)
        link.caption:SetJustifyH("RIGHT")
        link.caption:SetWordWrap(false)
        local stop, gap = LineEnd(widget)
        -- A switch row's label sits in the middle of its 32 unit band; the other rows carry theirs at the top.
        if stop then link:SetPoint("RIGHT", stop, "LEFT", -gap, 0)
        elseif widget._msuf2ControlKind == "toggle" then link:SetPoint("RIGHT", holder, "TOPRIGHT", -4, -16)
        else link:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -4, -1) end
        link:SetScript("OnEnter", function(self) if self.goal then self.caption:SetTextColor(1, 1, 1, 1) end end)
        link:SetScript("OnLeave", function(self) local c = self.color self.caption:SetTextColor(c[1], c[2], c[3], c[4] or 1) end)
        link:SetScript("OnClick", function(self)
            local target = self.goal
            if not target or M.BlockCombatAction() then return end
            local owner = target.scope == ui.scope and ui or M.EditorPilot.Open(target.scope)
            if owner and owner:Reveal(target.scope, target.part, target.key) then
                local widget = owner.unitEditorWidgets and owner.unitEditorWidgets[target.key]
                if widget then M.EditorPilot.Flash(widget) end
            end
        end)
    end
    link.goal, link.color = goal, goal and T.colors.accent or T.colors.muted
    link:EnableMouse(goal ~= nil)
    link.caption:SetTextColor(link.color[1], link.color[2], link.color[3], link.color[4] or 1)
    if link.needs ~= text then
        link.needs = text
        T.SetTranslatedText(link.caption, text)
    end
    local width = math.max(24, math.min((link.caption:GetStringWidth() or 0) + 6, LineRoom(holder, widget)))
    link:SetWidth(width)
    link.caption:SetWidth(width)
    link:Show()
    return link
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
    if whole and ui:Reveal(target, whole.key, whole.presence) then M.EditorPilot.Flash(ui.unitEditorWidgets[whole.presence.key]) end
end
-- The frame a cover speaks for is the one its row names, else the editor's own (ui.frameOffScope, read when the editor last painted):
-- a companion tab (Pet Frames) has rows of the group's scope but no whole-group part to read it from.
local function CoverClick(self) Rows.PointToFrameSwitch(self.ui, self.scope or self.ui.frameOffScope) end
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
-- The refresh every unit-editor row shares: the row's refreshers, then the override switch's line or the reason link. Runs once now
-- and on every show. old/invoke give the disabled reason for the reason link; frameScope is the scope whose frame gate speaks for
-- the row: while that frame is off its reason is the only one and names no switch, so there is no link to build, and the row's own
-- scope puts a cover over the row that leads to the frame's switch, and so does a row that names its frame (ownFrame, decl.frame).
function Rows.WireRefresh(holder, ctx, setting, scope, ui, Active, widget, old, invoke, frameScope, ownFrame)
    local line
    if setting.overrideSwitch and scope ~= "all frames" then line = Rows.OwnLookLink(holder, ui, Active, setting, scope) end
    local needs
    local function Refresh()
        if not Active() then return end
        for _, refresh in ipairs(ctx.refreshers) do refresh() end
        if holder.RefreshStyleActions then holder.RefreshStyleActions() end
        local locked = frameScope and widget._msuf2AppliedEnabled ~= true and not M.EditorSpecs.FrameOn(frameScope, ui) or false
        if frameScope == (ownFrame or scope) and locked ~= (holder.coverOn or false) then
            Rows.FrameCover(holder, holder, ui, locked, widget._msuf2AppliedEnabled == nil, frameScope)
        end
        local greyed = widget._msuf2AppliedEnabled == false and not locked
        if line then line()
        elseif old and (greyed or needs) then
            local text, goal
            if greyed then text, goal = Rows.NeedsText(ui, setting, old, invoke) end
            needs = Rows.NeedsLine(holder, needs, text, goal, ui, widget)
            holder.needsLine = needs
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
    local label = row.label
    if row.kind ~= "toggle" or type(label) ~= "string" then return label end
    local rest = label:match("^Show (.+)$") or label:match("^Enable (.+)$")
    return rest and (rest:sub(1, 1):upper() .. rest:sub(2)) or label
end
function Rows.PlainSwitchLabel(widget, setting)
    local label = setting.plainLabel and widget and (widget._msuf2Label or widget._msuf2Title)
    if not label then return end
    -- History and undo keep the full wording the page row writes under.
    if not widget._msuf2EditorHistoryWidget then
        local full = label:GetText()
        widget._msuf2EditorHistoryWidget = { _msuf2Label = { GetText = function() return full end } }
    end
    M.Theme.SetTranslatedText(label, M.Tr(setting.label))
end

-- Every row is built once from its spec (Specs/MSUF_Menu2_Specs_*.lua); a setting without a spec is a missing spec, not a fallback.
function Rows.BuildRow(parent, setting, ui, width, groupScope)
    local scope = groupScope or ui.scope
    local widget, holder = M.EditorSpecRows.Build(parent, setting, ui, width, scope, M.EditorSpecs.Row(setting, scope))
    Rows.PlainSwitchLabel(widget, setting)
    ui.unitEditorWidgets = ui.unitEditorWidgets or {}
    ui.unitEditorWidgets[setting.key], ui.unitEditorWidgets[setting.control] = widget, widget
    for _, alias in ipairs(setting.aliases or {}) do ui.unitEditorWidgets[alias] = widget end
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
    if type(value) == "boolean" and not scoped and not composite then return value end
    if setting.prepareKind == "unitTextureLayer" and setting.control:match("%.texture_layer%.enabled$") then return value == true end
    if not scoped and not composite and value == nil and type(setting.factoryValue) == "boolean" then return setting.factoryValue end
    local spec = M.EditorSpecs.PresenceFor(setting, scope)
    if spec and spec.read then return spec.read(M.EditorSpecs.UnitOf(setting, scope)) end
    local access = M.EditorSpecs.Access(setting, scope)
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
    if access.get() ~= enabled then access.write(enabled) end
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
