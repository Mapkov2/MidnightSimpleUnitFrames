-- Usage: lua5.1 menu_editor_dispel_preview_smoke.lua <root> <client> [nosetter]
-- The unit editor lists a "Preview" toggle on the Dispel and the Dispel Symbol parts only while the core exports the matching
-- setter. The row is an ephemeral toggle: it starts the live preview on the unit frame and writes no profile value. Its editor setting
-- carries an identity string (savedKey "<unit>.dispelOverlayPreview" / "<unit>.dispelSymbolPreview") that nothing may ever save.
-- With the setters: row listed, setter calls and scope, the preview stops when the part, the scope, the inspector or the master switch
-- changes, scrolling out keeps it running, a dragged symbol writes the offset keys, a click is no undo step and saves nothing, and undo,
-- redo, part Reset, Copy To and the whole-frame reset never put the identity key into MSUF_DB. With "nosetter" the setters are removed
-- first: no row and no widget.
local root, client, variant = ...
assert(root and client, "usage: <root> <client> [nosetter]")
local noSetter = variant == "nosetter"
assert(variant == nil or noSetter, "unknown variant " .. tostring(variant))
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        -- the part reset reads the client's factory profile through the codec
        env.C_EncodingUtil = codec.New()
        env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel }, { __index = env.Enum })
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, core, env = mw.M, mw.core, mw.env
local G, UP, History = core.PublicGlobals, M.UnitPage, core.History
assert(M.EditorSpecs.DispelPreviewSettings, "the Dispel preview rows are not in this tree")
assert(M.Open("home")) mw:RunTimers()

local KINDS = { "overlay", "symbol" }
local DEF = {
    overlay = { part = "Dispel", setter = "MSUF_SetDispelOverlayPreview", mode = "MSUF_DispelOverlayPreviewMode",
        scope = "MSUF_DispelOverlayPreviewScope", saved = "dispelOverlayPreview" },
    symbol = { part = "Dispel Symbol", setter = "MSUF_SetDispelSymbolPreview", mode = "MSUF_DispelSymbolPreviewMode",
        scope = "MSUF_DispelSymbolPreviewScope", saved = "dispelSymbolPreview" },
}
local UNITS = { "player", "target" }

local calls, domains, installs, drag = {}, {}, 0, nil
local function Fmt(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    return table.concat(parts, ",")
end
local function Remove(name)
    rawset(G, name, nil)
    if rawget(env, name) ~= nil then rawset(env, name, nil) end
end
local function Install(name, fn)
    rawset(G, name, fn)
    if rawget(env, name) ~= nil then rawset(env, name, fn) end
end
if noSetter then
    for _, kind in ipairs(KINDS) do Remove(DEF[kind].setter) end
else
    for _, kind in ipairs(KINDS) do
        local original = assert(G[DEF[kind].setter], DEF[kind].setter .. " is not exported on " .. client)
        Install(DEF[kind].setter, function(...)
            calls[#calls + 1] = kind .. "(" .. Fmt(...) .. ")"
            return original(...)
        end)
    end
    local original = assert(G.MSUF_SetDispelSymbolPreviewMoveHandler, "the symbol drag registration is not exported")
    Install("MSUF_SetDispelSymbolPreviewMoveHandler", function(handler)
        installs, drag = installs + 1, handler
        return original(handler)
    end)
end
local requestDomains = M.RequestUnitDomains
M.RequestUnitDomains = function(unit, reason, opts)
    domains[#domains + 1] = Fmt(unit, reason)
    return requestDomains(unit, reason, opts)
end
-- the reset prompts are captured and accepted by hand
local prompts = {}
M.ShowPrompt = function(_, spec) prompts[#prompts + 1] = spec end
local Shared = M.UnitSectionsShared

local function Flat(value, prefix, out, seen)
    if type(value) ~= "table" then out[#out + 1] = prefix .. "=" .. tostring(value) return end
    if seen[value] then return end
    seen[value] = true
    for k, v in pairs(value) do Flat(v, prefix .. "." .. tostring(k), out, seen) end
end
local function Lines() local out = {} Flat(M.EnsureDB(), "db", out, {}) return out end
local function Diff(before, after)
    local a, b, out = {}, {}, {}
    for _, line in ipairs(before) do a[line] = true end
    for _, line in ipairs(after) do b[line] = true if not a[line] then out[#out + 1] = "+" .. line end end
    for _, line in ipairs(before) do if not b[line] then out[#out + 1] = "-" .. line end end
    table.sort(out)
    return out
end
-- The identity string must not exist anywhere in the saved profile, as a key or as a value.
local function AssertNoLeak(label)
    for _, line in ipairs(Lines()) do
        assert(not line:find("dispelOverlayPreview", 1, true) and not line:find("dispelSymbolPreview", 1, true),
            label .. ": the preview identity reached MSUF_DB: " .. line)
    end
end
local function Undos() return History.GetHistoryState().undoCount end

local function ControlId(unit, kind) return ("menu2.uf_%s.unit.dispel.%s.preview"):format(unit, kind) end
local function OpenUnit(unit)
    assert(M.Open("uf_" .. unit)) mw:RunTimers()
    local ui = assert(M.cache.uf_editor.editorUI)
    ui.body:SetSize(1250, 540) ui:Layout()
    if ui.scope ~= unit then ui:SetScope(unit) mw:RunTimers() end
    return ui
end
local function PartByKey(ui, key)
    for _, part in ipairs(ui.parts) do if part.key == key then return part end end
end
local function FindRow(ui, id)
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(part.settings) do
            if setting.key == id then return part, setting end
        end
    end
end
local function AssertNoRow(ui, id, label)
    local part = FindRow(ui, id)
    assert(not part, label .. ": " .. id .. " is listed on part " .. tostring(part and part.key))
end

if noSetter then
    for _, unit in ipairs(UNITS) do
        local ui = OpenUnit(unit)
        assert(#M.EditorSpecs.DispelPreviewSettings(unit) == 0, unit .. ": preview settings are offered without a setter")
        for _, kind in ipairs(KINDS) do
            local id = ControlId(unit, kind)
            AssertNoRow(ui, id, "nosetter")
            local part = PartByKey(ui, DEF[kind].part)
            if part then
                ui:SelectPart(part.key, false) mw:RunTimers()
                assert(not (ui.unitEditorWidgets and ui.unitEditorWidgets[id]), unit .. ": a preview widget was built without its setter")
            end
        end
    end
    assert(#calls == 0 and installs == 0, "a setter or the drag registration was called without the setters")
    print("PASS dispel preview rows are absent without the core setters: " .. client)
    return
end

local function Reset()
    for _, kind in ipairs(KINDS) do G[DEF[kind].setter](false) end
    calls, domains = {}, {}
end
local function AssertCalls(label, ...)
    local want = table.concat({ ... }, " ")
    assert(table.concat(calls, " ") == want, ("%s: setter calls [%s], expected [%s]"):format(label, table.concat(calls, " "), want))
    calls = {}
end
local function AssertFlags(label, kind, scope)
    local def = DEF[kind]
    assert((G[def.mode] == true) == (scope ~= nil) and G[def.scope] == scope,
        ("%s: %s preview flags %s/%s, expected %s"):format(label, kind, tostring(G[def.mode]), tostring(G[def.scope]), tostring(scope)))
end

local seenRows = 0
for _, unit in ipairs(UNITS) do
    local other = unit == "player" and "target" or "player"
    local ui = OpenUnit(unit)
    local rows = {}
    for _, kind in ipairs(KINDS) do
        local part, setting = FindRow(ui, ControlId(unit, kind))
        assert(part, unit .. ": no " .. kind .. " preview row")
        assert(part.key == DEF[kind].part, unit .. ": the " .. kind .. " row sits on " .. part.key)
        assert(setting.savedKey == unit .. "." .. DEF[kind].saved, "identity string changed: " .. tostring(setting.savedKey))
        for _, field in ipairs({ "scalarReset", "factoryValue", "geometry", "overrideSwitch", "ownerFlag", "previewPlacement", "layer", "color",
            "textSlot", "status", "prepareKind", "previewSize", "companionKey", "editorTwin", "presence" }) do
            assert(setting[field] == nil, unit .. " " .. kind .. ": the preview setting carries " .. field .. ", a consumer would act on it")
        end
        assert(part.presence ~= setting, "the preview row is the part's presence switch")
        assert(ui.mod.adapter.IsAvailable(setting, unit) == true, unit .. " " .. kind .. ": row not available")
        rows[kind] = { part = part, setting = setting }
        seenRows = seenRows + 1
    end

    -- the shared scope offers no unit preview
    local defaults = assert(M.EditorPilot.Open("all frames")) mw:RunTimers()
    for _, kind in ipairs(KINDS) do AssertNoRow(defaults, ControlId(unit, kind), "all frames") end
    ui = OpenUnit(unit) mw:RunTimers()

    for _, kind in ipairs(KINDS) do
        local def, row = DEF[kind], rows[kind]
        local part, setting = row.part, row.setting
        local id = setting.key
        local function Widget() return ui.unitEditorWidgets[id] end
        local function Master(on)
            ui.mod.adapter.SetPresence(part, unit, on)
            ui:RefreshSelection() mw:RunTimers()
            ui:Reveal(unit, part.key, setting)
        end
        local function Click(value)
            local widget = Widget()
            local before = Undos()
            widget:SetChecked(value)
            widget:Click("LeftButton") mw:RunTimers()
            return Undos() - before
        end
        -- The stub does not hide a child with its parent: the frame the user no longer sees is hidden by hand.
        local function Hide() local widget = Widget() World.FireVisibilityScripts(widget) widget:Hide() end
        local function Back()
            if ui.scope ~= unit then ui:SetScope(unit) mw:RunTimers() end
            if not ui.inspector:IsVisible() then ui.inspector:Show() end
            ui:SelectPart(part.key, false) mw:RunTimers()
            ui:Reveal(unit, part.key, setting)
            Widget():Show()
        end
        local label = unit .. " " .. kind

        ui:SelectPart(part.key, false) mw:RunTimers()
        assert(ui:Reveal(unit, part.key, setting), label .. ": reveal")
        assert(Widget(), label .. ": the row built no widget")
        Reset()

        -- the toggle follows the card's master switch
        Master(false)
        assert(Widget():IsEnabled() ~= true, label .. ": the toggle stays enabled with the card off")
        Master(true)
        assert(Widget():IsEnabled() == true, label .. ": the toggle is disabled with the card on")
        calls = {}

        -- on and off: one setter call each with the unit as scope, no undo step, nothing saved
        local before = Lines()
        assert(Click(true) == 0, label .. ": the click added an undo step")
        AssertCalls(label .. " on", kind .. "(true," .. unit .. ")")
        AssertFlags(label .. " on", kind, unit)
        assert(Widget():GetChecked() == true, label .. ": toggle not checked while running")
        assert(#Diff(before, Lines()) == 0, label .. ": the click changed saved values")
        assert(Click(false) == 0, label .. ": the click added an undo step")
        AssertCalls(label .. " off", kind .. "(false," .. unit .. ")")
        AssertFlags(label .. " off", kind, nil)
        assert(#Diff(before, Lines()) == 0, label .. ": the click changed saved values")

        -- master switch off while running stops it
        Click(true) calls = {}
        Master(false)
        AssertCalls(label .. " master off", kind .. "(false)")
        AssertFlags(label .. " master off", kind, nil)
        Master(true) Reset()

        -- the row stops when the part, the scope or the inspector leaves; the preview of this unit ends with one stop call
        for _, leave in ipairs({ "part", "scope", "inspector" }) do
            Click(true) calls = {}
            if leave == "scope" then ui:SetScope(other) mw:RunTimers()
            elseif leave == "inspector" then ui.inspector:Hide()
            else
                local sibling = ui.parts[1].key == part.key and ui.parts[2].key or ui.parts[1].key
                ui:SelectPart(sibling, false) mw:RunTimers()
            end
            Hide() mw:RunTimers()
            AssertCalls(label .. " leaves (" .. leave .. ")", kind .. "(false)")
            AssertFlags(label .. " leaves (" .. leave .. ")", kind, nil)
            Back() Reset()
        end

        -- scrolled out of view inside the open inspector: it runs on
        Click(true) calls = {}
        Hide() mw:RunTimers()
        AssertCalls(label .. " scrolls out")
        AssertFlags(label .. " scrolls out", kind, unit)
        Back() Click(false) Reset()

        -- scrolled out, then the master switch goes off and on from the part's list switch: no refresher of the hidden row runs, the
        -- switch itself ends the preview and it does not come back with the switch
        Click(true) calls = {}
        Hide() mw:RunTimers()
        ui.mod.adapter.SetPresence(part, unit, false)
        AssertCalls(label .. " master off while scrolled out", kind .. "(false)")
        AssertFlags(label .. " master off while scrolled out", kind, nil)
        ui.mod.adapter.SetPresence(part, unit, true)
        AssertCalls(label .. " master on again while scrolled out")
        AssertFlags(label .. " master on again while scrolled out", kind, nil)
        Back() Reset()

        -- scrolled out first, then the part, the scope or the inspector is left: the hidden row never hides again, the preview still ends
        for _, leave in ipairs({ "part", "scope", "inspector" }) do
            Click(true) calls = {}
            Hide() mw:RunTimers()
            AssertCalls(label .. " scrolls out before the " .. leave .. " is left")
            AssertFlags(label .. " scrolls out before the " .. leave .. " is left", kind, unit)
            if leave == "scope" then ui:SetScope(other) mw:RunTimers()
            elseif leave == "inspector" then World.FireVisibilityScripts(ui.inspector) ui.inspector:Hide()
            else
                local sibling = ui.parts[1].key == part.key and ui.parts[2].key or ui.parts[1].key
                ui:SelectPart(sibling, false) mw:RunTimers()
            end
            AssertCalls(label .. " ends after scrolling out (" .. leave .. ")", kind .. "(false)")
            AssertFlags(label .. " ends after scrolling out (" .. leave .. ")", kind, nil)
            Back() Reset()
        end

        -- the shell ends the remembered previews only after it let go of its table: a stop may reach back into the editor
        local settled = {}
        ui.hiddenPreviews = {}
        for _ = 1, 2 do
            ui.hiddenPreviews[{}] = { part = part.key, scope = unit, stop = function() settled[#settled + 1] = ui.hiddenPreviews == nil end }
        end
        World.FireVisibilityScripts(ui.inspector) ui.inspector:Hide()
        assert(#settled == 2 and settled[1] and settled[2], label .. ": a stop ran while the shell still walked its hidden previews")
        Back() Reset()

        -- another unit's preview is left alone when this row goes away
        G[def.setter](true, other) calls = {}
        Hide() mw:RunTimers()
        AssertCalls(label .. " leaves while " .. other .. " previews")
        AssertFlags(label .. " leaves while " .. other .. " previews", kind, other)
        G[def.setter](false)
        Back() Reset()

        -- the dragged symbol writes the same offset keys the drag always wrote, as one undo step
        if kind == "symbol" then
            assert(Click(true) == 0)
            assert(installs == 1 and drag, "the drag registration is not installed once, lazily, by the first symbol preview")
            calls, domains = {}, {}
            local snapshot, steps, conf = Lines(), Undos(), UP.GetConf(unit)
            local oldX, oldY = conf.unitDispelSymbolX, conf.unitDispelSymbolY
            drag(unit, 7, -9) mw:RunTimers()
            assert(conf.unitDispelSymbolX == 7 and conf.unitDispelSymbolY == -9, label .. ": the drag wrote other offsets")
            for _, line in ipairs(Diff(snapshot, Lines())) do
                assert(line:find("^[+-]db%." .. unit .. "%.unitDispelSymbol[XY]="), label .. ": the drag changed " .. line)
            end
            assert(table.concat(domains, " "):find(unit .. ",MSUF2_UF_DISPEL_SYMBOL_DRAG", 1, true), label .. ": drag domains " .. table.concat(domains, " "))
            AssertCalls(label .. " drag")
            -- the drag itself records nothing; the next history boundary (the click that ends the preview) folds its write into one step
            assert(Undos() == steps, label .. ": the drag recorded a step by itself")
            Click(false)
            assert(Undos() - steps == 1, label .. ": drag and stop are not one undo step, got " .. (Undos() - steps))
            History.Undo() mw:RunTimers()
            assert(conf.unitDispelSymbolX == oldX and conf.unitDispelSymbolY == oldY, label .. ": undo of the drag")
            History.Redo() mw:RunTimers()
            assert(conf.unitDispelSymbolX == 7 and conf.unitDispelSymbolY == -9, label .. ": redo of the drag")
            Reset()
        end
        AssertNoLeak(label)
    end

    -- Both previews running while every flow that walks the part's settings or the unit record runs.
    for _, kind in ipairs(KINDS) do G[DEF[kind].setter](true, unit) end

    -- undo and redo everything the run recorded
    for _ = 1, History.GetHistoryState().undoCount do History.Undo() mw:RunTimers() end
    AssertNoLeak(unit .. " after undo")
    for _ = 1, History.GetHistoryState().redoCount do History.Redo() mw:RunTimers() end
    AssertNoLeak(unit .. " after redo")

    -- Reset. The record starts at the client's factory values; both Dispel cards are on with non-default neighbours and the Opacity part
    -- has two changed values. The Dispel parts own no resettable value (no button, no prompt); Opacity resets for real and saves no preview key.
    local factory = assert(Shared.FactoryProfile(), "no factory profile: a reset prompt could not appear")
    local db, conf = M.EnsureDB(), UP.GetConf(unit)
    for key, value in pairs(factory[unit]) do db[unit][key] = M.DeepCopy(value) end
    for _, kind in ipairs(KINDS) do ui.mod.adapter.SetPresence(rows[kind].part, unit, true) end
    conf.unitDispelOverlayAlpha, conf.unitDispelSymbolSize = 0.6, 20
    assert(type(factory[unit].oocFadeEnabled) == "boolean" and type(factory[unit].alphaExcludeTextPortrait) == "boolean")
    db[unit].oocFadeEnabled, db[unit].alphaExcludeTextPortrait = not factory[unit].oocFadeEnabled, not factory[unit].alphaExcludeTextPortrait
    M.SyncExternalHistoryState()
    for _, kind in ipairs(KINDS) do
        local part = rows[kind].part
        ui:SelectPart(part.key, false) mw:RunTimers()
        ui:RefreshSelection()
        prompts = {}
        assert(M.UnitEditorReset.Count(ui, part) == 0, unit .. " " .. part.key .. ": Reset counts values")
        assert(not M.UnitEditorReset.Prompt(ui, part) and #prompts == 0, unit .. " " .. part.key .. ": Reset offers a prompt")
        assert(not (ui.resetPart and ui.resetPart:IsShown()), unit .. " " .. part.key .. ": the Reset button is shown")
        for _, candidate in ipairs(part.resetCandidates or {}) do
            assert(not candidate.control:find("%.dispel%.%a+%.preview$"), "a preview row is a reset candidate: " .. candidate.control)
        end
    end
    ui:SelectPart("Opacity", false) mw:RunTimers()
    ui:RefreshSelection()
    prompts = {}
    assert(ui.resetPart and ui.resetPart:IsShown() and ui.resetPart.count >= 2, unit .. ": Opacity offers no reset")
    World.FireScript(ui.resetPart, "OnClick", "LeftButton")
    assert(prompts[1] and prompts[1].onAccept(), unit .. ": the Opacity reset was refused")
    mw:RunTimers()
    assert(db[unit].oocFadeEnabled == factory[unit].oocFadeEnabled and db[unit].alphaExcludeTextPortrait == factory[unit].alphaExcludeTextPortrait,
        unit .. ": the Opacity reset left the values")
    AssertNoLeak(unit .. " after part Reset")
    M.Undo() mw:RunTimers()
    AssertNoLeak(unit .. " after Undo of the part Reset")
    M.Redo() mw:RunTimers()

    -- Copy to another unit and to all frames, every part ticked (the Copy window)
    local button = env.CreateFrame("Button", nil, env.UIParent)
    for _, dest in ipairs({ other, "all" }) do
        assert(M.EditorPilot.ShowCopy(button, ui), "the Copy window did not open")
        M.CopyWindow.SetTab("to")
        if dest == "all" then M.CopyWindow.PickAll() else M.CopyWindow.Pick(dest) end
        for _, chip in ipairs(M.CopyPlan.CHIPS) do M.CopyWindow.State().manual[chip.id] = true end
        -- The window copies only once every picked frame is counted (its button waits as well).
        mw:RunTimers()
        M.CopyWindow.Run() mw:RunTimers()
        assert(not M.CopyWindow.api.GetPopup():IsShown(), "the Copy window stayed open after Copy to " .. dest)
        AssertNoLeak(unit .. " after Copy To " .. dest)
    end

    -- Whole-frame reset: the editor page has none; the unit page key replaces the record from the factory table
    assert(not M.PageHasReset("uf_editor"), "the editor page offers a whole-frame reset")
    assert(M.PageHasReset("uf_" .. unit), "the unit page has no reset")
    assert(M.ResetPageToDefaults("uf_" .. unit), unit .. ": whole-frame reset refused") mw:RunTimers()
    AssertNoLeak(unit .. " after the whole-frame reset")
    Reset()
end
assert(seenRows == #UNITS * #KINDS, "rows seen: " .. seenRows)
print(("PASS dispel preview rows: setter calls and scope, stop on part/scope/inspector/master, drag offsets, 0 undo steps, nothing saved: %s"):format(client))
