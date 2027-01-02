local _, MSUF = ...
local FILE = "Features/Gameplay/MSUF_Feature_TotemPreview.lua"
local Require, Optional = MSUF.Require, MSUF.Optional
local PixelLayoutRegion = Require("MSUF_PixelLayoutRegion", FILE)
local ResolveIconTexturePath = Require("MSUF_ResolveIconTexturePath", FILE)
local ExportPublic = MSUF.ExportPublic
local IsSecret = MSUF.Util.IsSecret
local GameplayShared = MSUF.MSUF_GameplayShared or MSUF.Gameplay or {}

-- Blizzard totem/statue preview controller.
-- Lets edit mode display and move Blizzard's totem-style frame without taking ownership of
-- the live Blizzard frame during combat. Saved offsets flow through gameplay config helpers.
local CreateFrame = CreateFrame
local UIParent = UIParent
local UnitClass = UnitClass
local InCombatLockdown = InCombatLockdown
local C_Spell = C_Spell
local GetCursorPosition = GetCursorPosition
local GameTooltip = GameTooltip
local type, tonumber, pairs = type, tonumber, pairs
local math_floor = math.floor

-- SetOnUpdateMode takes an Enum.OnUpdateMode value, not a name; a string argument leaves the
-- driver disabled and silently kills the drag OnUpdate.
local ONUPDATE_MODE_DISABLED = (Enum and Enum.OnUpdateMode and Enum.OnUpdateMode.Disabled) or 0
local ONUPDATE_MODE_RUN_WHEN_VISIBLE = (Enum and Enum.OnUpdateMode and Enum.OnUpdateMode.RunWhenVisible) or 1

local Tr = MSUF.Translate

local _L_BLIZZARD_TOTEM_PREVIEW = Tr("Blizzard TotemFrame Preview")
local _L_DRAG_OR_ARROW_KEYS = Tr("Drag or arrow keys to move.")
local _EnsureGameplayDefaults = MSUF.MSUF_EnsureGameplayDefaults
-- EnsureGameplayDefaults re-seeds ~33 keys on every call; the fast variant returns the cached
-- table and only falls back to the full seed before the first one has run.
local _GetGameplayDB = MSUF.MSUF_GetGameplayDBFast or _EnsureGameplayDefaults
local _GetPlayerSpecID = GameplayShared.GetPlayerSpecID
local _Clamp = GameplayShared.Clamp
local _ClampOffset, _NudgeOffset = GameplayShared.ClampOffset, GameplayShared.NudgeOffset
local _SetupArrowNudge = GameplayShared.SetupArrowNudge
local _BeginHistory = GameplayShared.BeginHistory
local _CommitHistory = GameplayShared.CommitHistory
local _CheckpointHistory = GameplayShared.CheckpointHistory
local _SelectNudgeFrame = GameplayShared.SelectNudgeFrame

local function _SyncTotemOffsetSliders()
    -- Menu2 owns the offset sliders. RequestRefresh coalesces through a queued flag, so calling
    -- this once per drag pixel collapses into one page resync per MENU_REFRESH_DELAY.
    local menu = Optional("MSUF2")
    if not (menu and menu.RequestRefresh) then return end
    local frame = menu.frame
    if not (frame and frame.IsShown and frame:IsShown()) then return end
    menu.RequestRefresh(nil, "gameplay-totems-offset")
end

local function _SyncTotemPreviewMenu()
    local menu = Optional("MSUF2")
    if not menu then return end
    local entry = menu.cache and menu.cache.gameplay
    if not entry then return end
    if menu.activeKey == "gameplay" and menu.RequestRefresh then
        menu.RequestRefresh(entry.ctx, "gameplay-totems-preview")
    elseif menu.MarkMenuDataDirty then
        menu.MarkMenuDataDirty("gameplay-totems-preview")
    end
end

do
    local eventFrame
    local originalLayout
    local managed = false
    local hooked = false
    local previewWanted = false
    local previewFrame
    local previewButton

    local BLIZZ_TOTEM_BASE_SIZE = 37
    local MONK_BLACK_OX_STATUE_SPELL_ID = 115315
    local MONK_JADE_SERPENT_STATUE_SPELL_ID = 115313
    local VALID_ANCHORS = {
        TOPLEFT = true, TOP = true, TOPRIGHT = true,
        LEFT = true, CENTER = true, RIGHT = true,
        BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
    }

    local _RefreshBlizzardTotems

    -- The player's class cannot change within a session, but UnitClass can still answer nil
    -- during very early load, so only a resolved token is cached. The token no longer decides
    -- availability, it only picks the statue icon the preview shows for Monks.
    local playerClassCache
    local function _GetPlayerClass()
        local class = playerClassCache
        if class == nil then
            if not UnitClass then return nil end
            local _, token = UnitClass("player")
            if token == nil then return nil end
            class = token
            playerClassCache = class
        end
        return class
    end

    -- TotemFrameMixin:Update walks STANDARD_TOTEM_PRIORITIES for every class and only reorders
    -- the four slots for Shamans, so any class that puts something into a totem slot (Death
    -- Knight ghoul, Paladin Consecration, Monk statues) gets a frame. Availability is therefore
    -- only about Blizzard's frame existing.
    local function _PlayerHasBlizzardTotemFrame()
        return TotemFrame ~= nil
    end

    local function _CanMoveBlizzardTotemFrame()
        return not (InCombatLockdown and InCombatLockdown())
    end

    local function _AnchorValue(value, fallback)
        if type(value) == "string" and VALID_ANCHORS[value] then
            return value
        end
        return fallback
    end

    local function _TotemIconScale(g)
        local size = _Clamp(math_floor((tonumber(g and g.playerTotemsIconSize) or 24) + 0.5), 8, 64)
        return size / BLIZZ_TOTEM_BASE_SIZE
    end

    local function _GetPreviewSpellID()
        local class = _GetPlayerClass()
        if class == "MONK" then
            return (_GetPlayerSpecID() == 270) and MONK_JADE_SERPENT_STATUE_SPELL_ID or MONK_BLACK_OX_STATUE_SPELL_ID
        end
        return nil
    end

    local function _GetPreviewIconTexture()
        local spellID = _GetPreviewSpellID()
        if spellID and C_Spell and C_Spell.GetSpellTexture then
            local icon = C_Spell.GetSpellTexture(spellID)
            if icon then
                return ResolveIconTexturePath(icon)
            end
        end

        return 136099
    end

    -- Keep the original player parent by default. A selected external
    -- attachment supplies geometry only and never becomes TotemFrame's parent.
    local attachedTotem
    local function _ReleaseTotem()
        if not attachedTotem then return end
        MSUF.EditModeController.Registry.ReleaseAnchor(attachedTotem)
        attachedTotem = nil
    end

    local function _TotemTarget(g, point)
        local key = g and g.playerTotemsAnchor
        if key and key ~= "player" then
            if key == "none" then
                _ReleaseTotem()
                return UIParent
            end
            if attachedTotem ~= TotemFrame then _ReleaseTotem() end
            attachedTotem = TotemFrame
            return MSUF.EditModeController.Registry.AnchorParent(attachedTotem, key, point)
        end
        _ReleaseTotem()
        return MSUF.UF.frames.player
    end

    local function _AnchorPreview(frame, g, offX, offY)
        if not frame then return end
        -- Preview and live override use the same anchor resolver so saved offsets match what
        -- the user drags in EditMode.

        local anchorFrom = _AnchorValue(g and g.playerTotemsAnchorFrom, "TOPLEFT")
        local anchorTo = _AnchorValue(g and g.playerTotemsAnchorTo, "BOTTOMLEFT")
        local x = (type(offX) == "number") and offX or (tonumber(g and g.playerTotemsOffsetX) or 0)
        local y = (type(offY) == "number") and offY or (tonumber(g and g.playerTotemsOffsetY) or -6)

        frame:ClearAllPoints()
        local target = _TotemTarget(g, anchorTo)
        if target then
            frame:SetPoint(anchorFrom, target, anchorTo, x, y)
        else
            frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
        end
    end

    -- Container fan-out runs on every apply, so it stays allocation-free: no `seen` table and no
    -- per-call closures. There are only four candidates, so dedupe is done by direct comparison.
    local function _InvokeManagedContainer(container, frame, method, a, b, c)
        if not container or container == a or container == b or container == c then return container end
        local fn = container[method]
        if type(fn) == "function" then fn(container, frame) end
        return container
    end

    local function _ForEachTotemManagedContainer(frame, method)
        local a = _InvokeManagedContainer(frame and frame.layoutParent, frame, method)
        local b
        local getter = GetPlayerBottomManagedFrameContainer
        if type(getter) == "function" then
            b = _InvokeManagedContainer(getter(), frame, method, a)
        end
        local c = _InvokeManagedContainer(PlayerBottomManagedFrameContainer, frame, method, a, b)
        _InvokeManagedContainer(PlayerFrameBottomManagedFramesContainer, frame, method, a, b, c)
    end

    local function _RemoveFromTotemManagedContainers(frame)
        _ForEachTotemManagedContainer(frame, "RemoveManagedFrame")
    end

    local function _ReturnToTotemManagedContainer(frame)
        if not (frame and frame.IsShown and frame:IsShown()) then return end
        _ForEachTotemManagedContainer(frame, "AddManagedFrame")
    end

    local function _StoreOriginalLayout(frame)
        if not frame or originalLayout then return end

        -- Blizzard owns TotemFrame layout. Store the full original anchor/parent state before
        -- MSUF takes temporary preview ownership so it can be restored losslessly. Each takeover
        -- captures its own snapshot; a release drops it.
        local info = {
            parent = frame:GetParent(),
            scale = frame:GetScale(),
            strata = frame:GetFrameStrata(),
            level = frame:GetFrameLevel(),
            ignoreFramePositionManager = frame.ignoreFramePositionManager,
            points = {},
        }

        if IsSecret(info.strata) then info.strata = nil end
        if IsSecret(info.level) then info.level = nil end
        for i = 1, frame:GetNumPoints() do
            local point, relativeTo, relativePoint, x, y = frame:GetPoint(i)
            info.points[#info.points + 1] = {
                point = point,
                relativeTo = relativeTo,
                relativePoint = relativePoint,
                x = x,
                y = y,
            }
        end

        originalLayout = info
    end

    local function _OnBlizzardTotemFrameTouched()
        if _RefreshBlizzardTotems then
            _RefreshBlizzardTotems()
        end
    end

    local function _HookBlizzardTotemFrame(frame)
        if not frame or hooked then return end
        hooked = true
        -- TotemFrameMixin:Update ends with Layout() + SetShown(), so a post-hook lands exactly
        -- once after Blizzard finished rebuilding, for every reason Blizzard rebuilds
        -- (PLAYER_TOTEM_UPDATE, shapeshift, talents, spec). That replaces guessing with timers
        -- off UNIT_SPELLCAST_SUCCEEDED.
        if type(frame.Update) == "function" and hooksecurefunc then
            hooksecurefunc(frame, "Update", _OnBlizzardTotemFrameTouched)
        end
        -- Kept as a net for third parties that Show() the frame without going through Update.
        frame:HookScript("OnShow", _OnBlizzardTotemFrameTouched)
    end

    local function _RestoreBlizzardTotemFrame()
        if not managed then
            if not previewWanted then _ReleaseTotem() end
            return true
        end

        local frame = TotemFrame
        if not frame then
            _ReleaseTotem()
            managed = false
            originalLayout = nil
            return true
        end

        if not _CanMoveBlizzardTotemFrame() then
            -- Secure/protected frame layout changes are deferred by returning false to the
            -- caller; do not partially restore while combat-locked.
            return false
        end

        if not previewWanted then _ReleaseTotem() end
        local info = originalLayout
        managed = false
        originalLayout = nil

        if not info then return true end

        if frame.SetParent then
            frame:SetParent(info.parent or UIParent)
        end

        frame:ClearAllPoints()
        if info.points and #info.points > 0 then
            for _, pt in pairs(info.points) do
                frame:SetPoint(pt.point, pt.relativeTo or UIParent, pt.relativePoint or pt.point, pt.x or 0, pt.y or 0)
            end
        else
            frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end

        if info.scale and frame.SetScale then frame:SetScale(info.scale) end
        if info.strata and frame.SetFrameStrata then frame:SetFrameStrata(info.strata) end
        if info.level and frame.SetFrameLevel then frame:SetFrameLevel(info.level) end
        -- Hand the managed-frame flag back only if MSUF assigned it and it still holds MSUF's
        -- value; a change another owner made in between stays.
        if info.flagAssigned and frame.ignoreFramePositionManager == true then
            frame.ignoreFramePositionManager = info.ignoreFramePositionManager
        end
        if frame.Layout then frame:Layout() end
        _ReturnToTotemManagedContainer(frame)

        -- Returning true means ownership is back with Blizzard and MSUF should stop applying
        -- preview offsets until the user enables the helper again.
        return true
    end

    -- SetScale stores a 32-bit float, so a value read back never compares equal to the double we
    -- computed. Geometry offsets are integers and round-trip exactly.
    local SCALE_EPSILON = 0.0005

    local function _TotemAnchorMatches(frame, anchorFrom, relativeTo, anchorTo, x, y)
        if frame:GetNumPoints() ~= 1 then return false end
        local point, currentRelativeTo, relativePoint, currentX, currentY = frame:GetPoint(1)
        return point == anchorFrom
            and currentRelativeTo == relativeTo
            and relativePoint == anchorTo
            and currentX == x
            and currentY == y
    end

    local function _ApplyBlizzardTotemFrame(g)
        local frame = TotemFrame
        if not frame then return false end

        if not _CanMoveBlizzardTotemFrame() then
            return false
        end

        local onPlayer = not g.playerTotemsAnchor or g.playerTotemsAnchor == "player"
        local playerFrame = onPlayer and MSUF.UF.frames.player
        local unitFramesOff = MSUF.Lifecycle.SystemOff("unitframes")
        local db = MSUF_DB
        local playerConf = db and db.player
        -- No MSUF player frame at all, or one still off until its activation succeeds: TotemFrame stays with Blizzard's.
        if onPlayer and ((playerConf and playerConf.enabled == false) or (unitFramesOff and not playerFrame)
            or (playerFrame and playerFrame._msufVariantOff)) then
            return _RestoreBlizzardTotemFrame()
        end
        _StoreOriginalLayout(frame)
        _HookBlizzardTotemFrame(frame)

        -- Blizzard rebuilds TotemFrame far more often than the user changes these settings, so
        -- every write below is verified first. A redundant refresh then costs a handful of
        -- getters instead of a parent/anchor/scale/strata rewrite.
        managed = true

        -- ManagedFrameMixin:OnShow re-adds the frame on every show, so this cannot be gated to
        -- the first apply. Both sides are self-guarding: AddManagedFrame bails on
        -- ignoreFramePositionManager, RemoveManagedFrame bails when the frame is not tracked, so
        -- repeat calls cost one table lookup and never trigger a container Layout.
        -- The flag is a field on Blizzard's frame that Blizzard reads
        -- (ManagedFrameContainerMixin:AddManagedFrame, ManagedFrameSystem.lua:58; Classic
        -- UIParent.lua:163), and it is the only way AddManagedFrame offers to keep the frame in
        -- place: without it the first totem of a fight hands TotemFrame back to the hidden Blizzard
        -- PlayerFrame for the whole fight, because nothing may move it in combat. Blizzard sets the
        -- same field on PlayerCastingBarFrame (PlayerFrame.lua:36). It is written once per
        -- ownership, never on Blizzard's rebuilds, and restored on release.
        if frame.ignoreFramePositionManager ~= true then
            frame.ignoreFramePositionManager = true
            originalLayout.flagAssigned = true
        end
        _RemoveFromTotemManagedContainers(frame)

        -- Unit Frames turned off while playing: MSUF's player frame is hidden and Blizzard's returns with the next
        -- reload only. Until then the totems keep their place and size without the hidden parent.
        local wantParent = playerFrame and not unitFramesOff and playerFrame or UIParent
        if frame.SetParent and frame:GetParent() ~= wantParent then
            frame:SetParent(wantParent)
        end

        local anchorFrom = _AnchorValue(g and g.playerTotemsAnchorFrom, "TOPLEFT")
        local anchorTo = _AnchorValue(g and g.playerTotemsAnchorTo, "BOTTOMLEFT")
        local x = tonumber(g and g.playerTotemsOffsetX) or 0
        local y = tonumber(g and g.playerTotemsOffsetY) or -6
        local target = _TotemTarget(g, anchorTo)
        if target then
            if not _TotemAnchorMatches(frame, anchorFrom, target, anchorTo, x, y) then
                frame:ClearAllPoints()
                frame:SetPoint(anchorFrom, target, anchorTo, x, y)
            end
        elseif not _TotemAnchorMatches(frame, "CENTER", UIParent, "CENTER", x, y) then
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
        end

        if frame.SetScale then
            local baseScale = (originalLayout and originalLayout.scale) or 1
            local hiddenScale = playerFrame and unitFramesOff and playerFrame:GetScale() or 1
            local scale = math.min(_TotemIconScale(g) * baseScale * hiddenScale, 2.50)
            local current = frame:GetScale() or 1
            if current > scale + SCALE_EPSILON or current < scale - SCALE_EPSILON then
                frame:SetScale(scale)
            end
        end

        -- Only this opt-in owner may move the native frame. Auto follows the
        -- player again, or releases a manual rank on a detached frame.
        local layer = MSUF.UF.Layers.HUDRank(g.playerTotemsLayer)
        local strata, level
        if layer then
            strata, level = "MEDIUM", MSUF.UF.Layers.ElementLevel(layer, 0)
            originalLayout.manualLayer = true
        elseif playerFrame then
            strata = playerFrame:GetFrameStrata()
            local playerLevel = playerFrame:GetFrameLevel()
            if not IsSecret(playerLevel) and playerLevel then level = playerLevel + 5 end
            originalLayout.manualLayer = nil
        elseif originalLayout.manualLayer then
            strata, level = originalLayout.strata, originalLayout.level
            originalLayout.manualLayer = nil
        end
        if not IsSecret(strata) and strata then
            local current = frame:GetFrameStrata()
            if not IsSecret(current) and current ~= strata then frame:SetFrameStrata(strata) end
        end
        if level then
            local current = frame:GetFrameLevel()
            if not IsSecret(current) and current ~= level then frame:SetFrameLevel(level) end
        end

        -- No Layout() here on purpose: LayoutMixin:Layout has no dirty check and allocates a
        -- child list on every call, while parent/anchor/scale/strata changes never affect child
        -- layout. Blizzard already calls Layout() at the end of its own Update.
        return true
    end

    local function _ApplyPreviewAnchorOnly(g, offX, offY)
        if not previewFrame then return end
        _AnchorPreview(previewFrame, g, offX, offY)
    end

    local function _SetPreviewDragEnabled(enabled)
        if not previewFrame or not previewFrame._msufDragOverlay then return end

        local overlay = previewFrame._msufDragOverlay
        if enabled then
            overlay:Show()
            overlay:EnableMouse(true)
        else
            overlay:EnableMouse(false)
            MSUF.EditModeKinds.Detach(overlay)
            if overlay.SetOnUpdateMode then overlay:SetOnUpdateMode(ONUPDATE_MODE_DISABLED) end
            overlay._msufDragging = nil
            -- A hidden frame gets no OnMouseUp, so a drag cut short is recorded here.
            _CommitHistory(overlay)
            overlay:Hide()
        end
    end

    local function _EnsurePreviewFrame()
        if previewFrame then return previewFrame end

        previewFrame = PixelLayoutRegion(CreateFrame("Frame", "MSUF_PlayerTotemsPreviewFrame", UIParent))
        previewFrame:SetFrameStrata("MEDIUM")
        previewFrame:SetFrameLevel(200)

        previewButton = PixelLayoutRegion(CreateFrame("Button", nil, previewFrame, "TotemButtonTemplate"))
        previewButton:SetSize(BLIZZ_TOTEM_BASE_SIZE, BLIZZ_TOTEM_BASE_SIZE)
        previewButton.layoutIndex = 1
        previewButton.slot = 0
        previewButton:EnableMouse(false)
        if previewButton.SetScript then
            previewButton:SetScript("OnUpdate", nil)
            if previewButton.SetOnUpdateMode then previewButton:SetOnUpdateMode(ONUPDATE_MODE_DISABLED) end
        end
        if previewButton.Icon and previewButton.Icon.Cooldown then previewButton.Icon.Cooldown:Hide() end
        if previewButton.Duration then
            previewButton.Duration:SetText("")
            previewButton.Duration:Hide()
        end
        if not (previewButton.Icon and previewButton.Icon.Texture) then
            local icon = PixelLayoutRegion(previewButton:CreateTexture(nil, "ARTWORK"))
            icon:SetAllPoints(previewButton)
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            previewButton._msufFallbackIcon = icon
        end

        local overlay = PixelLayoutRegion(CreateFrame("Button", nil, previewFrame))
        overlay:SetAllPoints(previewButton)
        overlay:SetFrameLevel(previewFrame:GetFrameLevel() + 20)
        overlay:EnableMouse(false)
        overlay:Hide()

        local highlight = PixelLayoutRegion(overlay:CreateTexture(nil, "OVERLAY"))
        highlight:SetAllPoints()
        highlight:SetColorTexture(1, 1, 1, 0.08)
        highlight:Hide()
        overlay._msufHi = highlight

        overlay:SetScript("OnEnter", function(self)
            if self._msufHi then self._msufHi:Show() end
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(_L_BLIZZARD_TOTEM_PREVIEW, 1, 1, 1)
        GameTooltip:AddLine(_L_DRAG_OR_ARROW_KEYS, 0.9, 0.9, 0.9)
                GameTooltip:Show()
            end
        end)
        overlay:SetScript("OnLeave", function(self)
            if self._msufHi then self._msufHi:Hide() end
            if GameTooltip then GameTooltip:Hide() end
        end)
        overlay:SetScript("OnHide", function(self)
            self._msufHi:Hide()
            if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
        -- Hoisted out of OnMouseDown: one closure for the module instead of a fresh one per drag.
        local function _DragOnUpdate(frame)
            if not frame._msufDragging then return end
            local dragG = frame._msufDragG
            if not dragG then return end

            local x, y = GetCursorPosition()
            local uiScale = frame._msufDragScale
            x = x / uiScale
            y = y / uiScale

            local offX = _ClampOffset(frame._msufDragStartOffX + (x - frame._msufDragStartCursorX))
            local offY = _ClampOffset(frame._msufDragStartOffY + (y - frame._msufDragStartCursorY))
            if offX == frame._msufDragLastOffX and offY == frame._msufDragLastOffY then return end

            frame._msufDragLastOffX = offX
            frame._msufDragLastOffY = offY
            dragG.playerTotemsOffsetX = offX
            dragG.playerTotemsOffsetY = offY
            _ApplyPreviewAnchorOnly(dragG, offX, offY)

            _SyncTotemOffsetSliders()
        end

        overlay:SetScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" then return end

            local g = _GetGameplayDB()
            -- Sampled once: the drag delta must be measured against the same scale it started
            -- with, and it saves a C call per rendered frame.
            local scale = previewFrame:GetEffectiveScale()
            local cursorX, cursorY = GetCursorPosition()

            self._msufDragG = g
            self._msufDragScale = scale
            self._msufDragStartCursorX = cursorX / scale
            self._msufDragStartCursorY = cursorY / scale
            self._msufDragStartOffX = tonumber(g.playerTotemsOffsetX) or 0
            self._msufDragStartOffY = tonumber(g.playerTotemsOffsetY) or -6
            self._msufDragLastOffX = self._msufDragStartOffX
            self._msufDragLastOffY = self._msufDragStartOffY
            self._msufDragging = true
            _BeginHistory(self, "TotemFrame position", "gameplay:totems:position")

            if self.SetOnUpdateMode then self:SetOnUpdateMode(ONUPDATE_MODE_RUN_WHEN_VISIBLE) end
            MSUF.EditModeKinds.Attach("gameplay", self, _DragOnUpdate)
        end)
        overlay:SetScript("OnMouseUp", function(self, button)
            if button ~= "LeftButton" then return end
            self._msufDragging = nil
            MSUF.EditModeKinds.Detach(self)
            if self.SetOnUpdateMode then self:SetOnUpdateMode(ONUPDATE_MODE_DISABLED) end
            _SelectNudgeFrame(self, true)

            if _RefreshBlizzardTotems then
                _RefreshBlizzardTotems()
            end

            _SyncTotemOffsetSliders()
            _CommitHistory(self)
        end)

        _SetupArrowNudge(overlay,
            function(_, dx, dy)
                local g = _GetGameplayDB()
                if not previewFrame or not previewFrame._msufPreviewActive then return false end

                _NudgeOffset(g, "playerTotemsOffsetX", 0, dx)
                _NudgeOffset(g, "playerTotemsOffsetY", -6, dy)
                _ApplyPreviewAnchorOnly(g)
                if _RefreshBlizzardTotems then
                    _RefreshBlizzardTotems()
                end

                _SyncTotemOffsetSliders()
                _CheckpointHistory("TotemFrame position", "gameplay:totems:position")
                return true
            end,
            function()
                return previewFrame and previewFrame._msufPreviewActive and overlay.IsShown and overlay:IsShown()
            end)

        previewFrame._msufDragOverlay = overlay
        previewFrame:Hide()
        return previewFrame
    end

    local function _ApplyPreview(g)
        local frame = _EnsurePreviewFrame()
        local firstApply = not frame._msufPreviewActive
        frame._msufPreviewActive = true
        if firstApply or frame._msufPreviewLayer ~= g.playerTotemsLayer then
            MSUF.UF.Layers.ApplyHUDLayer(frame, g.playerTotemsLayer)
            frame._msufPreviewLayer = g.playerTotemsLayer
        end

        -- Every Blizzard TotemFrame rebuild now reaches this function too, so the button
        -- decoration only runs when the preview is opened or the icon size actually changed.
        -- The live TotemFrame is a child of the player frame and takes its scale; the preview is not.
        local playerFrame = (not g.playerTotemsAnchor or g.playerTotemsAnchor == "player") and MSUF.UF.frames.player
        local scale = _TotemIconScale(g) * (playerFrame and playerFrame:GetScale() or 1)
        if firstApply or frame._msufAppliedIconScale ~= scale then
            frame._msufAppliedIconScale = scale
            frame:SetScale(scale)
        end

        if previewButton then
            if firstApply then
                -- TotemFrame with one icon: Blizzard's layout keeps its padding around it (Classic has none).
                local left, top = TotemFrame.leftPadding or 0, TotemFrame.topPadding or 0
                frame:SetSize(BLIZZ_TOTEM_BASE_SIZE + left, BLIZZ_TOTEM_BASE_SIZE + top)
                previewButton:ClearAllPoints()
                previewButton:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -top)
                previewButton.layoutIndex = 1
                previewButton.slot = 0
                if previewButton.Icon and previewButton.Icon.Cooldown then previewButton.Icon.Cooldown:Hide() end
                if previewButton.Duration then
                    previewButton.Duration:SetText("")
                    previewButton.Duration:Hide()
                end
                previewButton:Show()
            end
            -- Resolved every time rather than gated on firstApply: the Monk statue icon depends
            -- on spec, and a spec change reaches us through Blizzard's own rebuild.
            local icon = _GetPreviewIconTexture()
            if frame._msufAppliedIcon ~= icon then
                frame._msufAppliedIcon = icon
                local texture = (previewButton.Icon and previewButton.Icon.Texture) or previewButton._msufFallbackIcon
                if texture then
                    texture:SetTexture(icon)
                    texture:Show()
                end
            end
        end

        _AnchorPreview(frame, g)
        frame:Show()
        _SetPreviewDragEnabled(true)
    end

    local function _ClearPreview()
        if not (previewFrame and previewFrame._msufPreviewActive) then return end
        previewFrame._msufPreviewActive = nil
        previewFrame:Hide()
        _SetPreviewDragEnabled(false)
    end

    local refreshing = false
    function _RefreshBlizzardTotems()
        local g = _GetGameplayDB()
        -- `managed` keeps the door open while the feature is already off: a restore refused
        -- during combat still has to run once the lockdown lifts.
        if not (g and g.enablePlayerTotems) and not previewWanted and not managed
            and not (previewFrame and previewFrame._msufPreviewActive) then return end
        -- The OnShow hook fires from inside Blizzard's Update, which the post-hook also covers.
        -- Re-entry would just redo the work the outer pass is about to verify anyway.
        if refreshing then return end
        refreshing = true

        local hasTotemFrame = _PlayerHasBlizzardTotemFrame()

        if not hasTotemFrame and previewWanted then
            previewWanted = false
            _SyncTotemPreviewMenu()
        end

        if hasTotemFrame and previewWanted then
            _ApplyPreview(g)
        else
            _ClearPreview()
        end

        if not hasTotemFrame or not (g and g.enablePlayerTotems) then
            _RestoreBlizzardTotemFrame()
        else
            _ApplyBlizzardTotemFrame(g)
        end

        refreshing = false
    end

    MSUF.Lifecycle.OnSystemStop("unitframes", _RefreshBlizzardTotems)

    local function _EnsureEventFrame()
        if eventFrame then return end

        eventFrame = PixelLayoutRegion(CreateFrame("Frame", "MSUF_PlayerTotemsBlizzardEventFrame", UIParent))
        eventFrame:SetScript("OnEvent", function(self, event)
            if event == "ADDON_LOADED" and not TotemFrame then
                return
            end

            _RefreshBlizzardTotems()

            -- Turning the feature off during combat leaves this frame registered for exactly one
            -- event so the deferred restore can finish. Drop it again once ownership is back.
            if self._msufRestorePending and not managed then
                self._msufRestorePending = nil
                self:UnregisterAllEvents()
            end
        end)
    end

    local totemWasActive = false
    function MSUF.MSUF_Gameplay_PlayerTotems_Apply(g)
        local enabled = g and g.enablePlayerTotems == true
        if not enabled then
            local wasPreview = previewWanted
            previewWanted = false
            _ClearPreview()
            if wasPreview then _SyncTotemPreviewMenu() end
            if eventFrame then
                eventFrame._msufRestorePending = nil
                eventFrame:UnregisterAllEvents()
            end
            if totemWasActive and not _RestoreBlizzardTotemFrame() and eventFrame then
                -- Combat refused the restore. Without this the frame would keep MSUF's anchor
                -- until the next enable or reload, because every event was just dropped.
                eventFrame._msufRestorePending = true
                eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
            end
            totemWasActive = false
            return
        end

        _EnsureEventFrame()
        eventFrame:UnregisterAllEvents()
        eventFrame:RegisterEvent("ADDON_LOADED")
        eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
        eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")

        -- PLAYER_TOTEM_UPDATE is a cheap safety net for the window before the Update post-hook is
        -- installed. Totem changes afterwards arrive through that hook, so no cast-driven
        -- refresh is registered: it fired on every successful cast and only ever re-did work the
        -- hook already covers. Registered unconditionally: the event never fires for a character
        -- that never fills a totem slot, and gating it on TotemFrame existing would drop the net
        -- exactly in the case it covers.
        eventFrame:RegisterEvent("PLAYER_TOTEM_UPDATE")

        totemWasActive = true
        _RefreshBlizzardTotems()
    end

    ExportPublic("MSUF_PlayerTotems_ForceRefresh", _RefreshBlizzardTotems)

    -- The factory calls this once the player frame really went on or off: that also decides who holds
    -- the totems, and no fight may move them.
    function MSUF.MSUF_PlayerTotems_SyncPlayerFrame()
        if not totemWasActive then return end
        local anchor = _GetGameplayDB().playerTotemsAnchor
        if anchor and anchor ~= "player" then return end
        _RefreshBlizzardTotems()
    end

    function MSUF.MSUF_PlayerTotems_TogglePreview()
        previewWanted = not previewWanted
        _RefreshBlizzardTotems()
    end

    -- The live TotemFrame takes a new frame scale from its parent, only an open preview has to follow.
    function MSUF.MSUF_PlayerTotems_RescalePreview()
        if previewFrame and previewFrame._msufPreviewActive then _ApplyPreview(_GetGameplayDB()) end
    end

    function MSUF.MSUF_PlayerTotems_IsPreviewActive()
        return previewWanted and true or false
    end
end
