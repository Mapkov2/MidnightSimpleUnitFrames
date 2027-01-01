--- EditMode/MSUF_EditMode_Core.lua - Edit Mode namespace and shared utilities
--- Registry, State and Undo, the next files in MSUF_EditMode.xml, build on Util.
local addonName, MSUF = ...
-- Functions other modules publish are resolved where they are called
-- (most load after Edit Mode): MSUF.Require raises naming this file when
-- one is missing, and a hook installed on the global still applies.
local CALLER = "Shell/EditMode/MSUF_EditMode_Core.lua"
-- Kernel/MSUF_Util.lua loads first; drag resolves unit keys at 20 Hz.
local GetBossIndexFromToken = MSUF.Require("GetBossIndexFromToken", CALLER, MSUF.Public)
local GetArenaIndexFromToken = MSUF.Require("GetArenaIndexFromToken", CALLER, MSUF.Public)
local ExportPublic = MSUF.ExportPublic
local function PublishCompat(name, value)
    return ExportPublic(name, value)
end
local EM2 = MSUF.Optional("MSUF_EM2")
if type(EM2) ~= "table" then EM2 = {} end
PublishCompat("MSUF_EM2", EM2)
MSUF.EditModeController = EM2
EM2.Kinds = MSUF.EditModeKinds

local Util = EM2.Util
if type(Util) ~= "table" then Util = {} end
EM2.Util = Util

Util.ENTRY_MOTION_DURATION = 0.18

function Util.EntryMotionEnabled()
    local db = MSUF_DB
    local general = db and db.general
    if general and (general.reduceMotion == true or general.reducedMotion == true) then return false end
    local skin = MSUF.MenuSkin
    return not skin or not skin.MotionReduced()
end

function Util.PlayEntryFade(frame)
    if not Util.EntryMotionEnabled() then return end
    local group = frame._msufEditEntryFade
    if not group then
        group = frame:CreateAnimationGroup()
        local fade = group:CreateAnimation("Alpha")
        fade:SetDuration(Util.ENTRY_MOTION_DURATION)
        fade:SetSmoothing("OUT")
        fade:SetFromAlpha(0)
        fade:SetToAlpha(1)
        frame._msufEditEntryFade = group
    end
    group:Play()
end

function Util.StopEntryFade(frame)
    local group = frame._msufEditEntryFade
    if group then group:Stop() end
end

--- Edit Mode 2 version tag.
EM2.VERSION = "2.0.0"

--- X is the frame center relative to screen center. Y uses the top edge.
--- A fixed horizontal reference keeps the displayed coordinate continuous
--- while the frame spans the center line.
EM2.Geometry = MSUF.Geometry
local EditFrameRectToUI = MSUF.Geometry.EditRect

local function EditScreenCenter()
    local left, right, top, bottom = EditFrameRectToUI(UIParent)
    if left then return (left + right) * 0.5, (bottom + top) * 0.5 end
    return ((UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 0) * 0.5,
        ((UIParent and UIParent.GetHeight and UIParent:GetHeight()) or 0) * 0.5
end

local EditRound = MSUF.Require("MSUF_RoundOffset", CALLER)

function Util.FramePositionValues(frame)
    local left, right, top, bottom = EditFrameRectToUI(frame)
    if not left then return nil end
    local centerX, centerY = EditScreenCenter()
    return EditRound((left + right) * 0.5 - centerX), EditRound(top - centerY),
        EditRound(right - left), EditRound(top - bottom)
end

--- A frame held at the screen edge keeps its saved offset beyond that edge.
--- Returns the offset for the place where it is seen, so an edit starts there.
function Util.SeenFrameOffset(frame, offsetX, offsetY)
    if not (frame and frame.IsClampedToScreen and frame:IsClampedToScreen()) then return offsetX, offsetY end
    local left, _, top, _, frameScale, uiScale = EditFrameRectToUI(frame)
    if not left then return offsetX, offsetY end
    frame:SetClampedToScreen(false)
    local savedLeft, _, savedTop = EditFrameRectToUI(frame)
    frame:SetClampedToScreen(true)
    local scaleRatio = uiScale / frameScale
    return offsetX + (left - savedLeft) * scaleRatio, offsetY + (top - savedTop) * scaleRatio
end

-- Match the nudge offset limit; the geometry conversion can amplify a typed
-- visual delta on scaled frames, so bound both the input and changed offset.
local function EditPositionNumber(value)
    value = tonumber(value)
    if not value or value ~= value or value <= -math.huge or value >= math.huge then return nil end
    return value
end

local function EditPositionClamp(value)
    return math.max(-4096, math.min(4096, value))
end

local PhysicalPixelSize = MSUF.Require("MSUF_GetPhysicalPixelSize", CALLER)

function Util.HorizontalScreenStep(amount, minimum)
    if amount == 0 then return 0 end
    local pixel = PhysicalPixelSize(UIParent, 1)
    return (amount < 0 and -1 or 1) * math.max(math.abs(amount), pixel, minimum or 0)
end

function Util.StepFrameOffsetX(frame, offset, amount, wholeOffsets)
    local _, _, _, _, frameScale, uiScale = EditFrameRectToUI(frame)
    local scaleRatio = frameScale and uiScale / frameScale or 1
    local minimum = wholeOffsets and 1 / scaleRatio or 0
    local nextX = Util.SeenFrameOffset(frame, offset, 0) + Util.HorizontalScreenStep(amount, minimum) * scaleRatio
    return EditPositionClamp(nextX)
end

-- Preserve the existing inward edge when a size edit changes the bounds.
-- Position inputs and the drag readout use the horizontal center instead.
local function ResizeEdgeX(left, right, centerX)
    if right <= centerX then return right - centerX end
    if left >= centerX then return left - centerX end
    return 0
end

function Util.FrameResizeReferenceX(frame)
    local left, right = EditFrameRectToUI(frame)
    if left then return EditRound(ResizeEdgeX(left, right, EditScreenCenter())) end
end

local function TranslateResizeReferenceX(left, right, centerX, savedX, requestedX, scaleRatio)
    local currentX = ResizeEdgeX(left, right, centerX)
    if requestedX == EditRound(currentX) then return savedX end
    requestedX = EditPositionClamp(requestedX)
    local anchorX = requestedX < 0 and right - centerX or requestedX > 0 and left - centerX or currentX
    return EditPositionClamp(EditRound(savedX + (requestedX - anchorX) * scaleRatio))
end

--- Whole offsets on the pixel grid leave a resized edge up to a unit beside its place. A size edit that follows on a
--- frame nobody moved in between aims at the same place again, or these errors would add up with every step.
local lastResize = {}

--- Forgets the edges of the last size edit when the frame was moved since: it has other offsets, or the region it hangs on
--- stands elsewhere and carried it along.
local function CheckLastResize(frame, savedX, savedY)
    local last, _, anchor = lastResize, frame:GetPoint(1)
    -- The Body of an aura lane sits on its own group, which grows and moves with every step.
    if anchor and anchor.Body == frame then _, anchor = anchor:GetPoint(1) end
    local left, right, top, bottom = EditFrameRectToUI(anchor)
    if last.frame ~= frame or last.offsetX ~= savedX or last.offsetY ~= savedY
        or last.left ~= left or last.right ~= right or last.top ~= top or last.bottom ~= bottom then
        last.x, last.y = nil, nil
        last.frame, last.left, last.right, last.top, last.bottom = frame, left, right, top, bottom
    end
end

--- The edge to aim at. One that stands where it stood before the edit is left alone.
local function ResizeReference(axis, before, now)
    local first = lastResize[axis]
    if not (first and before and math.abs(first - before) <= 1) then
        first = before
        lastResize[axis] = before
    end
    return before ~= now and first or before
end

--- resizeX marks a size edit: the inner edge to keep, or false to keep the center displayX.
function Util.TranslateFramePosition(frame, currentOffsetX, currentOffsetY, displayX, displayY, resizeX)
    local savedX = EditPositionNumber(currentOffsetX) or 0
    local savedY = EditPositionNumber(currentOffsetY) or 0
    local requestedX = EditPositionNumber(displayX)
    local requestedY = EditPositionNumber(displayY)
    local left, right, top, _, frameScale, uiScale = EditFrameRectToUI(frame)
    if not left then return savedX, savedY, false end
    local centerX, centerY = EditScreenCenter()
    local currentX, currentY = (left + right) * 0.5 - centerX, top - centerY
    local scaleRatio = uiScale / frameScale
    local nextX, nextY = savedX, savedY
    if resizeX ~= nil then
        CheckLastResize(frame, savedX, savedY)
        resizeX = ResizeReference("x", resizeX, EditRound(ResizeEdgeX(left, right, centerX)))
        requestedY = ResizeReference("y", requestedY, EditRound(currentY))
    end
    --- The edit boxes show rounded geometry. Treat that same rounded value as
    --- unchanged so editing width/height or another field cannot introduce a
    --- sub-pixel position drift. After a resize, the rounded reference edge
    --- changes and the old field value deliberately restores it.
    if resizeX then
        nextX = TranslateResizeReferenceX(left, right, centerX, savedX, resizeX, scaleRatio)
    elseif requestedX ~= nil and requestedX ~= EditRound(currentX) then
        requestedX = EditPositionClamp(requestedX)
        local seenX = Util.SeenFrameOffset(frame, savedX, savedY)
        nextX = EditPositionClamp(seenX + (requestedX - currentX) * scaleRatio)
    end
    if requestedY ~= nil and requestedY ~= EditRound(currentY) then
        requestedY = EditPositionClamp(requestedY)
        local _, seenY = Util.SeenFrameOffset(frame, savedX, savedY)
        nextY = EditPositionClamp(seenY + (requestedY - currentY) * scaleRatio)
    end
    if resizeX ~= nil then lastResize.offsetX, lastResize.offsetY = nextX, nextY end
    return nextX, nextY, nextX ~= savedX or nextY ~= savedY
end

--- An apply runs the live elements, and they write "no unit" over an open sample. Every direct apply ends here and
--- paints only the samples it touched again. key nil means all frames.
local function RepaintEditSamples(key)
    local UF = MSUF.UF
    local family = key and UF.ConfigKeyForUnit(key)
    if family ~= "boss" and family ~= "arena" and family ~= "player" then
        MSUF.PreviewAnimation.RepaintUnitSamples(family)
    end
    if family == nil or family == "boss" then UF.SyncEditBossSamples() end
    if family == nil or family == "arena" then UF.SyncEditArenaSamples() end
end

Util.RepaintEditSamples = RepaintEditSamples

function Util.ApplyAllSettingsSafe()
    local UF = MSUF and MSUF.UF
    if UF and UF.Apply then
        UF.Apply(nil)
        RepaintEditSamples()
        return true
    end
    return false
end

local function EditGroupKindForKey(key)
    key = tostring(key or "")
    if key == "gf_party" or key == "party" then return "party" end
    if key == "gf_raid" or key == "raid" then return "raid" end
    if key == "gf_mythicraid" or key == "mythicraid" then return "mythicraid" end
    if key == "gf_priority" or key == "priority" then return "priority" end
end

local function EditCastbarUnitForKey(key)
    key = tostring(key or "")
    if key:sub(1, 8) == "castbar_" then key = key:sub(9) end
    if key == "player" or key == "target" or key == "focus" or key == "boss" or key == "arena" then return key end
    if key:match("^boss%d+$") then return "boss" end
    if key:match("^arena%d+$") then return "arena" end
end

local RequestGroupGeometryApply = MSUF.Require("MSUF_RequestGroupGeometryApply", CALLER)

--- Re-applies one group kind's geometry after an Edit Mode change: through the
--- menu's apply service while the Options addon is loaded, else on GF directly
--- (its public aliases and full refreshes are the fallbacks). The layout drag
--- commit and the HUD Settings/Reset actions share it; reason names the caller.
function Util.RefreshGroupGeometryScoped(kind, reason)
    if not kind then return false end
    if RequestGroupGeometryApply(kind, reason) then
        return true
    end
    local gf = MSUF and MSUF.GF
    local mask = (gf and (gf.DIRTY_GEOMETRY or gf.DIRTY_LAYOUT or gf.DIRTY_VISUAL)) or nil
    if gf and type(gf.RefreshGeometry) == "function" then
        gf.RefreshGeometry(kind)
        return true
    end
    if gf and type(gf.RefreshVisuals) == "function" then
        gf.RefreshVisuals(kind, mask)
        return true
    end
    return false
end

local function ApplyGroupSettingsForKeySafe(kind)
    if RequestGroupGeometryApply(kind, "EM2_CORE_GROUP_GEOMETRY") then
        return true
    end
    local gf = MSUF and MSUF.GF
    if type(gf) ~= "table" or not kind then return false end
    local did = false
    local dirty
    if gf.DIRTY_GEOMETRY and gf.DIRTY_LAYOUT then
        dirty = gf.DIRTY_GEOMETRY + gf.DIRTY_LAYOUT
    else
        dirty = gf.DIRTY_GEOMETRY or gf.DIRTY_LAYOUT or gf.DIRTY_VISUAL
    end
    if InCombatLockdown and InCombatLockdown() and type(gf.DeferGroupRuntime) == "function" then
        gf.DeferGroupRuntime("layout", kind, dirty)
        did = true
    else
        if type(gf.RefreshGeometry) == "function" then
            gf.RefreshGeometry(kind)
            did = true
        end
        if type(gf.RefreshVisuals) == "function" and dirty then
            gf.RefreshVisuals(kind, dirty)
            did = true
        end
    end
    return did
end

local function ApplyCastbarSettingsForKeySafe(unit)
    unit = EditCastbarUnitForKey(unit)
    if not unit then return false end
    MSUF.Require("MSUF_ApplyCastbarUnitAndSync", CALLER)(unit)
    return true
end

--- Edit Mode writes offsets/sizes straight into MSUF_DB and never routes through
--- MSUF_UFCore_NotifyConfigChanged the way Menu2 does, so nothing marks the
--- UFCore config dirty. Factory.Apply(key) only refreshes the compiled spec for
--- Apply(nil), which means a scoped apply would run against the pre-change spec
--- and can re-anchor the frame to its old offsets. Refresh the spec first.
local function RefreshUnitConfigSpec(UF, key)
    local config = UF and UF.Config
    if not (key and config and type(config.RefreshUnit) == "function") then return false end
    local units = type(UF.UnitsForConfigKey) == "function" and UF.UnitsForConfigKey(key) or nil
    if units then
        for i = 1, #units do config.RefreshUnit(units[i]) end
        return true
    end
    config.RefreshUnit(key)
    return true
end

function Util.ApplySettingsForKeySafe(key, powerLayoutFollows)
    local groupKind = EditGroupKindForKey(key)
    if groupKind then return ApplyGroupSettingsForKeySafe(groupKind) end

    if tostring(key or ""):sub(1, 8) == "castbar_" then
        return ApplyCastbarSettingsForKeySafe(key)
    end

    local UF = MSUF and MSUF.UF
    if UF and UF.Apply then
        RefreshUnitConfigSpec(UF, key)
        local applied = UF.Apply(key) == true
        if not powerLayoutFollows then RepaintEditSamples(key) end
        return applied
    end
    return false
end

--- A frame cannot go back beside its factory anchor, its own or the global one, while that one hangs on it.
function Util.CanResetUnitPosition(key)
    local UF, Get = MSUF.UF, MSUF.Defaults.Get
    local name, unit = UF.Config.ResolveAnchorSettings({
        anchorFrameName = Get(key, "anchorFrameName"), anchorToUnitframe = Get(key, "anchorToUnitframe"),
    }, MSUF_DB.general)
    local anchor
    if name then anchor = UF.Factory.ResolveNamedAnchor(name) else anchor = UF.frames[unit] end
    return not anchor or UF.Factory.IsAnchorCandidateAllowed(anchor, key)
end

Util.Tr = MSUF.Translate

function Util.SharedUI()
    return MSUF.UI
end

function Util.ThemeColor(key, fallback)
    local ui = Util.SharedUI()
    if ui and ui.Color then return ui.Color(key, fallback) end
    return fallback
end

-- The combat lock and its message belong to the core (Kernel/MSUF_Util.lua,
-- loaded before Edit Mode on every client).
--- A handler running for a combat event passes it (PLAYER_REGEN_DISABLED
--- arrives before the lockdown starts).
function Util.IsConfigCombatLocked(event)
    return MSUF.Require("MSUF_IsConfigCombatLocked", CALLER)(event) and true or false
end

function Util.ShowConfigCombatLockMessage()
    MSUF.Require("MSUF_ShowConfigCombatLockMessage", CALLER)()
end

function Util.BlockConfigCombatLocked()
    return MSUF.Require("MSUF_BlockConfigCombatLocked", CALLER)() and true or false
end

--- The castbar drag reaches this at 20 Hz. The unit preview (Options, load on
--- demand) publishes and clears its refresh through ExportPublic, so the Public
--- mirror is read directly: no lookup call per tick, live across the LOD load.
local PublicAPI = MSUF.Public
function Util.RefreshUFPreview(reason)
    local fn = PublicAPI.UFPreview_RequestRefresh
    if type(fn) == "function" then fn(reason or "EM2") end
end

function Util.SyncMovers()
    if EM2.Movers and EM2.Movers.SyncAll then
        EM2.Movers.SyncAll()
    end
end

function Util.NotifyPositionChanged(key, immediate)
    if EM2.Focus and EM2.Focus.NotifyPositionChanged then EM2.Focus.NotifyPositionChanged(key, immediate) end
end

function Util.SyncMoversAndNotify(key, immediate)
    Util.SyncMovers()
    Util.NotifyPositionChanged(key, immediate)
end

function Util.SetMenuFocusRequest(opts)
    if type(opts) ~= "table" then return nil end
    local request = {
        key = opts.key,
        component = opts.component,
        slot = opts.slot,
        pageKey = opts.pageKey,
        sectionId = opts.sectionId,
        source = opts.source,
        explicit = true,
        changedAt = GetTime and GetTime() or 0,
    }
    PublishCompat("MSUF_EM2_MenuFocusRequest", request)
    local M = MSUF.MSUF2
    if M then M.editModeSelection = request end
    return request
end

function Util.WirePopupFocus(btn, getKey, component, source, slot)
    if not (btn and btn.HookScript) then return btn end
    btn:HookScript("OnEnter", function()
        local key = type(getKey) == "function" and getKey() or getKey
        if key and EM2.Focus and EM2.Focus.SetHover then
            EM2.Focus.SetHover(key, component, slot, { source = source })
        end
    end)
    btn:HookScript("OnLeave", function()
        if EM2.Focus and EM2.Focus.ClearHover then EM2.Focus.ClearHover(source) end
    end)
    return btn
end

Util.Round = MSUF.Geometry.RoundEven

function Util.UnitSectionForComponent(component)
    if not component or component == "frame" or component == "layout" or component == "bounds" or component == "size" then return "frame_basics" end
    if component == "name" or component == "hp" or component == "power" or component == "text" then return "text" end
    if component == "auras" then return "auras3" end
    if component == "castbar" or component == "cast" then return "castbar" end
    if component == "powerbar" or component == "power_bar" or component == "detached" or component == "detachedpowerbar" then return "power_bar" end
    if component == "anchor" or component == "anchoring" then return "anchoring" end
    if component == "portrait" then return "portrait" end
    if component == "alpha" or component == "transparency" then return "transparency" end
    if component == "status" or component == "status_icons" then return "status_icons" end
    if component == "trinket" then return "pvp_trinket" end
    return "frame_basics"
end

--- Shared unit metadata used by EditMode focus and quick popups.
--- Keeping page keys and labels here prevents silent drift between popup buttons,
--- focus routing, and Menu2 deep-link requests.
Util.UNIT_PAGE_KEYS = Util.UNIT_PAGE_KEYS or {
    player = "uf_player",
    target = "uf_target",
    targettarget = "uf_targettarget",
    focustarget = "uf_focustarget",
    focus = "uf_focus",
    pet = "uf_pet",
    pettarget = "uf_pettarget",
    boss = "uf_boss",
    arena = "uf_arena",
}
Util.UNIT_LABELS = Util.UNIT_LABELS or {
    player = "Player",
    target = "Target",
    targettarget = "Target of Target",
    focustarget = "Focus Target",
    focus = "Focus",
    pet = "Pet",
    pettarget = "Pet Target",
    boss = "Boss",
    arena = "Arena",
}
function Util.UnitPageKey(unit, fallback)
    local cfg = EM2.Registry and EM2.Registry.Get and EM2.Registry.Get(unit)
    unit = cfg and (cfg.castbarUnit or cfg.resourceUnit) or unit
    local key = Util.UNIT_PAGE_KEYS[unit]
    if key then return key end
    if fallback ~= nil then return fallback end
    return "uf_player"
end
function Util.UnitLabel(unit)
    return Util.UNIT_LABELS[unit] or tostring(unit or "")
end
--- Translated display label of a registered element. The seven detached power
--- bars share one registry label, so theirs carries the unit.
function Util.ElementLabel(key, cfg)
    local tr = Util.Tr or tostring
    if type(cfg) == "table" and cfg.popupType == "resource" and cfg.resourceUnit then
        return tr(cfg.label or "Detached power bar") .. " (" .. tr(Util.UnitLabel(cfg.resourceUnit)) .. ")"
    end
    return tr(type(cfg) == "table" and cfg.label or key)
end
function Util.NormalizeUnitKey(unit)
    if not unit then return nil end
    if unit == "targettarget" or unit == "tot" then return "targettarget" end
    if unit == "focustarget" or unit == "focus_target" or unit == "focustargettarget" then return "focustarget" end
    if GetBossIndexFromToken(unit) then return "boss" end
    if GetArenaIndexFromToken(unit) then return "arena" end
    return unit
end
function Util.NormalizeSimpleUnit(unit, allowBossIndex)
    if unit == "boss" then return allowBossIndex and "boss1" or "boss" end
    if unit == "arena" then return allowBossIndex and "arena1" or "arena" end
    if allowBossIndex and type(unit) == "string" and unit:match("^boss%d+$") then return unit end
    if (not allowBossIndex) and type(unit) == "string" and unit:match("^boss%d+$") then return "boss" end
    if allowBossIndex and type(unit) == "string" and unit:match("^arena%d+$") then return unit end
    if (not allowBossIndex) and type(unit) == "string" and unit:match("^arena%d+$") then return "arena" end
    if unit == "player" or unit == "target" or unit == "focus" or unit == "pet" then return unit end
    return nil
end

function Util.NormalizeFocusKey(key)
    if type(key) ~= "string" or key == "" then return nil end
    key = key:lower()
    if key:sub(1, 5) == "aura_" then return Util.NormalizeFocusKey(key:sub(6)) end
    if key == "tot" then return "targettarget" end
    if key == "focus_target" or key == "focustargettarget" then return "focustarget" end
    if key == "uf_player" then return "player" end
    if key == "uf_target" then return "target" end
    if key == "uf_targettarget" then return "targettarget" end
    if key == "uf_focustarget" then return "focustarget" end
    if key == "uf_focus" then return "focus" end
    if key == "uf_pet" then return "pet" end
    if key == "uf_pettarget" then return "pettarget" end
    if key == "uf_boss" then return "boss" end
    if key == "uf_arena" then return "arena" end
    if key:match("^boss%d+$") then return "boss" end
    if key:match("^arena%d+$") then return "arena" end
    return key
end

function Util.NormalizeFocusComponent(component)
    if type(component) ~= "string" or component == "" then return nil end
    component = component:lower()
    if component == "health" or component == "healthtext" or component == "hptext" then return "hp" end
    if component == "powertext" then return "power" end
    if component == "aura" or component == "buff" or component == "buffs" or component == "debuff" or component == "debuffs" then return "auras" end
    if component == "cast" then return "castbar" end
    return component
end

function Util.NormalizeFocusSlot(slot)
    if type(slot) ~= "string" or slot == "" then return nil end
    slot = slot:lower()
    if slot == "l" then return "left" end
    if slot == "c" then return "center" end
    if slot == "r" then return "right" end
    return slot
end

function Util.SyncUnitTextMenuState(M, key, component, slot)
    if not (M and key and (component == "name" or component == "hp" or component == "power")) then return end
    M.unitTextTabSelection = M.unitTextTabSelection or {}
    M.unitTextTabSelection[key] = component
    if slot then
        M.unitTextSlotSelection = M.unitTextSlotSelection or {}
        M.unitTextSlotSelection[key] = M.unitTextSlotSelection[key] or {}
        M.unitTextSlotSelection[key][component] = slot
    end
end

--- Profile identity stamps (MSUF.ProfileRuntime): a snapshot restores only
--- into the profile it was taken from, never into one switched to, reset or
--- imported since.
local function ProfileIdentity()
    local runtime = MSUF and MSUF.ProfileRuntime
    return runtime and runtime.Identity and runtime.Identity() or nil
end

local function IsCurrentProfile(identity)
    local runtime = MSUF and MSUF.ProfileRuntime
    if not (runtime and runtime.IsCurrentIdentity) then return true end
    return runtime.IsCurrentIdentity(identity) == true
end

local function SharedHistoryService()
    return MSUF.History
end

--- State and Undo read these.
Util.ApplyGroupSettingsForKeySafe = ApplyGroupSettingsForKeySafe
Util.ProfileIdentity, Util.IsCurrentProfile = ProfileIdentity, IsCurrentProfile
Util.SharedHistoryService = SharedHistoryService
