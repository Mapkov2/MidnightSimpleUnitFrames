-- The Colors page's Resource mark dropdown and the editor's Resource marks part share one selected mark. The dropdown writes it
-- through ResourceExtrasPage.SelectMark, Add and Remove move it, the selection is clamped to the list, and the page's color
-- control follows the selected rule.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
-- On Mainline the character is a Brewmaster: his class resource is Stagger.
local mw = MenuWorld.Open(root, flavor, { page = "opt_colors", clientScriptBindings = true,
    nativeButtonLifecycle = flavor == "Mainline", beforeCore = function(world)
    if flavor ~= "Mainline" then return end
    MenuWorld.InstallNativeUnitInputs(world)
    MenuWorld.InstallEmptyAuraContainer(world)
    local env = world.env
    env.STAGGER_RED_TRANSITION, env.STAGGER_YELLOW_TRANSITION = 0.6, 0.3
    env.UnitClass = function() return "Monk", "MONK", 10 end
    env.UnitHasVehicleUI = function() return false end
    env.SPEC_MONK_BREWMASTER, env.SPEC_MONK_WINDWALKER = 1, 3
    env.C_SpecializationInfo.GetSpecialization = function() return 1 end
    env.UnitHealthMax = function() return 250000 end
end })
local M = mw.M
local Extras, Bars = M.ResourceExtrasPage, M.AdvancedPage.Bars
local function Settle()
    for _ = 1, 12 do
        if #mw.world.widgets.timers == 0 then break end
        mw:RunTimers(500)
    end
end
M.ColorsSetPainterCategory("resources")
Settle()
local function Control(suffix)
    for _, widget in ipairs(M.cache.opt_colors.searchWidgets) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.controlId:match(suffix .. "$") then return widget end
    end
    error("Colors page control missing: " .. suffix)
end
local function Rules() return M.EnsureDB().bars.resourceMarks end

M.EnsureDB().bars.resourceMarks = nil
for _ = 1, 3 do Extras.AddMark(Bars) end
local first, second, third = Rules()[1], Rules()[2], Rules()[3]
assert(#Rules() == 3 and first ~= second and second ~= third, "Add did not append three separate rules")
assert(Extras.MarkIndex(Bars) == 3 and Extras.MarkRule(Bars) == third, "Add did not select the new rule")

local select = Control("resource%.extras%.marks%.select")
select._msuf2OnValueChanged(2)
Settle()
assert(Extras.MarkIndex(Bars) == 2 and Extras.MarkRule(Bars) == second, "the Colors page dropdown did not select the rule")
Extras.SelectMark(99)
assert(Extras.MarkIndex(Bars) == 3, "a selection past the list was not clamped to the last rule")
Extras.SelectMark(2)
Extras.RemoveMark(Bars)
assert(#Rules() == 2 and Rules()[1] == first and Rules()[2] == third, "Remove did not drop the selected rule")
assert(Extras.MarkIndex(Bars) == 2 and Extras.MarkRule(Bars) == third, "Remove did not keep the selection on the next rule")
Extras.RemoveMark(Bars)
Extras.RemoveMark(Bars)
assert(#Rules() == 0 and Extras.MarkRule(Bars) == nil and Extras.MarkIndex(Bars) == 1, "an empty list did not clamp the selection to 1")
if flavor == "Mainline" then
    Extras.AddMark(Bars)
    local rule = Extras.MarkRule(Bars)
    rule.target, rule.mode = "CLASS", "ABSOLUTE"
    assert(Extras.SliderMax(rule) == 250000,
        "the value slider of a mark on Stagger ends at " .. tostring(Extras.SliderMax(rule)) .. ", not at the maximum health")

    -- The editor button checkpoints the whole profile, including the variant paths.
    local db, variants, fields = M.EnsureDB(), mw.core.ProfileVariants, mw.core.ProfileFields
    local groups = mw.core.ProfileSync.GetGroups()
    assert(next(groups) == nil, "expected an unlinked profile")
    local ui = assert(M.EditorPilot.Open("player"))
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    local part = assert(ui.partByKey["Resource marks"])
    local remove, add, markWidth
    for _, setting in ipairs(part.settings) do
        if setting.control == "menu2.classpower.advanced.resource.extras.marks.add" then add = setting end
        if setting.control == "menu2.classpower.advanced.resource.extras.marks.remove" then remove = setting end
        if setting.control == "menu2.classpower.advanced.resource.extras.marks.width" then markWidth = setting end
    end
    local function Values(rows)
        local values = {}
        for i, row in pairs(rows) do values[#values + 1] = i .. "=" .. row.value end
        table.sort(values)
        return table.concat(values, ",")
    end
    local function Patch(kind, slot)
        if not slot then return {} end
        if kind == "hide" then return { { path = { "bars", "resourceMarks", slot }, remove = true } } end
        return { { path = { "bars", "resourceMarks", slot, "value" }, value = 25, remove = false } }
    end
    local function ClickMark(setting, index, keepHistory)
        if index then Extras.SelectMark(index) end
        assert(ui:Reveal("player", part.key, assert(setting)))
        Settle()
        assert(not index or Extras.MarkIndex(Bars) == index, "selection changed on reveal")
        local button = assert(ui.unitEditorWidgets[setting.key])
        local schema = assert(button._msuf2ControlSchema)
        assert(button:IsVisible() and button:IsEnabled() and schema.scope == "resourceMarks" and schema.settingPath == "bars.resourceMarks")
        if not keepHistory then assert(M.ClearHistory()) end
        button:Click("LeftButton")
        Settle()
    end
    local failures = {}
    local function Delete(kind, index, active, before, after, slot)
        variants.Restore()
        db.bars.resourceMarks = {}
        for i = 1, 3 do
            Extras.AddMark(Bars)
            Rules()[i].value = i * 10
        end
        local original = kind == "hide" and 3 or 2
        db.profileVariants = { version = 1, entries = { { name = "Raid", enabled = active, patch = Patch(kind, original) } } }
        assert(variants.ResolveCurrent() == active and Values(Rules()) == before, "wrong initial overlay")
        ClickMark(remove, index)
        local label = kind .. " remove " .. index .. (active and " active" or " inactive")
        local function Check(step, base, live, expectedSlot)
            local snap = assert(variants.BaseSnapshot(db, true))
            local actual, visible = Values(snap.bars.resourceMarks), Values(Rules())
            local patch = snap.profileVariants.entries[1].patch
            local message = label .. " " .. step .. " base " .. actual .. " live " .. visible .. " slot " .. tostring(patch[1] and patch[1].path[3])
            print(message)
            if actual ~= base or visible ~= live or not fields.Equal(patch, Patch(kind, expectedSlot)) then
                failures[#failures + 1] = message .. " expected " .. base .. " / " .. live .. " slot " .. tostring(expectedSlot)
            end
        end
        local base = ({ "1=20,2=30", "1=10,2=30", "1=10,2=20" })[index]
        Check("click", base, after, slot)
        assert(M.GetHistoryState().undoCount == 1 and M.Undo(), label .. " missing single undo")
        Check("undo", "1=10,2=20,3=30", before, original)
        assert(M.Redo(), label .. " missing redo")
        Check("redo", base, after, slot)
    end
    Delete("value", 3, false, "1=10,2=20,3=30", "1=10,2=20", 2)
    Delete("value", 1, true, "1=10,2=25,3=30", "1=25,2=30", 1)
    Delete("value", 2, true, "1=10,2=25,3=30", "1=10,2=30", nil)
    Delete("hide", 1, true, "1=10,2=20", "1=20", 2)
    Delete("hide", 2, true, "1=10,2=20", "1=10", 2)
    Delete("value", 1, false, "1=10,2=20,3=30", "1=20,2=30", 1)
    local function Mark(value)
        local row = fields.CopySnapshot(M.ControlSchema.MarkDefaults)
        row.value = value
        return row
    end
    local function Field(slot, value, key)
        return { path = { "bars", "resourceMarks", slot, key }, value = value }
    end
    local function Schema(one, two, disabled)
        local entries = { { name = "One", patch = one, enabled = not disabled } }
        if two then entries[2] = { name = "Two", patch = two } end
        return assert(variants.Validate({ version = 1, entries = entries }))
    end
    local function Start(schema)
        variants.Restore(false)
        db.profileVariants = nil
        db.bars.resourceMarks = { Mark(10) }
        if schema then
            db.profileVariants = assert(variants.ValidateForProfile(db, schema))
            assert(variants.ResolveCurrent())
        end
    end
    local function RemoveAt(index, label, base, live, schema, visible, beforeAdd, incoming)
        local before, original = assert(variants.BaseSnapshot(db, true)), fields.CopySnapshot(Rules())
        local prior = #failures
        local function Check(step, expectedBase, expectedLive, expectedSchema, count)
            local snap = assert(variants.BaseSnapshot(db, true))
            local where = label .. " " .. step
            assert(variants.ValidateForProfile(db, snap.profileVariants))
            if not fields.Equal(snap.bars.resourceMarks, expectedBase) then failures[#failures + 1] = where .. " base" end
            if not fields.Equal(snap.profileVariants, expectedSchema) then failures[#failures + 1] = where .. " patches" end
            if not fields.Equal(Rules(), expectedLive) then failures[#failures + 1] = where .. " live" end
            if count then
                local shown = 0
                for _ in ipairs(Rules()) do shown = shown + 1 end
                if shown ~= count then failures[#failures + 1] = where .. " visible " .. shown .. " expected " .. count end
            end
        end
        ClickMark(remove, index, beforeAdd ~= nil)
        if incoming and not rawequal(Rules()[index], incoming) then failures[#failures + 1] = label .. " row identity" end
        Check("click", base, live, schema, visible)
        assert(M.GetHistoryState().undoCount == (beforeAdd and 2 or 1) and M.Undo(), label .. " undo")
        Check("undo", before.bars.resourceMarks, original, before.profileVariants)
        if beforeAdd then
            assert(M.Undo(), label .. " undo Add")
            Check("undo Add", base, beforeAdd.live, beforeAdd.schema, 1)
            assert(M.Redo(), label .. " redo Add")
            Check("redo Add", before.bars.resourceMarks, original, before.profileVariants)
        end
        assert(M.Redo(), label .. " redo")
        Check("redo", base, live, schema, visible)
        local _, err = variants.ResolveCurrent()
        assert(not err, err)
        Check("resolve", base, live, schema, visible)
        print((#failures == prior and "PASS" or "FAIL") .. " resource mark " .. label)
    end

    local function RemoveSecond(...) RemoveAt(2, ...) end
    local value, width = Field(2, 25, "value"), Field(2, 7, "width")
    Start(Schema({ value }, { width }))
    RemoveSecond("sibling width", { Mark(10) }, { Mark(10), { width = 7 } }, Schema({}, { width }), 2)
    Start(Schema({ width }, { value }))
    RemoveSecond("sibling value", { Mark(10) }, { Mark(10), { value = 25 } }, Schema({}, { value }), 2)
    Start(Schema({ width }, { value }, true))
    RemoveSecond("inactive sibling", { Mark(10) }, { Mark(10) }, Schema({ width }, {}, true), 1)

    local twenty, thirty = Field(2, Mark(20)), Field(3, Mark(30))
    local nextValue, nextWidth = Field(3, 30, "value"), Field(3, 7, "width")
    Start(Schema({ value, nextValue }, { width }))
    RemoveSecond("occupied sibling", { Mark(10) }, { Mark(10), { width = 7 }, { value = 30 } }, Schema({ nextValue }, { width }), 3)
    Start(Schema({ twenty, nextValue }, { nextWidth }))
    RemoveSecond("shared moving row", { Mark(10) }, { Mark(10), { value = 30, width = 7 } }, Schema({ Field(2, 30, "value") }, { width }), 2)

    local function Record(name, ...)
        assert(variants.BeginRecording(name))
        for _, amount in ipairs({ ... }) do
            Extras.AddMark(Bars)
            Extras.MarkRule(Bars).value = amount
        end
        assert(variants.SaveRecording())
    end
    local function Append(amount)
        local slot = #Rules() + 1
        ClickMark(add)
        assert(Rules()[slot] and Extras.MarkIndex(Bars) == slot)
        Rules()[slot].value = amount
    end
    local function EditedMark(label, append, resolveFirst)
        Start(Schema({ value }))
        Extras.SelectMark(2)
        assert(ui:Reveal("player", part.key, assert(markWidth)))
        Settle()
        local slider = assert(ui.unitEditorWidgets[markWidth.key])
        assert(slider:IsVisible() and slider:IsEnabled() and Extras.MarkIndex(Bars) == 2)
        MenuWorld.FireScript(slider, "OnValueChanged", 7)
        Settle()
        if append then Append(30) end
        if resolveFirst then assert(variants.ResolveCurrent()) end
        local tail = append and Mark(30) or nil
        assert(fields.Equal(Rules(), { Mark(10), { value = 25, width = 7 }, tail }))
        local before = assert(variants.BaseSnapshot(db, true))
        assert(fields.Equal(before.bars.resourceMarks, { Mark(10), { width = 7 }, tail }))
        local after = { Mark(10), tail }
        RemoveSecond(label, after, after, Schema({}), #after)
    end
    EditedMark("edited width without add", false, false)
    EditedMark("edited width before resolve", true, false)
    EditedMark("edited width after resolve", true, true)
    Start(Schema({ value }, { width }))
    Append(30)
    RemoveSecond("width from another variant", { Mark(10), [3] = Mark(30) },
        { Mark(10), { width = 7 }, Mark(30) }, Schema({}, { width }), 3)

    Start()
    assert(variants.Replace(db, Schema({})))
    Record("One", 20)
    Settle()
    assert(variants.ResolveCurrent() and Rules()[2].value == 20)
    Append(30)
    assert(Rules()[2].value == 20)
    RemoveSecond("appended base", { Mark(10), Mark(30) }, { Mark(10), Mark(30) }, Schema({}), 2)
    Start(Schema({ twenty }, { thirty }))
    RemoveSecond("second active owner", { Mark(10) }, { Mark(10), Mark(30) }, Schema({}, { Field(2, Mark(30)) }), 2)

    local dormant = Field(3, Mark(90))
    Start(Schema({ dormant }, { twenty, thirty }, true))
    RemoveSecond("inactive source", { Mark(10) }, { Mark(10), Mark(30) }, Schema({ dormant }, { Field(2, Mark(30)) }, true), 2)

    local function RecordPair(...)
        Start()
        assert(variants.Replace(db, Schema({}, {})))
        Record("One", 20, 30)
        Record("Two", ...)
        Settle()
        assert(variants.ResolveCurrent())
    end
    local function Activate(label, one, two, ...)
        local entries = db.profileVariants.entries
        entries[1].enabled, entries[2].enabled = one, two
        local _, err = variants.ResolveCurrent()
        assert(not err, err)
        local expected = { Mark(10) }
        for _, amount in ipairs({ ... }) do
            expected[#expected + 1] = type(amount) == "table" and amount or Mark(amount)
        end
        if not fields.Equal(Rules(), expected) then failures[#failures + 1] = label .. " activation" end
    end
    Start()
    assert(variants.Replace(db, Schema({}, {})))
    Record("One", 20)
    Record("Two", 40)
    Settle()
    Activate("before base append", true, false, 20)
    Append(30)
    assert(fields.Equal(Rules(), { Mark(10), Mark(20), Mark(30) }))
    local appended = Schema({}, { Field(2, Mark(40)) })
    appended.entries[2].enabled = false
    local dense = { Mark(10), Mark(30) }
    RemoveSecond("inactive alternate and appended base", dense, dense, appended, 2)
    Activate("alternate over appended base", false, true, 40)
    if not fields.Equal(variants.BaseSnapshot(db, true).bars.resourceMarks, dense) then
        failures[#failures + 1] = "alternate changed appended base"
    end
    Activate("appended base restored", true, false, 30)
    local restored = assert(variants.BaseSnapshot(db, true))
    if not fields.Equal(restored.bars.resourceMarks, dense) or not fields.Equal(restored.profileVariants, appended) then
        failures[#failures + 1] = "base or alternate patch changed on return"
    end
    Activate("alternate enabled again", false, true, 40)
    RemoveSecond("alternate over real base", dense, dense, Schema({}, {}, true), 2)

    Start()
    assert(variants.Replace(db, Schema({}, {})))
    Record("One", 20)
    Settle()
    Activate("before hidden append", true, true, 20)
    Append(30)
    assert(variants.BeginRecording("Two"))
    assert(not Rules()[2] and Rules()[3].value == 30)
    -- Recording lifts One. Fill the hole temporarily if the list ends at 1.
    if #Rules() == 1 then Extras.AddMark(Bars) end
    for slot = 3, 2, -1 do
        if Rules()[slot] then
            Extras.SelectMark(slot)
            assert(Extras.MarkIndex(Bars) == slot)
            Extras.RemoveMark(Bars)
        end
    end
    assert(variants.SaveRecording())
    Settle()
    Activate("recorded hide", true, true, 20)
    assert(fields.Equal(db.profileVariants, Schema({ twenty }, Patch("hide", 3))))
    RemoveSecond("hidden appended base", dense, { Mark(10) }, Schema({}, Patch("hide", 2)), 1)
    Activate("reveal shifted base", true, false, 30)
    Activate("hide shifted base again", true, true)

    -- Same base and visible values, once recorded and once added over a real mask.
    for _, masked in ipairs({ false, true }) do
        Start()
        if masked then
            Append(30)
            assert(variants.Replace(db, Schema(Patch("hide", 2))))
            assert(variants.ResolveCurrent() and not Rules()[2])
            Append(20)
            Append(40)
        else
            assert(variants.Replace(db, Schema({})))
            Record("One", 20)
            Settle()
            db.profileVariants.entries[1].enabled = false
            local _, err = variants.ResolveCurrent()
            assert(not err and fields.Equal(Rules(), { Mark(10) }))
            Append(30)
            Append(40)
            db.profileVariants.entries[1].enabled = true
            assert(variants.ResolveCurrent())
        end
        local base, before = { Mark(10), Mark(30), Mark(40) }, { Mark(10), Mark(20), Mark(40) }
        local saved = assert(variants.BaseSnapshot(db, true))
        assert(fields.Equal(saved.bars.resourceMarks, base) and fields.Equal(Rules(), before))
        -- Rebuild from the saved data without the old journal or patch objects.
        variants.Restore(false)
        db.bars.resourceMarks = saved.bars.resourceMarks
        db.profileVariants = assert(variants.ValidateForProfile(db, saved.profileVariants))
        assert(variants.ResolveCurrent() and fields.Equal(Rules(), before))
        assert(fields.Equal(db.profileVariants, Schema({ twenty })))
        RemoveSecond(masked and "edited replacement after reload" or "recorded cover after reload", base, base, Schema({}), 3)
    end

    -- An independent reset below a whole override must still apply.
    Start()
    Append(30)
    assert(variants.Replace(db, Schema(Patch("hide", 2), { twenty })))
    assert(variants.ResolveCurrent() and fields.Equal(Rules(), { Mark(10), Mark(20) }))
    RemoveSecond("underlying owner still masks base", dense, { Mark(10) }, Schema(Patch("hide", 2), {}), 1)
    Activate("underlying mask disabled", false, true, 30)

    -- Only undoing Add restores the old mask. Remove exposes the underlying base.
    for _, tail in ipairs({ false, true }) do
        local masked = tail and Schema({ Field(2, Mark(70)) }, Patch("hide", 2), true) or Schema(Patch("hide", 2))
        Start()
        Append(20)
        assert(variants.Replace(db, masked))
        assert(variants.ResolveCurrent() and not Rules()[2])
        local beforeAdd = not tail and { live = fields.CopySnapshot(Rules()), schema = masked } or nil
        ClickMark(add)
        assert(Extras.MarkIndex(Bars) == 2 and fields.Equal(Rules()[2], M.ControlSchema.MarkDefaults))
        local base = { Mark(10), Mark(20) }
        if tail then
            Append(30)
            base[3] = Mark(30)
        end
        local label = tail and "masked replacement before base" or "masked replacement"
        local cleared = tail and Schema({ Field(2, Mark(70)) }, {}, true) or Schema({})
        RemoveSecond(label, base, base, cleared, #base, beforeAdd)
        db.profileVariants.entries[tail and 2 or 1].enabled = false
        local _, err = variants.ResolveCurrent()
        assert(not err, err)
        if not fields.Equal(Rules(), base) then failures[#failures + 1] = label .. " disabled" end
        if tail then Activate(label .. " alternate", true, false, 70, 30) end
    end

    local reset = { path = { "bars", "resourceMarks", 2, "spellID" }, remove = true }
    -- The click snapshot must already have the same patch order as Resolve.
    Start(Schema({ width, nextValue }, { value }, true))
    Append(40)
    local mergedBase = { Mark(10), Mark(40) }
    RemoveSecond("inactive fields merge in path order", mergedBase, mergedBase,
        Schema({ Field(2, 30, "value"), width }, {}, true), 2)
    local merged = Mark(30)
    merged.width = 7
    Activate("merged fields applied", true, false, merged)
    Activate("merged fields lifted", false, true, 40)
    Start(Schema({ reset, nextWidth }, { value }))
    RemoveSecond("active reset merges in path order", { Mark(10) }, { Mark(10), { width = 7 } },
        Schema({ width, reset }, {}), 2)

    local atFirst = Field(1, 15, "value")
    Start(Schema({ atFirst }, { Field(1, 7, "width") }))
    Append(20)
    RemoveAt(1, "both overlays leave deleted base", { Mark(20) }, { Mark(20) }, Schema({}, {}), 1)
    Start(Schema({ atFirst }, { value }))
    RemoveAt(1, "second owner moves to first slot", {}, { { value = 25 } }, Schema({}, { Field(1, 25, "value") }), 1)

    Start(Schema({ reset }, { value }))
    RemoveSecond("remove-only child", { Mark(10) }, { Mark(10) }, Schema({ reset }, {}), 1)
    Start(Schema({ reset }, { value }))
    Append(30)
    RemoveSecond("remove-only child before base", dense, dense, Schema({ reset }, {}), 2)
    Activate("reset alone", true, false, 30)
    Activate("reset disabled", false, true, 30)
    local split = {}
    for key, amount in pairs(Mark(30)) do split[#split + 1] = Field(2, amount, key) end
    for _, enabled in ipairs({ true, false }) do
        local label = enabled and "active reset" or "inactive reset"
        Start(Schema({ reset }, { value, thirty }, not enabled))
        RemoveSecond(label .. " beside successor", { Mark(10) }, dense, Schema({ reset }, split, not enabled), 2)
        Activate(label .. " switched", not enabled, true, 30)
        Activate(label .. " restored", enabled, true, 30)
    end
    Start(Schema({ value, thirty }, { reset }))
    RemoveSecond("reset applied last", { Mark(10) }, dense, Schema(split, { reset }), 2)
    Activate("later reset off", true, false, 30)
    Activate("later reset on", true, true, 30)

    local resetValue = { path = { "bars", "resourceMarks", 2, "value" }, remove = true }
    Start(Schema({ resetValue }, { value, thirty }))
    RemoveSecond("shared reset before owner", { Mark(10) }, dense, Schema({ resetValue }, split), 2)
    Start(Schema({ value, thirty }, { resetValue }))
    RemoveSecond("shared reset after owner", { Mark(10) }, { Mark(10), [3] = Mark(30) },
        Schema({ thirty }, { resetValue }), 1)

    local spell = Mark(30)
    spell.spellID = 1234
    local spellRow = Field(3, spell)
    Start(Schema({ reset }, { value, spellRow }))
    RemoveSecond("reset conflicts with successor field", { Mark(10) }, { Mark(10), [3] = spell },
        Schema({ reset }, { spellRow }), 1)

    local function Three(one, two, three, enabled)
        local schema = Schema(one, two)
        schema.entries[3] = { name = "Three", patch = three, enabled = enabled }
        return assert(variants.Validate(schema))
    end
    Start(Schema({ value, width, nextValue }, { resetValue }))
    assert(fields.Equal(Rules(), { Mark(10), { width = 7 }, { value = 30 } }))
    RemoveSecond("later reset blocks moving value", { Mark(10) }, { Mark(10), [3] = { value = 30 } },
        Schema({ nextValue }, { resetValue }), 1)
    Start(Schema({ resetValue }, { value, width, nextValue }))
    RemoveSecond("earlier reset permits moving value", { Mark(10) }, { Mark(10), { value = 30 } },
        Schema({ resetValue }, { Field(2, 30, "value") }), 2)
    Start(Three({ value, width, nextValue }, { resetValue }, { Field(3, 35, "value") }))
    RemoveSecond("last moving writer wins", { Mark(10) }, { Mark(10), { value = 35 } },
        Three({ Field(2, 30, "value") }, { resetValue }, { Field(2, 35, "value") }), 2)
    Start(Schema({ value, width }, { resetValue }))
    Append(30)
    local afterReset = { Mark(10), [3] = Mark(30) }
    RemoveSecond("reset blocks appended base value", afterReset, afterReset, Schema({}, { resetValue }), 1)

    local resetWidth = { path = { "bars", "resourceMarks", 2, "width" }, remove = true }
    local player = Field(2, "PLAYER", "target")
    local first = { Mark(10) }
    local widthOnly = { Mark(10), { width = 7 } }
    Start(Three({ width }, { value, resetWidth }, { player }, false))
    assert(fields.Equal(Rules(), { Mark(10), { value = 25 } }))
    RemoveSecond("creator reset by surviving writer", first, widthOnly, Three({ width }, {}, { player }, false), 2)
    db.profileVariants.entries[3].enabled = true
    Activate("preserved dormant sibling", true, true, { width = 7, target = "PLAYER" })

    Start(Schema({ value, resetWidth }, { width }))
    RemoveSecond("reset before creator path", first, widthOnly, Schema({}, { width }), 2)
    Start(Three({ resetWidth }, { value }, { width }))
    RemoveSecond("reset then sibling then write", first, widthOnly, Three({ resetWidth }, {}, { width }), 2)
    local wider = Field(2, 9, "width")
    Start(Three({ width }, { value }, { wider }))
    RemoveSecond("first surviving writer", first, { Mark(10), { width = 9 } }, Three({ width }, {}, { wider }), 2)

    local resetMark = { path = { "bars", "resourceMarks", 2, "mark" }, remove = true }
    Start(Three({ resetMark }, { Field(2, false, "mark") }, { player }))
    RemoveSecond("false written after reset", first, { Mark(10), { target = "PLAYER" } },
        Three({ resetMark }, {}, { player }), 2)
    Start(Three({ width }, { resetWidth }, { player }, false))
    assert(fields.Equal(Rules(), { Mark(10), {} }))
    RemoveSecond("all children reset", first, first, Three({}, { resetWidth }, { player }, false), 1)

    -- Neither a missing row observed by a reset nor a missing color inside a
    -- physical row makes the variant the creator of the row added through Add.
    Start(Schema({ resetWidth }, {}))
    Append(20)
    RemoveSecond("base added after reset", first, first, Schema({}, {}), 1)
    Start()
    Append(20)
    Rules()[2].color = nil
    local red = { path = { "bars", "resourceMarks", 2, "color", 1 }, value = 0.5 }
    assert(variants.Replace(db, Schema({ red })))
    assert(variants.ResolveCurrent() and Rules()[2].color[1] == 0.5)
    RemoveSecond("new nested parent on base", first, first, Schema({}), 1)

    Start(Schema({ width }, { value }, true))
    Append(30)
    Append(50)
    local ordered = { Mark(10), Mark(30), Mark(50) }
    RemoveSecond("inactive child and appended rows", ordered, ordered, Schema({ width }, {}, true), 3)
    local wide = Mark(30)
    wide.width = 7
    Activate("child over appended row", true, false, wide, 50)
    Activate("appended order restored", false, true, 30, 50)

    Start(Schema({ width }, { value, nextValue }, true))
    RemoveSecond("compatible dormant sibling", { Mark(10) }, { Mark(10), { value = 30 } },
        Schema({ width }, { Field(2, 30, "value") }, true), 2)
    Activate("siblings combined", true, true, { width = 7, value = 30 })
    Activate("sibling restored", false, true, { value = 30 })

    Start(Schema({ value }, { width, nextValue }, true))
    RemoveSecond("same field across variants", { Mark(10) }, { Mark(10), { value = 30 } },
        Schema({ value }, { Field(2, 30, "value") }, true), 2)
    Activate("first field alone", true, false, { value = 25 })
    Activate("second field restored", false, true, { value = 30 })

    Start()
    assert(variants.Replace(db, Schema({})))
    Record("One", 20)
    Settle()
    assert(variants.ResolveCurrent())
    Append(30)
    db.profileVariants.entries[1].enabled = false
    local _, disabledError = variants.ResolveCurrent()
    assert(not disabledError and fields.Equal(Rules(), { Mark(10), [3] = Mark(30) }))
    local sparse = { [2] = Mark(30) }
    RemoveAt(1, "inactive gap before appended base", sparse, sparse, Schema({ Field(1, Mark(20)) }, nil, true), 0)
    variants.Restore()
    if not fields.Equal(Rules(), sparse) then failures[#failures + 1] = "inactive gap restore" end
    db.profileVariants.entries[1].enabled = true
    assert(variants.ResolveCurrent())
    if not fields.Equal(Rules(), { Mark(20), Mark(30) }) then failures[#failures + 1] = "inactive gap reactivation" end

    local function Reserved(patch, field)
        local schema = Schema(patch, { field })
        schema.entries[2].enabled = false
        return schema
    end
    local function ReservedWidth(patch) return Reserved(patch, width) end
    local oldValue, newValue = Field(2, 20, "value"), Field(2, 30, "value")
    local compact = Field(3, { value = 30 })
    local after = { Mark(10), { value = 30 } }
    Start(Schema({ width, dormant }, { oldValue, compact }, true))
    RemoveSecond("inactive alternate at both slots", first, after, Schema({ width, dormant }, { newValue }, true), 2)
    Activate("inactive width and whole row alone", true, false, { width = 7 }, 90)
    Activate("split successor alone", false, true, { value = 30 })
    Start(Schema({ width, dormant }, { oldValue, width, thirty }, true))
    RemoveSecond("full successor above inactive rows", first, dense, Schema({ width, dormant }, split, true), 2)

    local fourth = Field(4, Mark(80))
    Start(Schema({ width, dormant, fourth }, { oldValue, compact }, true))
    Append(50)
    RemoveSecond("split then close gap under inactive rows", { Mark(10), [3] = Mark(50) },
        { Mark(10), { value = 30 }, Mark(50) }, Schema({ width, dormant, fourth }, { newValue }, true), 3)
    Activate("inactive rows after split", true, false, { width = 7 }, 90, 80)

    Start(Three({ dormant }, { oldValue, compact }, { width }, false))
    RemoveSecond("active coauthor keeps successor together", first, { Mark(10), [3] = { value = 30 } },
        Three({ dormant }, { compact }, { width }, false), 1)

    Start(ReservedWidth({ oldValue, compact }))
    RemoveSecond("whole successor over dormant child", first, after, ReservedWidth({ newValue }), 2)
    if variants.Source(newValue.path) ~= "One" then failures[#failures + 1] = "whole successor owner" end
    variants.Restore()
    assert(fields.Equal(Rules(), first))
    Activate("successor restored", true, false, { value = 30 })
    Activate("dormant width joins successor", true, true, { value = 30, width = 7 })
    Activate("width alone", false, true, { width = 7 })
    Start(Schema({ oldValue, compact }))
    RemoveSecond("whole successor without reservation", first, after, Schema({ Field(2, { value = 30 }) }), 2)

    Start(ReservedWidth({ oldValue, player, Field(3, { value = 30, target = "PLAYER" }), Field(4, Mark(40)) }))
    RemoveSecond("reuse multiple fields and shift tail", first, { Mark(10), { value = 30, target = "PLAYER" }, Mark(40) },
        ReservedWidth({ newValue, player, Field(3, Mark(40)) }), 3)

    Start(ReservedWidth({ oldValue, player, compact, Field(4, Mark(40)) }))
    RemoveSecond("successor drops target", first, { Mark(10), { value = 30 }, Mark(40) },
        ReservedWidth({ newValue, Field(3, Mark(40)) }), 3)
    Activate("width joins shorter successor", true, true, { value = 30, width = 7 }, 40)
    Activate("shorter successor alone", true, false, { value = 30 }, 40)

    Start(ReservedWidth({ oldValue, Field(3, { value = 30, target = "PLAYER", mark = false }) }))
    RemoveSecond("successor adds fields", first, { Mark(10), { value = 30, target = "PLAYER", mark = false } },
        ReservedWidth({ newValue, player, Field(2, false, "mark") }), 2)
    Start(ReservedWidth({ player, compact }))
    RemoveSecond("disjoint successor fields", first, after, ReservedWidth({ newValue }), 2)
    Start(ReservedWidth({ oldValue, red, compact }))
    RemoveSecond("drop empty color branch", first, after, ReservedWidth({ newValue }), 2)

    local green = { path = { "bars", "resourceMarks", 2, "color", 2 }, value = 0.75 }
    local colored = { value = 30, color = { [2] = 0.75 } }
    Start(Reserved({ oldValue, Field(3, colored) }, red))
    RemoveSecond("sibling of reserved color", first, { Mark(10), colored }, Reserved({ newValue, green }, red), 2)
    Activate("reserved color restored", true, true, { value = 30, color = { 0.5, 0.75 } })
    Activate("reserved color disabled", true, false, colored)

    local conflict = { value = 30, color = { 1, 0.75, 1 } }
    Start(Reserved({ oldValue, Field(3, conflict) }, red))
    RemoveSecond("reserved color blocks entire successor", first, { Mark(10), [3] = conflict },
        Reserved({ Field(3, conflict) }, red), 1)
    Start(ReservedWidth({ oldValue, width, Field(3, { value = 30, width = 3 }) }))
    RemoveSecond("already shared width", first, { Mark(10), { value = 30, width = 3 } },
        ReservedWidth({ newValue, Field(2, 3, "width") }), 2)
    Activate("alternate width preserved", true, true, { value = 30, width = 7 })

    Start(Schema({ width }, { value, thirty }, true))
    local gap = { Mark(10), [3] = Mark(30) }
    RemoveSecond("reserved child", { Mark(10) }, gap, Schema({ width }, { thirty }, true), 1)
    Activate("child before whole row", true, true, { width = 7 }, 30)

    -- An inactive recording keeps its consecutive rows while the base moves underneath.
    RecordPair(40)
    Activate("only shorter recording", false, true, 40)
    Append(50)
    local fifty = { Mark(10), Mark(50) }
    RemoveSecond("base under longer inactive recording", fifty, fifty, Schema({ twenty, thirty }, {}, true), 2, nil, Rules()[3])
    Activate("longer recording intact", true, false, 20, 30)
    Activate("appended base restored after longer recording", false, true, 50)

    Start(Schema({ dormant }, { twenty }, true))
    Append(50)
    RemoveSecond("single inactive override follows base", fifty, fifty, Schema({ Field(2, Mark(90)) }, {}, true), 2)
    Activate("moved inactive override", true, false, 90)

    RecordPair(40)
    Activate("shorter recording before two appends", false, true, 40)
    Append(50)
    Append(60)
    local appendedPair = { Mark(10), Mark(50), Mark(60) }
    RemoveSecond("base pair under inactive recording", appendedPair, appendedPair, Schema({ twenty, thirty }, {}, true), 3)
    Activate("longer recording covers shifted base", true, false, 20, 30)
    Activate("both base rows restored", false, true, 50, 60)

    Start(Schema({ twenty, thirty, fourth }, { twenty }, true))
    Append(50)
    Append(60)
    RemoveSecond("three consecutive inactive rows", appendedPair, appendedPair, Schema({ twenty, thirty, fourth }, {}, true), 3)
    Activate("long inactive sequence retained", true, false, 20, 30, 80)

    Start(Schema({ width, dormant }, { value }, true))
    Append(50)
    RemoveSecond("inactive child followed by own row", fifty, fifty, Schema({ width, dormant }, {}, true), 2)
    local wideFifty = Mark(50)
    wideFifty.width = 7
    Activate("child applies over shifted base", true, false, wideFifty, 90)

    local fourthValue = Field(4, 80, "value")
    Start(Schema({ twenty, thirty, fourthValue }, { twenty }, true))
    Append(50)
    Append(60)
    local stopped = { Mark(10), Mark(50), [4] = Mark(60) }
    RemoveSecond("moving child stops at inactive row", stopped, stopped, Schema({ twenty, thirty, fourthValue }, {}, true), 2)
    Activate("held rows and trailing child", true, false, 20, 30, 80)

    Start(Schema({ twenty, fourth }, { twenty }, true))
    Append(50)
    Append(60)
    RemoveSecond("interrupted inactive recording", appendedPair, appendedPair,
        Schema({ twenty, Field(3, Mark(80)) }, {}, true), 3)
    Activate("row after break follows base", true, false, 20, 80)

    local mask = Patch("hide", 3)[1]
    Start(Schema({ twenty, mask }, { twenty }, true))
    Append(50)
    local blocked = { Mark(10), [3] = Mark(50) }
    RemoveSecond("inactive mask follows base", blocked, blocked, Schema({ twenty, mask }, {}, true), 1)

    Start(Schema({ width, nextWidth }, { value }, true))
    Append(30)
    RemoveSecond("duplicate in one variant", gap, gap, Schema({ width, nextWidth }, {}, true), 1)

    local nested = { path = { "bars", "resourceMarks", 2, "width", 1 }, value = 7 }
    Start(Schema({ nested }, { value }, true))
    Append(30)
    RemoveSecond("scalar base parent", gap, gap, Schema({ nested }, {}, true), 1)

    RecordPair(40)
    assert(Rules()[2].value == 40 and Rules()[3].value == 30)
    RemoveSecond("recorded shadow", { Mark(10) }, { Mark(10), Mark(20), Mark(30) }, Schema({ twenty, thirty }, {}), 3)

    Start(Schema({ twenty, thirty }))
    RemoveSecond("no alternate", { Mark(10) }, { Mark(10), Mark(30) }, Schema({ Field(2, Mark(30)) }), 2)
    RecordPair(40)
    Activate("first alone before", true, false, 20, 30)
    local alternate = Schema({ Field(2, Mark(30)) }, { Field(2, Mark(40)) })
    alternate.entries[2].enabled = false
    RemoveSecond("inactive alternate", { Mark(10) }, { Mark(10), Mark(30) }, alternate, 2)
    Activate("inactive alternate alone", false, true, 40)
    Activate("first alone after", true, false, 30)

    local high = Field(3, Mark(99))
    local moved30, moved99 = Field(2, Mark(30)), Field(2, Mark(99))
    Start(Schema({ twenty, thirty }, { high }))
    RemoveSecond("overlap only at successor", first, { Mark(10), Mark(99) }, Schema({ moved30 }, { moved99 }), 2)
    if variants.Source(value.path) ~= "Two" then failures[#failures + 1] = "wrong covering owner" end
    Activate("cover alone", false, true, 99)
    Activate("covered alone", true, false, 30)
    Activate("neither successor", false, false)
    Activate("both successors", true, true, 99)
    local cover = Field(2, Mark(88))
    Start(Schema({ thirty }, { cover, high }))
    RemoveSecond("successor order reversed", first, { Mark(10), Mark(99) }, Schema({ moved30 }, { moved99 }), 2)
    Activate("earlier successor alone", true, false, 30)
    Activate("later successor alone", false, true, 99)

    Start(Three({ twenty }, { cover, high, Field(4, Mark(77)) }, { Field(4, Mark(55)) }))
    RemoveSecond("overlap ends before next shared row", first, { Mark(10), Mark(99), Mark(55) },
        Three({ twenty }, { moved99, Field(3, Mark(77)) }, { Field(3, Mark(55)) }), 3)
    db.profileVariants.entries[3].enabled = false
    Activate("uncover shifted third row", true, true, 99, 77)

    RecordPair(88, 99)
    assert(Rules()[2].value == 88 and Rules()[3].value == 99)
    RemoveSecond("two recorded tails", { Mark(10) }, { Mark(10), Mark(99), Mark(30) },
        Schema({ twenty, thirty }, { Field(2, Mark(99)) }), 3)
    Activate("second alone", false, true, 99)
    Activate("first preserved", true, false, 20, 30)
    Activate("both again", true, true, 99, 30)
    RemoveSecond("last covering row", { Mark(10) }, { Mark(10), Mark(20), Mark(30) }, Schema({ twenty, thirty }, {}), 3)
    Activate("second emptied", false, true)
    Activate("first uncovered", true, false, 20, 30)

    Start(Schema({ twenty, thirty }, { Field(2, Mark(70)), Field(3, Mark(80)), Field(4, Mark(90)) }))
    RemoveSecond("longer covering sequence", { Mark(10) }, { Mark(10), Mark(80), Mark(90) },
        Schema({ twenty, thirty }, { Field(2, Mark(80)), Field(3, Mark(90)) }), 3)
    Activate("longer second alone", false, true, 80, 90)
    Activate("shorter first alone", true, false, 20, 30)

    local function Separate(first, second)
        local schema = Schema(first, second)
        schema.entries[3] = { name = "Dormant", enabled = false, patch = { Field(2, Mark(40)) } }
        return assert(variants.Validate(schema))
    end
    Start(Separate({ twenty }, { thirty }))
    RemoveSecond("separate tail and inactive alternate", { Mark(10) }, { Mark(10), Mark(30) },
        Separate({}, { Field(2, Mark(30)) }), 2)

    local target = Field(3, "PLAYER", "target")
    Start(Schema({ twenty }, { Field(2, Mark(40)), nextValue, target }, true))
    RemoveSecond("reserved parent", { Mark(10) }, { Mark(10), [3] = { value = 30, target = "PLAYER" } },
        Schema({ twenty }, { nextValue, target }, true))
    db.profileVariants.entries[1].enabled = true
    assert(variants.ResolveCurrent())
    assert(fields.Equal(Rules(), { Mark(10), Mark(20), { value = 30, target = "PLAYER" } }), "lost reserved row on activation")

    Start()
    Append(20)
    db.profileVariants = Schema({ value }, nil, true)
    RemoveAt(1, "unresolved inactive variant", { Mark(20) }, { Mark(20) }, Schema({ Field(1, 25, "value") }, nil, true), 1)

    local function Rejected(label, schema, shifted)
        Start()
        Append(20)
        db.profileVariants = schema
        local original = fields.CopySnapshot(schema)
        local applied, reason = variants.ResolveCurrent()
        assert(not applied and reason, label .. " should fail to resolve")
        ClickMark(remove, 1)
        assert(fields.Equal(Rules(), { Mark(20) }), label .. " base after click")
        assert(fields.Equal(db.profileVariants, shifted or original), label .. " paths after click")
        assert(M.GetHistoryState().undoCount == 1 and M.Undo(), label .. " single undo")
        assert(fields.Equal(Rules(), { Mark(10), Mark(20) }), label .. " base after undo")
        assert(fields.Equal(db.profileVariants, original), label .. " paths after undo")
    end
    local unknown = Schema({ value })
    unknown.version = 99
    Rejected("unknown version", unknown)
    Rejected("incompatible value type", Schema({ Field(2, "x", "value") }), Schema({ Field(1, "x", "value") }))
    Rejected("missing path", { version = 1, entries = { { name = "Broken", patch = { { value = 25 } } } } })
    assert(#failures == 0, table.concat(failures, "\n"))
end
assert(#mw.world.reported == 0, table.concat(mw.world.reported, "\n"))
print("resource_marks_colors_selection_smoke: passed " .. flavor)
