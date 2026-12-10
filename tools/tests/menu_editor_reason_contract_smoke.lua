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
    db.player.hlOverride = true
    Show(ui, "player", "Health")
    local strength, setting = Row(ui, "Health strength")
    assert(strength.needsLine and strength.needsLine.needs == "needs Health gradient ›", "no English reason line to start from")
    local Translate = core.Translate
    local TRANSLATED = { ['Turn on "%s" to change this.'] = 'Schalte "%s" ein, um dies zu aendern.', ["needs %s"] = "braucht %s",
        ["Health gradient"] = "Gesundheitsverlauf" }
    core.Translate = function(value) return TRANSLATED[value] or Translate(value) end
    Show(ui, "player", "Health")
    strength = Row(ui, "Health strength")
    local line = strength.needsLine
    assert(line and line:IsShown() and line.needs == "braucht Gesundheitsverlauf ›" and line.goal,
        "the row line lost its switch under a translated template: " .. tostring(line and line.needs))
    local reason = W.DisabledReasonText(ui.unitEditorWidgets[setting.key])
    assert(reason == 'Schalte "Health gradient" ein, um dies zu aendern.', "the hover reason lost its template: " .. tostring(reason))
    World.FireScript(line, "OnClick", "LeftButton")
    mw:RunTimers()
    local gradient = select(2, Row(ui, "Health gradient"))
    assert(ui.inspectedSetting == gradient and flashed[#flashed] == ui.unitEditorWidgets[gradient.key], "the translated link missed its switch")
    core.Translate = Translate
    Show(ui, "player", "Health")
    assert(Row(ui, "Health strength").needsLine.needs == "needs Health gradient ›", "the English line did not come back")
    M.UnitEditorSections.Entries = Entries
    db.player.hlOverride = false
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
local CLASS_RESOURCES = "Class Resources own the player power bar; the section notice says so"
local NO_SINGLE = "no single switch or choice to name"
local NOT_FOR = "the frame type does not have it"
-- No single switch or choice to name.
Allow("any one of the Show on castbar switches unlocks them, so there is " .. NO_SINGLE, "Interrupt and latency",
    "Anchor|Indicator style|Indicator size|Auto-size to castbar height|Interrupt availability markers"
    .. "|Shade cast time after interrupts recover|X offset|Y offset", "all frames")
Allow("the Offline Members switch or Fade offline members unlocks it, so there is " .. NO_SINGLE, "Opacity", "Offline", "mythicraid|party|raid")
Allow("the growth direction and the bar layout both gate it, so there is " .. NO_SINGLE, "Buffs|Debuffs", "Per row")
Allow("the Dragon artwork switch or the Blizzard shape's elite dragon unlocks it, so there is " .. NO_SINGLE, "Portrait", "Dragon draw order")
Allow("the castbar the colors page's Editing selector names gates it, a selector outside this part", "Castbar", "Target text color")
Allow("the group bar mode gates it with three of its modes, so there is " .. NO_SINGLE, "Health", "Health bar color", "mythicraid|party|raid")
Allow("any slot showing a number unlocks it, so there is " .. NO_SINGLE, "Health text", "Short numbers", "mythicraid|party|raid")
Allow("the slot's format must show a percent; its slot row is a text slot of the preview", "Health text",
    "Hide % sign · Center|Hide % sign · Left|Hide % sign · Right", "mythicraid|party|raid")
Allow("a shared or group setting: a unit that keeps its own style cannot change it", "Borders and highlights", "Group threat visuals show for")
Allow("the selected indicator's own switch lives in the indicator list, not in this part", "Status icons",
    "Advanced status indicator test mode|Raid group style|Color by level difficulty|Color by threat|Background|DPS|Healer|Tank")
Allow("the selected slot indicator must read Custom; that choice lives in the indicator list, not in this part", "Corner indicators",
    "Custom Color|Filter|Spell IDs (comma-separated)|When")
Allow("it needs a resource mark (Add resource mark) and that mark's mode, so there is " .. NO_SINGLE, "Resource marks",
    "Mark and threshold color|Resource value|Spell ID, link or name")
-- Does not apply to this frame.
Allow(NOT_FOR .. " (Target and Focus only)", "Borders and highlights|Highlights", "Purge border")
Allow("these units list no Dispel switch, so the preview has nothing to turn on", "Dispel|Dispel Symbol",
    "Runtime Preview: live UnitFrame|Runtime Preview: live UnitFrame (drag)", "focustarget|pet|pettarget|targettarget")
Allow("Pet Target has no Blizzard frame to keep", "Visibility", "Force Blizzard frame on", "pettarget")
Allow("preserved raid groups are a Raid and Mythic Raid layout", "Whole group", "Preserve raid groups|Collapse empty preserved raid groups", "party")
Allow("raid size overrides are a Raid and Mythic Raid layout", "Scaling", "Use raid size overrides", "party")
Allow("role sorting across the raid is a Raid and Mythic Raid option", "Sorting", "Alphabetize names within roles|Sort roles across entire raid", "party")
Allow("the Party layout options are for Party", "Whole group", "Center party frames while solo|Use Party layout for raids up to 5 players",
    "mythicraid|raid")
Allow("groups 5-8 hide in Mythic raids only", "Visibility", "Hide groups 5–8 in Mythic raids", "party|raid")
Allow("the group already shows MSUF frames, so there is nothing to hand over", "Whole group", "Use MSUF", "mythicraid|party|raid")
-- The section notice says why.
Allow(CLASS_RESOURCES, "Power", "Anchor to Class Resource|Detach from frame|Detached height|Detached layer|Detached shape|Detached width|Embed into health"
    .. "|Hide when resource is missing|Orb size|Power bar height|Sync width to Class Resource", "player", "on")
Allow(CLASS_RESOURCES, "Borders and highlights", "Border thickness|Power bar border", "player", "on")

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

local checked, greyed, spoke, exempt, pads, problems = 0, 0, 0, 0, 0, {}
-- One greyed control (a row, or an arrow of a pad): it speaks, or it is exempt, or it is a problem.
local function Judge(ui, part, entry, control, state, what)
    greyed = greyed + 1
    local s = entry.setting
    local label = tostring(s.label)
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
    for _, tab in ipairs(ui.selector.values) do scopes[#scopes + 1] = tab.value end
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
assert(checked > 200 and greyed > 20 and spoke > 10 and pads > 0,
    ("the sweep saw too little: %d rows, %d grey, %d with a reason, %d pads"):format(checked, greyed, spoke, pads))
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
