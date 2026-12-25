--- Boss/arena descriptor closures share frames, anchoring and lifecycle.
--- Pools.Define captures the descriptor once; casts read only upvalues.
--- Unsupported kinds never build a pool or rewrite their saved backend.
--- Descriptor fields and entry points are documented in Castbars/README.md.

local _, MSUF = ...
local Castbars = MSUF.Require("MSUF", "Castbars/MSUF_CastbarPools.lua").Castbars
local Previews = Castbars.Previews
local Utils = Castbars.Utils
local Frames = Castbars.Frames
local Anchors = Castbars.Anchors
local Backend = Castbars.Backend
local Config = Castbars.Config
local Core = Castbars.Core
local Driver = Castbars.Driver
local Engine = Castbars.Engine
local Pools = Castbars.Pools
local Runtime = Castbars.Runtime
local Visuals = Castbars.Visuals

MSUF.Castbars = MSUF.Castbars or {}
MSUF.Castbars.Pools = Pools
Pools.live = {}

local type = type
local tonumber = tonumber
local math_floor = math.floor
local math_abs = math.abs
local UnitExists = UnitExists
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local UnitIsUnconscious = UnitIsUnconscious
local PublicGlobals = MSUF.PublicGlobals

-- Kernel (EventBus, Scheduler, Util, Libs) and State/MSUF_Defaults.lua load
-- before every castbar file.
local FILE = "Castbars/MSUF_CastbarPools.lua"
local EventBusRegister = MSUF.Require("MSUF_EventBus_Register", FILE)
local EventBusUnregister = MSUF.Require("MSUF_EventBus_Unregister", FILE)
local ensureDB = MSUF.Optional("MSUF_EnsureDB")
local SnapToPixel = MSUF.Require("MSUF_Snap", FILE)
local GetPhysicalPixelSize = MSUF.Require("MSUF_GetPhysicalPixelSize", FILE)
local ClearFontStringApplyCaches = MSUF.Require("MSUF_ClearFontStringApplyCaches", FILE)
local ScheduleOnce = MSUF.Require("MSUF_ScheduleOnce", FILE)

-- Shared geometry of every pool. Kinds differ only in the fallback y offset
-- (descriptor.fallbackY) and their frame level band (descriptor.frameLevelBase).
-- Vertical pitch (px) between stacked bars when they are detached from, or
-- have no, unit frame to anchor to.
local ROW_PITCH = 34
-- TOPRIGHT-of-UIParent fallback x offset (px) of bar 1 when no unit frame
-- exists; the user offsets are added on top.
local FALLBACK_X = -420
-- Gap (px) between a unit frame's bottom edge and its castbar.
local UNITFRAME_GAP = 3
Pools.ROW_PITCH = ROW_PITCH
Pools.FALLBACK_X = FALLBACK_X
Pools.UNITFRAME_GAP = UNITFRAME_GAP

-- Regions whose castbar font caches are cleared together. Keyed by field name
-- so the per-frame clear allocates nothing.
local FONT_REGIONS = { "castText", "timeText", "castTargetText" }

local function EnsureDB()
    if type(ensureDB) == "function" then
        ensureDB()
    end
end

local function InCombat()
    return PublicGlobals.MSUF_InCombat == true
        or ((InCombatLockdown and InCombatLockdown()) and true or false)
        or ((UnitAffectingCombat and UnitAffectingCombat("player")) and true or false)
end
Pools.InCombat = InCombat

local function SetPointIfChanged(frame, point, relativeTo, relativePoint, offsetX, offsetY, preserveOffsets)
    if not frame then
        return false
    end

    offsetX = tonumber(offsetX) or 0
    offsetY = tonumber(offsetY) or 0
    if not preserveOffsets then
        offsetX = math_floor(offsetX + 0.5)
        offsetY = math_floor(offsetY + 0.5)
    end

    local currentPoint, currentRelativeTo, currentRelativePoint, currentX, currentY = frame:GetPoint(1)
    if currentPoint == point
        and currentRelativeTo == relativeTo
        and currentRelativePoint == relativePoint
        and math_abs((tonumber(currentX) or 0) - offsetX) <= 0.01
        and math_abs((tonumber(currentY) or 0) - offsetY) <= 0.01
    then
        return false
    end

    frame:ClearAllPoints()
    frame:SetPoint(point, relativeTo, relativePoint, offsetX, offsetY)
    return true
end

local function SetWidthIfChanged(frame, width)
    width = tonumber(width)
    if not (frame and width and width > 0) then
        return false
    end

    if frame.GetWidth and math_abs((frame:GetWidth() or 0) - width) <= 0.01 then
        return false
    end

    frame:SetWidth(width)
    return true
end

local function SetHeightIfChanged(frame, height)
    height = tonumber(height)
    if not (frame and height and height > 0) then
        return false
    end

    if frame.GetHeight and math_abs((frame:GetHeight() or 0) - height) <= 0.01 then
        return false
    end

    frame:SetHeight(height)
    return true
end

local function Snap(frame, value)
    return SnapToPixel(frame, tonumber(value) or 0)
end
Pools.Snap = Snap

-- Native frame outlines are already edge-snapped. Express settings and the
-- physical gap on their pixel grid before applying any Menu2 presentation zoom.
function Pools.OutlineOffsets(bounds, bar, x, y, runtimeScale)
    local scale = bounds and bounds.effectiveScale and bounds.effectiveScale / bar:GetEffectiveScale()
    local step = scale and bounds.pixelSize and bounds.pixelSize * scale or GetPhysicalPixelSize(bar, 1)
    -- Menu2 scales the canvas independently. Round in live castbar units first.
    if runtimeScale then step = step / runtimeScale end
    local dx = (x < 0 and -1 or 1) * math_floor(math_abs(x) / step + .5) * step
    local dy = (y < 0 and -1 or 1) * math_floor(math_abs(y) / step + .5) * step
    return dx, dy - UNITFRAME_GAP * step, scale
end

-- Both anchors follow the normal border and embedded power when the unit moves.
function Pools.AnchorOutline(bar, owner, x, y, zoom, runtimeScale)
    local bounds = MSUF.UF.GetNormalOutlineBounds(owner)
    -- A first-time castbar in combat may precede the optional outline carrier.
    -- The secure owner is only an anchor reference. Its geometry is never read here.
    local relative = bounds or owner
    local dx, dy, scale = Pools.OutlineOffsets(bounds, bar, x, y, runtimeScale)
    zoom = zoom or 1
    dx, dy = dx * zoom, dy * zoom
    local changed = SetPointIfChanged(bar, "TOPLEFT", relative, "BOTTOMLEFT", dx, dy, true)
    if changed then bar:SetPoint("TOPRIGHT", relative, "BOTTOMRIGHT", dx, dy) end
    local width = bounds and bounds.frameWidth and (bounds.frameWidth + bounds.rightOffset - bounds.leftOffset) * scale
    local resized = width ~= bar._msufPoolOutlineWidth
    bar._msufPoolOutlineWidth = width
    return changed, resized
end

local function ClearFontAttempt(frame)
    if not frame then return end
    for index = 1, #FONT_REGIONS do
        local fontString = frame[FONT_REGIONS[index]]
        if fontString then
            ClearFontStringApplyCaches(fontString)
            fontString._msufCastbarFontKey = nil
            fontString._msufCastbarFontEpoch = nil
            fontString._msufCastbarFontReady = nil
        end
    end
end

local function UnitUnavailable(unit)
    if not unit or unit == "" then
        return true
    end

    if UnitExists and not UnitExists(unit) then
        return true
    end

    if UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit) then
        return true
    end

    return UnitIsUnconscious and UnitIsUnconscious(unit) or false
end
Pools.UnitUnavailable = UnitUnavailable

--- Pool castbars listen to the same spellcast events as target/focus plus
--- UNIT_FLAGS. UNIT_HEALTH is attached only for active casts by the generic
--- driver (SetCastLifecycleActive); UNIT_FLAGS stays sparse/persistent so
--- delayed death and interrupted feedback states still terminate without a
--- ticker or combat-log hook.
local function SetEventsRegistered(frame, enabled)
    if not frame then
        return
    end

    if enabled then
        if frame._msufPoolEventsRegistered then
            return
        end

        -- MSUF_CastbarDriver.lua owns the list (loaded before this file).
        local castEvents = MSUF.Castbars.UnitCastEvents
        for index = 1, #castEvents do
            frame:RegisterUnitEvent(castEvents[index], frame.unit)
        end
        frame:RegisterUnitEvent("UNIT_FLAGS", frame.unit)
        frame._msufDriverEventsRegistered = true
        frame._msufPoolEventsRegistered = true
        frame._msufCastLifecycleOwned = true
        return
    end

    frame:UnregisterAllEvents()
    frame._msufDriverEventsRegistered = nil
    frame._msufPoolEventsRegistered = nil
    frame._msufPoolHealthEventRegistered = nil
    frame._msufCastLifecycleOwned = nil
end

--- Shows a bar's cast state through the driver (MSUF_CastbarDriver.lua, loaded
--- before this file): identity and engine publication as on the driver's own
--- events. Resolved at use, when every castbar file has loaded.
local function ShowState(frame, state)
    MSUF.Castbars.Driver.ShowState(frame, state)
end

local function BuildCastState(frame)
    local unit = frame and frame.unit
    local getEngine = Engine.GetCastbarEngine
    local engine = getEngine()
    engine:Invalidate(unit)
    return engine:BuildState(unit, frame), true
end

--- Lifecycle teardown is terminal (encounter end, round end, opponent
--- destroyed). It must override the short interrupted-feedback hold, or
--- Runtime:Stop intentionally keeps the bar visible while invalidating that
--- hold's delayed hide callback.
local function StopCastbar(frame)
    if not frame then
        return
    end

    -- A completed stop token is reusable only while the bar stays hidden and
    -- inactive. New casts and interrupt holds still require complete cleanup.
    if frame._msufPoolStopToken ~= nil and frame._msufPoolStopToken == frame._msufHideToken
        and frame.MSUF_castActive == false and not frame.interrupted and not frame:IsShown() then return end
    frame.interrupted = nil

    Runtime.CB_ResetStateOnStop(frame, "STOPPED")
    frame._msufPoolStopToken = frame._msufHideToken
end
Pools.Stop = StopCastbar

--- The kind's frame hook for the persistent UNIT_FLAGS: a bar whose unit died
--- or vanished stops. The generic driver owns active-only UNIT_HEALTH; keep its
--- hot path out of this branch chain.
local function OnPoolFrameEvent(frame, event)
    if event == "UNIT_HEALTH" then return end

    if event == "UNIT_FLAGS"
        and frame:IsShown()
        and UnitUnavailable(frame.unit)
    then
        StopCastbar(frame)
    end
end

local kinds = Pools.kinds or {}
Pools.kinds = kinds
--- Every defined kind, in definition order (boss, then arena).
local order = Pools.order or {}
Pools.order = order

--- Cold walk over every slot of every pool, boss then arena: visitBar gets
--- each live bar and visitPreview each preview slot of a pool with previews.
function Pools.ForEachFrame(visitBar, visitPreview)
    for poolIndex = 1, #order do
        local pool = order[poolIndex]
        local preview = pool.preview
        for index = 1, pool.maxFrames do
            visitBar(pool.Bar(index))
            if preview then visitPreview(preview:Frame(index)) end
        end
    end
end

local function DefineOutlineAnchor(desc, UpdateAnchorBase)
    local KIND = desc.kind
    local UNIT_PREFIX = desc.unitPrefix
    local DB_OFFSET_X, DB_OFFSET_Y = desc.db.offsetX, desc.db.offsetY
    local DB_HEIGHT = desc.db.height
    local ReadGeometry = Config.Geometry
    return function(frame)
        if not frame then return false end
        local active = frame._msufPoolFollowsOutline
        local unit = frame.unit or (UNIT_PREFIX .. (frame._msufPoolIndex or 1))
        local owned = MSUF.UF.frames[unit]
        if not (owned or active) then
            frame.UpdateLifecycleAnchor = frame.UpdateAnchor
            return UpdateAnchorBase(frame)
        end
        local general = ReadGeometry().general or {}
        local follows = Anchors.PoolUsesOutline(general, unit, owned) and owned or nil
        if not (follows or active) then
            frame.UpdateLifecycleAnchor = desc.independentAnchor
            return UpdateAnchorBase(frame)
        end
        frame.UpdateLifecycleAnchor = frame.UpdateAnchor
        local x, y = tonumber(general[DB_OFFSET_X]) or 0, tonumber(general[DB_OFFSET_Y]) or 0
        local revision = tonumber(Config.styleRevision) or 1
        local height = tonumber(general[DB_HEIGHT]) or 0
        if height <= 0 then height = tonumber(general.castbarGlobalHeight) or 12 end
        if InCombat() then
            local dirty = follows ~= active or x ~= frame._msufPoolOutlineX or y ~= frame._msufPoolOutlineY
                or frame._msufPoolOutlineHeight ~= height or frame._msufPoolAnchorValidationRev ~= revision
            if dirty and not frame._msufPoolOutlineDeferred then
                frame._msufPoolOutlineDeferred = true
                MSUF.ApplyService.RequestCastbarUnit(KIND, "MSUF_CASTBAR_ANCHOR", "layout")
                if follows and not frame._msufPoolAnchorValidationRev and not frame:IsProtected() then
                    -- The generic driver gives a new pool bar a screen-centre
                    -- placeholder. Establish its first safe owner-relative points
                    -- once, without modifying or measuring any protected unit frame.
                    Pools.AnchorOutline(frame, follows, x, y)
                    SetHeightIfChanged(frame, Snap(frame, height))
                    frame._msufPoolAnchorValidationRev = revision
                    return true, true
                end
            end
            return false, false
        end
        frame._msufPoolFollowsOutline, frame._msufPoolOutlineDeferred = follows, nil
        if not follows then
            frame._msufPoolOutlineWidth = nil
            frame.UpdateLifecycleAnchor = desc.independentAnchor
            -- GetWidth may still report the old two-point span in this layout
            -- pass. Store the explicit width for the soon-to-be single anchor.
            local width, _, exact = Anchors.GetCastbarDesiredSize(unit, general, frame, 240, 12)
            if width > 0 then frame:SetWidth(exact and width or Snap(frame, width)) end
            UpdateAnchorBase(frame)
            return true, true
        end
        local heightChanged = SetHeightIfChanged(frame, Snap(frame, height))
        local moved, resized = Pools.AnchorOutline(frame, owned, x, y)
        frame._msufPoolOutlineX, frame._msufPoolOutlineY, frame._msufPoolOutlineHeight = x, y, height
        frame._msufPoolAnchorValidationRev = revision
        return moved or resized or heightChanged, resized or heightChanged
    end
end

--- Pools.Define stage 1: the anchor/size pass of one bar.
local function DefinePoolAnchorBase(desc)
    local ReadGeometry = Config.Geometry
    local KIND = desc.kind
    local UNIT_PREFIX = desc.unitPrefix
    local FALLBACK_Y = desc.fallbackY
    local DB_OFFSET_X = desc.db.offsetX
    local DB_OFFSET_Y = desc.db.offsetY
    local DB_DETACHED = desc.db.detached
    local DB_WIDTH = desc.db.width
    local DB_HEIGHT = desc.db.height
    local LAYOUT_DELTA = desc.layoutDelta

    --- Anchor/size pass for one bar. Called from settings, login, lifecycle
    --- events and preview sync, so it only mutates when values changed.
    local function UpdateAnchorBase(frame)
        if not frame then
            return false
        end

        -- Geometry owners (public position calls and drag) read live profile tables.
        -- Cast/style readers keep their revision snapshot; this pass never invalidates it.
        local source = ReadGeometry()
        local general = source.general or {}
        local index = frame._msufPoolIndex or 1
        local unit = frame.unit or (UNIT_PREFIX .. index)

        local desiredWidth, desiredHeight, preserveWidth = Anchors.GetCastbarDesiredSize(unit, general, frame, 240, 12)

        if desiredWidth and not preserveWidth then
            desiredWidth = Snap(frame, desiredWidth)
        end
        if desiredHeight then
            desiredHeight = Snap(frame, desiredHeight)
        end

        local heightChanged = SetHeightIfChanged(frame, desiredHeight or frame:GetHeight() or 18)
        local changed, sizeChanged = heightChanged, heightChanged

        local offsetX = Snap(frame, tonumber(general[DB_OFFSET_X]) or 0)
        local offsetY = Snap(frame, tonumber(general[DB_OFFSET_Y]) or 0)

        if general[DB_DETACHED] == true then
            local layoutX = 0
            local layoutY = -((index - 1) * ROW_PITCH)

            local layoutDelta = desc.GetLayoutDelta()
            if type(layoutDelta) == "function" then
                local unitDB = source[KIND] or {}
                layoutX, layoutY = layoutDelta(index, unitDB)
                layoutX = tonumber(layoutX) or 0
                layoutY = tonumber(layoutY) or layoutY
            end

            changed = SetPointIfChanged(frame, "CENTER", UIParent, "CENTER", offsetX + layoutX,
                offsetY + (tonumber(layoutY) or 0)) or changed
            local widthChanged = SetWidthIfChanged(frame, desiredWidth or frame:GetWidth() or 240)
            changed = widthChanged or changed
            sizeChanged = widthChanged or sizeChanged
        else
            local unitFrame = _G["MSUF_" .. unit]
            if unitFrame and unitFrame.GetWidth then
                local source = Anchors.GetCastbarUnitframeWidthSource(unit) or unitFrame
                local autoX = Anchors.GetCastbarAutoAnchorOffsetX(general, unit, frame)
                local bottomInset = Anchors.GetCastbarUnitframeBottomInset(unit, frame)
                local gap = GetPhysicalPixelSize(frame, UNITFRAME_GAP)
                changed = SetPointIfChanged(frame, "TOPLEFT", source, "BOTTOMLEFT",
                    offsetX + autoX, offsetY - bottomInset - gap, true) or changed

                local width = desiredWidth
                if not width and source and source.GetWidth then
                    width = source:GetWidth()
                    if width and width > 0 and source ~= frame then
                        local sourceScale = (source.GetEffectiveScale and source:GetEffectiveScale()) or 1
                        local frameScale = (frame.GetEffectiveScale and frame:GetEffectiveScale()) or 1
                        if frameScale <= 0 then frameScale = 1 end
                        width = width * sourceScale / frameScale
                    end
                end
                local widthChanged = SetWidthIfChanged(frame, width or unitFrame:GetWidth() or 240)
                changed = widthChanged or changed
                sizeChanged = widthChanged or sizeChanged
            else
                changed = SetPointIfChanged(
                    frame,
                    "TOPRIGHT",
                    UIParent,
                    "TOPRIGHT",
                    FALLBACK_X + offsetX,
                    (FALLBACK_Y + offsetY) - ((index - 1) * ROW_PITCH)
                ) or changed
                local widthChanged = SetWidthIfChanged(frame, desiredWidth or frame:GetWidth() or 240)
                changed = widthChanged or changed
                sizeChanged = widthChanged or sizeChanged
            end
        end

        -- Position/profile/unitframe refresh owners all converge here. Once
        -- this pass validated the live provider and size for the current
        -- visual revision, the next spellcast does not need to repeat the same
        -- native geometry reads merely because the bar became active.
        frame._msufPoolAnchorValidationRev = tonumber(Config.styleRevision) or 1
        return changed, sizeChanged
    end
    if not MSUF.Client.IsRetail then return UpdateAnchorBase end
    return DefineOutlineAnchor(desc, UpdateAnchorBase), UpdateAnchorBase
end

--- Pools.Define stage 2: the internal layout, the anchor pass and the
--- pre-cast validation of one bar.
local function DefinePoolLayout(desc, UpdateAnchorBase, independentAnchorBase)
    local KIND = desc.kind

    --- Applies only internal region layout. Positioning relative to the unit
    --- frames or UIParent is handled by UpdateAnchor.
    local function ApplyLayout(frame)
        if not (frame and frame.statusBar) then
            return
        end

        local general = (Config.Read().general) or {}
        local refreshFrame = Visuals.RefreshCastbarFrame
        refreshFrame(frame, KIND, general)
        Core.ApplyCastbarSparkVisual(frame, general)
    end

    -- Select the lifecycle entry point during layout. Independent widths keep
    -- validating their original provider at the same cost on encounter events.
    local function WithInternalLayout(anchorBase)
        return function(frame, forceLayout)
            local changed, sizeChanged = anchorBase(frame)
            if sizeChanged or forceLayout then ApplyLayout(frame) end
            return changed
        end
    end
    desc.independentAnchor = independentAnchorBase and WithInternalLayout(independentAnchorBase)
    local UpdateAnchor = WithInternalLayout(UpdateAnchorBase)

    --- The generic driver can receive the first spellcast event long after the
    --- lifecycle pass. Validate the pool geometry and detail-font generation
    --- right before that cast becomes visible. The common case stays
    --- comparison-only; a full layout runs only for stale state.
    local function PrepareForCast(frame)
        if not frame then return false end
        local fontEpoch = tonumber(MSUF_FontApplyEpoch) or 0
        local visualRevision = tonumber(Config.styleRevision) or 1
        local sizeChanged = false
        if frame._msufPoolAnchorValidationRev ~= visualRevision then
            local _
            _, sizeChanged = UpdateAnchorBase(frame)
        end
        local layoutStale = frame._msufCastbarDetailLayoutUnit ~= KIND
            or frame._msufCastbarDetailLayoutFontEpoch ~= fontEpoch
            or frame._msufCastbarDetailLayoutVisualRev ~= visualRevision
        local retryFont = frame._msufCastbarDetailFontsReady == false
            and frame._msufPoolFontRetryEpoch ~= fontEpoch
        if retryFont then
            frame._msufPoolFontRetryEpoch = fontEpoch
            ClearFontAttempt(frame)
        end
        if sizeChanged or layoutStale or retryFont then
            ApplyLayout(frame)
            return true
        end
        return false
    end
    return ApplyLayout, UpdateAnchor, PrepareForCast
end

--- Pools.Define stage 3: the enable rule, the pool's bars (built on demand)
--- and the refresh of one bar from its unit.
local function DefinePoolBars(desc, pool, ApplyLayout, UpdateAnchor, UpdateAnchorBase, PrepareForCast)
    local KIND = desc.kind
    local UNIT_PREFIX = desc.unitPrefix
    local MAX_FRAMES = desc.maxFrames
    local HAS_UNITS = desc.hasUnits ~= false
    local FRAME_PREFIX = desc.framePrefix
    local POOL_GLOBAL = desc.poolGlobal
    local KIND_FLAG = desc.kindFlag
    local INDEX_FIELD = desc.indexField
    local FRAME_LEVEL_BASE = desc.frameLevelBase
    local ENABLE_KEY = desc.enableKey
    local PUBLISH_POOL = desc.publishPool

    local function Enabled()
        if not HAS_UNITS then return false end
        return Config.Read(KIND).backend == "MSUF"
    end

    pool.Enabled = Enabled

    local function RefreshFromUnit(frame, refreshLayout)
        if not frame then return false end
        if UnitUnavailable(frame.unit) then
            StopCastbar(frame)
            return false
        end

        -- A lifecycle refresh owns the current unit token. Release any stale
        -- interrupt hold before Cast() rebuilds (or clears) that unit state.
        if frame.interrupted then StopCastbar(frame) end
        -- The token may name another unit now: the interrupt state of the cast before does not pass to its cast.
        frame.isNotInterruptible = false
        frame.MSUF_kickInterruptibleConfirmed = nil

        -- Probe the shared same-frame cast-state cache before touching
        -- geometry. Units can exist while no cast is active; in that dominant
        -- case, terminal cleanup is enough and avoids a complete
        -- anchor/layout/driver pass for an invisible bar.
        local state, stateKnown = BuildCastState(frame)
        if stateKnown and not (state and state.active == true) then
            StopCastbar(frame)
            return false
        end

        -- Lifecycle events need current geometry for a real active cast, but a
        -- full visual refresh is only necessary when that geometry changed.
        -- Visual settings already own their explicit force-layout path.
        if refreshLayout then frame:UpdateLifecycleAnchor(false) end
        ShowState(frame, state)
        return true
    end

    --- Create or reuse one bar. The generic driver handles the cast behaviour;
    --- this only adds the pool's frame identity and lifecycle reactions.
    local function EnsureCastbar(index, enabled)
        local unit = UNIT_PREFIX .. index
        local name = FRAME_PREFIX .. index

        local frame = Frames.Get(desc.kind, index)
        if not frame then
            local createCastbar = Driver.CreateCastBar
            frame = createCastbar(name, unit)
        end

        if not frame then
            return nil
        end

        Frames.Register(desc.kind, index, frame)
        frame.unit = unit
        frame._msufBarKey = unit
        frame[KIND_FLAG] = true
        frame._msufPoolIndex = index
        if INDEX_FIELD then frame[INDEX_FIELD] = index end
        frame:SetFrameStrata("HIGH")
        frame:SetFrameLevel(FRAME_LEVEL_BASE + index)
        frame.ApplyLayout = ApplyLayout
        frame.PrepareForCast = PrepareForCast
        frame.UpdateAnchor = UpdateAnchor
        frame.UpdateLifecycleAnchor = UpdateAnchor
        frame.UpdateAnchorBase = UpdateAnchorBase

        if not frame._msufPoolHooked then
            frame._msufPoolHooked = true
            frame:HookScript("OnEvent", OnPoolFrameEvent)
        end

        SetEventsRegistered(frame, enabled == true)
        frame:UpdateAnchor(true)
        frame:Hide()

        return frame
    end

    local function EnsureCastbars()
        local existing = Pools.live[desc.kind]
        if existing then
            return existing, false
        end

        if not Enabled() then
            return nil, false
        end

        local castbars = {}
        PUBLISH_POOL(castbars)

        for index = 1, MAX_FRAMES do
            local frame = EnsureCastbar(index, true)
            castbars[index] = frame

            if frame and UnitExists(frame.unit) then
                ShowState(frame)
            end
        end

        return castbars, true
    end
    pool.Ensure = EnsureCastbars

    function pool.Castbars()
        return Pools.live[desc.kind]
    end

    --- The live bar of one slot, nil until the pool is built. The pool table
    --- and the named frame are the same bar; the name covers callers that run
    --- while EnsureCastbars is still filling the table.
    function pool.Bar(index)
        local castbars = Pools.live[desc.kind]
        return (castbars and castbars[index]) or Frames.Get(desc.kind, index)
    end
    return Enabled, RefreshFromUnit, EnsureCastbars
end

--- Pools.Define stage 4: the queued pool pass and the anchor prewarm.
local function DefinePoolPasses(desc, Enabled, RefreshFromUnit)
    local POOL_GLOBAL = desc.poolGlobal
    local SCHEDULE_PASS = desc.scheduleKeys.pass
    local SCHEDULE_PREWARM = desc.scheduleKeys.prewarm

    -- Lifecycle: one next-frame pass per same-frame burst, a generation that
    -- a terminal event bumps so a queued pass can never resurrect a cast, and
    -- (where the descriptor asks for it) a one-bar-per-frame anchor prewarm.

    local poolKind = desc.kind
    local passQueued = false
    local passGeneration = 0
    local passPendingGeneration
    local prewarmQueued = false
    local prewarmGeneration = 0
    local prewarmPendingGeneration
    local prewarmIndex

    local FlushPrewarm

    local function SchedulePrewarmStep()
        if prewarmQueued then return end
        prewarmQueued = true
        ScheduleOnce(SCHEDULE_PREWARM, FlushPrewarm)
    end

    FlushPrewarm = function()
        prewarmQueued = false
        local generation = prewarmPendingGeneration
        if generation == nil or generation ~= prewarmGeneration then
            prewarmPendingGeneration = nil
            prewarmIndex = nil
            return
        end

        local castbars = Pools.live[desc.kind]
        local index = prewarmIndex or 1
        local frame = castbars and castbars[index]
        if frame and not UnitUnavailable(frame.unit) and frame.UpdateAnchor then
            -- At most one provider/size/layout validation per rendered frame.
            -- A later real cast still calls PrepareForCast, so provider changes
            -- or a cast racing this queue cannot expose stale geometry.
            frame:UpdateLifecycleAnchor(false)
        end

        index = index + 1
        if castbars and index <= #castbars then
            prewarmIndex = index
            SchedulePrewarmStep()
            return
        end
        prewarmPendingGeneration = nil
        prewarmIndex = nil
    end

    local function QueuePrewarm()
        prewarmGeneration = prewarmGeneration + 1
        prewarmPendingGeneration = prewarmGeneration
        prewarmIndex = 1
        SchedulePrewarmStep()
    end

    local function FlushPass()
        passQueued = false
        if passPendingGeneration ~= passGeneration then return end
        if not Enabled() then
            passPendingGeneration = nil
            return
        end

        -- Only HandleLifecycle queues a pass, after confirming this pool exists.
        local castbars = Pools.live[poolKind]
        for index = 1, #castbars do
            RefreshFromUnit(castbars[index], true)
        end
        if not passQueued then passPendingGeneration = nil end
    end

    local function QueuePass()
        passPendingGeneration = passGeneration
        if passQueued then return end
        passQueued = true
        ScheduleOnce(SCHEDULE_PASS, FlushPass)
    end

    local function CancelLifecycle()
        passGeneration = passGeneration + 1
        passPendingGeneration = nil
        prewarmGeneration = prewarmGeneration + 1
        prewarmPendingGeneration = nil
        prewarmIndex = nil
    end
    return QueuePass, QueuePrewarm, CancelLifecycle
end

--- Pools.Define stage 5: the lifecycle events (shared bus, else a private
--- driver frame).
local function DefinePoolLifecycle(desc, pool, EnsureCastbars, RefreshFromUnit, QueuePass, QueuePrewarm, CancelLifecycle)
    local UNIT_PREFIX = desc.unitPrefix
    local MAX_FRAMES = desc.maxFrames
    local POOL_GLOBAL = desc.poolGlobal
    local SCHEDULE_PREWARM = desc.scheduleKeys.prewarm

    -- event -> lifecycle row, for the events this client supports.
    local rows = {}
    local supportedRows = {}
    for index = 1, #desc.lifecycle do
        local row = desc.lifecycle[index]
        if row.supported ~= false then
            rows[row.event] = row
            supportedRows[#supportedRows + 1] = row
        end
    end

    -- Unit tokens the pool owns: the filter for UNIT_* lifecycle events. The
    -- shared bus refuses a UNIT_* subscription without a unit list, and
    -- RegisterUnitEvent is variadic on 12.x (SimpleFrameAPIDocumentation
    -- marks `units` StrideIndex = 1), so every token really is registered.
    local lifecycleUnits = {}
    for index = 1, MAX_FRAMES do
        lifecycleUnits[index] = UNIT_PREFIX .. index
    end

    local issecret = issecretvalue
    local UNIT_PATTERN = "^" .. UNIT_PREFIX .. "(%d+)$"

    local function HandleLifecycle(event, eventUnit)
        local castbars = Pools.live[desc.kind]
        local created
        if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
            castbars, created = EnsureCastbars()
            if not castbars or created == true then return end
        elseif not castbars then
            return
        end

        local row = rows[event]
        if not row then return end
        local action = row.action

        if action == "terminal" and (not row.terminalWhen or row.terminalWhen()) then
            -- A queued pass must never resurrect a cast after the terminal
            -- event. The stable callback stays harmless in the scheduler and
            -- rejects this older generation when it runs.
            CancelLifecycle()
            for index = 1, #castbars do
                Driver.DropPendingChecks(castbars[index])
                StopCastbar(castbars[index])
            end
            return
        end

        if action == "unit" then
            -- A per-unit payload refreshes only the owning bar, at once. A
            -- secret token must never reach string.match.
            if type(eventUnit) == "string" and not (issecret and issecret(eventUnit) == true) then
                local index = tonumber(eventUnit:match(UNIT_PATTERN))
                local frame = index and castbars[index]
                if frame and frame.unit == eventUnit then
                    RefreshFromUnit(frame, false)
                    return
                end
            end
            if row.unitFallback ~= "pass" then return end
        end

        -- These notifications commonly arrive as one same-frame burst. Collapse
        -- the burst into one next-frame pool pass, so every bar refreshes once
        -- instead of once per overlapping notification.
        QueuePass()
        if row.prewarm and SCHEDULE_PREWARM then
            QueuePrewarm()
        end
    end
    pool.HandleLifecycle = HandleLifecycle

    local lifecycleFrame

    local function UnregisterLifecycleBus()
        for index = 1, #supportedRows do
            local row = supportedRows[index]
            EventBusUnregister(row.event, row.key)
        end
    end

    --- Private driver frame for the whole pool. It is the recovery path when the
    --- shared bus refuses a subscription: a half-wired pool would silently miss
    --- lifecycle updates instead of failing where it can be seen.
    local function RegisterLifecycleFrame()
        lifecycleFrame = lifecycleFrame or CreateFrame("Frame")
        lifecycleFrame:SetScript("OnEvent", function(_, event, ...)
            HandleLifecycle(event, ...)
        end)
        for index = 1, #supportedRows do
            lifecycleFrame:RegisterEvent(supportedRows[index].event)
        end
    end

    local function SyncLifecycle(enabled)
        enabled = enabled == true
        UnregisterLifecycleBus()
        if lifecycleFrame then lifecycleFrame:UnregisterAllEvents() end
        if not enabled then
            CancelLifecycle()
            return false
        end
        -- The bus answers false when it declines a subscription. Every call
        -- runs before the verdict is read, so one refusal cannot skip the
        -- others.
        local wired = true
        for index = 1, #supportedRows do
            local row = supportedRows[index]
            wired = EventBusRegister(row.event, row.key, HandleLifecycle, row.units and lifecycleUnits or nil,
                row.once or nil) ~= false and wired
        end
        if wired then return true end
        UnregisterLifecycleBus()
        RegisterLifecycleFrame()
        return true
    end
    return SyncLifecycle
end

--- Pools.Define stage 6: the menu and profile entry points.
local function DefinePoolSettings(desc, Enabled, EnsureCastbars, SyncLifecycle)
    local KIND = desc.kind
    local HAS_UNITS = desc.hasUnits ~= false
    local POOL_GLOBAL = desc.poolGlobal
    local ENABLE_KEY = desc.enableKey
    local PREVIEW_UPDATE = desc.previewUpdate

    -- Menu/profile entry points

    local function RefreshPreviewIfAllowed()
        local updatePreview = desc.GetPreviewUpdate()
        if not InCombat() and type(updatePreview) == "function" then
            updatePreview()
        end
    end

    local function ApplyPositionSetting(forceLayout, skipPreviewRefresh, geometryOnly)
        if not geometryOnly then Config.Invalidate() end
        local castbars = Pools.live[desc.kind] or EnsureCastbars()
        if not castbars then
            return
        end

        for index = 1, #castbars do
            local frame = castbars[index]
            if frame then
                if geometryOnly and frame.UpdateAnchorBase then
                    frame:UpdateAnchorBase()
                else
                    frame:UpdateAnchor(forceLayout ~= false)
                end
            end
        end

        if not skipPreviewRefresh then RefreshPreviewIfAllowed() end
    end

    --- Keep backend flags, event subscriptions, live frame state, visuals and
    --- previews synchronized from this one path.
    local function SetEnabled(enabled)
        EnsureDB()

        enabled = enabled and true or false

        local general = Config.Source().general
        -- Keep the player's saved backend when Unit Frames are stopped for the session.
        if general and not MSUF.Lifecycle.SystemOff("unitframes") then
            local setBackend = Backend.SetCastbarBackend
            setBackend(KIND, enabled and "MSUF" or "HIDE", general)
        end

        Config.Read()
        local castbars = enabled and (Pools.live[desc.kind] or EnsureCastbars()) or Pools.live[desc.kind]
        if not castbars then
            return
        end

        for index = 1, #castbars do
            local frame = castbars[index]
            if frame then
                SetEventsRegistered(frame, enabled)

                if enabled then
                    if frame.UpdateAnchorBase then frame:UpdateAnchorBase() else frame:UpdateAnchor(true) end
                    if not frame.interrupted and UnitExists(frame.unit) then
                        ShowState(frame)
                    end
                else
                    Driver.DropPendingChecks(frame)
                    StopCastbar(frame)
                end
            end
        end

        Core.ApplyCastbarVisualsForUnit(KIND, nil, nil, true)
    end

    --- Every castbar settings refresh lands here. On a client without the
    --- kind's units the pool is never built, and the profile keeps its castbar
    --- backend instead of being rewritten to HIDE, so a profile taken to a
    --- client with those units still shows the castbars.
    local function ApplyEnabled()
        local source = Config.Source()
        local general = source and source.general
        local previous = Config.DB.general
        local backendKey = Backend.BackendKey(KIND)
        if general and previous and general[ENABLE_KEY] ~= previous[ENABLE_KEY]
            and general[backendKey] == previous[backendKey] then
            Backend.Set(KIND, general[ENABLE_KEY] ~= false and "MSUF" or "HIDE", general)
        end
        Config.Read()
        if not HAS_UNITS then
            SyncLifecycle(false)
            return
        end
        local enabled = Enabled()
        SetEnabled(enabled)
        SyncLifecycle(enabled)
    end
    return ApplyPositionSetting, SetEnabled, ApplyEnabled
end

--- Builds one pool from its descriptor. Called once per kind at load.
function Pools.Define(desc)
    local KIND = desc.kind
    local UNIT_PREFIX = desc.unitPrefix
    local MAX_FRAMES = desc.maxFrames
    local HAS_UNITS = desc.hasUnits ~= false

    local pool = {
        descriptor = desc,
        kind = KIND,
        maxFrames = MAX_FRAMES,
        unitPrefix = UNIT_PREFIX,
        -- One slot's unit token (boss1 .. bossN), for callers that map a bar
        -- or a preview back to its unit frame.
        slotUnitPattern = "^" .. UNIT_PREFIX .. "%d+$",
    }
    kinds[KIND] = pool
    order[#order + 1] = pool

    local UpdateAnchorBase, independentAnchorBase = DefinePoolAnchorBase(desc)
    local ApplyLayout, UpdateAnchor, PrepareForCast = DefinePoolLayout(desc, UpdateAnchorBase, independentAnchorBase)
    local Enabled, RefreshFromUnit, EnsureCastbars =
        DefinePoolBars(desc, pool, ApplyLayout, UpdateAnchor, UpdateAnchorBase, PrepareForCast)
    local QueuePass, QueuePrewarm, CancelLifecycle = DefinePoolPasses(desc, Enabled, RefreshFromUnit)
    local SyncLifecycle = DefinePoolLifecycle(desc, pool, EnsureCastbars, RefreshFromUnit,
        QueuePass, QueuePrewarm, CancelLifecycle)
    local ApplyPositionSetting, SetEnabled, ApplyEnabled = DefinePoolSettings(desc, Enabled, EnsureCastbars, SyncLifecycle)

    pool.ApplyPositionSetting = ApplyPositionSetting
    pool.ApplyEnabled = ApplyEnabled
    pool.SetEnabled = SetEnabled
    pool.SyncLifecycle = SyncLifecycle
    pool.RefreshFromUnit = RefreshFromUnit
    pool.Stop = StopCastbar

    -- The lifecycle listens wherever the client has the kind's units: its
    -- PLAYER_LOGIN row builds the pool only when the saved profile enables it
    -- (EnsureCastbars asks Enabled() then). Not Enabled() here: the client
    -- loads the SavedVariables after every file ran, so this read built a
    -- throwaway profile, and only its default (enabled) let the login row
    -- register at all.
    SyncLifecycle(HAS_UNITS)
    return pool
end
