-- The aura rows of the unit editor: every write goes through the row spec (Specs.RowAccess) and persists exactly what
-- the 7.0 aura workspace persisted. The 7.0 page is gone from the menu, so its result is recorded in
-- tools/tests/menu_editor_aura_rows_fixture.lua (one entry per client): the target's lane and Custom container records after
-- the write sequence below.
--   verify (default): lua menu_editor_aura_rows_smoke.lua <root> <client>
--   record: lua menu_editor_aura_rows_smoke.lua <root> <client> record <fixture path>
--   record needs a tree that still builds the uf_target page (ux10\snapshots\pre-d1): it replays the sequence through the
--   page's own widgets, asserts the spec rows persisted the same, and writes this client's entry into the fixture file.
--   child copy-raise (run by the verify mode): a read copy that raises, then the row guard's next frame.
local root, client, mode, fixturePath = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local options = {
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
}
local mw = World.Open(root, client, options)
local M, core, db = mw.M, mw.core, mw.env.MSUF_DB
local Aura = assert(M.UnitEditorAuraRows)
local Specs = assert(M.EditorSpecs)
local H = dofile(root .. "/tools/tests/profile_state_harness.lua")
local function Snapshot(value) return H.Literal(value) end
local function Same(a, b, where) assert(Snapshot(a) == Snapshot(b), where) end

local initialTabs = { target = "custom3" }
local initialTools = { target = { custom3 = "whitelist" } }
M.unitAuraTabSelection, M.unitAuraToolSelection = initialTabs, initialTools
M.SetMenuStateValue("auraStyleGFLane", "debuff")
M.SetMenuStateValue("auraFilterLane", "debuff")
local ui = assert(M.EditorPilot.Open("target"))
mw:RunTimers()
local profile, accounts = core.ProfileFields.CopySnapshot(db), core.ProfileFields.CopySnapshot(mw.env.MSUF_GlobalDB.char)
local function Find(suffix, value, scope)
    if scope and scope ~= ui.scope then
        ui = assert(M.EditorPilot.Open(scope))
        if ui.body:GetWidth() < 1250 then
            ui.body:SetSize(1250, 540)
            ui.inspectorPanel:SetSize(380, 470)
            ui:Layout()
        end
    end
    for _, part in ipairs(ui.parts) do
        for _, row in ipairs(part.settings) do
            if row.prepareValue == value and row.control:sub(-#suffix) == suffix then return row, part.key end
        end
    end
    error("missing " .. suffix .. " in " .. value)
end

-- The row's own read and write, as the editor binds them. valid() is the row's availability in the current container type.
local function Binding(row)
    local access = assert(Specs.RowAccess(row, ui.scope), row.control .. " " .. row.prepareValue)
    local function valid() return Aura.IsAvailable(row) end
    assert(valid(), row.control .. " " .. row.prepareValue)
    return access.get, access.set, valid
end

local buff = Find("unit-workspace.lane.buff.layout.max-icons", "buff_layout")
local debuff = Find("unit-workspace.lane.debuff.layout.max-icons", "debuff_layout")
local custom1 = Find("custom-container.setup.enabled", "custom1_setup")
local custom2 = Find("custom-container.setup.enabled", "custom2_setup")
local auraType = Find("custom-container.setup.aura-type", "custom1_setup")
local harmful = Find("custom-container.filters.crowdcontrol", "custom1_filters")
local helpful = Find("custom-container.filters.cancelable", "custom1_filters")
local buffGet, buffSet = Binding(buff)
local debuffGet = Binding(debuff)
local oneGet, oneSet = Binding(custom1)
local twoGet, twoSet = Binding(custom2)
local typeGet, typeSet = Binding(auraType)
assert(type(buffGet()) == "number" and type(debuffGet()) == "number")
assert(oneGet() == false and twoGet() == false and typeGet() == "BUFF")
assert(not Aura.IsAvailable(harmful) and Aura.IsAvailable(helpful))
local helpGet, _, validHelpful = Binding(helpful)
assert(type(helpGet()) == "boolean")
Same(profile, db, "inspecting aura rows changed profile")
Same(accounts, mw.env.MSUF_GlobalDB.char, "inspecting aura rows changed character state")
Same(initialTabs, { target = "custom3" }, "browsing changed native aura tab")
Same(initialTools, { target = { custom3 = "whitelist" } }, "browsing changed native aura tool")

local priorDebuff = debuffGet()
local nextAmount = buffGet() == 6 and 7 or 6
buffSet(nextAmount)
assert(buffGet() == nextAmount and debuffGet() == priorDebuff, "buff slider wrote another lane")
twoSet(true)
assert(twoGet() == true and oneGet() == false, "Custom 2 wrote Custom 1")
oneSet(true)
assert(oneGet() == true)
typeSet("DEBUFF")
assert(typeGet() == "DEBUFF" and Aura.IsAvailable(harmful) and not Aura.IsAvailable(helpful))
assert(not validHelpful(), "parked BUFF row can write a DEBUFF")
local crowdGet, crowdSet, validCrowd = Binding(harmful)
crowdSet(true)
assert(crowdGet() == true and db.auras3.customContainers.perUnit.target.items[1].filters.crowdControl == true)
typeSet("BUFF")
assert(typeGet() == "BUFF" and not validCrowd() and not Aura.IsAvailable(harmful) and Aura.IsAvailable(helpful))
assert(type(Binding(helpful)()) == "boolean")
-- The persisted lane and independent custom containers are what the 7.0 workspace persisted for the same values.
local observed = { items = Snapshot(db.auras3.customContainers.perUnit.target.items), lane = Snapshot(db.auras3.perUnit.target) }
if mode == "record" then
    local legacy = World.Open(root, client, options)
    local N = legacy.M
    local entry = assert(N.BuildPageEntry("uf_target", true), "record needs a tree that still builds the uf_target page")
    local function ClassicSet(row, value)
        local tab, tool = row.prepareValue:match("^(%w+)_(%w+)$")
        N.unitAuraTabSelection.target = tab
        N.AurasParts.SetUnitAuraTool("target", tab, tool)
        N.RefreshPageAreas(entry)
        N.Widgets.EnsureSectionContent(assert(entry.sections.auras))
        local source = assert(N.RuntimeControlCatalog.Get(row.control), row.control)
        local action = assert(source.widget._msuf2CommandAction, row.control)
        action.set(value)
        assert(action.get() == value, row.control)
    end
    ClassicSet(buff, nextAmount)
    ClassicSet(custom2, true)
    ClassicSet(custom1, true)
    ClassicSet(auraType, "DEBUFF")
    ClassicSet(harmful, true)
    ClassicSet(auraType, "BUFF")
    local original = legacy.env.MSUF_DB.auras3
    local recorded = { items = Snapshot(original.customContainers.perUnit.target.items), lane = Snapshot(original.perUnit.target) }
    assert(recorded.items == observed.items, "classic/custom container mismatch")
    assert(recorded.lane == observed.lane, "classic/unit aura lane mismatch")
    local all = loadfile(fixturePath)
    all = all and all() or {}
    all[client] = recorded
    local clients = {}
    for name in pairs(all) do clients[#clients + 1] = name end
    table.sort(clients)
    local out = { "-- Recorded by menu_editor_aura_rows_smoke.lua (record mode) from the 7.0 aura workspace (ux10\\snapshots\\pre-d1).",
        "-- Per client: the target's Custom container records (items) and unit aura lane (lane) as profile_state_harness literals.", "return {" }
    for _, name in ipairs(clients) do
        out[#out + 1] = ("    [%q] = {\n        items = %q,\n        lane = %q,\n    },"):format(name, all[name].items, all[name].lane)
    end
    out[#out + 1] = "}"
    local file = assert(io.open(fixturePath, "wb"))
    file:write(table.concat(out, "\n"), "\n")
    file:close()
    print(("RECORDED %s -> %s"):format(client, fixturePath))
else
    local oracle = assert(dofile(root .. "/tools/tests/menu_editor_aura_rows_fixture.lua")[client], "no recorded aura rows for " .. client)
    assert(oracle.items == observed.items, "custom containers differ from the 7.0 workspace")
    assert(oracle.lane == observed.lane, "unit aura lane differs from the 7.0 workspace")
end
if client == "Mainline" or client == "Forever" then
    local motion = Find(".animate-new-icons", "buff", "all frames")
    local get, set = Binding(motion)
    local nextValue = not get()
    set(nextValue)
    assert(get() == nextValue and db.auras3.shared.animateNewIcons == nextValue, "shared appearance write")
end
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
ui:RefreshSelection()
for index = 1, 3 do
    local row, part = Find("custom-container.setup.aura-type", "custom" .. index .. "_setup", "target")
    assert(ui:Reveal("target", part, row))
    mw:RunTimers()
    local widget = assert(ui.unitEditorWidgets[row.key])
    local originalType = widget._msuf2CommandAction.get()
    local otherType = originalType == "BUFF" and "DEBUFF" or "BUFF"
    for _, value in ipairs({ otherType, originalType }) do
        assert(widget:IsVisible() and widget._msuf2OnValueChanged)
        widget._msuf2OnValueChanged(value)
        mw:RunTimers()
        assert(M.activeKey == "uf_editor" and ui.inspectedKey == part, "container edit left the visible editor")
        widget = assert(ui.unitEditorWidgets[row.key])
        assert(widget._msuf2CommandAction.get() == value, "wrong container type after structural edit")
    end
end
Same(initialTabs, { target = "custom3" }, "a native edit replaced the user's tab")
assert(M.auraStyleGFLane == "debuff" and M.auraFilterLane == "debuff")
local fresh = World.Open(root, client, options)
local freshUI = assert(fresh.M.EditorPilot.Open("target"))
freshUI.body:SetSize(1250, 540)
freshUI.inspectorPanel:SetSize(380, 470)
freshUI:Layout()
local function Items()
    local containers = fresh.env.MSUF_DB.auras3.customContainers
    local target = containers and containers.perUnit and containers.perUnit.target
    return target and target.items or {}
end
local reminder
for _, part in ipairs(freshUI.parts) do
    for _, row in ipairs(part.settings) do
        if row.savedKey == "auras3.customContainers.perUnit.target.items.1.placed.reminderEnabled" and row.kind == "dropdown" then
            assert(freshUI:Reveal("target", part.key, row))
            reminder = freshUI.unitEditorWidgets[row.key]
        end
    end
end
assert(reminder and reminder:IsVisible() and not Items()[4])
local canEditReminder = reminder:IsEnabled()
reminder._msuf2OnValueChanged("reminder")
fresh:RunTimers()
assert(not Items()[4], "refreshing Custom 1 created the separate Target dots container")
if canEditReminder then
    assert(Items()[1].placed.reminderEnabled, "Custom 1 did not apply its reminder")
else
    assert(not Items()[1], "disabled reminder created a container")
end
print(("PASS %s: aura spec rows, buff, debuff, shared appearance and Custom 1/2 writes; sparse browsing and aura-type visibility"):format(client))

ui:SetScope("target")
local items = db.auras3.customContainers.perUnit.target.items
if canEditReminder then
    local mode = Specs.RowAccess(Find("custom-container.reminder.enabled", "custom1_setup"), "target")
    local opacity = Specs.RowAccess(Find("custom-container.appearance.opacity", "custom1_style"), "target")
    local iconHeight = Specs.RowAccess(Find("custom-container.layout.iconheightpercent", "custom1_layout"), "target")
    local spaceAround = Specs.RowAccess(Find("style-padding", "custom1_style"), "target")
    local missing = Specs.RowAccess(Find("custom-container.reminder.opacity", "custom1_setup"), "target")
    assert(opacity.enabled() and iconHeight.enabled() and spaceAround.enabled() and not missing.enabled(), "active mode opacity/layout controls")
    opacity.set(60)
    mode.set("reminder")
    assert(not opacity.enabled() and missing.enabled(), "fixed slots still offer the flowing lane opacity")
    assert(not iconHeight.enabled() and not spaceAround.enabled(),
        "fixed slots still offer icon height or space-around controls")
    missing.set(30)
    assert(opacity.get() == 60 and missing.get() == 30, "reminder overwrote active opacity")
    mode.set("active")
    assert(opacity.enabled() and iconHeight.enabled() and spaceAround.enabled()
        and not missing.enabled() and opacity.get() == 60, "returning to active lost saved settings")
end

do
    local settings = M.AuraSettings
    for _, lane in ipairs({ "buff", "debuff" }) do
        for _, priority in ipairs({ true, false }) do
            local options = settings.AuraSortMethodValues(lane, priority)
            local seen = {}
            for _, option in ipairs(options) do
                local value = option.value
                assert(settings.NormalizeAuraSortMethodForLane(lane, value, priority) == value, lane .. " rejects its own choice " .. value)
                seen[value] = true
            end
            assert((seen.CUSTOM_PRIORITY == true) == priority)
            assert((seen.BIG_DEFENSIVE == true) == (lane == "buff") and (seen.UNIT_FRAME_DEBUFF == true) == (lane == "debuff"))
        end
    end
end
do
    local a3, model = core.MSUF_Auras3, M.AurasParts.Model
    local item = model.CustomContainer("target", 1, true)
    item.enabled, item.placed.reminderEnabled = true, false
    model.AddCustomContainerSpell("target", 1, 1459, true)
    -- Whether the compiled lane sorts by this choice (the Classic compiler numbers the choices, Retail keeps their names).
    local function SortsBy(method)
        a3.BumpRuntimeConfig()
        local lane = assert(a3.ResolveUnitFrameConfig("target").lanes.custom1)
        if a3._ClassicCompile then return lane.sortOrder == a3._ClassicCompile.SortMode(method) end
        return method == (lane.customPriority and "CUSTOM_PRIORITY" or lane.sortMethod)
    end
    local _, setType = Binding(Find("custom-container.setup.aura-type", "custom1_setup"))
    for _, lane in ipairs({ "buff", "debuff" }) do
        setType(lane:upper())
        local get, set = Binding(Find("ordering." .. lane .. "-sort-method", "custom1_behavior"))
        local valid = lane == "buff" and "BIG_DEFENSIVE" or "UNIT_FRAME_DEBUFF"
        local stale = lane == "buff" and "UNIT_FRAME_DEBUFF" or "BIG_DEFENSIVE"
        item.placed.sortMethod = stale
        Aura.Invalidate()
        assert(get() == "DEFAULT", "Sort by shows " .. stale .. ", which the " .. lane .. " lane does not offer")
        assert(SortsBy("DEFAULT"), "Sort by shows Player & Priority First, but the " .. lane .. " lane still sorts by the stale " .. stale)
        assert(item.placed.sortMethod == stale, "reading a stale sort rewrote the profile")
        set(valid)
        assert(get() == valid and SortsBy(valid), "lost " .. valid)
        set("CUSTOM_PRIORITY")
        assert(get() == "CUSTOM_PRIORITY" and SortsBy("CUSTOM_PRIORITY"), "lost custom priority")
    end
end
for slot = 1, 4 do
    local tab = "custom" .. slot
    local border, part = Find("appearance.dispel-type-border", tab .. "_style")
    assert(part == (slot == 4 and "Dots on target" or "Custom container " .. slot))
    assert(border.savedKey == "auras3.customContainers.perUnit.target.items." .. slot .. ".placed.debuffTypeBorderMode")
    if slot < 4 then
        local _, setType = Binding(Find("custom-container.setup.aura-type", tab .. "_setup"))
        setType("BUFF")
        assert(not Aura.IsAvailable(border))
        setType("DEBUFF")
        assert(Aura.IsAvailable(border))
    end
    local get, set, valid = Binding(border)
    local old = get()
    set(old == "OFF" and "SYMBOL" or "OFF")
    assert(items[slot].placed.debuffTypeBorderMode == get() and get() ~= old, border.savedKey)
    if slot < 4 then
        local _, setType = Binding(Find("custom-container.setup.aura-type", tab .. "_setup"))
        setType("BUFF")
        assert(not valid() and not Aura.IsAvailable(border))
    end
end
for _, part in ipairs(ui.parts) do
    for _, row in ipairs(part.settings) do
        local index = row.savedKey:match("^auras3%.customContainers%.perUnit%.target%.items%.([1-4])")
        local selected = (row.prepareValue or ""):match("^custom([1-4])_")
        if index and selected then assert(index == selected, row.control .. " " .. row.savedKey) end
        if row.control:find("pandemic", 1, true) and row.prepareKind == "unitAuraWorkspace" and index then
            assert(part.key == "Dots on target" and selected == "4", row.control)
        end
    end
end

-- A write keeps the tables of the read copy (a drag writes on every tick, and a new deep copy each time was about 100 KB of garbage
-- per tick). The rows then read from the rewritten copy what they read from a new one, and no read reaches the saved profile.
-- The whole copy is compared as well: a row answers with its own default where the copy lost a seeded one.
-- Player answers for the rows that left All frames (Blizzard's buff and debuff frames, weapon enchants: AF-B1), counted with them.
local moved, allFrames = M.EditorRoutes.MovedFromAllFrames, 0
local function Reads()
    local out = {}
    for _, scope in ipairs({ "all frames", "player", "target" }) do
        -- Player's parts are read without opening its page (the page itself is no aura read).
        local parts = scope == "player" and M.EditorShell.Module("unitframes").adapter.Parts(scope)
        if not parts then
            ui = assert(M.EditorPilot.Open(scope))
            parts = ui.parts
        end
        local first = #out
        for _, part in ipairs(parts) do
            for _, row in ipairs(part.settings) do
                local aura = row.prepareKind == "unitAuraWorkspace" or row.prepareKind == "auraStyleContainer" or row.page == "auras3_styling"
                local access = aura and (scope ~= "player" or moved[row.control]) and Aura.IsAvailable(row) and Specs.RowAccess(row, scope)
                if access then out[#out + 1] = scope .. " " .. row.key .. " = " .. Snapshot({ access.get() }) end
            end
        end
        if scope == "all frames" then allFrames = #out - first
        elseif scope == "player" then
            assert(allFrames + #out - first >= 10, "only " .. allFrames + #out - first .. " aura rows answer in all frames and moved to player")
        else
            assert(#out - first >= 20, "only " .. #out - first .. " aura rows answer in " .. scope)
        end
    end
    return table.concat(out, "\n"), Snapshot(assert(Aura.Snapshot(), "no read copy after a read"))
end
local function SameAsNew(step)
    local saved = Snapshot(db)
    local rewritten, rewrittenCopy = Reads()
    assert(saved == Snapshot(db), step .. ": reading the aura rows changed the saved profile")
    Aura.Release()
    local new, newCopy = Reads()
    assert(saved == Snapshot(db), step .. ": reading the aura rows from a new copy changed the saved profile")
    assert(rewritten == new, step .. ": the rows read another value from the rewritten copy than from a new one")
    assert(rewrittenCopy == newCopy, step .. ": the rewritten copy is not what a new copy is after the same reads")
end
local amountGet, amountSet = Binding(Find("unit-workspace.lane.buff.layout.max-icons", "buff_layout"))
if mode ~= "record" then
    Aura.Release()
    db.general.previewProbe = { 17 }
    local beforeSample = Snapshot(db)
    local sample = Aura.PreviewProfile(true)
    assert(not sample.general and sample.auras3 ~= db.auras3, "the shared sample copied unrelated settings or used live auras")
    amountGet()
    assert(Aura.Snapshot() == sample and sample.general.previewProbe ~= db.general.previewProbe and sample.general.previewProbe[1] == 17,
        "the first real aura row did not fill its independent read copy")
    assert(beforeSample == Snapshot(db), "the shared sample or the first row wrote to the profile")
    Aura.Release()
    local legacy = db.auras2
    db.auras2 = {}
    local beforeLegacy = Snapshot(db)
    assert(Aura.PreviewProfile(true).general.previewProbe[1] == 17, "legacy translation started without the full read copy")
    assert(beforeLegacy == Snapshot(db), "the sample migrated the saved profile")
    db.auras2, db.general.previewProbe = legacy, nil
    Aura.Release()
end
local amount = amountGet()
local copy = assert(Aura.Snapshot(), "no read copy after a read")
local copied = assert(copy.auras3)
for tick = 1, 4 do
    amountSet(amount + tick)
    assert(Aura.Snapshot() == nil, "a write left the read copy current")
    assert(amountGet() == amount + tick, "the row does not read its own write")
    assert(Aura.Snapshot() == copy and copy.auras3 == copied, "write " .. tick .. " replaced the read copy instead of rewriting it")
end
SameAsNew("slider writes")
-- A saved key that goes away (a reset clears keys) is gone from the rewritten copy as well.
local lane = db.auras3.perUnit.target
lane.copyProbe = { 1 }
amountSet(amount)
amountGet()
assert(Aura.Snapshot().auras3.perUnit.target.copyProbe[1] == 1, "a new saved key did not reach the read copy")
lane.copyProbe = nil
amountSet(amount)
amountGet()
assert(Aura.Snapshot().auras3.perUnit.target.copyProbe == nil, "a cleared key stayed in the read copy")
SameAsNew("cleared key")
-- The copy is marked current only when its rewrite is through, so that a rewrite that raised half way is done again by the next
-- read: at the rewrite's last step, the seed cache call, the copy is not current yet.
local model, current = M.AurasParts.Model, nil
local invalidate = model.InvalidateDefaultSeedCache
model.InvalidateDefaultSeedCache = function(...)
    current = Aura.Snapshot() ~= nil
    return invalidate(...)
end
Aura.Invalidate()
Aura.PreviewProfile()
model.InvalidateDefaultSeedCache = invalidate
assert(current == false, "the read copy is marked current before its rewrite is through")
assert(Aura.Snapshot(), "the rewritten read copy is not current")
-- Dragging or stepping Buffs/Debuffs Max through 0 must keep the slider writable while the sensor and lane switch stay on.
if mode ~= "copy-raise" then
    for _, spec in ipairs({
        { lane = "buff", suffix = "unit-workspace.lane.buff.layout.max-icons", group = "buff_layout", show = "showBuffs" },
        { lane = "debuff", suffix = "unit-workspace.lane.debuff.layout.max-icons", group = "debuff_layout", show = "showDebuffs" },
    }) do
        local row = Find(spec.suffix, spec.group)
        local access = assert(M.EditorSpecs.RowAccess(row, "target"), "no RowAccess for " .. spec.lane .. " max-icons")
        local startVal = access.get()
        for _, v in ipairs({ 2, 0, 3, 6 }) do
            assert(access.enabled == nil or access.enabled() == true, spec.lane .. " max-icons disabled at " .. tostring(v))
            access.write(v)
            assert(access.get() == v, spec.lane .. " max-icons failed to save " .. v .. ", got " .. tostring(access.get()))
        end
        assert(M.AurasParts.UnitLaneShown("target", spec.lane) == true, spec.lane .. " lane did not return to shown after 0 -> 6")
        -- An explicit lane hide or disabled sensor must still disable writes.
        model.WriteBool("target", spec.show, false)
        Aura.Invalidate()
        assert(access.enabled() == false, spec.lane .. " max-icons stayed enabled when lane switch was off")
        model.WriteBool("target", spec.show, true)
        model.SetUnitEnabled("target", false)
        Aura.Invalidate()
        assert(access.enabled() == false, spec.lane .. " max-icons stayed enabled when sensor was off")
        model.SetUnitEnabled("target", true)
        Aura.Invalidate()
        access.write(startVal)
    end
end
-- A lane without a saved Max: Pet on a new profile, any frame after a copy from such a Pet. The row shows how many icons the
-- frame draws, also after the lane was switched on together with the frame's aura sensor.
if mode ~= "record" and mode ~= "copy-raise" then
    local A3, live = core.MSUF_Auras3, { boss = "boss1", arena = "arena1" }
    for _, scope in ipairs({ "player", "target", "focus", "pet", "boss", "arena" }) do
        if M.SupportsUnitPage("uf_" .. scope) then
            local unit = live[scope] or scope
            local saved, sensor = db.auras3.perUnit[unit], model.UnitEnabled(scope)
            for _, name in ipairs({ "buff", "debuff" }) do
                db.auras3.perUnit[unit] = nil
                model.SetUnitEnabled(scope, true)
                local get = Binding(Find("unit-workspace.lane." .. name .. ".layout.max-icons", name .. "_layout", scope))
                local _, setVisible = Binding(Find("unit-workspace.lane." .. name .. ".layout.visible", name .. "_layout", scope))
                local function Check(when)
                    A3.BumpRuntimeConfig()
                    Aura.Invalidate()
                    local shown, used = get(), A3.ResolveUnitFrameConfig(unit).lanes[name].max
                    assert(shown == used, ("%s, %s without a saved Max, %s: Max shows %s, the frame draws up to %s"):format(
                        scope, name, when, tostring(shown), tostring(used)))
                    return shown
                end
                local max = Check("untouched")
                model.SetUnitEnabled(scope, false)
                Aura.Invalidate()
                setVisible(true)
                assert(Check("switched on") == max, scope .. ", " .. name .. ": switching the icons on changed Max")
            end
            db.auras3.perUnit[unit] = saved
            model.SetUnitEnabled(scope, sensor)
            A3.BumpRuntimeConfig()
            Aura.Invalidate()
        end
    end
    -- MSUF 6.0 to 6.02 had a border row for all frames at once. The frames draw their own value only.
    local shared = db.auras3.shared
    local oldMode, oldFlag = shared.debuffTypeBorderMode, shared.useDebuffTypeBorders
    shared.debuffTypeBorderMode, shared.useDebuffTypeBorders = "BORDER", true
    for _, scope in ipairs({ "player", "target", "focus", "pet", "boss", "arena" }) do
        if M.SupportsUnitPage("uf_" .. scope) then
            local unit = live[scope] or scope
            local get, set = Binding(Find("auras3-debuff-type-border-mode", "debuff_style", scope))
            local saved, sensor = db.auras3.perUnit[unit], model.UnitEnabled(scope)
            model.SetUnitEnabled(scope, true)
            local function Check(when)
                A3.BumpRuntimeConfig()
                Aura.Invalidate()
                local lane = A3.ResolveUnitFrameConfig(unit).lanes.debuff
                local drawn = (lane.showAuraSymbol or lane.showDispelTypeSymbol) and "SYMBOL"
                    or (lane.showAuraBorder or lane.showDispelTypeBorder) and "BORDER" or "OFF"
                assert(get() == drawn, ("%s, %s: Dispel-type Border shows %s, the frame draws %s"):format(
                    scope, when, tostring(get()), drawn))
                assert(model.ReadPreviewConfig(scope).debuffTypeBorderMode == drawn, scope .. ", " .. when .. ": wrong border in the preview")
                return drawn
            end
            db.auras3.perUnit[unit] = nil
            Check("without a saved border")
            set("SYMBOL")
            assert(Check("switched on") == "SYMBOL", scope .. ": the Dispel-type Border did not switch on")
            db.auras3.perUnit[unit] = saved
            model.SetUnitEnabled(scope, sensor)
        end
    end
    shared.debuffTypeBorderMode, shared.useDebuffTypeBorders = oldMode, oldFlag
    A3.BumpRuntimeConfig()
    Aura.Invalidate()
    Find("unit-workspace.lane.buff.layout.max-icons", "buff_layout", "target")
end
-- Child copy-raise: a read copy that raises ends the row's read and leaves its aura view set. The editor row guard's next
-- frame (UnitEditorRows.lua) takes the aura view and the read profile back, and the row then reads again. Record mode runs
-- on a pre-d1 tree: it has no kit, and its rows still caught the raise.
local Kit = mode ~= "record" and dofile(root .. "/tools/tests/armed_test_kit.lua")
if mode == "copy-raise" then
    local guard = M.UnitEditorRows.Guard
    db.general.copyProbe = 1
    Aura.Invalidate()
    amountGet()
    db.general.copyProbe = nil
    Aura.Invalidate()
    local generalMeta = getmetatable(db.general)
    Kit.ExitProbe(function()
        setmetatable(db.general, generalMeta)
        local left = M.editorAuraView ~= nil and guard.on
        guard.frame:GetScript("OnUpdate")(guard.frame, 0.016)
        local healed = M.editorAuraView == nil and model.editorReadProfile == nil and not guard.on
        print("EXIT-TICK copy-raise left=" .. tostring(left) .. " healed=" .. tostring(healed)
            .. " again=" .. tostring(amountGet() == amount))
    end)
    setmetatable(db.general, { __index = function() error("the saved profile raised") end }) -- raise: copy
    amountGet()
    error("the read copy did not raise")
end
if Kit then
    local script = assert(arg and arg[0], "script path required")
    local raise = "menu_editor_aura_rows_smoke.lua:" .. Kit.LineOf(script, "-- raise: " .. "copy") .. ": the saved profile raised"
    local output = Kit.Child(script, { root, client, "copy-raise" }, raise)
    assert(output:find("EXIT-TICK copy-raise left=true healed=true again=true", 1, true),
        "a read copy that raised left the row's aura view set after the next frame, or the row did not read again:\n" .. output)
end
print(("PASS %s: a write rewrites the aura read copy in place; the rows read it as a new copy"):format(client))
