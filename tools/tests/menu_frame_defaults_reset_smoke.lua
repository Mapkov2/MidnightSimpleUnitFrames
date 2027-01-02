-- "Reset" of an All frames part brings back what a new profile shows.
--   lua5.1 tools/tests/menu_frame_defaults_reset_smoke.lua <repoRoot> <flavor>
-- Every pushed slider, switch and choice of a part is changed, then the part is reset through its button and the confirmation:
-- each frame must hold the values of the untouched factory profile again, and the button must have nothing left to do. The same for the
-- whole page in a session of its own. The expected values are what the rows showed before any edit: each reset finds its target after
-- the edits only, as in the game.
-- Then rows that show another row's changed value leave it, meet a group's value and return: the page reset reaches that group too.
-- Last, the inherited value changes before or after a row's own edit: the row takes each value it is set to, through Undo, Redo and
-- the page reset, and follows its source again after that.
local root, flavor = (arg[1] or "."):gsub("/$", ""), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
-- The real factory profile string decodes only with the client's C_EncodingUtil.
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local mw, M, Own, ui, prompt, following, parts, fresh
local function NewSession()
    mw = MenuWorld.Open(root, flavor, { locale = "enUS", beforeCore = function(world)
        local env = world.env
        MenuWorld.InstallNativeUnitInputs(world)
        env.C_EncodingUtil = codec.New()
        env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel },
            { __index = env.Enum })
    end })
    M = mw.M
    Own, prompt, following, parts, fresh = M.FrameDefaultsOwn, nil, {}, {}, {}
    M.ShowPrompt = function(_, spec) prompt = spec end
    ui = Rows.Open(mw, "all frames")
    local found = {}
    for _, part in ipairs(ui.parts) do
        local fields = {}
        for _, setting in ipairs(part.settings) do
            if setting.frameDefault then
                fields[#fields + 1] = setting
                local value = Own.Value(setting)
                fresh[setting] = value
                found[value == false and "off" or value == 0 and "zero" or value == setting.initial and "initial" or "other"] = true
            end
        end
        if #fields > 0 then parts[#parts + 1] = { part = part, fields = fields } end
    end
    assert(#parts > 3, "All frames offers no pushed parts")
    assert(found.off and found.zero and found.initial and found.other, "a new profile lacks an off, zero, initial or other value")
end

-- The slots that follow All frames. A switch has only two values, so an edit always meets the frames that own the other one.
local function Slots(field)
    local out, known = {}, following[field]
    if not known then following[field] = {} end
    M.FrameDefaults.Slots(field, function(_, path, value)
        if not known and not Own.Owns(field, path) then following[field][path] = true end
        if following[field][path] then out[#out + 1] = path .. "=" .. tostring(value) end
    end)
    table.sort(out)
    return table.concat(out, "\n")
end
local function Settle(ui)
    mw:RunTimers()
    ui:RefreshSelection()
    mw:RunTimers()
end
-- A value no frame holds: a frame joins All frames when an edit meets its own value.
local function Other(field, value)
    local held = {}
    M.FrameDefaults.Slots(field, function(_, _, slot) if slot ~= nil then held[slot] = true end end)
    if field.kind == "toggle" then return not value end
    if field.kind == "slider" then
        local low, high = field.args[2], field.args[3]
        if type(low) ~= "number" or type(high) ~= "number" or type(value) ~= "number" then return end
        for step = 1, high - low do
            for _, other in ipairs({ value + step, value - step }) do
                if other >= low and other <= high and not held[other] then return other end
            end
        end
        return
    end
    if field.kind == "dropdown" and type(field.args[2]) == "table" then
        for _, option in ipairs(field.args[2]) do
            if not held[option.value] and option.value ~= "CUSTOMTEXT" then return option.value end
        end
    end
end

NewSession()
local edited = 0
for _, entry in ipairs(parts) do
    local part, before, changed = entry.part, {}, {}
    local _, _, shownUI = Rows.Show(mw, "all frames", entry.fields[1].savedKey)
    ui = shownUI
    for _, field in ipairs(entry.fields) do before[field] = Slots(field) end
    for _, field in ipairs(entry.fields) do
        local access = M.EditorSpecs.RowAccess(field, "all frames")
        local value = access and access.enabled() and Other(field, Own.Value(field))
        if value ~= nil and value ~= false or value == false and field.kind == "toggle" then
            access.write(value)
            mw:RunTimers()
            if Own.Value(field) == value then changed[#changed + 1] = field end
        end
    end
    -- A switch turned off greys its rows, and a greyed row cannot be reset: switches go back first.
    for _, field in ipairs(changed) do
        if field.kind == "toggle" and Own.Value(field) == false then
            M.EditorSpecs.RowAccess(field, "all frames").write(true)
            mw:RunTimers()
        end
    end
    Settle(ui)
    if #changed > 0 then
        edited = edited + #changed
        prompt = nil
        assert(ui.resetPart:IsShown(), part.key .. ": no Reset button after an edit")
        ui.resetPart:Click()
        assert(prompt, part.key .. ": Reset asks nothing")
        assert(prompt.onAccept() ~= false, part.key .. ": the confirmed reset was refused")
        Settle(ui)
        for _, field in ipairs(changed) do
            assert(Own.Value(field) == fresh[field], ("%s / %s shows %s after Reset, a new profile %s"):format(
                part.key, field.id, tostring(Own.Value(field)), tostring(fresh[field])))
            local after = Slots(field)
            assert(after == before[field], ("%s / %s: Reset left other values on the frames\n%s\n-- was\n%s"):format(
                part.key, field.id, after, before[field]))
        end
        assert(M.UnitEditorReset.Count(ui, part) == 0, part.key .. ": Reset still offers a change")
    end
end
assert(edited > 60, "only " .. edited .. " rows were edited")

-- The whole page, with a word typed as Custom Text in every text slot.
NewSession()
local before, words = {}, 0
for _, entry in ipairs(parts) do
    for _, field in ipairs(entry.fields) do before[field] = Slots(field) end
end
for _, entry in ipairs(parts) do
    for _, field in ipairs(entry.fields) do
        local value = Other(field, fresh[field])
        if field.word then
            words = words + 1
            field.writeLabel("typed")
            assert(Own.Value(field) == "CUSTOMTEXT" and Own.Value(field.word) == "typed", field.id .. ": the typed word is not kept")
        elseif value ~= nil then M.FrameDefaults.Project(field, value) end
    end
end
assert(words == 6, "the page has " .. words .. " text slots")
mw:RunTimers()
M.FrameDefaults.Reset(M.EnsureDB())
mw:RunTimers()
for _, entry in ipairs(parts) do
    for _, field in ipairs(entry.fields) do
        assert(Own.Value(field) == fresh[field], ("%s / %s shows %s after the page reset, a new profile %s"):format(
            entry.part.key, field.id, tostring(Own.Value(field)), tostring(fresh[field])))
        assert(Slots(field) == before[field], entry.part.key .. " / " .. field.id .. ": the page reset left other values on the frames")
        assert(not field.word or Own.Value(field.word) == "", field.id .. ": the page reset keeps the typed word")
    end
end

-- Ghost Text shows the layer of Dead / Offline until it has one of its own, and so do the other heirs of a row.
NewSession()
local function Saved(field)
    local saved = M.EnsureDB().general.frameDefaults
    return saved and saved[field.id]
end
local function Write(field, value)
    M.EditorSpecs.RowAccess(field, "all frames").write(value)
    mw:RunTimers()
    assert(Own.Value(field) == value, field.id .. ": All frames did not take " .. tostring(value))
end
local function PutSlot(path, value)
    local owner, key = path:match("^([^.]+)%.(.+)$")
    M.EnsureDB()[owner][key] = value
    M._msuf2MenuDataRevision = (M._msuf2MenuDataRevision or 0) + 1
end
local function ResetPage()
    prompt = nil
    M.ShowPageResetConfirm("frame_defaults")
    assert(prompt, "the page reset asks nothing")
    prompt.onAccept()
    mw:RunTimers()
end
-- Party gets a value of its own, the second free one: the changed source takes the first. It no longer votes for the All frames
-- value then. Where the few Classic frames vote for another one without it, Party stays as it was. Returns that value and the old one.
local function PartyApart(source, heir, party)
    assert(Own.Value(source) == fresh[source] and Own.Value(heir) == fresh[heir], heir.id .. ": does not start as in a new profile")
    local before = M.UnitEditorReset.Read(M.EnsureDB(), party)
    PutSlot(party, Other(heir, fresh[heir]))
    local own = Other(heir, fresh[heir])
    PutSlot(party, own)
    if Own.Value(heir) == fresh[heir] then return own, before end
    PutSlot(party, before)
end
local returned, kept, last = 0, 0, nil
local function Return(source, heir)
    local key, db = heir.alias or heir.id, M.EnsureDB()
    local party = "gf_party." .. key
    local own, before = PartyApart(source, heir, party)
    local slots = Slots(heir)
    Write(source, Other(source, Own.Value(source)))
    local shown, group = Own.Value(heir), db.gf_raid[key]
    local returns = shown ~= fresh[heir] and shown ~= group and shown ~= own
    if returns then
        local away = Other(heir, shown)
        Write(heir, away)
        Write(heir, shown)
        assert(Saved(heir) == nil and db.gf_raid[key] == group, heir.id .. ": a return that no frame joined is not released")
        Write(heir, away)
        Write(heir, group)
        Write(heir, shown)
        assert(db.gf_raid[key] == shown, heir.id .. ": the joined group does not follow All frames")
        returned, kept, last = returned + 1, kept + (own and 1 or 0), heir
    end
    ResetPage()
    assert(Slots(heir) == slots, ("%s: the page reset left a joined frame behind\n%s\n-- was\n%s"):format(heir.id, Slots(heir), slots))
    assert(Own.Value(heir) == fresh[heir] and (not returns or db.gf_raid[key] == fresh[heir]), heir.id .. ": the joined group is not reset")
    if own then
        assert(db.gf_party[key] == own, heir.id .. ": the page reset took Party's own value")
        PutSlot(party, before)
    end
end
local function EachHeir(visit)
    for _, entry in ipairs(parts) do
        for _, source in ipairs(entry.fields) do
            for _, heir in ipairs(source.kind == "slider" and source.heirs or {}) do
                if fresh[heir] ~= nil and not heir.unitOnly and Saved(heir) == nil then visit(source, heir) end
            end
        end
    end
end
EachHeir(Return)
assert(returned > 3 and kept > 0, ("only %d rows returned to an inherited value, %d beside an own one"):format(returned, kept))

-- Frames that all hold the value themselves keep it: the return is released and the page reset has nothing to take back.
local held, paths = Other(last, fresh[last]), {}
M.EnsureDB().general.frameDefaults = nil
M.FrameDefaults.Slots(last, function(_, path) paths[#paths + 1] = path end)
for _, path in ipairs(paths) do PutSlot(path, held) end
PutSlot("gf_raid." .. (last.alias or last.id), fresh[last])
Write(last, fresh[last])
Write(last, held)
assert(Saved(last) == nil, last.id .. ": the frames' own value is not released")
ResetPage()
M.FrameDefaults.Slots(last, function(_, path, value)
    assert(value == held, path .. ": the page reset took a value the frame held itself")
end)

-- The source changes between two edits of its heir.
NewSession()
local moved = 0
local function Follows(heir, value)
    M.FrameDefaults.Slots(heir, function(_, path, slot)
        assert(slot == value or not following[heir][path], ("%s: %s shows %s, not %s, with a changed source"):format(heir.id, path,
            tostring(slot), tostring(value)))
    end)
end
local function Move(source, heir)
    local party = "gf_party." .. (heir.alias or heir.id)
    local own, before = PartyApart(source, heir, party)
    local slots, old, new = Slots(heir), fresh[heir], Other(source, fresh[source])
    Write(source, new)
    local inherited, follows = Own.Value(heir), Slots(heir)
    Write(source, fresh[source])
    if inherited ~= old and inherited ~= own then
        local away = Other(heir, inherited)
        -- Edit, source, back to the value the row showed first.
        Write(heir, away)
        Write(source, new)
        Write(heir, old)
        assert(Saved(heir) == old, heir.id .. ": released to a value it no longer inherits")
        Follows(heir, old)
        assert(M.Undo() and Own.Value(heir) == away, heir.id .. ": Undo does not bring the edit back")
        assert(M.Redo() and Own.Value(heir) == old, heir.id .. ": Redo does not repeat the return")
        ResetPage()
        assert(Slots(heir) == slots, heir.id .. ": the page reset left other values on the frames")
        -- Source, edit, source back, the value the row showed first, the value it shows unsaved.
        Write(source, new)
        Write(heir, away)
        Write(source, fresh[source])
        Write(heir, inherited)
        assert(Saved(heir) == inherited, heir.id .. ": released to a value it no longer inherits")
        Write(heir, old)
        assert(Saved(heir) == nil, heir.id .. ": not released to the value it inherits")
        -- A page reset with both edited leaves a row that follows its source, as in a new profile.
        Write(heir, away)
        Write(source, new)
        ResetPage()
        assert(Slots(heir) == slots and Own.Value(heir) == old, heir.id .. ": the page reset left another value")
        assert(Saved(heir) == nil, heir.id .. ": still saved after the page reset")
        Write(source, new)
        assert(Slots(heir) == follows, heir.id .. ": does not follow its source after the page reset")
        moved = moved + 1
    end
    ResetPage()
    if own then
        assert(M.UnitEditorReset.Read(M.EnsureDB(), party) == own, heir.id .. ": All frames took Party's own value")
        PutSlot(party, before)
    end
end
EachHeir(Move)
assert(moved > 3, "only " .. moved .. " rows had a changed source")
print(("PASS %s: Reset of %d All frames parts (%d changed rows) brings back the new profile, %d rows also after a return to an inherited value (%d with Party apart), %d with a changed source"):format(
    flavor, #parts, edited, returned, kept, moved))
