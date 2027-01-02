-- Auras3 runtime: ButtonVisuals.
-- One-time icon, text and duration-bar setup plus desired geometry. Native AuraButtons become restricted after initializeFrame; later changes use owner
-- recreation.
-- The factory runs once at addon load; dependency bindings are local upvalues on live paths.
local _, MSUF = ...
local FILE = "Auras3/Runtime/MSUF_Auras3_Runtime_ButtonVisuals.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local GetPhysicalPixelSize = MSUF.Require("MSUF_GetPhysicalPixelSize", FILE)

local function GridPixel(region)
    if not (region and region._msufPixelLayoutEnabled) then return nil end
    if region.CanBeAccessedInContext then
        local accessible = region:CanBeAccessedInContext()
        if MSUF.Util.IsSecret(accessible) or accessible ~= true then return nil end
    end
    if not region.GetEffectiveScale then return nil end
    local scale = region:GetEffectiveScale()
    if MSUF.Util.IsSecret(scale) or type(scale) ~= "number" or scale <= 0 then return nil end
    local parent = region._msufA3ParentFrame
    local bounds = parent and parent.MSUFNormalOutlineBounds
    if region._msufA3LayoutHost and bounds and bounds.pixelSize then
        local parentScale = bounds.effectiveScale
        if not parentScale or parentScale == scale then return bounds.pixelSize end
        return bounds.pixelSize * parentScale / scale
    end
    local pixel = GetPhysicalPixelSize(region)
    return pixel > 0 and pixel or nil
end

local function GridValue(value, pixel, minimum)
    if not pixel then return value end
    return math.max(minimum or 0, math.floor(value / pixel + 0.5)) * pixel
end

local function GridGap(value, pixel)
    if not pixel or value == 0 then return value end
    local magnitude = GridValue(math.abs(value), pixel, 1)
    return value < 0 and -magnitude or magnitude
end

-- A horizontal layout with one cell per row is also a single column.
-- Let the native flow count occupied cells before it wraps at Max.
local function PriorityColumn(lane)
    return lane.verticalGrowth or lane.cols == 1 and lane.max > 1
end

MSUF.Auras3RuntimeFactories = MSUF.Auras3RuntimeFactories or {}
local function PaintDurationBarColor(A3, Clamp01, bar, lane)
    if not bar then return end
    local r, g, b
    local inputs = lane and lane._msufA3NativeVisualInputs
    if inputs then
        r, g, b = inputs.durationColor[1], inputs.durationColor[2], inputs.durationColor[3]
    else
        r, g, b = A3.GetDurationBarColor()
    end
    if bar.SetStatusBarColor then
        bar:SetStatusBarColor(Clamp01(r, 1), Clamp01(g, 1), Clamp01(b, 1), 0.95)
    end
end

local type = type

-- Container-level layout application on the PTR 7 (12.1) flow layout API
-- (SetFlowLayout{AnchorPoint,GrowthDirection,MaximumLineSize}; the pre-PTR7
-- SetAuraLayout* setters no longer exist and their fallback has been removed).
-- AnchorUtil.FlowDirection values are the same +/-1 signs MSUF already
-- computes (Right/Up = 1, Left/Down = -1), so growth maps 1:1. Vertical lanes
-- pass a one-icon maximumLineSize, which is the native way to force a column:
-- every icon wraps to a new line and lines stack along the vertical growth
-- direction. Only ever called from the signature-guarded geometry cold path.
local function SetFlowPadding(container, padding)
    if type(container.SetFlowLayoutPadding) == "function" then
        container:SetFlowLayoutPadding(padding, padding, padding, padding)
    end
end

local function ApplyContainerFlowLayout(container, anchorPoint, xSign, ySign, lineSize, padding)
    local flowDir = AnchorUtil and AnchorUtil.FlowDirection
    container:SetFlowLayoutAnchorPoint(anchorPoint)
    container:SetFlowLayoutGrowthDirection(
        flowDir and (xSign >= 0 and flowDir.Right or flowDir.Left) or xSign,
        flowDir and (ySign >= 0 and flowDir.Up or flowDir.Down) or ySign)
    container:SetFlowLayoutMaximumLineSize(lineSize)
    SetFlowPadding(container, padding or 0)
end

MSUF.Auras3RuntimeFactories.ButtonVisuals = function(addonName, MSUF, A3, UF, ExportPublic, dependencies)
local Runtime = A3.Runtime
local ButtonVisuals = Runtime.ButtonVisuals
local SpellIndicatorsRuntime = A3.SpellIndicators
local math_floor = math.floor
local math_max = math.max
local math_min = math.min
local tonumber = tonumber
local ApplyAuraIconZoom = dependencies.ConfigValues.ApplyAuraIconZoom
local ApplyFont = dependencies.DurationText.ApplyFont
A3.ApplyAuraBarFont = ApplyFont
local BuildAuraDurationStyle = dependencies.DurationText.BuildAuraDurationStyle
local Clamp01 = dependencies.Platform.Clamp01
local CreateFrame = dependencies.Platform.CreateFrame
local DEFAULT_SHARED = dependencies.Schema.DEFAULT_SHARED
local DS = dependencies.Appearance.DS
local FrameLayers = dependencies.Platform.FrameLayers
local GetAuraBorderOptions = dependencies.ConfigValues.GetAuraBorderOptions
local ManagedLaneFrameLevel = dependencies.CustomConfig.ManagedLaneFrameLevel
local PlaceCooldownText = dependencies.DurationText.PlaceCooldownText
local PlaceStackText = dependencies.DurationText.PlaceStackText
local ResolveFrameStrata = dependencies.Platform.ResolveFrameStrata
local ResolveLaneParentFrame = dependencies.CustomConfig.ResolveLaneParentFrame
local Shape = dependencies.Appearance.Shape
local SyncFrameStrata = dependencies.Platform.SyncFrameStrata
local ValidateNativeAuraButtonContract = dependencies.NativeContract.ValidateNativeAuraButtonContract

local _durationTextOptions = { zeroDurationText = "", expiredText = "" }
local _durationTextBindingOptions = {}
local _durationBarOptions = {}
local _applicationCountOptions = {}
local _auraSymbolOptions = { showWhenHarmful = true, showWhenHelpful = false }

-- Native flow positions sealed buttons without resizing them. Keep their original
-- shape and round a cell outward only on an axis where the overlay would cross it.
-- Both growth directions must fit.
local function GridMetrics(lane, pixel, defaults)
    local size = lane.size or (defaults and defaults.iconSize) or 1
    local spacing = lane.spacing or (defaults and defaults.spacing) or 0
    local w, h = lane.buttonWidth or size, lane.buttonHeight or size
    local width, height = GridValue(w, pixel, 1), GridValue(h, pixel, 1)
    if pixel and lane.showDurationBar and not lane.auraBarFill and (width < w or height < h) then
        local fill, x, y = A3.MockAuraPainter.DurationBarMetrics(w, h, lane.durationBarHeight)
        if width + 1e-6 < w - x then width = width + pixel end
        if height + 1e-6 < math_max(y + fill, h - y) then height = height + pixel end
    end
    return width, height, GridGap(spacing, pixel)
end

-- Compiled icon flows carry the actual occupied grid. Quantize at runtime scale
-- first, then zoom the cells, gaps and padding before computing the footprint.
local function OverlayGrid(lane, pixel, zoom)
    local step = pixel * (zoom or 1)
    local w, h, gap = GridMetrics(lane, step, DEFAULT_SHARED)
    local pad = GridValue(lane.padding or 0, step)
    if step ~= pixel then
        w, h = GridValue(w, pixel, 1), GridValue(h, pixel, 1)
        gap, pad = GridGap(gap, pixel), GridValue(pad, pixel)
    end
    return w, h, pad, gap, lane.cols * w + (lane.cols - 1) * gap + 2 * pad,
        lane.rows * h + (lane.rows - 1) * gap + 2 * pad
end

local function LayoutButton(button, lane, index, pixel)
    local n = index - 1
    local perRow = math_max(lane.perRow or 1, 1)
    local major = n % perRow
    local minor = math_floor(n / perRow)
    local col, row
    if lane.verticalGrowth then
        col, row = 0, n
    else
        col, row = major, minor
    end
    local width = lane.buttonWidth or lane.size
    local height = lane.buttonHeight or lane.size
    local stepX = lane.stepX or lane.step or width or 1
    local stepY = lane.stepY or lane.step or height or 1
    if pixel and width and height then
        if dependencies.Platform.UsesOverlayGrid(lane) then
            local gap
            width, height, gap = GridMetrics(lane, pixel, DEFAULT_SHARED)
            stepX, stepY = width + gap, height + gap
        else
            -- Raw workbench and portrait samples carry explicit axis pitches.
            local w, h = GridValue(width, pixel, 1), GridValue(height, pixel, 1)
            stepX, stepY = w + GridGap(stepX - width, pixel), h + GridGap(stepY - height, pixel)
            width, height = w, h
        end
    end
    local x = col * stepX * (lane.xSign or 1)
    local y = row * stepY * (lane.ySign or -1)
    button:ClearAllPoints()
    local parent = button:GetParent()
    button:SetPoint(lane.initialAnchor or "TOPLEFT", parent, lane.initialAnchor or "TOPLEFT", x, y)
    button:SetSize(width, height)
    return width, height
end

local function LayoutAuraBorder(button, border, lane, useNativeAtlas)
    local size = tonumber(lane and lane.size) or DEFAULT_SHARED.iconSize
    local width = tonumber(lane and (lane.buttonWidth or lane.size)) or DEFAULT_SHARED.iconSize
    local height = tonumber(lane and (lane.buttonHeight or lane.size)) or DEFAULT_SHARED.iconSize
    local shapedPad = math_max(1, math_floor((size / 24) + 0.5))
    local padX = useNativeAtlas == true and A3.NativeAuraDispelBorderPadding(width) or shapedPad
    local padY = useNativeAtlas == true and A3.NativeAuraDispelBorderPadding(height) or shapedPad
    border:ClearAllPoints()
    border:SetPoint("TOPLEFT", button, "TOPLEFT", -padX, padY)
    border:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", padX, -padY)
end

-- The icon style painters (shadow, border ring, shaped rings) and
-- A3.ApplyIconStylePreview are shared with the Classic backend in
-- Auras3/MSUF_Auras3_IconShape.lua.
local ApplyIconStyleShadow = Shape.ApplyIconShadow
local ApplyIconStyleBorder = Shape.ApplyIconBorder

function A3.ApplyAuraDispelPreview(border, icon, size, mode, shape, dispelType, useOverride)
    shape = Shape.Normalize(shape)
    dispelType = DS.defaultColors[dispelType] and dispelType or A3.GetDispelColorPreviewType()
    if not (border and icon and mode ~= nil and mode ~= "OFF") then return false end
    local pad = math_max(1, math_floor(((tonumber(size) or 24) / 24) + 0.5))
    if shape == Shape.RECTANGLE then
        local atlas = (mode == "SYMBOL" and DS.rings or DS.borders)[dispelType]
        if not (atlas and border.SetAtlas) then return false end
        pad = A3.NativeAuraDispelBorderPadding(size)
        border:SetAtlas(atlas, TextureKitConstants and TextureKitConstants.IgnoreAtlasSize)
    else
        local path = A3.AuraShapeBorderPath(shape)
        if not path then return false end
        border:SetTexture(path)
        if border.SetTexCoord then border:SetTexCoord(0, 1, 0, 1) end
    end
    border:ClearAllPoints()
    border:SetPoint("TOPLEFT", icon, "TOPLEFT", -pad, pad)
    border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", pad, -pad)
    A3.SetDispelVertexColor(border, dispelType, useOverride, 1)
    border:Show()
    return true
end

local function LayoutDurationBar(button, bar, lane, width, cellHeight)
    if not (button and bar and lane) then return end
    local size = lane.size or DEFAULT_SHARED.iconSize
    cellHeight = cellHeight or lane.buttonHeight or size
    local height, x, y = A3.MockAuraPainter.DurationBarMetrics(width or lane.buttonWidth or size, cellHeight, lane.durationBarHeight)
    -- Anchor a saturated overlay to the opposite edge of the resolved cell.
    local fills = height + y >= cellHeight
    bar:ClearAllPoints()
    if not fills then bar:SetHeight(height) end
    if lane.durationBarPosition == "TOP" then
        bar:SetPoint("TOPLEFT", button, "TOPLEFT", x, -y)
        if fills then bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -x, 0)
        else bar:SetPoint("TOPRIGHT", button, "TOPRIGHT", -x, -y) end
    else
        bar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", x, y)
        if fills then bar:SetPoint("TOPRIGHT", button, "TOPRIGHT", -x, 0)
        else bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -x, y) end
    end
end

local function ResolveDurationBarOptions(lane)
    local enum = Enum
    local interpolation = enum and enum.StatusBarInterpolation
    local direction = enum and enum.StatusBarTimerDirection
    if lane and lane.durationBarSmooth == true and interpolation and interpolation.ExponentialEaseOut ~= nil then
        _durationBarOptions.interpolation = interpolation.ExponentialEaseOut
    else
        _durationBarOptions.interpolation = interpolation and interpolation.Immediate or nil
    end
    if lane and lane.durationBarDirection == "ELAPSED" then
        _durationBarOptions.direction = direction and direction.ElapsedTime or nil
    else
        _durationBarOptions.direction = direction and direction.RemainingTime or nil
    end
    return _durationBarOptions
end

local function ApplyDurationBarColor(bar, lane) return PaintDurationBarColor(A3, Clamp01, bar, lane) end

-- One CustomAuraContainer owns every compatible group-frame display for a unit:
-- fixed Spell/Dispel AuraSlots, every one-icon lane as another AuraSlot, and at
-- most one flowing AuraGroup. Live group frames are the only exception: their
-- identity-dependent helpful displays must fail closed while UnitCanAssist is
-- false, while ordinary token-only Buffs/Debuffs must remain visible. Keep
local function UsesPortraitHolderSurface(button, lane, index)
    if not (lane and lane.portraitOverlay == true) then return false end
    local slotIndex = index or (button and button._msufA3LaneIndex)
    return slotIndex == 1 and ((lane.max or 1) <= 1 or lane.customPriority == true)
end

local function EnsureAuraTextOverlay(button, lane)
    if not button then return nil end
    local visualOwner = button._msufA3SpellIndicatorVisualHost or button
    local overlay = button._msufA3TextOverlay
    if not overlay or (overlay.GetParent and overlay:GetParent() ~= visualOwner) then
        if overlay then overlay:Hide() end
        overlay = PixelLayoutRegion(CreateFrame("Frame", nil, visualOwner))
        overlay._msufA3TextOverlay = true
        if overlay.EnableMouse then overlay:EnableMouse(false) end
        button._msufA3TextOverlay = overlay
    end
    -- Inbound duration regions must remain descendants of the native
    -- AuraButton (Blizzard_AuraContainerUtil validates this before applying
    -- secret aspects). For portrait mode the child frame is nevertheless
    -- levelled against the final portrait holder, so a later portrait frame
    -- level cannot strand text/swipe underneath its border. Retain the proven
    -- full-holder surface only when slot 1 cannot slide to another flow slot
    -- (single-icon or priority slot 1); multi-icon flowing portraits stay
    -- button-local so recycled buttons cannot overlap or clip after churn.
    local anchor = visualOwner
    local level = visualOwner.GetFrameLevel and (visualOwner:GetFrameLevel() or 0) or 0
    if lane and lane.portraitOverlay == true then
        overlay._msufA3PortraitDurationSurface = true
        local holder = button._msufA3ParentFrame
        if holder and holder.GetFrameLevel then
            level = math_max(level, holder:GetFrameLevel() or 0)
        end
        if UsesPortraitHolderSurface(button, lane) then anchor = holder or button end
    end
    overlay:ClearAllPoints()
    overlay:SetAllPoints(anchor)
    if overlay.SetFrameLevel then
        overlay:SetFrameLevel(level + (FrameLayers.AURA_TEXT_LEVEL_OFFSET or 8))
    end
    overlay:Show()
    return overlay
end

function ButtonVisuals.AuraCooldownAnchorAndLevel(button, lane)
    local anchor = button and (button._msufA3SpellIndicatorVisualHost or button)
    local level = anchor and anchor.GetFrameLevel and (anchor:GetFrameLevel() or 0) or 0
    if lane and lane.portraitOverlay == true then
        local holder = button and button._msufA3ParentFrame
        if holder and holder.GetFrameLevel then
            level = math_max(level, holder:GetFrameLevel() or 0)
        end
        if UsesPortraitHolderSurface(button, lane) then anchor = holder or button end
    end
    return anchor, level + (FrameLayers.AURA_COOLDOWN_LEVEL_OFFSET or 4)
end

local function FlowPixelMetrics(container, lane)
    local pixel = GridPixel(container)
    local rawPadding = lane.padding or 0
    if lane.combinedAuraBarFlow then return nil, GridValue(rawPadding, pixel) end
    if pixel and dependencies.Platform.UsesOverlayGrid(lane) then
        local _, _, pad, _, hostW, hostH = OverlayGrid(lane, pixel)
        local extent = lane.customPriority and PriorityColumn(lane) and hostH or hostW
        return extent - 2 * pad + pixel * 0.125, pad, hostW, hostH
    end
    if lane.customPriority and PriorityColumn(lane) then
        local _, height, spacing = GridMetrics(lane, pixel, DEFAULT_SHARED)
        return lane.max * (height + spacing) - spacing + (pixel or 1) * 0.125, GridValue(rawPadding, pixel)
    end
    local rawWidth = lane.buttonWidth or lane.size or 1
    local limit = lane.verticalGrowth and rawWidth or ((lane.width or rawWidth) - 2 * rawPadding)
    if pixel and limit > 0 then
        rawWidth = lane.buttonWidth or lane.size or DEFAULT_SHARED.iconSize
        local rawSpacing = lane.spacing or DEFAULT_SHARED.spacing
        local width, _, spacing = GridMetrics(lane, pixel, DEFAULT_SHARED)
        if rawWidth + rawSpacing > 0 and width + spacing > 0 then
            -- Preserve the old capacity at an exact wrap boundary.
            local cells = math.max(1, math.floor((limit + rawSpacing) / (rawWidth + rawSpacing) + 1e-6))
            limit = cells * width + (cells - 1) * spacing + pixel * 0.125
        end
    end
    return limit, GridValue(rawPadding, pixel)
end

function ButtonVisuals.SyncPixelFlow(container, lane)
    local limit, padding, width, height = FlowPixelMetrics(container, lane)
    local host = container._msufA3LayoutHost
    if width and host then dependencies.Platform.SizeLaneHost(host, width, height) end
    container:SetFlowLayoutMaximumLineSize(limit)
    SetFlowPadding(container, padding)
end

local function SyncContainerGeometry(container, lane, parentFrame, forceGeometry, preserveAlpha)
    if not (container and lane) then return false end
    parentFrame = ResolveLaneParentFrame(parentFrame, lane)
    forceGeometry = forceGeometry == true or container._msufA3ForceManagedAuraGeometry == true
    parentFrame = parentFrame or container._msufA3ParentFrame or container:GetParent()
    container._msufA3NativeLaneConfig = lane
    container._msufA3ParentFrame = parentFrame
    local layoutHost = container._msufA3LayoutHost
    -- Geometry depends only on the lane's layout signature (size/spacing/anchor/
    -- offsets/level/strata/growth/visual gen) and the parent frame. Content-only
    -- refreshes -- swaps, identity, UNIT_AURA -- reuse the same lane, so skip the
    -- container resize + per-button re-layout when nothing geometric changed. A
    -- changed icon count or filter alters the tracking signature instead, which
    -- recreates the container, so a stale skip here is not possible. Everything
    -- below this guard is cold: the combat swap path pays exactly these
    -- compares and zero widget calls.
    local sig = lane._msufA3LayoutSignature
    if forceGeometry ~= true
        and sig ~= nil and container._msufA3GeomSig == sig and container._msufA3GeomParent == parentFrame then
        return true
    end
    container._msufA3GeomSig = sig
    container._msufA3GeomParent = parentFrame
    local resolvedStrata
    if parentFrame then
        resolvedStrata = ResolveFrameStrata(parentFrame, lane.strata)
        -- Strata is written on BOTH the host and the container: the intrinsic
        -- may carry an explicit strata of its own (explicit strata breaks
        -- parent inheritance entirely), so relying on host inheritance parked
        -- the whole chain on the wrong strata and every LOW element covered
        -- the icons regardless of frame levels. Container writes stick on
        -- PTR 7 (probe-verified) and land pre-seal on fresh containers.
        -- lane.strata is part of the layout signature, so this cold block
        -- re-runs exactly when it can change.
        if layoutHost then
            SyncFrameStrata(layoutHost, resolvedStrata)
        end
        SyncFrameStrata(container, resolvedStrata)
    end
    -- 12.1 moved anchor/growth/wrapping to container-level setters, and PTR 7
    -- renamed them again (SetAuraLayout* -> SetFlowLayout*). ApplyContainerFlowLayout
    -- feature-detects and applies whichever the live client exposes. Keeping this
    -- in the signature-guarded cold path stops Blizzard's ApplyLayout from
    -- restoring its TOPLEFT/right/down defaults after aura assignment churn.
    -- A one-icon native row/line is the secret-safe vertical layout primitive;
    -- horizontal lanes retain their configured full row width.
    local initialAnchor = lane.initialAnchor or "TOPLEFT"
    -- maximumLineSize measures CONTENT extent; the host box (lane.width/height)
    -- already includes 2*padding, so strip it back out for the line limit.
    -- A priority column is one line of Max icons, so what follows its last place can leave the screen.
    local column = lane.customPriority and PriorityColumn(lane)
    if lane.combinedAuraBarFlow or column then
        local axis = AnchorUtil.FlowLayoutAxis
        container:SetFlowLayoutAxis((column or lane.verticalGrowth) and axis.Vertical or axis.Horizontal)
    end
    if layoutHost and parentFrame and parentFrame.MSUFSpec and not parentFrame.MSUFNormalOutlineBounds
        and dependencies.Platform.OutlineIconLane(lane) and not dependencies.Platform.InCombat() then
        UF.GetNormalOutlineBounds(parentFrame)
    end
    local lineSize, padding, hostW, hostH = FlowPixelMetrics(container, lane)
    ApplyContainerFlowLayout(container, initialAnchor, lane.xSign or 1, lane.ySign or -1, lineSize, padding)
    container.createdButtons = lane.max
    container:SetSize(lane.buttonWidth or lane.size or 1, lane.buttonHeight or lane.size or 1)
    if parentFrame and layoutHost then
        -- A portrait lane can be born before the Portrait element created its
        -- holder (parent then fell back to the unit frame). Snap the host over
        -- when the resolved parent changes; the geom-parent guard above
        -- re-runs this block exactly then.
        local visualParent = parentFrame._msufHealthVisualRoot or parentFrame
        if lane.portraitOverlay == true and layoutHost.GetParent
            and layoutHost:GetParent() ~= visualParent and layoutHost.SetParent then
            layoutHost:SetParent(visualParent)
        end
        layoutHost._msufA3FlowContainer = container
        dependencies.Platform.BindLaneHost(layoutHost, parentFrame, lane, nil, forceGeometry, hostW, hostH)
        -- Anchor the sealed container to its host once; growth-direction
        -- changes alter the tracking signature and recreate the container, so
        -- this never needs to re-anchor a live (sealed) container.
        if container._msufA3HostAnchor ~= initialAnchor then
            container:ClearAllPoints()
            container:SetPoint(initialAnchor, layoutHost, initialAnchor, 0, 0)
            container._msufA3HostAnchor = initialAnchor
        end
    elseif parentFrame then
        container:ClearAllPoints()
        container:SetPoint(lane.anchor, parentFrame, lane.anchor, lane.x, lane.y)
    end
    if preserveAlpha ~= true then
        local alpha = lane.alpha or 1
        if alpha ~= 0 and container._msufA3GateAlpha == 0 then
            container._msufA3GateAlpha = nil
        end
        container:SetAlpha(alpha)
    end
    if parentFrame then
        local level = ManagedLaneFrameLevel(parentFrame, lane)
        if layoutHost and layoutHost.SetFrameLevel then
            layoutHost:SetFrameLevel(level)
        end
        -- For flowing AuraGroup lanes the CONTAINER is the layering authority:
        -- its level and strata are written on every geometry sync (writes stick
        -- on PTR 7; fresh containers take them pre-seal). Flow AuraButtons spawn
        -- at container level + 1 and follow; fixed AuraSlots instead use their
        -- own initializeFrame contract below because they share this owner.
        if container.SetFrameLevel then
            container:SetFrameLevel(level)
        end
    end
    container._msufA3ButtonFrameStrata = resolvedStrata
    -- The container level above moves every descendant with it, including the
    -- Pandemic full-frame effect surfaces bound to this lane's AuraButtons. Put
    -- them back on their configured absolute Layer.
    if parentFrame then SpellIndicatorsRuntime.RefreshFrameEffects(parentFrame) end
    if forceGeometry == true then container._msufA3ForceManagedAuraGeometry = nil end
    return true
end

-- PrepareAuraButton runs once per native AuraButton from Blizzard's
-- frame-creation initializeFrame callback (pool fill), never per UNIT_AURA.
-- Its stages live on this table and PrepareAuraButton calls them in the
-- original order, threading the shared values (visual owner, bar-only, icon,
-- icon shape, text overlay, border binding) as plain arguments so no per-call
-- table is ever allocated.
local PrepareStage = {}

function PrepareStage.BindLaneIdentity(button, lane, index)
    ValidateNativeAuraButtonContract(button)
    button._msufA3NativeButton = true
    button._msufA3LaneKind = lane.kind
    button._msufA3LaneIndex = index
    LayoutButton(button, lane, index)
    -- Runtime AuraButtons are click-through except for the normal Player Buff
    -- lane, whose native RightButtonUp cancellation must remain usable. On
    -- 12.1 SetCancelAuraButtons only registers click tokens; it does not enable
    -- the separate click gate, so this explicit true is required. All of this
    -- runs only from Blizzard's frame-creation initializeFrame callback.
    -- A group frame bound to the player is not that lane: its clicks belong to the frame, and the header can hand it to a teammate.
    local cancelablePlayerBuff = lane.group ~= true and lane.unit == "player" and lane.kind == "buff"
    button:SetMouseClickEnabled(cancelablePlayerBuff)
    if cancelablePlayerBuff then
        button:SetCancelAuraButtons("RightButtonUp")
    end
end

-- The button carries the lane opacity in a shared owner and for a Spell Indicator
-- without its own visual host; everywhere else the container or the host does.
function PrepareStage.ApplyOpacity(button, lane, visualOwner)
    local ownsAlpha = lane._msufA3ButtonOwnsAlpha == true
        or lane.spellIndicatorSlot == true and visualOwner == button
    local alpha = ownsAlpha and lane.alpha or 1
    button:SetAlpha(alpha)
    return alpha
end

-- One native AuraSlot owns the secret assignment. Spell Indicator icon
-- art lives on an independently levelled child, so its user Layer remains
-- independent from a full-frame effect without a second aura assignment.
function PrepareStage.ResolveVisualOwner(button, lane)
    local visualOwner = button
    if lane.kind == "spellIndicator" and lane.frameEffect and lane.visual ~= "none" then
        visualOwner = button._msufA3SpellIndicatorVisualHost
        if not visualOwner then
            visualOwner = PixelLayoutRegion(CreateFrame("Frame", nil, button))
            visualOwner:EnableMouse(false)
            button._msufA3SpellIndicatorVisualHost = visualOwner
        end
        visualOwner:ClearAllPoints()
        visualOwner:SetAllPoints(button)
        if visualOwner.SetFrameLevel then
            visualOwner:SetFrameLevel(FrameLayers.ElementLevel and FrameLayers.ElementLevel(lane.layer, 9, 1)
                or ((button:GetFrameLevel() or 0) + 1))
        end
        visualOwner:Show()
    end
    return visualOwner
end

-- Normal aura lanes retain the reference-addon model: their AuraButton
-- inherits the container's strata and remains the sole visual owner. The
-- Spell Indicator exception above is established only in initializeFrame;
-- later secret-backed assignment never needs another hierarchy mutation.
-- Returns barOnly, spellIndicatorBar and the icon texture the shape stage
-- masks (the pre-existing button.Icon, possibly nil, when bar-only).
function PrepareStage.PrepareIcon(button, lane, index, visualOwner, fresh)
    local spellIndicatorBar = lane.kind == "spellIndicator" and lane.visual == "bar"
    local barOnly = spellIndicatorBar
        or (lane.showDurationBar == true and lane.durationBarDisplay == "BAR_ONLY")
    local noIcon = barOnly
        or (lane.kind == "spellIndicator" and (lane.hiddenVisual == true or lane.visual ~= "icon"))
    local icon = button.Icon
    if noIcon then
        if not fresh then button:ClearIcon() end
        if icon then
            icon:SetAlpha(0)
            icon:Hide()
        end
    else
        if not icon then
            -- The portrait itself is ARTWORK sublevel 0. Use the same sublevel
            -- contract as the proven cast-icon overlay; normal aura lanes keep
            -- their existing layer order.
            icon = PixelLayoutRegion(visualOwner:CreateTexture(nil, "ARTWORK", nil, lane.portraitOverlay == true and 1 or 0))
            button.Icon = icon
        elseif lane.portraitOverlay == true and icon.SetDrawLayer then
            icon:SetDrawLayer("ARTWORK", 1)
        end
        icon:ClearAllPoints()
        icon:SetAllPoints(visualOwner)
        ApplyAuraIconZoom(icon, lane)
        icon:SetAlpha(1)
        icon:Show()
        button:SetIcon(icon)
        -- Preserve the original portrait mask only on fixed slot 1 (single-icon
        -- or priority slot 1). Multi-icon flowing portrait buttons recycle by
        -- auraInstanceID, so a screen-space portrait mask would clip them when
        -- they move to a later flow slot. Every button of a one-icon lane shows
        -- in that slot; its text stays on the button, which may be off the screen.
        if UsesPortraitHolderSurface(button, lane, index) or lane.portraitOverlay == true and lane.max == 1 then
            local holder = button._msufA3ParentFrame
            if holder then
                local overlays = holder._msufMaskOverlayIcons
                if not overlays then
                    overlays = setmetatable({}, { __mode = "k" })
                    holder._msufMaskOverlayIcons = overlays
                end
                overlays[icon] = true
            end
            local mask = holder and holder._msufMaskActive == true and holder.mask or nil
            local prev = icon._msufA3PortraitMask
            if prev ~= mask then
                if prev and icon.RemoveMaskTexture then icon:RemoveMaskTexture(prev) end
                if mask and icon.AddMaskTexture then icon:AddMaskTexture(mask) end
                icon._msufA3PortraitMask = mask
            end
        end
    end
    return barOnly, spellIndicatorBar, icon
end

-- Native cooldown swipe. Blizzard's ApplyDurationCooldown drives this from
-- the (secret) aura duration C-side, so there is no addon timer cost.
--
-- Use CooldownFrameTemplate for the actual swipe art, then immediately opt
-- out of countdown numbers, bling, and edge drawing. Created once per button
-- and reused.
function PrepareStage.PrepareCooldownSwipe(button, lane, visualOwner, barOnly, fresh)
    if lane.showCooldownSwipe == true and not barOnly then
        local cooldownAnchor, cooldownLevel = ButtonVisuals.AuraCooldownAnchorAndLevel(button, lane)
        local cooldown = button._msufA3Cooldown
        if not cooldown then
            local cd = PixelLayoutRegion(CreateFrame("Cooldown", nil, visualOwner, "CooldownFrameTemplate"))
            if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
            if cd.SetDrawBling then cd:SetDrawBling(false) end
            if cd.SetDrawEdge then cd:SetDrawEdge(false) end
            button._msufA3Cooldown = cd
            cooldown = cd
        end
        if cooldown then
            cooldown:ClearAllPoints()
            cooldown:SetAllPoints(cooldownAnchor or button)
            if cooldown.SetDrawSwipe then cooldown:SetDrawSwipe(true) end
            if cooldown.SetSwipeColor then cooldown:SetSwipeColor(0, 0, 0, 0.58) end
            if cooldown.SetReverse then cooldown:SetReverse(lane.cooldownSwipeReverse == true) end
            if cooldown.SetFrameLevel then
                cooldown:SetFrameLevel(cooldownLevel)
            end
            cooldown:Show()
            button:SetDurationCooldown(cooldown)
        end
    else
        if not fresh then button:ClearDurationCooldown() end
        if button._msufA3Cooldown then button._msufA3Cooldown:Hide() end
    end
end

-- Masking is stamped once in AuraContainer's initializeFrame callback.
-- Rectangular/default auras take the no-allocation branch and keep the
-- exact pre-shape icon, swipe, and border renderer. Returns the icon shape
-- the border and icon-style stages share.
function PrepareStage.ApplyIconShape(button, lane, visualOwner, barOnly, icon)
    local iconShape = not barOnly and (lane.iconShape or Shape.RECTANGLE) or Shape.RECTANGLE
    A3.ApplyAuraIconShape(visualOwner, iconShape, button._msufA3Cooldown, icon)
    return iconShape
end

function PrepareStage.PrepareDurationBar(button, lane, visualOwner, spellIndicatorBar, sample, fresh)
    local fillTexture
    if lane.showDurationBar == true then
        local bar = button._msufA3DurationBar
        if not bar then
            bar = PixelLayoutRegion(CreateFrame("StatusBar", nil, visualOwner))
            bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(0)
            button._msufA3DurationBar = bar
        end
        if type(bar.SetFrameLevel) == "function" then
            bar:SetFrameLevel((visualOwner:GetFrameLevel() or 0)
                + (FrameLayers.AURA_DURATION_BAR_LEVEL_OFFSET or 2))
        end
        if lane.auraBarFill then
            local painter, appearance = A3.MockAuraPainter, lane.auraBarAppearance
            local dispelType = sample and sample.dispelName
            local inputs = not sample and lane._msufA3NativeVisualInputs or nil
            painter.LayoutAuraBar(bar, visualOwner, lane, dispelType, inputs)
            bar:SetStatusBarColor(painter.AuraBarFillColor(lane, dispelType, inputs))
            local mode = appearance and appearance.fillColorMode
            if not sample and (mode == "AUTO" or mode == "DARK") then fillTexture = bar:GetStatusBarTexture() end
        elseif spellIndicatorBar then
            -- Same proven path as the native Ebon Might bar: the StatusBar is
            -- a descendant of the CustomAuraButton and fills the complete
            -- configured Spell Indicator rectangle. Blizzard's
            -- ApplyDurationBar calls SetTimerDuration(auraDuration, ...) C-side.
            bar:ClearAllPoints()
            bar:SetAllPoints(visualOwner)
            local color = lane.color or {}
            bar:SetStatusBarColor(
                Clamp01(color[1], 0.69),
                Clamp01(color[2], 0.50),
                Clamp01(color[3], 0.88),
                Clamp01(color[4], 1))
        else
            A3.MockAuraPainter.ClearAuraBarDecoration(bar)
            LayoutDurationBar(visualOwner, bar, lane, sample and button._msufSampleWidth, sample and button._msufSampleHeight)
            ApplyDurationBarColor(bar, lane)
        end
        if not lane.auraBarFill and type(bar.SetReverseFill) == "function" then
            bar:SetReverseFill(spellIndicatorBar and lane.durationBarReverseFill == true or false)
        end
        -- Finish every script-side mutation before handing the StatusBar to
        -- Blizzard, which adds secret BarValue ownership during this call.
        bar:Show()
        button:SetDurationBar(bar, ResolveDurationBarOptions(lane))
    else
        if not fresh then button:ClearDurationBar() end
        if button._msufA3DurationBar then button._msufA3DurationBar:Hide() end
    end
    return fillTexture
end

-- Only allocate a child overlay Frame when a child Frame sits above visualOwner
-- (cooldown swipe, duration bar, aura bar, pandemic host, Spell Indicator glow,
-- or portrait holder). Otherwise FontStrings at OVERLAY 6-7 draw directly on
-- visualOwner above every icon, border, skin, gloss, dispel and stealable art.
local function NeedsTextOverlay(lane, barOnly)
    return (lane.showCooldownSwipe == true and not barOnly)
        or lane.showDurationBar == true
        or lane.auraBarFill ~= nil
        or lane.portraitOverlay == true
        or (lane.visual == "icon" and lane.iconEffect == "glow")
        or (lane.pandemicEnabled == true and lane.pandemicVisualEnabled ~= false)
end

-- Cooldown text and stack text share one overlay above the swipe; it exists
-- only while at least one text element is on and a child frame requires it.
function PrepareStage.ResolveTextOverlay(button, lane, visualOwner, barOnly)
    if lane.showCooldownText == true or lane.showStacks == true or lane.auraBarFill then
        if button._msufA3TextOverlay or NeedsTextOverlay(lane, barOnly) then
            return EnsureAuraTextOverlay(button, lane) or visualOwner or button
        end
        return visualOwner or button
    end
    return nil
end

function PrepareStage.PrepareAuraBarIcon(button, lane, overlay)
    local icon = button._msufA3AuraBarIcon
    if lane.auraBarAppearance and lane.auraBarAppearance.iconAnchor then
        if not icon then
            icon = PixelLayoutRegion(overlay:CreateTexture(nil, "ARTWORK"))
            button._msufA3AuraBarIcon = icon
        end
        A3.MockAuraPainter.LayoutAuraBarIcon(icon, overlay, lane)
        button:SetIcon(icon)
    elseif icon then
        icon:Hide()
    end
end

function PrepareStage.PrepareAuraBarName(button, lane, overlay)
    local name = button._msufA3AuraBarName
    if lane.auraBarFill then
        if not name then
            name = PixelLayoutRegion(overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
            button._msufA3AuraBarName = name
        end
        ApplyFont(name, math_min(12, lane.buttonHeight - 2), lane)
        A3.MockAuraPainter.LayoutAuraBarName(name, overlay, lane)
        name:Show()
        button:SetSpellName(name)
    elseif name then
        button:ClearSpellName()
        name:Hide()
    end
end

function PrepareStage.PrepareCooldownText(button, lane, textOverlay, fresh)
    if lane.showCooldownText == true then
        local duration = button.Text or button.DurationText
        local reused = duration ~= nil
        if not duration then
            duration = PixelLayoutRegion(textOverlay:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
            button.Text = duration
        elseif duration.GetParent and duration:GetParent() ~= textOverlay then
            -- PTR 7 seals configured display elements with
            -- ForbiddenAspect.ChangeParent; SetParent would hard-error inside
            -- initializeFrame and kill the lane. Retire the stray element and
            -- rebuild on the overlay instead.
            duration:Hide()
            duration = PixelLayoutRegion(textOverlay:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
            button.Text = duration
            reused = false
        end
        if reused then duration:Hide() end
        ApplyFont(duration, lane.cooldownSize, lane, "countdownText")
        if duration.SetDrawLayer then
            duration:SetDrawLayer("OVERLAY", FrameLayers.AURA_COOLDOWN_TEXT_DRAW_SUBLEVEL or 7)
        end
        PlaceCooldownText(duration, textOverlay, lane)
        duration:Show()
        -- Hand Blizzard a DurationTextBinding template when available (carries
        -- formatter, zero/expired fallbacks and updateInterval in one option so
        -- Blizzard does not run a redundant second SetFormatter); keep the
        -- textFormatter/formatter fallback only when no binding API exists.
        -- Smooth C-side color curves stay OUT until DurationTextBindingColorOptions
        -- is source-verified: no pcall probing in initializeFrame, ever.
        local style = BuildAuraDurationStyle(lane)
        if style and style.binding then
            -- The DurationTextBinding template already carries formatter,
            -- zero/expired text and updateInterval; passing only `binding`
            -- avoids Blizzard's redundant second SetFormatter call per button.
            _durationTextBindingOptions.binding = style.binding
            button:SetDurationText(duration, _durationTextBindingOptions)
            _durationTextBindingOptions.binding = nil
        elseif style then
            _durationTextOptions.textFormatter = style.formatter
            _durationTextOptions.formatter = style.formatter
            _durationTextOptions.updateInterval = style.updateInterval
            button:SetDurationText(duration, _durationTextOptions)
            _durationTextOptions.textFormatter = nil
            _durationTextOptions.formatter = nil
            _durationTextOptions.updateInterval = nil
        else
            button:SetDurationText(duration, _durationTextOptions)
        end
    else
        if not fresh then button:ClearDurationText() end
        local duration = button.Text or button.DurationText
        if duration then duration:Hide() end
    end
end

-- Blizzard leaves the count of a single application empty. A Number indicator has nothing else to show, so its
-- formatter prints that one too, and 1 for a buff that cannot stack (the client reports 0 applications).
local _numberCountOptions
local function NumberCountOptions()
    if not _numberCountOptions then
        local formatter = C_StringUtil.CreateNumericRuleFormatter()
        formatter:SetBreakpoints({ { threshold = 0, step = 1, min = 1, format = "%d" } })
        _numberCountOptions = { formatter = formatter }
    end
    return _numberCountOptions
end

function PrepareStage.PrepareStackText(button, lane, textOverlay, fresh)
    if lane.showStacks == true then
        local count = button._msufA3ApplicationCount or button.Count or button.ApplicationCount
        local reused = count ~= nil
        if not count then
            count = PixelLayoutRegion(textOverlay:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
            button._msufA3ApplicationCount = count
        elseif count.GetParent and count:GetParent() ~= textOverlay then
            -- Same ChangeParent seal as the duration text above.
            count:Hide()
            count = PixelLayoutRegion(textOverlay:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
            button._msufA3ApplicationCount = count
            reused = false
        end
        button.Count = count
        if reused then count:Hide() end
        ApplyFont(count, lane.stackSize, lane, "stackText")
        if count.SetDrawLayer then
            count:SetDrawLayer("OVERLAY", FrameLayers.AURA_STACK_DRAW_SUBLEVEL or 6)
        end
        PlaceStackText(count, textOverlay, lane)
        count:Show()
        local options = _applicationCountOptions
        if lane.visual == "number" then
            count:SetTextColor(lane.color[1], lane.color[2], lane.color[3], lane.color[4])
            options = NumberCountOptions()
        end
        button:SetApplicationCount(count, options)
    else
        if not fresh then button:ClearApplicationCount() end
        local count = button._msufA3ApplicationCount or button.Count or button.ApplicationCount
        if count then count:Hide() end
    end
end

-- Returns whether a dispel-type border was bound; the aura symbol needs one.
function PrepareStage.PrepareAuraBorder(button, lane, visualOwner, barOnly, iconShape, fresh)
    local auraBorderBound = false
    if lane.showAuraBorder == true and not barOnly then
        local border = button._msufA3AuraBorder or button.AuraBorder or button.Border
        if not border then
            border = PixelLayoutRegion(visualOwner:CreateTexture(nil, "OVERLAY"))
        end
        local shapedDispel = iconShape ~= Shape.RECTANGLE and A3.AuraShapeBorderPath(iconShape) or nil
        LayoutAuraBorder(visualOwner, border, lane, shapedDispel == nil)
        if shapedDispel then
            border:SetTexture(shapedDispel)
            if border.SetTexCoord then border:SetTexCoord(0, 1, 0, 1) end
        end
        button._msufA3AuraBorder = border
        if not fresh then button:ClearDispelTypeTextures() end
        button:AddDispelTypeTexture(border, GetAuraBorderOptions(lane.showAuraSymbol, shapedDispel ~= nil, lane._msufA3NativeVisualInputs))
        auraBorderBound = true
    else
        if not fresh then button:ClearDispelTypeTextures() end
        if button._msufA3AuraBorder and button._msufA3AuraBorder.Hide then button._msufA3AuraBorder:Hide() end
    end
    return auraBorderBound
end

-- PTR 8 stealable filtering stays entirely inside Blizzard's native
-- AuraButton. The helpful button receives one display texture and no MSUF
-- aura-data reads, events, polling, or per-frame work.
function PrepareStage.PrepareStealableMarker(button, lane, visualOwner, barOnly)
    if lane.showStealableMarker == true and not barOnly then
        local marker = button._msufA3StealableMarker
        if not marker then
            marker = PixelLayoutRegion(visualOwner:CreateTexture(nil, "OVERLAY", nil, 5))
            button._msufA3StealableMarker = marker
        end
        marker:ClearAllPoints()
        if lane.stealableStyle == "ICON" then
            local markerSize = math_max(7, math_floor((lane.size or 24) * 0.42 + 0.5))
            marker:SetSize(markerSize, markerSize)
            marker:SetPoint("TOPLEFT", visualOwner, "TOPLEFT", 1, -1)
        else
            LayoutAuraBorder(visualOwner, marker, lane, true)
        end
        button:AddDispelTypeTexture(marker, A3.GetStealableTextureOptions(lane.stealableStyle))
    elseif button._msufA3StealableMarker then
        button._msufA3StealableMarker:Hide()
    end
end

function PrepareStage.PrepareAuraSymbol(button, lane, visualOwner, barOnly, auraBorderBound, fresh)
    if lane.showAuraSymbol == true and auraBorderBound == true and not barOnly then
        local symbol = button._msufA3AuraSymbol or button.AuraSymbol or button.Symbol
        if not symbol then
            symbol = PixelLayoutRegion(visualOwner:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
        end
        button._msufA3AuraSymbol = symbol
        button.Symbol = symbol
        symbol:ClearAllPoints()
        symbol:SetPoint("BOTTOMRIGHT", visualOwner, "BOTTOMRIGHT", -1, 1)
        symbol:SetJustifyH("RIGHT")
        symbol:SetJustifyV("BOTTOM")
        ApplyFont(symbol, math_min(lane.stackSize or DEFAULT_SHARED.stackTextSize, 14), lane)
        button:SetDispelTypeText(symbol, _auraSymbolOptions)
    else
        if not fresh then button:ClearDispelTypeText() end
        if button._msufA3AuraSymbol and button._msufA3AuraSymbol.Hide then button._msufA3AuraSymbol:Hide() end
    end
end

-- Shared icon style: border ring + soft drop shadow. All regions are
-- button-owned textures created once here (initializeFrame); layer stack:
-- BACKGROUND(-7) shadow < BORDER(-1) ring < ARTWORK icon < OVERLAY dispel
-- border, so the dispel-type border overdraws the static ring for typed
-- debuffs. Scopes that opted out arrive with ICON_STYLE_OFF and take the
-- hide branches inside the two helpers.
function PrepareStage.ApplyIconStyle(lane, visualOwner, barOnly, iconShape)
    local style
    if not barOnly then style = lane.iconStyle end
    local size = lane.size or 0
    ApplyIconStyleShadow(visualOwner, style, size, iconShape)
    ApplyIconStyleBorder(visualOwner, style, size, iconShape)
end

-- Once a compile produced a skin (Auras3/MSUF_Auras3_IconSkins.lua), the stage
-- paints through the skin-aware painter: a skin on ARTWORK 5-7, under the
-- OVERLAY dispel border, replaces ring and shadow. initializeFrame also runs in
-- combat when a pool grows and paints the same look then.
local function ApplyIconStyleSkinned(lane, visualOwner, barOnly, iconShape)
    local style
    if not barOnly then style = lane.iconStyle end
    A3.ApplyIconStylePreview(visualOwner, style, lane.size or 0, iconShape, lane.buttonHeight or lane.size,
        lane.buttonWidth or lane.size)
end
local function UseSkinnedIconStyle() PrepareStage.ApplyIconStyle = ApplyIconStyleSkinned end
-- Auras3/MSUF_Auras3_IconShape.lua (nil only in partial test loads).
if Shape.OnSkinsLive then Shape.OnSkinsLive(UseSkinnedIconStyle) end

function PrepareStage.BindPandemicAndTooltip(button, lane)
    -- AddPandemicRegion controls only the host's secret Shown aspect. Every
    -- child texture is static and was configured once at creation above.
    A3.BindPandemicRegion(button, lane)

    -- PTR 7 aura tooltips are native. Their lane switch is the complete
    -- visibility authority; global Unitframe visibility modes never override
    -- it. Only the compatible cursor placement and tooltip look are shared.
    local wantTooltip = lane.showTooltip ~= false
    button:SetMouseMotionEnabled(wantTooltip)
    if wantTooltip and type(button.SetTooltipAnchorPoint) == "function" then
        button:SetTooltipAnchorPoint(lane.auraTooltipAnchor or "ANCHOR_BOTTOMRIGHT")
        if type(button.SetHideTooltipInCombat) == "function" then
            button:SetHideTooltipInCombat(false)
        end
    end
end

function PrepareStage.BindAppearanceAnimation(button, lane, barOnly, alpha)
    if not (lane.animateAppearance and not barOnly and not lane.auraBarFill and not lane.hiddenVisual
        and button.AddAuraShownAnimation and button.CreateAnimationGroup) then return end
    local group = button:CreateAnimationGroup()
    if not lane.portraitOverlay and not lane.spellIndicatorSlot then
        local x = lane.verticalGrowth and 0 or 6 * lane.xSign
        local y = lane.verticalGrowth and 6 * lane.ySign or 0
        local start = group:CreateAnimation("Translation")
        start:SetOffset(x, y)
        start:SetDuration(.001)
        start:SetOrder(1)
        local slide = group:CreateAnimation("Translation")
        slide:SetOffset(-x, -y)
        slide:SetDuration(.18)
        slide:SetOrder(2)
        slide:SetSmoothing("OUT")
    end
    local fade = group:CreateAnimation("Alpha")
    -- An Alpha animation replaces the button's own alpha while it runs.
    fade:SetFromAlpha(0)
    fade:SetToAlpha(alpha)
    fade:SetDuration(.18)
    fade:SetOrder(2)
    fade:SetSmoothing("OUT")
    -- Configure the whole group before native adoption. Blizzard owns playback
    -- and the button's restricted anchors never enter the animation inputs.
    button:AddAuraShownAnimation(group)
end

local function PrepareAuraButton(button, lane, index)
    local fresh = button._msufA3Prepared ~= true
    lane._msufA3NativeVisualInputs = lane._msufA3NativeVisualInputs or A3.GetNativeVisualInputs()
    PixelLayoutRegion(button)
    PrepareStage.BindLaneIdentity(button, lane, index)
    local visualOwner = PrepareStage.ResolveVisualOwner(button, lane)
    local alpha = PrepareStage.ApplyOpacity(button, lane, visualOwner)
    local barOnly, spellIndicatorBar, icon = PrepareStage.PrepareIcon(button, lane, index, visualOwner, fresh)
    PrepareStage.PrepareCooldownSwipe(button, lane, visualOwner, barOnly, fresh)
    local iconShape = PrepareStage.ApplyIconShape(button, lane, visualOwner, barOnly, icon)
    local fillTexture = PrepareStage.PrepareDurationBar(button, lane, visualOwner, spellIndicatorBar, nil, fresh)
    local textOverlay = PrepareStage.ResolveTextOverlay(button, lane, visualOwner, barOnly)
    if lane.auraBarFill then
        PrepareStage.PrepareAuraBarIcon(button, lane, textOverlay)
        PrepareStage.PrepareAuraBarName(button, lane, textOverlay)
    end
    PrepareStage.PrepareCooldownText(button, lane, textOverlay, fresh)
    PrepareStage.PrepareStackText(button, lane, textOverlay, fresh)
    local auraBorderBound = PrepareStage.PrepareAuraBorder(button, lane, visualOwner, barOnly, iconShape, fresh)
    if lane.auraBarFill then A3.MockAuraPainter.BindAuraBarTints(button, button._msufA3DurationBar, lane, fillTexture) end
    PrepareStage.PrepareStealableMarker(button, lane, visualOwner, barOnly)
    PrepareStage.PrepareAuraSymbol(button, lane, visualOwner, barOnly, auraBorderBound, fresh)
    PrepareStage.ApplyIconStyle(lane, visualOwner, barOnly, iconShape)
    PrepareStage.BindPandemicAndTooltip(button, lane)
    PrepareStage.BindAppearanceAnimation(button, lane, barOnly, alpha)
    button._msufA3Prepared = true
    button._msufA3LaneLayoutSignature = lane._msufA3LayoutSignature
end

function ButtonVisuals.PaintSample(button, lane, index, sample)
    button:SetSample(sample)
    lane._msufA3NativeVisualInputs = A3.GetNativeVisualInputs()
    local visualOwner = PrepareStage.ResolveVisualOwner(button, lane)
    local barOnly, spellBar, icon = PrepareStage.PrepareIcon(button, lane, index, visualOwner)
    PrepareStage.PrepareCooldownSwipe(button, lane, visualOwner, barOnly)
    local shape = PrepareStage.ApplyIconShape(button, lane, visualOwner, barOnly, icon)
    sample.shape = shape
    PrepareStage.PrepareDurationBar(button, lane, visualOwner, spellBar, sample)
    local overlay = PrepareStage.ResolveTextOverlay(button, lane, visualOwner, barOnly)
    PrepareStage.PrepareAuraBarIcon(button, lane, overlay)
    PrepareStage.PrepareAuraBarName(button, lane, overlay)
    PrepareStage.PrepareCooldownText(button, lane, overlay)
    PrepareStage.PrepareStackText(button, lane, overlay)
    local border = PrepareStage.PrepareAuraBorder(button, lane, visualOwner, barOnly, shape)
    PrepareStage.PrepareAuraSymbol(button, lane, visualOwner, barOnly, border)
    PrepareStage.ApplyIconStyle(lane, visualOwner, barOnly, shape)
    if A3.ApplyPandemicVisual then A3.ApplyPandemicVisual(button, lane, sample.pandemic == true) end
    button:Show()
end
function ButtonVisuals.LayoutSample(button, lane, index, refit)
    local width, height = LayoutButton(button, lane, index, GridPixel(button))
    if lane.showDurationBar and not lane.auraBarFill then
        button._msufSampleWidth, button._msufSampleHeight = width, height
        if refit then LayoutDurationBar(button, button._msufA3DurationBar, lane, width, height) end
    end
end
ButtonVisuals.GridPixel = GridPixel
ButtonVisuals.GridMetrics = GridMetrics
ButtonVisuals.OverlayGrid = OverlayGrid
ButtonVisuals.PriorityColumn = PriorityColumn
ButtonVisuals.PrepareAuraButton = PrepareAuraButton
ButtonVisuals.SyncContainerGeometry = SyncContainerGeometry
return ButtonVisuals
end
