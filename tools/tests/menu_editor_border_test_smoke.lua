-- Usage: lua5.1 menu_editor_border_test_smoke.lua <root> <client> [nosetter]
-- The border test modes (aggro, dispel, purge, boss target) are rows of the editor part that owns the border: a toggle right under
-- its mode row, in every unit and group scope that lists the mode (7.0: highlight.preview.<kind>). The row is ephemeral: a click
-- calls the core setter with the editor's scope, writes no profile value and records no undo step. It waits for its border mode and
-- says why it is grey, it stops when its scope is left or its mode goes off, and a client without the core setter lists no row.
local root, client, variant = ...
assert(root and client, "usage: <root> <client> [nosetter]")
local noSetter = variant == "nosetter"
assert(variant == nil or noSetter, "unknown variant " .. tostring(variant))
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, core, env = mw.M, mw.core, mw.env
local G, History, W = core.PublicGlobals, core.History, M.Widgets
assert(M.EditorSpecs.BorderTestSetting, "the border test rows are not in this tree")
assert(M.Open("home")) mw:RunTimers()

local PREFIX = "menu2.opt.bars.global."
local KINDS = {
    { id = "aggro", setter = "MSUF_SetAggroBorderTestMode", flag = "MSUF_AggroBorderTestMode", label = "Aggro border",
        mode = "highlight.border.mode.aggro.outline.mode" },
    { id = "dispel", setter = "MSUF_SetDispelBorderTestMode", flag = "MSUF_DispelBorderTestMode", label = "Dispel border",
        mode = "highlight.border.mode.dispel.outline.mode" },
    { id = "purge", setter = "MSUF_SetPurgeBorderTestMode", flag = "MSUF_PurgeBorderTestMode", label = "Purge border",
        mode = "highlight.border.mode.purge.outline.mode" },
    { id = "boss_target", setter = "MSUF_SetBossTargetBorderTestMode", flag = "MSUF_BossTargetBorderTestMode",
        label = "Boss target border", mode = "highlight.boss.target.mode" },
}
local BY_ID = {}
for _, kind in ipairs(KINDS) do BY_ID[kind.id] = kind end

-- The setters record their calls (the editor resolves each once, so they are wrapped before the first editor opens).
local calls = {}
for _, kind in ipairs(KINDS) do
    local original = G[kind.setter]
    local wrapped = not noSetter and original and function(...)
        calls[#calls + 1] = kind.id .. "(" .. table.concat({ tostring((...)), tostring((select(2, ...))) }, ",") .. ")"
        return original(...)
    end or nil
    rawset(G, kind.setter, wrapped)
    if rawget(env, kind.setter) ~= nil then rawset(env, kind.setter, wrapped) end
end
local function Settle() mw:RunTimers() M.ApplyService.Flush() mw:RunTimers() end
local function Control(id) return PREFIX .. id end
-- The part and the setting of one control in an open editor, and how often the editor lists it.
local function Find(ui, control)
    local hits, part, setting, index = 0, nil, nil, nil
    for _, candidate in ipairs(ui.parts) do
        for at, row in ipairs(candidate.settings) do
            if row.control == control then hits, part, setting, index = hits + 1, candidate, row, at end
        end
    end
    return part, setting, hits, index
end

-- The scopes this client offers, from both editors.
local offered, scopes = {}, {}
for _, editor in ipairs({ "player", "party" }) do
    for _, tab in ipairs(Rows.Open(mw, editor).selector.values) do offered[tab.value] = true end
end
local UNITS = { "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget", "boss", "arena" }
for _, scope in ipairs({ "all frames", "party", "raid", unpack(UNITS) }) do
    if offered[scope] then scopes[#scopes + 1] = scope end
end

-- The rows: one test row per mode row, directly under it in the same part, and none where the client has no core setter.
-- UX12 C8-06 / C8-11: where a border can never apply (the shared boss target border outside Frame Defaults, the purge border
-- outside Target and Focus) the editor lists neither its mode row nor its test row.
local NEVER = { purge = M.KeySetFromWords "player targettarget focustarget pet pettarget boss arena party raid",
    boss_target = M.KeySetFromWords(table.concat(UNITS, " ") .. " party raid"), aggro = {}, dispel = {} }
-- The aggro and dispel borders: what the runtime draws. The first waits for threat events, the second for the unit's aura sensor.
for _, scope in ipairs(UNITS) do
    local unit = (scope == "boss" or scope == "arena") and scope .. "1" or scope
    local threat = core.UF.elements.Borders.GetEvents({ MSUFUnitKey = unit }, { border = { aggro = true } })
    NEVER.aggro[scope] = #threat == 0 or nil
    NEVER.dispel[scope] = core.MSUF_Auras3.LaneKeySchema.UNIT_FLAG[unit] == nil or nil
end
assert(NEVER.aggro.targettarget and not NEVER.aggro.pettarget and NEVER.dispel.pettarget and not NEVER.dispel.arena, "wrong runtime units")
-- The editor and the copy dialog build the same filter. One scope lookup is enough for all its dispel rows.
local parts, count = M.GlobalBarsParts, 0
local resolve = parts.UnitFrameAuraScopeUnits
parts.UnitFrameAuraScopeUnits = function(scope)
    count = count + 1
    return resolve(scope)
end
M.EditorSpecs.HiddenOn("player")
parts.UnitFrameAuraScopeUnits = resolve
assert(count <= 1, "repeated dispel scope lookups: " .. count)
local listed = 0
for _, scope in ipairs(scopes) do
    local ui = Rows.Open(mw, scope)
    for _, kind in ipairs(KINDS) do
        local modePart, _, modes = Find(ui, Control(kind.mode))
        assert(NEVER[kind.id][scope] == nil or modes == 0, scope .. " still lists the " .. kind.id .. " mode row")
        if kind.id == "aggro" or kind.id == "dispel" then
            assert(NEVER[kind.id][scope] or modes == 1, scope .. " lists no " .. kind.id .. " mode row")
        end
        local part, setting, tests, index = Find(ui, Control("highlight.preview." .. kind.id))
        local want = G[kind.setter] and modes or 0
        assert(tests == want, ("%s %s: %d test rows for %d mode rows"):format(scope, kind.id, tests, modes))
        if tests > 0 then
            listed = listed + 1
            assert(part == modePart, scope .. " " .. kind.id .. ": the test row is not in the part of its mode row")
            assert(part.settings[index - 1].control == Control(kind.mode), scope .. " " .. kind.id .. ": the test row is not under its mode row")
            assert(setting.kind == "toggle" and setting.savedKey:find("BorderTest$"), scope .. " " .. kind.id .. ": the test setting lost its identity")
        end
    end
    -- What hangs on a border goes with it: its rules, its size and rank. The separate overlay and icon previews keep their routes.
    local none = NEVER.aggro[scope] and NEVER.dispel[scope]
    for _, id in ipairs({ "highlight.border.thickness", "highlight.priority.enabled", "highlight.priority.order.order" }) do
        assert(select(3, Find(ui, Control(id))) == (none and 0 or 1), scope .. ": wrong count of " .. id)
    end
    for _, id in ipairs({ "highlight.dispel.trigger", "highlight.dispel.show.on" }) do
        assert(select(3, Find(ui, Control(id))) == (NEVER.dispel[scope] and 0 or 1), scope .. ": wrong count of " .. id)
    end
    if scope ~= "all frames" then
        local previews = (scope == "party" or scope == "raid") and {} or M.EditorSpecs.DispelPreviewSettings(scope)
        local home = not NEVER.dispel[scope] or #previews > 0
        assert((ui.homes.byKey.Dispel ~= nil) == home, scope .. ": wrong Dispel home")
        for _, preview in ipairs(previews) do
            assert(select(3, Find(ui, preview.control)) == 1, scope .. ": missing " .. preview.control)
        end
    end
    -- Without them the border home starts at the first section that has a row here, and opens it.
    if none then
        ui.body:SetSize(1250, 540)
        ui.inspectorPanel:SetSize(380, 470)
        ui:Layout()
        assert(M.UnitEditorHomes.Open(ui, "Borders and highlights"))
        mw:RunTimers()
        local shown = false
        for _, entry in ipairs(ui.entries) do shown = shown or entry.setting and entry.setting.control == Control("outline.thickness") end
        assert(shown, scope .. ": Borders and highlights opens with every section shut")
    end
end
-- A section whose only row repeats another one's value is not empty: the old aura page still opens at a group's Blacklist card.
do
    assert(M.SelectPage("gf_auras"))
    mw:RunTimers()
    local ui = M.cache.gf_editor.editorUI
    assert(ui.homeKey == "Buffs", "gf_auras opens " .. tostring(ui.homeKey))
    local open = {}
    for _, entry in ipairs(ui.entries) do if entry.heading and entry.expanded then open[entry.label] = true end end
    assert(open["Never show"] and open.Blacklist, "gf_auras does not open at the Blacklist")
    assert(not open["Rows and growth"], "gf_auras opens at a later section than the Blacklist")
end
if noSetter then
    assert(listed == 0 and #calls == 0, "a test row or a setter call without the core setters")
    print("PASS border test rows are absent without the core setters: " .. client)
    return
end
assert(listed >= 6, "only " .. listed .. " border test rows")

-- The full list folds into sections (owner 2026-12-06): the dispel and purge tests stay in the section of their mode rows,
-- each listed directly under its mode.
do
    local ui = Rows.Open(mw, "player")
    local part, mode = Find(ui, Control(BY_ID.dispel.mode))
    -- Homes: the border part is split over two homes; the dispel rows live in the home that holds the dispel mode row.
    if ui.homes then assert(ui:Reveal("player", part.key, mode)) else assert(ui:SelectPart(part.key, true, nil, "all")) end
    ui:RefreshSelection() mw:RunTimers()
    World.OpenSections(ui)
    local under = 0
    for index, entry in ipairs(ui.entries) do
        for _, id in ipairs({ "dispel", "purge" }) do
            if entry.setting and entry.setting.control == Control("highlight.preview." .. id) then
                local above = ui.entries[index - 1].setting
                assert(above and above.control == Control(BY_ID[id].mode), "the " .. id .. " test row is not listed under its mode row")
                under = under + 1
            end
        end
    end
    assert(under > 0, "the player's border part lists no dispel or purge test row")
end

-- The editor owns a detached unit scene. Check the actual paint, including a layout pass after the click.
local function CheckAggroScene(ui, on)
    local scene = ui.scope == "all frames" and ui.sharedSample.unit or ui.unitBox._unitScene
    local body = scene:Frame()
    local function Check()
        local cfg = body.MSUFSpec.border
        assert(body.MSUFUnitKey == nil, "preview retained a live unit")
        if on then
            assert(body._msufBorderVisualSource == "aggro" and body._msufBorderShown == true,
                ui.scope .. ": no aggro border in the editor preview, got " .. tostring(body._msufBorderVisualSource))
            assert(body._msufBorderVisualThickness == cfg.highlightThickness, "wrong preview thickness")
            assert(body._msufBorderVisualR == cfg.aggroR and body._msufBorderVisualG == cfg.aggroG
                and body._msufBorderVisualB == cfg.aggroB, "wrong preview color")
        else
            assert(body._msufBorderVisualSource ~= "aggro", ui.scope .. ": stale preview after test ended")
        end
    end
    Check()
    assert(scene:RefreshGeometry(true))
    Check()
end

-- One row at work in one scope; `other` is the scope that takes the editor away from it. Returns whether the scope can run the test.
local function Flat(value, prefix, out, seen)
    if type(value) ~= "table" then out[#out + 1] = prefix .. "=" .. tostring(value) return end
    if seen[value] then return end
    seen[value] = true
    for k, v in pairs(value) do Flat(v, prefix .. "." .. tostring(k), out, seen) end
end
local function Saved() local out = {} Flat(M.EnsureDB(), "db", out, {}) table.sort(out) return table.concat(out, "\n") end
local function Running(kind) return G[kind.flag] == true end
local function Behave(scope, other, kind, runs)
    local name = scope .. " " .. kind.id
    -- A turned-off group greys every row under its own reason alone (menu_editor_frame_off_smoke), so the group is on before it opens.
    if scope == "party" or scope == "raid" then core.GF.GetConf(scope).enabled = true end
    local ui = Rows.Open(mw, scope)
    local part, mode = Find(ui, Control(kind.mode))
    local _, test = Find(ui, Control("highlight.preview." .. kind.id))
    local function Widget(setting)
        assert(ui:Reveal(scope, part.key, setting), name .. ": the " .. tostring(setting.label) .. " row did not reveal")
        mw:RunTimers()
        return ui.unitEditorWidgets[setting.key]
    end
    if M.EnsureDB()[scope] then M.EnsureDB()[scope].hlOverride = true end
    -- A pick of the mode repaints the selection (its test row depends on it), which builds the controls anew.
    local function Mode() return Widget(mode)._msuf2CommandAction end
    local previous = Mode().get()

    -- The border mode off: the test is grey and says why, naming the mode switch where the scope itself allows the test.
    Mode().set(0) Settle()
    local widget = Widget(test)
    local reason = W.DisabledReasonText(widget)
    assert(widget._msuf2AppliedEnabled == false and reason and (not runs or reason:find(kind.label, 1, true)),
        name .. ": the test is not grey with its mode off, or does not name it: " .. tostring(reason))
    -- The mode on: the test is enabled, or the scope itself rules it out and says so.
    Mode().set(1) Settle()
    widget = Widget(test)
    if widget._msuf2AppliedEnabled == false then
        reason = W.DisabledReasonText(widget)
        assert(reason and not reason:find("Turn on", 1, true), name .. ": grey with its mode on and no scope reason: " .. tostring(reason))
        Mode().set(previous) Settle()
        return false
    end

    local steps, before, click = History.GetHistoryState().undoCount, Saved(), widget._msuf2CommandAction
    calls = {}
    click.set(true) Settle()
    assert(Running(kind) and click.get() == true, name .. ": the test did not start")
    local expected = kind.id == "boss_target" and "boss_target(true,nil)" or kind.id .. "(true," .. (scope == "all frames" and "shared" or scope) .. ")"
    assert(calls[1] == expected, name .. ": setter call " .. tostring(calls[1]) .. ", expected " .. expected)
    assert(History.GetHistoryState().undoCount == steps and Saved() == before, name .. ": the test wrote a value or an undo step")
    local scene = kind.id == "aggro" and (ui.unitBox or ui.sharedSample)
    if scene then CheckAggroScene(ui, true) end
    click.set(false) Settle()
    if scene then CheckAggroScene(ui, false) end
    assert(not Running(kind) and click.get() == false, name .. ": the test did not stop")

    local function LeaveScope(target)
        if ui:SetScope(target) then return end
        Rows.Open(mw, target)
        World.FireScript(ui.body, "OnHide")
        World.FireVisibilityScripts(ui.inspector)
        ui.inspector:Hide()
    end
    local function ReturnScope()
        if M.activeKey == ui.ctx.key and ui:SetScope(scope) then return end
        ui = Rows.Open(mw, scope)
        ui.inspector:Show()
    end

    -- The row leaves with its scope (the stub keeps a child shown with its parent, so the frame is hidden by hand), or with its mode.
    click.set(true) Settle()
    local gone = ui.unitEditorWidgets[test.key]
    LeaveScope(other) mw:RunTimers()
    World.FireVisibilityScripts(gone) gone:Hide() mw:RunTimers()
    assert(not Running(kind), name .. ": the test runs on after its scope was left")
    ReturnScope() mw:RunTimers()
    Widget(test):Show()
    Widget(test)._msuf2CommandAction.set(true) Settle()
    assert(Running(kind), name .. ": the test did not start again")
    Mode().set(0) Settle()
    assert(not Running(kind), name .. ": the test runs on after its mode went off")
    if scene then CheckAggroScene(ui, false) end

    -- The row hidden first (scrolled out, or off the Basics list) leaves the test running; leaving the part, the scope or the inspector
    -- then still ends it, though that row never hides again.
    local sibling = ui.parts[1].key == part.key and ui.parts[2].key or ui.parts[1].key
    for _, leave in ipairs({ "part", "scope", "inspector" }) do
        ReturnScope() mw:RunTimers()
        ui:SelectPart(part.key, false) mw:RunTimers()
        Mode().set(1) Settle()
        local box = Widget(test)
        box._msuf2CommandAction.set(true) Settle()
        assert(Running(kind), name .. ": the test did not start before its row hid")
        World.FireVisibilityScripts(box) box:Hide() mw:RunTimers()
        assert(Running(kind), name .. ": the test stopped when its row scrolled out")
        if leave == "scope" then LeaveScope(other)
        elseif leave == "inspector" then World.FireVisibilityScripts(ui.inspector) ui.inspector:Hide()
        else ui:SelectPart(sibling, false) end
        mw:RunTimers()
        assert(not Running(kind), name .. ": the test runs on after its row hid and the " .. leave .. " was left")
        ReturnScope() mw:RunTimers()
        Widget(test):Show()
    end
    Mode().set(previous) Settle()
    return true
end

-- A cached heading can still have the opacity of the disabled view that last used it.
-- Return through the pooled headings without a profile write or a menu restart.
do
    local ui = Rows.Open(mw, "target")
    local homes, panel = M.UnitEditorHomes, ui.inspectorPanel
    local height = panel:GetHeight()
    panel:SetHeight(960)
    local function Borders()
        assert(homes.Open(ui, "Borders and highlights"))
        World.OpenSections(ui)
        Settle()
        return ui.currentRows.disclosures
    end
    local id = "Borders and highlights//"
    local heads = Borders()
    assert(homes.Open(ui, "Health bar"))
    Settle()
    for _, key in ipairs({ "Priority", "Aggro and highlights", "Outline" }) do heads[id .. key]:SetAlpha(0.45) end
    heads = Borders()
    for _, key in ipairs({ "Outline", "Priority", "Aggro and highlights" }) do
        assert(heads[id .. key]:GetAlpha() == 1, key .. " inherited a disabled heading")
    end
    local function Switch(name)
        local header = ui.currentRows.disclosures[id .. name]
        local check = assert(header.presence, "missing " .. name .. " switch")
        assert(check:IsVisible() and check:IsEnabled(), name .. " switch is disabled")
        return check
    end
    local function Click(name)
        World.FireScript(Switch(name), "OnClick", "LeftButton")
        Settle()
    end
    local _, mode = Find(ui, Control(BY_ID.aggro.mode))
    local _, test = Find(ui, Control("highlight.preview.aggro"))
    local _, width = Find(ui, Control("highlight.border.thickness"))
    local access = M.EditorSpecs.RowAccess(mode, "target")
    local widths = 0
    for _, entry in ipairs(ui.entries) do
        if entry.setting == width then widths = widths + 1 end
    end
    assert(widths == 1, "there must be one independent thickness slider")
    local aggro = "Aggro and highlights"
    if access.get() == 0 then Click(aggro) end
    assert(Switch(aggro):GetChecked() and access.get() == 1)
    local preview = ui.unitEditorWidgets[test.key]
    World.FireScript(preview, "OnClick", "LeftButton")
    Settle()
    CheckAggroScene(ui, true)
    Click(aggro)
    assert(access.get() == 0 and not Switch(aggro):GetChecked() and not Running(BY_ID.aggro))
    assert(ui.unitEditorWidgets[test.key]._msuf2AppliedEnabled == false)
    CheckAggroScene(ui, false)
    Click(aggro)
    assert(access.get() == 1 and ui.unitEditorWidgets[test.key]._msuf2AppliedEnabled == true)
    local enabled = Switch("Priority"):GetChecked()
    if enabled then Click("Priority") end
    assert(not Switch("Priority"):GetChecked() and Switch(aggro):GetChecked())
    assert(ui.currentRows.disclosures[id .. "Outline"]:GetAlpha() == 1 and ui.unitEditorWidgets[width.key]._msuf2AppliedEnabled)
    if enabled then Click("Priority") end
    -- Undo the mode while its preview row is folded away. Redo enables the mode without starting a new test.
    Click(aggro)
    Click(aggro)
    local widget = ui.unitEditorWidgets[test.key]
    widget._msuf2CommandAction.set(true) Settle()
    World.FireVisibilityScripts(widget) widget:Hide()
    ui.currentRows.openDetails[id .. aggro] = false
    ui:RefreshSelection()
    assert(M.Undo()) Settle()
    assert(access.get() == 0 and not Running(BY_ID.aggro), "Undo of hidden preview mode failed")
    CheckAggroScene(ui, false)
    assert(M.Redo()) Settle()
    assert(access.get() == 1 and not Running(BY_ID.aggro))
    Borders()
    widget:Show()
    -- The Dispel cross-link changes homes but keeps the same underlying part. Even a scrolled-out preview must end.
    widget._msuf2CommandAction.set(true) Settle()
    World.FireVisibilityScripts(widget) widget:Hide()
    assert(Running(BY_ID.aggro), "scrolling cleared the aggro preview")
    World.FireScript(assert(ui.currentRows.widgets["jump:dispel"]), "OnClick", "LeftButton")
    Settle()
    assert(ui.homeKey == "Dispel" and not Running(BY_ID.aggro), "aggro leaked into Dispel")
    CheckAggroScene(ui, false)
    Borders()
    widget:Show()
    panel:SetHeight(height)
end

local ran = 0
for _, case in ipairs({ { "all frames", "player", "aggro" }, { "all frames", "player", "dispel" }, { "all frames", "player", "purge" },
    { "all frames", "player", "boss_target" }, { "player", "target", "aggro" }, { "target", "player", "aggro" },
    { "target", "player", "purge" }, { "party", "raid", "aggro" } }) do
    local scope, other, id = case[1], case[2], case[3]
    if Find(Rows.Open(mw, scope), Control("highlight.preview." .. id)) then
        assert(Behave(scope, other, BY_ID[id], true), scope .. " " .. id .. ": the scope refused the test")
        ran = ran + 1
    end
end
assert(ran >= 4, ("only %d running rows"):format(ran))

if offered.boss then
    local db = M.EnsureDB()
    db.general.bossTargetHighlightStyle = "BORDER_ARROW"
    M.ApplyService.NoteWrite()
    local ui = Rows.Open(mw, "boss")
    Settle()
    local box = ui.unitBox
    local function CheckBoss(label)
        local body = box._unitScene:Frame()
        assert(body.MSUFUnitKey == nil and not body._msufDispatchActive, label .. ": scene retained a live unit")
        assert(body._msufBorderVisualSource == "bossTarget" and body._msufBorderShown, label .. ": lost boss border")
        assert(body._msufBossTargetIndicator:IsShown() and box.handleBossTarget:IsShown(), label .. ": lost marker or handle")
    end
    CheckBoss("initial")
    local scene = box._unitScene
    local body = scene:Frame()
    local marker = body._msufBossTargetIndicator
    local hides, paints = 0, 0
    local hide, setShown = marker.Hide, marker.SetShown
    function marker:Hide()
        hides = hides + 1
        return hide(self)
    end
    function marker:SetShown(shown)
        if not shown then hides = hides + 1 end
        return setShown(self, shown)
    end
    for _, edge in pairs(body.MSUFBorderEdges) do
        local color = edge.SetColorTexture
        function edge:SetColorTexture(...)
            paints = paints + 1
            return color(self, ...)
        end
    end
    local function Repeat(label, refresh)
        paints, hides = 0, 0
        assert(refresh(scene, true))
        CheckBoss(label)
        assert(hides == 0 and paints == 0, ("%s reset the sample (%d hides, %d edge paints)"):format(label, hides, paints))
    end
    Repeat("show", scene.Show)
    Repeat("geometry", scene.RefreshGeometry)
    core.UFPreviewZoomPan.Step(box, 1)
    Settle()
    CheckBoss("zoom")
    box._zoomPanX = (box._zoomPanX or 0) + 15
    box:RequestRefresh("UNIT_PREVIEW_ZOOM")
    Settle()
    CheckBoss("pan")
    db.boss.bossTargetIndicatorAnchor = "TOPRIGHT"
    db.boss.bossTargetIndicatorOffsetX = 12
    db.boss.bossTargetIndicatorOffsetY = -7
    db.general.highlightBorderThickness = 4
    M.ApplyService.NoteWrite()
    assert(scene:Show())
    Repeat("changed anchor", scene.RefreshGeometry)
    local point, parent, relative, x, y = marker:GetPoint()
    assert(point == "TOPRIGHT" and parent == body and relative == point and x == 12 and y == -7, "stale boss anchor")
    assert(body._msufBorderVisualThickness == 4, "stale boss highlight width")
    if body._msufBorderPhysicalLayout then
        local pixel = body._msufBossPhysicalPixel
        local pixels = math.max(1, math.floor(4 * body:GetEffectiveScale() / pixel + 0.5))
        assert(body._msufBorderPhysicalEdgeSize == pixel * pixels, "stale physical boss edge")
    else
        assert(body._msufBorderThickness == 4, "stale boss edge")
    end
    db.bars.barOutlineTexture = "BORDER:DIALOG"
    M.ApplyService.NoteWrite()
    assert(scene:Show())
    local corner = assert(body.MSUFBorderTexturePieces[1])
    assert(corner:IsShown(), "boss texture missing")
    local spec = body.MSUFSpec
    spec.width, spec.height = 177, 19
    assert(scene:Show() and scene:RefreshGeometry(true))
    assert(body._msufBorderTrueOutlineWidth == 177 and body._msufBorderTrueOutlineHeight == 19, "stale boss texture size")
    for _, shape in ipairs({ "ROUNDED", "SLANTED" }) do
        local enabled = shape == "ROUNDED" and "roundedFramesEnabled" or "slantedBarsEnabled"
        body._msufRUFForcedStyle, db.bars[enabled] = shape, true
        G.MSUF_ApplyRoundedUnitframes()
        assert(scene:Show() and scene:RefreshGeometry(true))
        CheckBoss(shape)
        assert(body._msufRoundedBorderStyledRings._msufArtShown and not corner:IsShown(), "missing shaped outline")
        body._msufRUFForcedStyle, db.bars[enabled] = nil, false
        G.MSUF_ApplyRoundedUnitframes()
        assert(scene:Show() and corner:IsShown(), "square outline did not return")
    end
    assert(ui:SetScope("player"))
    Settle()
    local player = box._unitScene:Frame()
    assert(player._msufBorderVisualSource ~= "bossTarget" and not box.handleBossTarget:IsShown(), "boss paint leaked to Player")
end
print(("PASS border test rows: %d under their mode rows, %d run (setter scope, no value, no undo step, stop on leave and mode off): %s")
    :format(listed, ran, client))
