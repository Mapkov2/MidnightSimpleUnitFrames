--- Guardian Druid Ironfur duration tracker.
--- Each successful Ironfur cast owns one estimated lifetime marker. The
--- moving display is active-only and never reads restricted aura durations.

local _, MSUF = ...
local FILE = "ClassPower/MSUF_CP_Ironfur.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)

local modeBuilders = MSUF.Require("MSUF_CP_CONST", FILE).BuilderRegistry("MSUF_CP_MODE_BUILDERS")

local IRONFUR_SPELL = 192081
local URSOCS_ENDURANCE = 393611
local GUARDIAN_OF_ELUNE = 155578
local MANGLE_SPELL = 33917
local FRENZIED_REGENERATION = 22842
local GOE_BONUS = 3
local GOE_WINDOW = 15
local MOTION_INTERVAL = 1 / 30
local MAX_TRACKED_CASTS = 32
local HASH_WIDTH = 2

modeBuilders.IRONFUR = function(E)
--- Bound by IRONFUR (Druids only, built on the first Guardian refresh): the
--- controller's state and helpers.
local CP, CPK, CP_CheckAutoHide, EnsureMainText, ApplyFont, _cpDB
local GetTime, C_SpellBook = E.GetTime or GetTime, E.C_SpellBook or C_SpellBook
local NotSecret = E.NotSecret or MSUF.Secrets.NotSecret
local tostring, type = tostring, type

--- Tracker state. ResetTrackerState gives every build a fresh copy.
local active, eventsBound, elapsed, goeUntil
local tickEnds, tickDurations, tickCount
local hashes, visibleHashCount
local seenGUID, seenRing, seenWrite, seenCount
local cachedWidth, cachedHeight, fillReverse
local layoutDirty, staticDirty, configDirty
local showHashes, baseDuration, guardianOfEluneKnown
local cachedVisual, visualVersion, lastCount
local eventFrame, motionFrame, motionGroup

local function StartMotion()
    if not motionFrame then return end
    motionFrame:Show()
    if motionGroup and (not motionGroup.IsPlaying or not motionGroup:IsPlaying()) then
        motionGroup:Play()
    end
end

local function StopMotion()
    if motionGroup then motionGroup:Stop() end
    if motionFrame then motionFrame:Hide() end
end

local function ResetTrackerState()
    active, eventsBound, elapsed, goeUntil = false, false, 0, 0
    tickEnds, tickDurations, tickCount = {}, {}, 0
    hashes, visibleHashCount = {}, 0
    seenGUID, seenRing, seenWrite, seenCount = {}, {}, 1, 0
    cachedWidth, cachedHeight, fillReverse = 0, 0, false
    layoutDirty, staticDirty, configDirty = true, true, true
    showHashes, baseDuration, guardianOfEluneKnown = true, 7, false
    cachedVisual, visualVersion, lastCount = nil, -1, -1
end

local function IsKnown(spellID)
    local known = C_SpellBook and C_SpellBook.IsSpellKnown
    return type(known) == "function" and known(spellID) == true
end

local function ClearSeenGUIDs()
    for i = 1, MAX_TRACKED_CASTS do
        local guid = seenRing[i]
        if guid then
            seenGUID[guid] = nil
            seenRing[i] = nil
        end
    end
    seenWrite, seenCount = 1, 0
end

local function CastGUIDSeen(guid)
    if not NotSecret(guid) or not guid then return false end
    if seenGUID[guid] then return true end
    if seenCount >= MAX_TRACKED_CASTS then
        local old = seenRing[seenWrite]
        if old then seenGUID[old] = nil end
    else
        seenCount = seenCount + 1
    end
    seenRing[seenWrite] = guid
    seenGUID[guid] = true
    seenWrite = (seenWrite % MAX_TRACKED_CASTS) + 1
    return false
end

local function PaintHash(pool, shown, bar, fraction, width, height, owner)
    local tex = pool[shown]
    if not tex then
        tex = PixelLayoutRegion(bar:CreateTexture(nil, "OVERLAY", nil, 7), true)
        tex:SetTexture("Interface\\Buttons\\WHITE8x8")
        tex:SetVertexColor(1, 1, 1, 0.9)
        if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
        if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
        pool[shown] = tex
        -- The line clips to the class resources' shape (UnitFrames/Effects/MSUF_UF_RoundedResources.lua).
        local rounded = MSUF.RoundedSurface
        if rounded and rounded.ClipClassPowerOverlay then rounded.ClipClassPowerOverlay(owner, tex) end
    end
    local x, limit = fraction * width, width - HASH_WIDTH
    if x > limit then x = limit end
    if fillReverse then x = limit - x end
    tex:ClearAllPoints()
    if tex._msufIronfurHeight ~= height then
        tex._msufIronfurHeight = height
        tex:SetSize(HASH_WIDTH, height)
    end
    tex:SetPoint("TOPLEFT", bar, "TOPLEFT", x, 0)
    if not tex._msufIronfurShown then
        tex._msufIronfurShown = true
        tex:Show()
    end
end

local function CopyHash(bar, shown, fraction, owner)
    local pool = bar._cpHashes
    if not pool then
        pool = {}
        bar._cpHashes = pool
    end
    PaintHash(pool, shown, bar, fraction, bar._cpHashWidth, bar._cpHashHeight, owner)
end

local function HideCopyHashes(view, from)
    local bar = view and view.bars[1]
    local pool = bar and bar._cpHashes
    if not pool then return end
    for i = from, #pool do
        if pool[i]._msufIronfurShown then
            pool[i]._msufIronfurShown = nil
            pool[i]:Hide()
        end
    end
end

local function HideHashes(from)
    from = from or 1
    for i = from, visibleHashCount do
        local tex = hashes[i]
        if tex._msufIronfurShown then
            tex._msufIronfurShown = nil
            tex:Hide()
        end
    end
    if CP.outputs then
        HideCopyHashes(CP.outputs.target, from)
        HideCopyHashes(CP.outputs.plate, from)
    end
    if from <= visibleHashCount then visibleHashCount = from - 1 end
end

local function ClearState()
    for i = tickCount, 1, -1 do
        tickEnds[i] = nil
        tickDurations[i] = nil
    end
    tickCount = 0
    goeUntil = 0
    elapsed = 0
    lastCount = -1
    ClearSeenGUIDs()
    HideHashes(1)
    StopMotion()
end

local function ApplyState(bar, visual, count, force)
    local version = visual and visual.version or 0
    local visualChanged = visualVersion ~= version
    local countChanged = lastCount ~= count
    if not (force or visualChanged or countChanged) then return end

    if visualChanged or force then
        local r = visual and visual.baseR or 1
        local g = visual and visual.baseG or 0.49
        local b = visual and visual.baseB or 0.04
        bar:SetStatusBarColor(r, g, b, 1)
        if bar._cpPaint then bar:_cpPaint("SetStatusBarColor", r, g, b, 1) end
        if bar._bg then
            local br, bg, bb = visual and visual.bgR or 0, visual and visual.bgG or 0, visual and visual.bgB or 0
            local ba = visual and visual.bgAlpha or 0.3
            bar._bg:SetVertexColor(br, bg, bb, ba)
            if bar._bg._cpPaint then bar._bg:_cpPaint("SetVertexColor", br, bg, bb, ba) end
        end
    end
    local alpha = count > 0 and (visual and visual.filledAlpha or 1) or (visual and visual.emptyAlpha or 0.3)
    bar:SetAlpha(alpha)
    if bar._cpPaint then bar:_cpPaint("SetAlpha", alpha) end

    local text = CP.text
    if visual and visual.showText == true then
        local created
        if not text and EnsureMainText then text, created = EnsureMainText() end
        if created and ApplyFont then ApplyFont() end
        if text then
            local value = count > 0 and tostring(count) or ""
            text:SetText(value)
            if text._cpPaint then text:_cpPaint("SetText", value) end
            text:SetShown(count > 0)
            if text._cpPaint then text:_cpPaint("SetShown", count > 0) end
        end
    elseif text then
        text:Hide()
        if text._cpPaint then text:_cpPaint("Hide") end
    end

    -- Ironfur stacks without a maximum, so it is never full.
    if CP_CheckAutoHide then CP_CheckAutoHide(count) end
    visualVersion, lastCount = version, count
end

local function Update()
    local bar = CP and CP.bars and CP.bars[1]
    if not (active and CP.visible and CP.renderMode == CPK.MODE.IRONFUR and bar) then
        HideHashes(1)
        StopMotion()
        return false
    end

    local now = GetTime()
    local i = 1
    while i <= tickCount do
        if tickEnds[i] <= now then
            tickEnds[i] = tickEnds[tickCount]
            tickDurations[i] = tickDurations[tickCount]
            tickEnds[tickCount] = nil
            tickDurations[tickCount] = nil
            tickCount = tickCount - 1
        else
            i = i + 1
        end
    end

    local forceState = false
    if staticDirty then
        staticDirty = false
        forceState = true
        bar:SetMinMaxValues(0, 1)
        if bar._cpPaint then bar:_cpPaint("SetMinMaxValues", 0, 1) end
        bar:Show()
        if bar._cpPaint then bar:_cpPaint("Show") end
        for barIndex = 2, CP.maxBars or 1 do
            if CP.bars[barIndex] then CP.bars[barIndex]:Hide() end
        end
        for tickIndex = 1, #(CP.ticks or {}) do
            if CP.ticks[tickIndex] then CP.ticks[tickIndex]:Hide() end
        end
    end
    if configDirty then
        configDirty = false
        showHashes = not (_cpDB.bars and _cpDB.bars.guardianIronfurShowHashLines == false)
        baseDuration = IsKnown(URSOCS_ENDURANCE) and 9 or 7
        guardianOfEluneKnown = IsKnown(GUARDIAN_OF_ELUNE)
        if not guardianOfEluneKnown then goeUntil = 0 end
        cachedVisual = CP.visual
        forceState = true
    end

    if showHashes and tickCount > 0 and layoutDirty then
        cachedWidth = (bar.GetWidth and bar:GetWidth()) or 0
        cachedHeight = (bar.GetHeight and bar:GetHeight()) or 0
        fillReverse = _cpDB.bars and _cpDB.bars.classPowerFillReverse == true
        layoutDirty = false
    end
    local width, height = cachedWidth, cachedHeight
    local renderHashes = showHashes and width > 0 and height > 0
    local maxFraction, shown = 0, 0

    for tickIndex = 1, tickCount do
        local duration = tickDurations[tickIndex]
        local fraction = (tickEnds[tickIndex] - now) / duration
        if fraction > maxFraction then maxFraction = fraction end
        if renderHashes then
            shown = shown + 1
            PaintHash(hashes, shown, bar, fraction, width, height, CP)
            if bar._cpTarget then CopyHash(bar._cpTarget, shown, fraction, CP.outputs and CP.outputs.target) end
            if bar._cpPlate then CopyHash(bar._cpPlate, shown, fraction, CP.outputs and CP.outputs.plate) end
        end
    end
    if shown < visibleHashCount then HideHashes(shown + 1) end
    visibleHashCount = shown

    if forceState or lastCount ~= tickCount then
        ApplyState(bar, cachedVisual, tickCount, forceState)
    end
    bar:SetValue(maxFraction)
    if bar._cpPaint then bar:_cpPaint("SetValue", maxFraction) end
    if tickCount == 0 then StopMotion() end
    return tickCount > 0
end

local function OnMotionLoop()
    Update()
end

local function OnMotionShow()
    if tickCount > 0 and motionGroup and (not motionGroup.IsPlaying or not motionGroup:IsPlaying()) then
        motionGroup:Play()
    end
end

local function OnMotionUpdate(_, delta)
    elapsed = elapsed + delta
    if elapsed < MOTION_INTERVAL then return end
    elapsed = elapsed % MOTION_INTERVAL
    Update()
end

local function OnTrackerEvent(_, event, unit, castGUID, spellID)
    if event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" then
        ClearState()
        Update()
        return
    end
    if event ~= "UNIT_SPELLCAST_SUCCEEDED" or unit ~= "player" then return end
    if not NotSecret(spellID) then return end
    if spellID ~= IRONFUR_SPELL and spellID ~= MANGLE_SPELL and spellID ~= FRENZIED_REGENERATION then return end
    if CastGUIDSeen(castGUID) then return end
    local now = GetTime()
    if spellID == IRONFUR_SPELL then
        local duration = baseDuration
        local hasGoE = goeUntil > now and guardianOfEluneKnown
        if hasGoE then
            duration = duration + GOE_BONUS
            goeUntil = 0
        end
        if tickCount < MAX_TRACKED_CASTS then
            tickCount = tickCount + 1
        else
            local earliest = 1
            for i = 2, tickCount do
                if tickEnds[i] < tickEnds[earliest] then earliest = i end
            end
            tickEnds[earliest] = tickEnds[tickCount]
            tickDurations[earliest] = tickDurations[tickCount]
        end
        tickEnds[tickCount] = now + duration
        tickDurations[tickCount] = duration
        StartMotion()
        Update()
    elseif spellID == MANGLE_SPELL and guardianOfEluneKnown then
        goeUntil = now + GOE_WINDOW
    elseif spellID == FRENZIED_REGENERATION then
        goeUntil = 0
    end
end

--- Ironfur paints pip 1, its background, the other pips' visibility and
--- the count text directly, not through the stamp helpers of
--- MSUF_CP_Modes.lua. When it hands the bar back (Bear -> Cat), those
--- stamps no longer describe the widgets: clear them so the next mode's
--- painter writes every field again instead of skipping it.
local function ReleasePaintStamps()
    local bars = CP and CP.bars
    local bar = bars and bars[1]
    if bar then
        bar._msufCPR, bar._msufCPG, bar._msufCPB, bar._msufCPA = nil, nil, nil, nil
        bar._msufCPAlpha, bar._msufCPValue = nil, nil
        bar._msufCPMin, bar._msufCPMax = nil, nil
        bar._msufCPShown, bar._msufCPVisualVersion = nil, nil
        local bg = bar._bg
        if bg then bg._msufCPR, bg._msufCPG, bg._msufCPB, bg._msufCPA = nil, nil, nil, nil end
    end
    for barIndex = 2, (bars and CP.maxBars) or 1 do
        if bars[barIndex] then bars[barIndex]._msufCPShown = nil end
    end
    local text = CP and CP.text
    if text then text._msufCPText, text._msufCPShown = nil, nil end
end

local function SetActive(want)
    want = want == true
    layoutDirty = true
    staticDirty = true
    configDirty = true
    visualVersion = -1
    lastCount = -1
    if active == want then
        if active then Update() end
        return
    end
    active = want
    if want then
        if not eventsBound then
            eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
            eventFrame:RegisterEvent("PLAYER_DEAD")
            eventFrame:RegisterEvent("PLAYER_ALIVE")
            eventsBound = true
        end
        Update()
    else
        if eventsBound then
            eventFrame:UnregisterAllEvents()
            eventsBound = false
        end
        ClearState()
        ReleasePaintStamps()
    end
end

local function InvalidateLayout()
    layoutDirty = true
    staticDirty = true
end

local function InvalidateConfig()
    configDirty = true
end

local function RefreshVisual()
    cachedVisual = CP.visual
    visualVersion = -1
    lastCount = -1
    Update()
end

local function IsActive() return active end

-- Combat and Edit Mode change visibility even when the cached Ironfur count does not.
-- The controller calls this only on its combat lifecycle events and when Edit Mode closes.
local function RefreshVisibility()
    if CP_CheckAutoHide then CP_CheckAutoHide(tickCount) end
end

local function PaintSample(sample)
    active = true
    layoutDirty, staticDirty, configDirty = true, true, true
    tickCount = math.min(MAX_TRACKED_CASTS, sample.count or 3)
    local now = GetTime()
    for i = 1, tickCount do
        local tick = sample.ironfur and sample.ironfur[i]
        tickDurations[i] = tick and tick.duration or 7
        tickEnds[i] = tick and tick.expires or (now + tickDurations[i] * i / (tickCount + 1))
    end
    return Update()
end

local API = {
    PaintSample = PaintSample,
    Update = Update,
    SetActive = SetActive,
    InvalidateLayout = InvalidateLayout,
    InvalidateConfig = InvalidateConfig,
    RefreshVisual = RefreshVisual,
    RefreshVisibility = RefreshVisibility,
    IsActive = IsActive,
}

    if E.PLAYER_CLASS ~= "DRUID" then return nil end
    CP, CPK, _cpDB = E.CP, E.CPK, E._cpDB
    GetTime = E.GetTime or GetTime
    CP_CheckAutoHide, EnsureMainText = E.CP_CheckAutoHide, E.EnsureMainText
    ApplyFont = E.ApplyFont
    ResetTrackerState()
    if E.sample then
        motionFrame = E.motionFrame
        return API
    end
    eventFrame = CreateFrame("Frame")
    motionFrame = CreateFrame("Frame")
    motionFrame:Hide()
    if motionFrame.CreateAnimationGroup then
        local group = motionFrame:CreateAnimationGroup()
        if group and group.SetLooping and group.CreateAnimation and group.SetScript and group.Play and group.Stop then
            local anim = group:CreateAnimation("Animation")
            if anim and anim.SetDuration then
                group:SetLooping("REPEAT")
                anim:SetDuration(MOTION_INTERVAL)
                group:SetScript("OnLoop", OnMotionLoop)
                motionFrame:SetScript("OnShow", OnMotionShow)
                motionGroup = group
            end
        end
    end
    if not motionGroup then
        motionFrame:SetScript("OnUpdate", OnMotionUpdate)
    end
    eventFrame:SetScript("OnEvent", OnTrackerEvent)
    return API
end
