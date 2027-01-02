--- Auras3/EditMode_Preview: fake aura groups and their refresh signatures; live aura payloads remain native.
--- Registered at load time; the original entrypoint owns initialization order.
local addonName, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Auras3/MSUF_Auras3_EditMode_Preview.lua")
local PixelLayoutLeaf = MSUF.Require("PreparePixelLayoutLeaf", "Auras3/MSUF_Auras3_EditMode_Preview.lua", MSUF.Util)
local A3 = MSUF.MSUF_Auras3
local AuraPainter = assert(MSUF.Require("MSUF_Auras3", "Auras3/EditMode_Preview").MockAuraPainter, "MSUF: missing core mock aura painter")
local GetGlobalFontSettings = MSUF.Require("MSUF_GetGlobalFontSettings", "Auras3/MSUF_Auras3_EditMode_Preview.lua")
local SetFontChecked = MSUF.Require("MSUF_SetFontChecked", "Auras3/MSUF_Auras3_EditMode_Preview.lua")
local MAX_ARENA_FRAMES = tonumber(MSUF.Client.MaxArenaOpponents) or 3

A3.EditModeModules.Preview = function(config, layout, drag, IsBossScope, ForEachBossUnit, EditPreviewActive, UnitPreviewActive, SyncPreviewGroupStrata)
local PaintSwipe, AuraState, PlaceText = AuraPainter.Swipe, AuraPainter.AuraState, AuraPainter.PlaceText
local DispelBorder, LayoutDurationBar = AuraPainter.DispelBorder, AuraPainter.LayoutDurationBar
local type, tonumber, tostring, pairs = type, tonumber, tostring, pairs
local math_min, math_max, math_ceil = math.min, math.max, math.ceil
local CreateFrame, UIParent = CreateFrame, UIParent
local EM = A3.EditMode
local function IsArenaScope(unit)
    return tostring(unit or ""):lower() == "arena"
end

local function ForEachArenaUnit(fn)
    if type(fn) ~= "function" then return end
    for i = 1, MAX_ARENA_FRAMES do fn("arena" .. i) end
end

local FrameLayers = MSUF.UF and MSUF.UF.Layers or {}
local Clamp = config.Clamp
local Round = config.Round
local NormalizeKind = config.NormalizeKind
local CustomItem = config.CustomItem
local CustomPreviewEntries = config.CustomPreviewEntries
local CustomPreviewEntriesSignature = config.CustomPreviewEntriesSignature
local GroupTitle = config.GroupTitle
local EnsureDB = config.EnsureDB
local UnitEnabled = config.UnitEnabled
local UnitHasCustomPreview = config.UnitHasCustomPreview
local ReadTextConfig = config.ReadTextConfig
local ReadGroupConfig = config.ReadGroupConfig
local AURA_UNITS = config.AURA_UNITS
local GROUPS = config.GROUPS
local GetFrame = layout.GetFrame
local FrameScaleRelativeToUIParent = layout.FrameScaleRelativeToUIParent
local ApplyGroupScaleForFrame = layout.ApplyGroupScaleForFrame
local IconGridCoord = layout.IconGridCoord
local PaddingInset = layout.PaddingInset
local LaneIconStyle = layout.LaneIconStyle
local PositionPreviewGroup = layout.PositionPreviewGroup
local FallbackMetrics = layout.FallbackMetrics
local OpenAuraGroupPopup = drag.OpenAuraGroupPopup
local AuraGroupMouseDown = drag.AuraGroupMouseDown
local AuraGroupMouseUp = drag.AuraGroupMouseUp
local EndAuraGroupDrag = drag.EndAuraGroupDrag
local SetRuntimeAuraHidden = drag.SetRuntimeAuraHidden
local BeginAuraGroupDrag = drag.BeginAuraGroupDrag
local W8 = "Interface\\Buttons\\WHITE8X8"
local HEADER_H = 18
local PREVIEW_ICONS = 4
local fontStyleCache = setmetatable({}, { __mode = "k" })

local function ApplyCachedFont(fs, size, fontPath, fontFlags, r, g, b, a, useShadow)
    if not fs then return end
    size = tonumber(size) or 14
    if size <= 0 then size = 14 end
    if size < 6 then size = 6 elseif size > 40 then size = 40 end
    local cached = fontStyleCache[fs]
    if cached and cached.path == fontPath and cached.size == size and cached.flags == fontFlags
        and cached.r == r and cached.g == g and cached.b == b and cached.a == a
        and cached.shadow == useShadow then
        return
    end
    if not cached then
        cached = {}
        fontStyleCache[fs] = cached
    end
    if fs.SetFont and (cached.path ~= fontPath or cached.size ~= size or cached.flags ~= fontFlags) then
        SetFontChecked(fs, fontPath, size, fontFlags)
    end
    if fs.SetTextColor and (cached.r ~= r or cached.g ~= g or cached.b ~= b or cached.a ~= a) then
        fs:SetTextColor(r, g, b, a)
    end
    if fs.SetShadowOffset and cached.shadow ~= useShadow then
        if useShadow then fs:SetShadowOffset(1, -1) else fs:SetShadowOffset(0, 0) end
    end
    cached.path, cached.size, cached.flags = fontPath, size, fontFlags
    cached.r, cached.g, cached.b, cached.a, cached.shadow = r, g, b, a, useShadow
end

local function ReadGlobalFontStyle()
    local fontPath, fontFlags, r, g, b, _, useShadow = GetGlobalFontSettings()
    return fontPath or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
        fontFlags or "OUTLINE",
        r or 1, g or 1, b or 1,
        useShadow == true
end

local function StyleLabel(fs)
    if not fs then return end
    local fontPath, fontFlags, _, _, _, useShadow = ReadGlobalFontStyle()
    ApplyCachedFont(fs, 11, fontPath, fontFlags, 0.92, 0.96, 1, 0.95, useShadow)
end

local function EnsureIcon(group, index)
    local icons = group._icons
    if not icons then
        icons = {}
        group._icons = icons
    end
    local icon = icons[index]
    if icon then return icon end

    -- Skins and dispels paint their own borders. The preview needs no backdrop.
    icon = PixelLayoutLeaf(CreateFrame("Frame", nil, group.Body or group))

    local tex = PixelLayoutLeaf(icon:CreateTexture(nil, "BORDER"))
    tex:SetAllPoints(icon)
    tex:SetTexCoord(0, 1, 0, 1)
    icon.Icon = tex

    local shade = PixelLayoutLeaf(icon:CreateTexture(nil, "ARTWORK"))
    shade:SetAllPoints(icon)
    shade:SetColorTexture(0, 0, 0, 0)
    icon.Shade = shade

    -- Preview-only deterministic swipe. The shared preview animation advances
    -- its width; no native Cooldown state survives an Off -> On transition.
    icon.Swipe = AuraPainter.NewSwipe(icon)
    icon.DurationBar = AuraPainter.NewDurationBar(icon)

    local dispelBorder = PixelLayoutLeaf(icon:CreateTexture(nil, "OVERLAY", nil, 2))
    dispelBorder:Hide()
    icon.DispelBorder = dispelBorder

    local cd = PixelLayoutLeaf(icon:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
    if cd.SetDrawLayer then
        cd:SetDrawLayer("OVERLAY", FrameLayers.AURA_COOLDOWN_TEXT_DRAW_SUBLEVEL or 7)
    end
    cd:SetPoint("CENTER", icon, "CENTER", 0, 0)
    icon.CooldownText = cd

    local count = PixelLayoutLeaf(icon:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
    if count.SetDrawLayer then
        count:SetDrawLayer("OVERLAY", FrameLayers.AURA_STACK_DRAW_SUBLEVEL or 6)
    end
    icon.Count = count

    icons[index] = icon
    return icon
end

local function SetProgressWidth(region, pixels)
    if region._msufSamplePixels == pixels then return end
    region._msufSamplePixels = pixels
    region:SetWidth(pixels)
end

local function LayoutPreviewSwipe(icon, cfg, remainingFrac, tick)
    local swipe = icon.Swipe
    if tick then
        if swipe and swipe._msufSampleSize then
            SetProgressWidth(swipe, AuraPainter.SwipeWidth(swipe._msufSampleSize, remainingFrac))
        end
        return
    end
    if not (swipe and cfg.showCooldownSwipe ~= false and not (cfg.showDurationBar == true and cfg.durationBarDisplay == "BAR_ONLY")) then
        if swipe then
            swipe._msufSampleSize = nil
            swipe:Hide()
        end
        return
    end
    local size = math_max(1, (icon.GetWidth and icon:GetWidth()) or 1)
    swipe._msufSampleSize = size
    swipe._msufSamplePixels = PaintSwipe(swipe, icon, size, size, remainingFrac, cfg.cooldownSwipeReverse == true)
    swipe:Show()
end

local ApplyIconZoom = AuraPainter.IconZoom

local function ApplyPreviewText(fs, size, style)
    local cached = fontStyleCache[fs]
    if cached and cached.style == style and cached.size == size then return end
    if not cached then
        cached = {}
        fontStyleCache[fs] = cached
    end
    A3.ApplyAuraTextFont(fs, size, style)
    cached.style, cached.size = style, size
end

local function ApplyPreviewIconText(icon, unit, cfg, index, fonts)
    cfg = cfg or ReadTextConfig(unit)
    local barOnly = cfg.showDurationBar == true and cfg.durationBarDisplay == "BAR_ONLY"
    local hideText = barOnly and MSUF.Client.IsClassic
    if icon.Icon then icon.Icon:SetShown(not barOnly) end
    if icon.Shade then icon.Shade:SetShown(not barOnly) end
    if icon.Count then
        ApplyPreviewText(icon.Count, cfg.stackSize, fonts.stackText)
        PlaceText(icon.Count, icon, cfg.stackAnchor, cfg.stackX, cfg.stackY)
        icon.Count:SetShown(not hideText and cfg.showStackCount ~= false)
    end
    if icon.CooldownText then
        ApplyPreviewText(icon.CooldownText, cfg.cooldownSize, fonts.countdownText)
        PlaceText(icon.CooldownText, icon, cfg.cooldownAnchor, cfg.cooldownX or 0, cfg.cooldownY or 0)
        icon.CooldownText:SetShown(not hideText and cfg.showCooldownText ~= false)
    end
    DispelBorder(icon.DispelBorder, icon, math_max(1, (icon.GetWidth and icon:GetWidth()) or 24),
        not barOnly and cfg.debuffBorderMode or "OFF", cfg.iconShape, index)
    if icon.DurationBar and cfg.showDurationBar ~= true then
        icon.DurationBar:Hide()
    end
end

local function ApplyPreviewDurationBarProgress(icon, cfg, auraState, tick)
    local bar = icon.DurationBar
    if not bar then return end
    local frac
    if cfg.durationBarDirection == "ELAPSED" then
        frac = auraState and auraState.elapsedFrac or 1
    else
        frac = auraState and auraState.remainingFrac or 1
    end
    frac = math_max(0.02, math_min(1, tonumber(frac) or 1))
    if tick and auraState and bar._msufSamplePixels then
        SetProgressWidth(bar, AuraPainter.DurationWidth(bar._msufDurationWidth, bar._msufDurationX, frac))
        return
    end
    -- A static strip has two anchors until its first moving sample.
    bar._msufSamplePixels = LayoutDurationBar(bar, icon, cfg.durationBarPosition, bar._msufDurationHeight, bar._msufDurationX,
        bar._msufDurationWidth, auraState and frac or nil, bar._msufDurationY)
end

local function ApplyPreviewAuraAnimation(group, kind, shownIcons, textCfg, elapsed, tick)
    local icons = group and group._icons
    if not icons then return end
    group._msufA3PreviewAnimated = elapsed ~= nil or MSUF.PreviewAnimation.enabled == true
    local clock = elapsed or (MSUF.PreviewAnimation.enabled and MSUF.PreviewAnimation.Elapsed() or nil)
    local reducedMotion = AuraPainter.PreviewReflowReducedMotion(clock)
    local barLane = group._msufA3AnimationBarLane
    for i = 1, shownIcons do
        local icon = icons[i]
        if icon then
            if barLane then
                local firstCount = group._msufA3AnimationFirstBarCount
                local trailing = firstCount and i > firstCount and group._msufA3AnimationTrailingBarLane
                local lane, auraKind = trailing or barLane, trailing and "debuff" or kind
                local slot = trailing and i - firstCount or i
                local settings = trailing or textCfg
                -- Static bars use the first sample, including after a moving bar returns to the pool.
                AuraPainter.UpdateAuraBarSample(icon, lane, AuraState(icon, auraKind, slot, settings, clock or 0))
            else
                local sampleElapsed, sampleDuration, expired = AuraPainter.UpdatePreviewReflow(icon, clock, reducedMotion)
                local auraState = AuraState(icon, kind, i, textCfg, sampleElapsed or elapsed, sampleDuration, sampleDuration ~= nil)
                if icon.Count then
                    AuraPainter.SetSampleText(icon.Count, not expired and textCfg.showStackCount ~= false
                        and (auraState and auraState.stacks or (i == 1 and "3" or "")) or "")
                end
                if icon.CooldownText then
                    AuraPainter.SetSampleText(icon.CooldownText, not expired and textCfg.showCooldownText ~= false
                        and (auraState and auraState.text or (i == 1 and "1m" or "32")) or "")
                end
                LayoutPreviewSwipe(icon, textCfg, auraState and auraState.remainingFrac, tick)
                if textCfg.showDurationBar == true then ApplyPreviewDurationBarProgress(icon, textCfg, auraState, tick) end
            end
        end
    end
end

local function CreateGroup(unit, kind)
    kind = NormalizeKind(kind)
    EM.groups = EM.groups or {}
    local byUnit = EM.groups[unit]
    if not byUnit then
        byUnit = {}
        EM.groups[unit] = byUnit
    end
    if byUnit[kind] then return byUnit[kind] end

    local spec = GROUPS[kind]
    local snapName = "AuraPreview:" .. tostring(unit) .. ":" .. tostring(kind)
    local group = PixelLayoutRegion(CreateFrame("Button", nil, UIParent, "BackdropTemplate"), true)
    SyncPreviewGroupStrata(group)
    group:SetFrameLevel(900)
    group:SetClampedToScreen(false)
    group:SetMovable(true)
    group:EnableMouse(true)
    if group.SetMouseClickEnabled then group:SetMouseClickEnabled(true) end
    if group.SetMouseMotionEnabled then group:SetMouseMotionEnabled(true) end
    if group.RegisterForClicks then group:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    if group.RegisterForDrag then group:RegisterForDrag("LeftButton") end
    PixelLayoutRegion(group, "SetBackdrop", {
        bgFile = W8, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    group:SetBackdropColor(0.02, 0.03, 0.08, 0.28)
    group:SetBackdropBorderColor(spec.color[1], spec.color[2], spec.color[3], 0.72)

    local header = PixelLayoutRegion(CreateFrame("Frame", nil, group, "BackdropTemplate"))
    header:SetPoint("TOPLEFT", group, "TOPLEFT", 2, -2)
    header:SetPoint("TOPRIGHT", group, "TOPRIGHT", -2, -2)
    header:SetHeight(HEADER_H)
    PixelLayoutRegion(header, "SetBackdrop", { bgFile = W8 })
    header:SetBackdropColor(spec.color[1], spec.color[2], spec.color[3], spec.color[4])
    group.Header = header

    local label = PixelLayoutLeaf(header:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
    label:SetPoint("LEFT", header, "LEFT", 6, 0)
    label:SetPoint("RIGHT", header, "RIGHT", -6, 0)
    label:SetJustifyH("LEFT")
    StyleLabel(label)
    label:SetText(GroupTitle(unit, kind, spec))
    group.Label = label

    local body = PixelLayoutLeaf(CreateFrame("Frame", nil, group))
    body:SetPoint("BOTTOMLEFT", group, "BOTTOMLEFT", 0, 0)
    body:SetSize(1, 1)
    group.Body = body

    group._msufA3Unit = unit
    group._msufA3MoverKind = kind
    group._msufA3SnapName = snapName
    group._msufA3SpecColor = spec.color
    group:Hide()

    group:SetScript("OnMouseDown", AuraGroupMouseDown)
    group:SetScript("OnMouseUp", AuraGroupMouseUp)
    group:SetScript("OnDragStart", function(self)
        BeginAuraGroupDrag(self, true)
    end)
    group:SetScript("OnDragStop", function(self)
        EndAuraGroupDrag(self, "LeftButton")
    end)
    group:SetScript("OnHide", function(self)
        EndAuraGroupDrag(self, "LeftButton", true)
        if drag.OnAuraGroupHidden then drag.OnAuraGroupHidden(self) end
    end)

    local hitbox = PixelLayoutLeaf(CreateFrame("Button", nil, group), true)
    hitbox:SetAllPoints(group)
    hitbox:EnableMouse(true)
    if hitbox.SetMouseClickEnabled then hitbox:SetMouseClickEnabled(true) end
    if hitbox.SetMouseMotionEnabled then hitbox:SetMouseMotionEnabled(true) end
    if hitbox.RegisterForClicks then hitbox:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    if hitbox.RegisterForDrag then hitbox:RegisterForDrag("LeftButton") end
    hitbox._msufA3HitboxOwner = group
    hitbox:SetScript("OnMouseDown", function(self, button)
        local owner = self._msufA3HitboxOwner or self:GetParent()
        AuraGroupMouseDown(owner, button)
    end)
    hitbox:SetScript("OnMouseUp", function(self, button)
        local owner = self._msufA3HitboxOwner or self:GetParent()
        AuraGroupMouseUp(owner, button)
    end)
    hitbox:SetScript("OnDragStart", function(self)
        local owner = self._msufA3HitboxOwner or self:GetParent()
        BeginAuraGroupDrag(owner, true)
    end)
    hitbox:SetScript("OnDragStop", function(self)
        local owner = self._msufA3HitboxOwner or self:GetParent()
        EndAuraGroupDrag(owner, "LeftButton")
    end)
    group.Hitbox = hitbox

    local controller = MSUF.EditModeController
    if controller and controller.OverlapPicker then
        controller.OverlapPicker.Register(group, label, OpenAuraGroupPopup)
        controller.OverlapPicker.AddRegion(group, hitbox)
    end
    byUnit[kind] = group
    return group
end

--- Share the live renderer for matching Glow, Pulse, alpha and effect layers.
--- The dragged preview uses the same Layers.AuraEffectLevel as live frames.
local function ApplyEditModeCustomEffect(group, frame, item)
    local runtime = A3.SpellIndicators
    local owner = group and group._msufA3CustomEffectPreview
    local normalize = runtime and runtime.NormalizeFrameEffect
    local effect = type(normalize) == "function" and normalize(item and item.frame) or nil
    if not (group and frame and effect
        and runtime and type(runtime.ApplyPreviewFrameEffect) == "function") then
        if owner then
            if runtime and type(runtime.HidePreviewFrameEffect) == "function" then
                runtime.HidePreviewFrameEffect(owner)
            else
                owner:Hide()
            end
        end
        return
    end
    if not owner then
        owner = PixelLayoutRegion(CreateFrame("Frame", nil, group))
        owner:EnableMouse(false)
        group._msufA3CustomEffectPreview = owner
    end
    owner:ClearAllPoints()
    owner:SetAllPoints(group)
    runtime.ApplyPreviewFrameEffect(owner, effect, frame)
end

local function FrameRefreshSignature(frame)
    if not frame then return "noframe" end
    local l = frame.GetLeft and frame:GetLeft() or 0
    local t = frame.GetTop and frame:GetTop() or 0
    local w = frame.GetWidth and frame:GetWidth() or 0
    local h = frame.GetHeight and frame:GetHeight() or 0
    return tostring(Round(l or 0)) .. "\031" .. tostring(Round(t or 0))
        .. "\031" .. tostring(Round(w or 0)) .. "\031" .. tostring(Round(h or 0))
        .. "\031" .. tostring(Round(FrameScaleRelativeToUIParent(frame) * 1000))
end

local function EditModeThemeRevision()
    local menu = MSUF.MSUF2
    return tostring((menu and (menu._msuf2MenuDataRevision or menu._msuf2LayoutVersion)) or 0)
end

local function RefreshSignature(unit, kind, cfg, metrics, textCfg, lane, frameSig)
    return tostring(unit) .. "\030" .. tostring(kind) .. "\030" .. tostring(frameSig)
        .. "\030" .. EditModeThemeRevision()
        .. "\030" .. tostring(cfg and cfg.show) .. "\030" .. tostring(metrics and metrics.num or cfg and cfg.max)
        .. "\030" .. tostring(metrics and metrics.layer or cfg and cfg.layer)
        .. "\030" .. tostring(metrics and metrics.spacing or cfg and cfg.spacing)
        .. "\030" .. tostring(metrics and metrics.alpha or cfg and cfg.alpha)
        .. "\030" .. tostring(lane.shownIcons) .. "\030" .. tostring(lane.size)
        .. "\030" .. tostring(lane.step) .. "\030" .. tostring(lane.perRow)
        .. "\030" .. tostring(lane.laneW) .. "\030" .. tostring(lane.laneH)
        .. "\030" .. tostring(lane.growthX) .. "\030" .. tostring(lane.growthY)
        .. "\030" .. tostring(lane.vertical) .. "\030" .. tostring(lane.initialAnchor)
        .. "\030" .. tostring(lane.x) .. "\030" .. tostring(lane.y) .. "\030" .. tostring(lane.anchor)
        .. "\030" .. tostring(metrics and metrics.enabled)
        .. "\030" .. tostring(metrics and metrics.iconZoom or cfg and cfg.iconZoom)
        .. "\030" .. tostring(metrics and metrics.iconShape or cfg and cfg.iconShape)
        .. "\030" .. tostring(textCfg and textCfg.stackSize) .. "\030" .. tostring(textCfg and textCfg.stackX)
        .. "\030" .. tostring(textCfg and textCfg.stackY) .. "\030" .. tostring(textCfg and textCfg.cooldownSize)
        .. "\030" .. tostring(textCfg and textCfg.cooldownX) .. "\030" .. tostring(textCfg and textCfg.cooldownY)
        .. "\030" .. tostring(textCfg and textCfg.cooldownDecimalSeconds)
        .. "\030" .. tostring(textCfg and textCfg.stackAnchor) .. "\030" .. tostring(textCfg and textCfg.cooldownAnchor)
        .. "\030" .. tostring(textCfg and textCfg.showDurationBar) .. "\030" .. tostring(textCfg and textCfg.durationBarHeight)
        .. "\030" .. tostring(textCfg and textCfg.durationBarDisplay) .. "\030" .. tostring(textCfg and textCfg.durationBarPosition)
        .. "\030" .. tostring(textCfg and textCfg.durationBarDirection)
        .. "\030" .. tostring(textCfg and textCfg.showStackCount) .. "\030" .. tostring(textCfg and textCfg.showCooldownText)
        .. "\030" .. tostring(textCfg and textCfg.showCooldownSwipe) .. "\030" .. tostring(textCfg and textCfg.cooldownSwipeReverse)
        .. "\030" .. tostring(textCfg and textCfg.debuffBorderMode)
end

local function ApplyGroupSelectionVisual(group, specColor, chrome, role)
    if not group then return end
    local color = specColor or group._msufA3SpecColor or {}
    if role or group._msufFollower then
        MSUF.EditModeController.Movers.ShowFollower(group, chrome ~= false and role == "follower")
    end
    if role and chrome ~= false then
        if group.SetBackdropBorderColor then
            group:SetBackdropBorderColor(0.42, 0.81, 1, role == "lead" and 1 or 0)
        end
        if group.Header and group.Header.SetBackdropColor then
            group.Header:SetBackdropColor(0.12, 0.42, 0.65, 0.90)
        end
        return
    end
    if group.SetBackdropBorderColor then
        group:SetBackdropBorderColor(color[1] or 1, color[2] or 1, color[3] or 1, chrome and 0.72 or 0)
    end
    if group.Header and group.Header.SetBackdropColor then
        group.Header:SetBackdropColor(color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 0.75)
    end
end

local function PaintGroupSelection(group, selected, role)
    if not group then return end
    group._msufA3Grouped = selected == true or nil
    group._msufA3SelectionRole = role
    ApplyGroupSelectionVisual(group, group._msufA3SpecColor, group._msufA3ChromeMode ~= false, role)
end

--- Edit mode shows draggable chrome (header, tinted backdrop, mouse). The boss
--- page preview renders the same lanes chromeless and click-through so they
--- read as pure aura previews on top of the previewed frames.
local function ApplyGroupChrome(group, spec, chrome)
    if not group or group._msufA3ChromeMode == chrome then return end
    group._msufA3ChromeMode = chrome
    if group.Header then group.Header:SetShown(chrome) end
    if group.SetBackdropColor then group:SetBackdropColor(0.02, 0.03, 0.08, chrome and 0.28 or 0) end
    ApplyGroupSelectionVisual(group, spec and spec.color, chrome, group._msufA3SelectionRole)
    local interactive = chrome == true
    group:EnableMouse(interactive)
    if group.SetMouseClickEnabled then group:SetMouseClickEnabled(interactive) end
    if group.SetMouseMotionEnabled then group:SetMouseMotionEnabled(interactive) end
    local hitbox = group.Hitbox
    if hitbox then
        hitbox:EnableMouse(interactive)
        if hitbox.SetMouseClickEnabled then hitbox:SetMouseClickEnabled(interactive) end
        if hitbox.SetMouseMotionEnabled then hitbox:SetMouseMotionEnabled(interactive) end
    end
end

--- Keep the focused frame and its selected lanes uncovered. Other lanes hide
--- and keep their layout current for the way back.
local onlyFrame, onlyMembers, onlyCount
local function ShowGroup(group)
    group._msufA3Covered = onlyFrame and onlyFrame ~= group
        and not (onlyMembers and onlyMembers[EM.GroupAdapter.KeyFor(group._msufA3Unit, group._msufA3MoverKind)]) or nil
    if group._msufA3Covered then
        group:Hide()
        return
    end
    group:Show()
    if group.Raise then group:Raise() end
end

local function HideGroup(group)
    group._msufA3MenuElapsed = nil
    group._msufA3RefreshSignature, group._msufA3Covered, group._msufA3AnimationTrailingBarLane = nil, nil, nil
    group:Hide()
end

local function ShowOnly(frame, members, count)
    if onlyFrame == frame and onlyMembers == members and (not members or onlyCount == count) then return end
    onlyFrame, onlyMembers, onlyCount = frame, members, count
    if not EM.groups then return end
    for _, byUnit in pairs(EM.groups) do
        for _, group in pairs(byUnit) do
            if group._msufA3Covered or group:IsShown() then ShowGroup(group) end
        end
    end
end

local function GroupsChanged()
    local controller = MSUF.EditModeController
    if controller and controller.Movers then controller.Movers.AuraGroupsChanged() end
end

function EM.HideUnit(unit)
    if IsBossScope(unit) then
        ForEachBossUnit(EM.HideUnit)
        return
    end
    if IsArenaScope(unit) then
        ForEachArenaUnit(EM.HideUnit)
        return
    end
    local byUnit = EM.groups and EM.groups[unit]
    SetRuntimeAuraHidden(unit, false)
    if not byUnit then return end
    for _, group in pairs(byUnit) do
        if group then HideGroup(group) end
    end
    GroupsChanged()
end

--- Resolves the frame a unit's preview lanes sit on. Hides the unit's lanes and
--- returns nil when the unit has nothing to preview.
local function PreviewFrameFor(unit)
    local auras, shared = EnsureDB()
    -- showInEditMode is an edit-mode-only toggle; the boss page preview keeps
    -- rendering lanes regardless because it is the page's whole purpose.
    if not shared or (EditPreviewActive() and shared.showInEditMode == false)
        or (not UnitEnabled(auras, unit) and not UnitHasCustomPreview(unit)) then
        EM.HideUnit(unit)
        return nil
    end

    local frame = GetFrame(unit)
    if not frame then
        EM.HideUnit(unit)
        return nil
    end
    -- Outside edit mode (boss page preview) lanes only make sense on frames the
    -- preview actually shows; edit mode forces its frames visible itself.
    if not EditPreviewActive() and frame.IsShown and not frame:IsShown() then
        EM.HideUnit(unit)
        return nil
    end
    return frame
end

-- One lane's resolved layout, rewritten completely by every ResolveLaneState
-- call and consumed before the next lane resolves.
local PREVIEW_LANE = {}

--- Resolves one lane's layout numbers: the compiled Runtime metrics win and the
--- preview-only fallbacks fill the gaps. Returns the shared PREVIEW_LANE table.
local function ResolveLaneState(unit, kind, spec, cfg, metrics, textCfg, entries, frame)
    local shownIcons
    if entries then
        -- Custom lanes preview the tracked spells 1:1: one icon per
        -- configured spell, capped by the lane's own max.
        shownIcons = math_min((metrics and metrics.num) or cfg.max, #entries)
    else
        shownIcons = math_min(PREVIEW_ICONS, (metrics and metrics.num) or cfg.max)
    end
    if shownIcons < 1 then shownIcons = 1 end
    local size = (metrics and metrics.size) or cfg.size
    local iconH = (metrics and metrics.buttonHeight) or cfg.iconHeight or size
    local step = (metrics and (metrics.stepX or metrics.step)) or (cfg.size + cfg.spacing)
    local stepY = (metrics and metrics.stepY) or (iconH + cfg.spacing)
    local perRow = (metrics and metrics.perRow) or cfg.perRow
    local fallback
    if not metrics then
        fallback = FallbackMetrics(cfg)
        if cfg.reminder == true then
            local verticalReminder = fallback.verticalGrowth == true
            local cols = verticalReminder and 1 or math_min(shownIcons, math_max(Round(perRow), 1))
            local rows = verticalReminder and shownIcons or math_ceil(shownIcons / cols)
            local gap = Clamp(cfg.spacing, 2, 0, 64)
            fallback.width = cols * size + math_max(cols - 1, 0) * gap
            fallback.height = rows * iconH + math_max(rows - 1, 0) * gap
            fallback.padding = 0
        end
    end
    local laneW = (metrics and metrics.width) or (fallback and fallback.width) or cfg.size
    local laneH = (metrics and metrics.height) or (fallback and fallback.height) or cfg.size
    local growthX = (metrics and metrics.growthX) or (fallback and fallback.growthX) or 1
    local growthY = (metrics and metrics.growthY) or (fallback and fallback.growthY) or -1
    local vertical = metrics and metrics.verticalGrowth == true or (fallback and fallback.verticalGrowth == true)
    local initialAnchor = (metrics and metrics.initialAnchor) or (fallback and fallback.initialAnchor) or "TOPLEFT"
    -- Shared icon style + lane padding, 1:1 with the runtime lane. A
    -- bar-only lane renders no icon chrome, so the style stays off.
    local barOnly = textCfg.showDurationBar == true and textCfg.durationBarDisplay == "BAR_ONLY"
    local appearanceKind = cfg.appearanceKind or (kind == "debuff" and "debuff" or "buff")
    local iconStyle = (not barOnly) and LaneIconStyle(metrics, unit, appearanceKind) or nil
    local requestedIconShape = (metrics and metrics.requestedIconShape) or cfg.iconShape
    local iconShape = (metrics and metrics.iconShape) or cfg.iconShape or "RECTANGLE"
    if type(A3.ResolveAuraIconShape) == "function" then
        iconShape = A3.ResolveAuraIconShape(requestedIconShape,
            frame and frame.MSUFSpec and frame.MSUFSpec.portrait and frame.MSUFSpec.portrait.shape)
    end
    textCfg.iconShape = iconShape

    local lane = PREVIEW_LANE
    lane.shownIcons = shownIcons
    lane.auraBar = metrics and metrics.auraBar
    lane.size = size
    lane.iconW, lane.iconH = size, iconH
    lane.step = step
    lane.stepY = stepY
    lane.perRow = perRow
    lane.laneW = laneW
    lane.laneH = laneH
    lane.growthX = growthX
    lane.growthY = growthY
    lane.vertical = vertical
    lane.initialAnchor = initialAnchor
    lane.reminder = cfg.reminder == true
    lane.x = (metrics and metrics.x) or cfg.x
    lane.y = (metrics and metrics.y) or cfg.y
    lane.anchor = (metrics and metrics.anchor) or cfg.anchor
    lane.padding = Clamp(metrics and metrics.padding, 0, 0, 16)
    lane.iconStyle = iconStyle
    lane.iconShape = iconShape
    lane.animateReflow = shownIcons > 0 and not lane.auraBar and not barOnly and not cfg.fixedPreview
    lane.animateAppearance = metrics and metrics.animateAppearance == true
    lane.reflowDuration = appearanceKind == "targetDots" and 18 or nil
    return lane
end

local function PaintEditAuraBar(icon, lane, kind, texture, index)
    AuraPainter.ClearPreviewReflow(icon)
    if icon.Icon then icon.Icon:Hide() end
    if icon.Shade then icon.Shade:Hide() end
    if icon.Swipe then icon.Swipe:Hide() end
    if icon.Count then icon.Count:Hide() end
    if icon.CooldownText then icon.CooldownText:Hide() end
    if icon.DispelBorder then icon.DispelBorder:Hide() end
    if icon.DurationBar then icon.DurationBar:Hide() end
    A3.ApplyIconStyleSkinned(icon, nil, lane.size, lane.iconShape, lane.buttonHeight)
    AuraPainter.PaintAuraBarSample(icon, lane, kind, true, texture, index)
end

--- Sizes, anchors and styles the lane's preview cells and hides the unused ones.
local function HideUnusedIcons(group, count)
    for i = count + 1, #(group._icons or {}) do group._icons[i]:Hide() end
end

local function LayoutJoinedEditSegment(group, lead, bar, kind, texture, count, used, start)
    local config = MSUF.AuraConfig
    local anchor = lead.initialAnchor
    local padX, padY = PaddingInset(anchor, lead.padding or 0)
    for i = 1, count do
        local icon = EnsureIcon(group, used + i)
        local distance = start + config.AuraBarFlowAdvance(lead, bar, i - 1)
        local x, y = config.AuraBarFlowOffset(lead, distance)
        icon:SetAlpha(bar.alpha or 1)
        icon._msufA3JoinedBarAlpha = true
        icon:SetSize(bar.buttonWidth, bar.buttonHeight)
        icon:ClearAllPoints()
        icon:SetPoint(anchor, group.Body or group, anchor, x + padX, y + padY)
        PaintEditAuraBar(icon, bar, kind, texture, i)
        icon:Show()
    end
end

local function LayoutCombinedEditBars(group, unit, cfg, spec, lane)
    local lead, tail = lane.auraBar, lane.trailingAuraBar
    local first = lane.firstBarCount
    local debuff = ReadGroupConfig(unit, "debuff")
    LayoutJoinedEditSegment(group, lead, lead, "buff", cfg.texture or spec.texture, first, 0, 0)
    local start = MSUF.AuraConfig.AuraBarFlowAdvance(lead, lead, first)
    LayoutJoinedEditSegment(group, lead, tail, "debuff", debuff.texture or GROUPS.debuff.texture,
        lane.shownIcons - first, first, start)
    HideUnusedIcons(group, lane.shownIcons)
end

local function LayoutPreviewIcons(group, unit, kind, spec, cfg, metrics, textCfg, entries, lane)
    local size, iconH, perRow, vertical = lane.size, lane.iconH, lane.perRow, lane.vertical
    local initialAnchor, step, stepY = lane.initialAnchor, lane.step, lane.stepY
    local growthX, growthY = lane.growthX, lane.growthY
    local iconStyle, iconShape, shownIcons = lane.iconStyle, lane.iconShape, lane.shownIcons
    local padX, padY = PaddingInset(initialAnchor, lane.padding)
    local fonts = not lane.auraBar and A3.GetAuraFontInputs()
    for i = 1, shownIcons do
        local icon = EnsureIcon(group, i)
        if icon._msufA3JoinedBarAlpha then
            icon:SetAlpha(1)
            icon._msufA3JoinedBarAlpha = nil
        end
        icon:SetSize(lane.auraBar and lane.auraBar.buttonWidth or lane.iconW, iconH)
        icon:ClearAllPoints()
        local col, row = IconGridCoord(i, perRow, vertical)
        local body = group.Body or group
        local x, y = col * step * growthX + padX, row * stepY * growthY + padY
        icon:SetPoint(initialAnchor, body, initialAnchor, x, y)
        if lane.animateReflow then
            local previousCol, previousRow = IconGridCoord(math_max(1, i - 1), perRow, vertical)
            AuraPainter.ConfigurePreviewReflow(icon, body, initialAnchor, i == 1, x, y,
                previousCol * step * growthX + padX, previousRow * stepY * growthY + padY, lane.reflowDuration,
                lane.animateAppearance)
        else
            AuraPainter.ClearPreviewReflow(icon)
        end
        if lane.auraBar then
            PaintEditAuraBar(icon, lane.auraBar, kind, cfg.texture or spec.texture, i)
        else
            AuraPainter.HideAuraBarSample(icon)
            if textCfg.showDurationBar == true then
                AuraPainter.PrepareDurationBar(icon.DurationBar, lane.iconW, iconH, textCfg.durationBarHeight)
            end
            if icon.Icon then
                local entry = entries and entries[i]
                icon.Icon:SetTexture((entry and entry.icon) or cfg.texture or spec.texture)
                ApplyIconZoom(icon.Icon, metrics and metrics.iconZoom or cfg.iconZoom, lane.iconW, iconH)
            end
            if type(A3.ApplyAuraIconShape) == "function" then
                A3.ApplyAuraIconShape(icon, iconShape, nil, icon.Icon, icon.Shade, icon.Swipe)
            end
            ApplyPreviewIconText(icon, unit, textCfg, i, fonts)
            local skinned = A3.ApplyIconStyleSkinned(icon, iconStyle, size, iconShape,
                metrics and metrics.buttonHeight or size, metrics and metrics.buttonWidth or size)
            AuraPainter.SkinLayers(icon.Swipe, skinned)
        end
        icon:Show()
    end

    HideUnusedIcons(group, shownIcons)
end

--- Repositions the lane's group and rebuilds its icons; runs only when the
--- lane's refresh signature changed.
local function ApplyLaneLayout(group, frame, unit, kind, spec, cfg, metrics, textCfg, entries, lane, chrome)
    if group.SetClampedToScreen then group:SetClampedToScreen(false) end
    ApplyGroupScaleForFrame(group, frame)
    group._msufA3PreviewAnchor, group._msufA3PreviewWidth, group._msufA3PreviewHeight = lane.anchor, lane.laneW, lane.laneH
    if cfg.reminder == true then
        local reminder = group._msufA3ReminderPreviewLane
        if not reminder then
            reminder = {}
            group._msufA3ReminderPreviewLane = reminder
        end
        reminder.anchor, reminder.initialAnchor = lane.anchor, lane.initialAnchor
        reminder.size, reminder.iconH = lane.size, lane.iconH
    else
        group._msufA3ReminderPreviewLane = nil
    end
    PositionPreviewGroup(group, frame, lane.anchor, lane.x, lane.y, lane.laneW, lane.laneH)
    group:SetSize(lane.laneW, lane.laneH + HEADER_H)
    if group.Body then group.Body:SetSize(lane.laneW, lane.laneH) end
    if group.Body then
        group.Body:SetAlpha(lane.trailingAuraBar and 1 or Clamp(metrics and metrics.alpha or cfg.alpha, 1, 0, 1))
    end
    local layers = MSUF.UF and MSUF.UF.Layers
    local layer = (metrics and metrics.layer) or cfg.layer
    group:SetFrameLevel(layers and layers.ElementLevel and layers.ElementLevel(layer, 5, 0)
        or (900 + Clamp(layer, 5, 0, 30)))
    if group.Hitbox and group.Hitbox.SetFrameLevel then
        group.Hitbox:SetFrameLevel((group:GetFrameLevel() or 0) + 20)
    end
    if group.Label then
        group.Label:SetText(lane.trailingAuraBar and MSUF.Translate("Combined Aura Bars") or GroupTitle(unit, kind, spec))
        StyleLabel(group.Label)
    end
    ApplyGroupChrome(group, spec, chrome)
    if lane.trailingAuraBar then LayoutCombinedEditBars(group, unit, cfg, spec, lane)
    else LayoutPreviewIcons(group, unit, kind, spec, cfg, metrics, textCfg, entries, lane) end
end

--- Refreshes one aura lane of a unit's preview: hides it when it has nothing to
--- show, otherwise resolves its layout, repaints on a changed signature and
--- advances the animation state.
local function RefreshLane(unit, kind, spec, frame, frameSig, chrome, runtimeConfig, trailingBar, keepMenuClock)
    local cfg = ReadGroupConfig(unit, kind)
    local entries = spec.customIndex and CustomPreviewEntries(unit, kind) or nil
    -- Target DoTs retain their configuration preview while disabled.
    -- Player Defensives obey their master switch in Edit Mode as well.
    local laneShown = cfg.show
        or (unit ~= "player" and spec.preset and entries ~= nil)
    local compiledLanes = runtimeConfig and runtimeConfig.lanes
    if spec.customIndex == 4 and compiledLanes
        and (compiledLanes.defensivePortrait or compiledLanes.targetDotPortrait) then
        laneShown = false
    end
    -- Outside edit mode custom lanes stay strictly 1:1 with the runtime:
    -- nothing tracked means nothing to preview. Placeholder-only custom
    -- lanes exist purely as edit-mode drag surfaces.
    if laneShown and spec.customIndex and not entries and not chrome then laneShown = false end
    local byUnit = EM.groups and EM.groups[unit]
    local group = byUnit and byUnit[kind]
    if not laneShown or cfg.max <= 0 then
        if group then HideGroup(group) end
        return
    end
    group = group or CreateGroup(unit, kind)
    SyncPreviewGroupStrata(group)
    local metrics = group._msufA3PreviewMetrics
    if not runtimeConfig or group._msufA3PreviewConfig ~= runtimeConfig then
        metrics = A3.BuildAuraLaneMetrics(runtimeConfig or unit, kind)
        group._msufA3PreviewConfig, group._msufA3PreviewMetrics = runtimeConfig, metrics
    end
    if metrics and metrics.enabled == false then
        HideGroup(group)
        return
    end

    -- Existing lanes use the compiler-finalized Runtime contract.
    -- ReadTextConfig remains only for edit-only placeholders that do
    -- not have a compiled lane yet.
    local textCfg = (metrics and metrics.textConfig) or ReadTextConfig(unit, kind, cfg.reminder)
    local lane = ResolveLaneState(unit, kind, spec, cfg, metrics, textCfg, entries, frame)
    lane.trailingAuraBar = trailingBar and lane.auraBar and trailingBar or nil
    lane.firstBarCount = nil
    if lane.trailingAuraBar then
        lane.firstBarCount = lane.shownIcons
        lane.shownIcons = lane.shownIcons + math_min(PREVIEW_ICONS, trailingBar.max)
        lane.laneW, lane.laneH = MSUF.AuraConfig.CombinedAuraBarBounds(lane.auraBar, trailingBar)
    end
    local source = compiledLanes and compiledLanes[kind]
    -- Retail pins a lone aura at the lane anchor as an AuraSlot; only flowing lanes have padding.
    if MSUF.Client.IsRetail and source and not lane.trailingAuraBar and A3.IsSingleIconSlot(source) then
        lane.padding, lane.laneW, lane.laneH = 0, source.buttonWidth, source.buttonHeight
    end
    local iconStyle = lane.iconStyle
    local signature = RefreshSignature(unit, kind, cfg, metrics, textCfg, lane, frameSig)
        .. "\030" .. CustomPreviewEntriesSignature(entries) .. "\030" .. tostring(chrome)
        .. "\030" .. tostring(lane.padding) .. "\030" .. tostring(lane.iconH)
        .. "\030" .. tostring(lane.auraBar and lane.auraBar.auraBarFill)
        .. "\030" .. tostring(lane.animateReflow)
        .. "\030" .. tostring(lane.animateAppearance)
        .. "\030" .. tostring(iconStyle and iconStyle.signature)
        .. "\030" .. tostring(A3._nativeVisualInputRev)
    if lane.auraBar then
        local appearance = lane.auraBar.auraBarAppearance
        local visualRevision = A3._nativeColorInteraction and A3._nativeVisualInputRev or A3.GetNativeVisualSignature()
        signature = signature .. "\030" .. tostring(visualRevision)
        if appearance then
            signature = signature .. "\030" .. appearance.signature
            if kind == "debuff" then signature = signature .. "\030" .. A3.GetDispelColorPreviewType() end
        end
    end

    if lane.trailingAuraBar then
        signature = signature .. "\030" .. tostring(lane.firstBarCount) .. "\030" .. trailingBar._msufA3LayoutSignature
            .. "\030" .. A3.GetDispelColorPreviewType()
    end

    local bounds = frame.MSUFNormalOutlineBounds
    -- Coalescing layout requests do not end Menu2's clock. Its scoped stop restores static samples.
    local menuElapsed = group._msufA3MenuElapsed
    if menuElapsed and (not keepMenuClock or MSUF.PreviewAnimation.source == "edit_mode") then
        group._msufA3MenuElapsed, menuElapsed = nil, nil
    end
    local layoutChanged = group._msufA3RefreshSignature ~= signature or group._msufA3OutlineRevision ~= (bounds and bounds.revision)
        or not (group._msufA3Covered or group.IsShown and group:IsShown())
    if not lane.auraBar and textCfg.showDurationBar == true then
        local r, g, b = A3.GetDurationBarColor()
        if r ~= group._msufStripR or g ~= group._msufStripG or b ~= group._msufStripB then
            group._msufStripR, group._msufStripG, group._msufStripB = r, g, b
            if not layoutChanged then
                for i = 1, lane.shownIcons do group._icons[i].DurationBar:SetVertexColor(r, g, b, 0.92) end
            end
        end
    end
    if layoutChanged then
        group._msufA3RefreshSignature = signature
        group._msufA3OutlineLane = MSUF.Client.IsRetail and not lane.auraBar and source or nil
        if group._msufA3OutlineLane then
            local iw, ih, padding, gap, width, height = A3.OutlineLaneMetrics(frame, source, 1)
            if iw then
                lane.iconW, lane.iconH, lane.padding = iw, ih, padding
                lane.step, lane.stepY, lane.laneW, lane.laneH = iw + gap, ih + gap, width, height
            end
        end
        ApplyLaneLayout(group, frame, unit, kind, spec, cfg, metrics, textCfg, entries, lane, chrome)
        bounds = frame.MSUFNormalOutlineBounds
        group._msufA3OutlineRevision = bounds and bounds.revision
    elseif not spec.customIndex and not group._msufA3PreviewAnimated and MSUF.PreviewAnimation.enabled ~= true then
        -- Animation has its own tick; a refresh of unchanged standard lanes
        -- keeps those pixels and their pooled icons instead of restarting them.
        ShowGroup(group)
        return
    end

    -- Cache the already-resolved lane state so Menu2's existing
    -- animation tick can advance only these visible regions.  It must
    -- not rerun DB reads, metrics, anchoring, or a full RefreshUnit at
    -- 20 Hz merely to keep Edit Mode in phase with the menu preview.
    local shownIcons = lane.shownIcons
    group._msufA3AnimationKind = kind
    group._msufA3AnimationShownIcons = shownIcons
    group._msufA3AnimationTextConfig = textCfg
    group._msufA3AnimationBarLane = lane.auraBar
    group._msufA3AnimationFirstBarCount = lane.firstBarCount
    group._msufA3AnimationTrailingBarLane = lane.trailingAuraBar
    if not menuElapsed or layoutChanged then
        local tick = not layoutChanged and MSUF.PreviewAnimation.enabled == true
        ApplyPreviewAuraAnimation(group, kind, shownIcons, textCfg, menuElapsed, tick)
    end
    if spec.customIndex then ApplyEditModeCustomEffect(group, frame, CustomItem(unit, spec.customIndex, false)) end
    ShowGroup(group)
end

function EM.RefreshUnit(unit, keepMenuClock)
    if not unit then return end
    if IsBossScope(unit) then
        ForEachBossUnit(EM.RefreshUnit)
        return
    end
    if IsArenaScope(unit) then
        ForEachArenaUnit(EM.RefreshUnit)
        return
    end
    if not UnitPreviewActive(unit) then
        EM.HideUnit(unit)
        return
    end

    local frame = PreviewFrameFor(unit)
    if not frame then return end

    SetRuntimeAuraHidden(unit, true)
    local frameSig = FrameRefreshSignature(frame)

    local chrome = EditPreviewActive()
    local runtimeConfig = A3.ResolveUnitFrameConfig(unit, frame.MSUFSpec)
    local _, trailingBar = MSUF.AuraConfig.CombinedAuraBarLanes(runtimeConfig and runtimeConfig.lanes)
    for kind, spec in pairs(GROUPS) do
        if trailingBar and kind == "debuff" then
            local byUnit = EM.groups and EM.groups[unit]
            local group = byUnit and byUnit.debuff
            if group then HideGroup(group) end
        else
            RefreshLane(unit, kind, spec, frame, frameSig, chrome, runtimeConfig, kind == "buff" and trailingBar or nil, keepMenuClock)
        end
    end
    GroupsChanged()
end

function EM.RefreshAll()
    for i = 1, #AURA_UNITS do
        EM.RefreshUnit(AURA_UNITS[i])
    end
end

function EM.HideAll()
    -- A unit without a preview lane has no group, but its live auras were hidden too.
    for i = 1, #AURA_UNITS do
        EM.HideUnit(AURA_UNITS[i])
    end
end


return {
    ApplyPreviewAuraAnimation = ApplyPreviewAuraAnimation,
    PaintGroupSelection = PaintGroupSelection,
    ShowOnly = ShowOnly,
}
end
