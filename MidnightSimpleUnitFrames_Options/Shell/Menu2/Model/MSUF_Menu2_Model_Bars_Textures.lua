-- Bars model: the texture scope reads and writes, the override reset and the absorb anchor previews.
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.GlobalBarsParts
local BarBackgroundTextureForScope = Parts.BarBackgroundTextureForScope
local BarScopeGet = Parts.BarScopeGet
local BarTextureForScope = Parts.BarTextureForScope
local DB = Parts.DB
local GP = Parts.GP
local Meta = Parts.Meta
local ReadG = Parts.ReadG
local ReadGBool = Parts.ReadGBool
local ScopeDBKeys = Parts.ScopeDBKeys
local ScopeSetOverride = Parts.ScopeSetOverride
local max = Parts.max
local min = Parts.min

-- The color mode, background and By health colors a frame can own next to its bar style; nil and "GLOBAL" are "Same as All frames".
-- A group's own Dark and One color stay: they belong to those modes, and a group that follows All frames paints neither.
local UNIT_COLOR_KEYS = { "healthColorMode", "barBgColorOverride" }
local GROUP_COLOR_KEYS = { "gfBarMode", "barBgFillMode", "barBgColorMode", "barBgColorOverride",
    "healthGradientLowR", "healthGradientLowG", "healthGradientLowB", "healthGradientMidR", "healthGradientMidG", "healthGradientMidB",
    "healthGradientHighR", "healthGradientHighG", "healthGradientHighB" }
function Parts.OwnsBarColors(entry, isUnit)
    for _, key in ipairs(isUnit and UNIT_COLOR_KEYS or GROUP_COLOR_KEYS) do
        if entry[key] and entry[key] ~= "GLOBAL" then return true end
    end
    return false
end

-- The power bar textures a frame can own. A unit follows All frames with "" or none, a group only with none: its "" names its own
-- bar texture.
local POWER_TEXTURE_KEYS = M.FrameDefaultsOwn.POWER_TEXTURE_KEYS
function Parts.OwnPowerTexture(entry, isUnit, field)
    local value = entry[field]
    if type(value) == "string" and (value ~= "" or not isUnit) then return value end
end
function Parts.OwnsPowerTextures(entry, isUnit)
    for _, field in ipairs(POWER_TEXTURE_KEYS) do
        if Parts.OwnPowerTexture(entry, isUnit, field) then return true end
    end
    return false
end
-- What a frame that follows saves: units the factory profile's "", Pet target and groups no key.
function Parts.FollowedPowerTexture(scope)
    return GP.UNIT_SCOPE_KEYS[scope] and scope ~= "pettarget" and "" or nil
end

-- Reset: every unit and group scope follows Shared again, and its own slanted cut direction goes. The editor's row
-- (Specs/MSUF_Menu2_Specs_BarsGlobal.lua) runs it; `ctx` is the one to repaint.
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
                if entry and GP.IsFrameScope(key) then
                    entry.barStyle = nil
                    for _, field in ipairs(GP.UNIT_SCOPE_KEYS[key] and UNIT_COLOR_KEYS or GROUP_COLOR_KEYS) do
                        M.ControlSchema.ForgetProjection(entry, field)
                        entry[field] = nil
                    end
                    for _, field in ipairs(POWER_TEXTURE_KEYS) do entry[field] = Parts.FollowedPowerTexture(key) end
                    if GP.UNIT_SCOPE_KEYS[key] then
                        entry.healthBarTexture, entry.healthBarBackgroundTexture = nil, nil
                        entry.healthBarColorR, entry.healthBarColorG, entry.healthBarColorB = nil, nil, nil
                    end
                end
                if entry and entry.slantedBarDirection ~= nil then
                    entry.slantedBarDirection = nil
                    resetDirections = true
                end
            end
        end
    end
    -- A frame that follows the All frames Dispel border again needs its Aura sensor.
    Parts.EnsureUnitFrameAuraSensorsForScope("shared")
    M.RequestGeneralDomains("MSUF2_BARS_RESET_OVERRIDES", {
        preview = true, applyAll = false, bars = true, colors = true, barOutline = true, visual = true, roundedBars = resetDirections, dispelPurgeBorder = true,
        barsScope = "shared",
    })
    M.RequestRefresh(ctx, "bars-reset-overrides")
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
        local shared = ResolveBarPreviewTexture(foregroundKey, "Blizzard")
        local scope = GP.CurrentBarsScope()
        local health = GP.UNIT_SCOPE_KEYS[scope] and MSUF.UF.Shared.ResolveUnitHealthTexture(DB()[scope], shared) or shared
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
            healthTexture = health,
            backgroundTexture = backgroundKey ~= "" and backgroundKey and ResolveBarPreviewTexture(backgroundKey, foregroundKey) or health,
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
