-- Auras3 runtime: DispelVisuals.
-- Dispel/Purge sensor art and thickness on square and rounded frames. Build every region and mask before AddDispelTypeTexture transfers native ownership.
-- The factory runs once at addon load; dependency bindings are local upvalues on live paths.
local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Auras3/Runtime/MSUF_Auras3_Runtime_DispelVisuals.lua")
MSUF.Auras3RuntimeFactories = MSUF.Auras3RuntimeFactories or {}
local function SensorColorOptions(A3, options, inputs)
    local styles = Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
    options.style = styles and styles.PreserveAsset or nil
    return A3.ApplyHarmfulDispelColorOptions(options, inputs)
end

MSUF.Auras3RuntimeFactories.DispelVisuals = function(addonName, MSUF, A3, UF, ExportPublic, dependencies)
local math_max = math.max
local tonumber = tonumber
local type = type
local CreateFrame = dependencies.Platform.CreateFrame
local AURA_SENSOR_BORDER_OPTIONS = dependencies.Appearance.AURA_SENSOR_BORDER_OPTIONS
local AURA_SENSOR_OVERLAY_OPTIONS = dependencies.Appearance.AURA_SENSOR_OVERLAY_OPTIONS
local AuraIconBaseOffset = dependencies.ConfigValues.AuraIconBaseOffset
local Clamp01 = dependencies.Platform.Clamp01
local ClampNumber = dependencies.Platform.ClampNumber
local DISPEL_OVERLAY_EFFECT_OFFSET = dependencies.Platform.DISPEL_OVERLAY_EFFECT_OFFSET
local DS = dependencies.Appearance.DS
local FrameLayers = dependencies.Platform.FrameLayers
local IsGroupFrame = dependencies.ConfigValues.IsGroupFrame
local ResolveFrameStrata = dependencies.Platform.ResolveFrameStrata
local Round = dependencies.Platform.Round
local SyncFrameStrata = dependencies.Platform.SyncFrameStrata
local ValidateNativeAuraButtonContract = dependencies.NativeContract.ValidateNativeAuraButtonContract
local LayoutEdgeStrip = MSUF.BorderStyles.LayoutEdgeStrip

local function DispelSensorTarget(parentFrame, sensor)
    if sensor and sensor.visual == "overlay" and parentFrame then
        local hp = parentFrame.hpBar or parentFrame.Health or parentFrame.health
        if not hp then return nil end
        if sensor.target == "healthFill" then
            return hp.GetStatusBarTexture and hp:GetStatusBarTexture() or nil
        end
        return hp
    end
    return parentFrame
end

local function DispelSensorButtonTarget(parentFrame, sensor)
    if sensor and sensor.visual == "overlay" then
        return parentFrame and (parentFrame.hpBar or parentFrame.Health or parentFrame.health)
    end
    return parentFrame
end

local function DispelSensorFrameLevel(parentFrame, sensor, target)
    local parentLevel = (parentFrame and parentFrame.GetFrameLevel and parentFrame:GetFrameLevel()) or 0
    if sensor and sensor.visual == "overlay" then
        local targetParent = target and target.GetParent and target:GetParent()
        local targetLevel = target and target.GetFrameLevel and target:GetFrameLevel()
            or (targetParent and targetParent.GetFrameLevel and targetParent:GetFrameLevel())
            or parentLevel
        -- Geometry follows the health target, but AUTO/equal-strata ordering is
        -- based on the unit frame so Dispel deterministically wins the shared
        -- health-effect band above every Spell Indicator priority.
        if FrameLayers.FrameElementLevel then return FrameLayers.FrameElementLevel(parentFrame, sensor.layer, 0, 12) end
        return math_max(targetLevel + 1, parentLevel + DISPEL_OVERLAY_EFFECT_OFFSET + (sensor.layer or 0))
    end
    if sensor and (sensor.visual == "corner" or sensor.visual == "symbol") then
        if FrameLayers.FrameElementLevel then return FrameLayers.FrameElementLevel(parentFrame, sensor.layer, 14, 8) end
        return parentLevel + AuraIconBaseOffset(parentFrame) + (sensor.layer or 14)
    end
    if FrameLayers.FrameElementLevel then
        return FrameLayers.FrameElementLevel(parentFrame, sensor and sensor.layer, 14, sensor and sensor.detail or 8)
    end
    return parentLevel + (sensor and sensor.layer or 14)
end

--- Where symbol slot `index` sits relative to the unit frame. TOP mode has a
--- single slot at the configured offset; ALL mode steps each type along the
--- growth axis. Shared by the live button and the menu preview so a dragged
--- position can never mean two different things.
function DS.SlotOffset(sensor, index, previewFrame)
    local x = tonumber(sensor and sensor.x) or 0
    local y = tonumber(sensor and sensor.y) or 0
    local slot = sensor and sensor.slots and sensor.slots[index or 1]
    if slot then
        x = x + (tonumber(slot.x) or 0)
        y = y + (tonumber(slot.y) or 0)
        if previewFrame and slot.pixelLane then
            local zoom = previewFrame._msufBorderPreviewZoom or 1
            local sx, sy = A3.ResolveOutlineLaneOffset(previewFrame, slot.pixelLane, x, y, zoom)
            local width = A3.OutlineLaneMetrics(previewFrame, slot.pixelLane, zoom)
            return sx, sy, width
        end
    end
    return x, y
end

function DS.LayoutButton(button, sensor, parentFrame, index, native)
    local anchors = sensor._msufA3SymbolAnchors
    local proxy = anchors and anchors[index]
    button:ClearAllPoints()
    if proxy then
        button:SetAllPoints(proxy)
    else
        local anchor = sensor.anchor or "TOPRIGHT"
        local x, y, width = DS.SlotOffset(sensor, index, not native and parentFrame)
        local size = width or ClampNumber(sensor.size, 14, 4, 64)
        button:SetSize(size, size)
        button:SetPoint(anchor, parentFrame, anchor, x, y)
    end
    SyncFrameStrata(button, ResolveFrameStrata(parentFrame, sensor.strata))
    if button.SetFrameLevel then button:SetFrameLevel(DispelSensorFrameLevel(parentFrame, sensor, parentFrame)) end
    return true
end

local function LayoutDispelSensorButton(button, sensor, parentFrame, index, native)
    if not (button and sensor and parentFrame) then return false end
    if sensor.visual == "symbol" then
        -- Symbols are the one sensor visual with their own rect: they are a
        -- placed indicator, not a wash over the health bar.
        return DS.LayoutButton(button, sensor, parentFrame, index, native)
    end
    -- The AuraButton owns native assignment/visibility, but its stable geometry
    -- is the health-bar rectangle. The visible region is anchored separately to
    -- the current fill when requested, avoiding a whole-unit-frame fallback.
    local target = DispelSensorButtonTarget(parentFrame, sensor)
    if not target then return false end
    button:ClearAllPoints()
    -- Corner buttons cover the whole target like border/overlay: the single
    -- consolidated button hosts one region per corner, each anchored to the
    -- button rect (== target rect), so per-corner button geometry is gone.
    button:SetAllPoints(target)
    SyncFrameStrata(button, ResolveFrameStrata(parentFrame, sensor.strata))
    if button.SetFrameLevel then button:SetFrameLevel(DispelSensorFrameLevel(parentFrame, sensor, target)) end
    return true
end

local function LayoutDispelSensorOverlay(region, button, sensor, visualTarget)
    if not (region and button and sensor) then return false end
    local style = sensor.style or "FULL"
    local thickness = ClampNumber(sensor.thickness, 3, 1, 32)
    region:ClearAllPoints()
    local target = visualTarget
    if not target then return false end
    LayoutEdgeStrip(region, target, style, thickness)
    return true
end

--- A menu preview's dispel overlay: the frame's strip layout in the preview
--- dispel type's colour (the Classic scan backend publishes its own).
function A3.PaintDispelOverlayPreview(region, target, style, thickness)
    region:ClearAllPoints()
    LayoutEdgeStrip(region, target, style, thickness)
    A3.SetDispelColorTexture(region, A3.GetDispelColorPreviewType(), true, 1)
end

-- MSUF supplies its own sensor art (WHITE8X8 fill / msuf edge texture) and only
-- wants Blizzard to apply the dispel-type color. On PTR 7 that is
-- PreserveAsset; Border/BorderWithIcon would replace the texture with the
-- stock dispel border atlas and reset its vertex color, destroying the
-- overlay/corner visuals.
local function GetSensorOverlayOptions(inputs)
    return SensorColorOptions(A3, AURA_SENSOR_OVERLAY_OPTIONS, inputs)
end

local function GetSensorBorderOptions(inputs)
    return SensorColorOptions(A3, AURA_SENSOR_BORDER_OPTIONS, inputs)
end

--- Symbol sensors let Blizzard pick the artwork, because only Blizzard may look
--- at the aura's dispel type. AddDispelTypeTexture securecopies the options
--- table at bind time, so reusing this one table across buttons is safe.
function DS.Options(style, inputs)
    local styles = Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
    local assets = DS.AssetMap(style, inputs)
    if assets then
        DS.options.style = styles and styles.CustomAsset or nil
        DS.options.customDispelAssetMap = assets
    else
        DS.options.style = styles
            and (style == "BLIZZARD_RING" and styles.BorderWithIcon
                or style == "BLIZZARD_BORDER" and styles.Border
                or styles.Icon)
            or nil
        DS.options.customDispelAssetMap = nil
    end
    -- Custom MSUF symbols switch overridden types to neutral-alpha companions,
    -- so Blizzard's vertex color replaces their color instead of multiplying
    -- the already-colored art into near-black. Stock Blizzard atlases remain
    -- untouched because they have no tint-neutral asset counterpart.
    DS.options.customDispelColorMap = assets and A3.GetCustomDispelColorMap(inputs) or nil
    return DS.options
end

-- A fight allows no shaped region, and a sealed one takes no shape later: the frame rebuilds its containers afterwards.
local function QueueShapeAfterCombat(parentFrame)
    if parentFrame._msufA3PendingTintMask or not MSUF.RoundedSurfaceKit.IsCombatLocked() then return end
    parentFrame._msufA3PendingTintMask = true
    A3._QueueDeferredAuraRuntime(IsGroupFrame(parentFrame) and parentFrame._msufGFKind or parentFrame.MSUFUnitKey, "AURAS3_TINT_MASK")
end

-- Live native regions must be prepared before AddDispelTypeTexture seals their
-- layout. This one-shot bridge never retains the region: later rounded-setting
-- changes recreate the native sensor instead of touching a forbidden object.
local function PrepareRoundedDispelOverlayRegion(parentFrame, region, owner)
    if not (parentFrame and region and owner) then return false end
    -- RoundedFrames publishes and clears its callbacks as the feature toggles.
    local callback = MSUF.Public.RoundedUF_PrepareDispelOverlay
    if type(callback) ~= "function" then return false end
    if callback(parentFrame, region, owner) == true then return true end
    local kit = MSUF.RoundedSurfaceKit
    if kit.RoundedFrameEnabled(parentFrame) or kit.HealthGapPath(parentFrame) then QueueShapeAfterCombat(parentFrame) end
    return false
end

-- Native border regions are initialized once, then sealed by Blizzard. Keep
-- the configured thickness in geometry rather than stretching thin edge art.
-- Multiple textures share ONE AuraSlot: no extra aura selection or Lua scan.
local function PrepareDispelSensorBorder(button, sensor, parentFrame, owner)
    local thickness = Round(ClampNumber(sensor.thickness, 3, 1, 30))
    local prepare = MSUF.Public.RoundedUF_PrepareDispelBorder
    local regions = type(prepare) == "function" and prepare(parentFrame, button, thickness) or nil
    if not regions then
        if prepare and MSUF.RoundedSurfaceKit.RoundedFrameEnabled(parentFrame) then QueueShapeAfterCombat(parentFrame) end
        regions = {}
        for i = 1, 4 do
            local edge = PixelLayoutRegion(button:CreateTexture(nil, "OVERLAY"))
            edge:SetTexture("Interface\\Buttons\\WHITE8X8")
            regions[i] = edge
        end
        local top, bottom, left, right = regions[1], regions[2], regions[3], regions[4]
        local anchor = IsGroupFrame(parentFrame) and (parentFrame.barGroup or parentFrame) or parentFrame
        top:SetPoint("TOPLEFT", anchor, "TOPLEFT", -thickness, thickness)
        top:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", thickness, thickness)
        top:SetHeight(thickness)
        bottom:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", -thickness, -thickness)
        bottom:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", thickness, -thickness)
        bottom:SetHeight(thickness)
        left:SetPoint("TOPLEFT", anchor, "TOPLEFT", -thickness, 0)
        left:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", -thickness, 0)
        left:SetWidth(thickness)
        right:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", thickness, 0)
        right:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", thickness, 0)
        right:SetWidth(thickness)
    end
    local options = sensor.visual == "purge" and A3.GetPurgeSensorTextureOptions(sensor)
        or GetSensorBorderOptions(sensor._msufA3NativeVisualInputs)
    local alpha = sensor.visual == "purge" and 1 or 0.82
    for i = 1, #regions do
        regions[i]:SetAlpha(alpha)
        owner:AddDispelTypeTexture(regions[i], options)
    end
    return true
end

-- The flat-color menu preview is entirely MSUF-owned, so it may stay in the
-- normal mutable RoundedFrames registry and follow live setting changes.
local function RegisterRoundedDispelOverlayPreviewRegion(parentFrame, region)
    if not (parentFrame and region) then return end
    local key = IsGroupFrame(parentFrame) and "_msufGFDispelOverlayPreviews" or "_msufUFDispelOverlayPreviews"
    local regions = parentFrame[key]
    if type(regions) ~= "table" then
        regions = setmetatable({}, { __mode = "k" })
        parentFrame[key] = regions
    end
    regions[region] = true
    local callback = MSUF.Public.RoundedUF_OnDispelOverlayChanged
    if type(callback) == "function" then
        callback(parentFrame, region)
    end
end

local function PrepareDispelSensorVisual(button, sensor, parentFrame, index, owner)
    if not (button and sensor and parentFrame) then return false end
    sensor._msufA3NativeVisualInputs = sensor._msufA3NativeVisualInputs or A3.GetNativeVisualInputs()
    button._msufA3DispelSensor = sensor.visual
    if button.EnableMouse then button:EnableMouse(false) end
    button:SetMouseMotionEnabled(false)
    if not LayoutDispelSensorButton(button, sensor, parentFrame, index, true) then return false end
    -- Reset reused native buttons before a visual-specific alpha is applied.
    -- The overlay deliberately owns alpha on the button below: Blizzard's
    -- PreserveAsset path recolors its texture with SetVertexColor(..., 1) on
    -- every aura update, which otherwise erases the configured opacity.
    button:SetAlpha(1)

    if sensor.visual == "border" or sensor.visual == "purge" then
        return PrepareDispelSensorBorder(button, sensor, parentFrame, owner)
    end
    if sensor.visual == "symbol" then
        -- One texture filling the button rect. Blizzard swaps its atlas/asset
        -- per dispel type and hides it when the slot holds no typed debuff, so
        -- MSUF never needs to know which type is up.
        local region = button._msufA3DispelSymbolRegion
        if not region then
            region = PixelLayoutRegion(button:CreateTexture(nil, "OVERLAY"))
            button._msufA3DispelSymbolRegion = region
        end
        region:ClearAllPoints()
        region:SetAllPoints(button)
        region:SetAlpha(Clamp01(sensor.alpha, 1))
        owner:AddDispelTypeTexture(region, DS.Options(sensor.style, sensor._msufA3NativeVisualInputs))
        return true
    end
    if sensor.visual == "corner" then
        -- PTR 7 multiple dispel textures: the single consolidated corner
        -- button carries one colored region per corner slot. The button covers
        -- the target rect, so each region anchors to the button at its
        -- configured corner offset.
        local slots = sensor.slots
        if not (type(slots) == "table" and #slots > 0) then return false end
        local regions = button._msufA3DispelSensorRegions
        if not regions then
            regions = {}
            button._msufA3DispelSensorRegions = regions
        end
        local size = ClampNumber(sensor.size, 8, 1, 64)
        local alpha = Clamp01(sensor.alpha, 1)
        for i = 1, #slots do
            local slot = slots[i]
            local region = regions[i]
            if not region then
                region = PixelLayoutRegion(button:CreateTexture(nil, "OVERLAY"))
                regions[i] = region
            end
            region:ClearAllPoints()
            region:SetSize(size, size)
            region:SetPoint(slot.anchor or "TOPLEFT", button, slot.anchor or "TOPLEFT", slot.x or 0, slot.y or 0)
            region:SetTexture("Interface\\Buttons\\WHITE8X8")
            region:SetAlpha(alpha)
            owner:AddDispelTypeTexture(region, GetSensorOverlayOptions(sensor._msufA3NativeVisualInputs))
        end
        for i = #slots + 1, #regions do regions[i]:Hide() end
        return true
    end
    local region = button._msufA3DispelSensorRegion
    if not region then
        region = PixelLayoutRegion(button:CreateTexture(nil, "OVERLAY"))
        button._msufA3DispelSensorRegion = region
    end
    local visualTarget = DispelSensorTarget(parentFrame, sensor)
    if not LayoutDispelSensorOverlay(region, button, sensor, visualTarget) then
        region:Hide()
        return false
    end
    if sensor.visual == "overlay" then
        region:SetTexture("Interface\\Buttons\\WHITE8X8")
        region:SetAlpha(1)
        button:SetAlpha(Clamp01(sensor.alpha, 0.35))
        PrepareRoundedDispelOverlayRegion(parentFrame, region, button)
        if sensor.r then
            region:SetVertexColor(sensor.r, sensor.g, sensor.b, 1)
        else
            owner:AddDispelTypeTexture(region, GetSensorOverlayOptions(sensor._msufA3NativeVisualInputs))
        end
    end
    return true
end

local function PrepareDispelSensorButton(button, sensor, parentFrame, index, visuals)
    if not (button and sensor and parentFrame) then return false end
    ValidateNativeAuraButtonContract(button)
    button._msufA3NativeButton = true
    local icon = button.Icon or PixelLayoutRegion(button:CreateTexture(nil, "ARTWORK"))
    button.Icon = icon
    icon:ClearAllPoints()
    icon:SetAllPoints(button)
    icon:SetAlpha(0)
    button:SetIcon(icon)
    button:ClearApplicationCount()
    button:ClearDurationCooldown()
    button:ClearDurationText()
    button:ClearDurationBar()
    button:ClearDispelTypeText()
    button:ClearDispelTypeTextures()
    if not visuals then
        return PrepareDispelSensorVisual(button, sensor, parentFrame, index, button)
    end
    -- Identical selections share one native slot. Each visual keeps a child
    -- host for its independent alpha, layer and geometry. Build all descendants
    -- before native handoff; no MSUF callback touches them during aura updates.
    button:EnableMouse(false)
    button:SetMouseMotionEnabled(false)
    button:SetAlpha(1)
    button:SetAllPoints(parentFrame)
    for i = 1, #visuals do
        local visual = visuals[i]
        local host = PixelLayoutRegion(CreateFrame("Frame", nil, button))
        PrepareDispelSensorVisual(host, visual.sensor, parentFrame, visual.sensorIndex, button)
    end
    return true
end

return {
    DispelSensorTarget = DispelSensorTarget,
    LayoutDispelSensorButton = LayoutDispelSensorButton,
    LayoutDispelSensorOverlay = LayoutDispelSensorOverlay,
    PrepareDispelSensorButton = PrepareDispelSensorButton,
    RegisterRoundedDispelOverlayPreviewRegion = RegisterRoundedDispelOverlayPreviewRegion,
}
end
