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
    strip:SetSize(4 * 26 - 3, 23)
    strip:SetPoint("BOTTOM", sample.body, "CENTER", 0, 37)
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
local function ShowStaticCast(self, width)
    local castWidth = math.min(232, width)
    if self.castOptions.width ~= castWidth then
        self.castOptions.width = castWidth
        self.cast:SetOptions(self.castOptions)
    end
    self.cast:Show()
end
function Sample:Refresh()
    self.refreshPending = false
    if self.ui.scope ~= "all frames" or not self.host:IsVisible() or M.IsConfigCombatLocked() then return end
    local width = math.max(1, self.body:GetWidth() - 24)
    if self.hasDetail and self.cast.want then self.cast:Hide() end
    self.root:Activate()
    self.unit:Show()
    local frame = self.unit:Frame()
    frame:SetScale(math.min(1, width / frame:GetWidth()))
    if self.hasDetail then self.ui.castPreview:ShowPart(self.part) else ShowStaticCast(self, width) end
    PaintLinks(self, frame)
end
-- Coalesce slider and color-picker writes until the next visible paint.
function Sample:RequestRefresh()
    if self.refreshPending or not self.host:IsVisible() or self.ui.scope ~= "all frames" then return end
    self.refreshPending = true
    C_Timer.After(0, self.paintPending)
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
    end
    self.host:Show()
    if not self.root:IsActive() or self.refreshPending then self:Refresh() return end
    if not self.host:IsVisible() or M.IsConfigCombatLocked() then return end
    if detail then
        if self.cast.want then
            self.cast:Hide()
            if self.links.cast then self.links.cast:Hide() end
        end
        self.ui.castPreview:ShowPart(part)
    else
        if wasDetail then
            ShowStaticCast(self, math.max(1, self.body:GetWidth() - 24))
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
    local host = CreateFrame("Frame", nil, parent)
    host:Hide()
    host:SetAllPoints(parent)
    host:SetClipsChildren(true)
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
        links = {}, firstLink = {} }, { __index = Sample })
    function sample.paintPending() if sample.refreshPending then sample:Refresh() end end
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
        sample = { kind = "CAST", progress = 0.58, duration = 2.4, name = M.Tr("Castbar"),
            icon = "Interface\\Icons\\Spell_Frost_FrostBolt02", class = "MAGE" } }
    sample.cast = sample.root:Castbar("player", sample.castOptions)
    CreateAuras(sample)
    host:SetScript("OnHide", function() sample.root:Deactivate() end)
    host:SetScript("OnSizeChanged", function() sample:Refresh() end)
    ui.sharedHost = host
    return sample
end
