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
local function Candidates(part, scope)
    if part.resetCandidates then return part.resetCandidates end
    local candidates, seen = {}, {}
    for _, s in ipairs(part.settings) do
        if s.scalarReset and s.factoryValue ~= nil and not s.geometry and not s.overrideSwitch and s ~= part.presence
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
        if default ~= nil and type(value) == type(default) and value ~= default
            and M.UnitEditorOverrides.CanEdit(scope, s) and ui.mod.adapter.IsAvailable(s, scope) then
            count = count + 1
            if collect then collect[#collect + 1] = { setting = s, value = value, default = default } end
        end
    end
    return count
end
function Reset.Count(ui, part) return Changes(ui, part) end

local function Call(invoke, fn, ...)
    if invoke then return invoke(fn, ...) end
    return fn(...)
end
local function Binding(change, scope)
    local s = change.setting
    local old, invoke = M.UnitEditorRows.ResolveReset(s, scope)
    local decl = old and old._msuf2ControlSchema
    local writes = decl and decl.writes
    local action = old and old._msuf2CommandAction
    if not writes or writes.menuState or #writes.keys ~= 1 or writes.keys[1] ~= s.savedKey or #writes.patterns > 0
        or not action or action.kind ~= s.kind or not action.set or not action.get or old._msuf2BuildEditorRow then return end
    if old._msuf2EditorEnabled and invoke then
        if M.Widgets.HasDisableGate(old) or not Call(invoke, old._msuf2EditorEnabled) then return end
    elseif old._msuf2AppliedEnabled == false or not old:IsEnabled() then return end
    if decl.gate and not Call(invoke, decl.gate) then return end
    if Call(invoke, action.get) ~= change.value then return end
    return action, invoke
end

local function Active(ui, part, scope, db)
    return M.activeKey == "uf_editor" and ui.scope == scope and ui.partByKey[ui.inspectedKey] == part
        and ui.body:IsVisible() and M.EnsureDB() == db and not M.IsConfigCombatLocked()
end
local function Apply(changes, ui, part, scope, db, label)
    if not Active(ui, part, scope, db) then return false end
    for _, change in ipairs(changes) do
        if Read(db, change.setting.savedKey) ~= change.value then return false end
        local binding, invoke = Binding(change, scope)
        if not binding then return false end
        change.binding, change.invoke = binding, invoke
    end
    local function Write()
        for i, change in ipairs(changes) do
            local ok = MSUF.RunHostAPIStep("editor part reset", Call, change.invoke, change.binding.set, change.default)
            if not ok or Read(db, change.setting.savedKey) ~= change.default then
                -- Restore completed native edits in reverse dependency order if a setter refuses the operation.
                for j = i, 1, -1 do
                    local prior = changes[j]
                    if Read(db, prior.setting.savedKey) ~= prior.value then
                        MSUF.RunHostAPIStep("restore editor setting", Call, prior.invoke, prior.binding.set, prior.value)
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
