-- Reset only scalar inspector fields through one audited setter call each: to the factory value, or to an absent key. The unit and the
-- group editor share it. A group part brings its own resetCandidates, resetAccess and resetScope (the unit editor's is the open scope);
-- its rows carry no baked factory value, so the group's count passes the factory profile in. The adapter says who may edit (ResetCanEdit).
local _, MSUF = ...
local M = MSUF.MSUF2
local Reset = {}
M.UnitEditorReset = Reset
local TOKENS = {}
local function Tokens(path)
    local tokens = {}
    for token in path:gmatch("[^.]+") do tokens[#tokens + 1] = tonumber(token) or token end
    TOKENS[path] = tokens
    return tokens
end
-- The record that holds a saved key, and the key in it (nothing when a record on the way is missing).
local function Parent(root, path)
    local tokens = TOKENS[path] or Tokens(path)
    local last = #tokens
    if last == 2 then
        root = rawget(root, tokens[1])
        if type(root) ~= "table" then return end
        return root, tokens[2]
    end
    for i = 1, last - 1 do
        root = rawget(root, tokens[i])
        if type(root) ~= "table" then return end
    end
    return root, tokens[last]
end
local function Read(root, path)
    local record, field = Parent(root, path)
    return record and rawget(record, field)
end

Reset.Read = Read

local function InScope(scope, prefix, key)
    if scope == "all frames" then return key:match("^general%.") or key:match("^bars%.") or key:match("^auras3%.shared%.") end
    return key:sub(1, #prefix) == prefix
end
local function Candidates(part, scope)
    if part.resetCandidates then return part.resetCandidates end
    local candidates, seen, prefix = {}, {}, scope .. "."
    for _, s in ipairs(part.settings) do
        if s.scalarReset and not s.geometry and s ~= part.presence then
            local key = s.savedKey
            if InScope(scope, prefix, key) and not seen[key] then
                candidates[#candidates + 1] = s
                seen[key] = true
            end
        end
    end
    part.resetCandidates = candidates
    -- A row's access is resolved once per part: the spec lookup behind RowAccess costs more than the reads it serves.
    part.resetAccess = {}
    return candidates
end
-- One spec serves every group scope: it declares a group row's field in each of them and writes the open scope's. A declaration with any
-- other key (another field, a unit or a shared record) is a write a part reset must not make.
local function OwnField(keys, savedKey)
    local field, own = savedKey:match("^gf_[^.]+%.(.+)$"), false
    for _, key in ipairs(keys) do
        if key == savedKey then own = true
        elseif not field or key:match("^gf_[^.]+%.(.+)$") ~= field then return false end
    end
    return own
end
-- A setting answers from its editor spec (its declaration, read, write and gate), so the reset builds no row widget.
local function Binding(change, scope, access)
    access = access or M.EditorSpecs.RowAccess(change.setting, scope)
    if not access then return end
    local writes = access.declaration.writes
    if not writes or writes.menuState or #writes.patterns > 0 or access.kind ~= change.setting.kind then return end
    if (#writes.keys ~= 1 or writes.keys[1] ~= change.setting.savedKey) and not OwnField(writes.keys, change.setting.savedKey) then return end
    if not access.enabled() then return end
    local gate = access.declaration.gate
    if gate and not M.EditorSpecs.Run(access.decl, gate) then return end
    if access.get() ~= change.value then return end
    return access.command
end
-- A key the factory profile leaves absent goes back to absent, as 7.0's section reset copied that absence over it (a change
-- without a default). A row declares only a placeholder default (Name font size says 12 and reads 14), so the row itself says what
-- an absent key reads: a key that already holds that has nothing to reset (the profile stores such defaults on its own).
-- The aura rows read a cached copy of the profile that only a write rewrites, so the
-- key is cleared in that copy as well: the copy a read builds meanwhile gets the value back like the one that was held.
local NO_COPY, IN_COPY = {}, { auras3 = true, auras2 = true, general = true }
local function SetInCopy(path, value)
    local copy, field = Parent(M.UnitEditorAuraRows.Snapshot() or NO_COPY, path)
    -- A table goes in as a copy: the aura rows rewrite their read copy in place, and a saved table in it would be written to.
    if copy then copy[field] = M.DeepCopy(value) end
end
local function PutBack(record, field, value, path)
    record[field] = value
    if IN_COPY[(TOKENS[path] or Tokens(path))[1]] then SetInCopy(path, value) end
end
-- The key comes back whatever the read does: a getter that raises must not leave a saved value cleared. Each read is listed
-- (four slots) while it runs, and the editor row guard (UnitEditorRows) puts a key still listed back on the next frame.
local Guard = M.UnitEditorRows.Guard
local reading, readStack = 0, {}
function Reset.Heal()
    for top = reading, 4, -4 do PutBack(readStack[top - 3], readStack[top - 2], readStack[top - 1], readStack[top]) end
    reading = 0
end
local function ReadAbsent(record, field, value, read, path)
    if not Guard.on then Guard.Watch() end
    local stack, below = readStack, reading
    stack[below + 1] = record
    stack[below + 2] = field
    stack[below + 3] = value
    stack[below + 4] = path
    reading = below + 4
    local inCopy = IN_COPY[(TOKENS[path] or Tokens(path))[1]]
    record[field] = nil
    if inCopy then SetInCopy(path, nil) end
    local absent = read()
    reading = below
    -- PutBack, inline: this read runs for every absent key on each inspector refresh.
    record[field] = value
    if inCopy then SetInCopy(path, value) end
    return absent
end
-- Text slots can inherit the font size without a scalar part-reset binding.
-- Use the same guarded read as Changes instead of the row's placeholder.
function Reset.InheritedTextSize(profile, row, scope, value)
    if not row.textSlot or type(value) ~= "number" or not row.savedKey:match("FontSize$") then return end
    local record, field = Parent(profile, row.savedKey)
    local access = M.EditorSpecs.RowAccess(row, scope)
    if record and access and access.get() == value then
        return ReadAbsent(record, field, value, access.get, row.savedKey)
    end
end

local function Changes(ui, part, collect, factory)
    local count, scope, profile, adapter = 0, part.resetScope or ui.scope, M.EnsureDB(), ui.mod.adapter
    for _, s in ipairs(Candidates(part, scope)) do
        local record, field = Parent(profile, s.savedKey)
        local value, default = record and rawget(record, field), s.factoryValue
        if s.frameDefault then
            -- Without a saved value the row follows its frames and has nothing to reset.
            default = nil
            if value ~= nil then default = M.FrameDefaultsOwn.FactoryValue(s) end
        elseif factory then default = Read(factory, s.savedKey) end
        local differs, access, effective = false
        if value ~= nil and default ~= nil then
            differs = value ~= default and type(value) == type(default)
        elseif value ~= nil then
            local accesses = part.resetAccess
            access = accesses[s]
            if access == nil then
                access = M.EditorSpecs.RowAccess(s, scope) or false
                accesses[s] = access
            end
            if access then
                effective = ReadAbsent(record, field, value, access.get, s.savedKey)
                differs = effective ~= value
            end
        end
        if differs and adapter.ResetCanEdit(scope, s) and (not adapter.IsAvailable or adapter.IsAvailable(s, scope)) then
            local change = { setting = s, value = value, default = default, effective = effective }
            -- A catalog row (scalarReset true) was checked by the generator; a row the group editor flags is checked here.
            if default ~= nil and s.scalarReset == true or Binding(change, scope, access) then
                count = count + 1
                if collect then collect[#collect + 1] = change end
            end
        end
    end
    return count
end
Reset.Count = Changes

local function Active(ui, part, scope, db)
    return M.activeKey == ui.ctx.key and ui.scope == scope and ui.partByKey[ui.inspectedKey] == part
        and ui.body:IsVisible() and M.EnsureDB() == db and not M.IsConfigCombatLocked()
end
local function WroteDefault(db, change)
    local record, field = Parent(db, change.setting.savedKey)
    local saved = record and rawget(record, field)
    if saved == change.default then return true end
    -- An All frames value that is back at what most frames use is released, and a switch that started unset can return to
    -- absence. Verify both the origin and what the row now shows.
    return saved == nil and (change.setting.frameDefault or change.binding.kind == "toggle"
        and MSUF.ProfileFields.UnsetSwitchDefault(record, field) == change.default) and change.binding.get() == change.default
end
-- One setter call per change; changes.done counts the changes a write has started on.
local function Write(changes, db)
    for i, change in ipairs(changes) do
        changes.done = i
        local key, ok = change.setting.savedKey, true
        if change.default ~= nil then
            change.binding.set(change.default)
        else
            -- The row's setter queues its apply and refresh, which read the profile when they run: it writes what the
            -- absent key reads, then the key goes back to absent.
            local record, field = Parent(db, key)
            ok = record ~= nil
            if ok then
                local effective = ReadAbsent(record, field, change.value, change.binding.get, key)
                if effective ~= nil then change.binding.set(effective) end
                record[field] = nil
            end
        end
        if not ok or not WroteDefault(db, change) then
            -- Restore completed native edits in reverse dependency order if a setter refuses the operation.
            for j = i, 1, -1 do
                local prior = changes[j]
                if Read(db, prior.setting.savedKey) ~= prior.value then prior.binding.set(prior.value) end
            end
            return false
        end
    end
    return true
end
-- Write in a turn of its own: a setter that raises goes to the error handler with its own file:line and leaves part of
-- the batch written. Each key a write started on then goes back to what it held, directly: no setter runs again, so the
-- capture sees no change and makes no undo entry.
local ONE = { true }
local function WriteTurn(_, _, changes, db)
    M.editorResetBatch = changes
    local written = Write(changes, db)
    M.editorResetBatch = nil
    if written and changes.afterWrite then changes.afterWrite(changes) end
    changes.written = written
end
local function PutBackWritten(changes, db)
    local restored = false
    for j = changes.done, 1, -1 do
        local prior = changes[j]
        local path = prior.setting.savedKey
        local record, field = Parent(db, path)
        if record and rawget(record, field) ~= prior.value then
            PutBack(record, field, prior.value, path)
            restored = true
        end
    end
    return restored
end
local function Apply(changes, ui, part, scope, db, label)
    if not Active(ui, part, scope, db) then return false end
    local projected
    for _, change in ipairs(changes) do
        if Read(db, change.setting.savedKey) ~= change.value then return false end
        local binding = Binding(change, part.resetScope or scope)
        if not binding then return false end
        change.binding = binding
        if change.setting.frameDefault then projected = change.setting end
    end
    local restored = false
    local result = M.RunWithHistory(M.TranslatedHistoryLabel(M.Format("Reset %s", label)), "editor:reset:" .. scope .. ":" .. part.key,
        function()
            local rollback = projected and M.FrameDefaults.Backup(db, projected)
            changes.done, changes.written = 0, nil
            -- A refused or failed setter must never publish an intermediate state.
            local previous = M.editorResetBatch
            MSUF.RunEach(ONE, WriteTurn, changes, db)
            M.editorResetBatch = previous
            if changes.written then return true end
            if rollback and changes.done > 0 then rollback() restored = true
            elseif changes.written == nil then restored = PutBackWritten(changes, db) end
            return false
        end)
    if restored then
        -- The setters' own applies may have shown the reset values: one profile apply shows what was put back. The aura
        -- config cache with no frame spec follows only its generation (a profile switch bumps it the same way).
        local a3 = MSUF.MSUF_Auras3
        if a3 then a3.BumpRuntimeConfig() end
        MSUF.ProfileRuntime.Apply("MSUF2_EDITOR_PART_RESET_RESTORE", false)
    end
    ui:RefreshSelection()
    return result
end
local function CollectChanges(ui, part, factory)
    local scope = part.resetScope or ui.scope
    local candidates, changes, uses = {}, {}, {}
    Changes(ui, part, candidates, factory)
    for _, change in ipairs(candidates) do
        if Binding(change, scope) then
            changes[#changes + 1] = change
            local s = change.setting
            local rawLabel = s.label or s.key or ""
            uses[rawLabel] = (uses[rawLabel] or 0) + 1
        end
    end
    return changes, uses
end
local function SettingDisplayName(s, uses)
    local rawLabel = s.label or s.key or ""
    local name = s.localizedLabel and rawLabel or M.Tr(rawLabel)
    if uses[rawLabel] > 1 and s.detailGroup then return M.Format("%s (%s)", name, M.Tr(s.detailGroup)) end
    return name
end
function Reset.List(ui, part, factory)
    local out = {}
    if not (ui and part) then return out end
    local changes, uses = CollectChanges(ui, part, factory)
    for i = 1, #changes do
        local s = changes[i].setting
        out[i] = { setting = s, key = s.key, savedKey = s.savedKey, label = SettingDisplayName(s, uses), group = s.detailGroup }
    end
    return out
end
function Reset.ValueChange(current, target)
    if type(current) == "number" and type(target) == "number" then return "   " .. current .. " > " .. target end
    if type(current) == "boolean" and type(target) == "boolean" then
        return "   " .. M.Tr(current and "On" or "Off") .. " > " .. M.Tr(target and "On" or "Off")
    end
    return ""
end
function Reset.Prompt(ui, part)
    local scope, db = ui.scope, M.EnsureDB()
    if not Active(ui, part, scope, db) then return false end
    local factory = M.UnitSectionsShared.FactoryProfile()
    if not factory then return false end
    local changes, uses = CollectChanges(ui, part, factory)
    if #changes == 0 then return false end
    local names = {}
    -- A label two blocks share ("Foreground" of the health and the power bar) names its block too.
    for i = 1, math.min(#changes, 4) do
        local change = changes[i]
        local name, target = SettingDisplayName(change.setting, uses), change.default
        if target == nil then target = change.effective end
        names[i] = name .. Reset.ValueChange(change.value, target)
    end
    if #changes > #names then names[#names + 1] = M.Format("and %d more", #changes - #names) end
    local label = M.Tr(ui.mod.adapter.PartLabel(part, scope))
    M.ConfirmEditorReset("MSUF2_EDITOR_PART_RESET", {
        text = M.Format("Reset %s to defaults?", label) .. "\n\n" .. table.concat(names, "\n"),
        onAccept = function() return Apply(changes, ui, part, scope, db, label) end,
    })
    return true
end
