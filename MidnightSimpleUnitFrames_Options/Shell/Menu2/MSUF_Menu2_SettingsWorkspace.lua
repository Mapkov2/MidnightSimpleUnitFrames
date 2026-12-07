local _, MSUF = ...
local M = MSUF.MSUF2
local W = M.Widgets
local Lists = {}
M.AuraLists = Lists

local scope, lane, owner = "player", "buff", nil
local groups = { party = true, raid = true, mythicraid = true }
local listed = { player = true, target = true, focus = true, pet = true, boss = true, arena = true,
    party = true, raid = true, mythicraid = true }
local partLanes = { Buffs = "buff", Debuffs = "debuff", ["Defensive Buffs"] = "custom4",
    ["Dots on target"] = "custom4", ["Spell indicators"] = "spells", ["Spell Indicators"] = "spells" }

local function Supported(unit)
    if not listed[unit] then return false end
    if groups[unit] then return MSUF.Client.SupportsGroupKind(unit) end
    return M.AurasParts and M.AurasParts.Model.UnitSupported(unit) and M.SupportsFrameScope(unit)
end

local function Choices(unit)
    local values = { { value = "buff", text = "Buff Blacklist", part = "Buffs" },
        { value = "debuff", text = "Debuff Blacklist", part = "Debuffs" } }
    if groups[unit] then
        values[#values + 1] = { value = "spells", text = "Spell Indicators", part = "Spell indicators" }
    else
        local limit = M.AurasParts.Model.CustomContainerMax()
        for i = 1, math.min(3, limit) do
            values[#values + 1] = { value = "custom" .. i, text = "Custom " .. i, part = "Custom container " .. i }
        end
        if limit >= 4 and unit ~= "pet" then
            local part = unit == "player" and "Defensive Buffs" or "Dots on target"
            values[#values + 1] = { value = "custom4", text = part, part = part }
        end
    end
    return values
end

local function Choice(unit, value)
    local choices = Choices(unit)
    for _, choice in ipairs(choices) do
        if choice.value == value then return choice end
    end
    return choices[1]
end

function Lists.Supports(unit, part)
    if not Supported(unit) or type(part) ~= "string" then return false end
    if part == "Auras" or part == "Buffs" or part == "Debuffs" then return true end
    if groups[unit] then return partLanes[part] == "spells" end
    return part:match("^Custom container [1-3]$") ~= nil or (unit ~= "pet" and partLanes[part] == "custom4")
end

function Lists.CurrentGroupScope()
    if owner and lane == "spells" and groups[scope] then return scope end
end

local function Call(fn, ...) return fn(...) end
-- What a part's list is called: the card's title, and the name the editor's search finds the card by.
local function Title(key)
    local selected = partLanes[key]
    return selected == "debuff" and "Debuff Blacklist" or selected == "custom4" and "Tracked Spells"
        or key:find("^Custom container") and "Whitelist" or "Buff Blacklist"
end
-- The list a part edits, with the calls the full tool makes: a blacklist (group, or a unit lane), a container's whitelist, and
-- for the player's Defensive Buffs the predefined spells as switches. add is absent where the tool takes presets only; count is
-- the saved list's length, read without building its entries.
local function Source(unit, key)
    local model, selected = M.AurasParts.Model, partLanes[key]
    local slot = tonumber(key:match("^Custom container ([1-3])$")) or selected == "custom4" and 4
    local source = { title = Title(key), read = Call, write = Call }
    if groups[unit] then
        local mode = M.CLASSIC_AURA_FILTERS_REDUCED == true and "auras" or "visual"
        function source.entries() return model.GroupBlacklistEntries(unit, selected) end
        function source.count() return model.GroupBlacklistCount(unit, selected) end
        function source.remove(value) return model.RemoveGroupBlacklistSpell(unit, selected, value) end
        function source.apply() M.AuraGroupSettings.QueueGroupScope(unit, mode) end
        if selected == "buff" then source.add = function(value) return model.AddGroupBlacklistSpell(unit, selected, value) end end
        return source
    end
    local tool = not slot and "blacklist" or slot < 4 and "whitelist" or unit == "player" and "defensives" or "dots"
    local view = { page = "uf_" .. unit, prepareKind = "unitAuraWorkspace", prepareValue = (slot and "custom" .. slot or selected) .. "_" .. tool }
    source.read, source.write = M.UnitEditorAuraRows.Invoker(view, nil, "read"), M.UnitEditorAuraRows.Invoker(view, nil, "write")
    function source.apply() M.AuraControls.ApplyUnit(nil, unit) end
    if not slot then
        function source.entries() return model.BlacklistEntries(unit, selected) end
        function source.count() return model.BlacklistCount(unit, selected) end
        function source.remove(value) return model.RemoveBlacklistSpell(unit, value, selected) end
        if selected == "buff" or unit ~= "player" then source.add = function(value) return model.AddBlacklistSpell(unit, value, selected) end end
        -- The aura on the unit can carry another ID than the typed spell: the full editor's check in its words. The verdict is
        -- left for that editor too, which offers to block the other ID.
        function source.verify(value)
            local id = model.ResolveSpellInputID(value)
            local found = id and model.FindLiveBlacklistAura(unit, id, selected)
            M.auraBlacklistVerify = found and { unit = unit, lane = selected, status = found.status, enteredID = id, name = found.name,
                suggestID = found.suggestID, suggestName = found.suggestName }
            if not found then return end
            if found.status == "active" then
                return M.Format("%s (#%d) is active on this frame right now - blacklist entry verified.", tostring(found.name or "Spell"), id)
            end
            return M.Format("#%d is not active on this frame, but %s is currently active as #%d. "
                .. "The aura's ID can differ from your cast's Spell ID.", id, tostring(found.suggestName or "Spell"), found.suggestID)
        end
        return source
    end
    function source.entries() return model.CustomContainerSpellEntries(unit, slot) end
    function source.count() return model.CustomContainerSpellCount(unit, slot) end
    function source.remove(value) return model.RemoveCustomContainerSpell(unit, slot, value) end
    function source.add(value) return model.AddCustomContainerSpell(unit, slot, value, slot == 4 or nil) end
    if tool == "defensives" and model.PlayerDefensiveClassEntries then
        function source.switches() return model.PlayerDefensiveClassEntries(true) end
        function source.on(id) return model.PlayerDefensiveSpellEnabled(unit, id) end
        function source.set(id, on) return model.SetPlayerDefensiveSpellEnabled(unit, id, on) end
    end
    return source
end
-- The card's lines and the number its title shows: a predefined spell is a switch (on is true or false), a list entry is removable.
local function Lines(source)
    local lines, on = {}, 0
    if source.switches then
        for _, entry in ipairs(source.switches()) do
            local enabled = source.on(entry.spellID) and true or false
            if enabled then on = on + 1 end
            lines[#lines + 1] = { id = entry.spellID, spellID = entry.spellID, text = entry.text, icon = entry.icon, on = enabled }
        end
    end
    local entries = source.entries()
    for _, entry in ipairs(entries) do
        local id = entry.value or entry.spellID
        lines[#lines + 1] = { id = id, spellID = entry.spellID or tonumber(id), text = entry.text, icon = entry.icon }
    end
    return lines, #entries + on
end
-- Why an add changed nothing. Only a container's add names its reason; a blacklist refuses an unknown spell and a second entry alike.
local REFUSED = { ["item-no-aura"] = "This item applies no aura to track.", full = "This list is full.", unchanged = "Already in this list." }
local function Refused(why, value)
    if not why and M.AurasParts.Model.ResolveSpellInputID(value) then why = "unchanged" end
    return REFUSED[why] or "No spell found for this ID, link or name."
end

-- The list card of a part's Basics: the title with the count, a box that adds a typed spell, the entries with a remove button (or
-- an On/Off button) each, and the button that opens the full tool (presets, live scan, search, order). SHOWN entries show until
-- "Show all"; every write is one undo step named after the list and repaints the part.
local CARD, SHOWN, LINE = "menu2.aura_lists.card", 6, 24
-- Counts what can change a list under a card: the cards' writes and the full editor closing.
local written = 0
local function BuildCard(ui, setting, source, ctx, row, width, Enabled)
    local T = M.Theme
    local title = T.Font(row, "GameFontNormal", "", T.colors.text, "section")
    title:SetPoint("TOPLEFT", 0, -2)
    local top, lines, expanded, input, add, note, said = 24, {}, false, nil, nil, nil, nil
    local function CanWrite() return Enabled() and not M.IsConfigCombatLocked() end
    -- text is what the card says under its box about the last add; any later write clears it.
    local function Changed(changed, text)
        if not (changed or text or said) then return end
        said = text
        if changed then
            written = written + 1
            source.apply()
        end
        ui:RefreshSelection()
    end
    local function Button(parent, label, buttonWidth, height, history)
        local button = T.CenterButtonLabel(T.Button(parent, label, buttonWidth, height, { history = history, noSearch = true }))
        button._msuf2HistoryLabel = source.title
        return button
    end
    if source.add then
        row._msuf2CursorY = -top
        input = W.TextInput(row, "Spell ID, link or name", width - 64)
        add = Button(row, "Add", 58, 24, true)
        add:SetPoint("LEFT", input, "RIGHT", 6, 0)
        add:SetScript("OnClick", function()
            local value = input:GetText()
            if value == "" or not CanWrite() then return end
            local changed, why = source.write(source.add, value)
            -- A refused entry stays in the box beside the reason; an entry of a unit blacklist is checked against the frame's auras.
            if changed then input:SetText("") end
            Changed(changed, source.verify and source.verify(value) or not changed and M.Tr(Refused(why, value)) or nil)
        end)
        input:SetOnValueCommitted(function() add:Click("LeftButton") end)
        top = top + 54
        note = T.Font(row, "GameFontHighlightSmall", "", T.colors.accent2, "supporting")
        note:SetPoint("TOPLEFT", 0, -top)
        note:SetWidth(width)
        note:SetJustifyH("LEFT")
        note:SetWordWrap(true)
    end
    local empty = T.Font(row, "GameFontHighlightSmall", source.add and "No spells in this list. Add one above."
        or "No spells in this list. Add one in the full list editor.", T.colors.muted, "supporting")
    empty:SetPoint("TOPLEFT", 0, -top - 2)
    local list = CreateFrame("Frame", nil, row)
    list:SetPoint("TOPLEFT", 0, -top)
    list:SetSize(width, LINE)
    local function Line(index)
        local line = M.AuraControls.CompactSpellRow(list, index)
        local act = Button(line, "", 62, 20, true)
        act:SetPoint("RIGHT", 0, 0)
        line.id = T.Font(line, "GameFontDisableSmall", "", T.colors.muted, "supporting")
        line.id:SetPoint("RIGHT", act, "LEFT", -6, 0)
        T.StyleFontString(line.text, T.colors.text, 1, "supporting")
        -- The entry's name greys with its button.
        act._msuf2Title = line.text
        act:SetScript("OnClick", function()
            local entry = line.entry
            if not CanWrite() then return end
            if entry.on == nil then Changed((source.write(source.remove, entry.id)))
            else Changed((source.write(source.set, entry.id, not entry.on))) end
        end)
        line.text:SetPoint("RIGHT", line.id, "LEFT", -6, 0)
        line.text:SetJustifyH("LEFT")
        line.text:SetWordWrap(false)
        line.act, lines[index] = act, line
        return line
    end
    local more = Button(row, "", width, 20, false)
    more:SetScript("OnClick", function()
        expanded = not expanded
        ui:RefreshSelection()
    end)
    local open = Button(row, "Open full list editor", width, 26, false)
    -- Without a box the full editor is the way to add: its button is the card's main action.
    if not source.add then T.ApplyButtonRole(open, "primary") end
    open._msuf2EditorTool = true
    -- The card's title greys with the row's control, and the row's reason line ends where the title does.
    open._msuf2Title = title
    open:SetScript("OnClick", function()
        -- The tool opens on the part the card sits in (Auras lists both blacklists), at the card's list.
        if open:IsVisible() then Lists.Open(ui.scope, ui.inspectedKey, partLanes[setting.listPart]) end
    end)
    local entries, count, seenWritten, seenData, seenSaved, paintedOn, paintedExpanded, paintedSaid
    M.TrackRefresh(ctx, function()
        local data, saved, on = M._msuf2MenuDataRevision, source.read(source.count), CanWrite()
        local same = seenWritten == written and seenData == data and seenSaved == saved
        if same and paintedOn == on and paintedExpanded == expanded and paintedSaid == said then return end
        -- The list (names, icons, order) is read only when it can have changed: a card or the full editor wrote, the menu's data
        -- changed (undo, reset, profile), or the saved count moved. A write to a row beside the card (a slider tick) is none of these.
        if not same then entries, count = source.read(Lines, source) end
        seenWritten, seenData, seenSaved, paintedOn, paintedExpanded, paintedSaid = written, data, saved, on, expanded, said
        local shown = expanded and #entries or math.min(#entries, SHOWN)
        T.SetTranslatedText(title, M.Tr(source.title) .. " (" .. count .. ")")
        local y = top
        if note then
            note:SetShown(said ~= nil)
            if said then
                T.SetTranslatedText(note, said)
                y = y + note:GetStringHeight() + 6
            end
        end
        list:SetPoint("TOPLEFT", 0, -y)
        empty:SetPoint("TOPLEFT", 0, -y - 2)
        for index = 1, math.max(#lines, shown) do
            local line, entry = lines[index], index <= shown and entries[index]
            if entry then
                line = line or Line(index)
                line.entry = entry
                line.icon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                T.SetTranslatedText(line.text, (tostring(entry.text or entry.id):gsub("%s*%(#%d+%)$", "")))
                T.SetTranslatedText(line.id, entry.spellID and "#" .. entry.spellID or "")
                line.act:SetText(entry.on == nil and "Remove" or entry.on and "On" or "Off")
                T.ApplyButtonRole(line.act, entry.on and "success" or "normal")
                W.SetControlEnabled(line.act, on)
                line:Show()
            elseif line then
                line:Hide()
            end
        end
        empty:SetShown(#entries == 0)
        y = y + math.max(shown * LINE, #entries == 0 and 22 or 0)
        more:SetShown(#entries > SHOWN)
        if #entries > SHOWN then
            more:SetText(expanded and M.Tr("Show fewer") or M.Format("Show all (%d)", #entries), true)
            more:SetPoint("TOPLEFT", 0, -y)
            y = y + 24
        end
        open:SetPoint("TOPLEFT", 0, -y - 2)
        row:SetHeight(y + 32)
        W.SetControlEnabled(open, on)
        if add then
            W.SetControlEnabled(add, on)
            W.SetControlEnabled(input, on)
        end
    end)
    return M.ControlSchema.Custom(open, { id = setting.control, kind = "button", labelKey = "Open full list editor", scope = "auras",
        applyDomain = "menuState", ephemeralReason = "Opens the list editor; the entries beside it write through the aura model." })
end
-- Only the frame being off greys the card (the row's frame gate): the rows beside it write the same list while its lane is off.
M.EditorSpecs.AddRow(CARD, function(env)
    local ui, setting = env.ui, env.setting
    local source = Source(setting.listUnit, setting.listPart)
    return { kind = "custom", tip = M.EditorSpecs.Tip("Open full list editor", "Presets, live scan, search and ordering for this list."),
        build = function(ctx, row, width, _, Enabled) return BuildCard(ui, setting, source, ctx, row, width, Enabled) end }
end)

-- Spell indicators are the Spell Icons page in the inspector: every row of the part under its card of the page, cards and rows in
-- the page's order. No row is left for a second tab, so the part shows one list whose cards fold.
local SPELL_CARDS = {
    { "Choose Spells", "spell.spec", "spell.preview_all", "slot.1" },
    { "Edit Spell", "selected.layer", "multi_spec.selector", "multi_spec.tracked", "note.shared", "selected.spell_ids",
        "spell.selected_aura", "selected.enabled", "selected.only_mine", "selected.auto_blacklist" },
    { "Show on Frame", "placed.type", "placed.anchor", "placed.size", "placed.barwidth", "placed.growth", "placed.iconeffect",
        "placed.barsmoothfill", "placed.barshowtimer", "placed.bartimeranchor", "placed.bartimerx", "placed.bartimery", "selected.color" },
    { "Highlight Health Bar", "frame.type", "frame.priority", "frame.alpha", "frame.thickness", "frame.layer", "frame.color" },
    { "Spell Icon Style", "spell.icon_zoom", "spell.icon_scale", "style.alpha", "style.showtooltip", "style.animate-new-icons",
        "note.icon_skin" },
    { "Cooldown Text", "style.showcooldowntext", "style.showcooldownswipe", "style.cooldownsize", "style.cooldownanchor", "style.cooldownx",
        "style.cooldowny", "style.cooldownswipereverse", "style.cooldowndecimalseconds" },
    { "Stack Count", "style.showstacks", "style.stacksize", "style.stackanchor", "style.stackx", "style.stacky" },
    { "Duration Bar", "style.showdurationbar", "style.durationbarheight", "style.durationbardisplay", "style.durationbarposition",
        "style.durationbardirection" },
}
local spellRanks = {}
for index, card in ipairs(SPELL_CARDS) do
    for place = 2, #card do spellRanks[card[place]] = { index * 100 + place, card[1] } end
end
-- The tile grid and the preview switch are page controls the catalog lists for no group (the grid for Mythic Raid only); the two
-- notes are the page's hint lines.
local SPELL_ROWS = { { "tile.slot.1", "Add custom group spell indicator", "button" }, { "preview_all", "Preview all spells", "toggle" },
    { "note.shared", "Shared entries apply to every spec.", "text" }, { "note.icon_skin", "Icon Skin", "text" } }
local function SpellCards(part, unit)
    local listed = {}
    for _, s in ipairs(part.settings) do listed[s.control] = true end
    for _, row in ipairs(SPELL_ROWS) do
        local id = "menu2.gf_auras.group.spell." .. row[1]
        if not listed[id] then
            part.settings[#part.settings + 1] = { key = id, control = id, page = "gf_auras", kind = row[3], label = row[2], group = "look",
                savedKey = row[3] == "toggle" and "menu.gfPreviewAllSpecSpellIcons" or "gf_" .. unit .. ".spellIndicators" }
        end
    end
    for index, s in ipairs(part.settings) do
        local rank = spellRanks[s.control:match("([^.]+%.[^.]+)$")]
        -- A row of no card (a lane selector, listed only as a search hit) follows the cards: the part never splits into two tabs.
        s.basicRank, s.basics = rank and rank[1] or 1000 + index, true
        if rank then s.detailGroup = rank[2] end
    end
end

function Lists.AddPart(parts, unit)
    if not Supported(unit) then return end
    local page = groups[unit] and "gf_auras" or "uf_" .. unit
    for _, part in ipairs(parts) do
        local supported = Lists.Supports(unit, part.key)
        if supported and partLanes[part.key] == "spells" then SpellCards(part, unit)
        elseif supported then
            -- Auras lists both blacklists, a card each, in this order (the Basics sort keeps no order among equal ranks).
            for place, list in ipairs(part.key == "Auras" and { "Buffs", "Debuffs" } or { part.key }) do
                part.settings[#part.settings + 1] = { key = CARD .. "\031" .. part.key .. (list ~= part.key and "\031" .. list or ""),
                    control = CARD, savedKey = "menu.auraLists", page = page, kind = "button", label = Title(list), group = "list",
                    detailGroup = "List", basics = true, basicRank = (place - 1) / 2, listUnit = unit, listPart = list }
            end
        end
    end
    M.UnitEditorAuraRows.AddAppearanceLinks(parts, page)
    parts[#parts + 1] = { key = "Aura lists", label = "Aura lists", category = "Auras", utility = not groups[unit], settings = {} }
end

-- The width of the tool frame's scroll: the frame ends 12 before the body's edge and insets its scroll by
-- 8 and 16; one more unit stays inside the pixel-snapped scroll. Content built wider than that was shrunk
-- by FitList to a fractional scale, which cut "Buff Blacklist" and "Add spell".
local function PaneWidth(ui)
    local columns = ui.columns
    return columns and columns.inspectorX + columns.inspector - columns.previewX - 37 or ui.ctx.width - 210
end

local function FitList(ui)
    local entry = ui.auraListEntry
    if entry then
        local width = ui.auraListTool.scroll:GetWidth()
        entry.wrapper:SetScale(math.min(1, math.max(1, width) / entry.auraContentWidth))
    end
end

function Lists.Hide(ui)
    if not ui or not ui.auraListEntry then return end
    ui.auraListEntry.wrapper:Hide()
    ui.auraListTool.frame:Hide()
    ui.auraListEntry = nil
    -- The tool may have changed a list: the inspector's rows (the list card) read again.
    written = written + 1
    ui.controlRevision = (ui.controlRevision or 0) + 1
    ui.refreshEditorControls = true
    if owner == ui then owner = nil end
    ui.inspector:Show()
    ui.previewColumn:Show()
end

function Lists.RefreshEmbedded(ctx)
    if not (ctx and ctx.key == "aura_lists" and ctx.entry.editorSource) then return false end
    if owner and owner.auraListEntry == ctx.entry then M.RequestRefresh(ctx, "editor-aura-list") end
    return true
end

local function ShowList(ui)
    if not ui.previewColumn then return false end
    if owner and owner ~= ui then Lists.Hide(owner) end
    owner = ui
    local tool = ui.auraListTool
    if not tool then
        tool = M.EditorPilot.CreateToolFrame(ui, function()
            local key = ui.inspectedKey == "Aura lists" and Choice(ui.scope, lane).part or ui.inspectedKey
            ui:SelectPart(key, true, ui.inspectedSetting)
        end)
        ui.auraListTool = tool
        local title = M.Theme.Font(tool.frame, "GameFontNormal", "", M.Theme.colors.text, "section")
        title:SetPoint("LEFT", tool.back, "RIGHT", 12, 0)
        title:SetJustifyH("LEFT")
        title:SetWordWrap(false)
        tool.title = title
        local selector = W.Dropdown(tool.frame, "Container", function() return Choices(ui.scope) end, 168)
        selector:ClearAllPoints()
        selector:SetPoint("RIGHT", tool.frame, "TOPRIGHT", -16, -17)
        selector._msuf2Title:Hide()
        selector:SetOnValueChanged(function(value) Lists.Open(ui.scope, ui.inspectedKey, value) end)
        tool.selector = selector
        tool.scroll:HookScript("OnSizeChanged", function() FitList(ui) end)
        M.TrackRefresh(ui.ctx, function()
            if owner == ui and ui.auraListEntry and tool.frame:IsVisible() then M.RunEntryRefreshers(ui.auraListEntry) end
        end)
    end
    local scroll = tool.scroll
    local entry = M.BuildPageEntry("aura_lists", "editor")
    if not entry then return false end
    if ui.auraListEntry and ui.auraListEntry ~= entry then ui.auraListEntry.wrapper:Hide() end
    ui.auraListEntry = entry
    local part = ui.partByKey[ui.inspectedKey]
    local browse = part.key == "Aura lists" or part.key == "Auras"
    tool.selector:SetShown(browse)
    if browse then tool.selector:SetValue(lane) end
    local label = ui.mod.adapter.PartLabel and ui.mod.adapter.PartLabel(part, scope) or part.label
    M.Theme.SetTranslatedText(tool.title, M.Tr(ui.mod.spec.scopeLabels[scope]) .. "  ›  " .. M.Tr(label or part.key))
    tool.title:SetPoint("RIGHT", browse and tool.selector or tool.frame, browse and "LEFT" or "RIGHT", -12, 0)
    ui.inspector:Hide()
    ui.previewColumn:Hide()
    local frame = entry.wrapper
    if scroll:GetScrollChild() ~= frame then
        frame:SetParent(scroll)
        frame:ClearAllPoints()
        scroll:SetScrollChild(frame)
        scroll:SetVerticalScroll(0)
    end
    tool.frame:Show()
    FitList(ui)
    frame:Show()
    M.RunEntryRefreshers(entry, { force = true })
    return true
end

function Lists.Select(ui, part)
    if not part or part.key ~= "Aura lists" then Lists.Hide(ui) return false end
    if scope ~= ui.scope then scope, lane = ui.scope, "buff" end
    return ShowList(ui)
end

function Lists.Open(unit, part, tool)
    if M.BlockCombatAction() then return false end
    local current = M.activeKey == "gf_editor" and M.GroupEditor.CurrentScope()
        or M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI.scope
    unit = unit or (Supported(current) and current) or scope
    if not Supported(unit) then return false end
    local container = part and part:match("^Custom container ([1-3])$")
    local selected = tool or partLanes[part] or (container and "custom" .. container) or (scope == unit and lane) or "buff"
    local open = groups[unit] and M.GroupEditor.Open or M.EditorPilot.Open
    local ui = open(unit)
    if not ui then return false end
    local choice = Choice(unit, selected)
    scope, lane = unit, choice.value
    local key = part or (tool and choice.part) or "Aura lists"
    if key == "Auras" and not ui.partByKey[key] then key = "Aura lists" end
    if key == "Spell Indicators" then key = "Spell indicators" end
    if ui.inspectedKey ~= key then
        if not ui:SelectPart(key, true) then return false end
        if key == "Aura lists" then return ui.auraListEntry ~= nil end
    end
    return ShowList(ui)
end

function Lists.OpenSetting(ui, setting)
    local lane
    local toolSelector = setting.control:match("%.group%-workspace%.lane%.%a+%.tool%-selector$")
        or setting.control:match("%.group%-workspace%.container%-selector$")
    if setting.page == "gf_auras" then
        if setting.control:find(".group.spell.", 1, true) or setting.savedKey and setting.savedKey:find("spellIndicators",1,true)
            and setting.control:find("selector",1,true) then lane = "spells"
        else lane = setting.control:match("%.lane%.(%a+)%.blacklist%.") end
    elseif setting.prepareKind == "unitAuraWorkspace" then
        local tab, tool = setting.prepareValue:match("^(%w+)_(%w+)$")
        if tool == "blacklist" or tool == "whitelist" or tool == "dots" or tool == "defensives" then lane = tab end
    end
    if not lane then return end
    if not Lists.Open(ui.scope, toolSelector and "Aura lists" or nil, lane) then return false end
    local suffix = setting.control:gsub("^menu2%.[^.]+%.", "")
    local entry = ui.auraListEntry
    local selector = ui.auraListTool.selector
    if toolSelector and selector:IsVisible() then
        if M.Theme.PlayNeonFlash then M.Theme.PlayNeonFlash(selector, "info") end
        return true
    end
    for _, widget in ipairs(entry.searchWidgets) do
        local id = widget._msuf2RuntimeControlId
        if id and id:match("^menu2%.aura_lists%.(.+)$") == suffix and widget:IsVisible() then
            -- The spell grid answers with its "+" tile, the control the hit names.
            for _, tile in ipairs(widget._tiles or {}) do
                if tile._isAddTile and tile:IsVisible() then widget = tile end
            end
            if M.Theme.PlayNeonFlash then M.Theme.PlayNeonFlash(widget, "info") end
            return true
        end
    end
    -- A spell's dependent rows are selectable once that spell is placed.
    return false
end

local function BuildSpellList(ctx, builder, unit)
    -- Before SelectPage activates the wrapper, bind the native grid's initial reads.
    -- Subsequent clicks resolve the visible list via GroupPage.CurrentScope.
    local previousScope = M.editorGroupScope
    M.editorGroupScope = unit
    MSUF.RunLabeledStep("group spell list", function()
        M.GroupPage.BuildSpellIndicatorsSection(ctx, builder, function() M.RequestRefresh(ctx, "MSUF2_AURA_LISTS") end)
        local section = ctx.entry.sections.si
        if section and section._msuf2CollapsibleEntry then section._msuf2CollapsibleEntry.SetOpenImmediate(true) end
    end, function()
        M.editorGroupScope = previousScope
    end)
end

local function Build(ctx)
    if ctx.hiddenBuild then return end
    local unit, selected = scope, lane
    ctx.auraSettingsPage = groups[unit] and "gf_auras" or "uf_" .. unit
    if ctx.entry.editorSource and owner then
        local width = math.max(550, PaneWidth(owner))
        ctx.entry.auraContentWidth = width
        ctx.wrapper:SetWidth(width)
        ctx.width, ctx.fullWidth = width - 24, width - 24
    end
    local b = W.PageBuilder(ctx)
    -- A heading spans its section: a width measured before the section font arrived cut "Buff Blacklist".
    local Section = b.Section
    function b:Section(...)
        local section = Section(self, ...)
        section.title:SetPoint("TOPRIGHT", section, "TOPRIGHT", -16, -12)
        section.title:SetJustifyH("LEFT")
        return section
    end
    if selected == "spells" then
        BuildSpellList(ctx, b, unit)
    elseif groups[unit] then
        M.AurasParts.BuildCompactGroupAuraBlacklist(ctx, b, unit, selected)
    else
        local slot = tonumber(selected:match("^custom(%d+)$"))
        local tool = not slot and "blacklist" or slot < 4 and "whitelist" or unit == "player" and "defensives" or "dots"
        local setting = { page = "uf_" .. unit, prepareKind = "unitAuraWorkspace", prepareValue = selected .. "_" .. tool }
        local read = M.UnitEditorAuraRows.Invoker(setting)
        local first = #ctx.refreshers + 1
        if slot then read(M.BuildAuras3CompactCustomWorkspace, ctx, b, unit, slot, tool)
        else read(M.AurasParts.BuildCompactUnitAuraBlacklist, ctx, b, unit, selected) end
        for i = first, #ctx.refreshers do
            local refresh = ctx.refreshers[i]
            ctx.refreshers[i] = function() read(refresh) end
        end
        ctx.wrapper:HookScript("OnHide", M.UnitEditorAuraRows.Release)
    end
    ctx:SetContentHeight(math.abs(b.y) + 32)
end

M.RegisterEditorSource("aura_lists", { title = "Aura lists", build = Build, version = 2,
    variantKey = function() return scope .. "_" .. lane end })

local editSources = { ["open-settings"] = true, ["unit-popup"] = true, ["cast-popup"] = true, ["aura-popup"] = true,
    ["mover-inspect"] = true }
local castParts = { casttime = "Castbar time", casttext = "Castbar text", casttarget = "Cast target text", casticon = "Castbar icon" }
local auraParts = { buff = "Buffs", debuff = "Debuffs" }
local textSlots = { left = "Left", center = "Center", right = "Right" }
local unitParts = { frame = "Whole frame", bounds = "Whole frame", hp = "HP Text", name = "Name and texts",
    text = "Name and texts", power = "Power Text", health = "Health", healthbar = "Health", powerbar = "Power", castbar = "Castbar",
    portrait = "Portrait", trinket = "Status icons", auras = "Auras", buff = "Buffs", debuff = "Debuffs" }
local groupParts = { frame = "Whole group", name = "Name", health = "Health", hp = "Health", power = "Power",
    powerbar = "Power", portrait = "Portrait", auras = "Auras", range = "Range fade" }
local groupInspectParts = { healthbar = "Health", hp = "Health text", power = "Power text", targethighlight = "Target Highlight" }

function M.OpenEditModeEditor(page)
    local req = MSUF.PublicGlobals.MSUF_EM2_MenuFocusRequest
    if type(req) ~= "table" or not req.explicit or req.consumed or not editSources[req.source] then return end
    page = M.ALIASES[page or ""] or page
    if not page or req.pageKey and (M.ALIASES[req.pageKey] or req.pageKey) ~= page then return end
    local scope = page:match("^uf_(%a+)$")
    local open, part
    if scope and M.SupportsFrameScope(scope) then
        local aura = req.source == "mover-inspect" and req.component == "auras" and req.slot
        open, part = M.EditorPilot.Open, castParts[req.component] or auraParts[aura] or unitParts[req.component] or "Whole frame"
        local custom = (aura or req.component or ""):match("^custom([1-4])$")
        if custom then
            if custom ~= "4" then part = "Custom container " .. custom
            else part = scope == "player" and "Defensive Buffs" or "Dots on target" end
        end
        if req.key == "classpower" then part = "Class resource"
        elseif req.key == "power_player" then part = "Power" end
    elseif page == "classpower" and req.key == "classpower" then
        scope, part, open = "player", "Class resource", M.EditorPilot.Open
    elseif page == "opt_castbar" and req.source == "cast-popup" then
        scope, part, open = "all frames", "Castbar", M.EditorPilot.Open
    elseif M.GroupEditor and page:match("^gf_") then
        scope = (req.key or ""):match("^gf_(%a+)$")
        if scope ~= "priority" and not groups[scope] then return end
        local exact = req.source == "mover-inspect" and groupInspectParts[req.component]
        part, open = exact or groupParts[req.component] or "Whole group", M.GroupEditor.Open
    end
    if not open then return end
    req.consumed = true
    local ui = open(scope, part)
    if ui then
        local suffix = req.source == "mover-inspect" and textSlots[req.slot]
        local text = req.component == "hp" and "hp" or req.component == "power" and "power"
        if suffix and text and ui.inspectedKey == part then
            local key = text .. suffix
            local box = ui.unitBox or ui.groupBox
            local handle = ui.unitBox and MSUF.UFPreviewSelection.FindHandle(box, key)
                or ui.groupBox and box._handles[key]
            if handle then M.PreviewSelectionBar.SelectHandle(box, handle) end
        end
        return ui
    end
    req.consumed = nil
end
