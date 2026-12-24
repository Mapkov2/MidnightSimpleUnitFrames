--- Auras3/EditMode_Drag: drag capture, throttled layout writes and reversible native mouse forwarding.
--- Registered at load time; the original entrypoint owns initialization order.
local addonName, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Auras3/MSUF_Auras3_EditMode_Drag.lua")
local A3 = MSUF.MSUF_Auras3
local function RestoreCombatAuraAlpha(element, unit, hidden, queueMouseRestore)
    if not hidden and element._msufA3EditModeAlpha ~= nil then
        element:SetAlpha(element._msufA3EditModeAlpha)
        queueMouseRestore(unit)
    end
end

A3.EditModeModules.Drag = function(config, layout, IsEditModeActive, IsConfigBlocked, RequestUnitFrameMenuPreview)
local type, tonumber, tostring, pairs = type, tonumber, tostring, pairs
local math_max, math_abs = math.max, math.abs
local CreateFrame = CreateFrame
local UIParent = UIParent
local C_Timer = C_Timer
local issecretvalue = issecretvalue
local InCombatLockdown = InCombatLockdown
-- Native aura buttons are Blizzard-owned; a raised accessor is a normal miss.
local EM = A3.EditMode
local ExportPublic = MSUF.ExportPublic
local CALLER = "Auras3/MSUF_Auras3_EditMode_Drag.lua"
local EM2 = MSUF.EditModeController
local SyncPositionPopup = MSUF.Require("MSUF_SyncAuras3PositionPopup", CALLER)
local MAX_ARENA_FRAMES = tonumber(MSUF.Client.MaxArenaOpponents) or 3
-- SetOnUpdateMode takes an Enum.OnUpdateMode value, not a name; a string argument leaves the
-- driver disabled and silently kills the drag OnUpdate.
local Enum = Enum
local ONUPDATE_MODE_DISABLED = (Enum and Enum.OnUpdateMode and Enum.OnUpdateMode.Disabled) or 0
local ONUPDATE_MODE_RUN_WHEN_VISIBLE = (Enum and Enum.OnUpdateMode and Enum.OnUpdateMode.RunWhenVisible) or 1
local AURA_DRAG_RUNTIME_INTERVAL = 0.05
local AURA_PENDING_DRAG_THRESHOLD = 3
local Round = config.Round
local NormalizeKind = config.NormalizeKind
local CustomItem = config.CustomItem
local EnsureDB = config.EnsureDB
local GetLayout = config.GetLayout
local ReadGroupConfig = config.ReadGroupConfig
local BOSS_UNITS = config.BOSS_UNITS
local ARENA_UNITS = config.ARENA_UNITS
local GROUPS = config.GROUPS
local GetFrame = layout.GetFrame
local ApplyGroupScaleForFrame = layout.ApplyGroupScaleForFrame
local PositionPreviewGroup = layout.PositionPreviewGroup
local function WriteOffset(auras, unit, kind, x, y)
    kind = NormalizeKind(kind)
    local spec = GROUPS[kind]
    if spec and spec.customIndex then
        local item = CustomItem(unit, spec.customIndex, true)
        if not item then return end
        item.placed = type(item.placed) == "table" and item.placed or {}
        item.placed.x = Round(x)
        item.placed.y = Round(y)
        return
    end
    local layout = GetLayout(auras, unit, true)
    if not layout then return end
    layout[spec.xKey] = Round(x)
    layout[spec.yKey] = Round(y)
end

--- Older profiles may store only group-lane offsets/sizes. When a user drags a
--- lane in edit mode, promote the effective runtime position back into the
--- per-unit layout so future edits are stable and visible in the menu model.
local function PromoteRuntimeLayout(unit, kind)
    -- Kept as a call-site compatibility no-op. Unit lanes already persist the
    -- exact lane keys; promoting them into generic unit-wide aliases would
    -- recreate the retired Shared-era ownership path.
end

local function ApplyDragUnit(auras, unit, moverKind, x, y)
    WriteOffset(auras, unit, moverKind, x, y)
    local other = EM.groups and EM.groups[unit] and EM.groups[unit][moverKind]
    local frame = other and GetFrame(unit)
    if frame and other._msufA3PreviewAnchor then
        -- Preserve the painted footprint between refreshes, including both joined bar lanes.
        ApplyGroupScaleForFrame(other, frame)
        PositionPreviewGroup(other, frame, other._msufA3PreviewAnchor, x, y, other._msufA3PreviewWidth, other._msufA3PreviewHeight)
    end
end

local function IsSharedCustomAuraLane(kind)
    local spec = GROUPS[kind]
    return spec ~= nil and spec.customIndex ~= nil
end

local function RefreshAffectedRuntimeUnits(unit, shared, moverKind)
    local sharedCustomContainer = IsSharedCustomAuraLane(moverKind)
    if BOSS_UNITS[unit] and shared and (shared.bossEditTogether ~= false or sharedCustomContainer) then
        for i = 1, 5 do
            A3.RefreshUnit("boss" .. i)
        end
    elseif ARENA_UNITS[unit] and shared and (shared.arenaEditTogether ~= false or sharedCustomContainer) then
        for i = 1, MAX_ARENA_FRAMES do
            A3.RefreshUnit("arena" .. i)
        end
    elseif unit then
        A3.RefreshUnit(unit)
    end
end

local function ShouldFlushDragRuntime(self, elapsed)
    self._dragRuntimeElapsed = (tonumber(self._dragRuntimeElapsed) or AURA_DRAG_RUNTIME_INTERVAL) + (tonumber(elapsed) or 0)
    if self._dragRuntimeElapsed < AURA_DRAG_RUNTIME_INTERVAL then
        self._dragRuntimePending = true
        return false
    end
    self._dragRuntimeElapsed = 0
    self._dragRuntimePending = nil
    return true
end

local function FlushDragRuntime(self, baseUnit, shared, reason, force)
    if not force and not ShouldFlushDragRuntime(self, self and self._lastDragElapsed) then return end
    RefreshAffectedRuntimeUnits(baseUnit, shared, self and self._msufA3MoverKind)
    RequestUnitFrameMenuPreview(reason or "AURAS3_EDITMODE_DRAG")
    SyncPositionPopup(baseUnit)
end

--- Drag writes are throttled by value equality and blocked in combat. Boss aura
--- lanes can be edited together, but the persisted value is still written to
--- each boss unit so the runtime path stays simple.
local function ApplyDragDelta(self, dx, dy, elapsed)
    if IsConfigBlocked() then return end
    local auras = self._dragAuras
    local shared = self._dragShared
    if not (auras and shared) then
        auras, shared = EnsureDB()
        self._dragAuras = auras
        self._dragShared = shared
    end
    if not auras or not shared then return end
    local startX = self._dragStartOffsetX or 0
    local startY = self._dragStartOffsetY or 0
    local x = Round(startX + dx)
    local y = Round(startY + dy)
    if self._lastDragX == x and self._lastDragY == y then return end
    self._lastDragX = x
    self._lastDragY = y
    self._lastDragElapsed = tonumber(elapsed) or 0
    local baseUnit = self._msufA3Unit
    local moverKind = self._msufA3MoverKind

    local sharedCustomContainer = IsSharedCustomAuraLane(moverKind)
    if BOSS_UNITS[baseUnit] and (shared.bossEditTogether ~= false or sharedCustomContainer) then
        for i = 1, 5 do
            ApplyDragUnit(auras, "boss" .. i, moverKind, x, y)
        end
    elseif ARENA_UNITS[baseUnit] and (shared.arenaEditTogether ~= false or sharedCustomContainer) then
        for i = 1, MAX_ARENA_FRAMES do
            ApplyDragUnit(auras, "arena" .. i, moverKind, x, y)
        end
    elseif baseUnit then
        ApplyDragUnit(auras, baseUnit, moverKind, x, y)
    end
    FlushDragRuntime(self, baseUnit, shared, "AURAS3_EDITMODE_DRAG", false)
end

--- Every held frame, and once more on release: the last travel falls between two frames.
local function FollowCursor(me, elapsed)
    local uiScale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local mx, my = GetCursorPosition()
    if not (mx and my) then return end
    mx, my = mx / uiScale, my / uiScale
    local dx = mx - (me._dragStartCursorX or mx)
    local dy = my - (me._dragStartCursorY or my)
    if not me._dragMoved then
        if (dx * dx + dy * dy) < 9 then return end
        me._dragMoved = true
    end

    local Snap = EM2 and EM2.Snap
    if Snap and Snap.IsEnabled and Snap.IsEnabled() and Snap.Apply then
        local sx, sy = Snap.Apply((me._snapStartCX or 0) + dx, (me._snapStartCY or 0) + dy, me._snapHW or 0, me._snapHH or 0, me._msufA3SnapName)
        dx = sx - (me._snapStartCX or 0)
        dy = sy - (me._snapStartCY or 0)
    end
    local frameScale = tonumber(me._dragFrameScale) or tonumber(me._msufA3FrameScale) or 1
    if frameScale <= 0 then frameScale = 1 end
    ApplyDragDelta(me, dx / frameScale, dy / frameScale, elapsed)
    if Snap then Snap.ShowGaps(dx, dy) end
end

local function AuraGroupDragOnUpdate(me, elapsed)
    if not me._dragging then
        MSUF.EditModeKinds.Detach(me)
        if me.SetOnUpdateMode then me:SetOnUpdateMode(ONUPDATE_MODE_DISABLED) end
        return
    end
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
        local handler = me:GetScript("OnMouseUp")
        if handler then handler(me, "LeftButton") end
        return
    end
    FollowCursor(me, elapsed)
end

local activeAuraDragGroup
local activeTickerAuraGroup
local pendingAuraDragFrame
local pendingAuraDragGroup
local pendingAuraDragStartX
local pendingAuraDragStartY
local auraDragCaptureFrame
local BeginAuraGroupDrag
local EndAuraGroupDrag
local pressedGroup, pressedButton, pressX, pressY

local AURA_KEY_PREFIX = "a3:"

local function HasAuraGroupKey(key)
    return type(key) == "string" and key:sub(1, 3) == AURA_KEY_PREFIX
end

local function ParseAuraGroupKey(key)
    if not HasAuraGroupKey(key) then return nil end
    local sep = key:find(":", 4, true)
    if not sep then return nil end
    return key:sub(4, sep - 1), key:sub(sep + 1)
end

local function AuraGroupKey(unit, kind)
    if not (unit and kind) then return nil end
    local _, shared = EnsureDB()
    local sharedCustomContainer = IsSharedCustomAuraLane(kind)
    if BOSS_UNITS[unit] and shared and (shared.bossEditTogether ~= false or sharedCustomContainer) then
        unit = "boss1"
    elseif ARENA_UNITS[unit] and shared and (shared.arenaEditTogether ~= false or sharedCustomContainer) then
        unit = "arena1"
    end
    return AURA_KEY_PREFIX .. tostring(unit) .. ":" .. tostring(kind)
end

local function ResolveAuraGroup(key)
    local unit, kind = ParseAuraGroupKey(key)
    if not (unit and kind and EM.groups) then return nil end
    local byUnit = EM.groups[unit]
    local group = byUnit and byUnit[kind]
    if group and group.IsShown and group:IsShown() then return group end
    local _, shared = EnsureDB()
    local sharedCustomContainer = IsSharedCustomAuraLane(kind)
    if BOSS_UNITS[unit] and shared and (shared.bossEditTogether ~= false or sharedCustomContainer) then
        for i = 1, 5 do
            local g = EM.groups["boss" .. i] and EM.groups["boss" .. i][kind]
            if g and g.IsShown and g:IsShown() then return g end
        end
    elseif ARENA_UNITS[unit] and shared and (shared.arenaEditTogether ~= false or sharedCustomContainer) then
        for i = 1, MAX_ARENA_FRAMES do
            local g = EM.groups["arena" .. i] and EM.groups["arena" .. i][kind]
            if g and g.IsShown and g:IsShown() then return g end
        end
    end
    return group
end

local function ResetGroupDragFields(group)
    if not group then return end
    group._dragAuras = nil
    group._dragShared = nil
    group._dragRuntimeElapsed = nil
    group._dragRuntimePending = nil
    group._lastDragElapsed = nil
    group._lastDragX = nil
    group._lastDragY = nil
end

local function ApplyGroupMemberDrag(d, cx, cy)
    if IsConfigBlocked() or not d or not d.group then return false end
    local frameScale = tonumber(d.frameScale) or 1
    if frameScale <= 0 then frameScale = 1 end
    ApplyDragDelta(d.group, (cx - d.startCX) / frameScale, (cy - d.startCY) / frameScale, 0.016)
    return true
end

local function CommitGroupMemberDrag(d, cx, cy)
    local group = d and d.group
    if not group then return false end
    if not IsConfigBlocked() then
        ApplyGroupMemberDrag(d, cx, cy)
        local _, shared = EnsureDB()
        RefreshAffectedRuntimeUnits(group._msufA3Unit, shared, group._msufA3MoverKind)
        RequestUnitFrameMenuPreview("AURAS3_EDITMODE_DRAG_END")
        SyncPositionPopup(group._msufA3Unit)
    end
    ResetGroupDragFields(group)
    return true
end

local function CancelGroupMemberDrag(d)
    if d and d.group then ResetGroupDragFields(d.group) end
end

local AURA_MEMBER_STRATEGY = {
    applyDrag = function(_, d, cx, cy) return ApplyGroupMemberDrag(d, cx, cy) end,
    commit = function(_, d, cx, cy) return CommitGroupMemberDrag(d, cx, cy) end,
    cancel = function(_, d) CancelGroupMemberDrag(d) end,
}

local function BeginGroupMemberDrag(key, preferredGroup, start)
    if not IsEditModeActive() or IsConfigBlocked() then return nil end
    local group = (preferredGroup and preferredGroup.IsShown and preferredGroup:IsShown())
        and preferredGroup or ResolveAuraGroup(key)
    if not (group and group.IsShown and group:IsShown() and group._msufA3ChromeMode ~= false) then return nil end
    local cfg = ReadGroupConfig(group._msufA3Unit, group._msufA3MoverKind)
    group._dragStartOffsetX = cfg.x
    group._dragStartOffsetY = cfg.y
    group._lastDragX = nil
    group._lastDragY = nil
    group._dragRuntimeElapsed = AURA_DRAG_RUNTIME_INTERVAL
    group._dragRuntimePending = nil
    group._lastDragElapsed = 0
    local frameScale = ApplyGroupScaleForFrame(group, GetFrame(group._msufA3Unit))
    local uiScale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    if uiScale <= 0 then uiScale = 1 end
    local cursorPX, cursorPY
    if type(start) == "table" and type(start.cursorPX) == "number" and type(start.cursorPY) == "number" then
        cursorPX, cursorPY = start.cursorPX, start.cursorPY
    elseif GetCursorPosition then
        cursorPX, cursorPY = GetCursorPosition()
    end
    if type(cursorPX) ~= "number" or type(cursorPY) ~= "number" then cursorPX, cursorPY = 0, 0 end
    local edges = MSUF.Geometry and MSUF.Geometry.Edges
    local mL, mCX, mR, mB, mCY, mT
    if edges then mL, mCX, mR, mB, mCY, mT = edges(group) end
    if not mL then
        mL, mR, mT, mB = group:GetLeft(), group:GetRight(), group:GetTop(), group:GetBottom()
        if not (mL and mR and mT and mB) then
            ResetGroupDragFields(group)
            return nil
        end
        mCX, mCY = (mL + mR) * 0.5, (mT + mB) * 0.5
    end
    return {
        mover = group,
        bar = group,
        group = group,
        key = key,
        isAuraGroup = true,
        strategy = AURA_MEMBER_STRATEGY,
        frameScale = frameScale,
        cursorPX = cursorPX,
        cursorPY = cursorPY,
        cursorMoved = type(start) == "table" and start.fromMotion == true or false,
        offPX = mCX * uiScale - cursorPX,
        offPY = mCY * uiScale - cursorPY,
        startCX = mCX,
        startCY = mCY,
        startCenterPX = mCX * uiScale,
        startCenterPY = mCY * uiScale,
        halfW = (mR - mL) * 0.5,
        halfH = (mT - mB) * 0.5,
        screenW = UIParent and UIParent.GetWidth and UIParent:GetWidth() or 0,
        screenH = UIParent and UIParent.GetHeight and UIParent:GetHeight() or 0,
        snapEnabled = EM2 and EM2.Snap and EM2.Snap.IsEnabled and EM2.Snap.IsEnabled() or false,
        uiScale = uiScale,
    }
end

local function FocusUnitFor(unit)
    if BOSS_UNITS[unit] then return "boss" end
    if ARENA_UNITS[unit] then return "arena" end
    return unit
end

local function SelectAuraGroup(unit, kind)
    if not (unit and kind) then return end
    ExportPublic("MSUF_EM2_ActiveAuraUnit", unit)
    ExportPublic("MSUF_EM2_ActiveAuraGroup", kind)
    local focus = EM2 and EM2.Focus
    if focus and focus.SetSelection then
        focus.SetSelection(FocusUnitFor(unit), "auras", kind, { source = "mover", menu = false })
    end
end

local function OpenAuraGroupPopup(group)
    if not (group and IsEditModeActive() and not IsConfigBlocked()) then return false end
    local open = MSUF.Require("MSUF_OpenAuras3PositionPopup", CALLER)
    ExportPublic("MSUF_EM2_ActiveAuraGroup", group._msufA3MoverKind)
    ExportPublic("MSUF_EM2_ActiveAuraUnit", group._msufA3Unit)
    open(group._msufA3Unit, group)
    return true
end

local function CreateGroupAdapter(paintSelection, showOnly)
    return {
        HasKey = HasAuraGroupKey,
        KeyFor = AuraGroupKey,
        Label = function(key)
            local unit, kind = ParseAuraGroupKey(key)
            return config.GroupTitle(unit, kind, GROUPS[kind])
        end,
        Select = function(key)
            local unit, kind = ParseAuraGroupKey(key)
            SelectAuraGroup(unit, kind)
        end,
        --- The group's frame while it shows, or would without "Only show this".
        --- Combined bars draw the debuffs inside the Buffs preview.
        Frame = function(key)
            local unit, kind = ParseAuraGroupKey(key)
            local byUnit = EM.groups and EM.groups[unit]
            local buffs = kind == "debuff" and byUnit and byUnit.buff
            local group = buffs and buffs._msufA3AnimationTrailingBarLane and buffs or ResolveAuraGroup(key)
            return group and (group:IsShown() or group._msufA3Covered) and group or nil
        end,
        ShowOnly = showOnly,
        --- Every group preview on screen, or that would be without "Only show this".
        Each = function(visit)
            for unit, byUnit in pairs(EM.groups or {}) do
                for kind, group in pairs(byUnit) do
                    if group:IsShown() or group._msufA3Covered then visit(AuraGroupKey(unit, kind), group) end
                end
            end
        end,
        Open = function(key)
            local unit, kind = ParseAuraGroupKey(key)
            SelectAuraGroup(unit, kind)
            EM2.Movers.MarkSelection(key)
            return OpenAuraGroupPopup(ResolveAuraGroup(key))
        end,
        IsGroupable = function(key)
            if not IsEditModeActive() or IsConfigBlocked() then return false end
            local group = ResolveAuraGroup(key)
            return group ~= nil and group.IsShown and group:IsShown() and group._msufA3ChromeMode ~= false or false
        end,
        Repaint = function(key, selected, role)
            if not paintSelection then return end
            local unit, kind = ParseAuraGroupKey(key)
            if not (unit and kind and EM.groups) then return end
            local _, shared = EnsureDB()
            local sharedCustomContainer = IsSharedCustomAuraLane(kind)
            if BOSS_UNITS[unit] and shared and (shared.bossEditTogether ~= false or sharedCustomContainer) then
                for i = 1, 5 do
                    local g = EM.groups["boss" .. i] and EM.groups["boss" .. i][kind]
                    if g then paintSelection(g, selected, role) end
                end
            elseif ARENA_UNITS[unit] and shared and (shared.arenaEditTogether ~= false or sharedCustomContainer) then
                for i = 1, MAX_ARENA_FRAMES do
                    local g = EM.groups["arena" .. i] and EM.groups["arena" .. i][kind]
                    if g then paintSelection(g, selected, role) end
                end
            else
                local g = EM.groups[unit] and EM.groups[unit][kind]
                if g then paintSelection(g, selected, role) end
            end
        end,
        BeginDrag = BeginGroupMemberDrag,
        History = function(key)
            local unit = ParseAuraGroupKey(key)
            return "aura", unit or key
        end,
    }
end

local function OnAuraGroupHidden(group)
    if not group then return end
    local movers = EM2 and EM2.Movers
    if not (movers and movers.GroupOf and movers.ClearGroup) then return end
    local auraKey = AuraGroupKey(group._msufA3Unit, group._msufA3MoverKind)
    if auraKey and movers.GroupOf(auraKey) then
        local resolved = ResolveAuraGroup(auraKey)
        if not (resolved and resolved.IsShown and resolved:IsShown()) then
            movers.ClearGroup()
        end
    end
end

local function StopAuraPendingDrag(group)
    if group and pendingAuraDragGroup and pendingAuraDragGroup ~= group then return end
    pendingAuraDragGroup = nil
    pendingAuraDragStartX = nil
    pendingAuraDragStartY = nil
    if pendingAuraDragFrame then
        MSUF.EditModeKinds.Detach(pendingAuraDragFrame)
        pendingAuraDragFrame:Hide()
    end
end

local function EnsureAuraPendingDragFrame()
    if pendingAuraDragFrame then return pendingAuraDragFrame end
    pendingAuraDragFrame = PixelLayoutRegion(CreateFrame("Frame", nil, UIParent), true)
    pendingAuraDragFrame:Hide()
    return pendingAuraDragFrame
end

local function StopAuraDragCapture(group)
    if group and activeAuraDragGroup and activeAuraDragGroup ~= group then return end
    activeAuraDragGroup = nil
    if auraDragCaptureFrame then
        MSUF.EditModeKinds.Detach(auraDragCaptureFrame)
        auraDragCaptureFrame:Hide()
    end
end

local function EnsureAuraDragCaptureFrame()
    if auraDragCaptureFrame then return auraDragCaptureFrame end
    auraDragCaptureFrame = PixelLayoutRegion(CreateFrame("Button", nil, UIParent), true)
    auraDragCaptureFrame:SetAllPoints(UIParent)
    auraDragCaptureFrame:SetFrameStrata("TOOLTIP")
    auraDragCaptureFrame:SetFrameLevel(1500)
    auraDragCaptureFrame:EnableMouse(true)
    if auraDragCaptureFrame.RegisterForClicks then
        auraDragCaptureFrame:RegisterForClicks("LeftButtonUp")
    end
    auraDragCaptureFrame:SetScript("OnMouseUp", function(_, button)
        local target = activeAuraDragGroup
        local handler = target and target:GetScript("OnMouseUp")
        if handler then handler(target, button) end
    end)
    auraDragCaptureFrame:SetScript("OnHide", function(self)
        MSUF.EditModeKinds.Detach(self)
    end)
    auraDragCaptureFrame:Hide()
    return auraDragCaptureFrame
end

local function StartAuraDragCapture(group)
    if not group then return end
    activeAuraDragGroup = group
    local capture = EnsureAuraDragCaptureFrame()
    if capture.SetFrameLevel then
        capture:SetFrameLevel(math_max(1500, (group.GetFrameLevel and (group:GetFrameLevel() or 0) or 0) + 200))
    end
    -- Only the group drives motion. The capture still forwards releases outside it.
    MSUF.EditModeKinds.Attach("aura", capture, function()
        local target = activeAuraDragGroup
        if not (target and target._dragging) then StopAuraDragCapture(target) end
    end)
    capture:Show()
end

local function QueueAuraPendingDrag(group, button)
    if button ~= "LeftButton" or not group or group._dragging then return false end
    if not IsEditModeActive() or IsConfigBlocked() then return false end
    local cx, cy = GetCursorPosition()
    if not (cx and cy) then return false end
    ExportPublic("MSUF_EM2_ActiveAuraGroup", group._msufA3MoverKind)
    ExportPublic("MSUF_EM2_ActiveAuraUnit", group._msufA3Unit)
    group._suppressNextAuraClick = nil
    pendingAuraDragGroup = group
    pendingAuraDragStartX = cx
    pendingAuraDragStartY = cy

    local frame = EnsureAuraPendingDragFrame()
    MSUF.EditModeKinds.Attach("aura", frame, function()
        local target = pendingAuraDragGroup
        if not target then
            StopAuraPendingDrag()
            return
        end
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
            StopAuraPendingDrag(target)
            return
        end
        if not IsEditModeActive() or IsConfigBlocked() or (target.IsShown and not target:IsShown()) then
            StopAuraPendingDrag(target)
            return
        end
        local mx, my = GetCursorPosition()
        if not (mx and my) then return end
        if math_max(math_abs(mx - (pendingAuraDragStartX or mx)), math_abs(my - (pendingAuraDragStartY or my))) < AURA_PENDING_DRAG_THRESHOLD then
            return
        end
        StopAuraPendingDrag(target)
        if type(BeginAuraGroupDrag) == "function" then BeginAuraGroupDrag(target, true) end
    end)
    frame:Show()
    return true
end

BeginAuraGroupDrag = function(self, fromMotion)
    if not self or self._dragging then return true end
    StopAuraPendingDrag(self)
    if not IsEditModeActive() or IsConfigBlocked() then return false end
    local auraKey = AuraGroupKey(self._msufA3Unit, self._msufA3MoverKind)
    local movers = EM2 and EM2.Movers
    if auraKey and movers and movers.GroupOf and movers.GroupOf(auraKey)
        and EM2.Ticker and EM2.Ticker.BeginDrag then
        if self.Raise then self:Raise() end
        ExportPublic("MSUF_EM2_ActiveAuraGroup", self._msufA3MoverKind)
        ExportPublic("MSUF_EM2_ActiveAuraUnit", self._msufA3Unit)
        local start = fromMotion and pressX and pressY
            and { cursorPX = pressX, cursorPY = pressY, fromMotion = true }
            or (fromMotion and { fromMotion = true } or nil)
        if not EM2.Ticker.BeginDrag(self, auraKey, nil, start) then return false end
        if not MSUF.PublicGlobals.MSUF__UndoRestoring then
            local beginChange = MSUF.Require("MSUF_EM_UndoBeginChange", CALLER)
            self._msufA3HistoryDrag = beginChange("aura", self._msufA3Unit, "Move") == true
        end
        self._dragging = true
        self._msufA3TickerGroupDrag = true
        movers.SetAuraDragLead(auraKey)
        self._msufEM2EndDrag = EndAuraGroupDrag
        activeTickerAuraGroup = self
        if pressedGroup == self then pressedGroup = nil end
        return true
    end
    if auraKey and movers and movers.MarkSelection then movers.MarkSelection(auraKey) end
    if self.Raise then self:Raise() end

    ExportPublic("MSUF_EM2_ActiveAuraGroup", self._msufA3MoverKind)
    ExportPublic("MSUF_EM2_ActiveAuraUnit", self._msufA3Unit)

    local cfg = ReadGroupConfig(self._msufA3Unit, self._msufA3MoverKind)
    self._dragStartOffsetX = cfg.x
    self._dragStartOffsetY = cfg.y
    self._dragFrameScale = ApplyGroupScaleForFrame(self, GetFrame(self._msufA3Unit))

    local scale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    if not scale or scale == 0 then scale = 1 end
    -- The motion that crossed the threshold counts toward the drag.
    local pressed = fromMotion == true and pressedGroup == self and pressedButton == "LeftButton" and pressX ~= nil and pressY ~= nil
    local cx, cy = pressX, pressY
    if not pressed then cx, cy = GetCursorPosition() end
    if not (cx and cy) then return false end
    -- Undo entry points stay use-time reads: edit-mode providers hook them.
    if not MSUF.PublicGlobals.MSUF__UndoRestoring then
        local beginChange = MSUF.Require("MSUF_EM_UndoBeginChange", CALLER)
        self._msufA3HistoryDrag = beginChange("aura", self._msufA3Unit, "Move") == true
    end
    self._dragStartCursorX = cx / scale
    self._dragStartCursorY = cy / scale
    self._dragMoved = pressed
    self._dragStartedByMotion = fromMotion == true
    self._dragging = true
    if pressedGroup == self then pressedGroup = nil end
    self._lastDragX = nil
    self._lastDragY = nil
    self._dragRuntimeElapsed = AURA_DRAG_RUNTIME_INTERVAL
    self._dragRuntimePending = nil
    self._lastDragElapsed = 0

    -- Snap lines are in UIParent units, the group carries the unit frame's scale.
    local l, centerX, r, b, centerY, t = MSUF.Geometry.Edges(self)
    self._snapStartCX, self._snapStartCY = centerX or 0, centerY or 0
    self._snapHW = (l and r - l or (self:GetWidth() or 0) * self._dragFrameScale) * 0.5
    self._snapHH = (l and t - b or (self:GetHeight() or 0) * self._dragFrameScale) * 0.5

    if EM2 and EM2.Snap then EM2.Snap.BeginGaps({ mover = self, bar = self, key = auraKey }) end
    if self.SetOnUpdateMode then self:SetOnUpdateMode(ONUPDATE_MODE_RUN_WHEN_VISIBLE) end
    MSUF.EditModeKinds.Attach("aura", self, AuraGroupDragOnUpdate)
    StartAuraDragCapture(self)
    return true
end

EndAuraGroupDrag = function(self, button, suppressClick)
    if button and button ~= "LeftButton" then return false end
    StopAuraPendingDrag(self)
    if not self then return false end

    if self._msufA3TickerGroupDrag then
        self._msufA3TickerGroupDrag = nil
        EM2.Movers.SetAuraDragLead(nil)
        self._msufEM2EndDrag = nil
        self._dragging = false
        if activeTickerAuraGroup == self then activeTickerAuraGroup = nil end
        local moved = EM2 and EM2.Ticker and EM2.Ticker.EndDrag and EM2.Ticker.EndDrag() == true or false
        if self._msufA3HistoryDrag then
            self._msufA3HistoryDrag = nil
            MSUF.Require("MSUF_EM_UndoCommitChange", CALLER)()
        end
        if moved then
            self._suppressNextAuraClick = true
            if C_Timer and C_Timer.After then
                C_Timer.After(0, function()
                    if self then self._suppressNextAuraClick = nil end
                end)
            end
            return true
        end
        return false
    end

    if not self._dragging then
        if self._suppressNextAuraClick then
            self._suppressNextAuraClick = nil
            return false
        end
        if suppressClick and pressedGroup == self then pressedGroup = nil end
        return false
    end

    -- A hide or an Edit Mode exit is no release: the group keeps its last shown place.
    if not suppressClick and self:IsVisible() then FollowCursor(self, 0) end
    local moved = self._dragMoved == true or self._dragStartedByMotion == true
    self._dragging = false
    MSUF.EditModeKinds.Detach(self)
    StopAuraDragCapture(self)
    if self.SetOnUpdateMode then self:SetOnUpdateMode(ONUPDATE_MODE_DISABLED) end
    self._dragAuras = nil
    self._dragShared = nil
    self._dragRuntimeElapsed = nil
    self._dragRuntimePending = nil
    self._lastDragElapsed = nil
    self._dragStartedByMotion = nil
    if self._msufA3HistoryDrag then
        self._msufA3HistoryDrag = nil
        MSUF.Require("MSUF_EM_UndoCommitChange", CALLER)()
    end
    local Snap = EM2 and EM2.Snap
    if Snap and Snap.HideGuides then Snap.HideGuides() end

    if moved then
        local _, shared = EnsureDB()
        RefreshAffectedRuntimeUnits(self._msufA3Unit, shared, self._msufA3MoverKind)
        RequestUnitFrameMenuPreview("AURAS3_EDITMODE_DRAG_END")
        SyncPositionPopup(self._msufA3Unit)
        self._lastDragX = nil
        self._lastDragY = nil
        self._dragMoved = false
        self._suppressNextAuraClick = true
        if C_Timer and C_Timer.After then
            C_Timer.After(0, function()
                if self then self._suppressNextAuraClick = nil end
            end)
        end
        return true
    end

    if not suppressClick then OpenAuraGroupPopup(self) end
    self._lastDragX = nil
    self._lastDragY = nil
    return false
end

--- Edit Mode exit already cleared the drag driver; a held drag keeps its
--- position and history, and the full-screen capture must not outlive it.
local function StopAuraDrags()
    pressedGroup = nil
    if activeTickerAuraGroup then EndAuraGroupDrag(activeTickerAuraGroup, "LeftButton", true) end
    if activeAuraDragGroup then EndAuraGroupDrag(activeAuraDragGroup, "LeftButton", true) end
    StopAuraDragCapture()
    StopAuraPendingDrag()
end


local function AuraGroupMouseDown(group, button)
    if button ~= "LeftButton" and button ~= "RightButton" then return end
    pressedGroup = nil
    if not IsEditModeActive() or IsConfigBlocked() or group._dragging then return end
    pressedGroup, pressedButton = group, button
    group._suppressNextAuraClick = nil
    pressX, pressY = GetCursorPosition()
    if button == "RightButton" then
        StopAuraPendingDrag(group)
    else
        local auraKey = AuraGroupKey(group._msufA3Unit, group._msufA3MoverKind)
        local movers = EM2 and EM2.Movers
        if auraKey and movers then
            if IsShiftKeyDown and IsShiftKeyDown() == true then
                if movers.GroupPress then movers.GroupPress(auraKey) end
                if movers.GroupOf and movers.GroupOf(auraKey) then
                    SelectAuraGroup(group._msufA3Unit, group._msufA3MoverKind)
                    if movers.MarkSelection then movers.MarkSelection(auraKey) end
                end
            elseif not (movers.GroupOf and movers.GroupOf(auraKey)) then
                SelectAuraGroup(group._msufA3Unit, group._msufA3MoverKind)
                if movers.MarkSelection then movers.MarkSelection(auraKey) end
            end
        end
        QueueAuraPendingDrag(group, button)
    end
end

local function AuraGroupMouseUp(group, button)
    local pressed = pressedGroup == group and pressedButton == button
    -- A quick gesture can finish before the pending poll or the native drag start.
    local x, y
    if pressed and button == "LeftButton" and pendingAuraDragGroup == group and pressX and pressY and group:IsVisible() then
        x, y = GetCursorPosition()
        if x and y and math_max(math_abs(x - pressX), math_abs(y - pressY)) >= AURA_PENDING_DRAG_THRESHOLD then
            BeginAuraGroupDrag(group, true)
        end
    end
    if pressed then pressedGroup = nil end
    local click = pressed and not group._dragging and not group._suppressNextAuraClick
    EndAuraGroupDrag(group, button)
    if not (click and pressX and pressY and IsEditModeActive() and not IsConfigBlocked()) then return end
    if not x then x, y = GetCursorPosition() end
    if not (x and y) or math_max(math_abs(x - pressX), math_abs(y - pressY)) > 4 then return end
    local auraKey = AuraGroupKey(group._msufA3Unit, group._msufA3MoverKind)
    local movers = EM2 and EM2.Movers
    if button == "LeftButton" and auraKey and movers then
        if movers.GroupClick and movers.GroupClick(auraKey) then return end
        SelectAuraGroup(group._msufA3Unit, group._msufA3MoverKind)
        if movers.MarkSelection then movers.MarkSelection(auraKey) end
    end
    local focus = EM2 and EM2.Focus
    if button == "RightButton" and focus and focus.OpenElement
        and focus.OpenElement(group._msufA3Unit, "auras", group._msufA3MoverKind) then return end
    local picker = EM2 and EM2.OverlapPicker
    if not (picker and picker.TryOpen(group)) then OpenAuraGroupPopup(group) end
end

local function IsSecretValue(value)
    -- issecretvalue is the sanctioned never-throwing probe.
    if type(issecretvalue) ~= "function" then return true end
    return issecretvalue(value) == true
end

local function ReadPublicMouseFlag(frame, methodName)
    local method = frame and frame[methodName]
    if type(method) ~= "function" then return nil end
    local value = method(frame)
    if value == nil then return nil end
    if IsSecretValue(value) then return nil end
    return value == true
end

--- A frame Edit Mode may rewire right now. Ask an access-restricted object
--- first, as the Spell Indicator effects do (CanWriteEffectSurface in
--- MSUF_Auras3_SpellIndicators_Effects.lua); a secret or false answer fails
--- closed and the restore is retried later.
local function CanChangeAuraMouse(frame)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    local canAccess = frame.CanBeAccessedInContext
    if type(canAccess) ~= "function" then return true end
    local allowed = canAccess(frame)
    if IsSecretValue(allowed) then return false end
    return allowed == true
end

-- Track only frames whose input MSUF actually changed. A forbidden frame
-- cannot be restored now, but it must not be mistaken for a completed restore.
local editedMouseFrames = setmetatable({}, { __mode = "k" })

local function StoreAuraMouseState(frame)
    if not frame or frame._msufA3EditMouseStored == true then return end
    frame._msufA3EditMouseEnabled = ReadPublicMouseFlag(frame, "IsMouseEnabled")
    frame._msufA3EditClickEnabled = ReadPublicMouseFlag(frame, "IsMouseClickEnabled")
    frame._msufA3EditMotionEnabled = ReadPublicMouseFlag(frame, "IsMouseMotionEnabled")
    frame._msufA3EditPropagateClicks = ReadPublicMouseFlag(frame, "GetPropagateMouseClicks")
    frame._msufA3EditMouseStored = true
end

local function SuppressAuraMouse(frame, forwardClicks)
    if not CanChangeAuraMouse(frame) then return end
    StoreAuraMouseState(frame)
    local hasClick = type(frame.SetMouseClickEnabled) == "function"
    local hasMotion = type(frame.SetMouseMotionEnabled) == "function"
    if type(frame.EnableMouse) == "function" then
        frame:EnableMouse(forwardClicks ~= false)
    end
    if hasClick then frame:SetMouseClickEnabled(forwardClicks ~= false) end
    if hasMotion then frame:SetMouseMotionEnabled(false) end
    if forwardClicks ~= false then
        frame:SetPropagateMouseClicks(true)
        frame._msufA3EditPropagateChanged = true
    end
    editedMouseFrames[frame] = true
end

local function RestoreAuraMouse(frame, motionEnabled, fallbackClickEnabled)
    if not frame then return true end
    if not CanChangeAuraMouse(frame) then return editedMouseFrames[frame] ~= true end
    local stored = frame._msufA3EditMouseStored == true
    local mouseEnabled = frame._msufA3EditMouseEnabled
    local clickEnabled = frame._msufA3EditClickEnabled
    local storedMotionEnabled = frame._msufA3EditMotionEnabled
    local propagateClicks = frame._msufA3EditPropagateClicks
    local propagateChanged = frame._msufA3EditPropagateChanged

    local hasClick = type(frame.SetMouseClickEnabled) == "function"
    local hasMotion = type(frame.SetMouseMotionEnabled) == "function"
    if type(frame.EnableMouse) == "function" then
        if mouseEnabled ~= nil then
            frame:EnableMouse(mouseEnabled)
        elseif not hasClick and not hasMotion then
            if stored ~= true or fallbackClickEnabled == true then
                mouseEnabled = true
            elseif motionEnabled ~= nil then
                mouseEnabled = motionEnabled
            else
                mouseEnabled = false
            end
            frame:EnableMouse(mouseEnabled)
        end
    end
    if hasClick then
        if clickEnabled == nil then clickEnabled = fallbackClickEnabled == true end
        frame:SetMouseClickEnabled(clickEnabled)
    end
    if hasMotion then
        if motionEnabled == nil then motionEnabled = storedMotionEnabled end
        if motionEnabled == nil then motionEnabled = false end
        frame:SetMouseMotionEnabled(motionEnabled)
    end
    if propagateClicks ~= nil then
        frame:SetPropagateMouseClicks(propagateClicks)
    elseif propagateChanged == true then
        frame:SetPropagateMouseClicks(false)
    end
    frame._msufA3EditMouseStored = nil
    frame._msufA3EditMouseEnabled = nil
    frame._msufA3EditClickEnabled = nil
    frame._msufA3EditMotionEnabled = nil
    frame._msufA3EditPropagateClicks = nil
    frame._msufA3EditPropagateChanged = nil
    editedMouseFrames[frame] = nil
    return true
end

local function NativeAuraEditGroup(frame)
    if not frame or not IsEditModeActive() then return nil end
    local container = frame._msufA3EditForwardContainer or frame
    local laneKind = container._msufA3TrailingFlowGroup and "buff" or frame._msufA3LaneKind or container._msufA3NativeLane
    if laneKind == "buffs" then laneKind = "buff" end
    if laneKind == "debuffs" then laneKind = "debuff" end
    if laneKind ~= "buff" and laneKind ~= "debuff" then return nil end
    local lane = container._msufA3NativeLaneConfig
    local unit = (lane and lane.unit) or container.unit
    return unit and EM.groups and EM.groups[unit] and EM.groups[unit][laneKind] or nil
end

local function ForwardNativeAuraMouse(frame, scriptName, button)
    if button ~= "LeftButton" and button ~= "RightButton" then return end
    local group = NativeAuraEditGroup(frame)
    local handler = group and group:GetScript(scriptName)
    if handler then handler(group, button) end
end

local function WireNativeAuraEditForward(frame, container)
    if not CanChangeAuraMouse(frame) or not frame.HookScript then return false end
    if frame._msufA3EditDragForwardHooked == true then return true end
    frame._msufA3EditForwardContainer = container or frame
    frame.HookScript(frame, "OnMouseDown", function(self, button)
        ForwardNativeAuraMouse(self, "OnMouseDown", button)
    end)
    frame.HookScript(frame, "OnMouseUp", function(self, button)
        ForwardNativeAuraMouse(self, "OnMouseUp", button)
    end)
    frame._msufA3EditDragForwardHooked = (true) and true or nil
    return frame._msufA3EditDragForwardHooked == true
end

local function SetLaneMouseSuppressed(container, suppressed)
    if not container then return true end
    if container.IsForbidden and container:IsForbidden() then return suppressed == true end
    local restored = true
    local forwardKind = container._msufA3TrailingFlowGroup and "buff" or container._msufA3NativeLane
    if forwardKind == "buffs" then forwardKind = "buff" end
    if forwardKind == "debuffs" then forwardKind = "debuff" end
    local canForward = forwardKind == "buff" or forwardKind == "debuff"
    if suppressed then
        if canForward then WireNativeAuraEditForward(container, container) end
        SuppressAuraMouse(container, canForward)
    else
        if not RestoreAuraMouse(container, nil, false) then restored = false end
    end
    -- A native AuraContainer's buttons are never rewired. A native AuraButton
    -- is sealed once initializeFrame returns: its frame provider applies the
    -- access restrictions right after that callback
    -- (Blizzard_AuraContainerFrameProviders.lua), the AuraButton intrinsic
    -- forbids untrusted scripts and AlwaysPropagateInput (Blizzard_AuraButton.xml),
    -- and a SetScript or HookScript on it then raises "blocked by secret
    -- aspects". Its input is final from initializeFrame (PrepareStage
    -- BindLaneIdentity and BindPandemicAndTooltip, Runtime_ButtonVisuals), so
    -- the container is the only surface rewired there.
    if type(container.AddAuraSlot) == "function" then return restored end

    -- A Classic lane frame (MSUF_Auras3_Lanes.lua) enumerates its own plain
    -- Buttons through the same small contract. They stay writable, so their
    -- clicks are forwarded too and their stored input is restored as it was.
    local count = (type(container.GetAuraFrameCount) == "function" and container:GetAuraFrameCount())
        or tonumber(container.createdButtons) or 0
    for i = 1, count do
        local button = type(container.GetAuraFrame) == "function" and container:GetAuraFrame(i) or container[i]
        if button and button._msufA3NativeButton ~= true then
            if suppressed then
                if canForward then WireNativeAuraEditForward(button, container) end
                SuppressAuraMouse(button, canForward)
            elseif not RestoreAuraMouse(button, nil, false) then
                restored = false
            end
        end
    end
    return restored
end

local RUNTIME_MOUSE_ROOTS = { "Buffs", "Debuffs", "Externals",
    "DispelSensor", "DispelSensorNeutral", "DispelSensorHostile",
    "UnitAuraNeutral", "UnitAuraAssist", "UnitAuraHostile", "GroupAuraFlow" }
local function SetRuntimeAuraMouse(element, suppressed)
    local restored = true
    for i = 1, #RUNTIME_MOUSE_ROOTS do
        local container = element[RUNTIME_MOUSE_ROOTS[i]]
        if i <= 3 or container and container._msufA3GroupSlotsRoot == true then
            if not SetLaneMouseSuppressed(container, suppressed) then restored = false end
        end
    end
    return restored
end

local pendingMouseRestore = {}
local QueueAuraMouseRestore
local function SetRuntimeAuraHidden(unit, hidden)
    local frame = GetFrame(unit)
    local element = frame and frame.Auras
    if not element or not element.SetAlpha then
        pendingMouseRestore[unit] = nil
        return
    end
    if element.IsForbidden and element:IsForbidden() then
        if not hidden then QueueAuraMouseRestore(unit) end
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        RestoreCombatAuraAlpha(element, unit, hidden, QueueAuraMouseRestore)
        return
    end
    if hidden then
        pendingMouseRestore[unit] = nil
        if element._msufA3EditModeAlpha == nil and element.GetAlpha then
            -- Unit roots normally have full opacity. Lane settings live on their children.
            -- A restricted 12.2 getter cannot be replayed by either exit path.
            element._msufA3EditModeAlpha = MSUF.Secrets.SafeNumber(element:GetAlpha()) or 1
        end
        element:SetAlpha(0)
        SetRuntimeAuraMouse(element, true)
    elseif element._msufA3EditModeAlpha ~= nil then
        element:SetAlpha(element._msufA3EditModeAlpha)
        if SetRuntimeAuraMouse(element, false) then
            element._msufA3EditModeAlpha = nil
            pendingMouseRestore[unit] = nil
        else
            QueueAuraMouseRestore(unit)
        end
    end
end

local mouseRestoreFrame
local function RetryAuraMouseRestore()
    if InCombatLockdown and InCombatLockdown() then return end
    for unit in pairs(pendingMouseRestore) do
        SetRuntimeAuraHidden(unit, false)
    end
    if mouseRestoreFrame and not next(pendingMouseRestore) then
        mouseRestoreFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
        mouseRestoreFrame:UnregisterEvent("PLAYER_ALIVE")
    end
end
QueueAuraMouseRestore = function(unit)
    if pendingMouseRestore[unit] then return end
    pendingMouseRestore[unit] = true
    if not mouseRestoreFrame then
        mouseRestoreFrame = CreateFrame("Frame")
        mouseRestoreFrame:SetScript("OnEvent", RetryAuraMouseRestore)
    end
    mouseRestoreFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    mouseRestoreFrame:RegisterEvent("PLAYER_ALIVE")
    if C_Timer and C_Timer.After then C_Timer.After(0, RetryAuraMouseRestore) end
end


return {
    PromoteRuntimeLayout = PromoteRuntimeLayout,
    OpenAuraGroupPopup = OpenAuraGroupPopup,
    AuraGroupMouseDown = AuraGroupMouseDown,
    AuraGroupMouseUp = AuraGroupMouseUp,
    EndAuraGroupDrag = EndAuraGroupDrag,
    StopAuraDrags = StopAuraDrags,
    SetRuntimeAuraHidden = SetRuntimeAuraHidden,
    BeginAuraGroupDrag = BeginAuraGroupDrag,
    CreateGroupAdapter = CreateGroupAdapter,
    OnAuraGroupHidden = OnAuraGroupHidden,
}
end
