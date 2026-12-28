--- Menu2 Priority Frames tools: the hover hotkey button and the manual pin list the group editor shows in the
--- Priority centre column (Edit Mode opens from the toolbar). The option write and the value lists are the priority model's.
local _, MSUF = ...
local M = MSUF.MSUF2
local W = M.Widgets
local Schema = M.ControlSchema
local T = M.Theme
local GP = M.GroupPage or {}
local GF = GP.GF
local RegisterControl = GP.RegisterControl
local SetSectionBadgesAndStatus = GP.SetSectionBadgesAndStatus
local TrackSectionRefresh = GP.TrackSectionRefresh
local OnOffBadge = GP.OnOffBadge
local BadgeNumber = GP.BadgeNumber
local max = math.max
local min = math.min
local floor = math.floor

local PRIORITY_BINDING = "MSUF_PRIORITY_TOGGLE"
local PIN_ROWS_PER_PAGE = 5
local Parts = M.GroupPriorityParts
local RequestPageRefresh = Parts.RequestPageRefresh

local Tr = M.Tr

local function RegisterAction(widget, ctx, path, label, extra, domain)
    if type(RegisterControl) ~= "function" then return widget end
    local directAction = type(extra) == "table" and extra.actionKey and extra.actionKey ~= "open_page"
    local actionLabel = directAction and label or M.Format("Open Priority Frames for %s", M.TranslateText(tostring(label)))
    extra = M.Assign({
        -- Character pins, row indices, and key capture depend on live page
        -- context. From Search chat these controls therefore navigate to
        -- the exact Priority page instead of mutating a guessed character or
        -- row; the physical Menu button keeps its normal direct behavior.
        actionKey = "open_page",
        actionFixedArgs = { page = "gf_priority", label = actionLabel },
    }, extra)
    RegisterControl(widget, ctx, path, actionLabel, "button", "action", extra)
    Schema.Owned(widget, "profile", domain or "priority")
    widget._msuf2ControlSchema.action = Schema.ButtonAction(widget)
    if path == "pins.clear_all" or path:match("^pins%.row%.%d+%.") then
        M.ControlSchema.SetSetting(widget, Schema.Record({ "MSUF_GlobalDB.char.{character}.priorityFrames.pins" }))
        widget._msuf2ControlSchema.ephemeralReason = nil
    end
    return widget
end

local function Feedback(text, kind, seconds)
    if type(M.ShowStatusFeedback) == "function" then M.ShowStatusFeedback(text, kind, seconds) end
end

local function CenterLabels(...)
    if not T.CenterButtonLabel then return end
    for i = 1, select("#", ...) do T.CenterButtonLabel((select(i, ...))) end
end

-- Profile-scoped text row; returns its widget (word-wrapped when `wrap`).
local function TextRow(ctx, parent, id, text, x, y, width, color, wrap)
    local widget = Schema.Build(ctx, parent, { { "text", id, nil, { text, x, y, width, color }, scope = "profile" } })[id]
    if wrap and widget.SetWordWrap then widget:SetWordWrap(true) end
    return widget
end

local function ShowClearPinsPrompt(clear)
    M.ShowPrompt("MSUF2_PRIORITY_CLEAR_PINS", {
        text = Tr("Clear every manually pinned Priority Frame for this character?"),
        accept = ACCEPT or Tr("Clear all"),
        cancel = CANCEL or Tr("Cancel"),
        onAccept = clear,
    })
end

local function BuildBindingCapture(ctx, parent, x, y, width, compact)
    local heading = W.LabelAt(parent, "Hover hotkey", x, y, width, "GameFontNormalSmall", T.colors.accent)
    Schema.Custom(heading, {
        id = "menu2.gf_priority.binding.title", kind = "font", scope = "profile", applyDomain = "presentation", owner = heading })
    local button = M.BuildKeyBindingButton(ctx, parent, PRIORITY_BINDING, "Priority Frames hotkey", min(250, width), function(reason)
        RequestPageRefresh(ctx, "priority-binding-" .. reason)
        Feedback("Priority hotkey updated", "ok", 1.3)
    end)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 24)
    RegisterAction(button, ctx, "binding.capture", "Priority Frames hotkey", nil, "keyBinding")

    TextRow(ctx, parent, "menu2.gf_priority.bindingcapture.hint",
        "Hover an MSUF group frame and press this key to pin or unpin that player.",
        compact and x or x + min(250, width) + 14, compact and y - 57 or y - 22,
        compact and width or max(180, width - min(250, width) - 14), T.colors.muted, true)
    M.AddTooltip(button, "Priority Frames hotkey",
        "Left-click and press a key. Right-click, Backspace, or Delete clears it. Existing bindings are never replaced without confirmation.",
            { hook = true })
    return button
end

-- Snapshot first in the page refresher list. Overview and the pooled pin
-- rows then consume the same roster resolution instead of each scanning
-- the active Party or Raid roster independently. snap.state / snap.pins are
-- scratch tables the group module refills in place. The refresher is built once per
-- page, so each refresh is still exactly one call.
local function SnapshotRefresher(snap)
    return function()
        local gf = GF()
        if gf and type(gf.GetPriorityMenuSnapshot) == "function" then
            local state, pins = gf.GetPriorityMenuSnapshot(snap.state, snap.pins)
            if type(state) == "table" then snap.state = state end
            if type(pins) == "table" then snap.pins = pins end
            return
        end
        if gf and type(gf.GetPriorityState) == "function" then
            snap.state = gf.GetPriorityState(snap.state) or snap.state
        end
        if gf and type(gf.GetPriorityPinView) == "function" then
            snap.pins = gf.GetPriorityPinView(snap.pins) or snap.pins
        elseif gf and type(gf.GetPriorityPins) == "function" then
            snap.pins = gf.GetPriorityPins() or snap.pins
        end
    end
end

-- One pooled row of the manual pin list: the labels, the Up / Down / Remove buttons and their declarations.
local function BuildPinRow(ctx, pinsCard, pinsCardW, i, compact)
    local row = T.Panel(pinsCard, nil, { 0.018, 0.032, 0.064, 0.78 }, T.colors.borderSoft)
    local y = -66 - (i - 1) * (compact and 46 or 30)
    row:SetPoint("TOPLEFT", pinsCard, "TOPLEFT", 16, y)
    row:SetPoint("TOPRIGHT", pinsCard, "TOPRIGHT", -16, y)
    row:SetHeight(compact and 42 or 26)
    local labels = Schema.Build(ctx, row, {
        { "font", "menu2.gf_priority.pins.number." .. i, nil, { "GameFontNormalSmall", tostring(i), T.colors.dim }, scope = "profile" },
        { "font", "menu2.gf_priority.pins.name." .. i, nil, { "GameFontHighlightSmall", "", T.colors.text }, scope = "profile" },
        { "font", "menu2.gf_priority.pins.status." .. i, nil, { "GameFontDisableSmall", "", T.colors.muted }, scope = "profile" },
    })
    local number, name, status = labels["menu2.gf_priority.pins.number." .. i],
        labels["menu2.gf_priority.pins.name." .. i], labels["menu2.gf_priority.pins.status." .. i]
    number:SetPoint("LEFT", row, "LEFT", 8, compact and 9 or 0)
    number:SetWidth(22)
    name:SetPoint("LEFT", number, "RIGHT", 4, 0)
    name:SetWidth(max(150, pinsCardW - (compact and 100 or 330)))
    name:SetJustifyH("LEFT")
    if compact then status:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 6)
    else status:SetPoint("RIGHT", row, "RIGHT", -176, 0) end
    status:SetWidth(compact and pinsCardW - 226 or 130)
    status:SetJustifyH(compact and "LEFT" or "RIGHT")
    local up = T.Button(row, "Up", 42, 20)
    local down = T.Button(row, "Down", 48, 20)
    local remove = T.Button(row, "Remove", 68, 20)
    remove:SetPoint("RIGHT", row, "RIGHT", -4, compact and -9 or 0)
    down:SetPoint("RIGHT", remove, "LEFT", -4, 0)
    up:SetPoint("RIGHT", down, "LEFT", -4, 0)
    CenterLabels(up, down, remove)
    RegisterAction(up, ctx, "pins.row." .. i .. ".up", "Move pinned player up")
    RegisterAction(down, ctx, "pins.row." .. i .. ".down", "Move pinned player down")
    RegisterAction(remove, ctx, "pins.row." .. i .. ".remove", "Remove pinned player")
    Schema.Custom(row, { id = "menu2.gf_priority.pins.row." .. i, kind = "pinRow",
        scope = "character", applyDomain = "priority", owner = row })
    return { frame = row, number = number, name = name, status = status, up = up, down = down, remove = remove }
end

-- The "Manual pins" card: header, paging, empty note, the pooled rows and the clear-all button.
local function BuildPinsCard(ctx, who, whoW, compact)
    local y, height = compact and -118 or -232, compact and 302 or 246
    local pinsCard = Schema.Build(ctx, who, { { "card", "menu2.gf_priority.prioritypage.pinsCard", nil, { "Manual pins", nil, 20, y,
        whoW - 40, height }, domain = "layout", scope = "profile" }, })["menu2.gf_priority.prioritypage.pinsCard"]
    local pinsCardW = whoW - 40
    local pinsStatus = TextRow(ctx, pinsCard, "menu2.gf_priority.prioritypage.pinsStatus", "", 16, -42,
        pinsCardW - 260, T.colors.muted)
    local prevPage = T.Button(pinsCard, "Previous", 72, 22)
    local nextPage = T.Button(pinsCard, "Next", 58, 22)
    local pageText = Schema.Build(ctx, pinsCard, { { "font", "menu2.gf_priority.prioritypage.pageText", nil, { "GameFontDisableSmall", "",
        T.colors.dim }, scope = "profile" }, })["menu2.gf_priority.prioritypage.pageText"]
    nextPage:SetPoint("TOPRIGHT", pinsCard, "TOPRIGHT", -16, -36)
    pageText:SetPoint("RIGHT", nextPage, "LEFT", -8, 0)
    prevPage:SetPoint("RIGHT", pageText, "LEFT", -8, 0)
    CenterLabels(prevPage, nextPage)
    RegisterAction(prevPage, ctx, "pins.page.previous", "Previous pinned players")
    RegisterAction(nextPage, ctx, "pins.page.next", "Next pinned players")
    local emptyPins = TextRow(ctx, pinsCard, "menu2.gf_priority.prioritypage.emptyPins",
        "No manual pins yet. In a group, hover an MSUF group frame and press the hotkey.", 18, -104,
        pinsCardW - 36, T.colors.muted, true)
    local pinRows = {}
    for i = 1, PIN_ROWS_PER_PAGE do pinRows[i] = BuildPinRow(ctx, pinsCard, pinsCardW, i, compact) end

    local clearPins = W.RoleButton(who, "Clear all", "danger", 92, 24)
    clearPins:SetPoint("TOPLEFT", who, "TOPLEFT", 24, y - height - 22)
    CenterLabels(clearPins)
    RegisterAction(clearPins, ctx, "pins.clear_all", "Clear all Priority Frame pins")
    TextRow(ctx, who, "menu2.gf_priority.prioritypage.hotkeyHint", "Use the hover hotkey above to add or remove players.",
        124, y - height - 25, whoW - 164, T.colors.muted, true)
    return { status = pinsStatus, prevPage = prevPage, nextPage = nextPage, pageText = pageText, emptyPins = emptyPins,
        rows = pinRows, clearPins = clearPins }
end

local PIN_WAIT_STATUS = {
    CAPACITY = "Saved · slots full",
    NOT_IN_GROUP = "Saved · not grouped",
    NOT_PRESENT = "Saved · not in current group",
    DISABLED = "Saved · Priority Frames disabled",
}

-- Up / Down click handler: moves the row's pin by `delta`, then refreshes the page.
local function PinMoveClick(ctx, delta, reason)
    return function(self)
        local gf = GF()
        if self._pinIndex and gf and type(gf.MovePriorityPin) == "function" and gf.MovePriorityPin(self._pinIndex, delta) then
            RequestPageRefresh(ctx, reason)
        end
    end
end

-- Paging, the pooled row refresh and the button handlers of the manual pin list.
local function BindPriorityPins(ctx, who, snap, ui)
    local pinPage = tonumber(M.gfPriorityPinPage) or 1
    local function SetPinPage(value)
        pinPage = max(1, floor((tonumber(value) or 1) + 0.5))
        M.gfPriorityPinPage = pinPage
        RequestPageRefresh(ctx, "priority-pin-page")
    end
    ui.prevPage:SetScript("OnClick", function() SetPinPage(pinPage - 1) end)
    ui.nextPage:SetScript("OnClick", function() SetPinPage(pinPage + 1) end)
    local function RefreshPins()
        local entries, state = snap.pins, snap.state
        local count = #entries
        local pages = max(1, math.ceil(count / PIN_ROWS_PER_PAGE))
        if pinPage > pages then
            pinPage = pages
            M.gfPriorityPinPage = pinPage
        end
        local first = (pinPage - 1) * PIN_ROWS_PER_PAGE + 1
        T.SetTranslatedText(ui.status, count == 1 and Tr("1 saved player") or M.Format("%d saved players", count))
        ui.pageText:SetText(tostring(pinPage) .. " / " .. tostring(pages))
        ui.prevPage:SetShown(pages > 1)
        ui.nextPage:SetShown(pages > 1)
        ui.pageText:SetShown(pages > 1)
        W.SetControlEnabled(ui.prevPage, pinPage > 1)
        W.SetControlEnabled(ui.nextPage, pinPage < pages)
        ui.emptyPins:SetShown(count == 0)
        W.SetControlEnabled(ui.clearPins, count > 0)
        for slot = 1, PIN_ROWS_PER_PAGE do
            local row = ui.rows[slot]
            local index = first + slot - 1
            local entry = entries[index]
            if entry then
                local active = entry.active == true
                local statusText
                if active and entry.isTank == true and state.autoTanks == true then
                    statusText = "Visible · auto tank"
                elseif active then
                    statusText = "Visible"
                elseif entry.waitingReason == "GROUP_FRAMES_DISABLED" then
                    statusText = state.inParty == true and "Saved · Party frames disabled"
                        or "Saved · Raid frames disabled"
                else
                    statusText = PIN_WAIT_STATUS[entry.waitingReason] or "Saved"
                end
                row.number:SetText(tostring(index))
                T.SetTranslatedText(row.name, entry.name or Tr("Unknown player"))
                row.status:SetText(statusText)
                local color = active and T.colors.accent or T.colors.muted
                row.status:SetTextColor(color[1], color[2], color[3], color[4] or 1)
                row.up._pinIndex = index
                row.down._pinIndex = index
                row.remove._pinIndex = index
                W.SetControlEnabled(row.up, index > 1)
                W.SetControlEnabled(row.down, index < count)
                row.frame:Show()
            else
                row.up._pinIndex, row.down._pinIndex, row.remove._pinIndex = nil, nil, nil
                row.frame:Hide()
            end
        end
        SetSectionBadgesAndStatus(who, {
            OnOffBadge(state.autoTanks == true, "Auto tanks", "Manual only"),
            { text = M.Format("%s slots", BadgeNumber(state.maxFrames or 5)), kind = "info" },
            { text = M.Format("%s saved", BadgeNumber(count)), kind = count > 0 and "accent" or "muted" },
        })
    end
    for i = 1, PIN_ROWS_PER_PAGE do
        local row = ui.rows[i]
        row.up:SetScript("OnClick", PinMoveClick(ctx, -1, "priority-pin-up"))
        row.down:SetScript("OnClick", PinMoveClick(ctx, 1, "priority-pin-down"))
        row.remove:SetScript("OnClick", function(self)
            local gf = GF()
            if self._pinIndex and gf and type(gf.RemovePriorityPin) == "function" and gf.RemovePriorityPin(self._pinIndex) then
                Feedback("Priority pin removed", "ok", 1.2)
                RequestPageRefresh(ctx, "priority-pin-removed")
            end
        end)
    end
    ui.clearPins:SetScript("OnClick", function()
        local gf = GF()
        if not (gf and type(gf.ClearPriorityPins) == "function") then return end
        ShowClearPinsPrompt(function()
            if gf.ClearPriorityPins() then
                SetPinPage(1)
                Feedback("All Priority pins cleared", "ok", 1.3)
            end
        end)
    end)
    TrackSectionRefresh(ctx, who, RefreshPins)
end

local function RegisterPriorityListener(ctx)
    M._priorityMenuListenerSerial = (M._priorityMenuListenerSerial or 0) + 1
    local listenerOwner = "Menu2Priority:" .. tostring(M._priorityMenuListenerSerial)
    local listenerActive = false
    local listenerGF
    local function RegisterListener()
        local gf = GF()
        if listenerActive or not (gf and type(gf.RegisterPriorityListener) == "function") then return end
        listenerActive = gf.RegisterPriorityListener(listenerOwner, function(reason)
            if ctx.wrapper and ctx.wrapper.IsShown and ctx.wrapper:IsShown() then
                RequestPageRefresh(ctx, "priority-listener-" .. tostring(reason or "change"))
            end
        end) == true
        listenerGF = listenerActive and gf or nil
        -- Cached pages can reopen after the menu spent minutes hidden. Marking
        -- the cold page data dirty here makes SelectPage run the shared snapshot
        -- exactly once without retaining roster events while the page is hidden.
        if listenerActive and type(M.MarkMenuDataDirty) == "function" then
            M.MarkMenuDataDirty("priority-page-shown")
        end
    end
    local function UnregisterListener()
        if not listenerActive then return end
        listenerActive = false
        local gf = listenerGF or GF()
        listenerGF = nil
        if gf and type(gf.UnregisterPriorityListener) == "function" then gf.UnregisterPriorityListener(listenerOwner) end
    end
    if ctx.wrapper and ctx.wrapper.HookScript then
        ctx.wrapper:HookScript("OnShow", RegisterListener)
        ctx.wrapper:HookScript("OnHide", UnregisterListener)
        if ctx.wrapper.IsShown and ctx.wrapper:IsShown() then RegisterListener() end
    end
end

-- Priority has no group preview. Its centre column hosts the same binding capture and pooled character
-- pin rows as its native page, with a visibility-scoped roster subscription.
function GP.BuildEditorPriorityTools(pageCtx, parent)
    local host = CreateFrame("Frame", nil, parent)
    local width, height = 420, 522
    host:SetSize(width, height)
    host:SetPoint("TOP", parent, "TOP", 0, 0)
    local ctx = setmetatable({ wrapper = host, refreshers = {} }, { __index = pageCtx })
    local snap = { state = {}, pins = {} }
    M.TrackRefresh(ctx, SnapshotRefresher(snap))
    host.binding = BuildBindingCapture(ctx, host, 24, -15, width - 48, true)
    host.pins = BuildPinsCard(ctx, host, width, true)
    BindPriorityPins(ctx, host, snap, host.pins)
    function host:RefreshTools()
        if not self:IsVisible() then return end
        for _, fn in ipairs(ctx.refreshers) do fn() end
    end
    RegisterPriorityListener(ctx)
    host:HookScript("OnShow", host.RefreshTools)
    M.TrackRefresh(pageCtx, function() host:RefreshTools() end)
    return host, width, height
end
