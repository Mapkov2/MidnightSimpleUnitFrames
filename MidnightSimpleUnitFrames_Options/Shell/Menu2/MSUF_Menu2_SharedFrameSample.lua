local _, MSUF = ...
local M = MSUF.MSUF2
local Sample = {}
M.SharedFrameSample = Sample

local appearances = { { "buff", "Auras" }, { "debuff", "Auras" },
    { "playerDefensives", "Auras" }, { "targetDots", "Auras" } }
local regions = {
    { "MSUFPortraitHolder", "Portrait", 4 },
    { "hpBar", "Health", 1 }, { "targetPowerBar", "Power", 2 },
    { "incomingHealBar", "Absorb and heal prediction", 3 }, { "absorbBar", "Absorb and heal prediction", 3 },
    { "healAbsorbBar", "Absorb and heal prediction", 3 },
    { "nameText", "Name", 5 }, { "hpText", "HP Text", 5 },
    { "hpTextLeft", "HP Text", 5 }, { "hpTextCenter", "HP Text", 5 },
    { "powerText", "Power Text", 5 }, { "powerTextLeft", "Power Text", 5 },
    { "powerTextCenter", "Power Text", 5 }, { "leaderIcon", "Status icons", 6 },
    { "raidTargetIcon", "Status icons", 6 }, { "combatStateIndicatorIcon", "Status icons", 6 },
    { "restingIndicatorIcon", "Status icons", 6 }, { "incomingResIndicatorIcon", "Status icons", 6 },
    { "pvpIndicatorIcon", "Status icons", 6 }, { "eliteIcon", "Status icons", 6 }, { "levelText", "Status icons", 6 },
}
local WHITE = "Interface\\Buttons\\WHITE8X8"
local CAST_SLOT_Y = -42
local STRIP_Y, STRIP_H = 37, 23
local GROUP_TOP_Y, GROUP_STRIP_H = -54, 48
local GROUP_BOTTOM = math.abs(GROUP_TOP_Y) + GROUP_STRIP_H
local GROUP_TILE_W, GROUP_TILE_H = 114, 32
local MAX_SCALE = 2.5
local EMPTY_CONF = {}
local function PositionCastSlot(self, y)
    if self.castSlotY == y then return end
    self.castSlotY = y
    self.castSlot:ClearAllPoints()
    self.castSlot:SetPoint("LEFT", self.host, "LEFT", 12, y)
    self.castSlot:SetPoint("RIGHT", self.host, "RIGHT", -12, y)
end
-- The portrait sits outside the frame's own width: reserve it on both sides so the centred dummy never clips.
local function DummyWidth(self)
    local frame = self.unit:Frame()
    local portrait = frame.MSUFPortraitHolder
    local outside = portrait and portrait:IsShown() and portrait:GetWidth() or 0
    local marker = frame._msufBossTargetIndicator
    if marker and marker:IsShown() then outside = math.max(outside, math.abs(marker._x)) end
    return frame:GetWidth() + 2 * outside
end
-- The frame, its aura strip, its cast and the compact Party/Raid sample strip scale as one, so their gaps hold.
-- Only a new host size, another detail mode or another dummy width (its portrait) changes the fit; any other repaint skips it.
local function Fit(self)
    local width = DummyWidth(self)
    self.fitDirty, self.fitWidth = false, width
    local timerMode = self.hasDetail and self.isTimerDetail
    local halfHeight = timerMode and (STRIP_Y + STRIP_H) or GROUP_BOTTOM
    local fit = math.min(math.max(1, self.host:GetWidth() - 24) / width,
        math.max(1, self.host:GetHeight() - (timerMode and 16 or 44)) / (2 * halfHeight))
    -- Keep the zoomed-in view on Castbars so clicking Castbar never jumps out; only the 1:1 GCD drag mode uses scale 1.
    local scale = math.min(timerMode and 1 or MAX_SCALE, fit)
    if self.scale ~= scale then
        self.scale = scale
        self.body:SetScale(scale)
    end
    PositionCastSlot(self, timerMode and CAST_SLOT_Y or (CAST_SLOT_Y * scale))
    if self.ui.castPreview then
        self.ui.castPreview.zoomScale = timerMode and 1 or scale
    end
end
local function OpenLink(button)
    local sample = button.sample
    if sample.ui.scope ~= "all frames" or not button:IsVisible() or M.IsConfigCombatLocked() then return end
    sample.picked = button
    if M.NavigateMenu(sample.ui.SelectPart, sample.ui, button.part, false) then sample:ShowPart(button.part) end
end
local function LinkLabel(button)
    local ui = button.sample.ui
    local part = ui.partByKey[button.part]
    if not part then return end
    local adapter = ui.mod and ui.mod.adapter
    return (adapter and adapter.PartLabel and adapter.PartLabel(part, ui.scope)) or part.label or part.key
end
local function Press(button, mouse)
    M.Theme.CommitFocusedInput()
    local sample = button.sample
    if mouse == "LeftButton" then M.PreviewHelpers.PickPreviewOverlap(sample, button, sample.links, LinkLabel, nil, true) end
end
local function Click(button, mouse, down)
    if down then return end
    local sample = button.sample
    if mouse == "LeftButton" and M.PreviewHelpers.PickPreviewOverlap(sample, button, sample.links, LinkLabel, OpenLink) then return end
    OpenLink(button)
end
local function EnterLink(button)
    local sample = button.sample
    if sample and sample._msuf2HideSelectionHighlight then
        sample._msuf2HideSelectionHighlight = nil
        if sample._msuf2OnPreviewEnter then sample._msuf2OnPreviewEnter() end
        if sample._msuf2RefreshSelectionVisuals then sample._msuf2RefreshSelectionVisuals() end
    end
    local ui = sample and sample.ui
    local part = ui and ui.partByKey and ui.partByKey[button.part]
    if not part or not GameTooltip then return end
    local label = LinkLabel(button)
    GameTooltip:SetOwner(button, "ANCHOR_CURSOR")
    GameTooltip:SetText(M.Format("Click to edit: %s", M.Tr(label)), 1, 1, 1)
    GameTooltip:AddLine(M.Tr("Style preview only. Move frames in Unit Frames or Group Frames."), 0.72, 0.76, 0.82, true)
    GameTooltip:Show()
end
local function LeaveLink(button)
    if GameTooltip then GameTooltip:Hide() end
    local sample = button and button.sample
    if sample and sample._msuf2OnPreviewLeave then sample._msuf2OnPreviewLeave() end
end
local function Link(sample, key, part, visual, level)
    local button = sample.links[key]
    if not sample.ui.partByKey[part] or not visual or not visual:IsVisible() then
        if button then button:Hide() end
        return
    end
    if not button then
        button = CreateFrame("Button", nil, sample.body)
        button.part, button.sample = part, sample
        button:SetScript("OnMouseDown", Press)
        button:SetScript("OnClick", Click)
        button:SetScript("OnEnter", EnterLink)
        button:SetScript("OnLeave", LeaveLink)
        local hover = button:CreateTexture(nil, "HIGHLIGHT")
        local c = M.Theme.colors.accent
        hover:SetColorTexture(c[1], c[2], c[3], 0.18)
        hover:SetAllPoints()
        sample.links[key] = button
    end
    button:SetFrameLevel(sample.host:GetFrameLevel() + 40 + level)
    if button.visual ~= visual then
        button.visual = visual
        button:ClearAllPoints()
        button:SetAllPoints(visual)
    end
    button:Show()
    if not sample.firstLink[part] then sample.firstLink[part] = button end
end
local function PaintAuraLinks(sample)
    for _, aura in ipairs(sample.auras) do
        M.AurasPage.PaintSharedSample(aura.bench, aura.kind, aura.host:GetWidth())
        Link(sample, aura.kind, aura.part, aura.host, 6)
    end
end
-- Replay the workbench effect on demand without toggling the saved setting.
function Sample:PreviewNewIcons()
    if not self.host:IsVisible() then return end
    for _, aura in ipairs(self.auras) do
        aura.bench:PreviewEntrance(false)
        aura.bench:PreviewEntrance(true)
    end
end
local function Highlight(sample)
    if sample.hasDetail or sample._msuf2HideSelectionHighlight or sample.unit.sharedBorderPreview then
        sample.outline:Hide()
        return
    end
    local selected = sample.picked
    if not selected or selected.part ~= sample.part or not selected:IsVisible() then selected = sample.firstLink[sample.part] end
    local aura = sample.part == "Auras" or sample.part == "Cooldown text" or sample.part == "Bar animation"
    local anchor = sample.pickHover or selected or aura and sample.auraStrip or sample.unit:Frame()
    sample.outline:Show()
    -- Only this function anchors the outline, so it keeps the anchor it has on the same frame.
    if sample.outlined == anchor then return end
    sample.outlined = anchor
    sample.outline:ClearAllPoints()
    sample.outline:SetPoint("TOPLEFT", anchor, "TOPLEFT", -2, 2)
    sample.outline:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 2, -2)
end
local groupTileRegions = {
    { "hpBar", "Health", 1 }, { "targetPowerBar", "Power", 2 },
    { "incomingHealBar", "Absorb and heal prediction", 3 }, { "absorbBar", "Absorb and heal prediction", 3 },
    { "nameText", "Name", 5 }, { "hpText", "HP Text", 5 },
    { "roleIcon", "Status icons", 6 }, { "readyCheckIcon", "Status icons", 6 },
    { "assistIcon", "Status icons", 6 }, { "summonIcon", "Status icons", 6 }, { "phaseIcon", "Status icons", 6 },
}
local function PaintGroupLinks(sample)
    local tiles = sample.groupTiles
    if not tiles then return end
    for i = 1, #tiles do
        local tf = tiles[i]:Frame()
        M.FrameDefaults.SampleIcons(tf, tiles[i].conf, i)
        for _, spec in ipairs(groupTileRegions) do
            local key, part, level = spec[1], spec[2], spec[3]
            local visual = tf[key]
            if visual and level == 3 then visual = visual:GetStatusBarTexture() end
            Link(sample, "gf" .. i .. "_" .. key, part, sample.hasDetail and nil or visual, level)
        end
    end
end
local function HideGroupLinks(sample)
    local tiles = sample.groupTiles
    if not tiles then return end
    for i = 1, #tiles do
        for _, spec in ipairs(groupTileRegions) do
            local btn = sample.links["gf" .. i .. "_" .. spec[1]]
            if btn then btn:Hide() end
        end
    end
end
local function PaintLinks(sample, frame)
    wipe(sample.firstLink)
    M.FrameDefaults.SampleIcons(frame, sample.unit.conf, 0)
    for _, spec in ipairs(regions) do
        local key, part, level = spec[1], spec[2], spec[3]
        local visual = frame[key]
        if visual and level == 3 then visual = visual:GetStatusBarTexture() end
        Link(sample, key, part, visual, level)
    end
    Link(sample, "body", "Health", frame, 0)
    M.UnitEditorAuraRows.PaintPreviewAuras(M.UnitEditorAuraRows.PreviewProfile(true), PaintAuraLinks, sample)
    Link(sample, "cast", "Castbar", sample.cast:Frame(), 1)
    if sample.hasDetail then HideGroupLinks(sample) else PaintGroupLinks(sample) end
    if not sample.hasDetail then Highlight(sample) end
end
-- Takes the All frames values into a scene's private conf. A paint reads as many values not learned yet as a timer slice does
-- (FrameDefaultsOwn), the slices bring the others: Learned paints them.
local function Feed(sample, scene, room)
    local changed, waits = M.FrameDefaults.Sample(scene, sample, room)
    scene.stale = scene.stale or changed or waits
    if waits and not sample.waits then
        sample.waits = true
        M.FrameDefaultsSteps.Wrote(sample.ui)
    end
end
-- Whether a scene shows other values than its last paint, without reading a new one.
local function Stale(sample)
    Feed(sample, sample.unit, 0)
    local stale = sample.unit.stale
    for _, tile in ipairs(sample.groupTiles) do
        Feed(sample, tile, 0)
        stale = stale or tile.stale
    end
    return stale
end
-- The open step while it lists rows the samples can show (FrameDefaults), else nil.
local function SampledStep(ui)
    local home = ui.homes and ui.homes.byKey[ui.homeKey or ""]
    for _, part in ipairs(home and home.parts or EMPTY_CONF) do
        if part.sampled then return home end
    end
end
local function ResolveSharedUnitShape()
    local db = MSUF.UF.Config.GetDB()
    local bars = db and db.bars
    if type(bars) ~= "table" then return "SQUARE" end
    if bars.slantedBarsEnabled == true and bars.slantedUnitFrames ~= false then
        return "SLANTED"
    end
    if bars.roundedFramesEnabled == true and bars.roundedUnitFrames ~= false then
        return "ROUNDED"
    end
    return "SQUARE"
end
local function ResolveSharedGroupShape()
    local db = MSUF.UF.Config.GetDB()
    local bars = db and db.bars
    if type(bars) ~= "table" then return "SQUARE" end
    if bars.slantedBarsEnabled == true and bars.slantedGroupFrames ~= false then
        return "SLANTED"
    end
    if bars.roundedFramesEnabled == true and bars.roundedGroupFrames ~= false then
        return "ROUNDED"
    end
    return "SQUARE"
end
local function SharedShapeSig(db, shape)
    local bars = db and db.bars
    if not bars then return shape end
    return shape .. ":" .. tostring(bars.roundedCornerStrength or 3)
        .. ":" .. tostring(bars.slantedBarDirection or "RIGHT_DOWN")
        .. ":" .. tostring(bars.roundedPowerBars ~= false)
        .. ":" .. tostring(bars.slantedPowerBars ~= false)
end
local GROUP_TILE_MASK = {
    Health = true, Power = true, Prediction = true, Borders = true,
    Text = true, NameText = true, HealthText = true, Alpha = true,
}
local function CreateGroupStrip(sample)
    local strip = CreateFrame("Frame", nil, sample.body)
    strip:SetSize(232, GROUP_STRIP_H)
    strip:SetPoint("TOP", sample.body, "CENTER", 0, GROUP_TOP_Y)
    local caption = M.Theme.Font(strip, "GameFontHighlightSmall", M.Tr("Party / Raid"), M.Theme.colors.muted, "body")
    caption:SetPoint("TOP", strip, "TOP", 0, 0)
    caption:SetJustifyH("CENTER")
    sample.groupStrip, sample.groupCaption = strip, caption
    local specs = {
        { unit = "targettarget", point = "BOTTOMLEFT",
            sample = { name = "Aelin", player = true, class = "WARRIOR", hp = 0.84, power = 0.36,
                powerType = 1, powerToken = "RAGE", powerMax = 100, incoming = 0.10, absorb = 0.08,
                inline = false, omitUnitAuras = true } },
        { unit = "target", point = "BOTTOMRIGHT",
            sample = { name = "Bram", player = true, class = "PRIEST", hp = 0.62, power = 0.78,
                powerType = 0, powerToken = "MANA", powerMax = 240000, incoming = 0.14, absorb = 0.10,
                reaction = "friendly", inline = false, omitUnitAuras = true } },
    }
    sample.groupTiles = {}
    for i, info in ipairs(specs) do
        local tile = sample.root:Unit(info.unit, { sample = info.sample })
        if tile then
            tile.elementMask = GROUP_TILE_MASK
            local frame = tile:Frame()
            frame:SetParent(strip)
            frame:ClearAllPoints()
            frame:SetPoint(info.point, strip, info.point, 0, 0)
            frame._msufScenePlaced = true
            frame._msufRUFDirectionConfig = EMPTY_CONF
            frame._msufRUFScopeGroup = true
            local tileConf = {
                width = GROUP_TILE_W, height = GROUP_TILE_H, portraitMode = "OFF",
                showPowerBar = true, powerBarHeight = 4, showName = true, showHP = true, showPower = false,
                nameTextAnchor = "LEFT", nameOffsetX = 4, nameOffsetY = 0,
                textLeft = "NONE", textCenter = "NONE", textRight = "PERCENT", hpTextMode = "PERCENT",
                hpOffsetX = -4, hpOffsetY = 0,
                nameFontSize = 10, hpFontSize = 10, hpTextRightFontSize = 10,
                showLeaderIcon = false, showRaidMarker = false, showLevel = false, showCombatIndicator = false,
                showRestingIndicator = false, showPvPIndicator = false, showIncomingRes = false,
                showStatusText = false, showThreat = false, showInlineToT = false,
            }
            local tileBase = M.DeepCopy(tileConf)
            tile.conf, tile.base, tile.compact = tileConf, tileBase, true
            local tileMeta = {}
            local tileProfile = setmetatable({ [info.unit] = tileConf }, tileMeta)
            function tile:Compile()
                local db = sample._msuf2ChoiceProfile or MSUF.UF.Config.GetDB()
                local apply, history = MSUF.ApplyService, MSUF.History
                local stamp = apply and history and apply.writeSerial
                local serial = MSUF.UF.Config.serial
                local shape = ResolveSharedGroupShape()
                local sig = SharedShapeSig(db, shape)
                local f = self:Frame()
                f._msufRUFDirectionConfig = EMPTY_CONF
                f._msufRUFScopeGroup = true
                f._msufRUFForcedStyle = shape
                if self.spec and not self.stale and stamp ~= nil and stamp == self._tileStamp and db == self._tileDB
                    and serial == self._tileSerial and sig == self._tileShape
                    and not (history and history.IsHistoryWriteOpen()) then
                    return self.spec
                end
                local generalSize = db and db.general and tonumber(db.general.fontSize) or 14
                local compactSize = math.max(8, math.min(11, generalSize - 3))
                tileBase.nameFontSize, tileBase.hpTextRightFontSize = compactSize, compactSize
                tileConf.hpFontSize = compactSize
                self.stale = false
                Feed(sample, self, M.FrameDefaultsOwn.SLICE)
                tileMeta.__index = db
                self._tileStamp, self._tileDB, self._tileSerial, self._tileShape = stamp, db, serial, sig
                self.spec = MSUF.UF.Config.CompileSpec(info.unit, self.spec, true, tileProfile)
                return self.spec
            end
            sample.groupTiles[#sample.groupTiles + 1] = tile
        end
    end
end
local function CreateAuras(sample)
    local strip = CreateFrame("Frame", nil, sample.body)
    strip:SetSize(4 * 26 - 3, STRIP_H)
    strip:SetPoint("BOTTOM", sample.body, "CENTER", 0, STRIP_Y)
    sample.auraStrip = strip
    sample.auras = {}
    for i, appearance in ipairs(appearances) do
        local host = CreateFrame("Frame", nil, strip)
        host:SetSize(23, 23)
        host:SetPoint("LEFT", strip, "LEFT", (i - 1) * 26, 0)
        sample.auras[i] = { kind = appearance[1], part = appearance[2], host = host,
            bench = MSUF.MSUF_Auras3.MockAuraPainter.NewWorkbench(host) }
    end
end
-- The status texts share a centre anchor. Show the one being edited, with a matching
-- sample unit for indicators that the player cannot have.
local statusUnits = { bossNumber = "boss1", statusThreat = "target", statusPetHappiness = "pet" }
local function PrepareStatus(self)
    local scene, selection = self.unit, self.statusFocus
    local data = scene.sample
    if data.statusSelection == selection then return end
    local frame = scene:Frame()
    if not selection and scene.spec then
        MSUF.UFStatusRuntime.PaintSceneStatus(frame, scene.spec.status, nil, data)
    end
    data.statusSelection = selection
    local unit = statusUnits[selection] or "player"
    if unit ~= scene.unit then
        scene.unit, frame._msufSceneUnit, scene.stale = unit, unit, true
    end
end
-- The editor's OnShow can already have painted the four samples before the
-- page refreshers run. Reuse that visible scene only for a page rebind. A
-- direct paint, a pending write or a deactivated root must still run.
function Sample:Refresh(pageRebind)
    local pending = self.paintTask
    self.paintTask = nil
    if self.ui.scope ~= "all frames" or not self.host:IsVisible() or M.IsConfigCombatLocked() then return end
    local config, history = MSUF.UF.Config, MSUF.History
    local db, stamp = config.GetDB(), MSUF.ApplyService.writeSerial
    local revision, generation = M._msuf2MenuDataRevision, MSUF.MSUF_Auras3._runtimeConfigGen
    local stable = stamp ~= nil and not history.IsHistoryWriteOpen()
    if pageRebind and stable and not pending and not self.fitDirty and self.root:IsActive()
        and self.paintedStamp == stamp and self.paintedDB == db and self.paintedSerial == config.serial
        and self.paintedRevision == revision and self.paintedGeneration == generation
        and self.paintedAuras == db.auras3 and M.UnitEditorAuraRows.Snapshot()
        and self.paintedScale == self.host:GetEffectiveScale() and self.paintedLevel == self.host:GetFrameLevel()
        and not self.hasDetail and self.unit._unitShape == SharedShapeSig(db, ResolveSharedUnitShape())
        and (not self.groupTiles or not self.groupTiles[1]
            or self.groupTiles[1]._tileShape == SharedShapeSig(db, ResolveSharedGroupShape())) then return end
    self.paintedStamp = nil
    PrepareStatus(self)
    if self.hasDetail and self.cast.want then self.cast:Hide() end
    if self.modeHint then self.modeHint:SetShown(not self.hasDetail) end
    if self.groupStrip then self.groupStrip:SetShown(not self.hasDetail) end
    if self.hasDetail and self.groupTiles then
        for i = 1, #self.groupTiles do
            if self.groupTiles[i].want then self.groupTiles[i]:Hide() end
        end
    end
    self.castOptions.choiceGeneral = self._msuf2ChoiceProfile and self._msuf2ChoiceProfile.general
    local wasActive = self.root:IsActive()
    self.root:Activate()
    if not wasActive and self.unit.want then
        -- RootActivate already painted every wanted scene in one pass.
    else
        self.unit:Show()
    end
    if self.fitDirty or self.fitWidth ~= DummyWidth(self) then Fit(self) end
    if self.hasDetail then
        self.ui.castPreview:ShowPart(self.part)
    else
        if wasActive or not self.cast.want then self.cast:Show() end
        local castRounded = MSUF.Castbars and MSUF.Castbars.Rounded and MSUF.Castbars.Rounded.RoundedCastbar_RefreshFrame
        if castRounded and self.cast:Frame() then castRounded(self.cast:Frame()) end
        if self.groupTiles then
            for i = 1, #self.groupTiles do
                if wasActive or not self.groupTiles[i].want then self.groupTiles[i]:Show() end
            end
        end
    end
    PaintLinks(self, self.unit:Frame())
    if stable and not self.hasDetail then
        self.paintedDB, self.paintedSerial, self.paintedRevision = db, config.serial, revision
        self.paintedAuras, self.paintedGeneration = db.auras3, generation
        self.paintedScale, self.paintedLevel = self.host:GetEffectiveScale(), self.host:GetFrameLevel()
        self.paintedStamp = stamp
    end
end
-- Coalesce slider and color-picker writes until the next visible paint. The queued paint is the menu timer
-- task itself: the window hide cancels it, and a cancelled task never refuses the next request.
function Sample:RequestRefresh()
    local queued = self.paintTask
    if queued and queued.active or not self.host:IsVisible() or self.ui.scope ~= "all frames" then return end
    self.paintTask = M.MenuTimer.After(0, self.paintPending)
end
function Sample:FocusSection(entry, opening)
    local field = entry and (entry.switch or entry.first)
    local section = entry and entry.homeSection
    if self.ui.homeKey == "Status icons" then
        local indicator = field and not field.groupOnly and field.indicator or nil
        if entry and not opening and indicator ~= self.statusFocus then return end
        self.statusFocus = opening and indicator or nil
    elseif self.ui.homeKey == "Border and shape" then
        local priority = section and section.name == "Highlights"
        if opening and priority then self.unit.highlightFocus = "priority"
        elseif self.unit.highlightFocus == "priority" and (opening or priority or not entry) then self.unit.highlightFocus = nil
        else return end
    else return end
    self:RequestRefresh()
end
-- Virtualized controls can have disappeared while the step was still open.
-- End the step's tests before the next scene paints, even without another row OnHide.
local function LeaveBorders(self)
    if not self.unit.sharedBorderPreview then return end
    self.unit.sharedBorderPreview, self.unit.highlightFocus = false, nil
    for _, mode in pairs(M.GlobalBarsParts.Rows.testModes) do mode.stop(false) end
end
function Sample:ShowPart(part)
    local detail, wasDetail = M.GlobalPage.IsEditorCastbarPart(part), self.hasDetail
    local timerDetail, wasTimerDetail = part == "GCD bar", self.isTimerDetail
    local home, stale = SampledStep(self.ui), false
    self.part, self.hasDetail, self.isTimerDetail = part, detail, timerDetail
    local borders = self.ui.homeKey == "Border and shape"
    local loss = self.ui.homeKey == "Bar color" and 0.15 or nil
    if self.unit.sample.reducedMax ~= loss then self.unit.sample.reducedMax, stale = loss, true end
    local setting = self.ui.inspectedSetting
    if not borders then self.unit.highlightFocus = nil
    elseif setting and setting ~= self.lastSetting then
        if setting.control and setting.control:find(".highlight.priority.", 1, true) then self.unit.highlightFocus = "priority"
        elseif self.unit.highlightFocus == "priority" then self.unit.highlightFocus = nil end
        stale = true
    end
    if self.ui.homeKey ~= "Status icons" then self.statusFocus = nil
    elseif setting and setting ~= self.lastSetting then self.statusFocus = not setting.groupOnly and setting.indicator or nil end
    self.lastSetting = setting
    if self.statusFocus ~= self.unit.sample.statusSelection then stale = true end
    if self.unit.sharedBorderPreview ~= borders then
        if not borders then LeaveBorders(self) end
        self.unit.sharedBorderPreview, stale = borders, true
    end
    -- Another step lists other rows: the scenes whose values it changes are painted again.
    if self.home ~= home then
        self.home = home
        stale = Stale(self) or stale
    end
    if detail and not self.ui.castPreview then
        self.ui.castPreview = M.GlobalPage.BuildEditorCastbarPreview(self.detail, self.ui, self.castSlot)
    end
    if self.ui.castPreview and not detail then self.ui.castPreview.editorHost:Hide() end
    if wasDetail ~= detail or wasTimerDetail ~= timerDetail then
        self.detail:SetShown(detail)
        self.outline:SetShown(not detail and not self._msuf2HideSelectionHighlight)
        if self.modeHint then self.modeHint:SetShown(not detail) end
        if self.groupStrip then self.groupStrip:SetShown(not detail) end
        self.fitDirty = true
        -- Only the castbar parts run the out-of-menu cast: the page preview follows each change into or out of them.
        if wasDetail ~= detail and (wasDetail or detail) then M.RequestBossPagePreviewForKey(self.ui.ctx.key) end
    end
    self.host:Show()
    if not self.root:IsActive() or self.paintTask or stale then self:Refresh() return end
    if not self.host:IsVisible() or M.IsConfigCombatLocked() then return end
    if self.fitDirty then Fit(self) end
    if detail then
        if self.cast.want then
            self.cast:Hide()
            if self.links.cast then self.links.cast:Hide() end
        end
        if self.groupTiles then
            for i = 1, #self.groupTiles do
                if self.groupTiles[i].want then self.groupTiles[i]:Hide() end
            end
            HideGroupLinks(self)
        end
        self.ui.castPreview:ShowPart(part)
    else
        if wasDetail then
            self.cast:Show()
            Link(self, "cast", "Castbar", self.cast:Frame(), 1)
            if self.groupTiles then
                for i = 1, #self.groupTiles do self.groupTiles[i]:Show() end
                PaintGroupLinks(self)
            end
        end
        Highlight(self)
    end
end
-- A step's values were learned (FrameDefaultsSteps): paint the ones a scene waited for.
function Sample:Learned()
    if not self.waits then return end
    self.waits = false
    if Stale(self) then self:RequestRefresh() end
end
function Sample:Hide()
    LeaveBorders(self)
    if self.ui.castPreview then self.ui.castPreview.editorHost:Hide() end
    self.host:Hide()
    self.root:Deactivate()
end
function Sample.Attach(parent, ui)
    local host = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    host:Hide()
    host:SetAllPoints(parent)
    host:SetClipsChildren(true)
    M.PreviewHelpers.ApplyPreviewChrome(host, "canvas", M.Theme)
    local body = CreateFrame("Frame", nil, host)
    body:SetAllPoints(host)
    local slot = CreateFrame("Frame", nil, host)
    slot:SetPoint("LEFT", host, "LEFT", 12, CAST_SLOT_Y)
    slot:SetPoint("RIGHT", host, "RIGHT", -12, CAST_SLOT_Y)
    slot:SetHeight(46)
    local detail = CreateFrame("Frame", nil, host)
    detail:SetAllPoints(host)
    -- A displaced GCD bar can cross the dummy. Its grip must receive the mouse before the links underneath.
    detail:SetFrameLevel(host:GetFrameLevel() + 50)
    local sample = setmetatable({ ui = ui, host = host, body = body, detail = detail, castSlot = slot,
        links = {}, firstLink = {}, fitDirty = true }, { __index = Sample })
    function sample.paintPending() if sample.paintTask then sample:Refresh() end end
    local outline = CreateFrame("Frame", nil, body, "BackdropTemplate")
    outline:EnableMouse(false)
    outline:SetFrameLevel(host:GetFrameLevel() + 48)
    outline:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
    local c = M.Theme.colors.accent
    outline:SetBackdropBorderColor(c[1], c[2], c[3], 0.9)
    sample.outline = outline
    sample._msuf2RefreshSelectionVisuals = function() Highlight(sample) end
    local hint = CreateFrame("Frame", nil, host, "BackdropTemplate")
    hint:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -8)
    hint:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, -8)
    hint:SetHeight(24)
    hint:SetFrameLevel(host:GetFrameLevel() + 45)
    hint:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    local bg = M.Theme.colors.panelBg or { 0.08, 0.09, 0.12 }
    local br = M.Theme.colors.border or { 0.25, 0.28, 0.35 }
    hint:SetBackdropColor(bg[1], bg[2], bg[3], 0.78)
    hint:SetBackdropBorderColor(br[1], br[2], br[3], 0.55)
    local hintText = M.Theme.Font(hint, "GameFontHighlightSmall",
        M.Tr("Shared preview. Individual frames can differ. Click a part to edit it."),
        M.Theme.colors.muted, "body")
    hintText:SetPoint("LEFT", hint, "LEFT", 10, 0)
    hintText:SetPoint("RIGHT", hint, "RIGHT", -10, 0)
    hintText:SetJustifyH("CENTER")
    -- A column narrower than the text wraps it, and the banner grows with it.
    hint:SetScript("OnSizeChanged", function(self) self:SetHeight(math.max(24, (hintText:GetStringHeight() or 0) + 10)) end)
    sample.modeHint, sample.modeHintText = hint, hintText
    sample.root = MSUF.GF.NewPreviewScene(body)
    sample.unit = sample.root:Unit("player", { sample = { omitUnitAuras = true, incomingRes = true, assist = true } })
    -- Compile only the dummy geometry over the active shared profile. Player overrides never enter the sample.
    local meta = {}
    local profile = setmetatable({ player = {
        width = 232, height = 50, portraitMode = "OFF",
        showPowerBar = true, showName = true, showHP = true,
        nameTextAnchor = "LEFT", nameOffsetX = 6, nameOffsetY = 0,
        textLeft = "NONE", textCenter = "NONE", textRight = "CURPERCENT", hpOffsetX = -6, hpOffsetY = 0,
        showLeaderIcon = false, showRaidMarker = true,
        raidMarkerAnchor = "TOPLEFT", raidMarkerOffsetX = -6, raidMarkerOffsetY = 9, raidMarkerSize = 15,
        showCombatStateIndicator = false, showRestingIndicator = false, showPvpIndicator = false,
        showLevelIndicator = false, showIncomingResIndicator = false, showStatusText = false,
    } }, meta)
    sample.unit.conf, sample.unit.base = profile.player, M.DeepCopy(profile.player)
    profile.boss, profile.pet, profile.target = profile.player, profile.player, profile.player
    function sample.unit:Compile()
        local db = sample._msuf2ChoiceProfile or MSUF.UF.Config.GetDB()
        local apply, history = MSUF.ApplyService, MSUF.History
        local stamp = apply and history and apply.writeSerial
        local serial = MSUF.UF.Config.serial
        local shape = ResolveSharedUnitShape()
        local sig = SharedShapeSig(db, shape)
        local f = self:Frame()
        f._msufRUFDirectionConfig = EMPTY_CONF
        f._msufRUFForcedStyle = shape
        if self.spec and not self.stale and stamp ~= nil and stamp == self._unitStamp and db == self._unitDB
            and serial == self._unitSerial and sig == self._unitShape
            and not (history and history.IsHistoryWriteOpen()) then
            return self.spec
        end
        self.stale = false
        Feed(sample, self, M.FrameDefaultsOwn.SLICE)
        meta.__index = db
        self._unitStamp, self._unitDB, self._unitSerial, self._unitShape = stamp, db, serial, sig
        -- The four shared aura workbenches own their paint. Skip private player aura configuration.
        self.spec = MSUF.UF.Config.CompileSpec(self.unit, self.spec, true, profile)
        MSUF.UF.UnitScene.ShowConfiguredIcons(self.spec)
        return self.spec
    end
    sample.castOptions = { width = 232, height = 16, y = CAST_SLOT_Y,
        sample = { kind = "CAST", progress = 0.58, duration = 2.4, name = M.Tr("Arcane Surge"),
            icon = "Interface\\Icons\\Spell_Frost_FrostBolt02", class = "MAGE" } }
    sample.cast = sample.root:Castbar("player", sample.castOptions)
    CreateAuras(sample)
    CreateGroupStrip(sample)
    host:SetScript("OnHide", function() sample.root:Deactivate() end)
    host:SetScript("OnSizeChanged", function()
        sample.fitDirty = true
        sample:Refresh()
    end)
    ui.sharedHost = host
    return sample
end
