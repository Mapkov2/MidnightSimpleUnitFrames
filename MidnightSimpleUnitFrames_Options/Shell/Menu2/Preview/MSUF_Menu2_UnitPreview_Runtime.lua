--- Unit preview runtime readers.
---
--- The runtime compiles and applies the live specs. Preview reads only the
--- published tables, including while an apply is pending. Config.GetSpec can
--- recompile dirty or missing specs in place without applying them, replacing
--- sub-tables the live frames compare by identity. Missing specs keep using the
--- renderer's existing fallbacks until the runtime publishes them.

local _, MSUF = ...
local Runtime = MSUF.UFPreviewRuntime or {}
MSUF.UFPreviewRuntime = Runtime
local CoreFrame = MSUF.UF.GetFrame
-- Drag, pan and zoom loops reach these readers every update: they stay inline, one call per helper, no wrappers.
local function ClampRuntimeVisualScale(scale)
    scale = tonumber(scale)
    if not scale or scale <= 0 then return 1 end
    if scale < 0.25 then return 0.25 end
    if scale > 2.0 then return 2.0 end
    return scale
end
local function ClampEffectiveScaleRatio(scale)
    scale = tonumber(scale)
    if not scale or scale <= 0 then return 1 end
    if scale < 0.05 then return 0.05 end
    if scale > 8 then return 8 end
    return scale
end
local LiveCastbarFrame = MSUF.UFPreviewCastbar.RuntimeFrame
local RUNTIME_UNIT = { boss = "boss1", arena = "arena1" }
local function LiveUnitFrame(key)
    local runtimeUnit = RUNTIME_UNIT[key] or key
    return CoreFrame(runtimeUnit) or (runtimeUnit and _G["MSUF_" .. runtimeUnit])
end
local function ScaledCenter(frame)
    if not (frame and frame.GetCenter and frame.GetEffectiveScale) then return nil end
    local x, y = frame:GetCenter()
    local scale = tonumber(frame:GetEffectiveScale())
    if type(x) ~= "number" or type(y) ~= "number" or not scale or scale <= 0 then return nil end
    return x * scale, y * scale
end
local function EffectiveScaleRatio(frame, targetFrame)
    local sourceEffective = frame and frame.GetEffectiveScale and tonumber(frame:GetEffectiveScale())
    local targetEffective = targetFrame and targetFrame.GetEffectiveScale and tonumber(targetFrame:GetEffectiveScale())
    if sourceEffective and sourceEffective > 0 and targetEffective and targetEffective > 0 then
        return ClampEffectiveScaleRatio(sourceEffective / targetEffective)
    end
end
-- A unit the client has no frames for (focus/boss/arena on Classic Era, arena
-- on WoW Forever) never gets a compiled spec, and Config.GetSpec recompiles the
-- whole unit config on every miss. Client facts, memoized once per unit.
local previewUnitSupported = {}
local function PreviewUnitSupported(runtimeUnit)
    local supported = previewUnitSupported[runtimeUnit]
    if supported == nil then
        local client = MSUF.Client
        supported = not (client and client.SupportsUnit) or client.SupportsUnit(runtimeUnit) == true
        previewUnitSupported[runtimeUnit] = supported
    end
    return supported
end
function Runtime.SpecForPreviewKey(key)
    local config = MSUF.UF.Config
    local runtimeUnit = RUNTIME_UNIT[key] or key
    if not runtimeUnit or not PreviewUnitSupported(runtimeUnit) then return nil end
    local specs = config and config.specs
    return type(specs) == "table" and specs[runtimeUnit] or nil
end
function Runtime.AppliedPortraitSizeForPreviewKey(key)
    local frame = LiveUnitFrame(key)
    local portrait = frame and frame.MSUFSpec and frame.MSUFSpec.portrait
    local holder = frame and frame.MSUFPortraitHolder
    -- Edit Mode displays this applied holder. Only trust it after Portrait.Apply
    -- has consumed the same spec; otherwise a just-switched profile could expose
    -- the previous profile's cached holder size for one preview refresh.
    if not (portrait and portrait.enabled == true and holder
        and frame._msufPortraitRuntimeCfg == portrait) then
        return nil
    end
    local width = tonumber(holder._msufLayoutWidth) or tonumber(holder._msufWidth)
    local height = tonumber(holder._msufLayoutHeight) or tonumber(holder._msufHeight)
    if (not width or width <= 0) and holder.GetWidth then width = tonumber(holder:GetWidth()) end
    if (not height or height <= 0) and holder.GetHeight then height = tonumber(holder:GetHeight()) end
    if not (width and width > 0 and height and height > 0) then return nil end
    return width, height
end
function Runtime.VisualScaleForPreviewKey(key, targetFrame)
    local frame = LiveUnitFrame(key)
    local runtimeEffective = frame and frame.GetEffectiveScale and tonumber(frame:GetEffectiveScale())
    local targetEffective = targetFrame and targetFrame.GetEffectiveScale and tonumber(targetFrame:GetEffectiveScale())
    if runtimeEffective and runtimeEffective > 0 and targetEffective and targetEffective > 0 then
        return ClampEffectiveScaleRatio(runtimeEffective / targetEffective)
    end
    local scale = frame and frame.GetScale and tonumber(frame:GetScale())
    if scale and scale > 0 and targetEffective and targetEffective > 0 then
        local uiEffective = UIParent and UIParent.GetEffectiveScale and tonumber(UIParent:GetEffectiveScale())
        if uiEffective and uiEffective > 0 then
            return ClampEffectiveScaleRatio((scale * uiEffective) / targetEffective)
        end
    end
    if scale then return ClampRuntimeVisualScale(scale) end
    local db = MSUF_DB
    local g = db and db.general
    scale = ClampRuntimeVisualScale(g and (g.msufUiScale or g.uiScale) or 1)
    if targetEffective and targetEffective > 0 then
        local uiEffective = UIParent and UIParent.GetEffectiveScale and tonumber(UIParent:GetEffectiveScale())
        if uiEffective and uiEffective > 0 then
            return ClampEffectiveScaleRatio((scale * uiEffective) / targetEffective)
        end
    end
    return scale
end
function Runtime.CastbarVisualScaleForPreviewKey(key, targetFrame)
    -- Menu2 draws the unit and its castbar inside one canvas, but live castbars
    -- are independent UIParent frames. Read the live castbar's own effective
    -- scale so its castbar-local desired width is rendered at the same screen
    -- size as runtime instead of inheriting the unit-frame scale.
    return EffectiveScaleRatio(LiveCastbarFrame(key) or UIParent, targetFrame) or 1
end
--- Where a live frame sits relative to the live unit frame of `key`: its centre offset and its scale, in unit-frame
--- units. The Unit Preview canvas is unit-frame-relative, while a detached castbar's offsets are UIParent-relative and
--- a class power container can hang on the Cooldown Manager. Projecting the applied live geometry mirrors the real
--- relationship without rewriting the user's saved position.
function Runtime.LiveOffsetForPreviewKey(key, frame)
    local unitFrame = LiveUnitFrame(key)
    local unitX, unitY = ScaledCenter(unitFrame)
    local x, y = ScaledCenter(frame)
    if not (unitX and unitY and x and y) then return nil end
    local unitScale = tonumber(unitFrame:GetEffectiveScale())
    return (x - unitX) / unitScale, (y - unitY) / unitScale, tonumber(frame:GetEffectiveScale()) / unitScale
end
--- Where a frame anchored CENTER to UIParent at (gx, gy) with scale 1 sits relative to the live unit frame of `key`: its
--- centre offset in unit-frame units and its effective-scale ratio against the unit frame. Computing directly from UIParent
--- and the saved offsets matches the runtime even while that frame is hidden and tracks drag ticks with zero lag. The detached
--- GCD bar sits so; the timer bars (TimerBarPreview) take only its scale ratio, their place is a slot beside the frame.
function Runtime.ScreenOffsetForPreviewKey(key, gx, gy, conf)
    local unitFrame = LiveUnitFrame(key)
    local unitX, unitY = ScaledCenter(unitFrame)
    local unitScale = unitFrame and unitFrame.GetEffectiveScale and tonumber(unitFrame:GetEffectiveScale())
    local uiX, uiY = ScaledCenter(UIParent)
    local uiScale = UIParent and UIParent.GetEffectiveScale and tonumber(UIParent:GetEffectiveScale())
    if unitX and unitY and unitScale and unitScale > 0 and uiX and uiY and uiScale and uiScale > 0 then
        local barX = uiX + gx * uiScale
        local barY = uiY + gy * uiScale
        return (barX - unitX) / unitScale, (barY - unitY) / unitScale, ClampEffectiveScaleRatio(uiScale / unitScale)
    end
    local px = tonumber(conf and conf.offsetX) or 0
    local py = tonumber(conf and conf.offsetY) or 0
    return gx - px, gy - py, 1
end
function Runtime.GcdOffsetForPreviewKey(key, g, conf)
    return Runtime.ScreenOffsetForPreviewKey(key, tonumber(g and g.gcdBarX) or 0, tonumber(g and g.gcdBarY) or -180, conf)
end
