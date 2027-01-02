-- Explicit, cold-path profile tools. No timer or gameplay listener belongs here.
local _, MSUF = ...
local W, Fields = {}, MSUF.ProfileFields
MSUF.ProfileWorkbench = W
local providers = {}
local MAX_POINTS, MAX_BYTES = 12, 8 * 1024 * 1024
local MAX_ID = 9007199254740990
local MAX_SNAPSHOT_FIELDS, MAX_SNAPSHOT_DEPTH = 131072, 32
local shared = setmetatable({}, { __mode = "k" })
local published = setmetatable({}, { __mode = "k" })
local IsSecret = MSUF.Util.IsSecret

local function PlainTable(value)
    return type(value) == "table" and not IsSecret(value) and getmetatable(value) == nil
end

local function Stored()
    local global = MSUF_GlobalDB
    local meta = PlainTable(global) and global.global
    local saved = PlainTable(meta) and meta.profileWorkbench
    if PlainTable(saved) and not IsSecret(saved.version) and saved.version == 1 and PlainTable(saved.points) then
        return saved
    end
end

-- Only share at the same path. Status cleanup writes to the unit roots,
-- and a writable copy must keep equal fields at different paths independent.
-- An intervening version can rule out a subtree already compared on both sides.
local function ShareTable(current, previous, depth, budget, between)
    if depth >= MAX_SNAPSHOT_DEPTH or not PlainTable(current) or not PlainTable(previous) then return false end
    if current == previous then return true end
    if PlainTable(between) then
        if current == between or previous == between then return false end
    else
        between = nil
    end
    local equal, fields, checkOrder = true, 0
    for key, value in pairs(current) do
        if budget.remaining <= 0 then return false end
        budget.remaining = budget.remaining - 1
        if IsSecret(key) then return false end
        local kind = type(value)
        -- After a mismatch only descendants can still save space.
        if equal or kind == "table" then
            local keyType = type(key)
            if keyType ~= "string" and keyType ~= "number" and keyType ~= "boolean" then return false end
            if keyType ~= "string" then checkOrder = true end
            fields = fields + 1
            local older = previous[key]
            if kind == "table" then
                if ShareTable(value, older, depth + 1, budget, between and between[key]) then
                    current[key] = older
                    budget.shared = true
                else
                    equal = false
                end
            elseif kind ~= "string" and kind ~= "number" and kind ~= "boolean" then
                equal = false
            elseif IsSecret(value) or IsSecret(older) or value ~= older
                or (value == 0 and string.format("%g", value) ~= string.format("%g", older)) then
                equal = false
            end
        end
    end
    if not equal then return false end
    -- Different keys can sort under the same text (1 and "1"). Preserve
    -- their iteration order and the actual sign of a numeric zero key.
    local cursor
    for key in pairs(previous) do
        fields = fields - 1
        if fields < 0 then return false end
        if checkOrder then
            cursor = next(current, cursor)
            if IsSecret(key) or IsSecret(cursor) or key ~= cursor
                or (key == 0 and string.format("%g", key) ~= string.format("%g", cursor)) then return false end
        end
    end
    return fields == 0
end
W.ShareTable = ShareTable

local function SharePoint(point, previous, budget, between)
    budget.shared = false
    if ShareTable(point.snapshot, previous.snapshot, 0, budget, between and between.snapshot) then
        point.snapshot = previous.snapshot
        budget.shared = true
    end
    if budget.shared then shared[point], shared[previous] = true, true end
end

local function PrivatePoint(point)
    return PlainTable(point) and not published[point] and PlainTable(point.snapshot) and PlainTable(point.snapshot.core)
end

function W.CompactStoredPoints()
    local saved = Stored()
    if not saved then return end
    local points = saved.points
    if #points < 2 then return end
    -- Current snapshots already have an 8 MiB budget. Bound the work here
    -- as well because older SavedVariables may contain malformed points.
    local budget, private = { remaining = MAX_SNAPSHOT_FIELDS }, {}
    for i = math.min(#points, MAX_POINTS), 1, -1 do
        local point = points[i]
        if PrivatePoint(point) then private[#private + 1] = point end
    end
    -- Complete adjacent comparisons first. Spend only the remaining field
    -- budget on settings that reverted after one or more intervening edits.
    for gap = 1, #private - 1 do
        for i = gap + 1, #private do
            if budget.remaining == 0 then return end
            SharePoint(private[i], private[i - gap], budget, gap > 1 and private[i - 1])
        end
    end
end

local function Whole(value, maximum)
    return type(value) == "number" and value >= 0 and value <= maximum and value == math.floor(value)
end
local function Database()
    return MSUF.History.EnsureDB()
end
-- Called before a new owner is published, or after a rename is accepted.
-- Do not initialize profiles here: lifecycle callers may still be binding one.
function W.RenameOrDeleteProfilePoints(source, destination)
    local saved = Stored()
    if not saved then return end
    for i = #saved.points, 1, -1 do
        local point = saved.points[i]
        if type(point) == "table" then
            if destination and point.profile == destination then
                table.remove(saved.points, i)
            elseif point.profile == source then
                if destination then point.profile = destination else table.remove(saved.points, i) end
            end
        end
    end
end
local function Storage()
    Database()
    local global = MSUF_GlobalDB
    global.global = global.global or {}
    local saved = global.global.profileWorkbench
    if type(saved) ~= "table" or saved.version ~= 1 then
        saved = { version = 1, points = {}, serial = 0 }
        global.global.profileWorkbench = saved
    end
    if type(saved.points) ~= "table" then saved.points = {} end
    for i = #saved.points, 1, -1 do
        local point = saved.points[i]
        if i > MAX_POINTS or type(point) ~= "table" or not Whole(point.id, MAX_ID) or point.id < 1
            or type(point.profile) ~= "string" or type(point.label) ~= "string"
            or type(point.snapshot) ~= "table" or type(point.snapshot.core) ~= "table"
            or type(global.profiles[point.profile]) ~= "table" then
            table.remove(saved.points, i)
        else
            if not Whole(point.bytes, MAX_BYTES) then point.bytes = MAX_BYTES end
            if not Whole(point.time, 9999999999) then point.time = nil end
            -- A version holds settings, not the status preview that ran while it was saved.
            MSUF.ProfileNormalize.ClearStatusTest(point.snapshot.core)
        end
    end
    if not Whole(saved.serial, MAX_ID) then saved.serial = 0 end
    for _, point in ipairs(saved.points) do saved.serial = math.max(saved.serial, point.id) end
    if saved.serial >= MAX_ID then
        for i = #saved.points, 1, -1 do saved.points[i].id = #saved.points - i + 1 end
        saved.serial = #saved.points
    end
    return saved
end
function W.CanEdit()
    if MSUF.Public.IsConfigCombatLocked() then return false, "Settings cannot be changed in combat." end
    if not MSUF.ProfileVariants.CanMutateProfile() then return false, "Finish editing the variant first." end
    return true
end
local function RegisterHistoryProvider(id, provider)
    if provider.Capture and provider.Restore and not provider.historyRegistered then
        local ownership = provider.OwnsSnapshot and { roots = provider.OwnsRoots, covers = provider.OwnsSnapshot,
            aliases = provider.HistoryAliases, merge = provider.MergeRoots, view = provider.CaptureHistoryView,
            renew = provider.RenewHistory }
        provider.historyRegistered = MSUF.History.RegisterHistoryProvider("workbench:" .. id,
            provider.Capture, provider.Restore, ownership)
        provider.historyOwnership = ownership ~= nil
    end
end
function W.RegisterProvider(id, provider)
    if type(id) ~= "string" or type(provider) ~= "table" then return false end
    providers[id] = provider
    -- A saved guided-tour point can restore before the Workbench is opened.
    RegisterHistoryProvider(id, provider)
    return true
end
function W.HistoryOwnsRoots(id)
    local provider = providers[id]
    return provider ~= nil and provider.historyRegistered == true and provider.historyOwnership == true
end
local function Invoke(id, method, value, roots)
    local provider = providers[id]
    if not provider or type(provider[method]) ~= "function" then return false, "Profile provider unavailable." end
    local result, why = provider[method](value, roots)
    if result == false or result == nil then return false, why or "Profile provider failed." end
    return result
end
local function Snapshot(db, fullCheckpoint)
    local extra, owned = {}, nil
    for id, provider in pairs(providers) do
        if provider.Capture then
            local method = fullCheckpoint and provider.CaptureCheckpoint and "CaptureCheckpoint" or "Capture"
            local value, reason = Invoke(id, method)
            if value == false then return nil, reason end
            extra[id] = value
            RegisterHistoryProvider(id, provider)
            local roots, valid = MSUF.HistoryProviders.CoveredRoots("workbench:" .. id, value)
            if not valid then return nil, "Profile provider failed." end
            for root in pairs(roots or {}) do owned = owned or {} owned[root] = true end
        end
    end
    local core, why = MSUF.ProfileVariants.BaseSnapshot(db, true, owned)
    if not core then return nil, why end
    for _, provider in pairs(providers) do
        if not provider.OwnsSnapshot then
            for root in pairs(provider.OwnsRoots or {}) do core[root] = nil end
        end
    end
    local budget = { maxBytes = MAX_BYTES, count = 0, limit = MAX_SNAPSHOT_FIELDS, maxDepth = MAX_SNAPSHOT_DEPTH }
    local copy, valid = Fields.CopySnapshot({ core = core, providers = extra }, budget)
    local bytes = (budget.bytes or 0) + (budget.count or 0) * 64
    if not valid or bytes > MAX_BYTES then return nil, "Restore point exceeds the storage limit." end
    return copy, nil, bytes
end
function W.Snapshot()
    return Snapshot(Database(), true)
end
-- Validate the complete restore point without replacing the private import candidate.
function W.Storable(core)
    local copy, why = Snapshot(core)
    return copy and core, why
end
local function ProfileName()
    return Fields.ProfileName(Database())
end
-- A restore or import can fail after its automatic point displaced older
-- ones. Keep just the point references until the other stores commit.
local function CapturePoints(saved, name, pending)
    local kept = {}
    for i = 1, math.min(#saved.points, MAX_POINTS) do kept[i] = saved.points[i] end
    return function(expectedCount)
        if Stored() ~= saved then return end
        local points = saved.points
        -- Only undo our insertion and its evictions, never a provider's later edit.
        if pending and (points[1] ~= pending or #points ~= expectedCount) then return end
        if not points[1] or points[1].profile ~= name or not points[1].automatic then return end
        for i = 2, #points do
            if points[i] ~= kept[i - 1] then return end
        end
        table.remove(points, 1)
        for i = #points + 1, #kept do points[i] = kept[i] end
    end
end

function W.CaptureImportPoints(name)
    local saved = Stored()
    if saved and #saved.points > 0 then return CapturePoints(saved, name) end
end

local function Checkpoint(label, automatic, provisional)
    local ok, why = W.CanEdit()
    if not ok then return false, why end
    local snapshot, reason, bytes = Snapshot(Database(), not automatic)
    if not snapshot then return false, reason end
    local saved = Storage()
    saved.serial = (tonumber(saved.serial) or 0) + 1
    label = tostring(label or "Restore point")
    if #label > 96 then
        local last = 96
        while last > 0 and label:byte(last + 1) >= 128 and label:byte(last + 1) < 192 do last = last - 1 end
        label = label:sub(1, last)
    end
    local point = { id = saved.serial, profile = ProfileName(), label = label,
        automatic = automatic == true, snapshot = snapshot, bytes = bytes, time = GetServerTime() }
    local budget, between = { remaining = MAX_SNAPSHOT_FIELDS }
    for _, previous in ipairs(saved.points) do
        if PrivatePoint(previous) then
            SharePoint(point, previous, budget, between)
            if budget.remaining == 0 or point.snapshot == previous.snapshot then break end
            between = previous
        end
    end
    local undo = provisional and CapturePoints(saved, point.profile, point)
    table.insert(saved.points, 1, point)
    local total = 0
    for i = #saved.points, MAX_POINTS + 1, -1 do table.remove(saved.points, i) end
    for i = 1, #saved.points do total = total + (saved.points[i].bytes or MAX_BYTES) end
    while total > MAX_BYTES and #saved.points > 1 do
        total = total - (saved.points[#saved.points].bytes or MAX_BYTES)
        table.remove(saved.points)
    end
    return true, point.id, undo, #saved.points
end
-- provisional: also returns undo(), which takes this point back and returns the older ones it displaced.
function W.Checkpoint(label, automatic, provisional)
    local ok, id, undo, count = Checkpoint(label, automatic, provisional)
    return ok, id, undo and function() undo(count) end
end
function W.Points(metadataOnly)
    local result = {}
    local points = Storage().points
    local name = ProfileName()
    for _, point in ipairs(points) do
        if point.profile == name then
            if metadataOnly == true then
                result[#result + 1] = { id = point.id, label = point.label, automatic = point.automatic, time = point.time }
            else
                -- Preserve the writable snapshot for callers that ask for it.
                -- A published point must never donate shared children.
                if shared[point] then
                    point.snapshot = MSUF.Util.DeepCopy(point.snapshot)
                    shared[point] = nil
                end
                published[point] = true
                result[#result + 1] = point
            end
        end
    end
    return result
end
function W.DeletePoint(id)
    local ok, why = W.CanEdit()
    if not ok then return false, why end
    for i, point in ipairs(Storage().points) do
        if point.id == id and point.profile == ProfileName() then
            table.remove(Storage().points, i)
            return true
        end
    end
    return false
end
local RestoreProviders
-- ApplySnapshot's apply in its own turn (MSUF.RunEach): a raise goes to the error handler
-- and ApplySnapshot still rolls back the providers and core the apply may have half-written.
local APPLY_TURN = { true }
function W.Rollback(snapshot)
    MSUF.ProfileSync.Flush()
    local restored, why = RestoreProviders(snapshot)
    if not restored then return false, why end
    local candidate = Fields.CopySnapshot(snapshot.core)
    Fields.StripExternal(candidate)
    return MSUF.ProfileImportReview.Commit(candidate)
end
RestoreProviders = function(snapshot, variants)
    local prepared, owned = {}, nil
    for id, value in pairs(snapshot.providers or {}) do
        local roots, valid = MSUF.HistoryProviders.CoveredRoots("workbench:" .. id, value)
        if not valid then return false, "Profile provider failed." end
        for root in pairs(roots or {}) do
            local provider = providers[id]
            if snapshot.core[root] ~= nil and provider.MergeRoots then
                local projection, projectionOK = MSUF.HistoryProviders.CopyRoots(snapshot.core, roots)
                if not projectionOK then return false, "Profile provider failed." end
                local merged, why = Invoke(id, "MergeRoots", Fields.CopySnapshot(value), projection)
                if not merged then return false, why end
                value = merged
            end
            if snapshot.core[root] == nil or provider.MergeRoots then
                owned = owned or {}
                owned[root] = true
            end
        end
        prepared[id] = value
    end
    for id, value in pairs(prepared) do
        -- Restore's second argument is a history reason: only the copy may reach it.
        local copy, valid = Fields.CopySnapshot(value)
        if not valid then return false, "Profile provider failed." end
        local ok, why = Invoke(id, "Restore", copy)
        if not ok then return false, why end
        -- Only this restore's staged variants can follow a provider's schema change.
        if variants and providers[id].MigrateVariants then
            ok, why = Invoke(id, "MigrateVariants", copy, variants)
            if not ok then return false, why end
        end
    end
    return Fields.RestoreExternal(Database(), snapshot.core, owned)
end
-- edit: the snapshot changes settings as the menu does, so the sync members get the result; otherwise it stays in this profile.
function W.ApplySnapshot(snapshot, label, edit)
    local ok, why = W.CanEdit()
    if not ok then return false, why end
    local before, reason = Snapshot(Database())
    if not before then return false, reason end
    local candidate, valid = Fields.CopySnapshot(snapshot)
    if not valid or type(candidate.core) ~= "table" then return false, "Invalid restore point." end
    -- Saved versions can outlive a profile schema. Repair a private core
    -- before the checkpoint or any provider restore touches live settings.
    local normalized, normalizeWhy = MSUF.ProfileImportReview.PrepareSnapshot(candidate.core)
    if not normalized then return false, normalizeWhy or "Invalid restore point." end
    local checkpoint, checkpointWhy, undoCheckpoint, pointCount = Checkpoint(label or "Before profile change", true, true)
    if not checkpoint then return false, checkpointWhy end
    local prepared = MSUF.History.PrepareHistoryChange(label, "profile-workbench")
    local completed, failure = false, nil
    local nativeAttempted = false
    local oldLayout = before.core.general and before.core.general.blizzardEditModeSnapshot
    local newLayout = normalized.general and normalized.general.blizzardEditModeSnapshot
    local applyLayout = MSUF.Client.SupportsBlizzardEditMode and type(newLayout) == "table"
        and not Fields.Equal(oldLayout, newLayout)
    local keepLocal
    local function Apply()
        -- Pending edits reach the sync members before a provider writes; the restored settings stay in this profile.
        -- An edit can take a pending one back: the commit sends what is left of both.
        if not edit then keepLocal = MSUF.ProfileSync.BeginLocal() end
        local restored, restoreWhy = RestoreProviders(candidate, normalized.profileVariants)
        if not restored then failure = restoreWhy return end
        local committed
        committed, failure = MSUF.ProfileImportReview.Commit(normalized, true, edit)
        if committed and applyLayout then
            nativeAttempted = true
            MSUF.PublicGlobals.MSUF_BlizzardEditMode_ApplyProfileSnapshot()
        end
        completed = committed -- last: a raise above leaves it false
    end
    MSUF.RunEach(APPLY_TURN, Apply)
    if not completed then
        local rollback = RestoreProviders(before)
        Fields.StripExternal(before.core)
        rollback = MSUF.ProfileImportReview.Commit(before.core, true, edit) and rollback
        if nativeAttempted then
            rollback = MSUF.PublicGlobals.MSUF_BlizzardEditMode_ApplyProfileSnapshot() and rollback
        end
        if keepLocal then keepLocal() end
        if not rollback then return false, "Profile provider rollback failed. Use the saved restore point." end
        undoCheckpoint(pointCount)
        return false, failure or "Profile provider failed."
    end
    if keepLocal then keepLocal() end
    MSUF.History.CommitPreparedHistory(prepared)
    return true
end
function W.Restore(id)
    local points = Storage().points
    local name = ProfileName()
    for _, point in ipairs(points) do
        if point.id == id and point.profile == name then
            return W.ApplySnapshot(point.snapshot, "Before restoring a version")
        end
    end
    return false, "Restore point unavailable."
end
local function AppendSpecial(changes, before, after, key, provider)
    if Fields.Equal(before, after) then return end
    changes[#changes + 1] = { path = { key }, value = Fields.CopySnapshot(after), before = Fields.CopySnapshot(before),
        remove = after == nil, selected = true, provider = provider, special = not provider }
end
local function ProviderChanges(changes, before, after, path)
    if Fields.Equal(before, after) then return true end
    if #changes >= 8192 or #path > 24 then return false end
    if type(before) == "table" and type(after) == "table" then
        local keys = {}
        for key in pairs(before) do keys[key] = true end
        for key in pairs(after) do keys[key] = true end
        for key in pairs(keys) do
            path[#path + 1] = key
            if not ProviderChanges(changes, before[key], after[key], path) then return false end
            path[#path] = nil
        end
    else
        changes[#changes + 1] = { path = Fields.CopySnapshot(path), value = Fields.CopySnapshot(after),
            before = Fields.CopySnapshot(before), selected = true, provider = true }
    end
    return true
end
-- The profile defaults always write these general settings from their owner: a row beside the owner's would decide nothing.
local DERIVED = {
    darkMode = "barMode", useClassColors = "barMode",
    barBgMatchHPColor = "barBgColorMode", barBgClassColor = "barBgColorMode", enableAbsorbBar = "absorbTextMode",
}
for backend, flag in pairs(MSUF.ProfileVariants.CastbarFlags) do DERIVED[flag] = backend end
function W.DropDerived(changes)
    local set = {}
    for _, change in ipairs(changes) do
        if #change.path == 2 and change.path[1] == "general" then set[change.path[2]] = change.value ~= nil end
    end
    for i = #changes, 1, -1 do
        local path = changes[i].path
        if #path == 2 and path[1] == "general" and set[DERIVED[path[2]]] then table.remove(changes, i) end
    end
end
function W.ReviewSnapshot(after, label)
    local before, why = Snapshot(Database())
    if not before then return nil, why end
    local changes, reason, skipped = Fields.Diff(before.core, after.core, 8192, "review")
    if not changes or skipped ~= 0 then return nil, reason or "Some changes cannot be reviewed safely." end
    local layoutPath = { "general", "blizzardEditModeSnapshot" }
    local layout = Fields.Read(after.core, layoutPath)
    if not Fields.Equal(Fields.Read(before.core, layoutPath), layout) then
        changes[#changes + 1] = { path = layoutPath, value = Fields.CopySnapshot(layout), remove = layout == nil }
    end
    W.DropDerived(changes)
    for _, change in ipairs(changes) do
        change.before = Fields.CopySnapshot(Fields.Read(before.core, change.path))
        change.selected = true
    end
    AppendSpecial(changes, before.core.profileVariants, after.core.profileVariants, "profileVariants")
    local auraReview = MSUF.ProfileImportReview.AuraReviewChanges
    if auraReview then auraReview(changes, before.core, after.core) end
    for id, value in pairs(after.providers or {}) do
        if not ProviderChanges(changes, before.providers[id], value, { id }) then
            return nil, "Some changes cannot be reviewed safely."
        end
    end
    return { before = before, after = after, changes = changes, label = label, identity = MSUF.ProfileRuntime.Identity() }
end
local function ReviewImportedSnapshot(snapshot, validateProvider)
    local review, why = W.ReviewSnapshot(snapshot, "Before importing settings")
    if review then
        review.importOptions = { MSUF.ProfileImportReview.ImportOptions() }
        review.validateProvider = validateProvider
    end
    return review, why
end
-- A refused text returns nil, the English reason and, where the import has one, that reason as the player reads it.
function W.ReviewImport(text, legacyRetail, includeBindings)
    local before, why = Snapshot(Database())
    if not before then return nil, why end
    for id, provider in pairs(providers) do
        if provider.AcceptsImport and provider.AcceptsImport(text) then
            local incoming, reason = Invoke(id, "PrepareImport", text, includeBindings)
            if not incoming then return nil, reason end
            local candidate, line = before.core
            if incoming.coreText then
                candidate, reason, line = MSUF.ProfileImportReview.Prepare(incoming.coreText, before.core)
                if not candidate then return nil, reason, line end
            end
            candidate.suiteModules = incoming.modules or before.core.suiteModules
            before.providers[id] = incoming.provider or before.providers[id]
            return ReviewImportedSnapshot({ core = candidate, providers = before.providers }, provider.ValidateReview and id)
        end
    end
    local candidate, reason, line = MSUF.ProfileImportReview.Prepare(text, before.core, legacyRetail)
    if not candidate then return nil, reason, line end
    candidate.suiteModules = before.core.suiteModules
    return ReviewImportedSnapshot({ core = candidate, providers = before.providers })
end
-- A provider can carry MSUF's own nameplate settings. The commit replaces the core after
-- the provider wrote them, so the core copy takes what the review changed there.
local function StageNameplates(snapshot, before)
    for id, value in pairs(snapshot.providers) do
        local key = providers[id] and providers[id].NameplateSettings
        local incoming = key and value[key]
        if incoming then
            local old = before.providers[id] and before.providers[id][key] or {}
            local function Changed(field) return not Fields.Equal(incoming[field], old[field]) and incoming[field] or nil end
            -- The text is one look and moves whole; the core review lists the general fields too, so only a changed one counts.
            local payload = { version = incoming.version, nameplates = Changed("nameplates"), clear = Changed("clear") }
            for field, setting in pairs(incoming.general or {}) do
                if not Fields.Equal(setting, old.general and old.general[field]) then
                    payload.general = payload.general or {}
                    payload.general[field] = setting
                end
            end
            if not MSUF.NameplateSettings.Stage(snapshot.core, payload) then return false end
        end
    end
    return true
end
function W.CommitReview(review)
    if review and review.importOptions then
        local variants, layout = MSUF.ProfileImportReview.ImportOptions()
        if review.importOptions[1] ~= variants or review.importOptions[2] ~= layout then
            return false, "Settings changed. Review again before applying."
        end
    end
    if not review or not MSUF.ProfileRuntime.IsCurrentIdentity(review.identity) then
        return false, "The active profile changed. Review again."
    end
    local current, why = Snapshot(Database())
    if not current then return false, why end
    if not Fields.Equal(current, review.before) then return false, "Settings changed. Review again before applying." end
    local nextSnapshot
    for _, change in ipairs(review.changes) do
        if change.selected then
            if not nextSnapshot then nextSnapshot = Fields.CopySnapshot(review.before) end
            local value = Fields.CopySnapshot(change.value)
            if change.provider then
                local target = nextSnapshot.providers
                for i = 1, #change.path - 1 do
                    target[change.path[i]] = target[change.path[i]] or {}
                    target = target[change.path[i]]
                end
                target[change.path[#change.path]] = value
            elseif change.auraClient then MSUF.ProfileImportReview.ApplyAuraReview(nextSnapshot.core, change.auraClient, value)
            elseif change.special then nextSnapshot.core[change.path[1]] = value
            else
                local path = change.path
                Fields.Write(nextSnapshot.core, path, value)
                if change.remove and #path == 3 and Fields.ReviewFontGroup(path[1], path[2]) then
                    local owner, incoming = nextSnapshot.core[path[1]], review.after.core[path[1]]
                    if not (incoming and incoming[path[2]]) and not next(owner[path[2]]) then owner[path[2]] = nil end
                end
            end
        end
    end
    -- An empty selection is a successful no-op. Do not evict a saved version for it.
    if not nextSnapshot then return true end
    local id = review.validateProvider
    if id then
        local valid, reason = Invoke(id, "ValidateReview", nextSnapshot.providers[id], review.before.providers[id])
        if not valid then return false, reason end
    end
    if not StageNameplates(nextSnapshot, review.before) then return false, "Profile provider failed." end
    return W.ApplySnapshot(nextSnapshot, review.label)
end
-- Settings that only say where something stands, without a word for it: a frame's own Anchor, the points of a detached
-- portrait, the side and distance of blocks at their frame, and the minimap button. portraitPlacement and
-- portraitOverlayAlign are not among them, they also choose the look (a portrait that fills the bar).
local PLACES = { point = true, relativePoint = true, portraitDetachedPoint = true, portraitDetachedTo = true,
    targetsAttachPoint = true, attachGap = true, playerHPBarGap = true, minimapPos = true,
    castbarPlayerDetached = true, castbarTargetDetached = true, castbarFocusDetached = true,
    bossCastbarDetached = true, arenaCastbarDetached = true }
-- A castbar's "Detach castbar from unit frame" is one too: it names what the castbar's X and Y count from.
-- Suite's CDM.SLOTS place a bar with <slot>_x, <slot>_y, <slot>_side and <slot>_gap directly in the module settings.
local CDM_SLOTS = { ess = true, uti = true, def = true, ext = true, buf = true, bar = true,
    c1 = true, c2 = true, c3 = true, c4 = true, c5 = true, c6 = true }
local CDM_PLACES = { x = true, y = true, side = true, gap = true }
-- Frame coordinates include tier25X, petsY and detachedPowerBarOriginX. Growth directions and portrait zoom
-- centers also end in X and Y but do not place a frame. A key ending in Point names the side its offsets count from.
local function IsPlace(name, change)
    local path = change.path
    if change.provider and #path == 5 and path[1] == "suiteSkin" and path[2] == "suite" and path[3] == "modules" then
        if path[4] == "cooldownManager" then
            local slot, field = name:match("^([a-z0-9]+)_([a-z]+)$")
            if CDM_PLACES[field] then return CDM_SLOTS[slot] end
        elseif path[4] == "dataTexts" and (name:find("^bar%d+Dock$") or name:find("^bar%d+MinimapDock")) then
            return true
        end
    end
    return PLACES[name] or name:find("[%l%d]Point$") or name:find("[%l%d][XY]$") and not name:find("Growth[XY]$") and not name:find("^portraitPan")
end
local function IsAuraTextSize(path, provider)
    if provider then return false end
    if #path == 4 and Fields.RootModules[path[1]] == "groupframes" then
        return path[2] == "spellIndicators" and path[3] == "style"
            or path[2] == "auras" and (path[3] == "buff" or path[3] == "debuff" or path[3] == "externals")
    end
    return #path == 8 and path[1] == "auras3" and path[2] == "customContainers" and path[3] == "perUnit"
        and path[5] == "items" and path[7] == "placed"
end
function W.Preserve(review, kind, preserve)
    for _, change in ipairs(review.changes) do
        local name = tostring(change.path[#change.path])
        local key = kind == "positions" and IsPlace(name, change) and "position" or name:lower()
        local matches = kind == "fonts" and (key:find("font", 1, true) or key:find("textsize", 1, true)
                or (name == "stackSize" or name == "cooldownSize") and IsAuraTextSize(change.path, change.provider)
                or (name == "trackedStackSize" or name == "trackedCooldownSize") and not change.provider
                    and #change.path == 4 and change.path[2] == "auras" and change.path[3] == "buff"
                    and Fields.RootModules[change.path[1]] == "groupframes"
                or Fields.ReviewFontStyle(change.path, change.provider))
            or kind == "positions" and (key:find("offset", 1, true) or key:find("anchor", 1, true)
                or key == "x" or key == "y" or key:find("position", 1, true) or key == "blizzardeditmodesnapshot")
        if matches then change.selected = not preserve end
    end
end
function W.InspectProviders()
    local rows = {}
    for id, provider in pairs(providers) do
        if provider.Inspect then
            local result = Invoke(id, "Inspect")
            if type(result) == "table" then
                for _, row in ipairs(result) do rows[#rows + 1] = row end
            end
        end
    end
    return rows
end
