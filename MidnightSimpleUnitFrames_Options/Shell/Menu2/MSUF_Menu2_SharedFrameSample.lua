local _, MSUF = ...
local M = MSUF.MSUF2
local Sample = {}
M.SharedFrameSample = Sample

local appearances = { { "buff", "Buffs" }, { "debuff", "Debuffs" },
    { "playerDefensives", "Defensive Buffs" }, { "targetDots", "Dots on target" } }
local regions = {
    { "hpBar", "Health", 1 }, { "targetPowerBar", "Power", 2 },
    { "incomingHealBar", "Absorb and heal prediction", 3 }, { "absorbBar", "Absorb and heal prediction", 3 },
    { "healAbsorbBar", "Absorb and heal prediction", 3 }, { "MSUFPortraitHolder", "Portrait", 4 },
    { "nameText", "Name and texts", 5 }, { "hpText", "Name and texts", 5 },
    { "hpTextLeft", "Name and texts", 5 }, { "hpTextCenter", "Name and texts", 5 },
    { "powerText", "Name and texts", 5 }, { "powerTextLeft", "Name and texts", 5 },
    { "powerTextCenter", "Name and texts", 5 }, { "leaderIcon", "Status icons", 6 },
    { "raidTargetIcon", "Status icons", 6 }, { "combatStateIndicatorIcon", "Status icons", 6 },
    { "restingIndicatorIcon", "Status icons", 6 }, { "incomingResIndicatorIcon", "Status icons", 6 },
    { "pvpIndicatorIcon", "Status icons", 6 }, { "levelText", "Status icons", 6 },
}
local WHITE = "Interface\\Buttons\\WHITE8X8"
local CAST_SLOT_Y = -42
local STRIP_Y, STRIP_H = 37, 23
local MAX_SCALE = 2.5
-- The frame, its aura strip and its cast scale as one, so their gaps hold. The strip's top edge is the farthest
-- point from the frame's centre (the cast sits closer), so it sets the height one scale step needs.
-- Only a new host size or another detail mode changes the fit; a repaint after a setting write skips it.
local function Fit(self)
    self.fitDirty = false
    local frame = self.unit:Frame()
    -- The portrait sits outside the frame's own width: reserve it on both sides so the centred dummy never clips.
    local portrait = frame.MSUFPortraitHolder
    local width = frame:GetWidth() + (portrait and portrait:IsShown() and 2 * portrait:GetWidth() or 0)
    local fit = math.min(math.max(1, self.host:GetWidth() - 24) / width,
        math.max(1, self.host:GetHeight() - 16) / (2 * (STRIP_Y + STRIP_H)))
    -- A castbar part keeps the dummy at 1:1 above its cast editor.
    local scale = math.min(self.hasDetail and 1 or MAX_SCALE, fit)
    if self.scale ~= scale then
        self.scale = scale
        self.body:SetScale(scale)
    end
end
local function Click(button)
    local sample = button.sample
    if sample.ui.scope ~= "all frames" or not button:IsVisible() or M.IsConfigCombatLocked() then return end
    sample.picked = button
    if sample.ui:SelectPart(button.part, false) then sample:ShowPart(button.part) end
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
        button:SetScript("OnClick", Click)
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
local function Highlight(sample)
    local selected = sample.picked
    if not selected or selected.part ~= sample.part or not selected:IsVisible() then selected = sample.firstLink[sample.part] end
    local anchor = selected or sample.part == "Auras" and sample.auraStrip or sample.unit:Frame()
    -- Only this function anchors the outline, so it keeps the anchor it has on the same frame.
    if sample.outlined == anchor then return end
    sample.outlined = anchor
    sample.outline:ClearAllPoints()
    sample.outline:SetPoint("TOPLEFT", anchor, "TOPLEFT", -2, 2)
    sample.outline:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 2, -2)
end
local function PaintLinks(sample, frame)
    wipe(sample.firstLink)
    for _, spec in ipairs(regions) do
        local key, part, level = spec[1], spec[2], spec[3]
        local visual = frame[key]
        if visual and level == 3 then visual = visual:GetStatusBarTexture() end
        Link(sample, key, part, visual, level)
    end
    Link(sample, "body", "Whole frame", frame, 0)
    M.UnitEditorAuraRows.PaintPreviewAuras(M.UnitEditorAuraRows.PreviewProfile(), PaintAuraLinks, sample)
    Link(sample, "cast", "Castbar", sample.cast:Frame(), 1)
    if not sample.hasDetail then Highlight(sample) end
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
function Sample:Refresh()
    self.paintTask = nil
    if self.ui.scope ~= "all frames" or not self.host:IsVisible() or M.IsConfigCombatLocked() then return end
    if self.hasDetail and self.cast.want then self.cast:Hide() end
    self.root:Activate()
    self.unit:Show()
    if self.fitDirty then Fit(self) end
    if self.hasDetail then self.ui.castPreview:ShowPart(self.part) else self.cast:Show() end
    PaintLinks(self, self.unit:Frame())
end
-- Coalesce slider and color-picker writes until the next visible paint. The queued paint is the menu timer
-- task itself: the window hide cancels it, and a cancelled task never refuses the next request.
function Sample:RequestRefresh()
    local queued = self.paintTask
    if queued and queued.active or not self.host:IsVisible() or self.ui.scope ~= "all frames" then return end
    self.paintTask = M.MenuTimer.After(0, self.paintPending)
end
function Sample:ShowPart(part)
    local detail, wasDetail = M.GlobalPage.IsEditorCastbarPart(part), self.hasDetail
    self.part, self.hasDetail = part, detail
    if detail and not self.ui.castPreview then
        self.ui.castPreview = M.GlobalPage.BuildEditorCastbarPreview(self.detail, self.ui, self.castSlot)
    end
    if self.ui.castPreview and not detail then self.ui.castPreview.editorHost:Hide() end
    if wasDetail ~= detail then
        self.detail:SetShown(detail)
        self.outline:SetShown(not detail)
        self.fitDirty = true
        -- Only the castbar parts run the out-of-menu cast: the page preview follows each change into or out of them.
        if wasDetail or detail then M.RequestBossPagePreviewForKey("uf_editor") end
    end
    self.host:Show()
    if not self.root:IsActive() or self.paintTask then self:Refresh() return end
    if not self.host:IsVisible() or M.IsConfigCombatLocked() then return end
    if self.fitDirty then Fit(self) end
    if detail then
        if self.cast.want then
            self.cast:Hide()
            if self.links.cast then self.links.cast:Hide() end
        end
        self.ui.castPreview:ShowPart(part)
    else
        if wasDetail then
            self.cast:Show()
            Link(self, "cast", "Castbar", self.cast:Frame(), 1)
        end
        Highlight(self)
    end
end
function Sample:Hide()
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
    -- A displaced timer can cross the dummy. Its grips must receive the mouse before the links underneath.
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
    sample.root = MSUF.GF.NewPreviewScene(body)
    sample.unit = sample.root:Unit("player", { sample = { omitUnitAuras = true } })
    -- Compile only the dummy geometry over the active shared profile. Player overrides never enter the sample.
    local meta = {}
    local profile = setmetatable({ player = { width = 232, height = 50, portraitMode = "LEFT",
        showPowerBar = true, showName = true, showHP = true, showLeaderIcon = true, showRaidMarker = true } }, meta)
    function sample.unit:Compile()
        meta.__index = MSUF.UF.Config.GetDB()
        -- The four shared aura workbenches own their paint. Skip private player aura configuration.
        self.spec = MSUF.UF.Config.CompileSpec("player", self.spec, true, profile)
        return self.spec
    end
    sample.castOptions = { width = 232, height = 16, y = CAST_SLOT_Y,
        sample = { kind = "CAST", progress = 0.58, duration = 2.4, name = M.Tr("Arcane Surge"),
            icon = "Interface\\Icons\\Spell_Frost_FrostBolt02", class = "MAGE" } }
    sample.cast = sample.root:Castbar("player", sample.castOptions)
    CreateAuras(sample)
    host:SetScript("OnHide", function() sample.root:Deactivate() end)
    host:SetScript("OnSizeChanged", function()
        sample.fitDirty = true
        sample:Refresh()
    end)
    ui.sharedHost = host
    return sample
end
