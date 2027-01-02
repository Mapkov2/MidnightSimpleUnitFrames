local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local KS = M.KeySet
local FILE = "Shell/Menu2/MSUF_Menu2_Bindings.lua"
local ApplyService = M.ApplyService or MSUF.Require("MSUF_Menu2_ApplyService", FILE)
if type(ApplyService) ~= "table" then error("MSUF Menu2 ApplyService missing") end

local CLASSPOWER_FULL_RUNTIME = { full = true, cdm = true }
-- The History and Reset siblings (MSUF_Menu2_Bindings_History.lua and
-- MSUF_Menu2_Bindings_Reset.lua) load right after this file and pick the
-- shared values published on M below instead of re-declaring them.
M.CLASSPOWER_FULL_RUNTIME = CLASSPOWER_FULL_RUNTIME

function M.ApplyPlayerPowerSource(reason)
    reason = reason or "MSUF2_PLAYER_POWER_SOURCE"
    MSUF.Require("MSUF_ApplyModules", FILE)()
    MSUF.Require("MSUF_ClassPower_Apply", FILE)(CLASSPOWER_FULL_RUNTIME)
    MSUF.UFPreview.RequestRefresh(reason)
    local preview = M._msuf2ClassPowerInlinePreview
    if preview and type(preview.Refresh) == "function" then preview.Refresh(preview) end
    return true
end

-- Menu2 binding/apply layer.
-- Owns DB accessors, pending apply coalescing, the page refreshers and the Bind*
-- family that page files use instead of calling globals directly for every
-- slider/toggle movement. Edit history (snapshots, undo/redo, transactions and
-- the SetUnitValue/SetGeneralValue write helpers) lives in
-- MSUF_Menu2_Bindings_History.lua and the page "Reset to defaults" logic in
-- MSUF_Menu2_Bindings_Reset.lua; both load right after this file and publish
-- through the same M table.
local refreshTask
local MENU_REFRESH_DELAY = 0.04
local MenuTimer = M.MenuTimer
local UNIT_KEYS = KS("player", "target", "targettarget", "focustarget", "focus", "pet", "pettarget", "boss", "arena")
M.UNIT_KEYS = UNIT_KEYS
local TEXT_SLOT_SIDES = { "Left", "Center", "Right" }
local TEXT_SLOT_SIDE_SET = { Left = true, Center = true, Right = true }
local DIRECT_TEXT_GROUP_ORDER = { "name", "hp", "power" }
local DIRECT_TEXT_GROUPS = {
    name = { single = true, basePrefix = "name", baseAliasPrefix = "nameText", directPrefix = "directName", defaultX = 4, defaultY = -4 },
    hp = { basePrefix = "hp", baseAliasPrefix = "hpText", directPrefix = "directHealth", slotPrefix = "hpText", legacySlotPrefix = "hp",
        defaultX = -4, defaultY = -4 },
    power = { basePrefix = "power", baseAliasPrefix = "powerText", directPrefix = "directPower", slotPrefix = "powerText", legacySlotPrefix = "power",
        defaultX = -4, defaultY = 4 },
}

local ProfileSystemNeedsInit = MSUF.History.ProfileSystemNeedsInit
M.ProfileSystemNeedsInit = ProfileSystemNeedsInit
M.EnsureDB = MSUF.History.EnsureDB
-- An unknown unit has no table: answering Player's for it wrote the setting of
-- a mistyped or unsupported unit into the Player frame.
function M.GetUnitDB(unit)
    unit = (unit == "tot") and "targettarget" or unit
    unit = (unit == "focus_target" or unit == "focustargettarget") and "focustarget" or unit
    if not UNIT_KEYS[unit] then return nil end
    local db = M.EnsureDB()
    db[unit] = db[unit] or {}
    return db[unit], db
end
function M.GetGeneralDB()
    local db = M.EnsureDB()
    db.general = db.general or {}
    return db.general, db
end
local function NumberOr(value, fallback)
    local n = tonumber(value)
    if n ~= nil then return n end
    return fallback or 0
end
local function TextDefault(spec, axis)
    return axis == "X" and (spec.defaultX or 0) or (spec.defaultY or 0)
end
local function TextBaseOffset(conf, spec, axis, overrideValue)
    if overrideValue ~= nil then return NumberOr(overrideValue, TextDefault(spec, axis)) end
    local value = conf and conf[spec.basePrefix .. "Offset" .. axis]
    if value == nil and spec.baseAliasPrefix then value = conf and conf[spec.baseAliasPrefix .. "Offset" .. axis] end
    return NumberOr(value, TextDefault(spec, axis))
end
local function TextSlotOffset(conf, spec, side, axis, overrideValue)
    if overrideValue ~= nil then return NumberOr(overrideValue, 0) end
    return NumberOr((conf and conf[spec.slotPrefix .. side .. "Offset" .. axis]) or (conf and conf[spec.legacySlotPrefix .. side .. "Offset" .. axis]), 0)
end
local function HasModernTextAxis(conf, spec, axis)
    if not conf then return false end
    if conf[spec.basePrefix .. "Offset" .. axis] ~= nil
        or (spec.baseAliasPrefix and conf[spec.baseAliasPrefix .. "Offset" .. axis] ~= nil) then return true end
    if not spec.single then
        for i = 1, #TEXT_SLOT_SIDES do
            local side = TEXT_SLOT_SIDES[i]
            if conf[spec.slotPrefix .. side .. "Offset" .. axis] ~= nil or conf[spec.legacySlotPrefix .. side .. "Offset" .. axis] ~= nil then return true end
        end
    end
    return false
end
local function DirectTextChangedKey(spec, changedKey)
    if changedKey == nil or changedKey == "directTextLayout" then return nil end
    local key = tostring(changedKey)
    local axis = key:match("^" .. spec.basePrefix .. "Offset([XY])$")
    if not axis and spec.baseAliasPrefix then axis = key:match("^" .. spec.baseAliasPrefix .. "Offset([XY])$") end
    if axis then return "base", axis end
    if not spec.single then
        local side
        side, axis = key:match("^" .. spec.slotPrefix .. "([A-Za-z]+)Offset([XY])$")
        if not side then side, axis = key:match("^" .. spec.legacySlotPrefix .. "([A-Za-z]+)Offset([XY])$") end
        if side and axis and TEXT_SLOT_SIDE_SET[side] then return "slot", axis, side end
    end
end
local function SyncDirectTextGroupOffsets(conf, group, changedKey, changedValue)
    if type(conf) ~= "table" or conf.directTextLayout ~= true then return false end
    local spec = DIRECT_TEXT_GROUPS[group]
    if not spec then return false end
    local kind, axis, changedSide = DirectTextChangedKey(spec, changedKey)
    if changedKey ~= nil and changedKey ~= "directTextLayout" and not kind then return false end
    local changed = false
    local function SetDirect(suffix, axis, value)
        local key = spec.directPrefix .. suffix .. "Offset" .. axis
        value = math.floor((tonumber(value) or 0) + 0.5)
        if conf[key] ~= value then
            conf[key] = value
            changed = true
        end
    end
    local function SyncAxis(axis, baseOverride)
        if baseOverride == nil and not HasModernTextAxis(conf, spec, axis) then return end
        local base = TextBaseOffset(conf, spec, axis, baseOverride)
        if spec.single then
            SetDirect("", axis, base)
            return
        end
        for i = 1, #TEXT_SLOT_SIDES do
            local side = TEXT_SLOT_SIDES[i]
            SetDirect(side, axis, base + TextSlotOffset(conf, spec, side, axis))
        end
    end
    if changedKey == nil or changedKey == "directTextLayout" then
        SyncAxis("X")
        SyncAxis("Y")
        return changed
    end
    if kind == "base" then
        SyncAxis(axis, changedValue)
        return changed
    end
    if kind == "slot" and changedSide then
        SetDirect(changedSide, axis, TextBaseOffset(conf, spec, axis) + TextSlotOffset(conf, spec, changedSide, axis, changedValue))
    end
    return changed
end
function M.SyncDirectTextOffsets(conf, changedKey, changedValue)
    local changed = false
    for i = 1, #DIRECT_TEXT_GROUP_ORDER do
        if SyncDirectTextGroupOffsets(conf, DIRECT_TEXT_GROUP_ORDER[i], changedKey, changedValue) then changed = true end
    end
    return changed
end
function M.SyncDirectPowerTextOffsets(conf, changedKey, changedValue)
    return SyncDirectTextGroupOffsets(conf, "power", changedKey, changedValue)
end
local IsConfigCombatLocked = M.IsConfigCombatLocked
function M.IsConfigCombatLocked(event)
    return IsConfigCombatLocked(event)
end
local ShowConfigCombatLockMessage = M.ShowConfigCombatLockMessage
--- A combat event handler passes its event (Kernel InCombat(event)): the
--- refusal then holds on the PLAYER_REGEN_DISABLED frame as well.
function M.BlockCombatAction(event)
    if not IsConfigCombatLocked(event) then return false end
    if event == "PLAYER_REGEN_DISABLED" then M.FlushSlider(true) end
    ShowConfigCombatLockMessage()
    return true
end
function M.StageFactoryReset()
    if M.BlockCombatAction and M.BlockCombatAction() then return false end
    MSUF.Require("MSUF_DoFullReset", FILE)({ skipReload = true })
    M.fixedPreviewExpanded = nil
    return true
end
local function BlockCombatAndRefresh(ctx)
    if not M.BlockCombatAction() then return false end
    M.Refresh(ctx)
    return true
end

-- A queued refresh is the MenuTimer task itself, never a separate flag: the
-- menu runtime cancels every pending task when the menu hides or combat starts,
-- and a flag set beside a cancelled task would refuse every later request.
local function TaskPending(task)
    return task ~= nil and task.active == true
end
local function MenuShown()
    return M.frame ~= nil and M.frame:IsShown() == true
end
local function RunMenuRefresh()
    refreshTask = nil
    if IsConfigCombatLocked() then return end
    if MenuShown() and M.Refresh then M.Refresh() end
end
local function QueueMenuRefresh()
    if TaskPending(refreshTask) then return end
    refreshTask = MenuTimer.NewTimer(MENU_REFRESH_DELAY, RunMenuRefresh)
end
local function CancelQueuedMenuRefresh()
    local task = refreshTask
    refreshTask = nil
    if task then task:Cancel() end
end
-- The History sibling notifies through the coalesced menu refresh and the
-- Reset sibling finishes a page reset with it; both pick these from M.
M.QueueMenuRefresh = QueueMenuRefresh
M.CancelQueuedMenuRefresh = CancelQueuedMenuRefresh
local function WidgetHistoryLabel(ctx, widget, fallback)
    if widget and widget._msuf2EditorHistoryWidget then widget = widget._msuf2EditorHistoryWidget end
    local fs = widget and (widget._msuf2Title or widget._msuf2Label)
    -- shown: the label is the control's own (translated) title, not a fallback key.
    if fs and fs.GetText then
        local text = fs.GetText(fs)
        if text and text ~= "" then return text, true end
    end
    if widget and widget.GetText then
        local text = widget.GetText(widget)
        if text and text ~= "" then return text, true end
    end
    return fallback or tostring((ctx and ctx.key) or "MSUF2 option")
end
-- The step label of a control's change: its editor's frame (SpecRows sets ctx.historyPlace) or its page, its title, the value.
local function WidgetStepLabel(ctx, widget, value, read, before)
    local label, shown = WidgetHistoryLabel(ctx, widget)
    -- A title that is no text (a stub of the test world) keeps the plain label, as before.
    if not shown or type(label) ~= "string" then return label, label end
    local function Place() return ctx and (ctx.historyPlace or ctx.key and M.Tr(M.GetMenuPageLabel(ctx.key))) or nil end
    return M.HistoryStepLabel(Place, label, value, read, before), label
end
local function OnOff(on) return M.Tr(on and "On" or "Off") end
local function SliderText(slider, value)
    local format = slider._msuf2FormatValue
    return format and format(value) or tostring(value)
end
local function WidgetHistorySource(ctx, widget, suffix)
    local explicit = widget and widget._msuf2CommandAction
        and widget._msuf2CommandAction.historySource
    if type(explicit) == "string" and explicit ~= "" then return explicit end
    local key = (ctx and ctx.key) or "page"
    local kind = widget and (widget._msuf2ControlKind or widget.GetObjectType and widget:GetObjectType()) or "control"
    local tail = tostring(key) .. ":" .. tostring(kind) .. ":" .. tostring(suffix or WidgetHistoryLabel(ctx, widget))
    if tostring(key):match("^gf_") then
        -- The Priority page names no group of its own: its steps must not carry the group the menu remembers.
        local scope = key == "gf_priority" and "priority"
            or M.GroupPage and M.GroupPage.CurrentScope and M.GroupPage.CurrentScope() or M.gfScope or "party"
        return "group:" .. tostring(scope) .. ":" .. tail
    end
    if tostring(key):match("^auras3") then return "auras:" .. tostring(M.auraScope or "shared") .. ":" .. tail end
    return tail
end
-- The setting a bound control declares names the profile root its setter
-- writes, so its undo step compares that root only (MSUF_Menu2_Bindings_History).
-- A setter that also writes other roots (a switch that restyles every unit)
-- declares historyScope = false and records whole-profile steps.
local function WidgetHistoryScope(widget)
    local command = widget and widget._msuf2CommandAction
    if not command or command.historyScope == false then return nil end
    local scope = command.historyScope
    if scope == "@group" then
        return "gf_" .. tostring(M.GroupPage and M.GroupPage.CurrentScope and M.GroupPage.CurrentScope() or M.gfScope or "party")
    end
    local key = scope or command.settingKey
    return type(key) == "string" and key ~= "" and key or nil
end
-- value: the new value as the control shows it (nil for a color).
local function CaptureWidgetChange(ctx, widget, value, fn, before)
    if ctx and ctx.prepareNativeHistory then ctx.prepareNativeHistory() end
    -- Inside a step under way (a slider drag) the step is named already: no label per tick.
    if M.IsHistoryCapturing() then return M.CaptureHistory(nil, WidgetHistorySource(ctx, widget), fn, WidgetHistoryScope(widget)) end
    local stepLabel, label = WidgetStepLabel(ctx, widget, value, nil, before)
    return M.CaptureHistory(stepLabel, WidgetHistorySource(ctx, widget, label), fn, WidgetHistoryScope(widget))
end
function M.AddRefresher(ctx, fn, key)
    if not (ctx and type(fn) == "function") then return end
    local refreshers = ctx.refreshers or (ctx.entry and ctx.entry.refreshers)
    if type(refreshers) ~= "table" then return end
    if key ~= nil then
        local seenKeys = ctx._msuf2RefresherKeys or (ctx.entry and ctx.entry._msuf2RefresherKeys)
        if not seenKeys then
            seenKeys = {}
            if ctx.entry then ctx.entry._msuf2RefresherKeys = seenKeys else ctx._msuf2RefresherKeys = seenKeys end
        end
        key = tostring(key)
        if seenKeys[key] then return fn end
        seenKeys[key] = true
    end
    local seenFns = ctx._msuf2RefresherFns or (ctx.entry and ctx.entry._msuf2RefresherFns)
    if not seenFns then
        seenFns = {}
        if ctx.entry then ctx.entry._msuf2RefresherFns = seenFns else ctx._msuf2RefresherFns = seenFns end
    end
    if seenFns[fn] then return fn end
    seenFns[fn] = true
    refreshers[#refreshers + 1] = fn
    return fn
end
local function ResolveRefreshEntry(ctx)
    if ctx and ctx.entry then return ctx.entry end
    return M.activeKey and M.cache and M.cache[M.activeKey] or nil
end
local function RunRefreshList(refreshers)
    if type(refreshers) ~= "table" then return end
    for i = 1, #refreshers do
        local fn = refreshers[i]
        if type(fn) == "function" then fn() end
    end
end
local activeRefreshTask
local function RunActiveRefresh()
    activeRefreshTask = nil
    local active = ResolveRefreshEntry()
    if active then M.RunEntryRefreshers(active) end
end
function M.RequestRefresh(ctx, reason)
    -- A closed menu only marks its data stale: every show path runs the page
    -- refreshers against the newer revision, so nothing wakes while it is hidden.
    if not MenuShown() then
        M.MarkMenuDataDirty(reason or "request-refresh")
        return true
    end
    local entry = ResolveRefreshEntry(ctx)
    if entry then
        M.MarkMenuDataDirty(reason or "request-refresh")
        if TaskPending(entry._msuf2RefreshQueued) then return true end
        -- Refreshers are entry-local and de-duplicated, so rebuilding one page does not force
        -- all Menu2 controls to resync.
        entry._msuf2RefreshQueued = MenuTimer.After(MENU_REFRESH_DELAY, function()
            entry._msuf2RefreshQueued = nil
            -- A page switch can beat the timer. Its dirty revision still refreshes it on return.
            if entry._msuf2Invalidated or not MenuShown() or entry ~= ResolveRefreshEntry() then return end
            M.RunEntryRefreshers(entry)
        end)
        return true
    end
    if TaskPending(activeRefreshTask) then return true end
    M.MarkMenuDataDirty(reason or "request-refresh")
    activeRefreshTask = MenuTimer.After(MENU_REFRESH_DELAY, RunActiveRefresh)
    return true
end
function M.Refresh(ctx)
    M.MarkMenuDataDirty("refresh")
    local entry = ResolveRefreshEntry(ctx)
    if entry and M.RunEntryRefreshers then
        M.RunEntryRefreshers(entry, { force = true })
        return
    end
    local refreshers = ctx and ctx.refreshers
    if not refreshers then refreshers = entry and entry.refreshers end
    RunRefreshList(refreshers)
end
local function MarkCommandSearchDirty()
    if M.SearchBridge and type(M.SearchBridge.MarkSearchIndexDirty) == "function" then
        M.SearchBridge.MarkSearchIndexDirty()
    elseif M.Search and type(M.Search.MarkIndexDirty) == "function" then
        M.Search.MarkIndexDirty()
    end
end
-- metadata is optional and backward-compatible. Stable controlId/identityKey
-- and settingKey/actionKey/navigationKey values flow into the runtime-control
-- catalog. The command keeps only what is read back: its identity and source
-- (catalog, colour shortcuts, history source) and get/set, which
-- classify a bound control as a setting.
local function NewCommandAction(ctx, widget, kind, getValue, setValue, opts)
    return {
        kind = kind,
        ctxKey = ctx and ctx.key,
        controlId = opts.controlId or widget._msuf2ControlId,
        settingKey = opts.settingKey,
        actionKey = opts.actionKey,
        navigationKey = opts.navigationKey,
        historySource = opts.historySource,
        historyScope = opts.historyScope,
        searchSettingKeys = opts.searchSettingKeys,
        searchSettingKeyPatterns = opts.searchSettingKeyPatterns,
        classification = opts.classification,
        get = getValue,
        set = setValue,
        bindingOptions = opts,
        sourceFn = function(label)
            return WidgetHistorySource(ctx, widget, label)
        end,
    }
end
-- The command a bound control carries, for a control the editor binds by hand (a list switch).
M.NewCommandAction = NewCommandAction
local function AttachCommandAction(ctx, widget, kind, getValue, setValue, opts)
    if not widget then return end
    opts = type(opts) == "table" and opts or {}
    M.DeclareExactSearchPreparation(widget, opts)
    local command = NewCommandAction(ctx, widget, kind, getValue, setValue, opts)
    widget._msuf2CommandAction = command
    if M.EditorRows and M.EditorRows.Owns(widget) then
        if (kind == "slider" or kind == "color") and M.AttachEditorOutlineGear then M.AttachEditorOutlineGear(widget, kind) end
        return
    end
    if M.ConsiderOutlineOverview and kind ~= "textinput" then
        M.ConsiderOutlineOverview(widget, opts)
    end
    M.RegisterRuntimeControl(widget, {
        controlId = command.controlId,
        pageKey = ctx and ctx.key,
        kind = kind,
        label = opts.label or widget._msuf2SearchText or widget._msuf2SearchTitle,
        identityLabel = widget._msuf2SearchText or widget._msuf2SearchTitle or opts.label,
        identityKey = opts.identityKey,
        controlPath = opts.controlPath,
        settingKey = command.settingKey,
        actionKey = command.actionKey,
        actionInputArg = opts.actionInputArg,
        actionFixedArgs = opts.actionFixedArgs,
        anchor = opts.anchor,
        navigationKey = command.navigationKey,
        searchSettingKeys = command.searchSettingKeys,
        searchSettingKeyPatterns = command.searchSettingKeyPatterns,
        classification = command.classification,
        confirmRequired = opts.confirmRequired == true,
        command = command,
    }, "binding")
    MarkCommandSearchDirty()
end
local function AddRefreshCall(ctx, fn, a, b) if type(fn) == "function" then return M.AddRefresher(ctx, function() return fn(a, b) end) end end
-- A single pointer owns the drag. The scheduler deduplicates this stable
-- callback. Release and hide can drain it before the next frame.
local RunNextFrame = MSUF.Require("MSUF_RunNextFrame", FILE)
local pendingValue, pendingBefore, pendingPage
local function FlushSlider(discard)
    local slider, value, before, page = M.pendingSlider, pendingValue, pendingBefore, pendingPage
    M.pendingSlider, pendingValue, pendingBefore, pendingPage = nil, nil, nil, nil
    if not slider or discard or IsConfigCombatLocked() or page ~= M.activeKey then return end
    if not M.IsHistoryTransactionActive(slider._msuf2HistoryToken) then return end
    slider:_msuf2ApplySliderValue(value, before, true)
end
M.FlushSlider = FlushSlider

local function RefreshSlider(slider, getValue)
    local value = tonumber(getValue()) or 0
    if M.pendingSlider == slider then
        if pendingBefore == value and pendingPage == M.activeKey then return end
        FlushSlider(true)
    end
    -- A saved base placement must survive refresh. Let + move from it
    -- to 1, then retire this extra detent once the user has left it.
    if slider._msuf2ManualLayer and (value == 0) ~= (slider._msuf2BaseLayer == true) then
        slider._msuf2BaseLayer = value == 0
        slider._msuf2Refreshing = true
        slider:SetMinMaxValues(value == 0 and 0 or 1, 30)
        slider._msuf2Refreshing = nil
    end
    local current = slider.GetValue and tonumber(slider:GetValue()) or nil
    if current ~= nil and math.abs(current - value) < 0.0001 then
        if slider.editBox and slider._msuf2FormatValue and not slider._msuf2Editing then slider.editBox:SetText(slider._msuf2FormatValue(value)) end
        if slider._msuf2UpdateFill then slider:_msuf2UpdateFill() end
        return
    end
    slider._msuf2Refreshing = true
    slider:SetValue(value)
    if slider.editBox and slider._msuf2FormatValue then slider.editBox:SetText(slider._msuf2FormatValue(value)) end
    if slider._msuf2UpdateFill then slider:_msuf2UpdateFill() end
    slider._msuf2Refreshing = nil
end
local function RegisterVisibleSliderRefresh(ctx, slider, refresh)
    local owner = ctx and (ctx.entry or ctx)
    if not (owner and slider and type(refresh) == "function") then return refresh end
    local refreshers = owner._msuf2VisibleSliderRefreshers
    if type(refreshers) ~= "table" then
        refreshers = {}
        owner._msuf2VisibleSliderRefreshers = refreshers
    end
    refreshers[slider] = refresh
    return refresh
end
function M.RefreshVisibleSliders(reason)
    local entry = ResolveRefreshEntry()
    local refreshers = entry and entry._msuf2VisibleSliderRefreshers
    if type(refreshers) ~= "table" or entry._msuf2Invalidated then return false end
    local refreshed = false
    for slider, refresh in pairs(refreshers) do
        if slider and type(refresh) == "function" then
            refresh()
            refreshed = true
        end
    end
    return refreshed
end
local function RefreshValueControl(control, getValue) control:SetValue(getValue()) end
local function RefreshTextInput(editBox, getValue)
    if editBox:HasFocus() then return end
    local text = tostring(getValue() or "")
    if editBox._msuf2RefreshTextOnChange and editBox:GetText() == text then return end
    editBox:SetText(text)
end
function M.BindToggle(ctx, widget, getValue, setValue, metadata)
    if not widget then return end
    AttachCommandAction(ctx, widget, "toggle", getValue, setValue, metadata)
    local function SyncFromValue(self)
        local value = getValue() and true or false
        self:SetChecked(value)
        return value
    end
    widget:SetScript("OnClick", function(self)
        if BlockCombatAndRefresh(ctx) then
            SyncFromValue(self)
            return
        end
        local currentValue = getValue() and true or false
        local nextValue = not currentValue
        CaptureWidgetChange(ctx, self, OnOff(nextValue), function()
            setValue(nextValue)
        end, OnOff(currentValue))
        SyncFromValue(self)
    end)
    AddRefreshCall(ctx, SyncFromValue, widget)
end
local function SliderPointerDragActive(self)
    if self._msuf2SliderActive == true then return true end
    local isMouseButtonDown = IsMouseButtonDown
    return type(isMouseButtonDown) == "function"
        and self.IsMouseOver and self:IsMouseOver()
        and isMouseButtonDown("LeftButton") == true
end
function M.BindSlider(ctx, slider, getValue, setValue, metadata)
    if not slider then return end
    AttachCommandAction(ctx, slider, "slider", getValue, setValue, metadata)
    if slider._msuf2PreviewRange then return end
    local function BeginSliderHistory(self)
        if BlockCombatAndRefresh(ctx) then return end
        if self._msuf2Refreshing or self._msuf2HistoryTransaction then return end
        -- The drag's history transaction opens here and is marked on the slider
        -- until the interaction ends; inline, as every slider press runs it.
        if not M.BeginHistoryTransaction then return end
        if ctx and ctx.prepareNativeHistory then ctx.prepareNativeHistory() end
        -- The step names the value the drag ended on: the last one it wrote (the step is made a tick after the release, when
        -- getValue may already read another frame's row).
        self._msuf2HistoryValue = nil
        local stepLabel, label = WidgetStepLabel(ctx, self, nil, function()
            return SliderText(self, self._msuf2HistoryValue or tonumber(getValue()) or self:GetValue())
        end, SliderText(self, tonumber(getValue()) or self:GetValue()))
        -- The queued value writes through CaptureWidgetChange, so this transaction is announced.
        local started, token = M.BeginHistoryTransaction(stepLabel, WidgetHistorySource(ctx, self, label), WidgetHistoryScope(self), true)
        if started then self._msuf2HistoryTransaction, self._msuf2HistoryToken = true, token end
    end
    local function CommitSliderHistory(self)
        if M.pendingSlider == self then FlushSlider() end
        local token = self._msuf2HistoryToken
        if not token then return end
        self._msuf2HistoryTransaction, self._msuf2HistoryToken = nil, nil
        -- Keep the transaction open through the complete native MouseUp event.
        -- Some Slider implementations deliver their final OnValueChanged after
        -- OnMouseUp; committing on the next event tick folds that value into the
        -- same single Undo/Redo step without any recurring timer or idle work.
        MenuTimer.After(0, function()
            if M.IsHistoryTransactionActive(token) then M.CommitHistoryTransaction() end
        end)
    end
    slider._msuf2BeginSliderHistory = BeginSliderHistory
    slider._msuf2CommitSliderHistory = CommitSliderHistory
    slider:HookScript("OnMouseDown", BeginSliderHistory)
    slider:HookScript("OnMouseUp", CommitSliderHistory)
    slider:HookScript("OnHide", CommitSliderHistory)
    local writing
    local function Write() setValue(writing) end
    local function ApplyValue(self, value, current, queued)
        if queued and current ~= (tonumber(getValue()) or 0) then
            RefreshSlider(self, getValue)
            return
        end
        if self._msuf2BaseLayer and value >= 1 then
            self._msuf2BaseLayer = nil
            self:SetMinMaxValues(1, 30)
        end
        local single = not M.IsHistoryCapturing()
        writing = value
        CaptureWidgetChange(ctx, self, single and SliderText(self, value) or nil, Write,
            single and SliderText(self, current) or nil)
        if self._msuf2HistoryTransaction then self._msuf2HistoryValue = value end
    end
    slider._msuf2ApplySliderValue = ApplyValue
    slider:HookScript("OnValueChanged", function(self, value)
        if self._msuf2Refreshing then return end
        if BlockCombatAndRefresh(ctx) then return end
        if self._msuf2Step and self._msuf2Step >= 1 then value = math.floor(value + 0.5) end
        local current = M.pendingSlider == self and pendingBefore or tonumber(getValue()) or 0
        if math.abs(current - value) < 0.0001 then
            if M.pendingSlider == self then FlushSlider(true) end
            return
        end
        -- The first native tick can precede OnMouseDown. Non-drag changes
        -- (edit box, wheel and step buttons) still write synchronously.
        if not self._msuf2HistoryTransaction and SliderPointerDragActive(self) then BeginSliderHistory(self) end
        -- A draft paints its own preview and commits on release. Queuing a model
        -- write here could replay it against another row or profile.
        if self._msuf2PreviewDrag and SliderPointerDragActive(self) then return self._msuf2PreviewDrag(value) end
        if not self._msuf2HistoryTransaction then return ApplyValue(self, value, current) end
        if M.pendingSlider ~= self then
            if M.pendingSlider then FlushSlider() end
            if M.cursorSlider ~= self then RunNextFrame(FlushSlider) end
        end
        M.pendingSlider, pendingValue, pendingBefore, pendingPage = self, value, current, M.activeKey
    end)
    -- Keep the bound model refresh reachable for narrow external sync paths
    -- (for example Edit Mode position drags) without refreshing the whole page.
    slider._msuf2RefreshFromModel = RegisterVisibleSliderRefresh(ctx, slider,
        AddRefreshCall(ctx, RefreshSlider, slider, getValue))
end
function M.BindSegment(ctx, segment, getValue, setValue, metadata)
    if not segment then return end
    AttachCommandAction(ctx, segment, "segment", getValue, setValue, metadata)
    for i = 1, #(segment.buttons or {}) do
        local btn = segment.buttons[i]
        btn:SetScript("OnClick", function(self)
            if BlockCombatAndRefresh(ctx) then return end
            local before = getValue()
            if before == self._msuf2Value and not (metadata and metadata.reapplySelection) then
                segment:SetValue(self._msuf2Value)
                return
            end
            M.Widgets.BeginSelectionMotion(self, self._msuf2Value)
            -- A view tab can finish a pending edit, but switching it writes no profile setting.
            if metadata and metadata.classification == "ephemeral" and metadata.historyMode == "none"
                and not metadata.settingKey and metadata.historyScope == nil then
                if ctx and ctx.prepareNativeHistory then ctx.prepareNativeHistory() end
                setValue(self._msuf2Value)
            else
                local old
                for _, item in ipairs(segment.buttons) do
                    if item._msuf2Value == before then old = item:GetText() break end
                end
                CaptureWidgetChange(ctx, segment, self:GetText(), function()
                    setValue(self._msuf2Value)
                end, old)
            end
            segment:SetValue(self._msuf2Value)
        end)
    end
    AddRefreshCall(ctx, RefreshValueControl, segment, getValue)
end
function M.BindDropdown(ctx, dropdown, getValue, setValue, metadata)
    if not dropdown then return end
    AttachCommandAction(ctx, dropdown, "dropdown", getValue, setValue, metadata)
    dropdown:SetOnValueChanged(function(value)
        if BlockCombatAndRefresh(ctx) then
            if type(getValue) == "function" then dropdown:SetValue(getValue()) end
            return
        end
        local before
        if type(getValue) == "function" then before = getValue() end
        if getValue and before == value and not (metadata and metadata.reapplySelection) then
            dropdown:SetValue(value)
            return
        end
        CaptureWidgetChange(ctx, dropdown, dropdown.TextFor and dropdown:TextFor(value), function()
            setValue(value)
        end, before ~= nil and dropdown.TextFor and dropdown:TextFor(before) or nil)
        if type(getValue) == "function" then
            dropdown:SetValue(getValue())
        else
            dropdown:SetValue(value)
        end
    end)
    AddRefreshCall(ctx, RefreshValueControl, dropdown, getValue)
end
function M.BindTextInput(ctx, editBox, getValue, setValue, commitOnBlur, metadata)
    if not editBox then return end
    if type(commitOnBlur) == "table" and metadata == nil then
        metadata = commitOnBlur
        commitOnBlur = metadata.commitOnBlur
    end
    AttachCommandAction(ctx, editBox, "textinput", getValue, setValue, metadata)
    editBox._msuf2CommitOnBlur = commitOnBlur and true or false
    editBox:SetOnValueCommitted(function(value)
        if BlockCombatAndRefresh(ctx) then return end
        if tostring(getValue() or "") == tostring(value or "") then return end
        CaptureWidgetChange(ctx, editBox, value, function()
            setValue(value or "")
        end)
    end)
    AddRefreshCall(ctx, RefreshTextInput, editBox, getValue)
end
function M.BindColor(ctx, colorButton, getRGB, setRGB, metadata)
    if not colorButton then return end
    AttachCommandAction(ctx, colorButton, "color", getRGB, setRGB, metadata)
    local function BeginColorHistory(self)
        if BlockCombatAndRefresh(ctx) then return end
        if not M.BeginHistoryTransaction or M.IsHistoryTransactionActive(self._msuf2ColorHistoryToken) then return end
        local stepLabel, label = WidgetStepLabel(ctx, self)
        -- Every pick writes through CaptureWidgetChange: the transaction is announced. The Suite reads the boolean.
        local started, token = M.BeginHistoryTransaction(stepLabel, WidgetHistorySource(ctx, self, label), WidgetHistoryScope(self), true)
        self._msuf2ColorHistoryTransaction, self._msuf2ColorHistoryToken = started or nil, token
    end
    -- revert: a cancelled pick whose color keeps no state of its own. The step and all it saved go, also for a color never set.
    local function CommitColorHistory(self, revert, valuesOnly)
        local token = self._msuf2ColorHistoryToken
        if not token then return end
        self._msuf2ColorHistoryTransaction, self._msuf2ColorHistoryToken = nil, nil
        if revert == true then M.RevertHistoryTransaction(token, valuesOnly)
        elseif M.IsHistoryTransactionActive(token) then M.CommitHistoryTransaction() end
    end
    colorButton._msuf2BeginColorInteraction = BeginColorHistory
    colorButton._msuf2CommitColorInteraction = CommitColorHistory
    colorButton._msuf2GetColorOpacity = function()
        if type(getRGB) ~= "function" then return nil end
        local _, _, _, alpha = getRGB()
        return type(alpha) == "number" and alpha or nil
    end
    local function RefreshColor()
        if type(getRGB) ~= "function" then return end
        local r, g, b, alpha = getRGB()
        colorButton._msuf2ColorHasOpacity = type(alpha) == "number"
        colorButton:SetRGB(r or 1, g or 1, b or 1)
    end
    colorButton:SetOnColorChanged(function(r, g, b, alpha)
        if BlockCombatAndRefresh(ctx) then
            RefreshColor()
            return
        end
        local currentAlpha
        if type(getRGB) == "function" then
            local cr, cg, cb, ca = getRGB()
            currentAlpha = ca
            local alphaUnchanged = alpha == nil
                or (type(ca) == "number" and math.abs(ca - alpha) < 0.0001)
            if math.abs((cr or 1) - (r or 1)) < 0.0001
                and math.abs((cg or 1) - (g or 1)) < 0.0001
                and math.abs((cb or 1) - (b or 1)) < 0.0001
                and alphaUnchanged
            then
                RefreshColor()
                return
            end
        end
        local nextAlpha = alpha
        if nextAlpha == nil and type(currentAlpha) == "number" then nextAlpha = currentAlpha end
        CaptureWidgetChange(ctx, colorButton, nil, function()
            if type(setRGB) == "function" then setRGB(r, g, b, nextAlpha) end
        end)
        RefreshColor()
    end)
    -- A reset that removes a saved color instead of writing one: the combat guard and history step of a pick.
    colorButton._msuf2ResetColor = function(reset)
        if not BlockCombatAndRefresh(ctx) then CaptureWidgetChange(ctx, colorButton, nil, reset) end
        RefreshColor()
    end
    colorButton:HookScript("OnHide", CommitColorHistory)
    M.AddRefresher(ctx, RefreshColor)
    RefreshColor()
    local widgets = M.Widgets
    if widgets and type(widgets.AttachBoundColorToCollapsible) == "function" then
        widgets.AttachBoundColorToCollapsible(ctx, colorButton)
    end
end
