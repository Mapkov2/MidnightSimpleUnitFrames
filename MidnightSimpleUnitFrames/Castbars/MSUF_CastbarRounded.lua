--- Rounded surface renderer for MSUF-owned castbars and their previews.
---
--- This module owns no events and no OnUpdate. The existing rounded-frame
--- controller invokes ApplyAll on its deferred/cold apply route; ordinary
--- castbar visual refreshes only rebind masks when their textures changed.
local _, MSUF = ...
local Castbars = MSUF.Require("MSUF", "Castbars/MSUF_CastbarRounded.lua").Castbars
local Config = Castbars.Config
local Backend = Castbars.Backend
local Frames = Castbars.Frames
local PublicAPI = Castbars.PublicAPI
local Rounded = Castbars.Rounded
local Style = Castbars.Style

local Publish = PublicAPI.Publish
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Castbars/MSUF_CastbarRounded.lua")
local RoundedSurface = MSUF.RoundedSurface or {}
local CreateFrame = CreateFrame

local MASK_KEY = "_msufRoundedCastbarMask"
local MASKED_KEY = "_msufRoundedCastbarMasked"
local OUTLINE_STACK_KEY = "_msufRoundedCastbarOutlineStack"
local MAX_OUTLINE = 12

local ClearSurfaceMasks = RoundedSurface.ClearMasks
local BeginSurfaceMaskRefresh = RoundedSurface.BeginMaskRefresh
local EndSurfaceMaskRefresh = RoundedSurface.EndMaskRefresh
local MaskSurfaceTexture = RoundedSurface.MaskTextureWith

local roundedRuntimeActive = false

local function SavedDB()
    return Config.Read()
end

local function BarsDB()
    return Config.Read().bars
end

local SettingStyle = RoundedSurface.CastbarShape

local function SettingEnabled()
    return SettingStyle() ~= nil
end

--- The shape a castbar icon draws: a square icon on a bar this module shapes
--- follows the bar (RoundedSurface.FollowIconShape); a picked shape stays.
--- Without a bar (Focus Kick) `scope` names the unit whose lean applies.
local function IconShape(frame, shape, scope)
    if not roundedRuntimeActive or frame and frame._msufRoundedCastbarActive ~= true then return shape end
    return RoundedSurface.FollowIconShape(shape, SettingStyle(), scope or frame)
end

local function CanCreate(existing)
    local fn = RoundedSurface.CanCreateRegion
    if type(fn) == "function" then return fn(existing) end
    local locked = InCombatLockdown and InCombatLockdown()
    return existing ~= nil or not locked
end

local function SnapOff(region)
    local fn = RoundedSurface.SnapOff
    if type(fn) == "function" then
        fn(region)
    elseif region and region.SetSnapToPixelGrid then
        PixelLayoutRegion(region, true)
        region:SetSnapToPixelGrid(false)
        if region.SetTexelSnappingBias then region:SetTexelSnappingBias(0) end
    end
end

local function ApplyMediaSlice(region, path)
    local fn = RoundedSurface.ApplyMediaSlice
    if type(fn) == "function" then fn(region, path) end
end

local function ResolveMedia(frame)
    if SettingStyle() == "SLANTED" and type(RoundedSurface.ResolveSlantedMedia) == "function" then
        return RoundedSurface.ResolveSlantedMedia(frame)
    end
    local fn = RoundedSurface.ResolveMedia
    if type(fn) == "function" then return fn() end
    local bars = BarsDB()
    local strength = math.floor((tonumber(bars and bars.roundedCornerStrength) or 3) + 0.5)
    if strength < 1 then strength = 1 elseif strength > 5 then strength = 5 end
    local root = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Masks\\"
    return root .. "rounded_clean_mask_s" .. strength .. ".png",
        root .. "rounded_clean_edge_s" .. strength .. ".png", strength
end

local function ApplySurfaceMasks(frame)
    local statusBar = frame and frame.statusBar
    if not statusBar then return false end
    local maskPath = ResolveMedia(frame)
    BeginSurfaceMaskRefresh(frame, MASKED_KEY)
    local fill = statusBar.GetStatusBarTexture and statusBar:GetStatusBarTexture() or nil
    MaskSurfaceTexture(frame, fill, MASK_KEY, MASKED_KEY, statusBar, maskPath)
    MaskSurfaceTexture(frame, frame.backgroundBar, MASK_KEY, MASKED_KEY, statusBar, maskPath)
    MaskSurfaceTexture(frame, frame.latencyBar, MASK_KEY, MASKED_KEY, statusBar, maskPath)
    MaskSurfaceTexture(frame, statusBar._msufGlowOverlay, MASK_KEY, MASKED_KEY, statusBar, maskPath)
    if type(frame.empowerSegments) == "table" then
        for index = 1, #frame.empowerSegments do
            MaskSurfaceTexture(frame, frame.empowerSegments[index], MASK_KEY, MASKED_KEY, statusBar, maskPath)
        end
    end
    -- The detached GCD bar's plain icon texture takes the icon shape in place.
    if frame._msufDetachedGCD then
        local _, iconMask = RoundedSurface.FollowIconShape("RECTANGLE", SettingStyle(), frame)
        if iconMask then MaskSurfaceTexture(frame, frame.icon, MASK_KEY, MASKED_KEY, frame.icon, iconMask) end
    end
    EndSurfaceMaskRefresh(frame, MASK_KEY, MASKED_KEY)
    return true
end

local function HideRoundedOutline(frame)
    local stack = frame and frame[OUTLINE_STACK_KEY]
    if type(stack) == "table" then
        for index = 1, #stack do
            if stack[index] then stack[index]:Hide() end
        end
    end
    local host = frame and frame._msufRoundedCastbarOutlineHost
    if host then host:Hide() end
end

local function EnsureOutlineHost(frame)
    local statusBar = frame and frame.statusBar
    if not statusBar then return nil end
    local host = frame._msufRoundedCastbarOutlineHost
    if not host then
        if not (CreateFrame and CanCreate(host)) then return nil end
        host = PixelLayoutRegion(CreateFrame("Frame", nil, frame))
        host:EnableMouse(false)
        frame._msufRoundedCastbarOutlineHost = host
    end
    host:ClearAllPoints()
    host:SetAllPoints(statusBar)
    if host.SetFrameLevel then
        local baseLevel = statusBar.GetFrameLevel and statusBar:GetFrameLevel() or 0
        host:SetFrameLevel(baseLevel + 20)
    end
    return host
end

local function RenderRoundedOutline(frame, _, thickness, red, green, blue, alpha)
    if not frame or frame._msufRoundedCastbarBypass == true then return false end
    thickness = math.max(0, math.min(math.floor((tonumber(thickness) or 0) + 0.5), MAX_OUTLINE))
    if thickness <= 0 then
        local squareHost = frame and frame._msufOutlineHost
        if squareHost then
            if squareHost.SetBackdrop then squareHost:SetBackdrop(nil) end
            squareHost:Hide()
        end
        HideRoundedOutline(frame)
        frame._msufRoundedCastbarActive = true
        return true
    end

    local host = EnsureOutlineHost(frame)
    if not host then return false end
    local squareHost = frame._msufOutlineHost
    if squareHost then
        if squareHost.SetBackdrop then squareHost:SetBackdrop(nil) end
        squareHost:Hide()
    end
    local _, edgePath = ResolveMedia(frame)
    local stack = frame[OUTLINE_STACK_KEY]
    if not stack then
        stack = {}
        frame[OUTLINE_STACK_KEY] = stack
    end
    for index = 1, thickness do
        local edge = stack[index]
        if not edge then
            if not CanCreate(edge) then
                HideRoundedOutline(frame)
                return false
            end
            edge = PixelLayoutRegion(host:CreateTexture(nil, "OVERLAY", nil, 6), true)
            SnapOff(edge)
            stack[index] = edge
        end
        if edge._msufRoundedCastbarPath ~= edgePath then
            edge._msufRoundedCastbarPath = edgePath
            edge:SetTexture(edgePath, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        end
        ApplyMediaSlice(edge, edgePath)
        if edge._msufRoundedCastbarPad ~= index then
            edge._msufRoundedCastbarPad = index
            edge:ClearAllPoints()
            edge:SetPoint("TOPLEFT", frame.statusBar, "TOPLEFT", -index, index)
            edge:SetPoint("BOTTOMRIGHT", frame.statusBar, "BOTTOMRIGHT", index, -index)
        end
        edge:SetVertexColor(red or 0, green or 0, blue or 0, alpha or 1)
        edge:Show()
    end
    for index = thickness + 1, #stack do
        if stack[index] then stack[index]:Hide() end
    end
    if frame._msufDetachedVisualShown == false then
        host._msufHiddenByGCDIdle = true
        host:Hide()
    else
        host._msufHiddenByGCDIdle = nil
        host:Show()
    end
    frame._msufRoundedCastbarActive = true
    return true
end

local function ApplyRoundedOutline(frame, edge, thickness, red, green, blue, alpha)
    if not (roundedRuntimeActive and SettingEnabled()) then return false end
    return RenderRoundedOutline(frame, edge, thickness, red, green, blue, alpha)
end

local function TintRoundedOutline(frame, red, green, blue, alpha)
    if not (roundedRuntimeActive and SettingEnabled()) then return false end
    local host = frame and frame._msufRoundedCastbarOutlineHost
    local stack = frame and frame[OUTLINE_STACK_KEY]
    if not (host and host.IsShown and host:IsShown() and type(stack) == "table") then return false end
    local tinted = false
    for index = 1, #stack do
        local edge = stack[index]
        if edge and (not edge.IsShown or edge:IsShown()) then
            edge:SetVertexColor(red, green, blue, alpha)
            tinted = true
        end
    end
    return tinted
end

local function FrameUsesMSUFBackend(frame)
    if not frame or frame._msufIsPreview == true or frame._msufDetachedGCD then return true end
    local unit = tostring(frame.unit or "")
    if unit:match("^boss%d+$") then unit = "boss" end
    local shouldUse = Backend.ShouldUseMSUFCastbar
    local general = Config.Read().general
    if type(shouldUse) == "function" and unit ~= "" then return shouldUse(unit, general) == true end
    return true
end

local function RestoreSquareOutline(frame)
    frame._msufOutlineT = nil
    frame._msufOutlineEdge = nil
    local apply = Style.ApplyCastbarOutline
    if type(apply) == "function" then
        frame._msufRoundedCastbarBypass = true
        apply(frame, true)
        frame._msufRoundedCastbarBypass = nil
    end
end

local function ClearFrame(frame, restoreOutline)
    if not frame then return end
    local wasActive = frame._msufRoundedCastbarActive == true
    ClearSurfaceMasks(frame, MASK_KEY, MASKED_KEY)
    HideRoundedOutline(frame)
    frame._msufRoundedCastbarActive = nil
    if restoreOutline and wasActive and not frame._msufDetachedGCD then RestoreSquareOutline(frame) end
end

-- Menu2 previews use the real castbar rounded renderer instead of maintaining
-- a second approximation. The caller supplies a statusBar-compatible surface
-- and its physical preview outline thickness.
local function RenderPreviewFrame(frame, thickness, red, green, blue, alpha)
    if not (frame and frame.statusBar) then return false end
    if not SettingEnabled() then
        ClearFrame(frame, false)
        return false
    end
    if not ApplySurfaceMasks(frame) then return false end
    frame._msufRoundedCastbarActive = true
    if RenderRoundedOutline(frame, thickness, thickness, red, green, blue, alpha) then return true end
    ClearFrame(frame, false)
    return false
end

local function ApplyFrame(frame)
    if not (frame and frame.statusBar) then return false end
    if not (roundedRuntimeActive and SettingEnabled() and FrameUsesMSUFBackend(frame)) then
        if frame._msufRoundedCastbarActive == true then ClearFrame(frame, true) end
        return false
    end
    -- The detached GCD bar has no glow and no outline; it takes the masks only.
    if frame._msufDetachedGCD then
        ApplySurfaceMasks(frame)
        frame._msufRoundedCastbarActive = true
        return true
    end
    -- Build the glow overlay here, out of combat, so its mask is in place
    -- before the first glowing cast (Castbars/MSUF_CastbarUtils.lua).
    local ensureGlow = MSUF.Castbars and MSUF.Castbars.EnsureGlowOverlay
    if ensureGlow then ensureGlow(frame.statusBar, Config.GlowEnabled(frame.unit, Config.Read().general)) end
    ApplySurfaceMasks(frame)
    frame._msufRoundedCastbarActive = true
    local applyOutline = Style.ApplyCastbarOutline
    if type(applyOutline) == "function" then applyOutline(frame, true) end
    return true
end

local function ForEachCastbar(callback)
    local seen = {}
    local function Visit(frame)
        if frame and not seen[frame] then
            seen[frame] = true
            callback(frame)
        end
    end
    Visit(Frames.player)
    Visit(Frames.target)
    Visit(Frames.focus)
    Visit(Frames.playerPreview)
    Visit(Frames.targetPreview)
    Visit(Frames.focusPreview)
    -- Boss, then arena: every slot's live bar and preview (MSUF_CastbarPools.lua).
    local pools = MSUF.Castbars and MSUF.Castbars.Pools
    local forEachFrame = pools and pools.ForEachFrame
    if forEachFrame then forEachFrame(Visit, Visit) end
    -- The detached GCD bar and the timer bars (Castbars/MSUF_TimerBars.lua) draw like the player castbar.
    Visit(Frames.gcd)
    local timerBars = MSUF.TimerBars
    if timerBars then
        for _, id in ipairs(timerBars.Order) do Visit(timerBars.States[id].frame) end
    end
end

-- The shape a square icon takes on each castbar. The icon layout reads it and
-- the active state, so a pass that changes neither skips the icon.
local iconShapes = setmetatable({}, { __mode = "k" })
local focusKickShape = "RECTANGLE"

local function ApplyAll(masterActive)
    roundedRuntimeActive = masterActive == true and SettingEnabled()
    ForEachCastbar(function(frame)
        local wasActive = frame._msufRoundedCastbarActive
        if roundedRuntimeActive then ApplyFrame(frame) else ClearFrame(frame, true) end
        local shape = IconShape(frame, "RECTANGLE")
        if wasActive ~= frame._msufRoundedCastbarActive or shape ~= (iconShapes[frame] or "RECTANGLE") then
            iconShapes[frame] = shape
            Castbars.Visuals.RefreshIconLayout(frame)
        end
    end)
    local shape = IconShape(nil, "RECTANGLE", "focus")
    local refreshFocusKick = Castbars.FocusKick.FocusKick_RefreshShape
    if shape ~= focusKickShape and refreshFocusKick then
        focusKickShape = shape
        refreshFocusKick()
    end
end

-- A glow overlay built on a cast after this bar was masked joins its mask.
local function MaskGlowOverlay(frame)
    if not (frame and frame._msufRoundedCastbarActive == true and frame.statusBar) then return false end
    local statusBar = frame.statusBar
    return MaskSurfaceTexture(frame, statusBar._msufGlowOverlay, MASK_KEY, MASKED_KEY, statusBar, (ResolveMedia(frame)))
end

-- The glow toggle and other style changes run the castbar texture pass
-- (Castbars/MSUF_Castbars_Core.lua): build and mask the glow overlay there,
-- out of combat, so a first glowing cast never shows it unmasked.
local function RefreshGlowOverlays()
    if not roundedRuntimeActive then return end
    local db = SavedDB()
    local general = db and db.general
    local ensureGlow = MSUF.Castbars and MSUF.Castbars.EnsureGlowOverlay
    if not ensureGlow then return end
    ForEachCastbar(function(frame)
        if frame._msufRoundedCastbarActive == true and frame.statusBar and Config.GlowEnabled(frame.unit, general) then
            ensureGlow(frame.statusBar, true)
            MaskGlowOverlay(frame)
        end
    end)
end

MSUF.Castbars = MSUF.Castbars or {}
MSUF.Castbars.MaskGlowOverlay = MaskGlowOverlay
MSUF.Castbars.RefreshRoundedGlow = RefreshGlowOverlays
MSUF.RoundedCastbarsApplyAll = ApplyAll
Rounded.RoundedCastbar_RefreshFrame = ApplyFrame
Rounded.RoundedCastbar_ApplyOutline = ApplyRoundedOutline
Rounded.RoundedCastbar_TintOutline = TintRoundedOutline
Rounded.RoundedCastbar_RenderPreview = RenderPreviewFrame
Rounded.RoundedCastbar_IconShape = IconShape
Publish("MSUF_RoundedCastbar_RenderPreview", Rounded.RoundedCastbar_RenderPreview)
