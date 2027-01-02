local _, MSUF = ...
local M = {}
MSUF.History = M
local ApplyService = MSUF.ApplyService
local NoteWrite = ApplyService.NoteWrite
local DeepCopy = MSUF.Util.DeepCopy
local CLASSPOWER_FULL_RUNTIME = { full = true, cdm = true }
local UNIT_KEYS = ApplyService.UnitKeys
local uiBridge
local function UI(name, ...)
    if uiBridge then return uiBridge(name, ...) end
end
function M.AttachUI(bridge)
    uiBridge = bridge
end
local function IsConfigCombatLocked()
    return MSUF.Public.IsConfigCombatLocked()
end
function M.BlockCombatAction()
    if not IsConfigCombatLocked() then return false end
    MSUF.PublicGlobals.MSUF_ShowConfigCombatLockMessage()
    return true
end
local function QueueMenuRefresh() UI("QueueMenuRefresh") end
local function CancelQueuedMenuRefresh() UI("CancelQueuedMenuRefresh") end
function M.MarkMenuDataDirty(reason) UI("MarkMenuDataDirty", reason) end
local function HistoryDisplayLabel(label)
    return UI("HistoryDisplayLabel", label) or label
end
local function RequestHistoryApply(method, ...)
    local handled, result = UI("RequestHistoryApply", method, ...)
    if handled then return result end
    return M[method](...)
end
local function ProfileSystemNeedsInit()
    local active = _G.MSUF_ActiveProfile
    local gdb = _G.MSUF_GlobalDB
    local profiles = type(gdb) == "table" and gdb.profiles or nil
    local activeTable = type(active) == "string" and type(profiles) == "table" and profiles[active] or nil
    return type(active) ~= "string"
        or active == ""
        or type(_G.MSUF_DB) ~= "table"
        or type(activeTable) ~= "table"
        or _G.MSUF_DB ~= activeTable
end
M.ProfileSystemNeedsInit = ProfileSystemNeedsInit
local lastEnsuredDB
function M.EnsureDB()
    local db = MSUF_DB
    if db ~= nil and db == lastEnsuredDB and type(db.general) == "table" then
        local active, gdb = MSUF_ActiveProfile, MSUF_GlobalDB
        local profiles = gdb and gdb.profiles
        if active ~= nil and active ~= "" and profiles and profiles[active] == db then
            return db
        end
    end
    if ProfileSystemNeedsInit() then
        MSUF.PublicGlobals.MSUF_InitProfiles()
    end
    local ensure = MSUF.PublicGlobals.MSUF_EnsureDB
    if type(ensure) == "function" then ensure() end
    MSUF.ExportPublic("MSUF_DB", _G.MSUF_DB or {})
    _G.MSUF_DB.general = _G.MSUF_DB.general or {}
    lastEnsuredDB = _G.MSUF_DB
    return _G.MSUF_DB
end
-- Budget for individual undo/redo entries across all stacks. The sparse
-- reset point separately retains the first value of each edited path.
local HISTORY_BYTE_BUDGET = 4 * 1024 * 1024
local DIFF_ENTRY_BYTES, DIFF_TABLE_BYTES = 64, 80
local historyDepth = 0
local historyDepthStamp
local historyRestoring = false
local historySessionActive = false
local historySessionBaseSnapshot
local historySessionSnapshot
local historySessionDirty = false
local historyTransaction
local historySurfaces = {}
local historySurfaceMarkers = {}
local historySurfaceCount = 0
local deferredHistoryCommit
local historySnapshotFailureReported = false
local historyCursorPartial = false
local historyStepSerial = 0
local historyFirstUnsyncedStep = 0
-- Count edits since reload or an explicit reset, including steps evicted by the byte budget.
local historySessionChanges = 0
local function WipeTable(t)
    for k in pairs(t) do t[k] = nil end
end
local function HistoryFrameStamp()
    local now = _G.GetTime
    return now and now() or 0
end
local function HealLeakedHistoryDepth()
    if historyDepth > 0 and historyDepthStamp ~= HistoryFrameStamp() then
        historyDepth = 0
        historyDepthStamp = nil
    end
end
local function EnterHistoryDepth()
    if historyDepth == 0 then historyDepthStamp = HistoryFrameStamp() end
    historyDepth = historyDepth + 1
end
local function LeaveHistoryDepth()
    if historyDepth > 0 then historyDepth = historyDepth - 1 end
    if historyDepth == 0 then historyDepthStamp = nil end
end
local function HistoryBusy()
    HealLeakedHistoryDepth()
    return historyDepth > 0 or historyTransaction ~= nil or historyRestoring
end
local function ReportHistorySnapshotFailure()
    if historySnapshotFailureReported then return end
    historySnapshotFailureReported = true
    if type(MSUF.ReportError) == "function" then
        MSUF.ReportError("Menu2 history", "the active profile holds a value the undo snapshot cannot copy;"
            .. " menu changes apply without undo until that value is removed")
    end
end
local function EnsureHistoryStacks()
    M.historyUndo = M.historyUndo or {}
    M.historyRedo = M.historyRedo or {}
    return M.historyUndo, M.historyRedo
end
local function DeepEqual(a, b, seen)
    if a == b then return true end
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return false end
    seen = seen or {}
    if seen[a] == b then return true end
    seen[a] = b
    for k, v in pairs(a) do
        if not DeepEqual(v, b[k], seen) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end
local function DeepReplace(dst, src, seen)
    if type(dst) ~= "table" or type(src) ~= "table" then return end
    seen = seen or {}
    seen[src] = dst
    for k in pairs(dst) do
        if src[k] == nil then dst[k] = nil end
    end
    for k, v in pairs(src) do
        if type(v) == "table" then
            if seen[v] then
                dst[k] = seen[v]
            else
                if type(dst[k]) ~= "table" then dst[k] = {} end
                DeepReplace(dst[k], v, seen)
            end
        else
            dst[k] = v
        end
    end
end
local function HistoryCharacterKey()
    local value = MSUF.PublicGlobals.MSUF_GetCharKey()
    if type(value) == "string" and value ~= "" then return value end
    if type(_G.UnitName) == "function" and type(_G.GetRealmName) == "function" then
        local name = _G.UnitName("player")
        local realm = _G.GetRealmName()
        if type(name) == "string" and name ~= "" and type(realm) == "string" then
            return name .. "-" .. realm
        end
    end
end
local function SnapshotProfileRouting()
    local key = HistoryCharacterKey()
    if not key then return nil end
    local gdb = _G.MSUF_GlobalDB
    local chars = type(gdb) == "table" and gdb.char or nil
    local char = type(chars) == "table" and chars[key] or nil
    local existed = type(char) == "table"
    local autoSwitch
    if existed then autoSwitch = char.specAutoSwitch end -- Preserve an explicit false value.
    return {
        key = key,
        existed = existed,
        specAutoSwitch = autoSwitch,
        specProfileMap = existed and DeepCopy(char.specProfileMap) or nil,
    }
end
local Providers = MSUF.HistoryProviders
local ForgetHistoryPath, SyncHistoryCursor, SettleHistoryCursor, RefreshSessionDirty
function M.RegisterHistoryProvider(key, capture, restore, metadata)
    local registered, previous = Providers.Register(key, capture, restore, metadata)
    if not registered then return false end
    local cursor = historySessionActive and historySessionSnapshot
    if type(cursor) == "table" and cursor._msuf2HistoryState == true then
        local value, valid = Providers.CaptureOne(key)
        if not valid then Providers.RestoreRegistration(key, previous) return false end
        local roots, validRoots = Providers.CoveredRoots(key, value)
        if not validRoots then Providers.RestoreRegistration(key, previous) return false end
        cursor.externalProviders = cursor.externalProviders or {}
        cursor.externalProviders[key] = value
        -- Returning providers must retain the baseline of their previous
        -- steps. Only a live replacement invalidates the prior payload.
        if previous then ForgetHistoryPath({ "externalProviders", key }) end
        for _, alias in ipairs(metadata and metadata.aliases or {}) do cursor.externalProviders[alias] = nil end
        for root in pairs(roots or {}) do
            cursor.profileDB[root] = nil
            cursor._msuf2HistoryOwners = cursor._msuf2HistoryOwners or {}
            cursor._msuf2HistoryOwners[root] = key
        end
    end
    return true
end
local function RemoveProviderFromCursor(cursor, key)
    if not cursor or not cursor.externalProviders then return end
    cursor.externalProviders[key] = nil
    -- The synthetic root reverts to its regular profile owner. Registration
    -- changes are not edits and must never leak into a later native step.
    local owners = cursor._msuf2HistoryOwners
    if not owners then return end
    for root, owner in pairs(owners) do
        if owner == key and not IsConfigCombatLocked() then
            owners[root] = nil
            cursor.profileDB[root] = MSUF.ProfileFields.ExternalSnapshot(M.EnsureDB(), root)
        end
    end
    if not next(owners) then cursor._msuf2HistoryOwners = nil end
end
function M.UnregisterHistoryProvider(key)
    Providers.Unregister(key)
    RemoveProviderFromCursor(historySessionSnapshot, key)
end
local function OwnedViewTable(parent, key, owned, create)
    local child = parent[key]
    if type(child) ~= "table" then
        if not create then return nil end
        child = {}
    elseif owned[child] then
        return child
    else
        local copy = {}
        for field, value in pairs(child) do copy[field] = value end
        child = copy
    end
    owned[child] = true
    parent[key] = child
    return child
end
local function BaseProfileView(db, excluded)
    local Variants, Fields = MSUF.ProfileVariants, MSUF.ProfileFields
    local journal = Variants.BaseJournal and Variants.BaseJournal(db)
    local view = {}
    for key, value in pairs(db) do view[key] = value end
    if Fields and Fields.CaptureExternal and not Fields.CaptureExternal(db, view, nil, excluded) then return nil end
    if not journal then return view end
    local owned, created = { [view] = true }, {}
    for _, record in pairs(journal) do
        local parent, path = view, record.path
        for i = 1, #path - 1 do
            parent = parent and OwnedViewTable(parent, path[i], owned, record.base ~= nil)
        end
        if parent then parent[path[#path]] = record.base end
        for _, prefix in ipairs(record.created) do created[#created + 1] = prefix end
    end
    table.sort(created, function(a, b) return #a > #b end)
    for _, path in ipairs(created) do
        local parent = view
        for i = 1, #path - 1 do parent = parent and OwnedViewTable(parent, path[i], owned, false) end
        local value = parent and parent[path[#path]]
        if type(value) == "table" and next(value) == nil then parent[path[#path]] = nil end
    end
    if excluded then for root in pairs(excluded) do view[root] = nil end end
    return view
end
-- The sparse reset point survives closed windows. Its changed element keys
-- select complete live owner records, including fields absent from a step.
local function EditedElements()
    local tree = historySessionBaseSnapshot and historySessionBaseSnapshot.tree
    local external = tree and tree.kids and tree.kids.externalEditMode
    local elements = external and external.kids and external.kids.elements
    return elements and elements.kids
end
local function CaptureExternal(keys)
    local api = MSUF.EditModeAPI or _G.MSUF_EditModeAPI
    if type(api) == "table" and type(api._CaptureHistorySnapshot) == "function" then
        return api._CaptureHistorySnapshot(keys)
    end
end
local snapshotProfiles = setmetatable({}, { __mode = "k" })
local function SnapshotDB(view, keys)
    local externalProviders, externalRoots = Providers.Capture(not view)
    if not externalProviders then return nil end
    local externalState = CaptureExternal(keys or EditedElements())
    local profileDB
    if view and MSUF.ProfileVariants then profileDB = BaseProfileView(M.EnsureDB(), externalRoots)
    elseif view then profileDB = M.EnsureDB()
    elseif MSUF.ProfileVariants then profileDB=MSUF.ProfileVariants.BaseSnapshot(M.EnsureDB(),true,externalRoots)
    else profileDB=DeepCopy(M.EnsureDB()) end
    if type(profileDB)~="table" then return nil end
    local snapshot = {
        _msuf2HistoryState = true,
        profileDB = profileDB,
        resourceMarkOrder = MSUF.ProfileSync.CaptureMarkOrder(profileDB),
        syncLocal = MSUF.ProfileSync.CaptureLocal(),
        profileRouting = SnapshotProfileRouting(),
        externalEditMode = externalState,
        externalProviders = externalProviders,
        _msuf2HistoryOwners = externalRoots,
    }
    local runtime = MSUF.ProfileRuntime
    if runtime and runtime.Identity then snapshotProfiles[snapshot] = runtime.Identity() end
    return snapshot
end
local guidedProfile
local function IsForeignProfileSnapshot(snapshot)
    local runtime = MSUF.ProfileRuntime
    if type(snapshot) ~= "table" or not (runtime and runtime.IsCurrentIdentity) then return false end
    return runtime.IsCurrentIdentity(snapshotProfiles[snapshot]) ~= true
end
local function RebaseHistoryToActiveProfile()
    if historyTransaction then M.CancelHistoryTransaction() end
    return M.ClearHistory()
end
local function StackHoldsForeignSnapshot(stack)
    for i = 1, #stack do
        local entry = stack[i]
        if IsForeignProfileSnapshot(entry) then return true end
    end
    return false
end
function M.RebaseHistoryForProfileChange(originalGeneration)
    NoteWrite()
    UI("ProfileChange")
    if IsConfigCombatLocked() then return false end
    if guidedProfile and not MSUF.ProfileRuntime.IsCurrentIdentity(guidedProfile) then guidedProfile = nil end
    local retainedProviders
    if originalGeneration and not ProfileSystemNeedsInit() then
        -- Only a rejected selection returns to its original binding. Keep the
        -- retained steps, never a prepared gesture or an exported snapshot.
        local current = MSUF.ProfileRuntime.Identity()
        local pending = deferredHistoryCommit or historyTransaction
        local function Renew(snapshot)
            local old = snapshotProfiles[snapshot]
            if not old or old.generation ~= originalGeneration or old.db ~= current.db or old.name ~= current.name then return end
            if snapshot == historySessionSnapshot or pending and pending.before == snapshot then
                -- Preserve writes already made but retire every old gesture handle.
                local cursor = {}
                for key, value in pairs(snapshot) do cursor[key] = value end
                if snapshot == historySessionSnapshot then
                    historySessionSnapshot = cursor
                    retainedProviders = cursor.externalProviders
                end
                if pending and pending.before == snapshot then
                    deferredHistoryCommit = { label = pending.label, source = pending.source, before = cursor }
                    historyTransaction = nil
                end
                snapshot = cursor
            end
            snapshotProfiles[snapshot] = current
        end
        local function RenewStacks(undo, redo)
            for i = 1, #undo do Renew(undo[i]) end
            for i = 1, #redo do Renew(redo[i]) end
        end
        Renew(historySessionBaseSnapshot)
        if pending and pending.before ~= historySessionSnapshot then Renew(pending.before) end
        Renew(historySessionSnapshot)
        RenewStacks(EnsureHistoryStacks())
        for _, marker in pairs(historySurfaceMarkers) do
            Renew(marker.point)
            RenewStacks(marker.undo, marker.redo)
        end
    end
    local foreign = (deferredHistoryCommit and IsForeignProfileSnapshot(deferredHistoryCommit.before))
        or (historyTransaction and IsForeignProfileSnapshot(historyTransaction.before))
        or IsForeignProfileSnapshot(historySessionBaseSnapshot)
        or IsForeignProfileSnapshot(historySessionSnapshot)
    for _, marker in pairs(historySurfaceMarkers) do
        if foreign then break end
        foreign = IsForeignProfileSnapshot(marker.point)
    end
    if not foreign then
        local undo, redo = EnsureHistoryStacks()
        foreign = StackHoldsForeignSnapshot(undo) or StackHoldsForeignSnapshot(redo)
    end
    if foreign then return RebaseHistoryToActiveProfile() end
    if retainedProviders then Providers.RenewCursor(retainedProviders) end
    return true
end
local function HistoryProfileDB(snapshot)
    if type(snapshot) == "table" and snapshot._msuf2HistoryState == true then return snapshot.profileDB end
    return snapshot -- Backward compatibility for a history entry created before this schema.
end
local function RestoreProfileRouting(snapshot)
    local routing = type(snapshot) == "table" and snapshot._msuf2HistoryState == true and snapshot.profileRouting or nil
    if type(routing) ~= "table" or type(routing.key) ~= "string" then return end
    local gdb = _G.MSUF_GlobalDB
    if type(gdb) ~= "table" then return end
    if type(gdb.char) ~= "table" then gdb.char = {} end
    local char = gdb.char[routing.key]
    if type(char) ~= "table" then
        char = {}
        gdb.char[routing.key] = char
    end
    if routing.existed then
        -- A step can name a profile that was deleted or renamed since: no assignment to it comes back.
        local map = routing.specProfileMap
        for slot, name in pairs(type(map) == "table" and map or {}) do
            if type(gdb.profiles[name]) ~= "table" then map[slot] = nil end
        end
        char.specAutoSwitch = routing.specAutoSwitch
        char.specProfileMap = DeepCopy(routing.specProfileMap)
    else
        char.specAutoSwitch = nil
        char.specProfileMap = nil
        if next(char) == nil then gdb.char[routing.key] = nil end
    end
end
local function CurrentHistorySnapshot()
    if not historySessionActive then return SnapshotDB() end
    if type(historySessionSnapshot) ~= "table" then historySessionSnapshot = SnapshotDB() end
    return historySessionSnapshot
end
local function NotifyHistoryChanged(refreshMenu)
    UI("NotifyHistoryChanged")
    MSUF.PublicGlobals.MSUF_EM_RefreshHistoryControls()
    if refreshMenu == true then QueueMenuRefresh() end
end
function M.SyncExternalHistoryState(discarded, scope, preparing)
    NoteWrite()
    if HistoryBusy() then return false end
    if not historySessionActive then return false end
    if discarded and historySessionSnapshot then
        -- Only a surviving editor needs to follow the outcome of discard.
        -- Do not record a refusal or a teardown callback as another gesture.
        historySessionSnapshot.externalEditMode = CaptureExternal(EditedElements())
        RefreshSessionDirty()
    else
        -- Before an external write, only pending menu changes need settling.
        -- The matching completion reads the new settings once.
        local settled = SettleHistoryCursor()
        if preparing and scope then return settled ~= false end
        if not settled then SyncHistoryCursor(scope) end
    end
    NotifyHistoryChanged(false)
    return true
end
local function TableBytes(value, seen)
    if type(value) == "string" then return #value + 32 end
    if type(value) ~= "table" or seen[value] then return 0 end
    seen[value] = true
    local bytes = DIFF_TABLE_BYTES
    for key, item in pairs(value) do
        bytes = bytes + DIFF_ENTRY_BYTES + TableBytes(key, seen) + TableBytes(item, seen)
    end
    return bytes
end
local HUGE = math.huge
local DIFF_LIMIT_COUNT, DIFF_LIMIT_BYTES, DIFF_LIMIT_DEPTH = 131072, 8388608, 32
local type, pairs, getmetatable = type, pairs, getmetatable
local diffOut, diffSeen, diffStrictProfile
local diffPath = {}
local function DiffEmit(depth, key, before, after)
    local path = {}
    for i = 1, depth do path[i] = diffPath[i] end
    path[depth + 1] = key
    diffOut[#diffOut + 1] = { path = path, before = before, after = after }
end
local function DiffCopy(value, depth, strict, entriesLeft, bytesLeft)
    if not strict then return DeepCopy(value), entriesLeft, bytesLeft end
    local budget = { count = 0, limit = entriesLeft, maxDepth = DIFF_LIMIT_DEPTH - depth, bytes = 0, maxBytes = bytesLeft }
    local copy, valid = MSUF.ProfileFields.CopySnapshot(value, budget)
    if not valid then return end
    return copy, entriesLeft - budget.count, bytesLeft - budget.bytes
end
-- Window state, the Edit Mode tools and the module switches (written outside history) are no steps: DiffTable records none of
-- these keys of general and RestoreHistoryProfile keeps their live values, else the next step after a write takes it along.
local LIVE_GENERAL_KEYS = {
    unitFramesOff = true, groupFramesOff = true,
    msuf2WindowW = true, msuf2WindowH = true, slashMenuScale = true,
    flashFullW = true, flashFullH = true, flashFullPoint = true, flashFullRelPoint = true,
    flashFullX = true, flashFullY = true, flashFullXpx = true, flashFullYpx = true,
    editModeSnapEnabled = true, editModeGridEnabled = true, editModeGridStep = true, editModeBgAlpha = true,
    editModePopupPos = true, editModePopupScale = true,
    -- The row the Fonts page has open.
    _fontScopeKey = true,
}
-- The place of the minimap button (general.minimapIconDB): dragged on the minimap, never set in the menu.
local LIVE_MINIMAP_KEYS = { minimapPos = true }
-- Keep the remaining budgets in Lua locals through each table's field loop.
local function DiffTable(a, b, depth, strict, entriesLeft, bytesLeft)
    if diffSeen[b] then return end
    diffSeen[b] = true
    local deeper = depth + 1
    local lower, upper = -HUGE, HUGE
    local skip
    if depth > 1 and diffPath[2] == "general" and diffPath[1] == "profileDB" then
        skip = depth == 2 and LIVE_GENERAL_KEYS or depth == 3 and diffPath[3] == "minimapIconDB" and LIVE_MINIMAP_KEYS
    end
    for key, value in pairs(b) do
        local old = a[key]
        local kind = type(value)
        if old == value and kind ~= "table" then
            if strict then
                entriesLeft = entriesLeft - 1
                if type(key) == "string" then bytesLeft = bytesLeft - #key end
                if kind == "string" then bytesLeft = bytesLeft - #value end
                if entriesLeft < 0 or bytesLeft < 0 then return end
            end
        else
            if strict then
                local keyKind = type(key)
                if keyKind == "string" then
                    bytesLeft = bytesLeft - #key
                elseif keyKind == "number" then
                    if not (key > lower and key < upper) then return end
                elseif keyKind ~= "boolean" then
                    return
                end
                if kind == "string" then
                    bytesLeft = bytesLeft - #value
                elseif kind == "number" then
                    if not (value > lower and value < upper) then return end
                elseif kind ~= "boolean" and kind ~= "table" then
                    return
                end
                entriesLeft = entriesLeft - 1
                if entriesLeft < 0 or bytesLeft < 0 then return end
            end
            local live = skip and skip[key]
            if kind == "table" and not live then
                local inner = strict or (diffStrictProfile and depth == 0 and key == "profileDB")
                if inner and (getmetatable(value) ~= nil or depth >= DIFF_LIMIT_DEPTH) then return end
                if type(old) == "table" then
                    diffPath[deeper] = key
                    entriesLeft, bytesLeft = DiffTable(old, value, deeper, inner, entriesLeft, bytesLeft)
                    if not entriesLeft then return end
                else
                    local copy
                    copy, entriesLeft, bytesLeft = DiffCopy(value, depth, inner, entriesLeft, bytesLeft)
                    if not entriesLeft then return end
                    if skip == LIVE_GENERAL_KEYS and key == "minimapIconDB" then
                        copy.minimapPos = nil
                        if next(copy) ~= nil then DiffEmit(depth, key, old, copy) end
                    else
                        DiffEmit(depth, key, old, copy)
                    end
                end
            elseif not live then
                DiffEmit(depth, key, old, value)
            end
        end
    end
    for key, old in pairs(a) do
        if b[key] == nil and not (skip and skip[key]) then DiffEmit(depth, key, old, nil) end
    end
    diffSeen[b] = nil
    return entriesLeft, bytesLeft
end
-- A late registration, removal or change of editor is not an edit.
-- Compare only owners captured on both sides, including deferred commits.
local function AlignExternalElements(before, after)
    local previous, current = before.externalEditMode, after.externalEditMode
    if not previous or not current then
        before.externalEditMode = current
        return
    end
    local old, live = previous.elements, current.elements
    for key in pairs(old) do
        if not live[key] then old[key] = nil end
    end
    for key, state in pairs(live) do
        if not old[key] then old[key] = state end
    end
end
local function ProfileDiff(before, after)
    if type(before) ~= "table" or type(after) ~= "table" then return nil end
    -- A suspended editor cannot read a released root during combat. Its old
    -- ownership record marks it for adoption from the next safe comparison.
    local owners = before._msuf2HistoryOwners
    if owners then
        for root, key in pairs(owners) do
            if not Providers.ResolveKey(key) then
                before.profileDB[root] = DeepCopy(after.profileDB[root])
                owners[root] = nil
            end
        end
        if not next(owners) then before._msuf2HistoryOwners = nil end
    end
    if before.externalEditMode or after.externalEditMode then AlignExternalElements(before, after) end
    diffOut, diffSeen = {}, {}
    diffStrictProfile = MSUF.ProfileVariants ~= nil and MSUF.ProfileFields ~= nil
    local ok = DiffTable(before, after, 0, false, DIFF_LIMIT_COUNT, DIFF_LIMIT_BYTES)
    local changes = ok and diffOut or nil
    diffOut, diffSeen = nil, nil
    for i = #diffPath, 1, -1 do diffPath[i] = nil end
    return changes
end
local function ReadHistoryPath(target, path)
    for i = 1, #path do
        if type(target) ~= "table" then return nil end
        target = target[path[i]]
    end
    return target
end
local function WriteHistoryPath(target, path, value)
    local last = #path
    for i = 1, last - 1 do
        local child = target[path[i]]
        if type(child) ~= "table" then
            if value == nil then return end
            child = {}
            target[path[i]] = child
        end
        target = child
    end
    target[path[last]] = value
end
local function NewHistoryPoint(snapshot)
    -- Each surface can still discard just the edits made since it opened.
    local point = { tree = {}, changes = historySessionChanges, dropped = historySessionBaseSnapshot and historySessionBaseSnapshot.dropped }
    snapshotProfiles[point] = snapshotProfiles[snapshot or historySessionSnapshot]
    return point
end
local function FoldSavedValues(node, holder, key)
    local target = holder[key]
    if type(target) ~= "table" then
        target = {}
        holder[key] = target
    end
    for childKey, child in pairs(node.kids) do
        if child.saved then
            target[childKey] = child.value
        elseif child.kids then
            FoldSavedValues(child, target, childKey)
        end
    end
end
local function RememberPointValue(point, path, old)
    local node = point.tree
    for i = 1, #path do
        if node.saved then return end
        local kids = node.kids
        if not kids then
            kids = {}
            node.kids = kids
        end
        local child = kids[path[i]]
        if not child then
            child = {}
            kids[path[i]] = child
        end
        node = child
    end
    if node.saved then return end
    if node.kids then
        local box = { DeepCopy(old) }
        FoldSavedValues(node, box, 1)
        old, node.kids = box[1], nil
    end
    node.saved, node.value = true, old
end
local function RememberHistoryValue(path, old)
    local base = historySessionBaseSnapshot
    if base then RememberPointValue(base, path, old) end
    for _, marker in pairs(historySurfaceMarkers) do
        if marker.point ~= base then RememberPointValue(marker.point, path, old) end
    end
end
ForgetHistoryPath = function(path)
    local points = { historySessionBaseSnapshot }
    for _, marker in pairs(historySurfaceMarkers) do points[#points + 1] = marker.point end
    for _, point in pairs(points) do
        local node = point.tree
        for i = 1, #path - 1 do node = node and node.kids and node.kids[path[i]] end
        if node and node.kids then node.kids[path[#path]] = nil end
    end
end
local function PointChanges(node, depth, path, out)
    for key, child in pairs(node.kids or {}) do
        path[depth + 1] = key
        if child.saved then
            local copy = {}
            for i = 1, depth + 1 do copy[i] = path[i] end
            out[#out + 1] = { path = copy, before = child.value }
        else
            PointChanges(child, depth + 1, path, out)
        end
    end
    path[depth + 1] = nil
    return out
end
local function PointDiffers(node, value)
    for key, child in pairs(node.kids or {}) do
        local current
        if type(value) == "table" then current = value[key] end
        if child.saved then
            if not DeepEqual(child.value, current) then return true end
        elseif PointDiffers(child, current) then
            return true
        end
    end
    return false
end
local function PruneRestoredOwners(node, records)
    if not (node and node.kids and records) then return end
    for key, owner in pairs(node.kids) do
        local state = records[key]
        if state ~= nil and owner.kids and not PointDiffers(owner, state) then
            -- A redo may need the key, even though no values need restoring.
            owner.kids = nil
        end
    end
end
local function PruneRestoredPoint(point, cursor)
    local roots = point and point.tree.kids
    if not roots or not cursor then return end
    local external = roots.externalEditMode
    local elements = external and external.kids and external.kids.elements
    PruneRestoredOwners(elements, cursor.externalEditMode and cursor.externalEditMode.elements)
    PruneRestoredOwners(roots.externalProviders, cursor.externalProviders)
end
RefreshSessionDirty = function(cursor)
    local base = historySessionBaseSnapshot
    cursor = cursor or historySessionSnapshot
    PruneRestoredPoint(base, cursor)
    for _, marker in pairs(historySurfaceMarkers) do PruneRestoredPoint(marker.point, cursor) end
    historySessionDirty = historySessionActive and base ~= nil and type(cursor) == "table"
        and PointDiffers(base.tree, cursor) or false
end
-- untracked: the changes join the starting state (no session point remembers them, so Undo all keeps them).
local function ApplyChanges(target, changes, field, replaced, untracked)
    -- A scoped write can settle after a combat close. Closed Undo/Redo also
    -- stages a temporary cursor (with a rollback journal) before reopening.
    local remember = not untracked and historySessionBaseSnapshot and (target == historySessionSnapshot or replaced ~= nil)
    local first, last, step = 1, #changes, 1
    if field == "before" then first, last, step = #changes, 1, -1 end
    for i = first, last, step do
        local change = changes[i]
        local path = change.path
        if remember or replaced then
            local old = ReadHistoryPath(target, path)
            if remember then RememberHistoryValue(path, old) end
            if replaced then replaced[i] = old end
        end
        local value = change[field]
        if type(value) == "table" then value = DeepCopy(value) end
        WriteHistoryPath(target, path, value)
    end
end
local function RevertChanges(target, changes, replaced, field)
    local first, last, step = #changes, 1, -1
    if field == "before" then first, last, step = 1, #changes, 1 end
    for i = first, last, step do
        local old = replaced[i]
        if type(old) == "table" then old = DeepCopy(old) end
        WriteHistoryPath(target, changes[i].path, old)
    end
end
-- An editor may defer the original menu's read-time defaults until the first
-- input. Advance only the paths that initialization actually changed. Pending
-- edits in this subtree and other profile roots still belong to their writers.
function M.MaterializeHistoryDefaults(path, initialize)
    NoteWrite()
    local cursor = historySessionActive and historySessionSnapshot
    local db = M.EnsureDB()
    if not (cursor and cursor.profileDB and cursor.profileDB[path[1]]) or HistoryBusy() or IsForeignProfileSnapshot(cursor) then
        return initialize()
    end
    local variants = MSUF.ProfileVariants
    local function ProfileView()
        if variants and variants.IsMaterialized and variants.IsMaterialized(db) then
            return BaseProfileView(db, cursor._msuf2HistoryOwners)
        end
        return db
    end
    local beforeView = ProfileView()
    if not beforeView then return initialize() end
    local before = { value = DeepCopy(ReadHistoryPath(beforeView, path)) }
    initialize()
    local afterView = ProfileView()
    if not afterView then return end
    local changes = ProfileDiff(before, { value = ReadHistoryPath(afterView, path) })
    local sync = {}
    for _, change in ipairs(changes or {}) do
        local full = { "profileDB", unpack(path) }
        for i = 2, #change.path do full[#full + 1] = change.path[i] end
        local key = table.remove(full)
        local parent = ReadHistoryPath(cursor, full)
        full[#full + 1] = key
        if type(parent) == "table" and DeepEqual(parent[key], change.before) then
            change.path = full
            sync[#sync + 1] = change
        end
    end
    -- Read-time defaults are no change of the player's: Undo all keeps them (a lost migration marker runs it again).
    ApplyChanges(cursor, sync, "after", nil, true)
end
local retainedStacks = {}
local function RetainedHistoryStacks()
    local undo, redo = EnsureHistoryStacks()
    local count = 2
    retainedStacks[1], retainedStacks[2] = undo, redo
    for _, marker in pairs(historySurfaceMarkers) do
        retainedStacks[count + 1], retainedStacks[count + 2] = marker.undo, marker.redo
        count = count + 2
    end
    for i = #retainedStacks, count + 1, -1 do retainedStacks[i] = nil end
    return retainedStacks, count
end
local function CountRetainedSteps(stacks, count)
    local bytes = 0
    for s = 1, count do
        local stack = stacks[s]
        for i = 1, #stack do stack[i].refs = 0 end
    end
    for s = 1, count do
        local stack = stacks[s]
        for i = 1, #stack do
            local entry = stack[i]
            if entry.refs == 0 then bytes = bytes + entry.bytes end
            entry.refs = entry.refs + 1
        end
    end
    return bytes
end
function M.HistoryRetainedBytes()
    return CountRetainedSteps(RetainedHistoryStacks())
end
local function TrimHistoryToBudget(budget)
    local stacks, count = RetainedHistoryStacks()
    local bytes = CountRetainedSteps(stacks, count)
    local live = stacks[1]
    local newest = live[#live]
    local base = historySessionBaseSnapshot
    while bytes > budget do
        local victim
        for s = 1, count do
            local stack = stacks[s]
            local candidate = s % 2 == 1 and stack[1] or stack[#stack]
            if candidate and (not victim or candidate.seq < victim.seq) then victim = candidate end
        end
        if not victim or victim == newest then break end
        if base and live[1] == victim then base.dropped = true end
        for _, marker in pairs(historySurfaceMarkers) do
            if marker.undo[1] == victim then marker.point.dropped = true end
        end
        for s = 1, count do
            local stack = stacks[s]
            local drop = s % 2 == 1 and (stack[1] == victim and 1 or 0) or (stack[#stack] == victim and #stack or 0)
            for _ = 1, drop do
                local entry = s % 2 == 1 and table.remove(stack, 1) or table.remove(stack)
                entry.refs = entry.refs - 1
                if entry.refs == 0 then bytes = bytes - entry.bytes end
            end
        end
    end
end
local function RecordHistoryStep(label, source, before, diff)
    if #diff == 0 then return false end
    -- Resolve presentation once. Entries retain only strings, never a row, a getter or its profile.
    local change, reverse, details, reverseDetails
    if type(label) == "table" and label.HistoryText then
        label, change, reverse, details, reverseDetails = label:HistoryText()
    elseif label ~= nil then
        label = tostring(label)
    end
    local edited, kept = MSUF.ProfileSync.EditLocal(diff)
    if edited then
        diff[#diff + 1] = edited
        if historySessionActive and historySessionSnapshot then ApplyChanges(historySessionSnapshot, { edited }, "after") end
    end
    local stack, redo = EnsureHistoryStacks()
    historyStepSerial = historyStepSerial + 1
    local entry = {
        label = label or "Menu change",
        change = change, reverse = reverse,
        details = details, reverseDetails = reverseDetails,
        source = source,
        diff = diff,
        kept = kept, -- what its syncLocal holds: here it counts for the byte budget
    }
    entry.bytes = TableBytes(entry, {})
    entry.seq = historyStepSerial
    snapshotProfiles[entry] = snapshotProfiles[before]
    stack[#stack + 1] = entry
    WipeTable(redo)
    -- A deferred drag can finish with both surfaces closed. No cursor is
    -- retained in that case, so take first values from the committed diff.
    if not historySessionActive then
        historySessionBaseSnapshot = historySessionBaseSnapshot or NewHistoryPoint(before)
        for i = 1, #diff do RememberPointValue(historySessionBaseSnapshot, diff[i].path, diff[i].before) end
    end
    TrimHistoryToBudget(HISTORY_BYTE_BUDGET)
    historySessionDirty = true
    historySessionChanges = historySessionChanges + 1
    NotifyHistoryChanged(false)
    if uiBridge then
        UI("ShowHistoryFeedback", label, change)
    end
    return true
end
-- A cold cursor can span addon loading. Bring its ownership map forward
-- before diffing, without making registration part of the native gesture.
local function AlignPendingProviders(before, after)
    if not (before and after and before.externalProviders and after.externalProviders) then return end
    local old, current = before.externalProviders, after.externalProviders
    for key in pairs(old) do
        if not Providers.ResolveKey(key) then RemoveProviderFromCursor(before, key) end
    end
    for key, value in pairs(current) do
        if old[key] == nil then
            old[key] = DeepCopy(value)
            for root, owner in pairs(after._msuf2HistoryOwners or {}) do
                if owner == key then
                    before._msuf2HistoryOwners = before._msuf2HistoryOwners or {}
                    before._msuf2HistoryOwners[root] = key
                    before.profileDB[root] = nil
                end
            end
        end
    end
end
SettleHistoryCursor = function()
    if not historyCursorPartial or historyTransaction or deferredHistoryCommit then return end
    local cursor = historySessionSnapshot
    if type(cursor) ~= "table" then
        historyCursorPartial = false
        return
    end
    if IsConfigCombatLocked() then return end
    local after = SnapshotDB(true)
    AlignPendingProviders(cursor, after)
    local drift = ProfileDiff(cursor, after)
    if not drift then
        ReportHistorySnapshotFailure()
        return false
    end
    historyCursorPartial = false
    if #drift == 0 then return true end
    ApplyChanges(cursor, drift, "after")
    local undo = EnsureHistoryStacks()
    local entry
    for i = #undo, 1, -1 do
        if undo[i].seq < historyFirstUnsyncedStep then break end
        entry = undo[i]
    end
    entry = entry or undo[#undo]
    if not entry then return true end
    local diff = entry.diff
    for i = 1, #drift do diff[#diff + 1] = drift[i] end
    entry.bytes = entry.bytes + TableBytes(drift, {})
    TrimHistoryToBudget(HISTORY_BYTE_BUDGET)
    return true
end
local function ScopedDiff(pathRoot, pathKey, oldVal, newVal, strict)
    diffOut, diffSeen = {}, {}
    diffStrictProfile = strict
    diffPath[1], diffPath[2] = pathRoot, pathKey
    local ok = DiffTable(oldVal, newVal, 2, strict, DIFF_LIMIT_COUNT, DIFF_LIMIT_BYTES)
    local diff = ok and diffOut or nil
    diffOut, diffSeen = nil, nil
    for i = #diffPath, 1, -1 do diffPath[i] = nil end
    return diff
end
-- What changed below one root of the profile, or without a root in one provider.
local function ScopedChanges(before, root, providerKey)
    if root then
        local strict = MSUF.ProfileVariants ~= nil and MSUF.ProfileFields ~= nil
        local diff = ScopedDiff("profileDB", root, before.profileDB[root], M.EnsureDB()[root], strict)
        if diff and root == "bars" then
            local order = MSUF.ProfileSync.CaptureMarkOrder()
            if not DeepEqual(before.resourceMarkOrder, order) then
                diff[#diff + 1] = { path = { "resourceMarkOrder" }, before = before.resourceMarkOrder, after = order }
            end
        end
        return diff
    end
    -- The diff copies new subtrees before a step retains them.
    local afterValue, valid = Providers.CaptureOne(providerKey, false, true)
    if not valid or type(afterValue) ~= "table" then return nil end
    return ScopedDiff("externalProviders", providerKey, before.externalProviders[providerKey], afterValue, false)
end
local function CommitScopedDiff(label, source, before, diff)
    if not diff or #diff == 0 then return nil end
    ApplyChanges(before, diff, "after")
    if not historyCursorPartial then historyFirstUnsyncedStep = historyStepSerial + 1 end
    historyCursorPartial = true
    return RecordHistoryStep(label, source, before, diff)
end
local function ScopedProviderKey(before, scope)
    if type(scope) ~= "string" or type(before) ~= "table" or not historySessionActive
        or before ~= historySessionSnapshot then return nil end
    local name = scope:match("^provider:(.+)$")
    if not name or not Providers or not Providers.ResolveKey then return nil end
    local key = Providers.ResolveKey(name)
    if not key or type(before.externalProviders) ~= "table" or type(before.externalProviders[key]) ~= "table" then
        return nil
    end
    return key
end
local function SameProviderRoots(owners, key, roots)
    if roots then
        for root in pairs(roots) do if not owners or owners[root] ~= key then return false end end
    end
    if owners then
        for root, owner in pairs(owners) do
            if owner == key and not (roots and roots[root]) then return false end
        end
    end
    return true
end
SyncHistoryCursor = function(scope)
    local cursor = historySessionSnapshot
    if type(cursor) ~= "table" then
        historySessionSnapshot = SnapshotDB()
        return
    end
    -- Use the same borrowed settings view as a scoped menu edit. An unknown
    -- provider or a change in root ownership still requires a full comparison.
    local key = scope and ScopedProviderKey(cursor, scope)
    if key and not historyCursorPartial and not IsForeignProfileSnapshot(cursor) then
        local value, valid = Providers.CaptureOne(key, false, true)
        if valid and type(value) == "table" then
            local roots, covered = Providers.CoveredRoots(key, value)
            if covered and SameProviderRoots(cursor._msuf2HistoryOwners, key, roots) then
                local changes = ScopedDiff("externalProviders", key, cursor.externalProviders[key], value, false)
                if changes then
                    if #changes > 0 then ApplyChanges(cursor, changes, "after") end
                    return
                end
            end
        end
    end
    local drift = ProfileDiff(cursor, SnapshotDB(true))
    if drift then
        ApplyChanges(cursor, drift, "after")
        historyCursorPartial = false
    end
end
local function PushScopedProviderHistory(label, source, before, providerKey)
    return CommitScopedDiff(label, source, before, ScopedChanges(before, nil, providerKey))
end
local function ScopedHistoryRoot(before, scope)
    if type(scope) ~= "string" or type(before) ~= "table" or not historySessionActive
        or before ~= historySessionSnapshot then return nil end
    local root = scope:match("^([^.]+)")
    local fields, variants = MSUF.ProfileFields, MSUF.ProfileVariants
    if not root or (fields and fields.IsExternal and fields.IsExternal(root)) then return nil end
    local db = M.EnsureDB()
    if variants and variants.IsMaterialized and variants.IsMaterialized(db) then return nil end
    local cursorDB = before.profileDB
    if type(cursorDB) ~= "table" or type(cursorDB[root]) ~= "table" or type(db[root]) ~= "table" then return nil end
    return root
end
local function PushScopedHistory(label, source, before, root)
    return CommitScopedDiff(label, source, before, ScopedChanges(before, root))
end
local function PushHistory(label, source, before, after)
    if type(before)~="table" or type(after)~="table" then return false end
    if IsForeignProfileSnapshot(before) then
        RebaseHistoryToActiveProfile()
        return false
    end
    local diff = ProfileDiff(before, after)
    if not diff then
        ReportHistorySnapshotFailure()
        return false
    end
    ApplyChanges(before, diff, "after")
    local cursor = historySessionActive and historySessionSnapshot or nil
    if cursor and cursor ~= before then
        local drift = ProfileDiff(cursor, after)
        if drift then ApplyChanges(cursor, drift, "after") end
    elseif historySessionActive then
        historySessionSnapshot = before
    end
    if historySessionActive then historyCursorPartial = false end
    return RecordHistoryStep(label, source, before, diff)
end
local function RepaintActivePage(reason)
    if not UI("RepaintActivePage", reason or "history") then
        NotifyHistoryChanged(true)
    end
end
local function NormalizeHistoryUnit(unit)
    return ApplyService.NormalizeUnit(unit)
end
local HISTORY_PAGE_RESET_UNITS = {
    uf_player = "player",
    uf_target = "target",
    uf_targettarget = "targettarget",
    uf_focustarget = "focustarget",
    uf_focus = "focus",
    uf_pet = "pet",
    uf_pettarget = "pettarget",
    uf_boss = "boss",
    uf_arena = "arena",
}
M.UnitByPage = HISTORY_PAGE_RESET_UNITS
local HISTORY_PAGE_RESET_FEATURES = {
    opt_bars = "bars",
    opt_fonts = "fonts",
    opt_colors = "colors",
    opt_castbar = "castbar",
    classpower = "classpower",
    gameplay = "gameplay",
    modules = "modules",
}
local COLOR_CLASSPOWER_RUNTIME = { colors = true, playerHP = true }
local RequestHistoryAurasRuntime
local RequestHistoryGroupRuntime
local function HistoryUnitFromSource(source)
    if type(source) ~= "string" then return nil end
    local unit = source:match("^unit:([^:]+):")
    if unit then return NormalizeHistoryUnit(unit) end
    unit = source:match("^apply:unit:([^:]+):")
    if unit then return NormalizeHistoryUnit(unit) end
    unit = source:match("^edit_mode:unit:([^:]+)")
    if unit then return NormalizeHistoryUnit(unit) end
    unit = source:match("^unitPreview:([^:]+):")
    if unit then return NormalizeHistoryUnit(unit) end
    unit = source:match("^status:reset:([^:]+):")
    if unit then return NormalizeHistoryUnit(unit) end
    local pageKey = source:match("^page:reset:([^:]+)$")
    if pageKey then return NormalizeHistoryUnit(HISTORY_PAGE_RESET_UNITS[pageKey]) end
    pageKey = source:match("^([^:]+):")
    if pageKey then return NormalizeHistoryUnit(HISTORY_PAGE_RESET_UNITS[pageKey]) end
end
local function HistoryFeatureFromSource(source)
    if type(source) ~= "string" then return nil end
    local pageKey = source:match("^page:reset:([^:]+)$")
    if pageKey then return HISTORY_PAGE_RESET_FEATURES[pageKey] end
    local editCategory, editKey = source:match("^edit_mode:([^:]+):?([^:]*)")
    if editCategory == "castbar" then return "castbar", editKey end
    if editCategory == "aura" then return "auras", editKey end
    if editCategory == "gf" then return "group", editKey end
    if editCategory == "external" then return "external", editKey end
    local scope = source:match("^groupPreview:([^:]+):") or source:match("^group:([^:]+):")
    if scope then return "group", scope end
    scope = source:match("^auras:([^:]+):")
    if scope then return "auras", scope end
    if source:match("^classPowerPreview:") or source:match("^classpower:") then return "classpower" end
    pageKey = source:match("^([^:]+):")
    if not pageKey then return nil end
    if pageKey:match("^gf_") then return "group" end
    if pageKey:match("^auras3") then return "auras" end
    if pageKey == "opt_bars" then return "bars" end
    if pageKey == "opt_fonts" then return "fonts" end
    if pageKey == "opt_colors" then return "colors" end
    return HISTORY_PAGE_RESET_FEATURES[pageKey]
end
local function ApplyScopedFeatureRuntime(kind, reason, scope)
    kind = tostring(kind or "")
    reason = reason or "MSUF2_HISTORY_FEATURE"
    if kind == "external" then return true end
    if kind == "castbar" then
        return ApplyService.RequestCastbars(reason, "history") ~= false
    end
    if kind == "classpower" then
        MSUF.PublicGlobals.MSUF_ApplyModules()
        -- The player's frame recompiles too, as the Class Resource setters ask (Model_ClassPower CLASSPOWER_SOURCE_FLAGS): a detached
        -- power bar takes the class width while no class bar is live.
        ApplyService.RequestClassPowerDomains(reason, CLASSPOWER_FULL_RUNTIME, { unit = "player", history = false, preview = true,
            applyAll = false, power = true, classpower = true })
        return true
    end
    if kind == "auras" then
        return RequestHistoryAurasRuntime(reason, scope)
    end
    if kind == "group" then
        return RequestHistoryGroupRuntime(reason, scope)
    end
    if kind == "bars" then return ApplyService.RequestBars(reason, scope) ~= false end
    if kind == "fonts" then return ApplyService.RequestFonts(reason, scope) ~= false end
    if kind == "colors" then
        ApplyService.RequestColors(reason, scope)
        RequestHistoryAurasRuntime(reason, scope, true)
        -- The color request repaints only the class colors of the unit frames' texture layers.
        MSUF.PublicGlobals.MSUF_RefreshUnitTextureLayers()
        ApplyService.RequestClassPowerDomains(reason, COLOR_CLASSPOWER_RUNTIME, { preview = true, applyAll = false, classpower = true })
        return true
    end
    if kind == "gameplay" then
        if uiBridge then
            local result = UI("ApplyGameplay")
            return result ~= false
        end
        if MSUF and type(MSUF.MSUF_RequestGameplayApply) == "function" then
            local result = MSUF.MSUF_RequestGameplayApply(reason)
            return result ~= false
        end
        if MSUF and type(MSUF.MSUF_ApplyGameplayVisuals) == "function" then
            local result = MSUF.MSUF_ApplyGameplayVisuals()
            return result ~= false
        end
        return false
    end
    if kind == "modules" then
        return true, MSUF.PublicGlobals.MSUF_ApplyModules()
    end
    return false
end
-- The owners an Edit Mode step moved, as sources. Shift-selected elements move in one step, and its source names only the one
-- that was grabbed: the diff names them all. nil: the source covers the step. false: one of them has no scoped apply.
local Step = { changes = nil }
function Step.Owner(path)
    local root = path[1] == "profileDB" and path[2]
    if root == "auras3" then
        for at = 3, #path - 1 do
            if path[at] == "perUnit" then return "auras:" .. tostring(path[at + 1]) .. ":" end
        end
    elseif root == "general" then
        return MSUF.ProfileFields.UnitOwner(path[3]) and "edit_mode:castbar"
    elseif type(root) == "string" then
        if root:sub(1, 3) == "gf_" then return "edit_mode:gf:" .. root end
        return NormalizeHistoryUnit(root) == root and "edit_mode:unit:" .. root
    end
end
function Step.Target(source)
    local unit = HistoryUnitFromSource(source)
    if unit then return unit end
    local feature, scope = HistoryFeatureFromSource(source)
    if feature == "castbar" then return feature end
    return feature and feature .. ":" .. tostring(scope):gsub("^gf_", "")
end
function Step.Together(source)
    local changes = Step.changes
    if not changes or type(source) ~= "string" or source:sub(1, 10) ~= "edit_mode:" then return nil end
    local moved, known, root = {}, true, nil
    for i = 1, #changes do
        -- An external element, Blizzard's own among them, was restored with its snapshot or provider and needs no apply.
        local path = changes[i].path
        if path[1] ~= "externalEditMode" and path[1] ~= "externalProviders" and path[1] ~= "syncLocal" and path[3] ~= "blizzardEditModeSnapshot" then
            local owner = Step.Owner(path)
            if not owner and root ~= path[2] then root = root == nil and path[2] end
            known = owner and known
            owner = owner or "other"
            if not moved[owner] then moved[owner], moved[#moved + 1] = true, owner end
        end
    end
    if #moved == 0 then return nil end
    if #moved == 1 then
        -- The grabbed element can be one that only rode along, or an external one: then another owner moved.
        local target = Step.Target(source)
        if not target or target == Step.Target(moved[1]) then return nil end
        -- Settings without an owner of their own belong to the source only inside its own root.
        if not known and (target == "castbar" and root == "general" or target:sub(1, 6) == "auras:" and root == "auras3") then
            return nil
        end
    end
    return known and moved or false
end
function Step.ApplyOwner(reason, source)
    if source == "classpower:playerPowerSource" then
        MSUF.PublicGlobals.MSUF_ApplyModules()
        _G.MSUF_ClassPower_Apply(CLASSPOWER_FULL_RUNTIME)
        UI("RefreshUnitPreview", reason)
        UI("RefreshPlayerPowerSource")
        return true
    end
    local unit = HistoryUnitFromSource(source)
    local applyReason = reason or "MSUF2_HISTORY_UNIT"
    if unit then
        if unit == "player" and source == "page:reset:uf_player" then
            ApplyScopedFeatureRuntime("classpower", applyReason)
        end
        local opts = {
            history = false,
            preview = true,
            text = true,
            power = true,
            castbar = true,
            auras = true,
            classpowerApplied = unit == "player" and source == "page:reset:uf_player",
        }
        return RequestHistoryApply("RequestUnitDomains", unit, applyReason, opts) ~= false
    end
    local feature, scope = HistoryFeatureFromSource(source)
    if feature then return ApplyScopedFeatureRuntime(feature, applyReason, scope) end
    return false
end
function Step.Apply(reason, source)
    local together = Step.Together(source)
    if together == nil then return Step.ApplyOwner(reason, source) end
    if together == false then return false end
    for i = 1, #together do
        if not Step.ApplyOwner(reason, together[i]) then return false end
    end
    return true
end
RequestHistoryAurasRuntime = function(reason, scope, visuals)
    if visuals then
        ApplyService.RequestAuraFonts(scope or "shared", reason or "MSUF2_HISTORY_AURAS")
    else
        ApplyService.RequestAuras(scope or "shared", reason or "MSUF2_HISTORY_AURAS")
    end
    return true
end
RequestHistoryGroupRuntime = function(reason, kind)
    kind = kind and tostring(kind) or nil
    if kind == "gf_party" then kind = "party" end
    if kind == "gf_raid" then kind = "raid" end
    if kind == "gf_mythicraid" then kind = "mythicraid" end
    if kind == "gf_priority" then kind = "priority" end
    if kind and kind ~= "party" and kind ~= "raid" and kind ~= "mythicraid" and kind ~= "priority" then kind = nil end
    if kind then
        ApplyService.RequestGroup(kind, "reset", reason or "MSUF2_HISTORY_GROUP")
    else
        ApplyService.RequestGroupReset(reason or "MSUF2_HISTORY_GROUP")
    end
    return true
end
local function FlushApplyServiceNow()
    ApplyService.Flush()
    return true
end
local FOCUS_INTERRUPT_SETTINGS = { "enableFocusKickIcon", "focusKickShowCastbar", "focusKickIconShape", "focusKickIconWidth",
    "focusKickIconHeight", "focusKickIconAnchor", "focusKickIconOffsetX", "focusKickIconOffsetY", "focusKickTextSize" }
-- Settings of general, or of the root an entry names.
local SETTER_ONLY_SETTINGS = {
    msufUiScale = { "MSUF_ApplyMsufScale", "scale" },
    showMinimapIcon = { "MSUF_SetMinimapIconEnabled", "enabled" },
    showGameMenuButton = { "MSUF_SetGameMenuButtonEnabled", "enabled" },
    playTargetSelectLostSounds = { "MSUF_TargetSoundDriver_ApplySetting" },
    playerResourcePingEnabled = { "MSUF_RefreshPlayerResourcePing" },
    versionCheckEnabled = { "MSUF_ApplyModules" },
    nsrtNicknameIntegration = { "MSUF_NSRTNicknames_ApplySetting" },
    grid2EditModeIntegration = { "MSUF_Grid2EditMode_SetEnabled", "enabled" },
    detailsEditModeIntegration = { "MSUF_DetailsEditMode_SetEnabled", "enabled" },
    dominosEditModeIntegration = { "MSUF_DominosEditMode_SetEnabled", "enabled" },
    dandersEditModeIntegration = { "MSUF_DandersEditMode_SetEnabled", "enabled" },
    unitTooltipMode = { apply = function() MSUF.Tooltips.Refresh() end },
    numberAbbrevStyle = { apply = function() MSUF.NumberFormat.Refresh() end },
    mapkoSkinMenus = { apply = function() if MSUF.MenuSkin then MSUF.MenuSkin.Refresh() end end },
    -- One value for every frame, listed on the page of one unit: the scoped restore refreshes that unit only.
    statusIconsUseMidnightStyle = { "MSUF_RequestStatusIconsRefreshForCurrent" },
    anchorToCooldown = { "MSUF_ForceReanchorAllUnitFrames_Once" },
    cooldownAnchorPosition = { "MSUF_ForceReanchorAllUnitFrames_Once" },
    cooldownAnchorLayoutY = { "MSUF_ForceReanchorAllUnitFrames_Once" },
}
-- The class resources draw their copy on the Target frame: a restore of that frame does not reach it.
local TARGET_RESOURCE = { root = "bars", apply = function() _G.MSUF_ClassPower_Apply(CLASSPOWER_FULL_RUNTIME) end }
for _, key in ipairs({ "showTargetClassPower", "targetClassPowerWidth", "targetClassPowerHeight", "targetClassPowerOffsetX",
    "targetClassPowerOffsetY" }) do
    SETTER_ONLY_SETTINGS[key] = TARGET_RESOURCE
end
if MSUF.Client.SupportsEllesmereEditMode then
    SETTER_ONLY_SETTINGS.ellesmereEditModeIntegration = { "MSUF_EllesmereEditMode_SetEnabled", "enabled" }
end
if MSUF.Client.SupportsBlizzardEditMode then
    SETTER_ONLY_SETTINGS.blizzardEditModeIntegration = { "MSUF_BlizzardEditMode_SetEnabled", "enabled" }
end
-- Called without a value they follow the saved switch and turn off only what MSUF turned on.
if MSUF.TooltipSpellIDs then
    SETTER_ONLY_SETTINGS.tooltipShowAuraSpellIDs = { apply = MSUF.TooltipSpellIDs.Apply }
    SETTER_ONLY_SETTINGS.tooltipShowAuraCasterNames = { apply = MSUF.TooltipSpellIDs.ApplyCasterNames }
end
local CASTBAR_HISTORY_UNITS = { "player", "target", "focus", "boss", "arena" }
-- The apply flag that repaints a bar or font setting whose readers keep their own copy.
local settingRecords
local function BarHistoryFlag(key, scope)
    if type(key) ~= "string" then return end
    if scope == "gf_priority" and MSUF.GF.IsPriorityAppearanceKey(key) then return "priorityAppearance" end
    settingRecords = settingRecords or MSUF.ProfileFields.SettingRecords()
    local record = settingRecords[key]
    if record then return record.repaint or scope == "general" and record.repaintShared or nil end
end
local function CaptureRuntimeSettings(db, values)
    values.castbarBackends, values.barSettings, values.shortenNames = {}, {}, db.shortenNames
    local backend = MSUF.Castbars.Backend
    for _, unit in ipairs(CASTBAR_HISTORY_UNITS) do
        values.castbarBackends[unit] = backend.Resolve(unit, db.general)
    end
    values.playerCastbarForceOff = backend.IsForceOff("player", db.general)
    for scope, config in pairs(db) do
        if type(config) == "table" then
            local fields
            for key, value in pairs(config) do
                if key == "barStyle" or BarHistoryFlag(key, scope) then
                    fields = fields or {}
                    fields[key] = type(value) == "table" and DeepCopy(value) or value
                end
            end
            if fields then values.barSettings[scope] = fields end
        end
    end
end
local function ResyncRuntimeSettings(db, before)
    local backend, castbarsQueued = MSUF.Castbars.Backend, false
    local forceOffChanged = before.playerCastbarForceOff ~= backend.IsForceOff("player", db.general)
    for _, unit in ipairs(CASTBAR_HISTORY_UNITS) do
        if before.castbarBackends[unit] ~= backend.Resolve(unit, db.general) or (unit == "player" and forceOffChanged) then
            ApplyService.RequestCastbarUnit(unit, "MSUF2_HISTORY_BACKEND", "history")
            castbarsQueued = true
        end
    end
    local flags = { preview = true, applyAll = false, notify = false }
    local changed, divisions, pinned = false, nil, false
    local function Compare(scope, fields, other)
        -- A frame draws only the values it owns. A choice equal to the value it already stores changes just its mark in barStyle,
        -- and the switch for the whole frame turns every stored value on or off.
        if type(fields.barStyle) == "table" then Compare(scope, fields.barStyle, other and other.barStyle) end
        local switched = fields.hlOverride ~= (other and other.hlOverride)
        for key, value in pairs(fields) do
            local flag = BarHistoryFlag(key, scope)
            if flag and (switched or not DeepEqual(value, other and other[key])) then
                if flag == "priorityAppearance" then
                    pinned = true
                elseif flag == "healthDivisions" then
                    divisions = divisions and divisions ~= scope and "*" or scope
                else
                    flags[flag], changed = true, true
                end
            end
        end
    end
    for scope, fields in pairs(before.barSettings) do Compare(scope, fields, db[scope]) end
    for scope, config in pairs(db) do
        if type(config) == "table" then Compare(scope, config, before.barSettings[scope]) end
    end
    if db.shortenNames ~= before.shortenNames then flags.fonts, changed = true, true end
    -- Undo bypasses the dropdown. Reapply the same unit masks and decorator state.
    if divisions then MSUF.RoundedSurfaceKit.RefreshHealthDivisions(divisions) end
    if pinned then MSUF.GF.RefreshPriorityAppearance() end
    if changed then ApplyService.RequestGeneralDomains("MSUF2_HISTORY_BAR_SETTINGS", flags) end
    return castbarsQueued
end
local function BlizzardAuraSettings(db)
    local shared = type(db.auras3) == "table" and db.auras3.shared
    if type(shared) == "table" then
        return shared.hideBlizzardAuraFrames, shared.hideBlizzardBuffFrame, shared.hideBlizzardDebuffFrame
    end
end
local function CaptureSetterOnlySettings()
    local db, values = M.EnsureDB(), {}
    local g = db and db.general
    if type(g) ~= "table" then return values end
    for key, entry in pairs(SETTER_ONLY_SETTINGS) do values[key] = db[entry.root or "general"][key] end
    for _, key in ipairs(FOCUS_INTERRUPT_SETTINGS) do values[key] = g[key] end
    values.showFocusCastTime = g.showFocusCastTime ~= false
    for _, key in pairs(MSUF.Castbars.KickReadyUnits.ShowKey) do values[key] = g[key] == true end
    values.kickReadyShowNameplates = g.kickReadyShowNameplates == true
    values.hideBlizzardAuraFrames, values.hideBlizzardBuffFrame, values.hideBlizzardDebuffFrame = BlizzardAuraSettings(db)
    values.menu = UI("CaptureMenuSettings", g)
    values.menuLook = UI("CaptureMenuLook", g)
    values.groupProviders = UI("CaptureGroupProviders")
    if MSUF.SwingTimer then values.swingTimers = DeepCopy(db.swingTimers) end
    values.timerBars = MSUF.TimerBars.GetEnabled()
    CaptureRuntimeSettings(db, values)
    return values
end
local function ResyncSetterOnlySettings(before, source, resetKind, fullCastbarApply)
    local db = M.EnsureDB()
    local g = db and db.general
    if type(g) ~= "table" or type(before) ~= "table" then return end
    UI("ResyncMenuSettings", before.menu, g)
    UI("ResyncGroupProviders", before.groupProviders)
    if MSUF.SwingTimer and not DeepEqual(db.swingTimers, before.swingTimers) then
        MSUF.SwingTimer.RefreshSettings()
    end
    -- The timer bars only listen for config changes while one is on: the first one back on starts them here.
    if before.timerBars == false and MSUF.TimerBars.GetEnabled() then MSUF.TimerBars.Apply() end
    local castbarsQueued = before.castbarBackends and ResyncRuntimeSettings(db, before)
    -- Backend changes and castbar history already refresh these settings through the castbar bridge.
    local focusChanged = false
    for _, key in ipairs(FOCUS_INTERRUPT_SETTINGS) do focusChanged = focusChanged or before[key] ~= g[key] end
    local readinessChanged = before.kickReadyShowNameplates ~= (g.kickReadyShowNameplates == true)
    for _, key in pairs(MSUF.Castbars.KickReadyUnits.ShowKey) do
        if before[key] ~= (g[key] == true) then readinessChanged = true break end
    end
    local focusTime = g.showFocusCastTime ~= false
    local syncTime = before.showFocusCastTime ~= focusTime and not focusChanged and MSUF.Castbars.FocusKick.FocusKick_IsPreviewEnabled()
    local interruptsChanged = focusChanged or readinessChanged
    local viaBridge = castbarsQueued or ((interruptsChanged or syncTime) and not fullCastbarApply
        and HistoryFeatureFromSource(source) == "castbar")
    if syncTime and not viaBridge then MSUF.Castbars.FocusKick.FocusKick_SyncPreview(focusTime) end
    if interruptsChanged and not viaBridge then
        -- A unit castbar apply only updates its look. The interrupt listeners follow their switches here.
        if focusChanged then MSUF.Castbars.FocusKick.UpdateFocusKickIconOptions() end
        if resetKind == "frameDefaults" or fullCastbarApply then
            -- The full castbar appearance pass notifies consumers after applying the new look.
            MSUF.Castbars.KickReady.RefreshEngine()
        elseif resetKind ~= "castbar" then
            ApplyService.PublishInterruptSettings(true)
        end
    end
    local all, buffs, debuffs = BlizzardAuraSettings(db)
    if all ~= before.hideBlizzardAuraFrames or buffs ~= before.hideBlizzardBuffFrame or debuffs ~= before.hideBlizzardDebuffFrame then
        local uf = MSUF.UF
        if uf and uf.ApplyBlizzardAuraVisibility then uf.ApplyBlizzardAuraVisibility() end
    end
    local called = {}
    for key, entry in pairs(SETTER_ONLY_SETTINGS) do
        local value = db[entry.root or "general"][key]
        if value ~= before[key] then
            local setter = entry.apply or MSUF.Require(entry[1], "State/MSUF_History.lua")
            if entry[2] == "scale" then
                setter(tonumber(value) or 1)
            elseif entry[2] == "enabled" then
                setter(value ~= false)
            elseif not called[setter] then
                called[setter] = true
                setter()
            end
        end
    end
    -- After the setters: the MapkoSkin switch is one of them and applies without a reload.
    UI("ResyncMenuLook", before.menuLook, g)
end
local function RestoreHistoryProfile(activeDB, profileDB, reason, excluded, markOrder)
    if MSUF.ProfileVariants then MSUF.ProfileVariants.Restore(false) end
    if MSUF.ProfileFields and MSUF.ProfileFields.RestoreExternal then
        local restored=MSUF.ProfileFields.RestoreExternal(activeDB,profileDB,excluded)
        if not restored then
            if MSUF.ProfileVariants then MSUF.ProfileVariants.ResolveCurrent() end
            return false
        end
        local owned = {}
        for key, value in pairs(profileDB) do owned[key] = value end
        profileDB = MSUF.ProfileFields.StripExternal(owned)
    end
    local live, saved = activeDB.general, profileDB.general
    if type(live) == "table" and type(saved) == "table" then
        for key in pairs(LIVE_GENERAL_KEYS) do saved[key] = live[key] end
        local button, savedButton = live.minimapIconDB, saved.minimapIconDB
        if type(button) == "table" then
            if type(savedButton) == "table" then
                savedButton.minimapPos = button.minimapPos
            elseif button.minimapPos ~= nil then
                saved.minimapIconDB = { minimapPos = button.minimapPos }
            end
        elseif type(savedButton) == "table" then
            savedButton.minimapPos = nil
        end
    end
    DeepReplace(activeDB, profileDB)
    MSUF.ProfileSync.RestoreMarkOrder(markOrder, activeDB)
    MSUF.Castbars.Config.Invalidate()
    if MSUF.ProfileVariants then MSUF.ProfileVariants.ResolveCurrent() end
    if MSUF.ProfileFields and MSUF.ProfileFields.ApplyExternal then MSUF.ProfileFields.ApplyExternal(reason) end
    return true
end
local function RestoreHistoryState(snapshot, reason, source, restoreAll, elements)
    local profileDB = HistoryProfileDB(snapshot)
    local plan = Providers.Prepare(snapshot)
    if not plan or type(profileDB) ~= "table"
        or not RestoreHistoryProfile(M.EnsureDB(), profileDB, reason or "MSUF2_HISTORY", plan.roots, snapshot.resourceMarkOrder) then
        return false
    end
    MSUF.ProfileSync.RestoreLocal(snapshot.syncLocal)
    RestoreProfileRouting(snapshot)
    local externalAPI = MSUF.EditModeAPI
    local restored = true
    if externalAPI and snapshot.externalEditMode and elements ~= false then
        restored = externalAPI._RestoreHistorySnapshot(snapshot.externalEditMode, reason or "history", elements) ~= false
        if not restored and not restoreAll then return false end
    end
    return Providers.Restore(snapshot, reason, source, restoreAll, plan) and restored
end
local function RestoreHistorySnapshot(snapshot, reason, source, restoreAll, elements)
    local profileDB = HistoryProfileDB(snapshot)
    local activeDB = M.EnsureDB()
    local activeGeneral = activeDB and activeDB.general
    local activeUi = type(activeGeneral) == "table" and activeGeneral.UIScale
    local restoredGeneral = profileDB.general
    local restoredUi = type(restoredGeneral) == "table" and restoredGeneral.UIScale
    local wasEnabled = type(activeUi) == "table" and activeUi.Enabled == true
    local willEnable = type(restoredUi) == "table" and restoredUi.Enabled == true
    local scaleChanged = wasEnabled ~= willEnable
        or (willEnable and tonumber(activeUi.Scale) ~= tonumber(restoredUi.Scale))
    local setterOnly = CaptureSetterOnlySettings()
    if not RestoreHistoryState(snapshot, reason, source, restoreAll, elements) then return false end
    if scaleChanged and type(_G.MSUF_ApplyCurrentProfileGlobalUiScale) == "function" then
        _G.MSUF_ApplyCurrentProfileGlobalUiScale()
    end
    local scoped = Step.Apply(reason, source)
    ResyncSetterOnlySettings(setterOnly, source, nil, not scoped)
    if scoped then
        FlushApplyServiceNow()
        M.MarkMenuDataDirty(reason or "history")
        RepaintActivePage(reason)
        MSUF.PublicGlobals.MSUF_EM_RefreshAfterHistoryRestore(reason or "MSUF2_HISTORY", source)
        return true
    end
    RequestHistoryApply("RequestGeneralDomains", reason or "MSUF2_HISTORY", {
        history = false, preview = true, alpha = true, castbar = true,
        -- A session revert (no source) and the All frames reset also bring the shared font back.
        fonts = source == nil or source == "page:reset:frame_defaults",
    })
    if MSUF and type(MSUF.MSUF_RequestGameplayApply) == "function" then
        MSUF.MSUF_RequestGameplayApply()
    elseif MSUF and type(MSUF.MSUF_ApplyGameplayVisuals) == "function" then
        MSUF.MSUF_ApplyGameplayVisuals()
    end
    UI("ApplyMenuScale")
    RequestHistoryAurasRuntime(reason or "MSUF2_HISTORY_AURAS")
    ApplyService.RequestClassPowerDomains("MSUF2_HISTORY_CLASSPOWER", CLASSPOWER_FULL_RUNTIME, {
        preview = false,
        applyAll = false,
        classpower = true,
    })
    RequestHistoryGroupRuntime(reason or "MSUF2_HISTORY_GROUP")
    FlushApplyServiceNow()
    MSUF.PublicGlobals.MSUF_ApplySpecProfileIfEnabled("MSUF2_HISTORY_PROFILE_ROUTING")
    UI("ApplyLocaleSelection")
    M.MarkMenuDataDirty(reason or "history")
    RepaintActivePage(reason)
    MSUF.PublicGlobals.MSUF_EM_RefreshAfterHistoryRestore(reason or "MSUF2_HISTORY", source)
    return true
end
-- Apply and roll back the same owners. An unrelated element can be
-- unavailable outside its editor and must not veto an ordinary menu Undo.
local function ChangedElements(changes)
    if not changes then return changes end
    local keys
    for i = 1, #changes do
        local path = changes[i].path
        if path[1] == "externalEditMode" and path[3] then
            keys = keys or {}
            keys[path[3]] = true
        end
    end
    return keys or false
end
local function RunHistoryRestore(snapshot, reason, source, restore, changes)
    if type(snapshot) ~= "table" then return false end
    if IsForeignProfileSnapshot(snapshot) then return false, "profile_mismatch" end
    historyRestoring = true
    local elements = ChangedElements(changes)
    Step.changes = changes
    local ok, why = Providers.Transaction(snapshot, reason, source, SnapshotDB, restore, elements)
    historyRestoring, Step.changes = false, nil
    NoteWrite()
    if why == "history_snapshot_failed" then MSUF.Chat("warn", "The settings could not be restored; the history entry was kept.") end
    return ok, why
end
-- A whole-profile snapshot pair with no menu caller: the history contract smokes (core and Suite)
-- capture and restore through it. The menu itself goes through Undo and Redo.
function M.CaptureGuidedTourRestorePoint()
    if IsConfigCombatLocked() then return nil end
    local snapshot = SnapshotDB()
    if not snapshot then return nil end
    guidedProfile = snapshotProfiles[snapshot]
    snapshot._msuf2GuidedProfileName = guidedProfile.name
    snapshot._msuf2GuidedGeneration = guidedProfile.generation
    return snapshot
end
function M.RestoreGuidedTourRestorePoint(snapshot)
    if IsConfigCombatLocked() then return false end
    -- A copied provider payload has no weak-key stamp. Its source binding
    -- must still be current, even if a replacement has the same name.
    if type(snapshot) ~= "table" or not MSUF.ProfileRuntime.IsCurrentIdentity(guidedProfile)
        or snapshot._msuf2GuidedProfileName ~= guidedProfile.name or snapshot._msuf2GuidedGeneration ~= guidedProfile.generation then
        return false, "profile_mismatch"
    end
    snapshotProfiles[snapshot] = snapshotProfiles[snapshot] or guidedProfile
    SettleHistoryCursor()
    local ok, why = RunHistoryRestore(snapshot, "MSUF2_GUIDED_TOUR_RESTORE", "guided_tour:restore_point", RestoreHistorySnapshot)
    if ok and historySessionActive then SyncHistoryCursor() end
    return ok, why
end
function M.IsHistoryCapturing()
    return HistoryBusy()
end
-- True while saved values can change without moving the write stamp: inside a history callback or a restore, and in a
-- transaction whose owner writes on its own (a preview drag). A transaction of bound controls announces every write.
function M.IsHistoryWriteOpen()
    HealLeakedHistoryDepth()
    return historyDepth > 0 or historyRestoring or (historyTransaction ~= nil and historyTransaction.announced ~= true)
end
-- Keep the original cursor when the first capture after combat fails. The
-- next explicit action retries it, without scheduling any background work.
local function FinishPendingHistory(warn)
    if deferredHistoryCommit then M.FlushDeferredHistory() end
    if not deferredHistoryCommit and SettleHistoryCursor() ~= false then return true end
    if warn then MSUF.Chat("warn", "The settings could not be restored; the history entry was kept.") end
    return false
end
-- Before a write that gets no step of its own: a typed command, the answer to a question. The step that is open (a color still
-- being picked) and one that combat left unfinished end here, so neither takes the write along.
-- SyncExternalHistoryState() after the write gives the history the new values.
function M.PrepareExternalWrite()
    if historyTransaction then M.CommitHistoryTransaction() end
    return FinishPendingHistory()
end
function M.CaptureHistory(label, source, fn, scope)
    if type(fn) ~= "function" then return nil end
    if M.BlockCombatAction() then return false end
    if historyTransaction and historyTransaction.preparedNudge == true and historyDepth == 0
        and historyTransaction.source ~= source then M.CommitHistoryTransaction() end
    -- The stamp moves before fn and after it: inside a bound control's transaction a paint during fn trusts the stamp, and
    -- an fn that raises never reaches the move after it.
    NoteWrite()
    if HistoryBusy() then
        local result = fn()
        NoteWrite()
        if result ~= false then
            local tx = historyTransaction
            if tx then
                tx.dirty = true
                -- A second target of one picker can save under another root: from then on the step is the whole profile's.
                if tx.scope and scope ~= tx.scope and (not scope or scope:match("^[^.]+") ~= tx.scope:match("^[^.]+")) then
                    tx.scope = nil
                end
            elseif M.MarkMenuDataDirty then
                M.MarkMenuDataDirty("history")
            end
        end
        return result
    end
    -- The menu can remain visible after a failed opening capture. Finish
    -- its older drag before taking the baseline for this action.
    if deferredHistoryCommit then M.FlushDeferredHistory() end
    local root = scope and ScopedHistoryRoot(historySessionSnapshot, scope)
    local providerKey = not root and scope and ScopedProviderKey(historySessionSnapshot, scope)
    local ready = root or providerKey or SettleHistoryCursor() ~= false
    local before = not deferredHistoryCommit and ready and CurrentHistorySnapshot()
    local snapshotted = type(before) == "table"
    if not snapshotted then ReportHistorySnapshotFailure() end
    EnterHistoryDepth()
    local result = fn()
    LeaveHistoryDepth()
    NoteWrite()
    if result == false then return result end
    local pushed = false
    if snapshotted then
        root = root and ScopedHistoryRoot(before, scope)
        providerKey = not root and providerKey and ScopedProviderKey(before, scope)
        if root then
            pushed = PushScopedHistory(label, source, before, root)
        elseif providerKey then
            pushed = PushScopedProviderHistory(label, source, before, providerKey)
        end
        if pushed == nil or (not root and not providerKey) then
            local after = SnapshotDB(true)
            if type(after) ~= "table" then ReportHistorySnapshotFailure() end
            pushed = PushHistory(label, source, before, after)
        end
    end
    if MSUF.ProfileVariants then MSUF.ProfileVariants.RequestApply("PROFILE_VARIANT_SETTING") end
    if (pushed or not snapshotted) and M.MarkMenuDataDirty then M.MarkMenuDataDirty("history") end
    return result
end
function M.RunWithHistory(label, source, fn, scope)
    if M.CaptureHistory and not (M.IsHistoryCapturing and M.IsHistoryCapturing()) then return M.CaptureHistory(label, source, fn, scope) end
    return type(fn) == "function" and fn() or nil
end
function M.SetAdvancedValue(tbl, key, value, apply)
    if not tbl or tbl[key] == value then return end
    local function Write()
        if tbl[key] == value then return false end
        tbl[key] = value
        local popup = MSUF.EditModeController and MSUF.EditModeController.PositionPopup
        if popup then popup.Sync() end
        if apply then apply() end
        return true
    end
    return M.RunWithHistory(tostring(key), "advanced:" .. tostring(key), Write)
end
local function CopyStack(stack)
    local copy = {}
    for i = 1, #stack do copy[i] = stack[i] end
    return copy
end
local function RestoreStack(stack, saved)
    WipeTable(stack)
    for i = 1, #(saved or {}) do stack[i] = saved[i] end
end
local function DeferHistoryCommit(label, source, before)
    if type(before) ~= "table" then return false end
    if deferredHistoryCommit then return true end
    deferredHistoryCommit = {
        label = label or "Menu change",
        source = source or "external:change",
        before = before,
    }
    return true
end
function M.FlushDeferredHistory(afterSnapshot)
    if IsConfigCombatLocked() or not deferredHistoryCommit then return false end
    local pending = deferredHistoryCommit
    local external = pending.before.externalEditMode
    afterSnapshot = type(afterSnapshot) == "table" and afterSnapshot or SnapshotDB(true, external and external.elements)
    if not afterSnapshot then
        ReportHistorySnapshotFailure()
        return false
    end
    deferredHistoryCommit = nil
    AlignPendingProviders(pending.before, afterSnapshot)
    local pushed = PushHistory(pending.label, pending.source, pending.before, afterSnapshot)
    if pushed and M.MarkMenuDataDirty then M.MarkMenuDataDirty("history") end
    return pushed, afterSnapshot
end
local function IsCurrentPreparedHistory(prepared)
    return type(prepared) == "table" and prepared._msuf2PreparedHistory == true and not IsForeignProfileSnapshot(prepared.before)
end
function M.DeferPreparedHistory(prepared)
    if historyRestoring or not IsCurrentPreparedHistory(prepared) then return false end
    return DeferHistoryCommit(prepared.label, prepared.source, prepared.before)
end
function M.StartHistorySession(surface)
    if IsConfigCombatLocked() then return false end
    if IsForeignProfileSnapshot(historySessionBaseSnapshot) then RebaseHistoryToActiveProfile() end
    surface = tostring(surface or "menu")
    if historySurfaces[surface] then
        M.FlushDeferredHistory()
        return not deferredHistoryCommit
    end
    -- Entry is not an edit. Seed before settling a pending menu step,
    -- otherwise it would record the whole registry as its own change.
    if surface == "edit_mode" and historySessionActive and historySessionSnapshot then
        historySessionSnapshot.externalEditMode = CaptureExternal(EditedElements())
    end
    if not historySessionActive then
        HealLeakedHistoryDepth()
        historyRestoring = false
    end
    if not FinishPendingHistory() then return false end
    local fresh = not historySessionActive
    if fresh then
        historyCursorPartial = false
        historySessionSnapshot = SnapshotDB()
        if not historySessionSnapshot then
            -- Do not create an unstamped marker. Edit Mode can use its local
            -- profile fallback and a later entry can retry the full capture.
            ReportHistorySnapshotFailure()
            return false
        end
    end
    local undo, redo = EnsureHistoryStacks()
    historySurfaces[surface] = true
    historySurfaceCount = historySurfaceCount + 1
    historySurfaceMarkers[surface] = {
        undo = CopyStack(undo),
        redo = CopyStack(redo),
        point = NewHistoryPoint(),
    }
    if fresh then
        historySessionActive = true
        historySessionBaseSnapshot = historySessionBaseSnapshot or NewHistoryPoint()
        RefreshSessionDirty()
    end
    NotifyHistoryChanged()
    return true
end
function M.EndHistorySession(surface)
    local combatLocked = IsConfigCombatLocked()
    surface = tostring(surface or "menu")
    if historyTransaction then
        local txSurface = type(historyTransaction.source) == "string" and historyTransaction.source:match("^edit_mode:")
            and "edit_mode" or "menu"
        if txSurface == surface or historySurfaceCount <= 1 then M.CommitHistoryTransaction() end
    end
    if historySurfaces[surface] then
        historySurfaces[surface] = nil
        historySurfaceMarkers[surface] = nil
        historySurfaceCount = math.max(0, historySurfaceCount - 1)
    end
    if historySurfaceCount == 0 then
        SettleHistoryCursor()
        historySessionActive = false
        if not historyCursorPartial then historySessionSnapshot = nil end
    elseif surface == "edit_mode" and not combatLocked and historySessionSnapshot then
        -- Match the menu capture without calling owners during teardown.
        local external, keys = historySessionSnapshot.externalEditMode, EditedElements()
        if external and keys then
            for key in pairs(external.elements) do
                if not keys[key] then external.elements[key] = nil end
            end
        else
            historySessionSnapshot.externalEditMode = nil
        end
    end
    if combatLocked then
        CancelQueuedMenuRefresh()
    else
        NotifyHistoryChanged()
    end
    return true
end
local function MissingHistoryOwner(cursor, path)
    if path[1] == "externalProviders" and path[2] then return not Providers.ResolveKey(path[2]) end
    if path[1] ~= "externalEditMode" or not path[3] then return false end
    local external = cursor.externalEditMode
    return not external or not external.elements[path[3]]
end
local function RewindCursorToPoint(point)
    if not FinishPendingHistory(true) then return nil end
    local cursor = CurrentHistorySnapshot()
    if type(cursor) ~= "table" then return nil end
    SyncHistoryCursor()
    local changes, replaced = PointChanges(point.tree, 0, {}, {}), {}
    -- A bulk reset can still restore every available owner. Never manufacture
    -- a record from a single changed field for an element that has gone away.
    local kept, skipped = 0
    for i = 1, #changes do
        if MissingHistoryOwner(cursor, changes[i].path) then
            skipped = skipped or {}
            skipped[#skipped + 1] = changes[i]
        else
            kept = kept + 1
            changes[kept] = changes[i]
        end
    end
    for i = #changes, kept + 1, -1 do changes[i] = nil end
    ApplyChanges(cursor, changes, "before", replaced)
    return cursor, changes, replaced, skipped
end
local function ReturnedElements(skipped)
    -- Restoring a provider can bring its elements back. Give those elements
    -- one pass, without replaying the profile or its providers a second time.
    local keys = ChangedElements(skipped)
    if not keys then return skipped end
    local live = CaptureExternal(keys)
    if not live then return skipped end
    local returned, missing = {}, {}
    for i = 1, #skipped do
        local change = skipped[i]
        local path = change.path
        local key = path[1] == "externalEditMode" and path[3]
        if key and live.elements[key] then
            returned[#returned + 1] = change
        else
            missing[#missing + 1] = change
        end
    end
    if #returned == 0 then return skipped end
    return #missing > 0 and missing or nil, live, returned
end
local function RestoreBulk(cursor, reason, source, restore, changes, skipped, discardExternal)
    local restoreChanges = changes
    if discardExternal then restoreChanges = false end
    if not skipped then return RunHistoryRestore(cursor, reason, source, restore, restoreChanges) end
    local rollback, keys
    local function RestoreWithRejoin(snapshot, why, origin, restoreAll, elements)
        -- A returning element was absent from the transaction's initial capture.
        -- Roll it back before its provider goes away again.
        local rolledBack = not rollback or MSUF.EditModeAPI._RestoreHistorySnapshot(rollback, why, keys)
        if not restore(snapshot, why, origin, restoreAll, elements) then return false end
        if restoreAll then return rolledBack end
        local live, returned
        skipped, live, returned = ReturnedElements(skipped)
        if not returned then return true end
        keys = ChangedElements(returned)
        if not discardExternal then rollback = DeepCopy(live) end
        ApplyChanges({ externalEditMode = live }, returned, "before")
        if not discardExternal and not MSUF.EditModeAPI._RestoreHistorySnapshot(live, why, keys) then return false end
        if not cursor.externalEditMode then cursor.externalEditMode = live end
        for key in pairs(keys) do cursor.externalEditMode.elements[key] = live.elements[key] end
        return true
    end
    local ok, why = RunHistoryRestore(cursor, reason, source, RestoreWithRejoin, restoreChanges)
    return ok, why, skipped
end
local function ForgetSkippedDiscard(skipped)
    -- Only forget the leaf if it was still at the session baseline on entry.
    -- Older edits to the same owner must survive a later editor's discard.
    local base = historySessionBaseSnapshot
    for i = 1, #skipped do
        local path, node = skipped[i].path, base and base.tree
        for j = 1, #path - 1 do node = node and node.kids and node.kids[path[j]] end
        local leaf = node and node.kids and node.kids[path[#path]]
        if leaf and leaf.saved and DeepEqual(leaf.value, skipped[i].before) then node.kids[path[#path]] = nil end
    end
end
function M.CancelHistorySurface(surface, restoreState, discardExternal)
    if IsConfigCombatLocked() then return false end
    surface = tostring(surface or "menu")
    local marker = historySurfaceMarkers[surface]
    if not marker then return false end
    if IsForeignProfileSnapshot(marker.point) then
        RebaseHistoryToActiveProfile()
        return false
    end
    if historyTransaction then M.CancelHistoryTransaction() end
    local discarded, skipped
    if restoreState == true then
        local cursor, changes, replaced, missing = RewindCursorToPoint(marker.point)
        skipped = missing
        if not cursor then return false end
        local setterOnly = CaptureSetterOnlySettings()
        -- Native Edit Mode already discards its external session at teardown.
        -- Let it restore each owner once, independently of the profile transaction.
        local ok, why
        ok, why, skipped = RestoreBulk(cursor, "MSUF2_HISTORY_CANCEL_SURFACE", surface, RestoreHistoryState, changes, skipped, discardExternal)
        if not ok then
            RevertChanges(cursor, changes, replaced, "before")
            return false, why
        end
        ResyncSetterOnlySettings(setterOnly)
        if skipped then ForgetSkippedDiscard(skipped) end
        -- Listeners can register elements and resync the cursor between
        -- teardown and EndSession. Keep the approved discard targets private.
        if discardExternal then discarded = DeepCopy(cursor.externalEditMode) end
        marker.point.tree = {}
        historySessionChanges = marker.point.changes
        if historySessionBaseSnapshot then historySessionBaseSnapshot.dropped = marker.point.dropped end
    else
        SyncHistoryCursor()
    end
    local undo, redo = EnsureHistoryStacks()
    RestoreStack(undo, marker.undo)
    RestoreStack(redo, marker.redo)
    RefreshSessionDirty()
    NotifyHistoryChanged(true)
    if skipped then MSUF.Chat("warn", "Some add-on settings could not be restored. Check the affected elements.") end
    return true, discarded
end
function M.CheckpointHistory(label, source)
    NoteWrite()
    if M.BlockCombatAction() then return false end
    if HistoryBusy() or not historySessionActive or not FinishPendingHistory() then return false end
    local before = CurrentHistorySnapshot()
    local after = SnapshotDB(true)
    if type(before) ~= "table" or type(after) ~= "table" then ReportHistorySnapshotFailure() end
    local pushed = PushHistory(label or "Menu change", source or "menu:checkpoint", before, after)
    if pushed and M.MarkMenuDataDirty then M.MarkMenuDataDirty("history") end
    return pushed
end
-- announced: every write of the transaction goes through CaptureHistory (a bound control), which moves the write stamp.
function M.BeginHistoryTransaction(label, source, scope, announced)
    if M.BlockCombatAction() then return false end
    if historyTransaction and source and historyTransaction.source ~= source then M.CommitHistoryTransaction() end
    if HistoryBusy() or not historySessionActive then return false end
    if deferredHistoryCommit and not FinishPendingHistory() then return false end
    local root = scope and ScopedHistoryRoot(historySessionSnapshot, scope)
    local providerKey = not root and scope and ScopedProviderKey(historySessionSnapshot, scope)
    if not root and not providerKey and SettleHistoryCursor() == false then return false end
    local before = CurrentHistorySnapshot()
    if type(before) ~= "table" then ReportHistorySnapshotFailure() end
    historyTransaction = {
        label = label or "Menu change",
        source = source or "menu:transaction",
        before = before,
        scope = scope,
        announced = announced,
    }
    -- A drag can outlive its transaction when another control takes over.
    -- Keep the boolean contract and let the owner check its token on release.
    return true, historyTransaction
end
function M.PrepareHistoryChange(label, source)
    if M.BlockCombatAction() then return nil end
    if HistoryBusy() or not FinishPendingHistory() then return nil end
    local before = CurrentHistorySnapshot()
    if type(before) ~= "table" then ReportHistorySnapshotFailure() end
    return {
        _msuf2PreparedHistory = true,
        label = label or "MSUF change",
        source = source or "external:change",
        before = before,
    }
end
function M.BeginPreparedHistory(prepared)
    if M.BlockCombatAction() or HistoryBusy() or not historySessionActive then return nil end
    if not IsCurrentPreparedHistory(prepared) then return nil end
    historyTransaction = {
        label = prepared.label,
        source = prepared.source,
        before = prepared.before,
        preparedNudge = true,
    }
    return historyTransaction
end
function M.IsHistoryTransactionActive(token)
    return token ~= nil and historyTransaction == token
end
-- The open transaction's token of any kind (nil when none): a reader that must answer alike for all its writes keys on it.
function M.OpenHistoryTransaction() return historyTransaction end
function M.CommitPreparedHistory(prepared)
    if historyRestoring or not IsCurrentPreparedHistory(prepared) then return false end
    NoteWrite()
    if IsConfigCombatLocked() then
        DeferHistoryCommit(prepared.label, prepared.source, prepared.before)
        return false
    end
    local pushed = PushHistory(prepared.label, prepared.source, prepared.before, SnapshotDB(true))
    if pushed and M.MarkMenuDataDirty then M.MarkMenuDataDirty("history") end
    return pushed
end
function M.CommitHistoryTransaction()
    local tx = historyTransaction
    if not tx then return false end
    historyTransaction = nil
    NoteWrite()
    if IsConfigCombatLocked() then
        DeferHistoryCommit(tx.label, tx.source, tx.before)
        -- The owners' applies refused at the combat edge; queue the runtime apply, which ApplyService holds until combat ends.
        if not (tx.announced and not tx.dirty) and not tostring(tx.source):find("^edit_mode:") then
            ApplyService.RequestGeneralDomains("MSUF2_HISTORY_COMBAT", { history = false, preview = true, alpha = true, castbar = true })
            ApplyService.RequestRoundedBars("MSUF2_HISTORY_COMBAT")
            RequestHistoryAurasRuntime("MSUF2_HISTORY_COMBAT")
            RequestHistoryGroupRuntime("MSUF2_HISTORY_COMBAT")
        end
        return false
    end
    local root = tx.scope and ScopedHistoryRoot(tx.before, tx.scope)
    local providerKey = not root and tx.scope and ScopedProviderKey(tx.before, tx.scope)
    local pushed
    if root then
        pushed = PushScopedHistory(tx.label, tx.source, tx.before, root)
    elseif providerKey then
        pushed = PushScopedProviderHistory(tx.label, tx.source, tx.before, providerKey)
    end
    -- A bound control released without a change records nothing: a whole-profile comparison would record, under its name,
    -- only what other writers still owe the cursor.
    if pushed == nil and tx.announced and not tx.dirty then return false end
    if pushed == nil or (not root and not providerKey) then
        pushed = PushHistory(tx.label, tx.source, tx.before, SnapshotDB(true))
    end
    if pushed and M.MarkMenuDataDirty then M.MarkMenuDataDirty("history") end
    return pushed
end
function M.CancelHistoryTransaction()
    if not historyTransaction then return false end
    historyTransaction = nil
    NoteWrite()
    return true
end
-- What an open transaction changed: the root or provider it declares, else the whole profile.
local function TransactionChanges(tx)
    local root = ScopedHistoryRoot(tx.before, tx.scope)
    local providerKey = not root and ScopedProviderKey(tx.before, tx.scope)
    if root or providerKey then return ScopedChanges(tx.before, root, providerKey) end
    local changes = ProfileDiff(tx.before, SnapshotDB(true))
    -- A color saved to the picker's palette meanwhile is a write of its own.
    for i = changes and #changes or 0, 1, -1 do
        local path = changes[i].path
        if path[1] == "profileDB" and path[2] == "menu2ColorPicker" then table.remove(changes, i) end
    end
    return changes
end
--- Takes back every saved value the step of this token would hold, absent ones included, and records no step: the Cancel of
--- a color pick. As with an Undo of that step, a transaction without a scope takes along what another writer saved meanwhile.
--- The runtime follows as after an Undo, except with valuesOnly: the profile is being left and the next one applies itself.
function M.RevertHistoryTransaction(tx, valuesOnly)
    if not M.IsHistoryTransactionActive(tx) then return false end
    if IsConfigCombatLocked() or tx.before ~= historySessionSnapshot or IsForeignProfileSnapshot(tx.before) then
        return M.CommitHistoryTransaction()
    end
    historyTransaction = nil
    NoteWrite()
    if tx.announced and not tx.dirty then return false end
    local changes = TransactionChanges(tx)
    if not changes or #changes == 0 then return false end
    -- The restore below copies the whole cursor. It first takes these changes and what other writers still owe it, which is
    -- no step's: settling the cursor would add that to an older one.
    ApplyChanges(tx.before, changes, "after")
    if not historyCursorPartial then historyFirstUnsyncedStep = historyStepSerial + 1 end
    historyCursorPartial = true
    SyncHistoryCursor()
    local replaced, ok, why = {}, not historyCursorPartial
    if ok then
        ApplyChanges(tx.before, changes, "before", replaced)
        ok, why = RunHistoryRestore(tx.before, "MSUF2_HISTORY_CANCEL", tx.source,
            valuesOnly and RestoreHistoryState or RestoreHistorySnapshot, changes)
        if not ok then RevertChanges(tx.before, changes, replaced, "before") end
    end
    -- Values that could not go back stay with their Undo step.
    if not ok then
        RecordHistoryStep(tx.label, tx.source, tx.before, changes)
        return false, why
    end
    RefreshSessionDirty()
    NotifyHistoryChanged()
    return true
end
--- The profile roots ("target", "gf_party", "general") and history owners whose saved values Undo all would change back.
function M.GetHistorySessionAreas()
    local areas, base, cursor = {}, historySessionBaseSnapshot, historySessionSnapshot
    if not base or type(cursor) ~= "table" then return areas end
    for owner, node in pairs(base.tree.kids or {}) do
        if owner == "profileDB" and not node.saved then
            local profile = cursor.profileDB
            for root, child in pairs(node.kids or {}) do
                if PointDiffers({ kids = { [root] = child } }, profile) then areas[root] = true end
            end
        elseif owner ~= "syncLocal" and PointDiffers({ kids = { [owner] = node } }, cursor) then
            areas[owner == "resourceMarkOrder" and "bars" or owner] = true
        end
    end
    return areas
end
function M.ResetHistorySession()
    if M.BlockCombatAction() then return false end
    if not historySessionActive or type(historySessionBaseSnapshot) ~= "table" then return false end
    local base = historySessionBaseSnapshot
    if IsForeignProfileSnapshot(base) then
        RebaseHistoryToActiveProfile()
        return false
    end
    local areas = M.GetHistorySessionAreas()
    local cursor, changes, replaced, skipped = RewindCursorToPoint(base)
    if not cursor then return false end
    if skipped then
        local changed = false
        for i = 1, #changes do
            if not DeepEqual(replaced[i], changes[i].before) then changed = true break end
        end
        if not changed then
            RevertChanges(cursor, changes, replaced, "before")
            MSUF.Chat("warn", "The settings could not be restored; the history entry was kept.")
            return false
        end
    end
    local count, ok, why = historySessionChanges
    ok, why, skipped = RestoreBulk(cursor, "MSUF2_HISTORY_RESET_SESSION", nil, RestoreHistorySnapshot, changes, skipped)
    if not ok then RevertChanges(cursor, changes, replaced, "before") end
    if ok then M.ClearHistory() end
    if why == "profile_mismatch" then RebaseHistoryToActiveProfile() end
    if ok and skipped then
        MSUF.Chat("warn", "Some add-on settings could not be restored. Check the affected elements.")
    elseif ok then
        UI("CommandFeedback", "reset", areas, count)
    end
    return ok
end
function M.ClearHistory()
    if IsConfigCombatLocked() then return false end
    -- Older Suite callbacks clear history while the profile can still be refused.
    -- CommitSelection rebases the session after the final decision.
    local runtime = MSUF.ProfileRuntime
    if runtime and runtime.PendingSelection and runtime.PendingSelection() then return false end
    deferredHistoryCommit = nil
    historyCursorPartial = false
    historySessionChanges = 0
    historySessionBaseSnapshot = nil
    historySessionDirty = false
    local undo, redo = EnsureHistoryStacks()
    WipeTable(undo)
    WipeTable(redo)
    if not historySessionActive then historySessionSnapshot = nil end
    if historySessionActive then
        historySessionSnapshot = SnapshotDB()
        for surface in pairs(historySurfaces) do
            historySurfaceMarkers[surface] = { undo = {}, redo = {}, point = NewHistoryPoint() }
        end
        historySessionBaseSnapshot = NewHistoryPoint()
    end
    NotifyHistoryChanged()
    return true
end
function M.GetHistoryState()
    local undoStack, redoStack = EnsureHistoryStacks()
    local undo = undoStack[#undoStack]
    local redo = redoStack[#redoStack]
    local nudge = historyTransaction and historyTransaction.preparedNudge == true and historyTransaction or nil
    local base = type(historySessionBaseSnapshot) == "table" and historySessionBaseSnapshot or nil
    local sessionUndoCount = base and historySessionChanges or #undoStack
    local undoLabel = undo and HistoryDisplayLabel(undo.label) or nil
    local redoLabel = redo and HistoryDisplayLabel(redo.label) or nil
    return {
        canUndo = undo ~= nil or nudge ~= nil,
        canRedo = redo ~= nil and not nudge,
        canResetAll = historySessionActive and base ~= nil and historySessionDirty,
        undoLabel = undoLabel, redoLabel = redoLabel,
        undoChange = undo and undo.change or undoLabel,
        undoAction = undo and undo.reverse or undoLabel,
        undoDetails = undo and (undo.reverseDetails or undo.details) or nil,
        redoChange = redo and redo.change or redoLabel,
        redoDetails = redo and redo.details or nil,
        undoCount = #undoStack,
        sessionUndoCount = sessionUndoCount,
        -- The byte budget dropped a step of this session's changes: Undo and Redo cannot reach the opening state.
        stepsDropped = base ~= nil and base.dropped == true,
        redoCount = #redoStack,
        activeSurfaces = historySurfaceCount,
    }
end
local function ApplyHistoryEntry(entry, field, reason)
    if IsForeignProfileSnapshot(entry) then return false, "profile_mismatch" end
    local cursor = CurrentHistorySnapshot()
    if type(cursor) ~= "table" then return false end
    -- Registration callbacks during the preceding restore cannot sync a busy
    -- cursor. Reacquire complete owner records before patching a sparse step.
    local refreshed = false
    for i = 1, #entry.diff do
        local path = entry.diff[i].path
        if MissingHistoryOwner(cursor, path) then
            if path[1] == "externalEditMode" and not refreshed then
                cursor.externalEditMode = CaptureExternal(EditedElements())
                refreshed = true
            end
            if MissingHistoryOwner(cursor, path) then
                MSUF.Chat("warn", "The settings could not be restored; the history entry was kept.")
                return false, "history_snapshot_failed"
            end
        end
    end
    local replaced = {}
    ApplyChanges(cursor, entry.diff, field, replaced)
    local ok, why = RunHistoryRestore(cursor, reason, entry.source, RestoreHistorySnapshot, entry.diff)
    if not ok then
        RevertChanges(cursor, entry.diff, replaced, field)
        return ok, why
    end
    RefreshSessionDirty(cursor)
    historySessionChanges = historySessionChanges + (field == "after" and 1 or -1)
    return true
end
function M.Undo()
    if M.BlockCombatAction() then return false end
    if historyTransaction and historyTransaction.preparedNudge == true then M.CommitHistoryTransaction() end
    -- A held slider or an open color picker still writes: its own commit ends that step first.
    if historyTransaction then return false, "history_busy" end
    if not FinishPendingHistory(true) then return false, "history_snapshot_failed" end
    local undo, redo = EnsureHistoryStacks()
    local entry = table.remove(undo)
    if not entry then return false end
    local ok, why = ApplyHistoryEntry(entry, "before", "MSUF2_HISTORY_UNDO")
    if ok then
        redo[#redo + 1] = entry
    elseif why == "profile_mismatch" then
        RebaseHistoryToActiveProfile()
    else
        undo[#undo + 1] = entry
    end
    NotifyHistoryChanged()
    if ok then UI("CommandFeedback", "undo", entry.label, entry.reverse) end
    return ok, why
end
function M.Redo()
    if M.BlockCombatAction() then return false end
    if historyTransaction and historyTransaction.preparedNudge == true then M.CommitHistoryTransaction() end
    if historyTransaction then return false, "history_busy" end
    if not FinishPendingHistory(true) then return false, "history_snapshot_failed" end
    local undo, redo = EnsureHistoryStacks()
    local entry = table.remove(redo)
    if not entry then return false end
    local ok, why = ApplyHistoryEntry(entry, "after", "MSUF2_HISTORY_REDO")
    if ok then
        undo[#undo + 1] = entry
    elseif why == "profile_mismatch" then
        RebaseHistoryToActiveProfile()
    else
        redo[#redo + 1] = entry
    end
    NotifyHistoryChanged()
    if ok then UI("CommandFeedback", "redo", entry.label, entry.change) end
    return ok, why
end
function M.RequestUnitDomains(unit, reason, opts)
    if M.BlockCombatAction() then return false end
    unit = ApplyService.NormalizeUnit(unit)
    if not UNIT_KEYS[unit] then return end
    if not (opts and opts.history == false) then
        M.CheckpointHistory(reason or ("MSUF2_" .. tostring(unit)), "apply:unit:" .. tostring(unit) .. ":" .. tostring(reason or "change"))
    end
    return ApplyService.RequestUnitDomains(unit, reason, opts)
end
function M.RequestGeneralDomains(reason, opts)
    if M.BlockCombatAction() then return false end
    if not (opts and opts.history == false) then
        M.CheckpointHistory(reason or "MSUF2_GENERAL", "apply:general:" .. tostring(reason or "change"))
    end
    return ApplyService.RequestGeneralDomains(reason, opts)
end
M.ApplyScopedFeatureRuntime = ApplyScopedFeatureRuntime
M.FlushApplyServiceNow = FlushApplyServiceNow
M.CaptureSetterOnlySettings, M.ResyncSetterOnlySettings = CaptureSetterOnlySettings, ResyncSetterOnlySettings

function M.RequestGeneralApply(reason, opts)
    if M.BlockCombatAction() then return false end
    if not (opts and opts.history == false) then
        M.CheckpointHistory(reason or "MSUF2_GENERAL", "apply:general:" .. tostring(reason or "change"))
    end
    return ApplyService.RequestGeneral(reason, opts)
end
M.RequestUnitApply = M.RequestUnitDomains
