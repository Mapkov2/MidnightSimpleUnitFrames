-- GlobalBars: Textures responsibility.
local addonName, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.GlobalBarsParts
local BarBackgroundTextureForScope = Parts.BarBackgroundTextureForScope
local BarScopeGet = Parts.BarScopeGet
local BarTextureForScope = Parts.BarTextureForScope
local DB = Parts.DB
local GP = Parts.GP
local Meta = Parts.Meta
local PixelLayoutRegion = Parts.PixelLayoutRegion
local ReadG = Parts.ReadG
local ReadGBool = Parts.ReadGBool
local ScopeDBKeys = Parts.ScopeDBKeys
local ScopeSetOverride = Parts.ScopeSetOverride
local ShapePreviewScope = Parts.ShapePreviewScope
local T = Parts.T
local floor = Parts.floor
local max = Parts.max
local min = Parts.min

-- Reset: every unit and group scope follows Shared again, and its own slanted cut direction goes. The Bars page's Reset button and
-- the editor's row (Specs/MSUF_Menu2_Specs_BarsGlobal.lua) both run it; `ctx` is the one to repaint.
local function ResetScopeOverrides(ctx)
    local scopeValues = GP.SCOPE_VALUES
    local resetDirections = false
    for i = 1, #scopeValues do
        local key = scopeValues[i].value
        if key ~= "shared" then
            ScopeSetOverride(key, "hlOverride", false)
            GP.SetGroupTextureOwner(key, nil)
            local keys, db = ScopeDBKeys(key), DB()
            for j = 1, #(keys or {}) do
                local entry = db[keys[j]]
                if entry and entry.slantedBarDirection ~= nil then
                    entry.slantedBarDirection = nil
                    resetDirections = true
                end
            end
        end
    end
    M.RequestGeneralDomains("MSUF2_BARS_RESET_OVERRIDES", {
        preview = true, applyAll = false, bars = true, barOutline = true, roundedBars = resetDirections, barsScope = "shared",
    })
    M.RequestRefresh(ctx, "bars-reset-overrides")
end

-- Half health and half power, painted by the runtime unit scene so textures,
-- gradients and gloss look exactly as on the frames of the selected scope.
local MATERIAL_PREVIEW_SAMPLE = { hp = .5, power = .5, hpPct = .5, powerPct = .5,
    incoming = 0, absorb = 0, healAbsorb = 0, reducedMax = 0 }
local MATERIAL_PREVIEW_LANE_H, MATERIAL_PREVIEW_GROUP_H = 20, 46
GP.MATERIAL_PREVIEW_HEIGHT = 84

local function MaterialPreviewGroup(key) return key == "party" or key == "raid" end
-- A group scope has one group frame body (health and power); units get two lanes.
local function MaterialPreviewPowerUnit()
    local key = ShapePreviewScope()
    return MaterialPreviewGroup(key) and "player" or key
end

-- The power lane shows the live power type, as the frames do: a priest mana,
-- a warrior rage, a druid the power of its current form. The scope's unit is
-- read while it exists; otherwise (and for Shared and group scopes) the player.
local UnitExists, UnitPowerType, issecretvalue = UnitExists, UnitPowerType, issecretvalue
local function MaterialPreviewLiveUnit()
    local scene = MSUF.UF and MSUF.UF.UnitScene
    local unit = scene and scene.Normalize(MaterialPreviewPowerUnit()) or "player"
    if unit ~= "player" and not (UnitExists and UnitExists(unit)) then unit = "player" end
    return unit
end
-- Classic clients lack some of these events; keep only the ones this client has.
local MATERIAL_POWER_EVENTS = {}
for _, event in ipairs({ "UNIT_DISPLAYPOWER", "PLAYER_SPECIALIZATION_CHANGED", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED" }) do
    if MSUF.Client.SupportsEvent(event) then MATERIAL_POWER_EVENTS[#MATERIAL_POWER_EVENTS + 1] = event end
end
local materialPowerSamples = {}
local function MaterialPreviewPowerSample()
    if not UnitPowerType then return MATERIAL_PREVIEW_SAMPLE end
    local unit = MaterialPreviewLiveUnit()
    local powerType, token = UnitPowerType(unit)
    if issecretvalue and (issecretvalue(powerType) or issecretvalue(token)) then return MATERIAL_PREVIEW_SAMPLE end
    local common = MSUF.UFBarTextCommon
    if common and common.ResolveDisplayedPowerIdentity then
        powerType, token = common.ResolveDisplayedPowerIdentity(unit, powerType, token)
    end
    if powerType == nil and token == nil then return MATERIAL_PREVIEW_SAMPLE end
    -- One sample per power type: the scene re-merges only when the table changes.
    local key = tostring(token or powerType)
    local sample = materialPowerSamples[key]
    if not sample then
        sample = {}
        for field, value in pairs(MATERIAL_PREVIEW_SAMPLE) do sample[field] = value end
        sample.powerType, sample.powerToken = powerType, token
        materialPowerSamples[key] = sample
    end
    return sample
end

function GP.BuildBarMaterialPreview(section, x, y, width)
    local panel = T.Panel(section, nil, T.colors.panel2 or { 0.014, 0.038, 0.072, 0.92 }, T.colors.borderSoft)
    panel:SetPoint("TOPLEFT", section, "TOPLEFT", x, y)
    panel:SetSize(width, GP.MATERIAL_PREVIEW_HEIGHT)
    T.Font(panel, "GameFontNormalSmall", "Live preview", T.colors.muted):SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -8)
    local hpLabel = T.Font(panel, "GameFontHighlightSmall", "Health bar", T.colors.text)
    local powerLabel = T.Font(panel, "GameFontHighlightSmall", "Power bar", T.colors.text)
    hpLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -32)
    powerLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -58)
    -- The floor fits the longest translation even when the font has no width yet.
    local labelW = min(150, max(110, floor(max(hpLabel:GetStringWidth(), powerLabel:GetStringWidth()) + 0.5) + 12))
    local laneW = max(80, width - labelW - 36)
    local hpHost = PixelLayoutRegion(CreateFrame("Frame", nil, panel))
    local powerHost = PixelLayoutRegion(CreateFrame("Frame", nil, panel))
    powerHost:SetPoint("TOPLEFT", panel, "TOPLEFT", 24 + labelW, -54)
    powerHost:SetSize(laneW, MATERIAL_PREVIEW_LANE_H)
    local layoutGroup
    local function Layout()
        local group = MaterialPreviewGroup(ShapePreviewScope())
        if layoutGroup == group then return group end
        layoutGroup = group
        hpHost:ClearAllPoints()
        hpHost:SetPoint("TOPLEFT", panel, "TOPLEFT", group and 12 or 24 + labelW, -28)
        hpHost:SetSize(group and width - 24 or laneW, group and MATERIAL_PREVIEW_GROUP_H or MATERIAL_PREVIEW_LANE_H)
        hpLabel:SetShown(not group)
        powerLabel:SetShown(not group)
        powerHost:SetShown(not group)
        return group
    end
    Layout()
    -- Runs before the surface's own OnShow repaint, so a scope picked while
    -- the page was hidden never paints into the previous layout.
    hpHost:HookScript("OnShow", Layout)
    local health = M.PreviewHelpers.NewRuntimeUnitSurface(hpHost, ShapePreviewScope, MATERIAL_PREVIEW_SAMPLE, function(spec)
        spec.width, spec.height = laneW, MATERIAL_PREVIEW_LANE_H
        spec.power.enabled = false
        spec.prediction.enabled = false
    end, true)
    local power
    -- Runs before the surface's own OnShow repaint: a form or spec change while
    -- the page was hidden paints the new power type on the first frame.
    powerHost:HookScript("OnShow", function() if power then power.sample = MaterialPreviewPowerSample() end end)
    power = M.PreviewHelpers.NewRuntimeUnitSurface(powerHost, MaterialPreviewPowerUnit, MaterialPreviewPowerSample(), function(spec)
        spec.width, spec.height = laneW, MATERIAL_PREVIEW_LANE_H
        spec.power.enabled, spec.power.detached, spec.power.embed = true, false, true
        spec.power.height = MATERIAL_PREVIEW_LANE_H
        spec.prediction.enabled = false
    end, true)
    local paintedScope, paintedRevision
    function panel:Refresh()
        local group = Layout()
        paintedScope, paintedRevision = ShapePreviewScope(), M._msuf2MenuDataRevision
        health:Refresh()
        if not group then power:Refresh(MaterialPreviewPowerSample()) end
    end
    -- Shapeshift, spec, target and focus changes swap the power type while the
    -- preview is visible; only a changed type repaints. No listener while hidden.
    local watcher = CreateFrame("Frame", nil, panel)
    watcher:SetScript("OnEvent", function(_, event, unit)
        if event == "UNIT_DISPLAYPOWER" and unit ~= MaterialPreviewLiveUnit() then return end
        if Layout() then return end
        local sample = MaterialPreviewPowerSample()
        if power.sample ~= sample then power:Refresh(sample) end
    end)
    local function WatchPower(on)
        if not on then watcher:UnregisterAllEvents() return end
        for i = 1, #MATERIAL_POWER_EVENTS do watcher:RegisterEvent(MATERIAL_POWER_EVENTS[i]) end
    end
    watcher:SetScript("OnShow", function() WatchPower(true) end)
    watcher:SetScript("OnHide", function() WatchPower(false) end)
    WatchPower(watcher:IsVisible())
    -- Page refreshes repaint only after a scope switch or a menu data change
    -- (undo, reset, profile); each control write repaints through Refresh.
    function panel:RefreshIfStale()
        if paintedScope ~= ShapePreviewScope() or paintedRevision ~= M._msuf2MenuDataRevision then self:Refresh() end
    end
    panel._msuf2BarMaterialPreview = { health = health, power = power }
    return panel
end

function GP.AbsorbControlMeta(parent, path, classification, frames, selectTab)
    local meta = Meta(path, classification)
    local prepare = meta.prepareExactSearchTarget
    local tab = parent == frames.negative and "negative" or parent == frames.heal and "heal" or "positive"
    meta.searchPrepareKind, meta.searchPrepareValue = "barsAbsorbTab", tab
    meta.legacyBarsSettingKey = meta.searchPrepareSettingKey
    meta.searchPrepareSettingKey = nil
    meta.prepareExactSearchTarget = function(widget, target)
        if prepare then
            local scoped = {}
            for key, value in pairs(target) do scoped[key] = value end
            scoped.prepareKind, scoped.prepareValue = "barsScope", "shared"
            if not prepare(widget, scoped) then return false end
        end
        selectTab(tab)
        return true
    end
    return meta
end

local resolveStatusbarTexture
local function ResolveBarPreviewTexture(key, fallback)
    key = type(key) == "string" and key ~= "" and key or fallback
    if resolveStatusbarTexture == nil then resolveStatusbarTexture = MSUF.Optional("MSUF_ResolveStatusbarTextureKey") or false end
    if resolveStatusbarTexture then
        local texture = resolveStatusbarTexture(key)
        if type(texture) == "string" and texture ~= "" then return texture end
    end
    return "Interface\\Buttons\\WHITE8X8"
end
local function AnchorPreview(category)
    return function(item)
        local foregroundKey = BarTextureForScope()
        local backgroundKey = BarBackgroundTextureForScope()
        local mode = tonumber(item and item.value) or 3
        local textureKey, opacity, color, showAbsorbEdgeGlow
        if category == "negative" then
            textureKey = BarScopeGet("healAbsorbBarTexture", ReadG("healAbsorbBarTexture", ""))
            opacity = tonumber(BarScopeGet("healAbsorbBarOpacity", ReadG("healAbsorbBarOpacity", 1))) or 1
            color = {
                tonumber(ReadG("healAbsorbBarColorR", 0.70)) or 0.70,
                tonumber(ReadG("healAbsorbBarColorG", 0)) or 0,
                tonumber(ReadG("healAbsorbBarColorB", 0)) or 0,
                max(0, min(1, opacity)),
            }
        elseif category == "heal" then
            textureKey = BarScopeGet("healPredictionBarTexture", ReadG("healPredictionBarTexture", ""))
            opacity = tonumber(BarScopeGet("healPredictionBarOpacity", ReadG("healPredictionColorA", 0.45))) or 0.45
            color = {
                tonumber(ReadG("healPredictionColorR", 0)) or 0,
                tonumber(ReadG("healPredictionColorG", 1)) or 1,
                tonumber(ReadG("healPredictionColorB", 0)) or 0,
                max(0, min(1, opacity)),
            }
        else
            textureKey = BarScopeGet("absorbBarTexture", ReadG("absorbBarTexture", ""))
            opacity = tonumber(BarScopeGet("absorbBarOpacity", ReadG("absorbBarOpacity", 0.75))) or 0.75
            color = {
                tonumber(ReadG("absorbBarColorR", 1)) or 1,
                tonumber(ReadG("absorbBarColorG", 1)) or 1,
                tonumber(ReadG("absorbBarColorB", 1)) or 1,
                max(0, min(1, opacity)),
            }
            showAbsorbEdgeGlow = BarScopeGet("fullHealthAbsorbStripe", ReadGBool("fullHealthAbsorbStripe", false)) == true
        end
        return {
            mode = mode,
            category = category,
            dualDirection = true,
            followInsideHealth = category == "negative",
            showAbsorbEdgeGlow = showAbsorbEdgeGlow,
            healthFraction = mode == 4 and 0.84 or 0.68,
            overlayFraction = category == "negative" and 0.16 or 0.22,
            healthTexture = ResolveBarPreviewTexture(foregroundKey, "Blizzard"),
            backgroundTexture = ResolveBarPreviewTexture(backgroundKey, foregroundKey),
            overlayTexture = ResolveBarPreviewTexture(textureKey, foregroundKey),
            healthColor = { 0.12, 0.62, 0.25, 1 },
            backgroundColor = { 0.025, 0.075, 0.045, 0.92 },
            overlayColor = color,
        }
    end
end
-- Negative absorbs have no overflow anchor (choice 4).
local function AnchorValues(preview, skipOverflow)
    local values = {}
    for _, choice in ipairs({
        { 1, "Anchor to left side" }, { 2, "Anchor to right side" }, { 3, "Follow HP bar" },
        { 4, "Follow HP bar (overflow)" }, { 5, "Reverse from max" },
    }) do
        if not (skipOverflow and choice[1] == 4) then
            values[#values + 1] = { value = choice[1], text = choice[2], previewKind = "barOverlay", barPreview = preview }
        end
    end
    return values
end
-- The anchor choices of one absorb tab ("positive", "negative" or "heal"), each with its bar preview. The editor
-- spec of the tab (Specs/MSUF_Menu2_Specs_Health.lua) builds its Anchor dropdown from them.
function Parts.AbsorbAnchorValues(category)
    return AnchorValues(AnchorPreview(category), category == "negative")
end

Parts.ResetScopeOverrides = ResetScopeOverrides
