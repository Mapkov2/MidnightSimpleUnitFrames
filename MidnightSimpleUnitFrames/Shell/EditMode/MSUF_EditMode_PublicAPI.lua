--- Public registration bridge for frames owned by other addons.
--- positionFields advertises host screen X/Y controls for readable frames.
--- relativePositionSteps identifies the screen row that uses relative steps.
--- positionLock lets an element remain selectable while its owner fixes its position.
--- positionLockReason: the element's positionLockReason (string or function) explains a greyed X/Y row.
local _, MSUF = ...

local EM2 = MSUF.Optional("MSUF_EM2")
if not (EM2 and EM2.Registry) then return end
local Util = EM2.Util or {}
local ReportError = MSUF.ReportError

local API, External = { VERSION = 1 }, {}
local records, owners, listeners = {}, {}, {}
local sessionActive, sessionSnapshot, sessionNotificationPending = false, nil, false
EM2.ExternalElements = External

local Export = MSUF.ExportPublic
local RunEach = MSUF.RunEach

local function ValidName(value)
    return type(value) == "string" and value ~= "" and #value <= 80
        and value:match("^[%w_.%-]+$") ~= nil
end

local function Key(owner, id)
    return "external:" .. owner:lower() .. ":" .. id:lower()
end

local function Finite(value)
    if issecretvalue and issecretvalue(value) then return false end
    return type(value) == "number" and value == value
        and value > -math.huge and value < math.huge
end

local Round = MSUF.Geometry.RoundOptional

local function Copy(value, seen, depth)
    local kind = type(value)
    if kind == "nil" or kind == "boolean" or kind == "string" then return value end
    if kind == "number" then
        if Finite(value) then return value end
        return nil, "invalid_number"
    end
    if kind ~= "table" then return nil, "unsupported_" .. kind end
    if depth >= 12 or seen[value] then return nil, "invalid_table" end
    seen[value] = true
    local result, count = {}, 0
    for key, child in pairs(value) do
        count = count + 1
        if count > 512 then
            seen[value] = nil
            return nil, "too_many_items"
        end
        local keyType = type(key)
        if keyType ~= "string" and keyType ~= "number" and keyType ~= "boolean" then
            seen[value] = nil
            return nil, "invalid_key"
        end
        local copied, reason = Copy(child, seen, depth + 1)
        if reason then
            seen[value] = nil
            return nil, reason
        end
        result[key] = copied
    end
    seen[value] = nil
    return result
end

local function SafeCopy(value)
    return Copy(value, {}, 0)
end

local function Report(record, name, err)
    local message = ("MSUF Edit Mode API (%s/%s): %s failed: %s"):format(
        record and record.owner or "?", record and record.id or "?", name, tostring(err))
    ReportError("EditMode.ExternalAPI", message)
end

-- Each owner callback runs in its own turn (MSUF.RunEach): a raise goes to the
-- error handler, the call answers false, and MSUF's loop around it goes on.
-- Keep secondary callback returns across the host boundary without allocating
-- a closure/table per call. Nested calls use separate reusable depth slots; a
-- call that returns lowers the depth, one that raised leaves it.
local ONE_CALL = { true }

local function PrepareInvoker(record)
    local depth, results, details = 0, {}, {}
    local function Call(_, _, callback, ...)
        local level = depth
        results[level], details[level] = callback(...)
        depth = level - 1
    end
    record._invoke = function(callback, ...)
        local level = depth + 1
        depth = level
        RunEach(ONE_CALL, Call, callback, ...)
        local ok = depth ~= level
        depth = level - 1
        local result, detail = results[level], details[level]
        results[level], details[level] = nil, nil
        return ok, result, detail
    end
end

local function Invoke(record, name, ...)
    local callback = record and record[name]
    if type(callback) ~= "function" then return false, "callback_missing" end
    local ok, result, detail = record._invoke(callback, ...)
    if not ok then return false, "callback_error" end
    if result == false then return false, detail or "callback_rejected" end
    return true, result, detail
end

local function Capture(record)
    local name = type(record and record.captureState) == "function" and "captureState" or "getPosition"
    local ok, state = Invoke(record, name)
    if not ok or state == nil then return nil end
    local copy, reason = SafeCopy(state)
    if reason then
        Report(record, name, reason)
        return nil
    end
    return copy
end

local function Restore(record, state, reason)
    local copy = SafeCopy(state)
    if copy == nil then return false end
    local name = type(record and record.restoreState) == "function" and "restoreState" or "setPosition"
    return Invoke(record, name, copy, reason)
end

--- A Blizzard element has one state per layout. Session and history keep each under its own key, so the state of a
--- layout that is not active counts as an element that has gone.
local function StateRecord(key) return records[key:match("^[^@]+")] end

local activeBlizzardLayout
local function StateKey(record, state)
    local layout = record and record.owner == "MSUF.Blizzard" and type(state) == "table"
        and type(state.blizzardLayout) == "string" and state.blizzardLayout
    return layout and record.key .. "@" .. layout or record.key, layout
end

local function CaptureInto(states, record)
    local state = Capture(record)
    if state == nil then return end
    local key, layout = StateKey(record, state)
    if layout then activeBlizzardLayout = layout end
    if states[key] == nil then states[key] = state end
end

local function InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local function IsActive()
    local state = EM2.State
    return sessionActive and state and state.IsActive and state.IsActive()
        and (not state.GetProvider or state.GetProvider() == "msuf")
end

local function Refresh(kind)
    if EM2.Ticker and EM2.Ticker.RequestIdleSync then
        EM2.Ticker.RequestIdleSync(kind)
    else
        if kind ~= "hud" and EM2.Movers and EM2.Movers.SyncAll then EM2.Movers.SyncAll() end
        if kind ~= "mover" and EM2.HUD and EM2.HUD.RefreshControls then EM2.HUD.RefreshControls() end
    end
end

local function SyncHistory()
    local history = MSUF.History
    if history and type(history.SyncExternalHistoryState) == "function" then history.SyncExternalHistoryState() end
end

local CALLBACKS = {
    "isEnabled", "peekFrame", "getAnchorFrame", "getPosition", "setPosition", "captureState", "restoreState", "movePosition",
    "resetPosition", "getInspectorValues", "onSelect", "openSettings", "onSessionChanged", "isPositionLocked",
}

--- Optional owner-defined quick controls rendered inside the MSUF external
--- popup. Each spec is { id, label, kind = "number"|"toggle"|"choice", get, set } with
--- min/max required for numbers. Values flow through get/set only; MSUF never
--- touches the owner's storage.
--- Numeric controls may declare positionAxis (x/y); a complete pair supplies
--- Choice controls provide values() -> { { value = string|number, text } }.
--- Resolve values at menu open and commit; choiceControls advertises support.
--- the popup coordinates in place of the generic screen-position fields.
local CONTROL_CALLBACKS = { default = { "get", "set" }, choice = { "values", "get", "set" } }
local function PrepareControls(list, owner)
    if list == nil then return nil end
    if type(list) ~= "table" then return nil, "invalid_extraControls" end
    local prepared = {}
    for i = 1, #list do
        local spec = list[i]
        if type(spec) ~= "table" then return nil, "invalid_extraControls" end
        if not ValidName(spec.id) then return nil, "invalid_control_id" end
        if type(spec.label) ~= "string" or spec.label == "" or #spec.label > 40 then
            return nil, "invalid_control_label"
        end
        if spec.kind ~= "number" and spec.kind ~= "toggle" and spec.kind ~= "choice" then
            return nil, "invalid_control_kind"
        end
        for _, name in ipairs(CONTROL_CALLBACKS[spec.kind] or CONTROL_CALLBACKS.default) do
            if type(spec[name]) ~= "function" then
                return nil, name == "values" and "invalid_control_values" or "invalid_control_callbacks"
            end
        end
        local minValue, maxValue
        if spec.kind == "number" then
            minValue, maxValue = tonumber(spec.min), tonumber(spec.max)
            if not (Finite(minValue) and Finite(maxValue)) or minValue >= maxValue then
                return nil, "invalid_control_range"
            end
        end
        if #prepared >= 12 then return nil, "too_many_controls" end
        local stepValue = tonumber(spec.step)
        prepared[#prepared + 1] = {
            owner = owner, id = spec.id, label = spec.label, kind = spec.kind,
            get = spec.get, set = spec.set, min = minValue, max = maxValue, values = spec.values,
            step = (spec.kind == "number" and Finite(stepValue) and stepValue > 0) and stepValue or nil,
            transient = spec.transient == true,
            positionAxis = spec.kind == "number" and (spec.positionAxis == "x" or spec.positionAxis == "y")
                and spec.positionAxis or nil,
        }
    end
    if #prepared == 0 then return nil end
    for i = 1, #prepared do PrepareInvoker(prepared[i]) end
    return prepared
end

local function Prepare(owner, element)
    if type(element) ~= "table" then return nil, "element_not_table" end
    if not ValidName(element.id) then return nil, "invalid_element_id" end
    if type(element.label) ~= "string" or element.label == "" or #element.label > 120 then
        return nil, "invalid_label"
    end
    if element.settingsLabel ~= nil and (type(element.settingsLabel) ~= "string"
        or element.settingsLabel == "" or #element.settingsLabel > 120) then
        return nil, "invalid_settings_label"
    end
    local lockReason = element.positionLockReason
    if lockReason ~= nil and type(lockReason) ~= "function" and (type(lockReason) ~= "string"
        or lockReason == "" or #lockReason > 120) then
        return nil, "invalid_position_lock_reason"
    end
    if element.sizeSummary ~= nil and type(element.sizeSummary) ~= "boolean" then
        return nil, "invalid_size_summary"
    end
    if type(element.getFrame) ~= "function" then return nil, "getFrame_required" end
    for i = 1, #CALLBACKS do
        local name = CALLBACKS[i]
        if element[name] ~= nil and type(element[name]) ~= "function" then return nil, "invalid_" .. name end
    end
    -- The loop above refused every callback that is not a function.
    local statePair = element.captureState ~= nil and element.restoreState ~= nil
    local positionPair = element.getPosition ~= nil and element.setPosition ~= nil
    if not statePair and not positionPair then return nil, "capture_restore_or_get_set_required" end
    if element.movePosition == nil and not positionPair then
        return nil, "movePosition_or_get_set_required"
    end
    local controls, controlsReason = PrepareControls(element.extraControls, owner)
    if controlsReason then return nil, controlsReason end
    local key = Key(owner, element.id)
    if records[key] or EM2.Registry.Get(key) then return nil, "element_already_registered" end
    local collision = element.key and EM2.Registry.Get(element.key)
    if collision and not collision.externalPublicElement then return nil, "element_already_registered" end
    local record = {}
    for field, value in pairs(element) do record[field] = value end
    record.owner, record.key = owner, key
    PrepareInvoker(record)
    record.extraControls = controls
    record.order = Finite(tonumber(record.order)) and tonumber(record.order) or 1000
    record.group = type(record.group) == "string" and record.group or owner
    return record
end

local function Enabled(record)
    if type(record.isEnabled) ~= "function" then return true end
    local ok, enabled = Invoke(record, "isEnabled")
    return ok and enabled ~= false
end

local function Frame(record)
    if not Enabled(record) then return nil end
    local ok, frame = Invoke(record, "getFrame")
    return ok and frame or nil
end

local function CanMove(record)
    if not record then return false end
    if not record.isPositionLocked then return true end
    -- A false predicate means the position is unlocked.
    local ok, locked = record._invoke(record.isPositionLocked)
    if not ok or (issecretvalue and issecretvalue(locked)) then return false end
    return locked == false
end

local function PeekFrame(record)
    if type(record.peekFrame) ~= "function" then return nil end
    local ok, frame = Invoke(record, "peekFrame")
    return ok and frame or nil
end

local function AnchorReader(record)
    if not record.getAnchorFrame then return end
    return function()
        local ok, frame = Invoke(record, "getAnchorFrame")
        if ok then return frame end
    end
end

local function Add(record)
    records[record.key] = record
    owners[record.owner] = owners[record.owner] or {}
    owners[record.owner][record.id] = record
    EM2.Registry.Register({
        key = record.key, label = record.label, group = record.group, order = record.order,
        popupType = "external", canResize = false, canNudge = true,
        externalPublicElement = true, externalRecord = record,
        canMove = record.isPositionLocked and function() return CanMove(record) end,
        canReset = type(record.resetPosition) == "function",
        canOpenSettings = type(record.openSettings) == "function",
        getFrame = function() return Frame(record) end,
        getAnchorFrame = AnchorReader(record),
        peekFrame = type(record.peekFrame) == "function" and function() return PeekFrame(record) end or nil,
        isEnabled = function() return Enabled(record) end,
        getInspectorValues = function()
            local ok, values = Invoke(record, "getInspectorValues")
            return ok and values or nil
        end,
    })
    if sessionActive then
        CaptureInto(sessionSnapshot, record)
        if record.onSessionChanged and not sessionNotificationPending then Invoke(record, "onSessionChanged", true, "join") end
    end
end

local function Remove(record)
    if EM2.ExternalPopup and EM2.ExternalPopup.GetKey
        and EM2.ExternalPopup.GetKey() == record.key and EM2.ExternalPopup.Close then
        EM2.ExternalPopup.Close()
    end
    if EM2.Movers and EM2.Movers.Remove then EM2.Movers.Remove(record.key) end
    EM2.Registry.Unregister(record.key)
    for key in pairs(sessionSnapshot or {}) do
        if StateRecord(key) == record then sessionSnapshot[key] = nil end
    end
    records[record.key] = nil
    local owned = owners[record.owner]
    if owned then
        owned[record.id] = nil
        if not next(owned) then owners[record.owner] = nil end
    end
end

function API.GetVersion() return API.VERSION end
function API.GetCapabilities()
    return { registration = true, drag = true, gridSnap = true, nudge = true,
        undoRedo = true, saveDiscard = true, reset = true, inspector = true,
        settingsLink = true, popup = true, positionFields = true, relativePositionSteps = true,
        sessionCallbacks = true, choiceControls = true, positionLock = true, positionLockReason = true,
        resize = false, polling = false }
end

local function Record(owner, id)
    return ValidName(owner) and ValidName(id) and records[Key(owner, id)] or nil
end

function API.GetElementCapabilities(owner, id)
    local record = Record(owner, id)
    if not record then return nil, "not_registered" end
    local movable = CanMove(record)
    return {
        available = Frame(record) ~= nil,
        reset = movable and type(record.resetPosition) == "function",
        settings = type(record.openSettings) == "function",
        inspector = true,
        positionFields = movable,
        relativePositionSteps = movable,
        drag = movable,
        nudge = movable,
        undoRedo = true,
        saveDiscard = true,
        resize = false,
    }
end

function API.RegisterElements(owner, elements)
    if not ValidName(owner) then return false, "invalid_owner" end
    if type(elements) ~= "table" then return false, "elements_not_table" end
    local prepared, seen = {}, {}
    for _, element in pairs(elements) do
        local record, reason = Prepare(owner, element)
        if not record then return false, reason end
        if seen[record.key] then return false, "duplicate_element_id" end
        seen[record.key], prepared[#prepared + 1] = true, record
    end
    if #prepared == 0 then return false, "no_elements" end
    for i = 1, #prepared do Add(prepared[i]) end
    SyncHistory()
    Refresh()
    return true
end

function API.RegisterElement(owner, element) return API.RegisterElements(owner, { element }) end

function API.UnregisterElement(owner, id)
    local record = ValidName(owner) and ValidName(id) and records[Key(owner, id)]
    if not record or record.owner ~= owner then return false, "not_registered" end
    Remove(record)
    SyncHistory()
    Refresh()
    return true
end

function API.UnregisterOwner(owner)
    local owned = ValidName(owner) and owners[owner]
    if not owned then return false, "not_registered" end
    local remove = {}
    for _, record in pairs(owned) do remove[#remove + 1] = record end
    for i = 1, #remove do Remove(remove[i]) end
    listeners[owner] = nil
    SyncHistory()
    Refresh()
    return true
end

function API.RegisterSessionListener(owner, callback)
    if not ValidName(owner) or type(callback) ~= "function" then return false end
    local listener = { owner = owner, callback = callback }
    PrepareInvoker(listener)
    listeners[owner] = listener
    return true
end

function API.UnregisterSessionListener(owner)
    if not ValidName(owner) then return false end
    listeners[owner] = nil
    return true
end

function API.IsActive() return IsActive() end

local function RefreshPositionLockPopup(owner, key)
    local popup = EM2.ExternalPopup
    if not (popup and popup.IsOpen()) then return end
    local activeKey = popup.GetKey()
    if key and key ~= activeKey then return end
    local record = records[activeKey]
    if record and record.owner == owner and record.isPositionLocked then popup.Sync() end
end

function API.RefreshElement(owner, id)
    local record = Record(owner, id)
    if not record then return false, "not_registered" end
    if record.getAnchorFrame then EM2.Registry.RefreshAnchor(record.key) end
    Refresh()
    if record.isPositionLocked then RefreshPositionLockPopup(record.owner, record.key) end
    return true
end
function API.RefreshOwner(owner)
    local owned = owners[owner]
    if not owned then return false, "not_registered" end
    -- A provider can replace its live frame without moving the previous one.
    if EM2.Registry.HasAnchors() then
        for _, record in pairs(owned) do
            if record.getAnchorFrame then EM2.Registry.RefreshAnchor(record.key) end
        end
    end
    Refresh()
    RefreshPositionLockPopup(owner)
    return true
end

function API.Open(owner, id)
    local record = Record(owner, id)
    if not record then return false, "not_registered" end
    if not IsActive() or InCombat() then return false, "edit_mode_inactive" end
    if not Frame(record) then return false, "frame_unavailable" end
    EM2.State.SetUnitKey(record.key)
    if EM2.Focus and EM2.Focus.SetSelection then
        EM2.Focus.SetSelection(record.key, nil, nil, { source = "public-api", menu = false })
    end
    if record.onSelect and not Invoke(record, "onSelect", { source = "public-api", key = record.id }) then
        return false, "callback_error"
    end
    Refresh("hud")
    return true
end

API.SelectElement = API.Open

function API.EnterEditMode(owner, id)
    local record = Record(owner, id)
    if not record then return false, "not_registered" end
    if InCombat() then return false, "combat_lockdown" end
    if not Frame(record) then return false, "frame_unavailable" end
    local state = EM2.State
    if state.Enter(record.key, { provider = "msuf" }) ~= true then return false, "edit_mode_unavailable" end
    return API.Open(owner, id)
end

function API.OpenPopup(owner, id)
    local record = Record(owner, id)
    if not record then return false, "not_registered" end
    if not API.Open(owner, id) then return false, "edit_mode_inactive" end
    local popups = EM2.Popups
    if not (popups and type(popups.Open) == "function") then return false, "popup_unavailable" end
    if popups.Open(record.key) ~= true then return false, "popup_unavailable" end
    return true
end

function API.OpenSettings(owner, id)
    local record = Record(owner, id)
    if not record then return false, "not_registered" end
    if InCombat() then return false, "combat_lockdown" end
    if not IsActive() then return false, "edit_mode_inactive" end
    if type(record.openSettings) ~= "function" then return false, "settings_unavailable" end
    return Invoke(record, "openSettings", record.id, {
        owner = record.owner, id = record.id, key = record.key, source = "public-api",
    })
end

function API.ResetElement(owner, id)
    local record = Record(owner, id)
    if not record then return false, "not_registered" end
    if not IsActive() then return false, "edit_mode_inactive" end
    if type(record.resetPosition) ~= "function" then return false, "reset_unavailable" end
    return External.Reset(record.key)
end

function External.GetRecord(key) return records[key] end
function External.CaptureState(key)
    local record = records[key]
    local state = Capture(record)
    if sessionActive and record and state then
        local stateKey, layout = StateKey(record, state)
        if layout and (layout ~= activeBlizzardLayout or not sessionSnapshot[stateKey]) then
            External.CaptureLateState(record.owner)
        end
    end
    return state
end

--- Position fields only consume readable geometry. Check before the shared
--- geometry helpers do arithmetic, including on 12.x restricted frames.
function External.GetPositionFrame(key, inspect)
    local record = records[key]
    if not inspect and not CanMove(record) then return nil end
    local frame = record and Frame(record)
    if issecretvalue and issecretvalue(frame) then return nil end
    if type(frame) ~= "table" and type(frame) ~= "userdata" then return nil end
    if frame.IsForbidden and frame:IsForbidden() then return nil end
    if not (frame.GetLeft and frame.GetRight and frame.GetTop and frame.GetBottom
        and frame.GetEffectiveScale) then return nil end
    local left, right, top, bottom = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
    local scale = frame:GetEffectiveScale()
    if not (Finite(left) and Finite(right) and Finite(top) and Finite(bottom) and Finite(scale))
        or scale <= 0 or right <= left or top <= bottom then return nil end
    return frame
end

function External.ApplyMove(key, startState, dx, dy, centerX, centerY, phase)
    local record = records[key]
    dx, dy = tonumber(dx), tonumber(dy)
    if not IsActive() or InCombat() or not Finite(dx) or not Finite(dy) or not CanMove(record) then return false end
    phase = phase == "commit" and "commit" or "preview"
    local state = SafeCopy(startState)
    if type(state) ~= "table" then return false end
    if record.movePosition then
        return Invoke(record, "movePosition", {
            state = state, deltaX = dx, deltaY = dy,
            centerX = tonumber(centerX), centerY = tonumber(centerY), phase = phase,
        })
    end
    local xKey = Finite(state.x) and Finite(state.y) and "x"
        or (Finite(state.offsetX) and Finite(state.offsetY) and "offsetX")
    if not xKey then return false end
    local yKey = xKey == "x" and "y" or "offsetY"
    state[xKey], state[yKey] = state[xKey] + dx, state[yKey] + dy
    return Restore(record, state, phase)
end

function External.Nudge(key, dx, dy)
    if InCombat() or not CanMove(records[key]) then return false end
    local state, undo = External.CaptureState(key), EM2.Undo
    if not state or not (undo and undo.BeginChange and undo.CommitChange and undo.CancelChange)
        or undo.BeginChange("external", key, "Nudge") ~= true then return false end
    if not External.ApplyMove(key, state, dx, dy, nil, nil, "commit") then
        undo.CancelChange()
        Restore(records[key], state, "rollback")
        return false
    end
    undo.CommitChange()
    Refresh()
    if EM2.Focus and EM2.Focus.NotifyPositionChanged then EM2.Focus.NotifyPositionChanged(key, true) end
    return true
end

local function ControlSpec(record, id)
    local list = record and record.extraControls
    for i = 1, #(list or {}) do
        if list[i].id == id then return list[i] end
    end
end



function External.GetControls(key)
    local record = records[key]
    return record and record.extraControls or nil
end

function External.GetControlValue(key, id)
    local record = records[key]
    local spec = ControlSpec(record, id)
    if not spec then return nil end
    local ok, value = spec._invoke(spec.get)
    if ok then return value end
end

-- Resolve fresh values when a menu opens or commits; removed targets cannot
-- be written through an already open list. Secret values never become keys.
function External.GetControlChoices(key, id)
    local spec = ControlSpec(records[key], id)
    if not spec or spec.kind ~= "choice" then return nil end
    local ok, values = spec._invoke(spec.values)
    if issecretvalue and issecretvalue(values) then return nil end
    if not ok or type(values) ~= "table" or #values > 512 then return nil end
    for i = 1, #values do
        local row = values[i]
        if issecretvalue and issecretvalue(row) then return nil end
        if type(row) ~= "table" then return nil end
        local value, text = row.value, row.text
        if issecretvalue and (issecretvalue(value) or issecretvalue(text)) then return nil end
        if (type(value) ~= "string" and not Finite(value)) or type(text) ~= "string" then return nil end
    end
    return values
end

local function AllowedChoice(key, id, value)
    if issecretvalue and issecretvalue(value) then return false end
    for _, row in ipairs(External.GetControlChoices(key, id) or {}) do
        if row.value == value then return true end
    end
    return false
end

--- One undo transaction per committed control change; the element's own
--- captureState/restoreState carry the before-state, so undo/redo and discard
--- revert control values exactly like positions.
function External.ApplyControl(key, id, value)
    local record, undo = records[key], EM2.Undo
    local spec = ControlSpec(record, id)
    if not spec or not IsActive() or InCombat()
        or not (undo and undo.BeginChange and undo.CommitChange and undo.CancelChange) then return false end
    if spec.positionAxis and not CanMove(record) then return false end
    if spec.kind == "number" then
        value = tonumber(value)
        if not Finite(value) then return false end
        if spec.min and value < spec.min then value = spec.min end
        if spec.max and value > spec.max then value = spec.max end
    elseif spec.kind == "choice" then
        if not AllowedChoice(key, id, value) then return false end
    else
        value = value == true
    end
    --- Transient controls are session view state (previews, visibility aids):
    --- no undo entry, no capture/rollback — the owner's set either applies or
    --- reports failure and the popup re-syncs to the real state.
    if spec.transient then
        if not Invoke(spec, "set", value) then return false end
        Refresh()
        return true
    end
    local before = External.CaptureState(key)
    if not before or undo.BeginChange("external", key, spec.label) ~= true then return false end
    if not Invoke(spec, "set", value) then
        undo.CancelChange()
        Restore(record, before, "rollback")
        return false
    end
    undo.CommitChange()
    Refresh()
    if EM2.Focus and EM2.Focus.NotifyPositionChanged then EM2.Focus.NotifyPositionChanged(key, true) end
    return true
end

function External.Reset(key)
    local record, undo = records[key], EM2.Undo
    if not record or not record.resetPosition or not IsActive() or InCombat() or not CanMove(record)
        or not (undo and undo.BeginChange and undo.CommitChange and undo.CancelChange)
        or undo.BeginChange("external", key, "Reset") ~= true then return false end
    if not Invoke(record, "resetPosition", "commit") then
        undo.CancelChange()
        return false
    end
    undo.CommitChange()
    Refresh()
    return true
end

function External.Select(key, source, anchorFrame)
    local record = records[key]
    if not record or not record.onSelect then return record ~= nil end
    return Invoke(record, "onSelect", {
        source = source or "mover", owner = record.owner, id = record.id,
        key = record.key, anchorFrame = anchorFrame,
    })
end

function External.CanOpenSettings(key)
    return type(records[key] and records[key].openSettings) == "function"
end

function External.CanReset(key)
    local record = records[key]
    return record ~= nil and record.resetPosition ~= nil and CanMove(record)
end

--- An owner whose quick controls already set the size can drop the popup's
--- W/H readout with sizeSummary = false; hosts without the field show it.
function External.ShowsSizeSummary(key)
    local record = records[key]
    return not (record and record.sizeSummary == false)
end

function External.GetDisplayInfo(key)
    local record = records[key]
    if not record then return nil end
    return record.label, record.group, record.settingsLabel,
        type(record.openSettings) == "function", External.CanReset(key)
end

--- The owner's words for a greyed X/Y row (positionLockReason: a string, or a
--- function answering one). Anything else, a secret or over 120 letters reads as none.
function External.GetPositionLockReason(key)
    local record = records[key]
    local reason = record and record.positionLockReason
    local called, value = Invoke(record, "positionLockReason")
    if called then reason = value end
    if (issecretvalue and issecretvalue(reason)) or type(reason) ~= "string" or reason == "" or #reason > 120 then
        return nil
    end
    return reason
end

function External.OpenSettings(key, source)
    local record = records[key]
    if not record or not IsActive() or InCombat() or type(record.openSettings) ~= "function" then return false end
    local ok = Invoke(record, "openSettings", record.id, {
        owner = record.owner, id = record.id, key = record.key,
        source = type(source) == "string" and source or "msuf-edit-mode",
    })
    if ok and EM2.ExternalPopup and EM2.ExternalPopup.GetKey
        and EM2.ExternalPopup.GetKey() == key and EM2.ExternalPopup.Close then
        EM2.ExternalPopup.Close()
    end
    return ok
end

function External.GetInspectorValues(key)
    local record = records[key]
    if not record then return nil end
    local frame = External.GetPositionFrame(key, true)
    if frame then
        local x, y, width, height = Util.FramePositionValues(frame)
        if x ~= nil then return record.label, x, y, width, height end
    end
    if frame and frame.GetLeft and frame.GetRight and frame.GetTop and frame.GetBottom then
        local left, right, top, bottom, height = MSUF.Geometry.Rect(frame, "inspector")
        if left and right and top and bottom then
            local ratio = 1
            --- Fallback when Core's shared geometry helper is unavailable:
            --- use the same frame-center X coordinate as native elements.
            local screenW = UIParent and UIParent.GetWidth and UIParent:GetWidth() or 0
            local screenH = UIParent and UIParent.GetHeight and UIParent:GetHeight() or 0
            local uiLeft, uiRight = left * ratio, right * ratio
            local centerX = screenW * 0.5
            return record.label,
                Round((uiLeft + uiRight) * 0.5 - centerX),
                Round(top * ratio - screenH * 0.5),
                Round(uiRight - uiLeft), Round(height)
        end
    end
    if record.getInspectorValues then
        local ok, values = Invoke(record, "getInspectorValues")
        if ok and type(values) == "table" then
            return record.label, values.x, values.y, values.width, values.height
        end
    end
    local state = Capture(record)
    return record.label, state and tonumber(state.x or state.offsetX), state and tonumber(state.y or state.offsetY),
        state and tonumber(state.width), state and tonumber(state.height)
end

--- MSUF's own adapters (owner "MSUF.*") hear about the session first.
--- Each callback is isolated so another owner's failure cannot skip teardown.
local function IsOwnListener(owner)
    return type(owner) == "string" and owner:sub(1, 5) == "MSUF."
end

local function NotifySession(enabled, reason)
    for owner, listener in pairs(listeners) do
        if IsOwnListener(owner) then Invoke(listener, "callback", enabled, reason) end
    end
    for _, record in pairs(records) do
        if record.onSessionChanged then Invoke(record, "onSessionChanged", enabled, reason) end
    end
    for owner, listener in pairs(listeners) do
        if not IsOwnListener(owner) then Invoke(listener, "callback", enabled, reason) end
    end
end

function External.NotifySessionStarted()
    if not sessionActive or not sessionNotificationPending then return false end
    sessionNotificationPending = false
    NotifySession(true, "enter")
    return true
end

function External.BeginSession(deferNotify)
    if sessionActive then return true end
    --- The session starts only with its entry snapshot complete, so a capture
    --- that raises leaves no half-filled snapshot for the next entry to reuse.
    local snapshot = {}
    activeBlizzardLayout = nil
    for _, record in pairs(records) do CaptureInto(snapshot, record) end
    sessionActive, sessionSnapshot, sessionNotificationPending = true, snapshot, true
    if not deferNotify then External.NotifySessionStarted() end
    return true
end

--- An owner without a readable state at entry (a read-only Blizzard preset) starts from the first one it has.
function External.CaptureLateState(owner)
    if not sessionActive then return end
    for _, record in pairs(owners[owner] or {}) do CaptureInto(sessionSnapshot, record) end
    SyncHistory()
end

function External.EndSession(outcome, discarded)
    if not sessionActive then return false end
    outcome = outcome == "discard" and "discard" or "save"
    if outcome == "discard" then
        local failed = false
        local targets = discarded and discarded.elements
        for key, state in pairs(sessionSnapshot) do
            local record, target = StateRecord(key), targets and targets[key]
            --- History itself warns about edits in a Blizzard layout that is no longer active.
            local inactive = targets and not target and record and key ~= record.key
            if record and not inactive and not Restore(record, target or state, "discard") then
                failed = true
            end
        end
        if failed then MSUF.Chat("warn", "Some add-on settings could not be restored. Check the affected elements.") end
    end
    sessionActive, sessionSnapshot, sessionNotificationPending, activeBlizzardLayout = false, nil, false, nil
    NotifySession(false, outcome)
    if discarded and MSUF.History then MSUF.History.SyncExternalHistoryState(true) end
    return true
end

-- Outside Edit Mode, history needs only the elements with saved changes.
function External.CaptureHistorySnapshot(keys)
    if not sessionActive and not keys then return nil end
    local snapshot = { _msufEditModeExternalHistory = true, elements = {} }
    if sessionNotificationPending then
        -- The entry capture precedes callbacks. History mutates its cursor, so
        -- copy the captured values while keeping the discard point independent.
        for key, state in pairs(sessionSnapshot) do snapshot.elements[key] = SafeCopy(state) end
    elseif sessionActive then
        for _, record in pairs(records) do CaptureInto(snapshot.elements, record) end
    else
        for key in pairs(keys) do
            local record = StateRecord(key)
            local state = record and Capture(record)
            if state and StateKey(record, state) == key then snapshot.elements[key] = state end
        end
    end
    return snapshot
end

function External.RestoreHistorySnapshot(snapshot, reason, keys)
    if type(snapshot) ~= "table" or snapshot._msufEditModeExternalHistory ~= true
        or type(snapshot.elements) ~= "table" then return false end
    local restored = true
    for key in pairs(keys or snapshot.elements) do
        local record, state = StateRecord(key), snapshot.elements[key]
        if record and state then
            if not Restore(record, state, reason or "history") then restored = false end
        elseif keys then
            restored = false
        end
    end
    Refresh()
    return restored
end

function External.CaptureHistoryState(key)
    local state = External.CaptureState(key)
    return state and { category = "external", key = key, data = state } or nil
end

function External.RestoreHistoryState(snapshot)
    local record = snapshot and records[snapshot.key]
    if not record then return false end
    local ok = Restore(record, snapshot.data, "history")
    if ok then Refresh() end
    return ok
end

API._BeginSession = External.BeginSession
API._NotifySessionStarted = External.NotifySessionStarted
API._CaptureLateState = External.CaptureLateState
API._EndSession = External.EndSession
API._CaptureHistorySnapshot = External.CaptureHistorySnapshot
API._RestoreHistorySnapshot = External.RestoreHistorySnapshot
MSUF.EditModeAPI = API
Export("MSUF_EditModeAPI", API)
