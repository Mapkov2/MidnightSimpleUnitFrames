-- Aura control widgets: tooltips, action buttons, the control registration of the search catalog, the spell lists and
-- priority drag of the aura-list tool and the maximum duration slider. The identity and apply model is Model_AuraControls.
local _, MSUF = ...
MSUF = MSUF or {}
local FILE = "Shell/Menu2/Tools/MSUF_Menu2_Tools_AuraControls.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local W, T = M.Widgets, M.Theme
local CreateFrame = CreateFrame
local max, min = math.max, math.min
local tonumber, tostring, type = tonumber, tostring, type
local Round = M.AuraSettings.Round
local AuraControlMeta = M.AuraControls.AuraControlMeta

local function RegisterAuraControl(ctx, widget, label, kind, path, classification, navigationKey)
    if not widget or type(M.RegisterSearchWidget) ~= "function" then return widget end
    local meta = AuraControlMeta(ctx, path, classification,
        type(navigationKey) == "table" and navigationKey or nil)
    meta.label = label
    meta.kind = kind
    if classification == "navigation" then
        meta.navigationKey = navigationKey
    elseif classification == "action" then
        if type(navigationKey) == "string" then meta.actionKey = navigationKey end
    end
    M.RegisterSearchWidget(widget, meta)
    return widget
end

local function RegisterAuraTextAction(ctx, widget, input, label, path, routeContract)
    if widget then
        widget._msuf2CommandAction = {
            kind = "button",
            valueKind = "text",
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.", set = function(value)
                value = tostring(value or "")
                if input and input.SetText then input:SetText(value) end
                local handler = type(widget.GetScript) == "function" and widget:GetScript("OnClick") or nil
                if type(handler) ~= "function" then return false end
                return handler(widget, "LeftButton", false)
            end,
        }
    end
    return RegisterAuraControl(ctx, widget, label, "button", path, "action", routeContract)
end

local function AddTooltip(widget, title, body)
    return M.AddTooltip(widget, title, body, {
        hook = true,
        titleAsLine = true,
        labelHit = true,
        labelHitWhenDisabled = true,
    })
end

local AURA_TOOLTIP_HELP = "Controls this aura lane independently. Always / Out of Combat / Modifier / Never under %s affect only unit and group frames. "
    .. "Auras only reuse the selected Blizzard/MSUF look and cursor placement."
local function AddAuraTooltipHelp(widget)
    return AddTooltip(widget, "Aura tooltip", M.Format(AURA_TOOLTIP_HELP, M.NavPath("opt_misc", "Unit frame tooltips")))
end

local function ActionButton(parent, label, width, role)
    if W.RoleButton then return W.RoleButton(parent, label, role or "normal", width or 90, 24) end
    if W.TopButton then return W.TopButton(parent, label, width or 90, 24) end
    local btn = T.Button(parent, label, width or 90, 24)
    if W.StyleTopActionButton then W.StyleTopActionButton(btn) end
    return btn
end

local function ConfigureAuraSpellPriorityDrag(row, handle, listChild, rowHeight, onDrop)
    if not (row and handle and listChild) then return end
    rowHeight = max(1, tonumber(rowHeight) or 1)
    row:SetMovable(true)
    handle:RegisterForDrag("LeftButton")
    handle:EnableMouse(true)
    local function SnapRow()
        local slot = max(1, tonumber(row._displayIndex) or 1)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", listChild, "TOPLEFT", 0, -((slot - 1) * rowHeight))
        row:SetPoint("TOPRIGHT", listChild, "TOPRIGHT", 0, -((slot - 1) * rowHeight))
    end
    local function ClearDragState(shouldSnap)
        if row.StopMovingOrSizing then row:StopMovingOrSizing() end
        if row.SetFrameStrata and row._msufA3OldStrata then row:SetFrameStrata(row._msufA3OldStrata) end
        row._msufA3OldStrata = nil
        row._msufA3Dragging = nil
        if shouldSnap == true then SnapRow() end
    end
    handle:HookScript("OnEnter", function()
        if row._dragEnabled ~= true or not row.SetBackdropBorderColor then return end
        local c = (T.colors and T.colors.coreBlue) or { 0.095, 0.360, 0.560, 0.95 }
        row:SetBackdropBorderColor(c[1], c[2], c[3], c[4] or 1)
    end)
    handle:HookScript("OnLeave", function()
        if not row.SetBackdropBorderColor then return end
        local c = (T.colors and (T.colors.cardBorder or T.colors.borderSoft)) or { 0.210, 0.230, 0.300, 0.78 }
        row:SetBackdropBorderColor(c[1], c[2], c[3], c[4] or 1)
    end)
    handle:SetScript("OnDragStart", function()
        if row._dragEnabled ~= true or not row._spellID then return end
        if GameTooltip then GameTooltip:Hide() end
        row._msufA3Dragging = true
        row._msufA3OldStrata = row.GetFrameStrata and row:GetFrameStrata() or nil
        if row.SetFrameStrata then row:SetFrameStrata("TOOLTIP") end
        row:StartMoving()
    end)
    handle:SetScript("OnDragStop", function()
        if row._msufA3Dragging ~= true then return end
        if row.StopMovingOrSizing then row:StopMovingOrSizing() end
        local _, centerY = row:GetCenter()
        local top = listChild.GetTop and listChild:GetTop()
        local count = max(1, tonumber(row._entryCount) or 1)
        local source = max(1, min(count, tonumber(row._displayIndex) or 1))
        local target, bestDistance = source, math.huge
        if centerY and top then
            local rowHalf = (row.GetHeight and row:GetHeight() or rowHeight) * 0.5
            for slot = 1, count do
                local distance = math.abs(centerY - (top - ((slot - 1) * rowHeight) - rowHalf))
                if distance < bestDistance then
                    target, bestDistance = slot, distance
                end
            end
        end
        local spellID = row._spellID
        ClearDragState(true)
        if spellID and target ~= source and type(onDrop) == "function" then onDrop(spellID, target) end
    end)
    row:HookScript("OnHide", function() ClearDragState(false) end)
end

-- Unit, custom and group filters store whole seconds. A bad edit must not turn a filter off.
local function ParseMaxDuration(value)
    local Fold = M.Search.Text.FoldSearchCase
    local text = Fold(value):match("^%s*(.-)%s*$")
    if text == "off" or text == Fold(M.Tr("Off")) then return 0 end
    local seconds = tonumber(text:match("^(%d+)%s*s?$"))
    if not seconds then
        local minutes, rest = text:match("^(%d+):([0-5]%d)$")
        if minutes then seconds = tonumber(minutes) * 60 + tonumber(rest) end
    end
    if seconds and seconds <= 180 then return seconds end
    M.ShowStatusFeedback("Enter a valid number.", "warning", 3)
    return false
end

--- The Maximum duration slider reads "Off" at 0 and "Ns" above it.
local function MaxDurationFormat(slider)
    if slider.SetValueBoxWidth then slider:SetValueBoxWidth(M.Theme.MeasureTabWidth(M.Tr("Off"), slider.editBox:GetWidth())) end
    if slider.SetValueFormatter then
        slider:SetValueFormatter(function(value)
            value = Round(value)
            return value <= 0 and M.Tr("Off") or (tostring(value) .. "s")
        end)
    end
    if slider.SetValueParser then slider:SetValueParser(ParseMaxDuration) end
end

local function ConfigureMaxDurationSlider(slider)
    if not slider then return slider end
    MaxDurationFormat(slider)
    AddTooltip(slider, "Maximum duration",
        "Off shows auras of any duration. Otherwise, auras whose total duration exceeds this number of seconds are hidden.")
    return slider
end

--- The blocked-spell list of a unit or group blacklist section: the empty
--- state text, a scroll list of rows (icon, name, Spell ID, Remove) built on
--- demand, and its repaint through the search query. opts.remove(spellID)
--- removes one entry; opts.removePath(value) names its Remove button.
--- The trimmed lower-case search query and the spell list entries whose
--- name or spell ID contains it (every entry for an empty query).
local function FilterSpellEntries(entries, searchValue)
    local query = tostring(searchValue or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local visible, normalize = {}, M.Search.Text.FoldSearchCase
    local wanted = normalize(query)
    for i = 1, #entries do
        local entry = entries[i]
        if query == "" or normalize(tostring(entry.text or "") .. " " .. tostring(entry.spellID or entry.value or "")):find(wanted, 1, true) then
            visible[#visible + 1] = entry
        end
    end
    return query, visible
end
--- A scrolling spell list in an aura section: the scroll frame at (24, y),
--- height px tall, and its child (childHeight px, default height), styled like
--- the other nested lists; the wheel scrolls step px (default one 44 px row).
local function SpellListScroll(section, y, inner, height, childHeight, step)
    local listScroll = PixelLayoutRegion(CreateFrame("ScrollFrame", nil, section))
    listScroll:SetPoint("TOPLEFT", section, "TOPLEFT", 24, y)
    listScroll:SetSize(inner - 20, height)
    local listChild = PixelLayoutRegion(CreateFrame("Frame", nil, listScroll))
    listChild:SetSize(inner - 44, childHeight or height)
    listScroll:SetScrollChild(listChild)
    M._StyleNestedAuraScrollFrame(listScroll, section, step or 44)
    return listScroll, listChild
end
--- Row i of a 44 px spell list: a 40 px card across the list child.
local function SpellListRow(listChild, i)
    local row = PixelLayoutRegion(CreateFrame("Frame", nil, listChild))
    row:SetPoint("TOPLEFT", listChild, "TOPLEFT", 0, -((i - 1) * 44))
    row:SetPoint("TOPRIGHT", listChild, "TOPRIGHT", 0, -((i - 1) * 44))
    row:SetHeight(40)
    if T.ApplyBackdrop then T.ApplyBackdrop(row, T.colors.panel2, T.colors.cardBorder or T.colors.borderSoft) end
    return row
end
--- A spell list row's icon (left edge at iconAnchor's iconRelPoint, x px
--- in), the name and Spell ID lines beside it and its Remove button.
local function SpellListRowLabels(row, iconAnchor, iconRelPoint, x)
    row.icon = PixelLayoutRegion(row:CreateTexture(nil, "ARTWORK"))
    row.icon:SetPoint("LEFT", iconAnchor, iconRelPoint, x, 0)
    row.icon:SetSize(28, 28)
    row.name = T.Font(row, "GameFontHighlightSmall", "", T.colors.text)
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 9, -1)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.id = T.Font(row, "GameFontDisableSmall", "", T.colors.muted)
    row.id:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 9, 1)
    row.remove = ActionButton(row, "Remove", 80)
    row.remove:SetPoint("RIGHT", row, "RIGHT", -8, 0)
end
--- Row i of a compact 24 px spell list: a 20 px button across the list child
--- with a 17 px icon and the spell name; a click runs onClick(row).
local function CompactSpellRow(listChild, i, onClick)
    local row = PixelLayoutRegion(CreateFrame("Button", nil, listChild))
    row:SetPoint("TOPLEFT", listChild, "TOPLEFT", 0, -((i - 1) * 24))
    row:SetPoint("TOPRIGHT", listChild, "TOPRIGHT", 0, -((i - 1) * 24))
    row:SetHeight(20)
    row.icon = PixelLayoutRegion(row:CreateTexture(nil, "ARTWORK"))
    row.icon:SetPoint("LEFT", row, "LEFT", 3, 0)
    row.icon:SetSize(17, 17)
    row.text = T.Font(row, "GameFontHighlightSmall", "", T.colors.text)
    row.text:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row:SetScript("OnClick", onClick)
    return row
end
local function BlockedSpellList(ctx, section, inner, offsetY, emptyText, opts)
    local Tr, MatchSuffix = M.AuraSettings.Tr, M.AuraSettings.MatchSuffix
    local empty = W.Text(section, emptyText, 24, -284 + offsetY, inner, T.colors.muted)
    local listScroll, listChild = SpellListScroll(section, -260 + offsetY, inner, 150)
    local rows = {}
    local function EnsureRow(i)
        local row = rows[i]
        if row then return row end
        row = SpellListRow(listChild, i)
        SpellListRowLabels(row, row, "LEFT", 7)
        row.remove:SetScript("OnClick", function()
            if row._spellID then opts.remove(row._spellID) end
        end)
        AddTooltip(row.remove, "Remove from blacklist", "Stops blocking this aura.")
        rows[i] = row
        return row
    end
    local list = {}
    --- Repaints the rows for the entries matching searchValue and the
    --- prepared header's count.
    function list.Paint(entries, searchValue, prepared)
        local query, visible = FilterSpellEntries(entries, searchValue)
        T.SetTranslatedText(prepared, M.Format("Blocked spells (%d)", #entries) .. MatchSuffix(query, #visible))
        T.SetTranslatedText(empty, #entries == 0 and Tr(emptyText) or M.Format("No results for \"%s\".", query))
        empty:SetShown(#visible == 0)
        listScroll:SetShown(#visible > 0)
        listChild:SetHeight(max(150, #visible * 44))
        for i = 1, max(#rows, #visible) do
            local row, entry = rows[i], visible[i]
            if entry then
                row = EnsureRow(i)
                row._spellID = entry.value
                row.icon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                local name = tostring(entry.text or entry.value or "Spell"):gsub("%s*%(#%d+%)$", "")
                row.name:SetText(name)
                row.id:SetText(entry.spellID and (M.Format("Spell ID %s", tostring(entry.spellID))) or tostring(entry.value or ""))
                RegisterAuraControl(ctx, row.remove, M.Format("Remove %s", name), "button", opts.removePath(entry.value), "action")
                if opts.schemaScope then M.ControlSchema.Owned(row.remove, opts.schemaScope, "auras") end
                row:Show()
            elseif row then
                row._spellID = nil
                row:Hide()
            end
        end
    end
    return list
end

--- A blacklist's blocked spells as a set keyed by tostring(spell id).
local function BlockedSet(entries)
    local blocked = {}
    for i = 1, #entries do blocked[tostring(entries[i].value)] = true end
    return blocked
end
--- The spell a blacklist's "Add spell" button adds: the selected preset
--- spell while it is not blocked yet, otherwise the first one that is not.
local function FirstUnblockedSpell(values, selected, blocked)
    for i = 1, #values do
        if values[i].value == selected and not blocked[tostring(selected)] then return selected end
    end
    for i = 1, #values do
        if values[i].value ~= nil and not blocked[tostring(values[i].value)] then return values[i].value end
    end
    return nil
end
--- The preset summary line ("n spells in this set - ...") and the enabled
--- state of the "Add set" and "Add spell" buttons for the blocked set.
local function PaintPresetSummary(selectedSummary, addSet, addSpell, setSpells, blocked, CurrentSpell)
    local missing = 0
    for i = 1, #setSpells do if not blocked[tostring(setSpells[i].value)] then missing = missing + 1 end end
    T.SetTranslatedText(selectedSummary, missing == 0
        and M.Format("%d spells in this set - all already blocked", #setSpells)
        or M.Format("%d spells in this set - %d can still be added", #setSpells, missing))
    W.SetControlEnabled(addSet, missing > 0)
    local selectedSpell = CurrentSpell()
    W.SetControlEnabled(addSpell, selectedSpell ~= nil and not blocked[tostring(selectedSpell)])
end

M.Assign(M.AuraControls, {
    ActionButton = ActionButton,
    AddAuraTooltipHelp = AddAuraTooltipHelp,
    AddTooltip = AddTooltip,
    BlockedSet = BlockedSet,
    BlockedSpellList = BlockedSpellList,
    CompactSpellRow = CompactSpellRow,
    ConfigureAuraSpellPriorityDrag = ConfigureAuraSpellPriorityDrag,
    MaxDurationFormat = MaxDurationFormat,
    ConfigureMaxDurationSlider = ConfigureMaxDurationSlider,
    FilterSpellEntries = FilterSpellEntries,
    FirstUnblockedSpell = FirstUnblockedSpell,
    PaintPresetSummary = PaintPresetSummary,
    RegisterAuraControl = RegisterAuraControl,
    RegisterAuraTextAction = RegisterAuraTextAction,
    SpellListRow = SpellListRow,
    SpellListRowLabels = SpellListRowLabels,
    SpellListScroll = SpellListScroll,
})
