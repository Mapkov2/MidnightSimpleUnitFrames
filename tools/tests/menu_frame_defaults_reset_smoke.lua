-- "Reset" of an All frames part is carried out also when the value is released by it.
--   lua5.1 tools/tests/menu_frame_defaults_reset_smoke.lua <repoRoot> <flavor>
-- Every pushed row whose value in a new profile is its initial one is changed, then the part is reset through its button and the
-- confirmation: the reset is not refused, each frame holds its former value again and the button has nothing left to do.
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
    for _, part in ipairs(ui.parts) do
        local fields = {}
        for _, setting in ipairs(part.settings) do
            if setting.frameDefault then
                local value = Own.Value(setting)
                fresh[setting] = value
                if value == setting.initial then fields[#fields + 1] = setting end
            end
        end
        if #fields > 0 then parts[#parts + 1] = { part = part, fields = fields } end
    end
    assert(#parts > 3, "All frames offers no pushed parts")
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
    local differs = false
    for _, field in ipairs(changed) do differs = differs or Own.Value(field) ~= fresh[field] end
    if differs then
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
print(("PASS %s: Reset of %d All frames parts (%d changed rows) is carried out"):format(flavor, #parts, edited))
