local _, MSUF = ...
local M = MSUF.MSUF2
local W, AP, T = MSUF.ProfileWorkbench, M.AdvancedPage, M.Theme
local state = { point = 0, preset = "deuteranopia", variant = "" }
local PAGE = "profiles"
local function Refresh()
    local page = M.activeKey or PAGE
    local profiles = M.cache.profiles
    if page == "profiles" and profiles and profiles.sections.workbench_review
        and (state.reviewPage ~= "profiles" or not state.review) then
        M.ProfileSyncPage.RebuildKeepingDraft()
        return
    end
    M.ProfileVariantPage.Dirty()
    M.RequestRefresh(nil, "profile-workbench")
end
-- Choosing, filtering, paging and restore points replace no settings: only the workbench's own sections draw again, so
-- unsaved drafts in the other profile editors stay.
local drawRevision = 0
local function DrawStamp() return drawRevision end
local function Redraw()
    drawRevision = drawRevision + 1
    local profiles = M.cache.profiles
    if profiles then profiles._msuf2RefreshRevision = nil end
    M.RequestRefresh(nil, "profile-workbench")
end
local function Result(ok, why, refresh)
    if not ok then M.ShowStatusFeedback(M.Tr(tostring(why or "Action unavailable")), "danger", 6)
    else (refresh or Refresh)() end
    return ok
end
local function Meta(id, classification)
    if PAGE == "opt_colors" and id:sub(1, 7) == "review." then id = "accessibility." .. id end
    return M.ControlMeta("profile_tools", "profiles", id, classification or "ephemeral", { pageKey = PAGE })
end
local function Text(section, label, y, width)
    return M.ProfileVariantPage.Row(nil, section, { "text", "workbench.text." .. tostring(y), nil,
        { label, 20, y, width - 40, T.colors.muted } })
end
local function Button(section, label, id, x, y, action, width, classification)
    local meta = Meta(id, classification or "action")
    local widget = M.ProfileVariantPage.Row(nil, section, { "button", meta.controlId, nil,
        { label, width or 180, T.controlHeights.button }, meta = meta })
    -- The callers place a line of 28: the button stands in its middle, and the click target stays as tall as the line.
    widget:SetPoint("TOPLEFT", section, "TOPLEFT", x, y - (28 - T.controlHeights.button) / 2)
    widget:SetHitRectInsets(0, 0, -(28 - T.controlHeights.button) / 2, -(28 - T.controlHeights.button) / 2)
    widget:SetText(M.Tr(label))
    widget:SetScript("OnClick", action)
    AP.RegisterControl(widget, meta, label, "button")
    return widget
end
local function RestoreDraft(self)
    -- The edit box has restored its text without firing a user edit.
    self._msufWorkbenchInputChanged(self:GetText(), true)
end
local function SetDraftText(widget, text)
    if widget:GetText() ~= text then widget:SetText(text) end
end
-- Both window sizes share a draft but retain their own edit boxes.
local function RefreshDraft(widget, text)
    if not widget:HasFocus() then SetDraftText(widget, text or "") end
end
local function Input(section, label, id, x, y, width, initial, set, onFocus)
    local meta = Meta(id)
    local widget = M.ProfileVariantPage.Row(nil, section, { "textinput", meta.controlId, nil, { label, width }, bind = AP.NativeInput, preserveInput = true })
    M.Widgets.MoveWidget(widget, section, x, y, width)
    -- A title may use the 20 unit gap after its field: "Maximum aspect ratio (width / height)" wrapped onto the field.
    if widget._msuf2Title then widget._msuf2Title:SetWidth(width + 20) end
    SetDraftText(widget, initial or "")
    widget._msufWorkbenchInputChanged = set
    if widget._msufWorkbenchInputHooked ~= true then
        widget._msufWorkbenchInputHooked = true
        if onFocus then widget:HookScript("OnEditFocusGained", onFocus) end
        widget:HookScript("OnTextChanged", function(self, user)
            if user then self._msufWorkbenchInputChanged(self:GetText()) end
        end)
        widget:HookScript("OnEscapePressed", RestoreDraft)
    end
    AP.RegisterControl(widget, meta, label, "editbox")
    return widget
end
local function Drop(ctx, section, label, id, values, get, set, x, y, width)
    local meta = Meta(id)
    local widget = M.ProfileVariantPage.Row(ctx, section, { "dropdown", meta.controlId, nil, { label, values, width }, bind = function(drop)
        M.Widgets.MoveWidget(drop, section, x, y, width)
        M.BindDropdownWidget(ctx, drop, get, set, meta)
        AP.RegisterControl(drop, meta, label, "dropdown", values)
    end })
    return widget
end
local function Editor(ctx, builder, width, draw, section, readStamp)
    local owner = PAGE
    local editor = M.ProfileVariantPage
    editor.Editor({ ctx = ctx, b = builder, section = section }, function(current)
        PAGE = owner
        if section then return draw(current.ctx, section, width) end
        local proxy = setmetatable({}, { __index = builder })
        function proxy:CollapsibleSection(id, title, height, open)
            return editor.Section(current, id, title, height, open)
        end
        draw(current.ctx, proxy, width)
    end, readStamp)
end
-- A part in a lazy section of its own: the editor draws into the body once it builds.
local function LazyEditor(ctx, builder, width, id, title, height, open, draw, readStamp)
    builder:LazyCollapsibleSection(id, title, height, open, function(section)
        section._msuf2ProfileRows = {}
        PAGE = "profiles"
        Editor(ctx, builder, width, draw, section, readStamp)
    end, { deferOpen = true })
end
local function ColorByte(channel)
    return math.floor(channel * 255 + 0.5)
end
-- One short line a player reads: On / Off, a color as #RRGGBB, the size of a
-- group of settings, or the value itself. Never the saved table's raw keys.
local function Value(value)
    if value == nil then return M.Tr("Not set (default)") end
    if type(value) == "boolean" then return M.Tr(value and "On" or "Off") end
    if type(value) == "table" then
        local r, g, b = value.r or value[1], value.g or value[2], value.b or value[3]
        -- Three numbers from 0 to 1 are a color; any other table is a group of settings.
        if type(r) == "number" and type(g) == "number" and type(b) == "number"
            and math.min(r, g, b) >= 0 and math.max(r, g, b) <= 1 then
            return string.format("#%02X%02X%02X", ColorByte(r), ColorByte(g), ColorByte(b))
        end
        local count = 0
        for _ in pairs(value) do count = count + 1 end
        return count == 1 and M.Tr("1 setting") or M.Format("%d settings", count)
    end
    return tostring(value):sub(1, 240)
end
local function Label(change)
    return M.ProfileVariantPage.FieldLabel(change.path)
end
local function BeginNameEdit()
    -- An untouched name uses the default label. An explicitly cleared name stays empty.
    state.nameWasUnset = state.name == nil
end
local function SetName(value, cancelled)
    if cancelled and state.nameWasUnset then value = nil end
    state.name = value
end
-- An import and the Suite save versions outside this section: the newest one's number tells that the list changed.
local function TimelineStamp()
    local newest = W.Points(true)[1]
    return (newest and newest.id or 0) .. ":" .. drawRevision
end
local function Timeline(ctx, section, width)
    Text(section, "Save a named version of your current settings. Up to 12 versions are kept; the oldest is removed first.", -16, width)
    local name = Input(section, "Restore point name", "version.name", 20, -60, width - 40, state.name, SetName, BeginNameEdit)
    ctx:AddRefresher(function() RefreshDraft(name, state.name) end)
    Button(section, "Save restore point", "version.save", 20, -133,
        function()
            local ok, why = W.Checkpoint(state.name or M.Tr("Restore point"))
            Result(ok, why, Redraw)
        end)
    local values = { { value = 0, text = "Choose a restore point" } }
    local names = {}
    for _, point in ipairs(W.Points(true)) do
        local label = point.automatic and M.Tr(point.label) or point.label
        local stamp = point.time and date("%Y-%m-%d %H:%M", point.time) or tostring(point.id)
        names[point.id] = label
        values[#values + 1] = { value = point.id, text = stamp .. " - " .. label, translate = false }
    end
    Drop(ctx, section, "Saved versions", "version.select", values, function() return state.point end,
        function(value) state.point = value end, 220, -114, math.max(160, width - 240))
    Button(section, "Restore selected version", "version.restore", 20, -184, function() Result(W.Restore(state.point)) end, 220)
    -- Restore saves a checkpoint first; a deleted point is gone, so it asks.
    Button(section, "Delete restore point", "version.delete", 254, -184, function()
        local id = state.point
        local function Delete()
            local ok, why = W.DeletePoint(id)
            return Result(ok, why, Redraw)
        end
        if not names[id] then return Delete() end
        M.ShowPrompt("MSUF2_CONFIRM_DELETE_RESTORE_POINT", {
            text = M.Format("Delete restore point \"%s\"?", names[id]),
            accept = DELETE or M.Tr("Delete"),
            cancel = CANCEL or M.Tr("Cancel"),
            onAccept = Delete,
        })
    end)
end
local function ImportReviewValid()
    return state.reviewPage == "profiles" and state.review ~= nil and M.profileImportCreateNew ~= true
        and state.reviewSource == M.profileImportString and state.reviewProfile == M.EnsureDB()
end
local REVIEW_SIZE = 100
local filterEdit
local function BeginFilterEdit(self)
    filterEdit = self
    -- TextInputFocus just read the field, which may still show the previous review's filter.
    if self._msuf2EditStartText ~= state.changeQuery then
        self:SetText(state.changeQuery)
        self._msuf2EditStartText = state.changeQuery
    end
end
local function StartReview(review, page)
    if state.reviewPage ~= page then filterEdit = nil end
    state.review, state.reviewPage = review, page
    state.change, state.changeQuery, state.changeStart = review and review.changes[1], "", 1
    -- The next key can arrive before the redraw, while the same filter still has focus.
    if filterEdit and filterEdit:HasFocus() and filterEdit:IsVisible() then
        SetDraftText(filterEdit, "")
        filterEdit._msuf2EditStartText = ""
    end
end
local function ReviewRows(ctx, section, width)
    local review = state.reviewPage == PAGE and state.review
    if not review then return end
    -- Picker numbers belong to this drawing only. Keep the actual row across a reorder.
    local values, visible, picked = {}, {}
    local count, selected = 0, 0
    local normalize = M.Search.Text.FoldSearchCase
    local filter, first = state.changeQuery, state.changeStart
    local query = normalize(filter)
    local function CurrentPage()
        return state.review == review and filter == state.changeQuery and first == state.changeStart
    end
    for i, change in ipairs(review.changes) do
        if change.selected then selected = selected + 1 end
        local label = query ~= "" and Label(change)
        if not label or normalize(label):find(query, 1, true) then
            count = count + 1
            if count >= first and #values < REVIEW_SIZE then
                local text = M.Format(change.selected and "Accept: %s" or "Keep: %s", label or Label(change))
                values[#values + 1] = { value = i, text = text, translate = false }
                visible[i] = change
                if change == state.change then picked = i end
            end
        end
    end
    picked = picked or values[1] and values[1].value or 0
    Input(section, "Find a changed setting", "review.find", 20, -146, width - 40, state.changeQuery,
        function(value)
            if value == state.changeQuery then return end
            state.changeQuery, state.changeStart = value, 1
            Redraw()
        end, BeginFilterEdit)
    Button(section, "Filter changes", "review.filter", 20, -201, Redraw)
    if count > REVIEW_SIZE then
        local function Turn(offset)
            local target = first + offset
            if not CurrentPage() or target < 1 or target > count then return end
            state.changeStart = target
            Redraw()
        end
        local prev = Button(section, "Previous", "review.previous", 210, -201, function() Turn(-REVIEW_SIZE) end, 100, "ephemeral")
        local nextPage = Button(section, "Next", "review.next", 320, -201, function() Turn(REVIEW_SIZE) end, 100, "ephemeral")
        M.Widgets.SetControlEnabled(prev, first > 1)
        M.Widgets.SetControlEnabled(nextPage, first + REVIEW_SIZE <= count)
        local pages = M.Format("%d / %d", math.ceil(first / REVIEW_SIZE), math.ceil(count / REVIEW_SIZE))
        M.ProfileVariantPage.Row(nil, section, { "text", "workbench.review.pages", nil,
            { pages, 432, -207, width - 452, T.colors.muted } })
    end
    if count == 0 then
        values[1] = { value = 0, text = query == "" and M.Tr("No changes") or M.Format('No results for "%s".', state.changeQuery),
            translate = false, disabled = true }
    end
    local change = visible[picked]
    state.change = change
    local picker = Drop(ctx, section, "Changes to review", "review.change", values, function() return picked end,
        function(value)
            if not CurrentPage() or not visible[value] then return end
            picked, state.change = value, visible[value]
            Redraw()
        end, 20, -249, width - 40)
    if M.Widgets.IsDropdownOpen(picker) then M.Widgets.CloseDropdown() end
    M.Widgets.SetControlEnabled(picker, count > 0)
    if change then
        Text(section, M.Format("Before: %s", Value(change.before)), -309, width)
        Text(section, M.Format("After: %s", Value(change.value)), -339, width)
        Button(section, change.selected and "Keep current value" or "Accept this change", "review.toggle", 20, -379,
            function()
                if not CurrentPage() or state.change ~= change then return end
                change.selected = not change.selected
                Redraw()
            end, 220)
    end
    Button(section, "Keep positions", "review.positions", 20, -421,
        function() W.Preserve(review, "positions", true) Redraw() end)
    Button(section, "Keep fonts", "review.fonts", 220, -421,
        function() W.Preserve(review, "fonts", true) Redraw() end)
    Button(section, "Select all changes", "review.all", 20, -461, function()
        for _, item in ipairs(review.changes) do item.selected = true end
        Redraw()
    end)
    Button(section, "Clear selection", "review.none", 220, -461, function()
        for _, item in ipairs(review.changes) do item.selected = false end
        Redraw()
    end)
    local apply = Button(section, "Apply selected changes", "review.apply", 20, -505, function()
        if state.review ~= review or (state.reviewPage == "profiles" and not ImportReviewValid()) then return end
        -- A clear click can precede the deferred repaint that disables this button.
        for _, item in ipairs(review.changes) do
            if item.selected then
                local ok, why = W.CommitReview(review)
                if ok then state.review, state.change = nil, nil end
                return Result(ok, why)
            end
        end
    end, 220)
    M.Widgets.SetControlDisabledReason(apply, "Select at least one change.")
    M.Widgets.SetControlEnabled(apply, selected > 0)
    Text(section, M.Format("%d matches - %d of %d changes selected", count, selected, #review.changes), -549, width)
end
-- The card leaves the page flow with its header, so no empty gap stays behind.
local function ShowReviewCard(section, shown)
    local entry = section._msuf2CollapsibleEntry
    entry.outer._msuf2FlowHidden = not shown or nil
    entry.outer:SetShown(shown)
    entry.builder:RequestRelayoutCollapsibles()
end
local function HideImportReview(page)
    local section = page and page.sections.workbench_review
    if section and not section._msuf2CollapsibleEntry.outer._msuf2FlowHidden then ShowReviewCard(section, false) end
end
local function Import(ctx, builder, width)
    if not ImportReviewValid() then return end
    local section = builder:CollapsibleSection("workbench_review", "Review imported settings", 590, true)
    if section._msuf2CollapsibleEntry.outer._msuf2FlowHidden then ShowReviewCard(section, true) end
    ReviewRows(ctx, section, width)
end
-- The list shows every settings page, so each menu change makes it stale. A closed section keeps
-- its last list, whatever changed, and reads the new one when it opens.
local function InspectorStamp(editor, drawn)
    if drawn and not editor.section._msuf2CollapsibleEntry.open then return false end
    return (M._msuf2MenuDataRevision or 0) .. ":" .. drawRevision
end
local function Inspector(ctx, section, width)
    local changes, why = W.Changes()
    local values, kept = {}, nil
    for i, change in ipairs(changes or {}) do
        values[#values + 1] = { value = i, text = Label(change), translate = false }
        if MSUF.ProfileFields.Equal(change.path, state.inspectedPath) then kept = i end
    end
    -- The chosen setting keeps its place in a list that grew or shrank; a revert may have just removed it.
    state.inspected = kept or math.min(state.inspected or 1, math.max(1, #values))
    local hasChanges = #values > 0
    if not hasChanges then values[1] = { value = 1, text = why and "Unavailable" or "No changes" } end
    local selectChange = Drop(ctx, section, "Changed from factory defaults", "inspector.select", values,
        function() return state.inspected end, function(value)
            state.inspected, state.inspectedPath = value, nil
            Redraw()
        end, 20, -30, width - 40)
    M.Widgets.SetControlDisabledReason(selectChange, why or "No changes")
    M.Widgets.SetControlEnabled(selectChange, hasChanges)
    local change = changes and changes[state.inspected]
    state.inspectedPath = change and change.path
    if change then
        Text(section, M.Format("Effective value: %s", Value(change.effective)), -92, width)
        Text(section, M.Format("Factory value: %s", Value(change.default)), -122, width)
        Text(section, M.Format("Source: %s", M.Tr(change.source)), -152, width)
        Button(section, "Revert this setting", "inspector.revert", 20, -190, function() Result(W.Revert(change)) end)
    elseif why then Text(section, why, -92, width) end
end
local function Accessibility(ctx, builder, width)
    local reviewing = state.reviewPage == "opt_colors" and state.review ~= nil
    local section = builder:CollapsibleSection("workbench_accessibility", "Color vision accessibility", reviewing and 590 or 155, true)
    Drop(ctx, section, "Color preset", "accessibility.preset", {
        { value = "deuteranopia", text = "Deuteranopia" }, { value = "protanopia", text = "Protanopia" },
        { value = "tritanopia", text = "Tritanopia" } }, function() return state.preset end,
        function(value)
            state.preset = value
            if state.reviewPage == "opt_colors" and state.review then
                state.review = nil
                Redraw()
            end
        end, 20, -30, width - 40)
    Button(section, "Review accessibility changes", "accessibility.review", 20, -92, function()
        local review, why = W.Accessibility(state.preset)
        StartReview(review, "opt_colors")
        if not review then Result(false, why) end
        Redraw()
    end, 250)
    Button(section, "Open live color preview", "accessibility.preview", 284, -92,
        function() M.SetMenuStateValue("colorsPainterCategory", "unit") M.RebuildPageKeepingScroll("opt_colors") end, 230)
    ReviewRows(ctx, section, width)
end
local function BindDisplayBound(field, value)
    -- A new edit can start before the queued refresh, even if the previous edit just ended.
    if field:HasFocus() then field:ClearFocus() end
    local text = tostring(value)
    SetDraftText(field, text)
    return text
end
local function BeginDisplayNameEdit()
    state.displayNameStartDB = state.displayNameDB
end
local function SetDisplayName(value, cancelled)
    if cancelled then
        -- Escape restores the name's original profile, even before the menu redraws.
        state.displayNameDB = state.displayNameStartDB
        if state.displayNameDB ~= MSUF_DB then value = nil end
    else
        state.displayNameDB = MSUF_DB
    end
    state.displayName = value
end
-- A retained editor can return to the same profile after the other width edited a different one.
local displayRevision = 0
local function DisplayStamp()
    if state.displayDB ~= MSUF_DB or state.displayProfile ~= MSUF_ActiveProfile then
        state.displayDB, state.displayProfile = MSUF_DB, MSUF_ActiveProfile
        state.variant, state.displayName = "", nil
        state.displayNameDB, state.displayNameStartDB = nil, nil
        displayRevision = displayRevision + 1
    end
    return displayRevision .. ":" .. drawRevision
end
local function Display(ctx, section, width)
    local schema, schemaError = M.ProfileVariantPage.ReadSchema()
    local entries = schema and schema.entries or {}
    local values, byName = {}, {}
    for _, entry in ipairs(entries) do
        values[#values + 1] = { value = entry.name, text = entry.name, translate = false }
        byName[entry.name] = entry.conditions.display or false
    end
    local available, selected = #values > 0, byName[state.variant] ~= nil
    if not selected then
        state.variant = ""
        state.width, state.aspect, state.maxWidth, state.maxAspect = nil, nil, nil, nil
        table.insert(values, 1, { value = "", text = "Choose a variant", disabled = true })
    end
    local conditions
    local picker = Drop(ctx, section, "Profile variant", "display.variant", values, function() return state.variant end,
        function(value)
            state.variant = value
            local disp = byName[value]
            state.width = BindDisplayBound(conditions[1], disp and disp.minWidth or 0)
            state.aspect = BindDisplayBound(conditions[2], disp and disp.minAspect or 0)
            state.maxWidth = BindDisplayBound(conditions[3], disp and disp.maxWidth or 32000)
            state.maxAspect = BindDisplayBound(conditions[4], disp and disp.maxAspect or 8)
            Redraw()
        end, 20, -30, width - 40)
    M.Widgets.SetControlDisabledReason(picker, schemaError or "Create variant")
    M.Widgets.SetControlEnabled(picker, available)
    local minWidth = Input(section, "Minimum display width", "display.width", 20, -100, (width - 60) / 2, state.width or "0",
        function(value) state.width = value end)
    local minAspect = Input(section, "Minimum aspect ratio (width / height)", "display.aspect", (width + 20) / 2, -100,
        (width - 60) / 2, state.aspect or "0", function(value) state.aspect = value end)
    local maxWidth = Input(section, "Maximum display width", "display.maxwidth", 20, -164, (width - 60) / 2, state.maxWidth or "32000",
        function(value) state.maxWidth = value end)
    local maxAspect = Input(section, "Maximum aspect ratio (width / height)", "display.maxaspect", (width + 20) / 2, -164,
        (width - 60) / 2, state.maxAspect or "8", function(value) state.maxAspect = value end)
    local save = Button(section, "Save display condition", "display.save", 20, -228, function()
        local w, a = tonumber(state.width or "0"), tonumber(state.aspect or "0")
        local mw, ma = tonumber(state.maxWidth or "32000"), tonumber(state.maxAspect or "8")
        if not w or not a or not mw or not ma then return Result(false, "Enter a valid number.") end
        local ok, why = W.DisplayRule(state.variant, w, a, mw, ma)
        Result(ok, why, Redraw)
    end, 230)
    conditions = { minWidth, minAspect, maxWidth, maxAspect, save }
    M.Widgets.SetControlsDisabledReason(conditions, schemaError or (available and "Choose a profile variant." or "Create variant"))
    M.Widgets.SetControlsEnabled(conditions, selected)
    Text(section, "Record frame positions and relative scale in the selected variant. Display changes apply only when its match changes.", -268, width)
    local name = Input(section, "New display variant name", "display.name", 20, -323, width - 40, state.displayName,
        SetDisplayName, BeginDisplayNameEdit)
    if ctx.displayRevision ~= displayRevision then
        ctx.displayRevision = displayRevision
        for i = 1, 5 do
            local field = i == 5 and name or conditions[i]
            if field._msuf2EditStartText ~= nil then field._msuf2EditStartText = field:GetText() end
        end
    end
    ctx:AddRefresher(function()
        RefreshDraft(minWidth, state.width or "0")
        RefreshDraft(minAspect, state.aspect or "0")
        RefreshDraft(maxWidth, state.maxWidth or "32000")
        RefreshDraft(maxAspect, state.maxAspect or "8")
        RefreshDraft(name, state.displayName)
    end)
    local record = Button(section, "Record a variant for this display", "display.record", 20, -383, function()
        local ok, why = W.BeginDisplayLayout(state.displayName)
        if ok then
            M.ProfileVariantPage.EditorBar(ctx)
            local EM = MSUF.Require("MSUF_EM2", "Shell/Menu2/Public/MSUF_Menu2_Profiles_Workbench.lua")
            if not EM.State.IsActive() then M.ToggleMSUFEditMode() end
        end
        Result(ok, why)
    end, 280)
    M.Widgets.SetControlDisabledReason(name, schemaError)
    M.Widgets.SetControlDisabledReason(record, schemaError)
    M.Widgets.SetControlEnabled(name, not schemaError)
    M.Widgets.SetControlEnabled(record, not schemaError)
end
local UI = { Refresh = Refresh }
M.ProfileWorkbenchUI = UI
function UI.Owner(page) PAGE = page end
function UI.Profiles(ctx, builder, width, part)
    PAGE = "profiles"
    if part == "versions" then LazyEditor(ctx, builder, width, "workbench_versions", "Restore points", 240, true, Timeline, TimelineStamp)
    elseif part == "display" then LazyEditor(ctx, builder, width, "workbench_display", "Variants for your display", 440, false, Display, DisplayStamp)
    elseif part == "review" then
        local page = ctx.entry
        local slot, order = #builder.layoutEntries + 1, #builder.collapsibles + 1
        -- Each retained width owns its card. The import and its selection are shared.
        function page.RefreshImportReview()
            if state.reviewPage ~= "profiles" or not state.review then return HideImportReview(page) end
            if page.sections.workbench_review or not ImportReviewValid() or M.IsConfigCombatLocked() then return end
            PAGE = "profiles"
            -- Defer the builder's layout until both lists have the final order.
            local building = ctx._msuf2Building
            ctx._msuf2Building = true
            Editor(ctx, builder, width, Import, nil, DrawStamp)
            ctx._msuf2Building = building
            if #builder.layoutEntries > slot then
                table.insert(builder.layoutEntries, slot, table.remove(builder.layoutEntries))
                table.insert(builder.collapsibles, order, table.remove(builder.collapsibles))
            end
            if not building then builder:RequestRelayoutCollapsibles() end
        end
        ctx:AddRefresher(page.RefreshImportReview)
        page.RefreshImportReview()
    elseif part == "inspector" then
        LazyEditor(ctx, builder, width, "workbench_inspector", "Changed settings and sources", 245, false, Inspector, InspectorStamp)
    end
end
function UI.HasReview() return ImportReviewValid() end
function UI.ImportChanged(text)
    if state.reviewPage ~= "profiles" or not state.review then return end
    if text == state.reviewSource and ImportReviewValid() then return end
    state.review, state.change = nil, nil
    HideImportReview(M.cache.profiles)
end
function UI.ReviewImport(text, legacyRetailSource)
    if M.profileImportCreateNew == true or M.BlockCombatAction() then return false end
    text = text or ""
    local review, why, line = W.ReviewImport(text, legacyRetailSource, M.profileIncludeBindings ~= false)
    M.profileImportString = text
    state.reviewSource, state.reviewProfile = text, M.EnsureDB()
    StartReview(review, "profiles")
    if not review then return Result(false, line or why) end
    Redraw()
    local page = M.cache.profiles
    if page and page.RefreshImportReview then page.RefreshImportReview() end
    return true
end
function UI.Colors(ctx, builder)
    PAGE = "opt_colors"
    Editor(ctx, builder, math.max(520, builder.width or ctx.width or 640), Accessibility, nil, DrawStamp)
end
-- Direct old page links remain useful.
M.ALIASES.profile_tools = "profiles"
