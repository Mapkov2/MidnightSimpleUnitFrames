-- Reset only scalar inspector fields with a single audited physical write and an explicit factory value.
local _, MSUF = ...
local M = MSUF.MSUF2
local Reset = {}
M.UnitEditorReset = Reset
local function Read(root, path)
    for token in path:gmatch("[^.]+") do
        if type(root) ~= "table" then return end
        root = rawget(root, tonumber(token) or token)
    end
    return root
end

local function InScope(scope, setting)
    local key = setting.savedKey
    if scope == "all frames" then return key:match("^general%.") or key:match("^bars%.") or key:match("^auras3%.shared%.") end
    return key:sub(1, #scope + 1) == scope .. "."
end
-- The factory profile leaves some choice rows unset (Right-click focus in combat): they go back to the default their row declares,
-- which is what the row reads while the key is absent. A range row declares a placeholder (Name font size says 12 and reads 14).
local CHOICES = { toggle = true, dropdown = true, segment = true }
local function Candidates(part, scope)
    if part.resetCandidates then return part.resetCandidates end
    local candidates, seen = {}, {}
    for _, s in ipairs(part.settings) do
        if s.scalarReset and (s.factoryValue ~= nil or CHOICES[s.kind]) and not s.geometry and not s.overrideSwitch and s ~= part.presence
            and InScope(scope, s) and not seen[s.savedKey] then
            candidates[#candidates + 1] = s
            seen[s.savedKey] = true
        end
    end
    part.resetCandidates = candidates
    return candidates
end
local function Changes(ui, part, collect, factory)
    local count, scope, profile = 0, ui.scope, M.EnsureDB()
    for _, s in ipairs(Candidates(part, scope)) do
        local value, default = Read(profile, s.savedKey), s.factoryValue
        if factory then default = Read(factory, s.savedKey) end
        local unset = default == nil and value ~= nil and CHOICES[s.kind]
        if unset then
            local access = M.EditorSpecs.RowAccess(s, scope)
            default = access and access.declaration.defaultSource and access.declaration.defaultSource()
            if default == "" then default = nil end
        end
        if default ~= nil and type(value) == type(default) and value ~= default
            and M.UnitEditorOverrides.CanEdit(scope, s) and ui.mod.adapter.IsAvailable(s, scope) then
            count = count + 1
            if collect then collect[#collect + 1] = { setting = s, value = value, default = default, unset = unset or nil } end
        end
    end
    return count
end
function Reset.Count(ui, part) return Changes(ui, part) end

-- A setting answers from its editor spec (its declaration, read, write and gate), so the reset builds no row widget.
local function Binding(change, scope)
    local access = M.EditorSpecs.RowAccess(change.setting, scope)
    if not access then return end
    local writes = access.declaration.writes
    if not writes or writes.menuState or #writes.keys ~= 1 or writes.keys[1] ~= change.setting.savedKey or #writes.patterns > 0
        or access.kind ~= change.setting.kind then return end
    if not access.enabled() then return end
    local gate = access.declaration.gate
    if gate and not M.EditorSpecs.Run(access.decl, gate) then return end
    if access.get() ~= change.value then return end
    return access.command
end

local function Active(ui, part, scope, db)
    return M.activeKey == "uf_editor" and ui.scope == scope and ui.partByKey[ui.inspectedKey] == part
        and ui.body:IsVisible() and M.EnsureDB() == db and not M.IsConfigCombatLocked()
end
local function Apply(changes, ui, part, scope, db, label)
    if not Active(ui, part, scope, db) then return false end
    for _, change in ipairs(changes) do
        if Read(db, change.setting.savedKey) ~= change.value then return false end
        local binding = Binding(change, scope)
        if not binding then return false end
        change.binding = binding
    end
    local function Write()
        for i, change in ipairs(changes) do
            local ok = MSUF.RunHostAPIStep("editor part reset", change.binding.set, change.default)
            -- A row the factory leaves unset may store its default as an absent key, so it answers for itself.
            local landed = Read(db, change.setting.savedKey) == change.default or change.unset and change.binding.get() == change.default
            if not ok or not landed then
                -- Restore completed native edits in reverse dependency order if a setter refuses the operation.
                for j = i, 1, -1 do
                    local prior = changes[j]
                    if Read(db, prior.setting.savedKey) ~= prior.value then
                        MSUF.RunHostAPIStep("restore editor setting", prior.binding.set, prior.value)
                    end
                end
                return false
            end
        end
        return true
    end
    local result = M.RunWithHistory(M.TranslatedHistoryLabel(M.Format("Reset %s", label)), "editor:reset:" .. scope .. ":" .. part.key, Write)
    ui:RefreshSelection()
    return result
end
function Reset.Prompt(ui, part)
    local scope, db = ui.scope, M.EnsureDB()
    if not Active(ui, part, scope, db) then return false end
    local factory = M.UnitSectionsShared.FactoryProfile()
    if not factory then return false end
    local candidates, changes, names = {}, {}, {}
    Changes(ui, part, candidates, factory)
    for _, change in ipairs(candidates) do
        if Binding(change, scope) then
            changes[#changes + 1] = change
            local s = change.setting
            if #names < 7 then names[#names + 1] = s.localizedLabel and s.label or M.Tr(s.label) end
        end
    end
    if #changes == 0 then return false end
    if #changes > #names then names[#names + 1] = M.Format("and %d more", #changes - #names) end
    local label = M.Tr(ui.mod.adapter.PartLabel(part, scope))
    M.ShowPrompt("MSUF2_EDITOR_PART_RESET", {
        text = M.Format("Reset %s to defaults?", label) .. "\n\n" .. table.concat(names, ", "),
        onAccept = function() return Apply(changes, ui, part, scope, db, label) end,
    })
    return true
end
