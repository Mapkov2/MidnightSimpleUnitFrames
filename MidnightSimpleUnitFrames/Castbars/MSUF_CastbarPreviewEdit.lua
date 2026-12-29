-- Cold preview drag/resize bridge to the live castbars' DB keys and anchor helpers.
local _, MSUF = ...
local Castbars = MSUF.Require("MSUF", "Castbars/MSUF_CastbarPreviewEdit.lua").Castbars
local Config = Castbars.Config
local Anchors = Castbars.Anchors
local Core = Castbars.Core
local PreviewEdit = Castbars.PreviewEdit
local Previews = Castbars.Previews
local PublicAPI = Castbars.PublicAPI
local Utils = Castbars.Utils
local Publish = PublicAPI.Publish

local UNIT_CONFIG = MSUF.Castbars.UNIT_CASTBAR
local CASTBAR_PREVIEW_DRAG_APPLY_INTERVAL = 0.05

local GeneralDB = Utils.EnsureCastbarGeneralDB

--- Kernel Util and the Edit Mode shell (EM2, the nudge target, the castbar
--- popup, the undo history) load before this file. MSUF_EM_UndoBeforeChange
--- stays late-bound: the external Edit Mode provider hooks it at run time.
local FILE = "Castbars/MSUF_CastbarPreviewEdit.lua"
local Require = MSUF.Require
local IsConfigCombatLocked = Require("MSUF_IsConfigCombatLocked", FILE)
local Round = Require("MSUF_RoundOffset", FILE)
local UndoBeginChange = Require("MSUF_EM_UndoBeginChange", FILE)
local UndoCommitChange = Require("MSUF_EM_UndoCommitChange", FILE)
local OpenCastbarPositionPopup = Require("MSUF_OpenCastbarPositionPopup", FILE)
local SyncCastbarPositionPopup = Require("MSUF_SyncCastbarPositionPopup", FILE)
local EM2 = MSUF.Optional("MSUF_EM2")
local SetPreviewNudgeTarget = Require("MSUF_EM2_SetPreviewNudgeTarget", FILE)

local function OffsetX(general, config)
    return tonumber(general[config.x])
        or (config.fallbackX and tonumber(general[config.fallbackX]))
        or config.dx
        or 0
end

local function OffsetY(general, config)
    return tonumber(general[config.y])
        or (config.fallbackY and tonumber(general[config.fallbackY]))
        or config.dy
        or 0
end

--- Castbars/MSUF_Castbars_Core.lua loads before this file in every TOC and
--- owns the apply and sync (reanchor, visuals, edit info, popup); the per-step
--- fallback that stood here never ran. Late-bound: the menu preview wraps it.
local function ApplyUnitAndSync(unit)
    Core.ApplyCastbarUnitAndSync(unit)
end

local function PositionPreviewOnly(unit)
    local position = Previews.PositionCastbarPreviewUnit
    if type(position) == "function" then
        return position(unit) and true or false
    end
    return false
end

local function ThrottledApplyUnitAndSync(frame, unit, elapsed)
    frame._msufPreviewApplyAcc = (tonumber(frame._msufPreviewApplyAcc) or 0) + (tonumber(elapsed) or 0)
    if frame._msufPreviewApplyAcc < CASTBAR_PREVIEW_DRAG_APPLY_INTERVAL then return false end
    frame._msufPreviewApplyAcc = 0
    ApplyUnitAndSync(unit)
    return true
end

local function PulsePreview(unit)
    if not MSUF_UnitEditModeActive then
        return
    end

    local config = UNIT_CONFIG[unit]
    local setTestMode = config and Previews[config.test:sub(6)]
    if type(setTestMode) ~= "function" then
        return
    end

    setTestMode(true, true)

    -- Keyed by the unit's config: a newer pulse replaces the pending one, and Edit Mode exit drops it.
    EM2.State.After(config, 8, function()
        if not MSUF_UnitEditModeActive or IsConfigCombatLocked() then
            return
        end

        local general = GeneralDB()
        local testModeKey = (unit == "player" and "playerCastbarTestMode")
            or (unit == "target" and "targetCastbarTestMode")
            or (unit == "focus" and "focusCastbarTestMode")
            or (unit == "arena" and "arenaCastbarTestMode")
            or "bossCastbarTestMode"

        if general[testModeKey] then
            return
        end

        local popup = EM2.CastPopup
        if popup and popup.IsOpen and popup:IsOpen() then
            return
        end

        setTestMode(false, true)
    end)
end

local function RegisterPreviewNudgeTarget(frame, unit, config)
    SetPreviewNudgeTarget({
        frame = frame,
        IsActive = function()
            return MSUF_UnitEditModeActive and frame.IsShown and frame:IsShown()
        end,
        Nudge = function(_, deltaX, deltaY)
            if not MSUF_UnitEditModeActive or IsConfigCombatLocked() then
                return
            end

            local general = GeneralDB()
            Require("MSUF_EM_UndoBeforeChange", FILE)("castbar", unit, true)

            general[config.x] = Round(OffsetX(general, config) + (deltaX or 0))
            general[config.y] = Round(OffsetY(general, config) + (deltaY or 0))

            Config.Invalidate()
            ApplyUnitAndSync(unit)
        end,
    })
end

local function UsesWidthSource(general, unit)
    local widthSourceKey = Anchors.GetCastbarWidthSourceKey and Anchors.GetCastbarWidthSourceKey(unit)
    local normalize = Anchors.NormalizeCastbarWidthSource or Anchors.NormalizePlayerCastbarWidthSource
    local widthSource = widthSourceKey and general[widthSourceKey]

    if type(normalize) == "function" then
        return normalize(widthSource) ~= nil
    end

    return widthSource == "unitframe" or widthSource == "essential" or widthSource == "utility"
end

--- The driver and MouseUp share one cursor-to-settings calculation per preview.
local function PreviewDragUpdate(unit, config)
    local lastDeltaX, lastDeltaY
    return function(dragFrame, elapsed, releasing)
        if not dragFrame.isDragging then
            MSUF.EditModeKinds.Detach(dragFrame)
            return
        end

        local scale = UIParent:GetEffectiveScale() or 1
        local currentCursorX, currentCursorY = GetCursorPosition()
        local deltaX = currentCursorX / scale - (dragFrame.dragStartCursorX or currentCursorX / scale)
        local deltaY = currentCursorY / scale - (dragFrame.dragStartCursorY or currentCursorY / scale)

        if not dragFrame.dragMoved then
            if math.abs(deltaX) + math.abs(deltaY) < 6 then return end
            dragFrame.dragMoved = true

            dragFrame._msufCastbarHistoryDrag = UndoBeginChange("castbar", unit, "Move") == true
            if dragFrame.dragMode == "MOVE" and EM2 and EM2.Snap and (not releasing or EM2.Snap.IsEnabled()) then
                EM2.Snap.BeginGaps({ mover = dragFrame, bar = dragFrame, key = "castbar_" .. unit })
            end
        elseif releasing and deltaX == lastDeltaX and deltaY == lastDeltaY then
            return
        end

        local liveGeneral = GeneralDB()
        if dragFrame.dragMode == "SIZE" then
            if not UsesWidthSource(liveGeneral, unit) then
                liveGeneral[config.w] = Round(math.max(50, (dragFrame.dragStartWidth or 250) + deltaX))
            end

            liveGeneral[config.h] = Round(math.max(8, (dragFrame.dragStartHeight or 18) + deltaY))
        else
            local snappedDeltaX = deltaX
            local snappedDeltaY = deltaY
            local snap = EM2 and EM2.Snap

            if snap and snap.IsEnabled and snap.IsEnabled() and snap.Apply then
                local snappedX, snappedY = snap.Apply(
                    (dragFrame._snapStartCX or 0) + deltaX,
                    (dragFrame._snapStartCY or 0) + deltaY,
                    dragFrame._snapHW or 0,
                    dragFrame._snapHH or 0,
                    "castbar_" .. unit
                )

                snappedDeltaX = snappedX - (dragFrame._snapStartCX or 0)
                snappedDeltaY = snappedY - (dragFrame._snapStartCY or 0)
            end
            if snap and not releasing then snap.ShowGaps(snappedDeltaX, snappedDeltaY) end

            local toBar = dragFrame._msufDragToBarScale or 1
            liveGeneral[config.x] = Round((dragFrame.dragStartOffsetX or 0) + snappedDeltaX * toBar)
            liveGeneral[config.y] = Round((dragFrame.dragStartOffsetY or 0) + snappedDeltaY * toBar)
        end

        -- MouseUp applies the final values once, after detaching the driver.
        if releasing then return end
        lastDeltaX, lastDeltaY = deltaX, deltaY
        Config.Invalidate()
        if dragFrame.dragMode == "MOVE" and PositionPreviewOnly(unit) then
            dragFrame._msufPreviewApplyAcc = CASTBAR_PREVIEW_DRAG_APPLY_INTERVAL
            dragFrame._msufPopupSyncAcc = (tonumber(dragFrame._msufPopupSyncAcc) or 0) + (tonumber(elapsed) or 0)
            if dragFrame._msufPopupSyncAcc >= CASTBAR_PREVIEW_DRAG_APPLY_INTERVAL then
                dragFrame._msufPopupSyncAcc = 0
                SyncCastbarPositionPopup(unit)
            end
        else
            ThrottledApplyUnitAndSync(dragFrame, unit, elapsed)
        end
    end
end

--- The preview's OnMouseDown: the Edit Mode nudge target, the right-click
--- position popup and the start of a move or size drag.
local function PreviewMouseDown(unit, config, tick)
    return function(self, button)
        if MSUF_UnitEditModeActive then
            RegisterPreviewNudgeTarget(self, unit, config)
        end

        if button == "RightButton" then
            if MSUF_UnitEditModeActive
                and not MSUF_EditModeSizing
                and not IsConfigCombatLocked()
            then
                OpenCastbarPositionPopup(unit, self)
            end
            return
        end

        if button ~= "LeftButton" or not MSUF_UnitEditModeActive or IsConfigCombatLocked() then
            return
        end

        local general = GeneralDB()
        if not general.castbarPlayerPreviewEnabled then
            return
        end

        self.isDragging = true
        self.dragMoved = false
        self._msufUndoFired = false
        self._msufPreviewApplyAcc = CASTBAR_PREVIEW_DRAG_APPLY_INTERVAL

        local uiScale = UIParent:GetEffectiveScale() or 1
        local cursorX, cursorY = GetCursorPosition()
        self.dragStartCursorX = cursorX / uiScale
        self.dragStartCursorY = cursorY / uiScale

        if MSUF_EditModeSizing then
            self.dragMode = "SIZE"
            self.dragStartWidth = tonumber(general[config.w])
                or tonumber(general.castbarGlobalWidth)
                or self:GetWidth()
                or 250
            self.dragStartHeight = tonumber(general[config.h])
                or tonumber(general.castbarGlobalHeight)
                or self:GetHeight()
                or 18
        else
            self.dragMode = "MOVE"
            self.dragStartOffsetX = OffsetX(general, config)
            self.dragStartOffsetY = OffsetY(general, config)

            local frameScale = self:GetEffectiveScale() or 1
            --- The offsets are SetPoint offsets in this bar's own (MSUF Frame
            --- Scale) units; the cursor delta is in UIParent units.
            self._msufDragToBarScale = frameScale > 0 and uiScale / frameScale or 1
            local left = self:GetLeft() or 0
            local right = self:GetRight() or 0
            local top = self:GetTop() or 0
            local bottom = self:GetBottom() or 0

            self._snapStartCX = (left + right) * 0.5 * frameScale / uiScale
            self._snapStartCY = (top + bottom) * 0.5 * frameScale / uiScale
            self._snapHW = (right - left) * 0.5 * frameScale / uiScale
            self._snapHH = (top - bottom) * 0.5 * frameScale / uiScale
        end

        MSUF.EditModeKinds.Attach("castbar", self, tick)
    end
end

--- Only a release takes a final sample. Hiding keeps the last previewed settings, and
--- the live bar follows either way: a move placed only the preview so far.
local function PreviewDragStop(unit, update)
    return function(self, button)
        if not self.isDragging or (button and button ~= "LeftButton") then return end

        local released = button == "LeftButton" and MSUF_UnitEditModeActive and self:IsVisible() and not IsConfigCombatLocked()
        if released then update(self, 0, true) end
        local moved = self.dragMoved
        self.isDragging = false
        MSUF.EditModeKinds.Detach(self)
        self._msufPreviewApplyAcc = nil
        self._msufPopupSyncAcc = nil

        local snap = EM2 and EM2.Snap
        if snap and snap.HideGuides then snap.HideGuides() end
        if released then
            if moved then Config.Invalidate() end
            PulsePreview(unit)
        end
        if moved then ApplyUnitAndSync(unit) end
        if self._msufCastbarHistoryDrag then
            self._msufCastbarHistoryDrag = nil
            -- Shared history defers the pending step at the combat edge.
            if MSUF_UnitEditModeActive then UndoCommitChange() end
        end

        if released and not moved then
            local picker, movers = EM2 and EM2.OverlapPicker, EM2 and EM2.Movers
            if picker and movers and picker.TryOpen(movers.Get("castbar_" .. unit), self, function(anchor)
                OpenCastbarPositionPopup(unit, anchor)
            end) then return end
            OpenCastbarPositionPopup(unit, self)
        end
    end
end

local function SetupCastbarPreviewEditHandlers(frame, unit)
    if not frame or frame.MSUF_PreviewEditHandlersSetup then
        return
    end

    local config = UNIT_CONFIG[unit] or UNIT_CONFIG.player

    frame.MSUF_PreviewEditHandlersSetup = true
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true)

    local update = PreviewDragUpdate(unit, config)
    local stop = PreviewDragStop(unit, update)
    local function Tick(self, elapsed)
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
            stop(self, "LeftButton")
        elseif not MSUF_UnitEditModeActive or IsConfigCombatLocked() then
            stop(self)
        else
            update(self, elapsed)
        end
    end
    frame:SetScript("OnMouseDown", PreviewMouseDown(unit, config, Tick))
    frame:SetScript("OnMouseUp", stop)
    frame:HookScript("OnHide", stop)
end

PreviewEdit.SetupCastbarPreviewEditHandlers = SetupCastbarPreviewEditHandlers
