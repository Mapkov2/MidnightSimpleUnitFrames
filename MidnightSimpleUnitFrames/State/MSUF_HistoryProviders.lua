local _, MSUF = ...
local Providers, registry, aliases = {}, {}, {}
MSUF.HistoryProviders = Providers
local Copy = MSUF.Util.DeepCopy
-- A callback in its own turn (MSUF.RunEach): a raise goes to the error handler with its own
-- stack and the reader gets ok = false, as from a refusal. History has already popped an entry
-- or set its restore flag when it captures or restores, so a raise must not end its turn.
-- Every reader clears turnOK: an outer step that raises after an inner turn reads false.
local TURN, turnOK, turnResult = { true }, false, nil
local function Turn(_, _, callback, ...)
    turnResult = callback(...)
    turnOK = true
end
local function IsFunction(value) return type(value) == "function" end
local function Assign(key, provider)
    local previous = registry[key]
    for _, alias in ipairs(previous and previous.aliases or {}) do aliases[alias] = nil end
    registry[key] = provider
    for _, alias in ipairs(provider and provider.aliases or {}) do aliases[alias] = key end
end
function Providers.Register(key, capture, restore, metadata)
    if type(key) ~= "string" or key == "" or not IsFunction(capture) or not IsFunction(restore)
        or (aliases[key] and aliases[key] ~= key) then return false end
    local provider = { capture = capture, restore = restore }
    if metadata then
        if type(metadata) ~= "table" or getmetatable(metadata) ~= nil then return false end
        local roots, names = metadata.roots, metadata.aliases
        if roots ~= nil and (type(roots) ~= "table" or getmetatable(roots) ~= nil) then return false end
        if names ~= nil and (type(names) ~= "table" or getmetatable(names) ~= nil) then return false end
        if not IsFunction(metadata.covers) or (metadata.merge ~= nil and not IsFunction(metadata.merge)) then return false end
        if metadata.view ~= nil and not IsFunction(metadata.view) then return false end
        if metadata.renew ~= nil and not IsFunction(metadata.renew) then return false end
        provider.view, provider.renew = metadata.view, metadata.renew
        provider.roots, provider.aliases = {}, {}
        provider.covers, provider.merge = metadata.covers, metadata.merge
        for root, claimed in pairs(roots or {}) do
            if claimed ~= false then
                if type(root) ~= "string" or claimed ~= true or not MSUF.ProfileFields.IsExternal(root) then return false end
                provider.roots[root] = true
            end
        end
        for index, alias in ipairs(names or {}) do
            if type(alias) ~= "string" or alias == "" or alias == key or registry[alias]
                or (aliases[alias] and aliases[alias] ~= key) then return false end
            provider.aliases[index] = alias
        end
        for index in pairs(names or {}) do
            if type(index) ~= "number" or index < 1 or index > #provider.aliases or index ~= math.floor(index) then return false end
        end
        for other, owner in pairs(registry) do
            if other ~= key then
                for root in pairs(provider.roots) do
                    if owner.roots and owner.roots[root] then return false end
                end
            end
        end
    end
    local previous = registry[key]
    Assign(key, provider)
    return true, previous
end
function Providers.RestoreRegistration(key, previous) Assign(key, previous) end
function Providers.Unregister(key) Assign(key, nil) end
function Providers.ResolveKey(key)
    if type(key) ~= "string" or key == "" then return nil end
    if registry[key] then return key end
    return aliases[key]
end
-- A coordinated rollback may change a provider's session token. Only the
-- active owner can validate that token against its retained cursor.
function Providers.RenewCursor(values)
    for key, value in pairs(values) do
        local provider = registry[key]
        if provider and provider.renew then
            MSUF.RunEach(TURN, Turn, provider.renew, value)
            turnOK, turnResult = false, nil
        end
    end
end
function Providers.CoveredRoots(key, value)
    local provider = registry[key]
    if not provider or not provider.roots or not provider.covers then return nil, true end
    MSUF.RunEach(TURN, Turn, provider.covers, value)
    local ok, covered = turnOK, turnResult
    turnOK = false
    if not ok or covered == nil then return nil, false end
    return covered == true and provider.roots or nil, true
end
-- A view may borrow module settings only for the immediate validated copy
-- or the single-provider diff. Multi-provider reads still finish each
-- capture before calling another owner, which could change those settings.
function Providers.CaptureOne(key, copy, scoped)
    local provider = registry[key]
    if not provider then return nil, false end
    local capture = (copy ~= false or scoped) and provider.view or provider.capture
    MSUF.RunEach(TURN, Turn, capture)
    local ok, value = turnOK, turnResult
    turnOK, turnResult = false, nil
    if not ok or value == false then return nil, false end
    if copy == false then return value, true end
    local copied, valid = MSUF.ProfileFields.CopySnapshot(value)
    return copied, valid
end
function Providers.Capture(copy)
    local snapshot, owned = {}, nil
    for key in pairs(registry) do
        local value, valid = Providers.CaptureOne(key, copy)
        if not valid then return nil end
        local roots, covered = Providers.CoveredRoots(key, value)
        if not covered then return nil end
        for root in pairs(roots or {}) do
            owned = owned or {}
            owned[root] = key
        end
        snapshot[key] = value
    end
    return snapshot, owned
end
-- A callback receives only private copies of its declared synthetic roots.
function Providers.CopyRoots(profile, roots)
    local projection = {}
    for root in pairs(roots) do projection[root] = profile[root] end
    return MSUF.ProfileFields.CopySnapshot(projection)
end
-- Select one registered owner for each saved payload. Old duplicate Suite
-- points prefer their richer Options alias; new points write only the key.
-- Root data introduced by an older sparse history entry is reconciled by
-- that owner, never silently hidden by the cursor's newer full payload.
function Providers.Prepare(snapshot)
    local values, selected, owned, bindings = snapshot.externalProviders, {}, nil, {}
    if values == nil then values = {} elseif type(values) ~= "table" then return nil end
    for savedKey in pairs(values) do
        local key = registry[savedKey] and savedKey or aliases[savedKey]
        if not key then return nil end
        if selected[key] == nil then
            local provider, value = registry[key], values[key]
            for _, alias in ipairs(provider.aliases or {}) do
                if values[alias] ~= nil then value = values[alias] break end
            end
            selected[key], bindings[key] = value, provider
        end
    end
    for key, value in pairs(selected) do
        local roots, valid = Providers.CoveredRoots(key, value)
        if not valid then return nil end
        local profile, recorded = snapshot.profileDB, snapshot._msuf2HistoryOwners
        if recorded ~= nil and type(recorded) ~= "table" then return nil end
        for root in pairs(roots or {}) do
            if recorded and recorded[root] == key and profile and profile[root] ~= nil then
                local merge = registry[key].merge
                if not merge then return nil end
                local copied, copiedOK = MSUF.ProfileFields.CopySnapshot(value)
                if not copiedOK then return nil end
                local projection, projectionOK = Providers.CopyRoots(profile, roots)
                if not projectionOK then return nil end
                -- Direct: Prepare writes nothing, and a restore runs it inside the Transaction's turn.
                local merged = merge(copied, projection)
                if not merged then return nil end
                selected[key] = merged
                roots, valid = Providers.CoveredRoots(key, merged)
                if not valid or not roots then return nil end
                break
            end
        end
        if roots then
            owned = owned or {}
            for root in pairs(roots) do owned[root] = key end
        end
    end
    return { values = selected, roots = owned, providers = bindings }
end
function Providers.Restore(snapshot, reason, source, restoreAll, plan)
    plan = plan or Providers.Prepare(snapshot)
    if not plan then return false end
    local restored = true
    for key, value in pairs(plan.values) do
        local provider = plan.providers[key]
        local ok, result = false, false
        if provider and registry[key] == provider then
            -- One turn per provider: a rollback goes on to the next one past a raise.
            MSUF.RunEach(TURN, Turn, provider.restore, Copy(value), reason, source)
            ok, result = turnOK, turnResult
            turnOK = false
        end
        if not ok or result == false then
            restored = false
            if not restoreAll then return false end
        end
    end
    return restored
end
-- Capture the live state, not the cursor already staged by Undo/Redo. Each step
-- is its own turn, so a raise cannot skip the rollback or leak the restore flag.
function Providers.Transaction(snapshot, reason, source, capture, restore, elements)
    MSUF.RunEach(TURN, Turn, capture)
    local ok, before = turnOK, turnResult
    turnOK = false
    if not ok or type(before) ~= "table" then return false, "history_snapshot_failed" end
    if elements then
        local live = before.externalEditMode and before.externalEditMode.elements
        for key in pairs(elements) do
            if not live or not live[key] then return false, "history_snapshot_failed" end
        end
    end
    MSUF.RunEach(TURN, Turn, restore, snapshot, reason, source, false, elements)
    local applied, result = turnOK, turnResult
    turnOK = false
    if applied and result ~= false then return true end
    MSUF.RunEach(TURN, Turn, restore, before, reason, source, true, elements)
    local why = turnOK and turnResult ~= false and "history_restore_failed" or "history_rollback_failed"
    turnOK = false
    local message = why == "history_restore_failed" and "The settings could not be restored; the history entry was kept."
        or "The previous settings could not be restored; the history entry was kept."
    MSUF.RunEach(TURN, Turn, MSUF.ReportError, "history restore", MSUF.Translate(message))
    turnOK = false
    return false, why
end
