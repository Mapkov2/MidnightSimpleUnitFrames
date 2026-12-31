local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local FILE = "Shell/Menu2/Preview/MSUF_Menu2_GlobalCastbars_Preview.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)

-- Menu2 global Castbars page preview.
-- Owns the page-local preview state (selected unit/type, replayed interrupt), the
-- deferred page-work scheduler and the animated castbar preview built into the
-- Castbar page's fixed Preview slot. Split from MSUF_Menu2_GlobalCastbars.lua: it
-- loads right before that page and publishes through M.GlobalPage, so the page
-- keeps picking the same names from one table.
-- The cast itself is the engine's castbar scene (root:Castbar), so the preview
-- reads every look setting the way the live castbar does. This file keeps the
-- chrome: unit and cast type selection, the interrupt replay with its shake, the
-- progress loop, the empower stage blink timing and the fit-to-row scale.
local W = M.Widgets
local T = M.Theme
local GP = M.GlobalPage or {}
M.GlobalPage = GP
local CastbarPreview = MSUF.UFPreviewCastbar or {}
local floor = math.floor
local max = math.max
local min = math.min
local C_Timer = M.MenuTimer or C_Timer
local G, ReadG, ReadGBool, ControlMeta, RegisterControl = GP.G, GP.ReadG, GP.ReadGBool, GP.ControlMeta, GP.RegisterControl
local CASTBAR_ACTION_BY_PATH = {
    ["focus_kick.reset_position"] = "reset_focus_kick_position",
}
local function Meta(path, classification, exact)
    local resolved = {}
    if type(exact) == "table" then
        for key, value in pairs(exact) do resolved[key] = value end
    end
    resolved.actionKey = resolved.actionKey or CASTBAR_ACTION_BY_PATH[path]
    return ControlMeta("opt_castbar", "global", path, classification, resolved)
end
local CASTBAR_PREVIEW_UNITS = M.KeySetFromWords "player target focus boss arena"
-- Empowered casts are an Evoker mechanic, Midnight only: the same client gate as
-- the castbar page's Empowered Casts section (MSUF.Client.HasEmpoweredCasts).
local CASTBAR_PREVIEW_EMPOWERED = MSUF.Client.HasEmpoweredCasts ~= false and MSUF.Client.IsClassic ~= true
local CASTBAR_PREVIEW_TYPES = M.KeySetFromWords(CASTBAR_PREVIEW_EMPOWERED and "normal channel empowered" or "normal channel")
local partForKind = { normal = "Castbar", channel = "Channel ticks", empowered = "Empowered Casts" }
local kindForPart = { Castbar = "normal", ["Channel ticks"] = "channel", ["Empowered Casts"] = "empowered",
    ["Interrupt and latency"] = "normal" }
function GP.IsEditorCastbarPart(part)
    return kindForPart[part] ~= nil or part == "GCD bar"
end
local CASTBAR_PAGE_WORK_DELAY = 0.04
local CASTBAR_PREVIEW_REFRESH_INTERVAL = 1 / 30
local CASTBAR_PREVIEW_ANIMATION_INTERVAL = 1 / 20
local castbarPageWorkPending = {}
local function ScheduleCastbarPageWork(key, delay, fn)
    if type(fn) ~= "function" then return end
    key = key or fn
    local task = castbarPageWorkPending[key]
    if task and task.active then return end
    if C_Timer and C_Timer.After then
        castbarPageWorkPending[key] = C_Timer.After(delay or CASTBAR_PAGE_WORK_DELAY, fn)
    else
        fn()
    end
end
local function NormalizeCastbarPreviewUnit(unit)
    unit = tostring(unit or ""):lower()
    if unit == "boss1" or unit == "bosses" or unit == "boss frames" then unit = "boss" end
    if unit == "arena1" or unit == "arenas" or unit == "arena frames" then unit = "arena" end
    if M.SupportsUnitPage and not M.SupportsUnitPage("uf_" .. unit) then return "player" end
    return CASTBAR_PREVIEW_UNITS[unit] and unit or "player"
end
local function NormalizeCastbarPreviewType(kind)
    kind = tostring(kind or ""):lower()
    if kind == "channeled" or kind == "channelled" then kind = "channel" end
    if kind == "empower" or kind == "empowerment" then kind = "empowered" end
    return CASTBAR_PREVIEW_TYPES[kind] and kind or "normal"
end
local function ResetEmpowerBlinkState(target)
    if not target then return end
    target._blinkStage, target._blinkStart, target._blinkUntil = nil, nil, nil
    target._lastEmpowerStageTick, target._lastEmpowerProgress = nil, nil
end
function GP.ActiveCastbarPreview()
    local entry = M.cache and M.cache.frame_defaults
    local ui = entry and entry.editorUI
    local preview = ui and ui.castPreview
    if preview and preview.editorHost:IsVisible() then return preview end
end
function M.SetCastbarPreviewUnit(unit)
    unit = NormalizeCastbarPreviewUnit(unit)
    M._msuf2CastbarPreviewUnit = unit
    local preview = GP.ActiveCastbarPreview()
    if preview then
        preview.castUnit = unit
        if preview.part == "GCD bar" then preview:SelectExample("Castbar") else preview:ShowPart(preview.part) end
        -- The unit decides whether the interrupt-ready box is drawn, so whether its offset rows are listed (UnitEditor PreviewField).
        M.cache.frame_defaults.editorUI:RefreshSelection()
    end
    -- The unit also retargets the out-of-menu castbar preview, as the 7.0 page's unit segment did.
    if M.activeKey == "frame_defaults" then M.RequestBossPagePreviewForKey("frame_defaults") end
    return true, unit
end
function M.SetCastbarPreviewType(kind, progress)
    -- Preview type changes are local UI state. They simulate normal/channel/empowered casts
    -- without mutating live unit castbar runtime state.
    kind = NormalizeCastbarPreviewType(kind)
    M._msuf2CastbarPreviewType = kind
    local preview = GP.ActiveCastbarPreview()
    if preview then
        preview.nextProgress = tonumber(progress) or 0
        preview:SelectExample(partForKind[kind])
    end
    return true, kind
end
function M.PlayCastbarPreviewInterrupt()
    local preview = GP.ActiveCastbarPreview()
    if preview and kindForPart[preview.part] then
        preview:PlayShake(tonumber(ReadG("castbarShakeStrength", 8)) or 8, true)
        return true
    end
    return false
end
-- What a castbar write runs once its value is saved: the preview redraw and the runtime providers behind it. The 7.0 page and the
-- editor's rows (Specs/MSUF_Menu2_Specs_Castbar.lua, _CastbarGlobal.lua) share this one set. ScheduleCastbarPageWork drops a request
-- whose key is already pending, so a caller never keeps a "queued" flag of its own.
GP.CAST_TIP = { hook = true, titleAsLine = true, labelHit = true, owner = "ANCHOR_RIGHT" }
-- A runtime provider resolves on its first use and is read from this table after, so a slider drag does not pay a Require per step.
local providers = {}
function GP.Provider(name)
    local provider = providers[name]
    if not provider then
        provider = MSUF.Require(name, FILE)
        providers[name] = provider
    end
    return provider
end
local Provider = GP.Provider
function GP.RefreshCastPreview()
    local preview = GP.ActiveCastbarPreview()
    if not preview then return end
    MSUF.Castbars.Config.Compile("style")
    preview:Refresh()
end
function GP.RequestCastPreviewRefresh()
    if GP.ActiveCastbarPreview() then
        ScheduleCastbarPageWork("MSUF2_CASTBAR_PAGE_PREVIEW", CASTBAR_PREVIEW_REFRESH_INTERVAL, GP.RefreshCastPreview)
    end
end
function GP.ShakeCastPreview(strength)
    local preview = GP.ActiveCastbarPreview()
    if preview then preview:PlayShake(strength, false) end
end
function GP.ShowEmpoweredPreview() M.SetCastbarPreviewType("empowered", 0.62) end
-- Publish the new look before combat can defer the queued castbar work.
function GP.ApplyKickReady()
    MSUF.ApplyService.PublishInterruptSettings()
    GP.RequestCastPreviewRefresh()
end
-- The queued appearance pass notifies consumers once with the final look.
function GP.ApplyCastbarKickReady()
    MSUF.Castbars.KickReady.RefreshEngine()
    GP.RequestCastPreviewRefresh()
end
local function UpdateFocusKickOptions() Provider("MSUF_UpdateFocusKickIconOptions")() end
local function ApplyFocusKickTimeFont() Provider("MSUF_FocusKick_ApplyTimeTextFont")() end
function GP.ApplyFocusKickOptions()
    ScheduleCastbarPageWork("MSUF2_FOCUS_KICK_OPTIONS", CASTBAR_PAGE_WORK_DELAY, UpdateFocusKickOptions)
end
function GP.FocusKickTextChanged()
    ScheduleCastbarPageWork("MSUF2_FOCUS_KICK_TEXT_FONT", CASTBAR_PAGE_WORK_DELAY, ApplyFocusKickTimeFont)
    GP.ApplyFocusKickOptions()
end
function GP.FocusKickCastbarChanged()
    MSUF.Castbars.Config.Refresh()
    Provider("MSUF_FocusKickDriver_ForceUpdate")()
end
function GP.FocusKickToggled(enabled)
    Provider("MSUF_FocusKickDriver_ForceUpdate")()
    MSUF.Castbars.KickReady.RefreshEngine()
    GP.ApplyFocusKickOptions()
    if not enabled then Provider("MSUF_FocusKick_SetPreviewEnabled")(false) end
end
local function ReadPreviewCastbarSize(unit, g)
    local fallbackW, fallbackH = 271, 18
    if unit == "target" then fallbackW = 272
    elseif unit == "focus" then fallbackW = 175
    elseif unit == "boss" or unit == "arena" then fallbackW, fallbackH = 176, 12 end
    return CastbarPreview.ReadSize(unit, g,
        tonumber(ReadG("castbarGlobalWidth", fallbackW)) or fallbackW,
        tonumber(ReadG("castbarGlobalHeight", fallbackH)) or fallbackH)
end
local function BeginShake(self, strength, interrupted)
    local now = GetTime and GetTime() or 0
    if interrupted then
        local duration = max(0, min(5, tonumber(ReadG("castbarInterruptFeedbackDuration", 0.5)) or 0.5))
        self.interruptUntil = now + duration
        -- Interrupt colour and duration are independent of motion. The strength slider auditions it directly.
        if not ReadGBool("castbarInterruptShake", true) then
            self.shakeUntil = nil
            self:SetRowOffset(0)
            return
        end
    end
    self.shakeStrength = max(0, tonumber(strength) or tonumber(ReadG("castbarShakeStrength", 8)) or 8)
    self.shakeStart, self.shakeUntil = now, now + 0.36
end
local function PreviewSetRowOffset(self, x)
    -- OnUpdate asks every frame; re-anchor only when the shake moved the row.
    x = x or 0
    if self._rowOffset == x then return end
    self._rowOffset = x
    self.castRow:ClearAllPoints()
    self.castRow:SetPoint("CENTER", self.castSlot, "CENTER", x, 0)
end
local previewSpellNames = {
    normal = "Glacial Spike of the Infinite Midnight Archive",
    channel = "Mind Flay: Insanity of the Devouring Void",
    empowered = "Fire Breath of the Obsidian Aspect",
}
local function CastDuration(kind)
    if kind == "channel" then return 4.5 end
    if kind == "empowered" then return 3.0 end
    return 2.0
end
local PREVIEW_ICON = 136235
local SCENE_UNIT = { boss = "boss1", arena = "arena1" }
local SCENE_KIND = { normal = "CAST", channel = "CHANNEL", empowered = "EMPOWER" }
-- Four equal empower stages: three stage ends inside the cast, the fourth is the hold.
local EMPOWER_STAGES = { 0.75, 1.5, 2.25 }
local KICK_RECOVERY = { 0.4 }
-- The empower castbar module loads on the Mainline TOC only (Midnight and
-- WoW Forever); the Classic clients read the stored settings directly.
-- Both providers load with the core before this addon, so resolve them once:
-- the empowered preview reads them on every animation tick.
local IsEmpowerBlinkEnabled = MSUF.Optional("MSUF_IsEmpowerStageBlinkEnabled")
local GetEmpowerBlinkTime = MSUF.Optional("MSUF_GetEmpowerStageBlinkTime")
local function EmpowerBlinkEnabled()
    if IsEmpowerBlinkEnabled then return IsEmpowerBlinkEnabled() and true or false end
    return ReadGBool("empowerStageBlink", true)
end
local function EmpowerBlinkTime()
    local value = GetEmpowerBlinkTime and tonumber(GetEmpowerBlinkTime())
    return max(0.05, min(1.00, value or tonumber(ReadG("empowerStageBlinkTime", 0.25)) or 0.25))
end
--- The stage the progress just crossed and how far its blink has run (0..1), or nil.
local function EmpowerBlink(self, empowered, progress, now)
    if not (empowered and EmpowerBlinkEnabled()) then
        ResetEmpowerBlinkState(self)
        return nil
    end
    if self._lastEmpowerProgress and progress < (self._lastEmpowerProgress - 0.001) then ResetEmpowerBlinkState(self) end
    local stage = min(#EMPOWER_STAGES, max(0, floor(progress * 4)))
    if stage > 0 and stage ~= self._lastEmpowerStageTick then
        local blinkTime = EmpowerBlinkTime()
        self._blinkStage, self._blinkStart, self._blinkUntil = stage, now, now + blinkTime
    end
    self._lastEmpowerStageTick, self._lastEmpowerProgress = stage, progress
    if self._blinkStage and self._blinkUntil and now < self._blinkUntil then
        return self._blinkStage, max(0, min(1, (now - self._blinkStart) / max(0.001, self._blinkUntil - self._blinkStart)))
    end
    return nil
end
local function PlayerClass()
    local _, class = UnitClass("player")
    return class or "MAGE"
end
--- The root and scenes are made on the first paint of a visible row, kept for the box and stopped when it hides.
local function EnsureRoot(self)
    local root = self.root
    if root then
        if not root:IsActive() then root:Activate() end
        return root
    end
    local row = self.castRow
    if not row:IsVisible() then return nil end
    root = MSUF.GF.NewPreviewScene(row)
    self.root = root
    self.sample, self.tick = {}, {}
    self.sceneOpts = { sample = self.sample, point = "CENTER", x = 0, y = 0 }
    row:HookScript("OnHide", function() root:Deactivate() end)
    root:Activate()
    return root
end
local function PaintScene(self, kind, unit, width, height, scale, now)
    local root = EnsureRoot(self)
    if not root then return end
    local sample, opts = self.sample, self.sceneOpts
    for field in pairs(sample) do sample[field] = nil end
    local progress = max(0, min(1, self.progress or 0))
    local empowered = kind == "empowered"
    sample.class, sample.kind, sample.name, sample.icon = PlayerClass(), SCENE_KIND[kind], M.Tr(previewSpellNames[kind]), PREVIEW_ICON
    sample.duration, sample.progress = CastDuration(kind), progress
    if empowered then
        sample.stages = EMPOWER_STAGES
        sample.blinkStage, sample.blinkPhase = EmpowerBlink(self, true, progress, now)
    else
        EmpowerBlink(self, false, progress, now)
    end
    if unit == "player" then
        if not empowered then sample.latency, sample.latencyMS = 0.12, 50 end
        sample.rank = M.Tr("Rank 4")
    end
    sample.targetName = M.Tr("Cleave Training Dummy")
    sample.kickReady, sample.kickRecovery = true, KICK_RECOVERY
    sample.interrupted = now < (self.interruptUntil or 0)
    opts.width, opts.height, opts.scale = width, height, scale
    local shared = self.ui.sharedSample
    opts.choiceGeneral = shared and shared.castOptions.choiceGeneral
    local key = SCENE_UNIT[unit] or unit
    local scene = root:Castbar(key, opts)
    if self.scene and self.scene ~= scene then self.scene:Hide() end
    self.scene, self.frame = scene, scene:Frame()
    if M.EditorPreview then M.EditorPreview.BindCastDetails(self.frame) end
    self.paintedUnit, self.paintedKind, self.paintedInterrupt = unit, kind, sample.interrupted
end
local EXTRA_CAST_SPECS = {
    { key = "target", kind = "CAST", name = "Dark Ritual", icon = 136197, duration = 2.6, phaseOffset = 0.28, notInterruptible = true },
    { key = "player", kind = "CHANNEL", name = "Mind Flay", icon = 136208, duration = 3.6, phaseOffset = 0.56, notInterruptible = false },
}
local function HideExtraCastbars(self)
    local extras = self.extraCastbars
    if not extras then return end
    for i = 1, #extras do
        local entry = extras[i]
        if entry.root and entry.root:IsActive() then entry.root:Deactivate() end
        if entry.row then entry.row:Hide() end
    end
end
local function EnsureExtraCastbars(self)
    if self.extraCastbars then return self.extraCastbars end
    local extras = {}
    for i = 1, #EXTRA_CAST_SPECS do
        local row = PixelLayoutRegion(CreateFrame("Frame", nil, self.editorHost))
        row:SetSize(max(1, self.castRow:GetWidth()), 26)
        row:Hide()
        local root = MSUF.GF.NewPreviewScene(row)
        row:HookScript("OnHide", function() root:Deactivate() end)
        extras[i] = { row = row, root = root, sample = {}, tick = {},
            opts = { point = "CENTER", x = 0, y = 0 } }
        extras[i].opts.sample = extras[i].sample
    end
    self.extraCastbars = extras
    return extras
end
local function PaintExtraCastbars(self, width, height, scale)
    if self.part ~= "Castbar" or not self.castRow:IsVisible() then
        HideExtraCastbars(self)
        return
    end
    local extras = EnsureExtraCastbars(self)
    local barVisualH = max(16, floor(height * scale + 0.5))
    local step = barVisualH + max(8, floor(6 * scale + 0.5))
    local rowW = max(1, self.castRow:GetWidth())
    local baseProgress = max(0, min(1, self.progress or 0))
    local pClass = PlayerClass()
    for i = 1, #EXTRA_CAST_SPECS do
        local spec = EXTRA_CAST_SPECS[i]
        local entry = extras[i]
        entry.row:SetSize(rowW, barVisualH + 8)
        entry.row:ClearAllPoints()
        entry.row:SetPoint("CENTER", self.castRow, "CENTER", 0, -i * step)
        entry.row:Show()
        if not entry.root:IsActive() then entry.root:Activate() end
        local sample = entry.sample
        for field in pairs(sample) do sample[field] = nil end
        local progress = baseProgress + spec.phaseOffset
        if progress > 1 then progress = progress - floor(progress) end
        sample.class = pClass
        sample.kind = spec.kind
        sample.name = M.Tr(spec.name)
        sample.icon = spec.icon
        sample.duration = spec.duration
        sample.progress = progress
        sample.notInterruptible = spec.notInterruptible
        sample.targetName = M.Tr("Cleave Training Dummy")
        if spec.key == "player" then sample.latency, sample.latencyMS = 0.12, 50 end
        entry.opts.width, entry.opts.height, entry.opts.scale = width, height, scale
        entry.opts.choiceGeneral = self.sceneOpts.choiceGeneral
        local scene = entry.root:Castbar(spec.key, entry.opts)
        entry.scene = scene
        if M.EditorPreview then M.EditorPreview.BindCastDetails(scene:Frame()) end
        local castRounded = MSUF.Castbars and MSUF.Castbars.Rounded and MSUF.Castbars.Rounded.RoundedCastbar_RefreshFrame
        if castRounded and scene and scene:Frame() then castRounded(scene:Frame()) end
    end
end
local function TickExtraCastbars(self)
    if self.part ~= "Castbar" or not self.extraCastbars then return end
    local baseProgress = max(0, min(1, self.progress or 0))
    for i = 1, #EXTRA_CAST_SPECS do
        local entry = self.extraCastbars[i]
        if entry and entry.scene and entry.row:IsVisible() then
            local progress = baseProgress + EXTRA_CAST_SPECS[i].phaseOffset
            if progress > 1 then progress = progress - floor(progress) end
            entry.tick.progress = progress
            entry.scene:Tick(entry.tick)
        end
    end
end
--- An animation tick moves the fill and the time text only; a change of unit, type or interrupt, and the empower
--- stage blink, repaint the scene.
local function PreviewAnimate(self)
    if not self.editorHost:IsVisible() or M.IsConfigCombatLocked() then return end
    if self.part == "GCD bar" then return end
    local now = GetTime and GetTime() or 0
    local kind = self.castType or "normal"
    local scene = self.scene
    if scene and self.paintedUnit == self.layoutUnit and self.paintedKind == kind
        and self.paintedInterrupt == (now < (self.interruptUntil or 0)) then
        self.tick.progress = max(0, min(1, self.progress or 0))
        if scene:Tick(self.tick) then
            if kind == "empowered" then
                local stage, phase = EmpowerBlink(self, true, self.tick.progress, now)
                scene.opts.sample.blinkStage, scene.opts.sample.blinkPhase = stage, phase
                if stage or scene.blinking then
                    MSUF.Castbars.Empower.PaintSampleBlink(self.frame, stage, phase)
                    scene.blinking = stage ~= nil
                end
            end
            TickExtraCastbars(self)
            return
        end
    end
    self:Refresh()
end
local function FittedCastbarSize(row, unit, g, maxScale)
    local width, height = ReadPreviewCastbarSize(unit, g)
    local span = width
    if CastbarPreview.ShowIcon(unit, g) then
        local x = CastbarPreview.ReadNumber(g, unit, "IconOffsetX", "bossCastIconOffsetX", 0)
        local icon = CastbarPreview.ReadNumber(g, unit, "IconSize", "bossCastIconSize", height)
        span = span + max(0, -x) + max(0, x + min(128, max(6, icon)) - width)
    end
    local cap = max(1, tonumber(maxScale) or 1)
    return width, height, min(cap, max(1, row:GetWidth() - 8) / max(1, span))
end
local function PaintGCD(self)
    local g, gcd = G(), MSUF.Castbars.GCD
    local detached = g.gcdBarDetached == true
    self.timerCanvas:SetShown(detached)
    self.timerHint:SetShown(detached)
    self.castRow:SetShown(not detached)
    local key = detached and "detachedGCD" or "attachedGCD"
    local parent = detached and self.timerCanvas or self.castRow
    local frame = self[key] or gcd.CreateSurface(parent, detached)
    self[key] = frame
    if self.gcdFrame and self.gcdFrame ~= frame then self.gcdFrame:Hide() end
    self.gcdFrame, self.frame = frame, frame
    if detached then
        self.timerHint:SetText("Drag to move. Arrow keys nudge.")
        gcd.LayoutSurface(frame, g, parent)
    else
        local width, height, scale = FittedCastbarSize(parent, "player", g)
        frame:SetSize(width, height)
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
        frame:SetScale(scale)
    end
    gcd.PaintSample(frame, g)
    frame:SetFrameStrata(parent:GetFrameStrata())
    if detached then M.TimerBarPreview.LayoutEditorGCD(self, frame, parent, self.gcdPlacementSpec) end
end
local function PreviewRefresh(self)
    if not self.editorHost:IsVisible() or M.IsConfigCombatLocked() then return end
    if self.gcdFrame and self.part ~= "GCD bar" then self.gcdFrame:Hide() end
    M.TimerBarPreview.RefreshPlacement(self)
    if self.part == "GCD bar" then
        HideExtraCastbars(self)
        if self.scene then self.scene:Hide() end
        PaintGCD(self)
        return
    end
    local now = GetTime and GetTime() or 0
    local kind = self.castType or "normal"
    local unit = self.layoutUnit or "player"
    local g = (type(G) == "function" and G()) or {}
    local maxScale = self.zoomScale or 1
    local realW, realH, scale = FittedCastbarSize(self.castRow, unit, g, maxScale)
    PaintScene(self, kind, unit, realW, realH, scale, now)
    local castRounded = MSUF.Castbars and MSUF.Castbars.Rounded and MSUF.Castbars.Rounded.RoundedCastbar_RefreshFrame
    if castRounded and self.frame then castRounded(self.frame) end
    M.TimerBarPreview.LayoutEditorKick(self)
    PaintExtraCastbars(self, realW, realH, scale)
end
local function BuildPreviewCastRow(box, preview, barW)
    local castRow = PixelLayoutRegion(CreateFrame("Frame", nil, box))
    castRow:SetSize(barW, 46)
    castRow:SetPoint("CENTER", preview.castSlot, "CENTER")
    preview.castRow = castRow
    preview._rowOffset = 0
end
local function InstallCastbarPreview(preview)
    function preview:PlayShake(strength, interrupted)
        if not kindForPart[self.part] then return end
        BeginShake(self, strength, interrupted)
        self:Refresh()
    end
    preview.SetRowOffset = PreviewSetRowOffset
    preview.Refresh = PreviewRefresh
    preview.Animate = PreviewAnimate
    function preview.advance(_, elapsed)
        if not preview.editorHost:IsVisible() or M.IsConfigCombatLocked() then return end
        local duration = CastDuration(preview.castType or "normal")
        if MSUF.Castbars.Config.fadeEnabled then duration = duration + 0.32 end
        preview.progress = (preview.progress or 0) + (elapsed / duration)
        if preview.progress > 1 then preview.progress = preview.progress - floor(preview.progress) end
        if preview.shakeUntil then
            local now = GetTime()
            if now < preview.shakeUntil then
                local span = preview.shakeUntil - preview.shakeStart
                local t = (now - preview.shakeStart) / span
                preview:SetRowOffset(math.sin(t * 42) * preview.shakeStrength * (1 - t))
            else
                preview.shakeUntil = nil
                preview:SetRowOffset(0)
            end
        end
        preview._animationRefreshElapsed = (tonumber(preview._animationRefreshElapsed) or 0) + elapsed
        if preview._animationRefreshElapsed < CASTBAR_PREVIEW_ANIMATION_INTERVAL then return end
        preview._animationRefreshElapsed = 0
        preview:Animate()
    end
end
-- The interrupt-ready box placement of the castbar sample (TimerBarPlacement LayoutEditorKick).
local function KickPlacementSpec(preview)
    local kickSpec
    kickSpec = {
        title = "Interrupt Ready Indicator", xMax = 50, yMax = 50,
        styled = function() return G().kickReadyStyle == "box" end,
        enabled = function()
            local p, frame = preview.kickPlacement, preview.frame
            return preview.part ~= "GCD bar"
                and p ~= nil and frame ~= nil and p.frame == frame.kickReadyBox and p.frame:IsVisible() and kickSpec.styled()
                and not M.IsConfigCombatLocked() and not MSUF.Util.InCombat()
        end,
        read = function()
            local general = G()
            return tonumber(general.kickReadyOffsetX) or 4, tonumber(general.kickReadyOffsetY) or 0
        end,
        -- The rows' own write (Specs_CastbarGlobal Decl): SetG with the row's reason, then the castbar preview refresh.
        save = function(x, y)
            if not kickSpec.enabled() then return false end
            local oldX, oldY = kickSpec.read()
            if x ~= oldX then GP.SetG("kickReadyOffsetX", x, "MSUF2_KICK_READY_X", { castbar = true, preview = true, interruptLook = true }) end
            if y ~= oldY then GP.SetG("kickReadyOffsetY", y, "MSUF2_KICK_READY_Y", { castbar = true, preview = true, interruptLook = true }) end
            GP.RefreshCastPreview()
            return true
        end,
    }
    return kickSpec
end
local function GCDPlacementSpec(preview)
    local host = preview.editorHost
    return {
        title = "Player GCD bar", xMax = 2000, yMax = 1500, defaultX = 0, defaultY = -180,
        enabled = function()
            return preview.part == "GCD bar" and host:IsVisible() and G().gcdBarDetached == true
                and not M.IsConfigCombatLocked() and not MSUF.Util.InCombat()
        end,
        read = function()
            local general = G()
            return tonumber(general.gcdBarX) or 0, tonumber(general.gcdBarY) or -180
        end,
        insetLeft = function()
            local icon = preview.detachedGCD.icon
            return icon:IsShown() and icon:GetWidth() + 2 or 0
        end,
        save = function(x, y)
            if not preview.gcdPlacementSpec.enabled() then return false end
            return MSUF.Castbars.GCD.SetDetachedPosition({ x = x, y = y })
        end,
    }
end
GP.CastbarControlMeta = Meta
GP.CASTBAR_PAGE_WORK_DELAY = CASTBAR_PAGE_WORK_DELAY
function GP.BuildEditorCastbarPreview(parent, ui, castSlot)
    local host = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    host:Hide()
    host:SetAllPoints(parent)
    host:SetClipsChildren(true)
    local timerCanvas = PixelLayoutRegion(CreateFrame("Frame", nil, host))
    local box = PixelLayoutRegion(CreateFrame("Frame", nil, host))
    box:SetAllPoints(castSlot)
    local preview = { ui = ui, editorHost = host, box = box, timerCanvas = timerCanvas, castSlot = castSlot, progress = 0,
        castType = "normal", layoutUnit = "player", castUnit = "player" }
    BuildPreviewCastRow(box, preview, max(1, parent:GetWidth() - 24))
    InstallCastbarPreview(preview)
    local choices = {}
    local function AddChoice(part, label)
        choices[#choices + 1] = { value = part, text = label }
    end
    AddChoice("Castbar", "Normal")
    AddChoice("Channel ticks", "Channel")
    if CASTBAR_PREVIEW_EMPOWERED then AddChoice("Empowered Casts", "Empowered Casts") end
    AddChoice("Interrupt and latency", "Interrupt and latency")
    if M.CastbarGCDBarSupported() then AddChoice("GCD bar", "Player GCD bar") end
    local units = M.FilterSupportedUnitValues({ { key = "player", text = "Player" }, { key = "target", text = "Target" },
        { key = "focus", text = "Focus" }, { key = "boss", text = "Boss" }, { key = "arena", text = "Arena" } })
    local unitWidth = 164
    for _, item in ipairs(units) do
        item.value = item.key
        item.text = M.Format("Preview as %s", M.Tr(item.text))
        unitWidth = max(unitWidth, T.MeasureTabWidth(item.text, 0) + 24)
    end
    local choiceWidth = 164
    for _, item in ipairs(choices) do
        choiceWidth = max(choiceWidth, T.MeasureTabWidth(M.Tr(item.text), 0) + 24)
    end
    local function Selector(title, values, width)
        local selector = W.Dropdown(host, title, values, width)
        selector._msuf2Title:Hide()
        selector:ClearAllPoints()
        selector:UseCompactValueInsets()
        M.MarkRuntimeControlComponent(selector, host)
        M.AddTooltip(selector, title, nil, { hook = true })
        return selector
    end
    local choice = Selector("Preview", choices, choiceWidth)
    choice:SetPoint("TOPLEFT", 8, -8)
    local unit = Selector("Preview as:", units, unitWidth)
    local replay = T.Button(host, "Interrupt", 74, 24, { noSearch = true, history = false })
    replay:SetScript("OnClick", function() preview:PlayShake(nil, true) end)
    preview.typeButton, preview.unitButton = choice, unit
    local hint = T.Font(host, "GameFontHighlightSmall", "Drag to move. Arrow keys nudge.", T.colors.muted)
    preview.timerHint = hint
    hint:SetPoint("TOPLEFT", choice, "BOTTOMLEFT", 0, -6)
    hint:SetPoint("RIGHT", host, "RIGHT", -8, 0)
    hint:SetJustifyH("LEFT")
    timerCanvas:SetPoint("LEFT", castSlot, "LEFT")
    timerCanvas:SetPoint("RIGHT", castSlot, "RIGHT")
    local function Layout(_, w, h)
        -- The detached GCD bar's canvas stays symmetric about the cast slot even when the editor resizes.
        timerCanvas:SetHeight(max(1, (h or host:GetHeight()) - 100))
        local width = max(1, (w or host:GetWidth()) - 16)
        choice:SetWidth(min(choiceWidth, width))
        unit:SetWidth(min(unitWidth, width))
        replay:SetWidth(min(74, width))
        unit:ClearAllPoints()
        if width >= choiceWidth + 6 + unitWidth then unit:SetPoint("LEFT", choice, "RIGHT", 6, 0)
        else unit:SetPoint("TOPLEFT", choice, "BOTTOMLEFT", 0, -4) end
        replay:ClearAllPoints()
        if width >= choiceWidth + 86 + unitWidth or (width >= 80 + unitWidth and width < choiceWidth + 6 + unitWidth) then
            replay:SetPoint("LEFT", unit, "RIGHT", 6, 0)
        elseif width >= choiceWidth + 6 + unitWidth then replay:SetPoint("TOPLEFT", choice, "BOTTOMLEFT", 0, -4)
        else replay:SetPoint("TOPLEFT", unit, "BOTTOMLEFT", 0, -4) end
    end
    Layout()
    host:SetScript("OnSizeChanged", Layout)
    box:HookScript("OnSizeChanged", function()
        preview.castRow:SetWidth(max(1, box:GetWidth()))
        if host:IsVisible() then preview:Refresh() end
    end)
    timerCanvas:HookScript("OnSizeChanged", function()
        if timerCanvas:IsVisible() and preview.part == "GCD bar" then preview:Refresh() end
    end)
    function preview:SelectExample(part)
        if ui.scope ~= "all frames" or M.IsConfigCombatLocked() or not ui:SelectPart(part, false) then return false end
        ui.sharedSample:ShowPart(part)
        return true
    end
    choice:SetOnValueChanged(function(part) preview:SelectExample(part) end)
    unit:SetOnValueChanged(M.SetCastbarPreviewUnit)
    preview.gcdPlacementSpec = GCDPlacementSpec(preview)
    preview.kickPlacementSpec = KickPlacementSpec(preview)
    host:SetScript("OnHide", function()
        box:SetScript("OnUpdate", nil)
        if preview.root then preview.root:Deactivate() end
        HideExtraCastbars(preview)
        preview.part, preview.trialPart, preview.trialUnit = nil, nil, nil
    end)
    function preview:ShowPart(part)
        if choice:GetValue() ~= part then choice:SetValue(part) end
        if unit:GetValue() ~= self.castUnit then unit:SetValue(self.castUnit) end
        part = self.trialPart or part
        local changed = self.part ~= part
        if changed or self.nextProgress then
            self.progress, self.nextProgress = self.nextProgress or 0, nil
            self.shakeUntil, self.interruptUntil, self._animationRefreshElapsed = nil, nil, 0
            self:SetRowOffset(0)
            ResetEmpowerBlinkState(self)
            if part == "Interrupt and latency" then BeginShake(self, nil, true) end
        end
        self.part, self.layoutUnit = part, self.trialUnit or self.castUnit
        self.castType = kindForPart[part] or "normal"
        if changed then
            unit:SetShown(part ~= "GCD bar")
            replay:SetShown(part == "Interrupt and latency")
            -- A detached GCD bar shows its canvas and hint again (PaintGCD).
            hint:Hide()
            self.castRow:Show()
            timerCanvas:Hide()
            if part == "GCD bar" and self.root then self.root:Deactivate() end
            if part == "GCD bar" then box:SetScript("OnUpdate", nil) else box:SetScript("OnUpdate", self.advance) end
        end
        host:Show()
        self:Refresh()
    end
    -- Route the sample only to this canvas. The click handlers own navigation
    -- and the out-of-menu castbar, and stay the only writers of both selectors.
    local function Try(part, asUnit)
        if (part or asUnit) and M.IsConfigCombatLocked() then return end
        preview.trialPart, preview.trialUnit = part, asUnit
        if not host:IsVisible() then return end
        local saved = choice:GetValue()
        if saved and (preview.part ~= (part or saved) or preview.layoutUnit ~= (asUnit or preview.castUnit)) then
            preview:ShowPart(saved)
        end
    end
    W.BindDropdownPreview(choice, function(part) Try(part) end)
    W.BindDropdownPreview(unit, function(value) Try(nil, value) end)
    return preview
end
