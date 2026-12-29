-- menu_editor_reason_contract_smoke.lua <repoRoot> <flavor>
--
-- Every greyed editor row says why, and the reason carries its switch as data.
-- 1. W.TurnOnReason / TurnOffReason / ReasonChain hand back the text, the untranslated switch label and on/off.
-- 2. The row line and its link resolve from that data when M.Tr translates the reason template and the switch label.
-- 3. In every unit scope, All frames and every group scope, every part, with the gating switches at their defaults and all
--    off (and all on in the unit editor): no row is greyed (enabled = false) without a reason, except a row under its own
--    block head (entry.block == "row": the head above is the gate), a row only the part's override switch greys (its row says so)
--    and the rows on the allowlist, each with the one line of why it names no switch. A gradient pad's four arrows are held
--    to the same rule.
-- 4. The same sweep holds every dropdown choice to N16: no raw anchor word ("TOPLEFT") and no raw frame name ("UIParent").
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
        local meta, units = getmetatable(env), { target=true, player=true }
        local index = meta.__index
        meta.__index = function(t, key)
            if units[key:match("^MSUF_(.+)$")] then return nil end
            return index(t, key)
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, db, core = mw.M, mw.env.MSUF_DB, mw.core
local W, Specs, Overrides = M.Widgets, M.EditorSpecs, M.UnitEditorOverrides

-- 1. The reason closures.
local text, label, off = W.TurnOnReason("Health gradient")()
assert(text == 'Turn on "Health gradient" to change this.' and label == "Health gradient" and not off, "TurnOnReason lost its switch")
text, label, off = W.TurnOffReason("Slug")()
assert(text == 'Turn off "Slug" to change this.' and label == "Slug" and off == true, "TurnOffReason lost its switch")
assert(W.TurnOnReason("A", function() return true end)() == nil and W.TurnOffReason("A", function() return true end)() == nil,
    "a met condition still speaks")
local chain = W.ReasonChain(nil, W.TurnOnReason("A", function() return true end), W.TurnOffReason("B"), W.TurnOnReason("C"))
text, label, off = chain()
assert(text and label == "B" and off == true, "ReasonChain dropped the switch of the reason that spoke")
text, label, off = W.ReasonChain(W.TurnOnReason("C"))()
assert(label == "C" and not off, "ReasonChain dropped an on-switch")

text, label, off = W.SetValueReason("Width behavior", "Manual width")()
assert(text == "Needs Width behavior: Manual width" and label == "Width behavior" and off == "value", "SetValueReason lost its choice")
assert(W.SetValueReason("A", "B", function() return true end)() == nil, "a met value still speaks")
local function Editor(page, start)
    assert(M.Open("home"))
    mw:RunTimers()
    assert(M.Open(page))
    mw:RunTimers()
    local ui = assert(M.cache[start].editorUI)
    ui.body:SetSize(1250, 540)
    -- Tall enough that every row of a part is painted at once.
    ui.inspectorPanel:SetSize(380, 6000)
    ui:Layout()
    return ui
end
local function Show(ui, scope, part)
    assert(ui:SetScope(scope) and ui:SelectPart(part, true, nil, "all"))
    ui:RefreshSelection()
    World.OpenSections(ui)
    mw:RunTimers()
end
local function Row(ui, label)
    for _, entry in ipairs(ui.entries) do
        if entry.setting and entry.setting.label == label then return ui.currentRows.widgets[entry.setting.key], entry.setting end
        if entry.switch and entry.switch.label == label then
            local cache = ui.currentRows
            local heading = (entry.section and cache.disclosures or cache.headers)[entry.heading]
            assert(heading and heading.presence == ui.unitEditorWidgets[entry.switch.key] and heading.presence:IsVisible(),
                "missing visible heading switch " .. label)
            return heading, entry.switch
        end
        -- In the unit editor's homes a styled section's rows are its tile group's.
        local holder = entry.custom and ui.currentRows.widgets[entry.custom.key]
        for _, tile in ipairs(holder and holder.entries or {}) do
            if tile.setting.label == label then return tile.frame, tile.setting end
        end
    end
    error("no row labelled " .. label .. " in " .. ui.scope .. " > " .. ui.inspectedKey)
end

-- 2. A translated client. M.Tr turns the template of the reason, the row line and the switch's name; the row still names the
-- switch and its link still reveals it. (The test stubs the core translator, so no locale file is touched.)
do
    local ui = Editor("uf_player", "uf_editor")
    local flashed = {}
    M.Theme.PlayNeonFlash = function(frame) flashed[#flashed + 1] = frame end
    -- Health strength sits under its own block head, where no line shows (menu_editor_blocks_smoke covers that); here it has none.
    local Entries = M.UnitEditorSections.Entries
    M.UnitEditorSections.Entries = function(...)
        local entries = Entries(...)
        for _, entry in ipairs(entries) do entry.block = nil end
        return entries
    end
    -- A unit frame lists a home's entries (UnitEditorHomes), cleared the same way.
    local HomeEntries = M.UnitEditorHomes.Entries
    M.UnitEditorHomes.Entries = function(...)
        local entries = HomeEntries(...)
        for _, entry in ipairs(entries) do entry.block = nil end
        return entries
    end
    db.player.hlOverride = true
    Show(ui, "player", "Health")
    local strength, setting = Row(ui, "Health strength")
    assert(strength.needsLine and strength.needsLine.needs == "Needs Health gradient ›", "no English reason line to start from")
    local Translate = core.Translate
    local TRANSLATED = { ['Turn on "%s" to change this.'] = 'Schalte "%s" ein, um dies zu aendern.', ["Needs %s"] = "Braucht %s",
        ["Health gradient"] = "Gesundheitsverlauf" }
    core.Translate = function(value) return TRANSLATED[value] or Translate(value) end
    Show(ui, "player", "Health")
    strength = Row(ui, "Health strength")
    local line = strength.needsLine
    assert(line and line:IsShown() and line.needs == "Braucht Gesundheitsverlauf ›" and line.goal,
        "the row line lost its switch under a translated template: " .. tostring(line and line.needs))
    local reason = W.DisabledReasonText(ui.unitEditorWidgets[setting.key])
    assert(reason == 'Schalte "Health gradient" ein, um dies zu aendern.', "the hover reason lost its template: " .. tostring(reason))
    World.FireScript(line, "OnClick", "LeftButton")
    mw:RunTimers()
    local gradient = select(2, Row(ui, "Health gradient"))
    assert(ui.inspectedSetting == gradient and flashed[#flashed] == ui.unitEditorWidgets[gradient.key], "the translated link missed its switch")
    core.Translate = Translate
    Show(ui, "player", "Health")
    assert(Row(ui, "Health strength").needsLine.needs == "Needs Health gradient ›", "the English line did not come back")
    M.UnitEditorSections.Entries, M.UnitEditorHomes.Entries = Entries, HomeEntries
    db.player.hlOverride = false
end

-- UX12 C8-11: the Texture layer rows speak like every other row (no silent frame gate), each HP rule names what it waits for, and
-- the Priority gap rows name the placement they wait for.
do
    local ui = Editor("uf_player", "uf_editor")
    local conf = db.player
    conf.texLayerEnabled, conf.texLayerColorMode, conf.texLayerHealthCondition, conf.texLayerHealthLowAlphaEnabled = true, "CUSTOM", "ANY", false
    Show(ui, "player", "Texture layer")
    local function Reason(label, editor)
        editor = editor or ui
        return W.DisabledReasonText(editor.unitEditorWidgets[select(2, Row(editor, label)).key])
    end
    assert(Reason("HP threshold") == "Needs Show by health: Below threshold", "HP threshold: " .. tostring(Reason("HP threshold")))
    assert(Reason("Color above threshold") == "Needs Color mode: HP gradient", "Color above threshold: " .. tostring(Reason("Color above threshold")))
    assert(Reason("Opacity below threshold") == 'Turn on "Change opacity below threshold" to change this.', "Opacity below threshold")
    conf.texLayerColorMode, conf.texLayerHealthCondition = "HEALTH", "BELOW"
    Show(ui, "player", "Texture layer")
    assert(Reason("Color above threshold") == "Needs Show by health: Any health", "Color above threshold under Below threshold")
    conf.texLayerEnabled, conf.enabled = false, false
    Show(ui, "player", "Texture layer")
    assert(Reason("Texture region") == Specs.FrameReason("player"), "a Texture layer row is silent while its frame is off")
    conf.enabled, conf.texLayerColorMode, conf.texLayerHealthCondition = true, nil, nil
    local group = Editor("raid", "gf_editor")
    local priority = core.GF.GetPriorityConf()
    priority.anchorMode = "FREE"
    assert(group:SetScope("priority"))
    mw:RunTimers()
    local part
    for _, candidate in ipairs(group.parts) do
        for _, s in ipairs(candidate.settings) do if s.label == "Alignment offset" then part = candidate end end
    end
    Show(group, "priority", assert(part, "Priority lists no Alignment offset").key)
    assert(Reason("Alignment offset", group) == "Needs Placement: Right of group frames", "the Priority gap rows are silent")
    priority.anchorMode = nil
end

-- The empty slot's size is grey. Its link must select the matching slot, never a sibling text.
do
    local party, player = db.gf_party, db.player
    local enabled, show = party.enabled, party.showHPText
    local partyPower, partyLeft = party.showPowerText, party.powerTextLeft
    local playerPower, playerLeft = player.showPowerText, player.powerTextLeft
    party.enabled, party.showHPText = true, true
    party.showPowerText, party.powerTextLeft = true, "NONE"
    player.showPowerText, player.powerTextLeft = true, "NONE"
    for _, task in ipairs({
        { "uf_player", "uf_editor", "player", "HP Text" },
        { "uf_player", "uf_editor", "player", "Power Text" },
        { "raid", "gf_editor", "party", "Health text" },
        { "raid", "gf_editor", "party", "Power text" },
    }) do
        local editor = Editor(task[1], task[2])
        Show(editor, task[3], task[4])
        local holder, size = Row(editor, "Left - Font size")
        local line = assert(holder.needsLine, "no link for left slot")
        assert(line:IsShown() and line.goal and line.needs == "Choose text first ›", task[3] .. ": " .. tostring(line.needs))
        local slider = editor.unitEditorWidgets[size.key]
        assert(W.DisabledReasonText(slider) == "This position is empty. Choose what to display to enable font size.",
            task[3] .. " unclear font size gate: " .. tostring(W.DisabledReasonText(slider)))
        World.FireScript(line, "OnClick", "LeftButton")
        mw:RunTimers()
        local picked = editor.inspectedSetting
        assert(picked and picked.textSlot == "left" and picked.control:match("%.slot%.mode$"),
            "font size link missed the left slot in " .. task[3])
    end
    party.enabled, party.showHPText = enabled, show
    party.showPowerText, party.powerTextLeft = partyPower, partyLeft
    player.showPowerText, player.powerTextLeft = playerPower, playerLeft
end

-- UX12 C8-03: aura filters that exclude each other stay switches, and the one a click turned off is named in the status line.
do
    local said, Feedback = {}, M.ShowStatusFeedback
    M.ShowStatusFeedback = function(text) said[#said + 1] = text end
    -- The clicks write the profile; it is put back in place afterwards so the sweep below judges the default state.
    local function Copy(value)
        if type(value) ~= "table" then return value end
        local out = {}
        for k, v in pairs(value) do out[k] = Copy(v) end
        return out
    end
    local function Restore(t, snap)
        for k in pairs(t) do if snap[k] == nil then t[k] = nil end end
        for k, v in pairs(snap) do
            if type(v) == "table" and type(t[k]) == "table" then Restore(t[k], v) else t[k] = Copy(v) end
        end
    end
    local saved = Copy(db)
    local function Click(editor, label)
        local widget, setting = Row(editor, label)
        widget = editor.unitEditorWidgets[setting.key] or widget
        assert(widget:IsVisible() and widget:IsEnabled(), editor.scope .. ": cannot click " .. label)
        widget:Click("LeftButton")
        mw:RunTimers()
        return setting
    end
    local function Expect(name, off)
        local want = M.Format("Turned off %s: only one of these filters can be on.", ('"%s"'):format(M.Tr(off)))
        assert(said[#said] == want, name .. ": the filter switched off is not named: " .. tostring(said[#said]))
    end
    local ui = Editor("uf_player", "uf_editor")
    local first, second = "Important", "Crowd control"
    ui.listScroll:SetHeight(2000) -- paint the Debuffs row of the virtualized parts list
    Show(ui, "player", "Debuffs")
    local home = ui.homes.byKey.Debuffs
    if M.UnitEditorRows.PartOff(ui, home.switchPart) then
        for _, row in ipairs(ui.listRows) do
            if row:IsVisible() and row.hit and row.hit.home == home and not row.hit.setting then
                assert(row.presence:IsVisible() and row.presence:IsEnabled(), "Debuffs switch is not clickable")
                row.presence:Click("LeftButton")
                mw:RunTimers()
                break
            end
        end
        assert(not M.UnitEditorRows.PartOff(ui, home.switchPart), "could not enable player debuffs")
    end
    if client ~= "Mainline" and client ~= "Forever" then
        -- Classic has no Filters switch: Only mine turns the lane's filters on itself.
        first, second = "Only mine", "Non-Player Auras"
    else
        local enable = select(2, Row(ui, "Filters"))
        assert(enable.control:find("%.lane%.debuff%.filters%.enabled$"), "wrong Filters switch")
        local function Filters(on)
            Click(ui, "Filters")
            local head = Row(ui, "Filters")
            assert(head.presence:GetChecked() == on and M.AurasParts.Model.LaneFiltersEnabled("player", "debuff") == on,
                "Filters heading and the player's debuff lane disagree")
            local important = select(2, Row(ui, first))
            assert(ui.unitEditorWidgets[important.key]:IsEnabled() == on, "Filters did not gate the Important tile")
        end
        if ui.unitEditorWidgets[enable.key]:GetChecked() ~= true then Filters(true) end
        Filters(false)
        Filters(true)
        Show(ui, "player", "Debuffs")
    end
    Click(ui, first)
    local before = #said
    Click(ui, second)
    assert(#said > before, "unit " .. second .. ": switching a filter off said nothing")
    Expect("unit " .. second, first)
    if client == "Mainline" then
        db.gf_raid = db.gf_raid or {}
        db.gf_raid.enabled = true
        local function CheckWrapping(editor, scope, part)
            Show(editor, scope, part)
            local holder, perRow = Row(editor, "Per row")
            local growth = select(2, Row(editor, "Growth"))
            local bars = select(2, Row(editor, "As Bars"))
            local function Set(row, value)
                editor.unitEditorWidgets[row.key]._msuf2CommandAction.set(value)
                mw:RunTimers()
            end
            Set(growth, "UP")
            assert(holder.needsLine and holder.needsLine:IsShown() and holder.needsLine.goal.key == growth.key)
            Set(growth, "RIGHTDOWN")
            assert(editor.unitEditorWidgets[perRow.key]:IsEnabled() and not holder.needsLine:IsShown())
            Set(bars, true)
            assert(holder.needsLine:IsShown() and holder.needsLine.goal.key == bars.key)
            Set(bars, false)
            assert(editor.unitEditorWidgets[perRow.key]:IsEnabled())
        end
        CheckWrapping(ui, "target", "Debuffs")
        local group = Editor("raid", "gf_editor")
        CheckWrapping(group, "raid", "Buffs")
        -- A group color must point at this group's selector, including on a
        -- cold Raid open. A different scope's color must never change.
        for _, scope in ipairs({ "raid", "mythicraid", "party" }) do
            local conf = db["gf_" .. scope]
            local other = scope == "party" and db.gf_raid or db.gf_party
            local oldMode, oldRed = other.gfBarMode, other.gfDarkR
            conf.enabled, conf.gfBarMode = true, "class"
            Show(group, scope, "Health")
            local mode = select(2, Row(group, "Bar Color Mode"))
            assert(group.unitEditorWidgets[mode.key]._msuf2CommandAction.get() == "CLASS" and conf.gfBarMode == "class")
            local color
            for _, row in ipairs(group.partByKey.Health.settings) do if row.label == "Health bar color" then color = row end end
            assert(group:Reveal(scope, "Health", assert(color)))
            local dots = assert(group.colorDots[color])
            local section = M.UnitEditorHomes.SectionOf(group.homes, group.partByKey.Health, mode)
            assert(dots == group.headingActions[section.id] and dots:IsVisible() and not dots:IsEnabled() and not dots.dots.offered[color])
            assert(dots.reason == "Needs Bar Color Mode: Dark Mode / Unified Color / Custom Color", "wrong gate: " .. tostring(dots.reason))
            assert(group.scope == scope and group.unitEditorWidgets[mode.key]:IsVisible(), "missing local color mode beside dots")
            assert(mode.savedKey == "gf_" .. scope .. ".gfBarMode")
            group.unitEditorWidgets[mode.key]._msuf2CommandAction.set("dark")
            mw:RunTimers()
            dots = assert(group.colorDots[color])
            assert(dots:IsEnabled() and not dots.reason and dots.dots.offered[color] and conf.gfBarMode == "dark", "mode did not unlock color")
            local _, _, target = dots.dots.own.targets(color)
            assert(target and target.isEnabled() and target.label == color.label, "color missing from picker after changing mode")
            target.setRGB(.23, .42, .61)
            assert(conf.gfDarkR == .23 and other.gfBarMode == oldMode and other.gfDarkR == oldRed, "group color leaked")
        end
        db.gf_raid.spellIndicators = { enabled = true, spec = "auto" }
        Show(group, "raid", "Spell indicators")
        local display = Row(group, "Display as")
        local spec = select(2, Row(group, "Spec"))
        assert(display.needsLine and display.needsLine.goal and display.needsLine.goal.key == spec.key,
            "no spell selected and no link back to the specialization")
        Show(group, "raid", "Debuffs")
        Click(group, "Crowd Control")
        Click(group, "Raid In Combat")
        Expect("group Raid In Combat", "Crowd Control")
        -- UX12 C8-04: the one shared Animate new icons greys on each lane and links to its home in Frame Defaults.
        Show(group, "raid", "Buffs")
        local holder, animate = Row(group, "Animate new icons")
        local home = M.Format("Set in %s ›", M.Tr("All frames"))
        local why = W.DisabledReasonText(group.unitEditorWidgets[animate.key])
        assert(why == home, "a lane's Animate new icons does not say it is set in Frame Defaults: " .. tostring(why))
        local line = holder.needsLine
        assert(line and line:IsShown() and line.needs == home and line.goal and line.goal.scope == "all frames",
            "a lane's Animate new icons has no link to Frame Defaults: " .. tostring(line and line.needs))
        -- UX12 C8-05: a greyed Custom spell row names the corner slot it edits and the choice that slot needs.
        db.gf_raid.ciEnabled = true
        M.SetMenuStateValue("gfCornerSlotSelection", "BR")
        Show(group, "raid", "Corner indicators")
        local spells = select(2, Row(group, "Spell IDs (comma-separated)"))
        why = W.DisabledReasonText(group.unitEditorWidgets[spells.key])
        assert(why == M.Format("Needs %s: %s", M.Format("%s indicator", M.Tr("Bottom right")), M.Tr("Custom Spell")),
            "a greyed Custom spell row does not name its slot: " .. tostring(why))
        -- The slot row above the Custom spell rows edits that same slot, and its label says which.
        local slotRow = group.unitEditorWidgets[select(2, Row(group, "Selected Slot Indicator")).key]
        local title = slotRow._msuf2Title or slotRow._msuf2Label
        assert(title and title:GetText() == M.Format("%s indicator (last picked)", M.Tr("Bottom right")),
            "the last picked slot row does not name its slot: " .. tostring(title and title:GetText()))
    end
    M.ShowStatusFeedback = Feedback
    Restore(db, saved)
    mw:RunTimers()
end

-- 3. A greyed row that may speak no reason, and why. A rule names the part keys and the row labels it covers ("|" between
-- several) and, when it holds for some scopes or states only, those too. A rule that matches nothing on Mainline is stale.
local function Words(value)
    if not value then return end
    local set = {}
    for word in value:gmatch("[^|]+") do set[word] = true end
    return set
end
local ALLOWED = {}
local function Allow(why, parts, labels, scopes, states)
    assert(type(why) == "string" and why ~= "", "an allowlist rule without its reason")
    ALLOWED[#ALLOWED + 1] = { why = why, parts = Words(parts), labels = Words(labels), scopes = Words(scopes), states = Words(states), hits = 0 }
end
local function Allowed(ui, part, label, state)
    for _, rule in ipairs(ALLOWED) do
        if rule.parts[part.key] and rule.labels[label] and (not rule.scopes or rule.scopes[ui.scope])
            and (not rule.states or rule.states[state]) then
            rule.hits = rule.hits + 1
            return true
        end
    end
end
local NO_SINGLE = "no single switch or choice to name"
local NOT_FOR = "the frame type does not have it"
-- No single switch or choice to name.
Allow("any one of the Show on castbar switches unlocks them, so there is " .. NO_SINGLE, "Interrupt and latency",
    "Anchor|Indicator style|Indicator size|Auto-size to castbar height|Interrupt availability markers"
    .. "|Shade cast time after interrupts recover|X offset|Y offset", "all frames")
Allow("the Offline Members switch or Fade offline members unlocks it, so there is " .. NO_SINGLE, "Opacity", "Offline", "mythicraid|party|raid")
Allow("the selected indicator's own switch lives in the indicator list, not in this part", "Status icons",
    "Preview status icons (advanced)|Raid group style|Color by level difficulty|Color by threat|Background|DPS|Healer|Tank")
-- (UX12 C8-05: the Corner indicators Custom spell rows name the selected slot and its Custom choice, so they need no rule here.)
-- (The Resource marks color sits behind its section's dots, whose grey state says why; its other rows say "Add a resource mark first.")
-- Does not apply to this frame. (UX12 C8-06 / C8-11: the boss target border, the group threat roles and the purge border are no rows
-- where they can never apply, so they need no rule here.)
Allow("these units list no Dispel switch, so the preview has nothing to turn on", "Dispel|Dispel Symbol",
    "Preview dispel highlight|Preview dispel icons (drag)", "focustarget|pet|pettarget|targettarget")
-- (The group layout rows of another frame kind say which frames they are for, and Use MSUF says the group uses MSUF, so they need
-- no rule here.)

-- The override switches on, every other switch of every part at `value` (a write the frame switch would answer by greying the scope is undone).
local function Flip(ui, value)
    local adapter = ui.mod.adapter
    for _, part in ipairs(ui.parts) do
        for _, s in ipairs(part.settings) do
            local scope = Specs.ScopeOf(ui, s)
            local access = (not adapter.IsAvailable or adapter.IsAvailable(s, ui.scope)) and Specs.Access(s, scope)
            if access and access.kind == "toggle" then
                local want = s.overrideSwitch ~= nil or value
                if access.get() ~= want then
                    access.set(want)
                    if scope ~= "all frames" and not Specs.FrameOn(scope) then access.set(not want) end
                end
            end
        end
    end
end

local checked, greyed, spoke, exempt, pads, problems, choices, raw = 0, 0, 0, 0, 0, {}, 0, {}
local RAW_POINT = M.KeySetFromWords "TOPLEFT TOP TOPRIGHT LEFT CENTER RIGHT BOTTOMLEFT BOTTOM BOTTOMRIGHT"
-- UX12 C8-16: a choice names its point or frame for the player.
local function JudgeChoices(ui, part, s, widget)
    local values = widget.values
    if type(values) == "function" then values = values() end
    for _, item in ipairs(type(values) == "table" and values or {}) do
        local text = type(item) == "table" and tostring(item.text) or ""
        choices = choices + 1
        if RAW_POINT[text] or text:find("UIParent", 1, true) then
            raw[#raw + 1] = ("%s/%s/%s: %s"):format(ui.scope, part.key, tostring(s.label), text)
        end
    end
end
-- One greyed control (a row, or an arrow of a pad): it speaks, or it is exempt, or it is a problem.
local function Judge(ui, part, entry, control, state, what)
    greyed = greyed + 1
    local s = entry.setting
    local label = tostring(s.label)
    -- A home lists the rows of several parts: each row is judged as a row of its own part.
    part = ui.homes and ui.homeRowPart and ui.homeRowPart[s] or part
    if W.DisabledReasonText(control) then spoke = spoke + 1
    elseif entry.block == "row" or not Overrides.CanEdit(Specs.ScopeOf(ui, s), s) or Allowed(ui, part, label, state) then exempt = exempt + 1
    else problems[#problems + 1] = ("%s/%s/%s%s (%s, %s)"):format(ui.scope, part.key, label, what or "", state, tostring(s.savedKey)) end
end
local function CheckPart(ui, part, state)
    assert(ui:SelectPart(part.key, true, nil, "all"))
    ui:RefreshSelection()
    World.OpenSections(ui)
    mw:RunTimers()
    for _, entry in ipairs(ui.entries) do
        local s = entry.setting
        local widget = s and ui.unitEditorWidgets[s.key]
        if widget then
            checked = checked + 1
            if widget._msuf2AppliedEnabled == false then Judge(ui, part, entry, widget, state) end
            if state == "default" and widget._msuf2ControlKind == "dropdown" then JudgeChoices(ui, part, s, widget) end
            local frame = widget:GetParent()
            if frame and frame.arms then
                pads = pads + 1
                for edge, arrow in pairs(frame.arms) do
                    if arrow._msuf2AppliedEnabled == false then Judge(ui, part, entry, arrow, state, " arrow " .. edge) end
                end
            end
        end
    end
end

-- A group scope the test world leaves off greys every row with "Frame disabled", which hides what each row says; its Enable switch alone
-- turns the frame on (the other switches stay at their defaults).
local function FrameOn(ui)
    for _, part in ipairs(ui.parts) do
        for _, s in ipairs(part.settings) do
            if tostring(s.control):match("field%.enabled$") then
                local access = Specs.Access(s, Specs.ScopeOf(ui, s))
                if access and access.get() ~= true then access.set(true) end
            end
        end
    end
end
-- The group runtime of the test world restyles frames it never built when every group switch is on, so a group editor skips that state.
local function Sweep(ui, name, states)
    local scopes = {}
    for _, tab in ipairs(ui.selector.values) do if not tab.page then scopes[#scopes + 1] = tab.value end end
    assert(#scopes > 0, name .. " lists no scope")
    for _, state in ipairs(states) do
        for _, scope in ipairs(scopes) do
            assert(ui:SetScope(scope), "cannot open " .. name .. " scope " .. scope)
            mw:RunTimers()
            if state == "frame" then FrameOn(ui) elseif state ~= "default" then Flip(ui, state == "on") end
            for _, part in ipairs(ui.parts) do
                if not part.utility then CheckPart(ui, part, state) end
            end
        end
    end
end

Sweep(Editor("frame_defaults", "frame_defaults"), "frame defaults", { "default", "off", "on" })
Sweep(Editor("uf_player", "uf_editor"), "unit editor", { "default", "off", "on" })
Sweep(Editor("raid", "gf_editor"), "group editor", { "default", "frame", "off" })
assert(checked > 200 and greyed > 20 and spoke > 10 and pads > 0 and choices > 500,
    ("the sweep saw too little: %d rows, %d grey, %d with a reason, %d pads, %d choices"):format(checked, greyed, spoke, pads, choices))
table.sort(raw)
assert(#raw == 0, ("%d dropdown choices show a raw anchor word or frame name:\n  "):format(#raw) .. table.concat(raw, "\n  "))
-- The sweep opens every section of a full list. Until 2026-12-06 it saw only the sections a part showed open, and the rows of
-- the others (aura bars while the bar display is off, portrait rows of another portrait mode) were never judged: those
-- greyed rows give no reason yet. menu_editor_reason_known_gaps.lua names each of them with its clients, so a new one fails here
-- also when another row gained its reason in the same change. The list stays exact: a row it names for this client that is no
-- longer greyed without a reason fails as well, until its line (or the client's letter) is taken off.
local letter = ({ Mainline = "M", Vanilla = "V", TBC = "T", Mists = "P", Forever = "F" })[client]
local known, fresh, stale = {}, {}, {}
for clients, problem in assert(loadfile(root .. "/tools/tests/menu_editor_reason_known_gaps.lua"))():gmatch("(%u+) ([^\n]+)") do
    if letter and clients:find(letter, 1, true) then known[problem] = false end
end
for _, problem in ipairs(problems) do
    if known[problem] == nil then fresh[#fresh + 1] = problem end
    known[problem] = true
end
if #fresh > 0 then
    table.sort(fresh)
    error(("%d greyed rows give no reason and are no known gap:\n  "):format(#fresh) .. table.concat(fresh, "\n  "), 0)
end
for problem, seen in pairs(known) do
    if not seen then stale[#stale + 1] = problem end
end
if #stale > 0 then
    table.sort(stale)
    error(("%d known gaps are gone on %s: take them (or the letter %s) off menu_editor_reason_known_gaps.lua:\n  "):format(#stale, client,
        letter) .. table.concat(stale, "\n  "), 0)
end
if client == "Mainline" then
    for _, rule in ipairs(ALLOWED) do assert(rule.hits > 0, "a stale allowlist rule: " .. rule.why) end
end

print(("PASS no new greyed editor row without a reason and no stale known gap (%d rows, %d grey, %d with a reason, %d allowlisted,"
    .. " %d known gaps): %s"):format(checked, greyed, spoke, exempt, #problems, client))
