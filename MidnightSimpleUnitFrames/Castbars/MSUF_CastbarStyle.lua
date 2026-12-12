-- Outline host, inset and color; Runtime/Driver own casts, Visuals owns icon/text layout.

local _, ns = ...
local Castbars = ns.Require("MSUF", "Castbars/MSUF_CastbarStyle.lua").Castbars
local Config = Castbars.Config
local KickReady = Castbars.KickReady
local PublicAPI = Castbars.PublicAPI
local Rounded = Castbars.Rounded
local Style = Castbars.Style
local Publish = PublicAPI.Publish

ns.MSUF_CastbarStyle = Castbars.Style

local floor, ceil = math.floor, math.ceil
local WHITE8 = "Interface\\Buttons\\WHITE8X8"

-- Kernel/MSUF_Util.lua and State/MSUF_Defaults.lua load before this file.
local PixelLayoutRegion = ns.Require("MSUF_PixelLayoutRegion", "Castbars/MSUF_CastbarStyle.lua")
local EnsureDB = ns.Optional("MSUF_EnsureDB")

local function GeneralDB()
    if type(EnsureDB) == "function" then
        EnsureDB()
    end

    return (Config.Read().general) or {}
end

local function EffectiveScale(region)
    if region and region.GetEffectiveScale then
        local scale = region:GetEffectiveScale()
        if scale and scale > 0 then return scale end
    end
    if UIParent and UIParent.GetEffectiveScale then
        local scale = UIParent:GetEffectiveScale()
        if scale and scale > 0 then return scale end
    end
    return 1
end

local function PixelSize(region, value, minPixels)
    value = tonumber(value) or 0
    if value == 0 then return 0 end
    local scale = EffectiveScale(region)
    if PixelUtil and type(PixelUtil.GetNearestPixelSize) == "function" then
        local size = PixelUtil.GetNearestPixelSize(value, scale, minPixels)
        if size and size ~= 0 then return size end
    end

    local factor = 1
    if type(GetPhysicalScreenSize) == "function" then
        local _, physicalHeight = GetPhysicalScreenSize()
        physicalHeight = tonumber(physicalHeight) or 0
        if physicalHeight > 0 then factor = 768 / physicalHeight end
    end
    local pixels = value * scale / factor
    pixels = pixels >= 0 and floor(pixels + 0.5) or ceil(pixels - 0.5)
    minPixels = tonumber(minPixels) or 0
    if minPixels > 0 and pixels == 0 then pixels = value < 0 and -minPixels or minPixels end
    return pixels * factor / scale
end

local function NormalizeOutlineThickness(general)
    return math.max(0, math.min(floor((tonumber(general and general.castbarOutlineThickness) or 1) + 0.5), 12))
end

local function OutlineEdge(frame, general)
    local thickness = NormalizeOutlineThickness(general)
    if thickness <= 0 then return 0, 0 end
    local edge = PixelSize(frame, thickness, 1)
    if edge <= 0 then edge = thickness end
    return edge, thickness
end

function Style:OutlineInset(frame, general)
    local edge = OutlineEdge(frame, general or GeneralDB())
    return edge
end

local function EnsureOutline(frame)
    if not frame then
        return
    end

    local host = frame._msufOutlineHost
    local outline = frame._msufOutline
    if not (host and outline and outline._host == host and outline.top) then
        if host then host:Hide() end
        host = PixelLayoutRegion(CreateFrame("Frame", nil, frame))
        host:EnableMouse(false)
        frame._msufOutlineHost = host
        local top = PixelLayoutRegion(host:CreateTexture(nil, "OVERLAY"))
        local bottom = PixelLayoutRegion(host:CreateTexture(nil, "OVERLAY"))
        local left = PixelLayoutRegion(host:CreateTexture(nil, "OVERLAY"))
        local right = PixelLayoutRegion(host:CreateTexture(nil, "OVERLAY"))
        top:SetTexture(WHITE8)
        bottom:SetTexture(WHITE8)
        left:SetTexture(WHITE8)
        right:SetTexture(WHITE8)
        top:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
        top:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
        bottom:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
        bottom:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
        outline = { _host = host, top = top, bottom = bottom, left = left, right = right }
        frame._msufOutline = outline
        frame._msufOutlineT = nil
        frame._msufOutlineEdge = nil
        frame._msufOutlineR = nil
        frame._msufOutlineG = nil
        frame._msufOutlineB = nil
        frame._msufOutlineA = nil
    end

    host:ClearAllPoints()
    host:SetAllPoints(frame)

    if host.SetFrameLevel then
        local baseLevel = 0
        if frame.statusBar and frame.statusBar.GetFrameLevel then
            baseLevel = frame.statusBar:GetFrameLevel() or 0
        elseif frame.GetFrameLevel then
            baseLevel = frame:GetFrameLevel() or 0
        end
        local level = baseLevel + 20
        if host._msufOutlineHostLevel ~= level then
            host:SetFrameLevel(level)
            host._msufOutlineHostLevel = level
        end
    end

    return host, outline
end

local function LayoutOutlineEdges(outline, host, edge)
    outline.top:SetHeight(edge)
    outline.bottom:SetHeight(edge)
    outline.left:ClearAllPoints()
    outline.left:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -edge)
    outline.left:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, edge)
    outline.left:SetWidth(edge)
    outline.right:ClearAllPoints()
    outline.right:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, -edge)
    outline.right:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, edge)
    outline.right:SetWidth(edge)
end

local function RefreshInterruptOutline(frame)
    if not frame._kickReadyBorderTinted then return end
    -- The style owner just rebuilt/recolored the actual edges. A cached
    -- readiness key no longer proves that its tint is on those edges.
    local refresh = KickReady.KickReady_RefreshOutline
    if type(refresh) == "function" then refresh(frame) end
end

function Style:ApplyOutline(frame, force)
    if not frame then
        return
    end

    local general = GeneralDB()
    local edge, thickness = OutlineEdge(frame, general)
    local red = tonumber(general.castbarBorderR) or 0
    local green = tonumber(general.castbarBorderG) or 0
    local blue = tonumber(general.castbarBorderB) or 0
    local alpha = tonumber(general.castbarBorderA) or 1
    local applyRounded = Rounded.RoundedCastbar_ApplyOutline
    if type(applyRounded) == "function"
        and applyRounded(frame, edge, thickness, red, green, blue, alpha) then
        RefreshInterruptOutline(frame)
        return
    end

    if thickness <= 0 then
        local host = frame._msufOutlineHost
        if host then
            host:Hide()
        end
        frame._msufOutlineT = 0
        frame._msufOutlineEdge = 0
        frame._msufOutlineR = nil
        frame._msufOutlineG = nil
        frame._msufOutlineB = nil
        frame._msufOutlineA = nil
        frame._msufKickReadyVisualKey = nil
        frame._kickReadyBorderTinted = nil
        return
    end

    local host, outline = EnsureOutline(frame)
    if not host then return end

    local sizeChanged = force or frame._msufOutlineT ~= thickness or frame._msufOutlineEdge ~= edge
    if sizeChanged then
        LayoutOutlineEdges(outline, host, edge)
        frame._msufOutlineT = thickness
        frame._msufOutlineEdge = edge
    end

    local colorChanged = sizeChanged
        or frame._msufOutlineR ~= red
        or frame._msufOutlineG ~= green
        or frame._msufOutlineB ~= blue
        or frame._msufOutlineA ~= alpha
    if colorChanged then
        outline.top:SetVertexColor(red, green, blue, alpha)
        outline.bottom:SetVertexColor(red, green, blue, alpha)
        outline.left:SetVertexColor(red, green, blue, alpha)
        outline.right:SetVertexColor(red, green, blue, alpha)

        frame._msufOutlineR = red
        frame._msufOutlineG = green
        frame._msufOutlineB = blue
        frame._msufOutlineA = alpha
    end

    host:Show()
    if colorChanged then RefreshInterruptOutline(frame) end
end

-- Shared by live castbars, Edit Mode and both Menu2 previews. Regions are
-- created once; text anchors keep the panel attached when fonts/offsets change.
function Style:ApplyCastbarArtwork(frame, bar, name, below, general, padding)
    if (frame.IsForbidden and frame:IsForbidden()) or (frame.IsProtected and frame:IsProtected()) then return end
    local art = frame._msufCastbarArtwork
    local enabled = general.castbarArtworkEnabled == true
    if not enabled and not art then return end
    if not art then
        local path = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Castbars\\"
        -- Keep the plate below spell, time and latency text on every child layer.
        art = { border = PixelLayoutRegion(bar:CreateTexture(nil, "OVERLAY")),
            name = PixelLayoutRegion(frame:CreateTexture(nil, "BACKGROUND")) }
        art.border:SetTexture(path .. "CastFrame.tga")
        art.border:SetAllPoints(frame)
        art.name:SetTexture(path .. "CastName.tga")
        frame._msufCastbarArtwork = art
    end
    if art.enabled ~= enabled then
        art.border:SetShown(enabled)
        art.enabled = enabled
    end
    local panel = enabled and name ~= nil and below == true and general.castbarArtworkNamePanel ~= false
    if panel then
        padding = padding or 2
        if art.text ~= name or art.padding ~= padding then
            art.name:ClearAllPoints()
            art.name:SetPoint("TOP", name, "TOP", 0, padding)
            art.name:SetPoint("BOTTOM", name, "BOTTOM", 0, -padding)
            art.text, art.padding = name, padding
        end
        local width = frame:GetWidth()
        if art.width ~= width then
            art.name:SetWidth(width)
            art.width = width
        end
    end
    if art.panel ~= panel then
        art.name:SetShown(panel)
        art.panel = panel
    end
end

Style.ApplyCastbarOutline = function(frame, force)
    return Style:ApplyOutline(frame, force)
end

Style.GetCastbarOutlineInset = function(frame, general)
    return Style:OutlineInset(frame, general)
end

-- Owned visibility motion. The cast manager releases timing immediately;
-- this short-lived child driver retains only the last painted surface.
do
    local Fade = {}
    Style.Fade = Fade
    local StepSpring = ns.Util.StepSpring
    local ApplyRangeAlpha = ns.Require("MSUF_UF_ApplyCastbarRangeAlpha", "Castbars/MSUF_CastbarStyle.lua")
    local abs, min, max = math.abs, math.min, math.max

    function Fade.Enabled()
        return Config.fadeEnabled == true
    end

    local function Paint(frame, alpha)
        frame._msufCastbarFadeAlpha = alpha ~= 1 and alpha or nil
        if frame._msufFocusKickSuppressed then return end
        if frame.unit == "player" or frame._msufIsPreview or not ApplyRangeAlpha(frame, nil, true) then frame:SetAlpha(alpha) end
    end

    local function FinishContent(driver)
        local cleanup = driver.cleanup
        driver.cleanup = nil
        if cleanup then cleanup(driver.owner) end
    end

    function Fade.Begin(frame)
        local driver = frame._msufFadeDriver
        if driver then FinishContent(driver) end
    end

    local function Reset(driver)
        FinishContent(driver)
        driver:SetScript("OnUpdate", nil)
        driver.value, driver.velocity, driver.target, driver.age = 1, 0, 1, 0
        driver.active, driver.preview = false, false
        driver.owner._msufFadeProgress = nil
        Paint(driver.owner, 1)
    end

    local function Step(driver, elapsed)
        if not Fade.Enabled() then
            local hide = driver.target == 0 and not driver.preview
            Reset(driver)
            if hide then driver.owner:Hide() end
            return
        end
        driver.age = driver.age + elapsed
        driver.value, driver.velocity = StepSpring(driver.value, driver.velocity, driver.target, driver.rate, elapsed)
        Paint(driver.owner, max(0, min(1, driver.value)))
        if (abs(driver.value - driver.target) < 0.002 and abs(driver.velocity) < 0.02) or driver.age >= 0.35 then
            driver.value, driver.velocity, driver.active = driver.target, 0, false
            driver:SetScript("OnUpdate", nil)
            Paint(driver.owner, driver.target)
            if driver.target == 0 and not driver.preview then driver.owner:Hide() end
        end
    end

    local function OwnerHide(frame)
        local driver = frame._msufFadeDriver
        if not driver then return end
        local finish = driver.target == 0 and not driver.preview
        Reset(driver)
        if finish and frame:IsShown() then frame:Hide() end
    end

    local function Driver(frame)
        local driver = frame._msufFadeDriver
        if not driver then
            driver = CreateFrame("Frame", nil, frame)
            driver.owner = frame
            driver.value, driver.velocity, driver.target, driver.age = 1, 0, 1, 0
            frame._msufFadeDriver = driver
            frame:HookScript("OnHide", OwnerHide)
        end
        return driver
    end

    local function Retarget(driver, target)
        if driver.target == target and (driver.active or driver.value == target) then return end
        driver.target, driver.rate, driver.age, driver.active = target, target == 1 and 50 or 40, 0, true
        driver:SetScript("OnUpdate", Step)
    end

    function Fade.Cancel(frame)
        local driver = frame._msufFadeDriver
        if driver then Reset(driver) end
    end

    function Fade.Show(frame)
        if not Config.fadeEnabled then
            if frame._msufFadeDriver then Fade.Cancel(frame) end
            frame:Show()
            return
        end
        local driver = Driver(frame)
        if not frame:IsShown() then
            driver.value, driver.velocity, driver.target = 0, 0, 0
            Paint(frame, 0)
        end
        driver.preview = frame._msufIsPreview == true
        Retarget(driver, 1)
        frame:Show()
    end

    function Fade.Hide(frame, cleanup)
        if not Config.fadeEnabled or not frame:IsShown() or not frame:IsVisible() then return false end
        local driver = Driver(frame)
        driver.preview, driver.cleanup = false, cleanup
        Retarget(driver, 0)
        return true
    end

    function Fade.IsFadingOut(frame)
        local driver = frame._msufFadeDriver
        return driver ~= nil and driver.target == 0 and not driver.preview
    end

    function Fade.Preview(frame, progress, duration)
        if not Config.fadeEnabled then
            if frame._msufFadeDriver then Fade.Cancel(frame) end
            return progress
        end
        local driver = Driver(frame)
        driver.preview = true
        local previous = frame._msufFadeProgress
        frame._msufFadeProgress = progress
        local seconds = progress * (duration + 0.32)
        local target = seconds >= duration and 0 or 1
        if previous and progress < previous then target = 1 end
        Retarget(driver, target)
        return min(1, seconds / max(0.01, duration))
    end
end
