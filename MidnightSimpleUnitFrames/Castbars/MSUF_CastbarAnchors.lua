-- Pure geometry and width-source hooks, with bounded retries for late providers outside combat.
-- Manual/unitframe/cooldown width precedence and provider lifecycle: Castbars/README.md.

local _G = _G
local _, MSUF = ...
local Castbars = MSUF.Require("MSUF", "Castbars/MSUF_CastbarAnchors.lua").Castbars
local Config = Castbars.Config
local Anchors = Castbars.Anchors
local Backend = Castbars.Backend
local Bridge = Castbars.Bridge
local Core = Castbars.Core
local Frames = Castbars.Frames
local Manager = Castbars.Manager
local Previews = Castbars.Previews
local PublicAPI = Castbars.PublicAPI
local Style = Castbars.Style
local Visuals = Castbars.Visuals
local Publish = PublicAPI.Publish

--- Every provider this file calls is addon code: State defaults, Kernel Util,
--- the unit-frame factory, the cooldown integrations and the Edit Mode
--- castbar popup load before it and resolve once here;
--- Castbars/MSUF_CastbarStyle.lua and _Visuals.lua (and the Classic visual
--- compat, which replaces the outline inset and spark exports) are resolved
--- when they are used. A missing one fails loudly instead of silently
--- skipping a layout step.
local FILE = "Castbars/MSUF_CastbarAnchors.lua"
local Require = MSUF.Require
local EnsureDB = Require("MSUF_EnsureDB", FILE)
local InCombat = Require("MSUF_IsPlayerInCombat", FILE)
local GetPhysicalPixelSize = Require("MSUF_GetPhysicalPixelSize", FILE)
local SetTextIfChanged = Require("MSUF_SetTextIfChanged", FILE)
local EnsureCooldownWidthObservers = Require("MSUF_EnsureCooldownWidthObservers", FILE)
local SyncCastbarPositionPopup = Require("MSUF_SyncCastbarPositionPopup", FILE)
local SetPointIfChanged = Require("MSUF_SetPointIfChanged", FILE)
local SetWidthIfChanged = Require("MSUF_SetWidthIfChanged", FILE)
local SetHeightIfChanged = Require("MSUF_SetHeightIfChanged", FILE)
local SnapToPixel = Require("MSUF_Snap", FILE)
local GetEffectiveCooldownFrame = Require("MSUF_GetEffectiveCooldownFrame", FILE)
local GetUsableCooldownAnchorSize = Require("MSUF_GetUsableCooldownAnchorSize", FILE)
local GetCooldownAnchorScaledWidth = Require("MSUF_GetCooldownAnchorScaledWidth", FILE)
local floor = math.floor
local ceil = math.ceil
local type = type
local tonumber = tonumber
local tostring = tostring

-- Cached Core unitframe table (refreshed lazily; may be nil early at login).
local unitFramesCache

-- Per-unit castbar DB keys + default anchor offsets (dx/dy used when the saved
-- offset is missing).
local UNIT_CASTBAR = MSUF.Castbars.UNIT_CASTBAR

-- Valid width-source kinds.
local WIDTH_SOURCE_KINDS = { unitframe = true, essential = true, utility = true }
local COOLDOWN_VIEWER_KINDS = {
    EssentialCooldownViewer = "essential",
    UtilityCooldownViewer = "utility",
}

-- Units that participate in width-source sync.
local CASTBAR_UNITS = { "player", "target", "focus", "boss", "arena" }

-- Backoff delays (seconds) for retrying width-source hook installation at login.
local WIDTH_SOURCE_RETRY_DELAYS = { 0.05, 0.15, 0.35, 0.75, 1.5, 3.0, 5.0, 7.0 }

-- Frames already hooked for width-source change notifications (weak keys).
local hookedWidthSourceFrames = setmetatable({}, { __mode = "k" })

-- Current frame -> castbar-unit ownership. A per-unit generation invalidates
-- retired dependencies without walking frames whose WoW hooks cannot be removed.
local widthSourceFrameDependents = setmetatable({}, { __mode = "k" })
local widthSourceDependencyGeneration = { player = 0, target = 0, focus = 0, boss = 0, arena = 0 }

-- Per-unit reusable numeric source snapshots. Avoid building transient strings
-- on every source Show/Hide/Size event.
local widthSourceSignatures = {}
local dirtyWidthSourceUnits = {}
local widthSourceDirtySerial = {}

-- Sync state machine flags.
local widthSourceQueued = false             -- a next-frame flush is queued
local widthSourcePendingAfterCombat = false -- work was deferred due to combat
local widthSourceRetryActive = false        -- the hook-install retry loop is running
local widthSourceRetryIndex = 0             -- index into WIDTH_SOURCE_RETRY_DELAYS
local widthSourceRetryGeneration = 0
local widthSourceLifecycleActive = false
local widthSourceBoot
local SyncWidthSourceLifecycle

-- Forward declaration (assigned far below; referenced by the sync machinery).
local ApplyCastbarEffectiveSizeUnit

-- Small helpers

-- Round half away from zero.
local Round = MSUF.Geometry.RoundOffset

local function GeneralDB()
    EnsureDB()
    return (Config.Read().general) or {}
end

local function CastbarFrameInset(frame, g)
    return tonumber(Style.GetCastbarOutlineInset(frame, g)) or 0
end

local function GetUnitFrames()
    local uf = MSUF and MSUF.UF
    unitFramesCache = (uf and uf.frames) or unitFramesCache
    return unitFramesCache
end

-- "boss", "boss1".."boss5" -> "boss"; "arena", "arena1".."arena3" -> "arena";
-- everything else unchanged.
local function NormalizeUnit(unit)
    unit = tostring(unit or "")
    if unit:match("^boss%d*$") then return "boss" end
    if unit:match("^arena%d*$") then return "arena" end
    return unit
end

local function NormalizeWidthSourceKind(kind)
    return WIDTH_SOURCE_KINDS[kind] and kind or nil
end

local function IsCooldownWidthSourceKind(kind)
    return kind == "essential" or kind == "utility"
end

-- Whether the MSUF castbar should be used for this unit (vs disabled/Blizzard).
local function ShouldUseMSUFCastbar(unit, g)
    local fn = Backend.ShouldUseMSUFCastbar
    if type(fn) == "function" then
        return fn(unit, g) == true
    end
    local def = UNIT_CASTBAR[NormalizeUnit(unit)]
    return not (def and g and g[def.enable] == false)
end

-- Dirty-only geometry writers (the shared MSUF_SetPointIfChanged rounds internally).
local SetPoint = SetPointIfChanged
local SetWidth = SetWidthIfChanged
local SetHeight = SetHeightIfChanged

-- Frame lookups

-- The MSUF unitframe object for a unit (handles boss1..boss5 indexing).
local function GetCoreUnitframe(unit)
    local uf = MSUF and MSUF.UF
    if uf and type(uf.GetFrame) == "function" then
        local frame = uf.GetFrame(unit)
        if frame then return frame end
    end
    local frames = GetUnitFrames()
    return (frames and frames[unit]) or _G["MSUF_" .. tostring(unit or "")]
end

local function GetUnitframe(unit)
    unit = tostring(unit or "")
    local normalized = NormalizeUnit(unit)
    if normalized == "boss" then
    local index = tonumber(unit:match("^boss(%d+)$")) or 1
        return GetCoreUnitframe("boss" .. index) or GetCoreUnitframe("boss1")
    end
    if normalized == "arena" then
        local index = tonumber(unit:match("^arena(%d+)$")) or 1
        return GetCoreUnitframe("arena" .. index) or GetCoreUnitframe("arena1")
    end
    return GetCoreUnitframe(unit)
end

-- The visible health geometry of a unitframe. Legacy rectangular frames may
-- expose a dedicated outline host; current 6.0 frames expose their normal
-- outside border separately and account for it below.
local function GetUnitframeWidthSourceFromFrame(frame)
    if not frame then return nil end
    local outline = frame._msufBarOutline
    local outlineFrame = outline and outline.frame
    if outlineFrame and outlineFrame.GetWidth
        and (not outlineFrame.IsShown or outlineFrame:IsShown())
        and (outlineFrame:GetWidth() or 0) > 0 then
        return outlineFrame
    end
    local hp = frame.hpBar or frame.healthBar or frame.health
    if hp and hp.GetWidth and (hp:GetWidth() or 0) > 0 then
        return hp
    end
    return frame
end

-- Here and below, a preview passes its own frame as owner. Without one, the unit's live frame counts.
local function GetUnitframeWidthSource(unit, owner)
    return GetUnitframeWidthSourceFromFrame(owner or GetUnitframe(unit))
end

-- Width of sourceFrame expressed in targetFrame's scale.
local function ScaledWidth(sourceFrame, targetFrame)
    if not (sourceFrame and sourceFrame.GetWidth) then return nil end
    local w = sourceFrame:GetWidth()
    if not w or w <= 0 then return nil end
    local sourceScale = (sourceFrame.GetEffectiveScale and sourceFrame:GetEffectiveScale()) or 1
    local targetScale = (targetFrame and targetFrame.GetEffectiveScale and targetFrame:GetEffectiveScale()) or 1
    if sourceScale <= 0 then sourceScale = 1 end
    if targetScale <= 0 then targetScale = 1 end
    -- Preserve the exact on-screen source width. The receiving castbar already
    -- snaps once in its layout path; rounding here first can discard roughly
    -- half a pixel at fractional effective scales and makes its right edge
    -- consistently stop short. UUF likewise applies the container width once.
    return w * sourceScale / targetScale
end

local function ScaledValue(sourceFrame, targetFrame, value)
    value = tonumber(value) or 0
    if value == 0 or sourceFrame == targetFrame then return value end
    local sourceScale = (sourceFrame and sourceFrame.GetEffectiveScale and sourceFrame:GetEffectiveScale()) or 1
    local targetScale = (targetFrame and targetFrame.GetEffectiveScale and targetFrame:GetEffectiveScale()) or 1
    local isSecret = MSUF.Util.IsSecret
    if isSecret(sourceScale) or type(sourceScale) ~= "number" or sourceScale <= 0 then sourceScale = 1 end
    if isSecret(targetScale) or type(targetScale) ~= "number" or targetScale <= 0 then targetScale = 1 end
    return value * sourceScale / targetScale
end

-- The 6.0 unitframe's normal border is rendered outside the health/frame
-- rectangle. Use only the stable normal border here; temporary aggro/dispel
-- highlights must never resize attached castbars during combat.
local function UnitframeNormalBorderInset(frame, sourceFrame)
    if not frame then return 0 end
    local outline = frame._msufBarOutline
    if outline and outline.frame == sourceFrame then return 0 end

    local enabled = frame._msufBorderRuntimeNormal == true
    local thickness = tonumber(frame._msufBorderRuntimeNormalThickness)
    if not enabled then
        local border = frame.MSUFSpec and frame.MSUFSpec.border
        enabled = border and border.enabled == true
        thickness = tonumber(border and border.thickness)
    end
    if not enabled or not thickness or thickness <= 0 then return 0 end
    return thickness
end

-- Normal borders are configured in unitframe units, except for boss frames
-- whose corrected geometry rounds the setting to an exact physical-pixel
-- count. Express that visible inset in the receiving castbar's units.
local function UnitframeNormalBorderInsetForTarget(frame, sourceFrame, targetFrame)
    local inset = UnitframeNormalBorderInset(frame, sourceFrame)
    if inset <= 0 then return 0 end

    if frame and frame._msufBossPhysicalGeometryApplied == true then
        -- Mirror the boss border's own conversion: the setting is a unitframe-unit
        -- value, so it becomes a physical-pixel count through the unitframe's
        -- scale, not one pixel per configured unit.
        local framePixel = GetPhysicalPixelSize(frame, 1)
        local pixels = inset
        if type(framePixel) == "number" and framePixel > 0 then
            pixels = inset / framePixel
        end
        pixels = math.floor(pixels + 0.5)
        if pixels < 1 then pixels = 1 end
        return GetPhysicalPixelSize(targetFrame, pixels)
    end

    return ScaledValue(sourceFrame or frame, targetFrame, inset)
end

local function UnitframeVisibleWidth(unit, targetFrame, owner)
    local frame = owner or GetUnitframe(unit)
    local source = GetUnitframeWidthSourceFromFrame(frame)
    local width = ScaledWidth(source, targetFrame)
    if not width then return nil end
    local inset = UnitframeNormalBorderInsetForTarget(frame, source, targetFrame)
    return width + (inset * 2)
end

-- Cooldown Viewer container/viewer global names for a width-source kind.
local function WidthSourceNames(kind)
    if kind == "utility" then
        return "UtilityCooldownViewer_AnchorContainer", "UtilityCooldownViewer"
    elseif kind == "essential" then
        return "EssentialCooldownViewer_CDM_Container", "EssentialCooldownViewer"
    end
end

-- Resolve the effective Cooldown Viewer frame for a viewer global name.
local function EffectiveCooldownViewer(viewerKey)
    return viewerKey
        and (GetEffectiveCooldownFrame(viewerKey) or _G[viewerKey])
end

local function CooldownWidthFrameWidth(frame)
    return GetUsableCooldownAnchorSize(frame) or nil
end

local function CooldownWidthSourceFrame(kind)
    local containerKey, viewerKey = WidthSourceNames(kind)
    if kind == "utility" then
        -- The Suite's visible Utility row owns the footprint when available.
        local utility = GetEffectiveCooldownFrame(viewerKey)
        local width = CooldownWidthFrameWidth(utility)
        if width then return utility, width end
    end
    local container = containerKey and _G[containerKey] or nil
    local width = CooldownWidthFrameWidth(container)
    if width then return container, width end

    local rawViewer = viewerKey and _G[viewerKey] or nil
    local viewer = kind == "essential" and EffectiveCooldownViewer(viewerKey) or rawViewer
    width = CooldownWidthFrameWidth(viewer)
    if width then return viewer, width end

    width = rawViewer ~= viewer and CooldownWidthFrameWidth(rawViewer) or nil
    if width then return rawViewer, width end
    return nil
end

local function CooldownWidthSourceUsable(kind)
    return CooldownWidthSourceFrame(kind) ~= nil
end

local function WidthSourceRuntimeActive(kind)
    kind = NormalizeWidthSourceKind(kind)
    return kind ~= nil and (not IsCooldownWidthSourceKind(kind) or CooldownWidthSourceUsable(kind))
end

-- Effective width to apply, derived from the configured width source.
local function WidthFromSource(unit, kind, targetFrame)
    kind = NormalizeWidthSourceKind(kind)
    if kind == "unitframe" then
        return UnitframeVisibleWidth(unit, targetFrame)
    end

    local frame, width = CooldownWidthSourceFrame(kind)
    return GetCooldownAnchorScaledWidth(frame, targetFrame, width) or nil
end

-- The configured (and validated) width-source kind for a unit, or nil.
local function ConfiguredWidthSource(g, unit)
    local def = UNIT_CASTBAR[NormalizeUnit(unit)]
    if not def then return nil end
    local shouldUse = Backend.ShouldUseMSUFCastbar
    if type(shouldUse) == "function" then
        if shouldUse(NormalizeUnit(unit), g) ~= true then return nil end
    elseif g and g[def.enable] == false then
        return nil
    end
    return NormalizeWidthSourceKind(def and g and g[def.match])
end

local function UnitframeSpanOutset(frame)
    local spec = frame and frame.MSUFSpec
    if not spec or frame._msufRUFModernBorderSuppressed == true then return nil end
    local border = spec.border
    local thickness = border and tonumber(border.thickness)
    if not (border and border.enabled and thickness and thickness > 0) then return 0 end
    if border.textureInside == true then return 0 end
    local overlay = frame.MSUFBorderOverlay
    if overlay and overlay._msufNormalOutset then return overlay._msufNormalOutset end
    local styles = MSUF.BorderStyles
    local outset = math.max(1, thickness)
    if border.texture and styles and border.textureMode == styles.FRAME_BORDER then
        outset = styles.EdgeSize(border.textureKey, thickness) * 0.5
    end
    return outset
end

local function UnitframeSpan(g, unit, owner, bar, source)
    if not MSUF.Client.IsRetail or (unit ~= "player" and unit ~= "target" and unit ~= "focus") then return end
    local def = UNIT_CASTBAR[unit]
    if g[def.detached] or (unit == "player" and g.castbarPlayerAnchorToUtility) then return end
    if (source or ConfiguredWidthSource(g, unit)) ~= "unitframe" then return end
    local outset = UnitframeSpanOutset(owner)
    if outset then return ScaledValue(owner, bar, outset) end
end

local SPAN_ANCHOR = "unitframe-width"
local function HasUnitframeSpan(bar)
    return bar and bar._msufAnchor and bar._msufAnchor.point == SPAN_ANCHOR
end

local function CanUpdateRuntimeSpan(unit, bar, outset)
    if (outset or HasUnitframeSpan(bar)) and InCombat() then
        -- A position request can change offsets or leave auto width entirely.
        -- Replay it through the settings owner, independent of source signatures.
        MSUF.ApplyService.RequestCastbarUnit(unit, "MSUF_CASTBAR_ANCHOR", "layout")
        return false
    end
    return true
end

-- The normal outline is an outset from the unitframe. Use the same corners on
-- screen and in the preview, independent of the current highlight edge.
local function ApplyUnitframeSpan(bar, owner, outset, x, y)
    if outset > 0 and owner.MSUFBorderOverlay then owner = owner.MSUFBorderOverlay end
    local cache = bar._msufAnchor
    if HasUnitframeSpan(bar) and cache.relTo == owner and cache.outset == outset
        and cache.ofsX == x and cache.ofsY == y then return end
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", x - outset, y)
    bar:SetPoint("BOTTOMRIGHT", owner, "TOPRIGHT", x + outset, y)
    cache = cache or {}
    cache.point, cache.relTo, cache.outset, cache.ofsX, cache.ofsY = SPAN_ANCHOR, owner, outset, x, y
    bar._msufAnchor = cache
end
Anchors.UnitframeSpan = UnitframeSpan
Anchors.ApplyUnitframeSpan = ApplyUnitframeSpan

function Anchors.GetCastbarAnchorOffsets(g, unit)
    local def = UNIT_CASTBAR[unit]
    local x = tonumber(g[def.x]) or tonumber(g[def.fallbackX]) or def.dx
    local y = tonumber(g[def.y]) or tonumber(g[def.fallbackY]) or def.dy
    return Round(x), Round(y)
end

--- The Utility viewer exists on Mainline only; a Retail profile used on another client keeps its switch, unread.
local function UsesPlayerUtilityAnchor(g)
    return MSUF.Client.Family == "Mainline" and g.castbarPlayerAnchorToUtility == true
end
Anchors.UsesPlayerUtilityAnchor = UsesPlayerUtilityAnchor

function Anchors.GetPlayerUtilityAnchor(g)
    if UsesPlayerUtilityAnchor(g) then
        return CooldownWidthSourceFrame("utility")
    end
end

local function ApplyPlayerCastbarPosition(bar, g)
    if not bar then return false end
    local x, y = Anchors.GetCastbarAnchorOffsets(g, "player")
    local utility = Anchors.GetPlayerUtilityAnchor(g)
    local player = not g.castbarPlayerDetached and GetUnitframe("player")
    local outset = not utility and player and UnitframeSpan(g, "player", player, bar)
    if not CanUpdateRuntimeSpan("player", bar, outset) then return false end
    if utility and utility ~= bar then
        SetPointIfChanged(bar, "TOP", utility, "BOTTOM", x, y)
    else
        if player then
            if outset then
                ApplyUnitframeSpan(bar, player, outset, x, y)
            else
                SetPointIfChanged(bar, "BOTTOM", player, "TOP", x, y)
            end
        elseif g.castbarPlayerDetached or UsesPlayerUtilityAnchor(g) or (bar._msufAnchor and bar._msufAnchor.point == "TOP") then
            SetPointIfChanged(bar, "CENTER", UIParent, "CENTER", x, y)
        else
            return false
        end
    end
    return true
end
Anchors.ApplyPlayerCastbarPosition = ApplyPlayerCastbarPosition

local function UsesUnitframeWidth(g, unit)
    local normalized = NormalizeUnit(unit)
    local configured = ConfiguredWidthSource(g, normalized)
    if configured then return configured == "unitframe" end
    local def = UNIT_CASTBAR[normalized]
    local manualWidth = def and tonumber(g and g[def.w])
    return normalized ~= "player"
        and def ~= nil
        and not (g and g[def.detached] == true)
        and not (manualWidth and manualWidth > 0)
end

-- Pool body, Edit Mode and Menu2 use the normal rectangular outline only in
-- attached unit-frame width mode. Old clients and manual layouts keep their anchors.
function Anchors.PoolUsesOutline(g, unit, owner)
    return owner and owner.MSUFSpec and MSUF.Client.IsRetail and not owner._msufRUFModernBorderSuppressed
        and not g[UNIT_CASTBAR[NormalizeUnit(unit)].detached] and UsesUnitframeWidth(g, unit)
end

local function ScaledLeft(frame)
    if not frame then return nil end
    if frame.GetScaledRect then
        local left = frame:GetScaledRect()
        if type(left) == "number" then return left end
    end
    if not frame.GetLeft then return nil end
    local left = frame:GetLeft()
    if type(left) ~= "number" then return nil end
    local scale = (frame.GetEffectiveScale and frame:GetEffectiveScale()) or 1
    if scale <= 0 then scale = 1 end
    return left * scale
end

local function GetCastbarAutoAnchorOffsetX(g, unit, targetFrame, owner)
    if not UsesUnitframeWidth(g, unit) then return 0 end

    local frame = owner or GetUnitframe(unit)
    local source = GetUnitframeWidthSourceFromFrame(frame)
    if not frame or not source then return 0 end

    local frameLeft = ScaledLeft(frame)
    local sourceLeft = ScaledLeft(source)
    if not frameLeft or not sourceLeft then return 0 end

    local targetScale = (targetFrame and targetFrame.GetEffectiveScale and targetFrame:GetEffectiveScale()) or 1
    if targetScale <= 0 then targetScale = 1 end
    local inset = UnitframeNormalBorderInsetForTarget(frame, source, targetFrame)
    return ((sourceLeft - frameLeft) / targetScale) - inset
end

local function GetCastbarUnitframeBottomInset(unit, targetFrame, owner)
    local frame = owner or GetUnitframe(unit)
    local source = GetUnitframeWidthSourceFromFrame(frame)
    return UnitframeNormalBorderInsetForTarget(frame, source, targetFrame)
end

-- Desired size

-- Resolve the castbar (width, height) for a unit. Manual values win, then the
-- width source, then (non-player, non-detached) the unitframe width, then the
-- global castbar size, then the provided fallbacks.
function Anchors.GetCastbarDesiredSize(unit, g, bar, fallbackW, fallbackH)
    local normalized = NormalizeUnit(unit)
    local def = UNIT_CASTBAR[normalized]
    g = g or GeneralDB()

    local w = def and tonumber(g[def.w]) or nil
    local h = def and tonumber(g[def.h]) or nil
    local preserveWidth = false

    local matchSrc = ConfiguredWidthSource(g, normalized)
    if matchSrc then
        local ww = WidthFromSource(unit, matchSrc, bar)
        if ww and ww > 0 then
            w = ww
            preserveWidth = true
        end
    end

    if (not w or w <= 0)
        and normalized ~= "player"
        and not (g and def and g[def.detached] == true) then
        local ww = UnitframeVisibleWidth(unit, bar)
        if ww and ww > 0 then
            w = ww
            preserveWidth = true
        end
    end

    if not w or w <= 0 then w = tonumber(g.castbarGlobalWidth) or fallbackW or 250 end
    if not h or h <= 0 then h = tonumber(g.castbarGlobalHeight) or fallbackH or 18 end

    return w, h, preserveWidth
end

-- Single-unit layout only. Cast event and pool callers keep the legacy size
-- resolver and don't do any work for these anchors.
function Anchors.GetSingleCastbarLayoutSize(unit, g, bar, fallbackW, fallbackH)
    local w, h, preserveWidth = Anchors.GetCastbarDesiredSize(unit, g, bar, fallbackW, fallbackH)
    if MSUF.Client.IsRetail and ConfiguredWidthSource(g, unit) == "unitframe" then
        local owner = GetUnitframe(unit)
        local outset = UnitframeSpan(g, unit, owner, bar, "unitframe")
        local width = outset and ScaledWidth(owner, bar)
        if width then return width + 2 * outset, h, true end
    end
    return w, h, preserveWidth
end

-- Width-source signatures (skip redundant re-anchors)

--- The pool module of a castbar kind (boss, arena), nil for single bars. The
--- pools load after this file; every caller runs later.
local function CastbarPool(unit)
    local pools = MSUF.Castbars and MSUF.Castbars.Pools
    return pools and pools.kinds and pools.kinds[unit] or nil
end

--- Unit-frame width sources of one castbar kind: a pool reads the unit frame
--- of every slot (boss1..N), a single bar its own unit frame.
local function WidthSourceSlots(unit)
    local pool = CastbarPool(unit)
    if pool then return pool.maxFrames, pool.unitPrefix end
    return 1, nil
end

local function InvalidateWidthSourceSignature(unit)
    if unit then
        widthSourceSignatures[NormalizeUnit(unit)] = nil
    else
        for _, unitKey in ipairs(CASTBAR_UNITS) do
            widthSourceSignatures[unitKey] = nil
        end
    end
end

-- Store one frame's compact geometry in a reused numeric array. Returns the
-- next free index and whether this slice changed.
local function StoreFrameSignature(state, offset, frame)
    local w, h, scale, shown = 0, 0, 1, 0
    if frame then
        w = (frame.GetWidth and frame:GetWidth()) or 0
        h = (frame.GetHeight and frame:GetHeight()) or 0
        scale = (frame.GetEffectiveScale and frame:GetEffectiveScale()) or 1
        shown = (frame.IsShown and frame:IsShown()) and 1 or 0
    end
    w = Round(w * 100)
    h = Round(h * 100)
    scale = Round(scale * 1000)

    local changed = state[offset] ~= frame
        or state[offset + 1] ~= w
        or state[offset + 2] ~= h
        or state[offset + 3] ~= scale
        or state[offset + 4] ~= shown
    state[offset] = frame
    state[offset + 1] = w
    state[offset + 2] = h
    state[offset + 3] = scale
    state[offset + 4] = shown
    return offset + 5, changed
end

-- Cooldown providers are foreign frames whose raw geometry may become secret.
-- Their validated width plus one protected scale probe is the only signature
-- needed by width-sync; height changes cannot alter the receiving castbar width.
local function StoreCooldownFrameSignature(state, offset, frame, width)
    local scaledWidth = GetCooldownAnchorScaledWidth(frame, nil, width)
    scaledWidth = scaledWidth and Round(scaledWidth * 100) or 0
    local changed = state[offset] ~= frame or state[offset + 1] ~= scaledWidth
    state[offset], state[offset + 1] = frame, scaledWidth
    return offset + 2, changed
end

-- Compare and update a unit's numeric width-source snapshot.
local function WidthSourceNeedsReanchor(g, unit)
    unit = NormalizeUnit(unit)
    if not ShouldUseMSUFCastbar(unit, g) then
        widthSourceSignatures[unit] = nil
        return false
    end

    local matchSrc = ConfiguredWidthSource(g, unit)
    if not matchSrc
        or (IsCooldownWidthSourceKind(matchSrc) and not CooldownWidthSourceUsable(matchSrc)) then
        widthSourceSignatures[unit] = nil
        return false
    end

    local state = widthSourceSignatures[unit]
    if not state then
        state = {}
        widthSourceSignatures[unit] = state
    end
    local changed = state.kind ~= matchSrc
    state.kind = matchSrc
    local offset = 1

    if matchSrc == "unitframe" then
        local count, slotPrefix = WidthSourceSlots(unit)
        if state.count ~= count then changed = true end
        state.count = count
        for i = 1, count do
            local sourceUnit = slotPrefix and (slotPrefix .. i) or unit
            local frame = GetUnitframe(sourceUnit)
            local source = GetUnitframeWidthSourceFromFrame(frame)
            local sliceChanged
            offset, sliceChanged = StoreFrameSignature(state, offset, frame)
            changed = sliceChanged or changed
            offset, sliceChanged = StoreFrameSignature(state, offset, source)
            changed = sliceChanged or changed
            local outset = UnitframeSpan(g, unit, frame, frame, matchSrc)
            local inset = Round((outset or UnitframeNormalBorderInset(frame, source)) * 100)
            if state[offset] ~= inset then changed = true end
            state[offset] = inset
            offset = offset + 1
            if state[offset] ~= outset then changed = true end
            state[offset] = outset
            offset = offset + 1
        end
    else
        if state.count ~= 1 then changed = true end
        state.count = 1
        local frame, width = CooldownWidthSourceFrame(matchSrc)
        local sliceChanged
        offset, sliceChanged = StoreCooldownFrameSignature(state, offset, frame, width)
        changed = sliceChanged or changed
    end

    local oldValueCount = state.valueCount or 0
    for i = offset, oldValueCount do
        state[i] = nil
    end
    state.valueCount = offset - 1
    return changed
end

-- Width-source sync machinery

local function FlushWidthSourceSync()
    widthSourceQueued = false
    if not widthSourceLifecycleActive then return end
    if InCombat() then
        widthSourcePendingAfterCombat = true
        return
    end
    local g = GeneralDB()
    for _, unit in ipairs(CASTBAR_UNITS) do
        if dirtyWidthSourceUnits[unit] then
            local serial = widthSourceDirtySerial[unit]
            if dirtyWidthSourceUnits[unit] == "retry" or WidthSourceNeedsReanchor(g, unit) then
                -- Signature calculation precedes native layout. An exception must
                -- retry the writer even when that signature now compares equal.
                dirtyWidthSourceUnits[unit] = "retry"
                ApplyCastbarEffectiveSizeUnit(unit, g)
            end
            if widthSourceDirtySerial[unit] == serial then dirtyWidthSourceUnits[unit] = nil end
        end
    end
end

local function MarkAllWidthSourceUnitsDirty(g)
    for _, unit in ipairs(CASTBAR_UNITS) do
        dirtyWidthSourceUnits[unit] = ConfiguredWidthSource(g, unit) and (dirtyWidthSourceUnits[unit] or true) or nil
        widthSourceDirtySerial[unit] = (widthSourceDirtySerial[unit] or 0) + 1
    end
end

local function ResetWidthSourceDependencies(unit)
    unit = NormalizeUnit(unit)
    local generation = widthSourceDependencyGeneration[unit]
    if generation == nil then return nil end
    generation = generation + 1
    widthSourceDependencyGeneration[unit] = generation
    return generation
end

local function ClearWidthSourceRuntimeState()
    for _, unit in ipairs(CASTBAR_UNITS) do
        dirtyWidthSourceUnits[unit] = nil
        ResetWidthSourceDependencies(unit)
    end
end

-- Queue a one-shot, next-frame pass that re-applies the size of any unit whose
-- width source changed. Deferred during combat and deduped while queued.
local function QueueWidthSourceSync()
    if not widthSourceLifecycleActive then return end
    if InCombat() then
        widthSourcePendingAfterCombat = true
        widthSourceQueued = false
        return
    end
    if widthSourceQueued then return end
    widthSourceQueued = true

    local runNext = Bridge.Castbars_RunNextFrame
    if type(runNext) == "function" then
        runNext(FlushWidthSourceSync)
    else
        C_Timer.After(0, FlushWidthSourceSync)
    end
end

local function QueueWidthSourceFrameChange(frame)
    if not widthSourceLifecycleActive then return end
    local current = widthSourceFrameDependents[frame]
    if not current then return end
    local anyDirty = false
    for unit, generation in pairs(current) do
        if widthSourceDependencyGeneration[unit] == generation then
            dirtyWidthSourceUnits[unit] = dirtyWidthSourceUnits[unit] or true
            widthSourceDirtySerial[unit] = (widthSourceDirtySerial[unit] or 0) + 1
            anyDirty = true
        end
    end
    if anyDirty then QueueWidthSourceSync() end
end
Anchors.OnUnitframeOutlineChanged = QueueWidthSourceFrameChange

-- Hook a source frame so size/show/hide changes re-queue a sync. Returns true
-- if the frame was newly hooked (or already valid).
local function HookWidthSourceFrame(frame, unit, generation)
    if not (frame and frame.HookScript) then
        return false
    end
    unit = NormalizeUnit(unit)
    generation = generation or widthSourceDependencyGeneration[unit]
    if generation == nil then return false end
    local dependents = widthSourceFrameDependents[frame]
    if not dependents then
        dependents = {}
        widthSourceFrameDependents[frame] = dependents
    end
    dependents[unit] = generation
    local hooks = hookedWidthSourceFrames[frame]
    if hooks and hooks.stage == 3 then return true end
    if InCombat() and frame.IsProtected and frame:IsProtected() then
        return false
    end
    if not hooks then
        hooks = { stage = 0 }
        hookedWidthSourceFrames[frame] = hooks
    end
    if hooks.stage < 1 then
      frame:HookScript("OnSizeChanged", QueueWidthSourceFrameChange)
      hooks.stage = 1
    end
    if hooks.stage < 2 then
      frame:HookScript("OnShow", QueueWidthSourceFrameChange)
      hooks.stage = 2
    end
    frame:HookScript("OnHide", QueueWidthSourceFrameChange)
    hooks.stage = 3
    return true
end

-- Ensure all source frames for a unit's configured width source are hooked.
-- Returns true if at least one source frame currently exists.
local function EnsureWidthSourceHooks(g, unit)
    unit = NormalizeUnit(unit)
    local generation = ResetWidthSourceDependencies(unit)
    if not generation then return false end
    local matchSrc = ConfiguredWidthSource(g, unit)
    if not matchSrc then return false end

    if matchSrc == "unitframe" then
        local found = false
        local count, slotPrefix = WidthSourceSlots(unit)
        for i = 1, count do
            local sourceUnit = slotPrefix and (slotPrefix .. i) or unit
            local frame = GetUnitframe(sourceUnit)
            found = HookWidthSourceFrame(frame, unit, generation) or found
            found = HookWidthSourceFrame(GetUnitframeWidthSourceFromFrame(frame), unit, generation) or found
        end
        return found
    end

    if IsCooldownWidthSourceKind(matchSrc) then
        return CooldownWidthSourceUsable(matchSrc)
    end

    local containerKey, viewerKey = WidthSourceNames(matchSrc)
    local found = HookWidthSourceFrame(_G[containerKey], unit, generation)
    local viewer = EffectiveCooldownViewer(viewerKey)
    found = HookWidthSourceFrame(viewer, unit, generation) or found
    if viewerKey and _G[viewerKey] ~= viewer then
        found = HookWidthSourceFrame(_G[viewerKey], unit, generation) or found
    end
    return found
end

-- One backoff step of the hook-install retry loop. Stops when no unit needs a
-- width source, or once every active source has been hooked (then syncs once).
local function WidthSourceRetryStep()
    local generation = widthSourceRetryGeneration
    if not widthSourceLifecycleActive then
        widthSourceRetryActive = false
        return
    end
    if InCombat() then
        widthSourcePendingAfterCombat = true
        widthSourceRetryActive = false
        return
    end
    widthSourceRetryIndex = widthSourceRetryIndex + 1

    local g = GeneralDB()
    local anyMissing = false
    local anyActive = false
    for _, unit in ipairs(CASTBAR_UNITS) do
        local source = ConfiguredWidthSource(g, unit)
        if source then
            anyActive = WidthSourceRuntimeActive(source) or anyActive
            if not EnsureWidthSourceHooks(g, unit) and not IsCooldownWidthSourceKind(source) then
                anyMissing = true
            end
        end
    end

    if not anyActive then
        widthSourceRetryActive = false
        return
    end
    if not anyMissing then
        widthSourceRetryActive = false
        MarkAllWidthSourceUnitsDirty(g)
        QueueWidthSourceSync()
        return
    end

    local delay = WIDTH_SOURCE_RETRY_DELAYS[widthSourceRetryIndex]
    if delay then
        C_Timer.After(delay, function()
            if generation == widthSourceRetryGeneration then WidthSourceRetryStep() end
        end)
    else
        widthSourceRetryActive = false
    end
end

local function StartWidthSourceRetry()
    if not widthSourceLifecycleActive then return end
    if widthSourceRetryActive then return end
    if InCombat() then
        widthSourcePendingAfterCombat = true
        return
    end
    widthSourceRetryActive = true
    widthSourceRetryIndex = 0
    local generation = widthSourceRetryGeneration
    C_Timer.After(0, function()
        if generation == widthSourceRetryGeneration then WidthSourceRetryStep() end
    end)
end

-- Public entry: refresh width-source hooks (and optionally re-anchor) for a unit
-- or, when unit is nil, all units. keepSignature avoids clearing cached sigs.
function Anchors.UpdateCastbarWidthSourceSync(g, unit, keepSignature)
    g = g or GeneralDB()
    -- Cooldown-kind castbars share the central source observer instead of
    -- installing duplicate hooks. Its generation fastpath makes unchanged
    -- castbar applies O(1), while profile/import changes still activate the
    -- newly selected viewer immediately.
    EnsureCooldownWidthObservers()
    if SyncWidthSourceLifecycle and not SyncWidthSourceLifecycle(g) then
        InvalidateWidthSourceSignature(unit)
        return
    end
    if InCombat() then
        widthSourcePendingAfterCombat = true
        return
    end
    if not keepSignature then
        InvalidateWidthSourceSignature(unit)
    end

    if unit then
        local source = ConfiguredWidthSource(g, unit)
        if not source then
            ResetWidthSourceDependencies(unit)
            return
        end
        if not EnsureWidthSourceHooks(g, unit) and not IsCooldownWidthSourceKind(source) then
            StartWidthSourceRetry()
        end
        if WidthSourceNeedsReanchor(g, unit) then
            ApplyCastbarEffectiveSizeUnit(unit, g)
        end
        return
    end

    local anyActive = false
    for _, unitKey in ipairs(CASTBAR_UNITS) do
        local source = ConfiguredWidthSource(g, unitKey)
        if source then
            anyActive = WidthSourceRuntimeActive(source) or anyActive
            if not EnsureWidthSourceHooks(g, unitKey) and not IsCooldownWidthSourceKind(source) then
                StartWidthSourceRetry()
            end
        else
            ResetWidthSourceDependencies(unitKey)
        end
    end
    if anyActive then
        MarkAllWidthSourceUnitsDirty(g)
        QueueWidthSourceSync()
    end
end

-- Re-run width-source sync after login / leaving combat.
do
    widthSourceBoot = MSUF.Lifecycle.OwnSystemFrame("unitframes", CreateFrame("Frame"))
    widthSourceBoot:SetScript("OnEvent", function(_, event, addon)
        -- The first event with the saved profile: start the lifecycle the
        -- profile asks for (its PLAYER_ENTERING_WORLD pass then syncs).
        if event == "PLAYER_LOGIN" then
            widthSourceBoot:UnregisterEvent("PLAYER_LOGIN")
            SyncWidthSourceLifecycle(GeneralDB())
            return
        end
        if event == "ADDON_LOADED" and addon ~= "Blizzard_CooldownViewer" and addon ~= "Blizzard_EditMode" then
            return
        end
        if event == "PLAYER_REGEN_ENABLED" then
            if not widthSourcePendingAfterCombat and not widthSourceQueued and not next(dirtyWidthSourceUnits) then
                return
            end
        elseif InCombat() then
            widthSourcePendingAfterCombat = true
            return
        end
        local g = GeneralDB()
        Anchors.UpdateCastbarWidthSourceSync(g, nil, true)
        QueueWidthSourceSync()
        widthSourcePendingAfterCombat = false
    end)

    SyncWidthSourceLifecycle = function(g)
        g = g or GeneralDB()
        local wanted = false
        for i = 1, #CASTBAR_UNITS do
            if ConfiguredWidthSource(g, CASTBAR_UNITS[i]) then
                wanted = true
                break
            end
        end
        if widthSourceLifecycleActive == wanted then return wanted end
        widthSourceLifecycleActive = wanted
        widthSourceRetryGeneration = widthSourceRetryGeneration + 1
        widthSourceRetryActive = false
        widthSourceQueued = false
        widthSourcePendingAfterCombat = false
        if not wanted then ClearWidthSourceRuntimeState() end
        widthSourceBoot:UnregisterAllEvents()
        if wanted then
            widthSourceBoot:RegisterEvent("PLAYER_ENTERING_WORLD")
            widthSourceBoot:RegisterEvent("PLAYER_REGEN_ENABLED")
            widthSourceBoot:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
            widthSourceBoot:RegisterEvent("ADDON_LOADED")
        end
        return wanted
    end
    -- Not at file load: the client loads the SavedVariables after every file
    -- ran, so a read here builds a throwaway profile (no width source) and
    -- the castbar login passes only sync a unit whose unit frame exists.
    widthSourceBoot:RegisterEvent("PLAYER_LOGIN")
end

-- Sizing helpers

-- Apply only outer geometry and empower-tick height. Visuals owns icon/text
-- layout, while Castbars_Core owns the spark follower.
local function ApplyPlayerCastbarSizeAndLayout(bar, g, w, h, preserveWidth)
    if not bar then return end

    if w ~= nil and not preserveWidth then w = SnapToPixel(bar, w) end
    if h ~= nil then h = SnapToPixel(bar, h) end

    SetWidth(bar, w)
    SetHeight(bar, h)

    -- Empower stage ticks follow the height just written. A bar still anchored to a restricted cooldown viewer reads back secret.
    if bar.empowerStageTicks and h and h > 0 then
        for _, tick in pairs(bar.empowerStageTicks) do
            if tick and tick.SetHeight then
                tick:SetHeight(h)
            end
        end
    end

end

-- Set the outer frame size. Returns true when a frame was present.
local function SetOuterSize(frame, w, h)
    if not frame then return false end
    SetWidth(frame, w)
    if h and h > 0 then SetHeight(frame, h) end
    return true
end

local function NeedsUnitframeSpanPosition(bar, g, unit)
    if not MSUF.Client.IsRetail or not bar then return false end
    return HasUnitframeSpan(bar) or UnitframeSpan(g, unit, GetUnitframe(unit), bar) ~= nil
end

local function RefreshCastbarVisualFollowers(frame, unit, general)
    if not frame then return end
    -- Castbars/MSUF_CastbarVisuals.lua owns the refresh (the Classic compat
    -- wraps it); its detail-layout fallback never ran after the file loaded.
    Visuals.RefreshCastbarFrame(frame)
    Core.ApplyCastbarSparkVisual(frame, general)
end

--- The player castbar and its preview take the full size and layout.
local function ApplyPlayerCastbarEffectiveSize(g)
    local frame = Frames.player
    local preview = Frames.playerPreview
    local target = frame or preview
    if not target then return false end

    local w, h, preserveWidth = Anchors.GetSingleCastbarLayoutSize("player", g, target, 250, 18)
    if frame then ApplyPlayerCastbarSizeAndLayout(frame, g, w, h, preserveWidth) end
    if preview then ApplyPlayerCastbarSizeAndLayout(preview, g, w, h, preserveWidth) end
    local utility = UsesPlayerUtilityAnchor(g)
    if utility or NeedsUnitframeSpanPosition(frame, g, "player") then
        ApplyPlayerCastbarPosition(frame, g)
    end
    if utility or NeedsUnitframeSpanPosition(preview, g, "player") then
        ApplyPlayerCastbarPosition(preview, g)
    end
    RefreshCastbarVisualFollowers(frame, "player", g)
    RefreshCastbarVisualFollowers(preview, "player", g)
    return true
end

--- The live bar and the preview of one target/focus unit. A unit whose bar is
--- not built (castbar off, not created yet) gets nil, never the other unit's bar.
local function TargetFocusCastbar(unit)
    if unit == "target" then
        return Frames.target, Frames.targetPreview
    end
    return Frames.focus, Frames.focusPreview
end

local function ApplyTargetFocusCastbarPosition(frame, g, unit)
    local x, y = Anchors.GetCastbarAnchorOffsets(g, unit)
    local detached = g[UNIT_CASTBAR[unit].detached]
    local owner = not detached and GetUnitframe(unit)
    local outset = owner and UnitframeSpan(g, unit, owner, frame)
    if not CanUpdateRuntimeSpan(unit, frame, outset) then return false end
    if detached then
        SetPoint(frame, "CENTER", UIParent, "CENTER", x, y)
    else
        if not owner then return false end
        if outset then
            ApplyUnitframeSpan(frame, owner, outset, x, y)
        else
            SetPoint(frame, "BOTTOMLEFT", owner, "TOPLEFT", x + GetCastbarAutoAnchorOffsetX(g, unit, frame), y)
        end
    end
    return true
end

--- Target and focus: the live bar gets its outer size, the preview the full
--- layout; the visual refresh fits the status bar, icon and texts to it.
local function ApplyTargetFocusCastbarEffectiveSize(unit, g)
    local frame, preview = TargetFocusCastbar(unit)
    local target = frame or preview
    if not target then return false end

    local fallbackW = (target.GetWidth and target:GetWidth()) or 240
    local fallbackH = (target.GetHeight and target:GetHeight()) or 18
    local w, h, preserveWidth = Anchors.GetSingleCastbarLayoutSize(unit, g, target, fallbackW, fallbackH)

    -- A single-point attachment follows the left outline edge as well as the width.
    local followsOutline = not g[UNIT_CASTBAR[unit].detached] and UsesUnitframeWidth(g, unit)
    if frame and (followsOutline or NeedsUnitframeSpanPosition(frame, g, unit)) then
        ApplyTargetFocusCastbarPosition(frame, g, unit)
    end
    SetOuterSize(frame, w, h)
    if preview then
        local position = unit == "target" and Previews.PositionTargetCastbarPreview or Previews.PositionFocusCastbarPreview
        if position and (followsOutline or NeedsUnitframeSpanPosition(preview, g, unit)) then
            position()
        else
            ApplyPlayerCastbarSizeAndLayout(preview, g, w, h, preserveWidth)
        end
    end
    RefreshCastbarVisualFollowers(frame, unit, g)
    RefreshCastbarVisualFollowers(preview, unit, g)
    return true
end

--- Boss and arena: every built bar of the pool, then its Edit Mode preview.
local function ApplyPoolCastbarEffectiveSize(pool, g)
    local applied = false
    for index = 1, pool.maxFrames do
        local frame = pool.Bar(index)
        if frame then
            local fallbackW = (frame.GetWidth and frame:GetWidth()) or 240
            local fallbackH = (frame.GetHeight and frame:GetHeight()) or 12
            local w, h = Anchors.GetCastbarDesiredSize(pool.unitPrefix .. index, g, frame, fallbackW, fallbackH)
            if SetOuterSize(frame, w, h) then
                applied = true
                if frame.ApplyLayout then frame:ApplyLayout() end
            end
        end
    end
    if MSUF_UnitEditModeActive == true and pool.preview then
        pool.preview:Update()
        applied = true
    end
    return applied
end

-- Apply the effective runtime size to a unit's castbar(s). Returns true if a
-- bar was sized. (Assigned to the forward-declared local above.)
ApplyCastbarEffectiveSizeUnit = function(unit, g)
    if InCombat() then
        widthSourcePendingAfterCombat = true
        return false
    end
    g = g or GeneralDB()
    unit = NormalizeUnit(unit)
    if not ShouldUseMSUFCastbar(unit, g) then return false end

    if unit == "player" then
        return ApplyPlayerCastbarEffectiveSize(g)
    end
    if unit == "target" or unit == "focus" then
        return ApplyTargetFocusCastbarEffectiveSize(unit, g)
    end
    local pool = CastbarPool(unit)
    if pool then
        return ApplyPoolCastbarEffectiveSize(pool, g)
    end
    return false
end

-- Shared Cooldown Viewer observers call this after coalescing a real source
-- transition. Refresh only castbars configured for that exact viewer; this
-- also applies the manual fallback immediately when the viewer becomes hidden.
local function RefreshCastbarCooldownWidthSource(sourceName)
    local kind = COOLDOWN_VIEWER_KINDS[sourceName]
    if not kind then return false end
    if InCombat() then
        widthSourcePendingAfterCombat = true
        return false
    end

    local g = GeneralDB()
    local applied = false
    for i = 1, #CASTBAR_UNITS do
        local unit = CASTBAR_UNITS[i]
        if ConfiguredWidthSource(g, unit) == kind
            or (kind == "utility" and unit == "player" and UsesPlayerUtilityAnchor(g)) then
            applied = ApplyCastbarEffectiveSizeUnit(unit, g) or applied
            WidthSourceNeedsReanchor(g, unit)
        end
    end
    return applied
end

-- Re-anchor entry points

-- Hide a castbar (and its preview) when the unit's MSUF castbar is disabled.
local function HideCastbar(frame, preview)
    if frame then
        frame:SetScript("OnUpdate", nil)
        if frame.timeText and Manager.IsCastTimeEnabled(frame) then
            SetTextIfChanged(frame.timeText, "")
        end
        if frame.latencyBar then frame.latencyBar:Hide() end
        frame:Hide()
    end
    if preview then preview:Hide() end
end

-- Edit Mode also creates and shows the preview of a castbar that was just switched on.
local function PlaceCastbarPreview(unit, preview, positionPreview)
    if Previews.PositionCastbarPreviewUnit(unit) then return Frames.Get(unit .. "Preview") end
    if preview and positionPreview then positionPreview() end
    return preview
end

-- Shared re-anchor for the Target and Focus castbars.
local function ReanchorTargetOrFocusCastbarBase(unit)
    EnsureDB()
    local g = Config.Read().general or {}
    local frame, preview = TargetFocusCastbar(unit)
    if MSUF.UF.RefreshAnchor then MSUF.UF.RefreshAnchor("castbar_" .. unit) end
    if not ShouldUseMSUFCastbar(unit, g) then
        HideCastbar(frame, preview)
        return
    end

    local positionPreview = unit == "target" and Previews.PositionTargetCastbarPreview or Previews.PositionFocusCastbarPreview
    if not frame then
        return nil, PlaceCastbarPreview(unit, preview, positionPreview), g
    end

    if not ApplyTargetFocusCastbarPosition(frame, g, unit) then return end

    Anchors.UpdateCastbarWidthSourceSync(g, unit, true)
    local width, desiredHeight, preserveWidth = Anchors.GetSingleCastbarLayoutSize(unit, g, frame,
        (frame.GetWidth and frame:GetWidth()) or 240,
        (frame.GetHeight and frame:GetHeight()) or 18)

    if not preserveWidth then width = SnapToPixel(frame, width) end
    SetWidth(frame, width)
    SetHeight(frame, desiredHeight)
    if preview then ApplyPlayerCastbarSizeAndLayout(preview, g, width, desiredHeight, preserveWidth) end

    return frame, PlaceCastbarPreview(unit, preview, positionPreview), g
end

local function ReanchorTargetCastBarBase()
    return ReanchorTargetOrFocusCastbarBase("target")
end

local function ReanchorFocusCastBarBase()
    return ReanchorTargetOrFocusCastbarBase("focus")
end

function Anchors.ReanchorTargetCastBar()
    local frame, preview, general = ReanchorTargetCastBarBase()
    RefreshCastbarVisualFollowers(frame, "target", general)
    RefreshCastbarVisualFollowers(preview, "target", general)
end

function Anchors.ReanchorFocusCastBar()
    local frame, preview, general = ReanchorFocusCastBarBase()
    RefreshCastbarVisualFollowers(frame, "focus", general)
    RefreshCastbarVisualFollowers(preview, "focus", general)
end

local function ReanchorPlayerCastBarBase()
    EnsureDB()
    if MSUF.UF.RefreshAnchor then MSUF.UF.RefreshAnchor("castbar_player") end
    local g = Config.Read().general or {}

    if not (Backend.ShouldUseBlizzardCastbar and Backend.ShouldUseBlizzardCastbar("player", g))
        and Previews.HideBlizzardPlayerCastbar then
        Previews.HideBlizzardPlayerCastbar()
    end

    if not ShouldUseMSUFCastbar("player", g) then
        local applyPlayerState = Manager.PlayerCastbar_ApplyBackendState
        if type(applyPlayerState) == "function" then applyPlayerState() end
        HideCastbar(Frames.player, Frames.playerPreview)
        return
    end

    local applyPlayerState = Manager.PlayerCastbar_ApplyBackendState
    if type(applyPlayerState) == "function" then
        applyPlayerState()
    else
        Manager.InitSafePlayerCastbar()
    end

    if not ApplyPlayerCastbarPosition(Frames.player, g) then return end

    Anchors.UpdateCastbarWidthSourceSync(g, "player", true)
    local width, height, preserveWidth = Anchors.GetSingleCastbarLayoutSize("player", g, Frames.player, 250, 18)
    ApplyPlayerCastbarSizeAndLayout(Frames.player, g, width, height, preserveWidth)

    -- Keep the preview size 1:1 with the real bar (show/hide handled elsewhere).
    if Frames.playerPreview then
        ApplyPlayerCastbarSizeAndLayout(Frames.playerPreview, g, width, height, preserveWidth)
    end
    return Frames.player, PlaceCastbarPreview("player", Frames.playerPreview, Previews.PositionPlayerCastbarPreview), g
end

function Anchors.ReanchorPlayerCastBar()
    local frame, preview, general = ReanchorPlayerCastBarBase()
    RefreshCastbarVisualFollowers(frame, "player", general)
    RefreshCastbarVisualFollowers(preview, "player", general)
end

--- Boss and arena castbars re-anchor through their pool and preview modules
--- (MSUF_CastbarPools.lua, MSUF_CastbarPoolPreviews.lua; both load later).
local function ReanchorPoolCastBar(kind)
    local pools = MSUF.Castbars and MSUF.Castbars.Pools
    local pool = pools and pools.kinds[kind]
    if pool then
        pool.ApplyPositionSetting(false, true)
    end
    if not InCombat() and pool and pool.preview then
        pool.preview:Update()
    end
    SyncCastbarPositionPopup(kind)
end

function Anchors.ReanchorBossCastBar()
    ReanchorPoolCastBar("boss")
end

function Anchors.ReanchorArenaCastBar()
    ReanchorPoolCastBar("arena")
end

-- _G exports
Publish("MSUF_ReanchorTargetCastBar", Anchors.ReanchorTargetCastBar)
Publish("MSUF_ReanchorFocusCastBar", Anchors.ReanchorFocusCastBar)
Anchors.ReanchorTargetCastBarBase = ReanchorTargetCastBarBase
Anchors.ReanchorFocusCastBarBase = ReanchorFocusCastBarBase
Anchors.NormalizeCastbarWidthSource = NormalizeWidthSourceKind
Publish("MSUF_NormalizeCastbarWidthSource", Anchors.NormalizeCastbarWidthSource)
Anchors.NormalizePlayerCastbarWidthSource = NormalizeWidthSourceKind
Publish("MSUF_NormalizePlayerCastbarWidthSource", Anchors.NormalizePlayerCastbarWidthSource)
Anchors.GetCastbarWidthSourceKey = function(unit)
    local def = UNIT_CASTBAR[NormalizeUnit(unit)]
    return def and def.match
end
Publish("MSUF_GetCastbarWidthSourceKey", Anchors.GetCastbarWidthSourceKey)
Anchors.GetCastbarUnitframeWidthSource = GetUnitframeWidthSource
Anchors.GetCastbarUnitframeVisibleWidth = UnitframeVisibleWidth
Anchors.UsesUnitframeWidth = UsesUnitframeWidth
Anchors.GetCastbarAutoAnchorOffsetX = GetCastbarAutoAnchorOffsetX
Anchors.GetCastbarUnitframeBottomInset = GetCastbarUnitframeBottomInset
Publish("MSUF_GetCastbarDesiredSize", Anchors.GetCastbarDesiredSize)
Publish("MSUF_UpdateCastbarWidthSourceSync", Anchors.UpdateCastbarWidthSourceSync)
Anchors.ApplyCastbarEffectiveSizeUnit = ApplyCastbarEffectiveSizeUnit
Anchors.RefreshCastbarCooldownWidthSource = RefreshCastbarCooldownWidthSource
Publish("MSUF_RefreshCastbarCooldownWidthSource", Anchors.RefreshCastbarCooldownWidthSource)
Anchors.ApplyPlayerCastbarSizeAndLayout = ApplyPlayerCastbarSizeAndLayout
Publish("MSUF_ReanchorPlayerCastBar", Anchors.ReanchorPlayerCastBar)
Anchors.ReanchorPlayerCastBarBase = ReanchorPlayerCastBarBase
Publish("MSUF_ReanchorBossCastBar", Anchors.ReanchorBossCastBar)
Publish("MSUF_ReanchorArenaCastBar", Anchors.ReanchorArenaCastBar)

Anchors.CastbarFrameInset = CastbarFrameInset
