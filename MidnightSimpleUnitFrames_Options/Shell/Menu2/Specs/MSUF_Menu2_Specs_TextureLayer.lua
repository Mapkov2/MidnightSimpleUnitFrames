local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, W = M.EditorSpecs, M.Widgets

-- The Texture Layer parts of a unit (7.0 page: Model/MSUF_Menu2_Model_UnitTextureLayer.lua, one set of controls per
-- texture slot). One row per control and slot: the 23 value controls of the three cards (Setup, HP & Visibility,
-- Advanced), the enable switch, the SharedMedia texture picker (a dropdown whose items carry a bar preview), the
-- custom texture path (a text input that commits on Enter or blur) and the four arrows of the gradient direction pad.
-- The page binds each control to the slot it was built for; so does this file, and
-- tools/tests/menu_editor_spec_equiv.lua holds every row to the page's control.
local FILE = "Shell/Menu2/Specs/MSUF_Menu2_Specs_TextureLayer.lua"
local SLOT_PREFIXES = { "texLayer", "texLayer2", "texLayer3" }
local PAD = { up = "GradientDirUp", left = "GradientDirLeft", right = "GradientDirRight", down = "GradientDirDown" }
local PAD_DEFAULT = { up = false, left = false, right = true, down = false }
local REASON, OPTS = "MSUF2_TEXLAYER", { preview = true }
local NOTE = "This control edits the texture-layer slot selected in the accordion's slot bar."
local COMPOSITE = "Executes the existing composite command, conversion or selection-dependent policy."
local NORMALIZES = "Normalizes values or coordinates dependent profile writes and their runtime side effects."

-- The runtime provider resolves on its first write and is kept, so a slider drag does not pay a lookup per step.
local refreshLayers
local function Refresh(unit)
    refreshLayers = refreshLayers or MSUF.Require("MSUF_RefreshUnitTextureLayers", FILE)
    refreshLayers(unit)
end
local function Meta(ctx, slot, path, base, unit, step)
    local meta = M.UnitPage.ReviewedMeta(ctx, "texture_layer." .. path, "setting", "dynamic", NOTE)
    meta.settingKey = unit .. "." .. SLOT_PREFIXES[slot] .. base
    meta.searchSettingKeys = {}
    if base == "NameBanner" or base == "CombatRail" or base == "CombatPortrait" or base == "CombatLevel"
        or base == "ReturnFlash" or base == "ShieldPulse" or base == "Impact" then
        meta.searchSettingKeys[1] = meta.settingKey
    else
        for i, prefix in ipairs(SLOT_PREFIXES) do meta.searchSettingKeys[i] = unit .. "." .. prefix .. base end
    end
    if step then meta.step, meta.roundStep = step, true end
    return meta
end
local function On(unit, slot) return M.UnitPage.ReadBool(unit, SLOT_PREFIXES[slot] .. "Enabled", false) end
-- A row of a slot that is off names the slot's switch first; its own rule speaks once the slot is on.
local function SlotReason(unit, slot) return W.TurnOnReason("Enable Texture Layer", function() return On(unit, slot) end) end
local function PadActive(unit, slot, direction)
    return M.UnitPage.ReadBool(unit, SLOT_PREFIXES[slot] .. PAD[direction], PAD_DEFAULT[direction])
end
local function Choices() return M.TextureLayerChoices end

-- The page's RefreshConditional rules: which of the HP rows apply under the slot's color mode and health condition.
local function Conditions(unit, slot)
    local conf, prefix = M.UnitPage.GetConf(unit), SLOT_PREFIXES[slot]
    local mode, condition = conf[prefix .. "ColorMode"] or "CUSTOM", conf[prefix .. "HealthCondition"] or "ANY"
    local aboveMode, lowAlpha = conf[prefix .. "HealthAboveMode"] or "HEALTH", conf[prefix .. "HealthLowAlphaEnabled"] == true
    local showAbove = mode == "HEALTH" and condition ~= "BELOW"
    return showAbove, condition == "BELOW" or lowAlpha or (showAbove and aboveMode ~= "HEALTH"), lowAlpha
end

-- Whole-number readout shared by the layer size sliders.
local function WholeNumber(control)
    if control.SetValueFormatter then
        control:SetValueFormatter(function(v) return tostring(math.floor((tonumber(v) or 0) + 0.5)) end)
    end
end
-- MSUF textures fit themselves around the frame; moving Width or Height sizes that slot by hand from then on.
local function KeepManualSize(unit, slot)
    local UP, prefix = M.UnitPage, SLOT_PREFIXES[slot]
    local conf = UP.GetConf(unit)
    if conf[prefix .. "SizeMode"] == "MANUAL" or (conf[prefix .. "SizeMode"] == nil and conf[prefix .. "ResponsiveSize"] ~= true) then return end
    UP.SetString(unit, prefix .. "SizeMode", "MANUAL", REASON, OPTS)
    UP.SetBool(unit, prefix .. "ResponsiveSize", false, REASON, OPTS)
end

-- Toggles and sliders write their value as is; the text kinds fall back to the row's default.
local function TextFallback(kind, default)
    if kind ~= "toggle" and kind ~= "slider" then return default end
end

-- A value row, bound to its slot like the page builds it: the read is the saved value (or the default), the write
-- is the unit setter named by the kind and then the layer refresh.
-- extra: values (a dropdown's own list) or choices (its name in M.TextureLayerChoices),
-- slider = { low, high, step, whole }, get / set (a composite row), reason / companion (what that composite names),
-- convert (a write that maps the value first), afterSet (runs before the layer refresh),
-- master (the Enabled switch, gated by the frame only), dependents (a write re-reads the sibling rows),
-- enabled (the rule that enables the row, besides the slot being on), why (the reason that rule gives, function(unit, slot)),
-- commitOnBlur, tip, reapply (picking the shown value again writes it too), preview (what hovering a choice draws,
-- function(conf, slot's prefix, value)).
local function ValueRow(slot, tab, path, base, kind, default, label, extra)
    extra = extra or {}
    Specs.AddRow(("unit.texture_layer.%s\031%d_%s"):format(path, slot, tab), function(env)
        local unit, UP = env.unit, M.UnitPage
        local key = SLOT_PREFIXES[slot] .. base
        local slider = extra.slider
        local values = extra.values or extra.choices and Choices()[extra.choices]
        local args = slider and { label, slider[1], slider[2], slider[3], env.width } or { label, values, env.width }
        local row = { kind, base, default, args, meta = Meta(env.ctx, slot, path, base, unit, slider and slider[4] and 1),
            scope = unit, domain = "textureLayer", commitOnBlur = extra.commitOnBlur, tip = extra.tip }
        row.meta.reapplySelection = extra.reapply
        row.customSetReason = "Writes the texture-layer slot bound to this build and refreshes that selected layer."
        row.get = function()
            if extra.get then return extra.get(unit, slot) end
            if kind == "toggle" then return UP.ReadBool(unit, key, default) end
            if kind == "slider" then return UP.ReadNumber(unit, key, default) end
            local value = UP.GetConf(unit)[key]
            if value == nil or value == "" then value = default end
            return value
        end
        if extra.set then
            row.customSetReason = extra.reason or COMPOSITE
            row.companionWrites = { unit .. "." .. SLOT_PREFIXES[slot] .. extra.companion }
            row.set = function(value) extra.set(unit, slot, value) Refresh(unit) end
        else
            local call = extra.convert and UP.SetString or kind == "toggle" and UP.SetBool or kind == "slider" and UP.SetNumber or UP.SetString
            row.write = { call = call, args = { REASON, OPTS }, convert = extra.convert, fallback = TextFallback(kind, default),
                after = function()
                    if extra.afterSet then extra.afterSet(unit, slot) end
                    Refresh(unit)
                end } --[[schema setter: H4.UnitTextureLayer.1, H4.UnitTextureLayer.3]]
            if extra.convert then row.customSetReason = COMPOSITE end
        end
        return { kind = kind, row = row, values = values, dependents = extra.dependents, switch = extra.switch,
            previewChoice = extra.preview and function(conf, value) extra.preview(conf, SLOT_PREFIXES[slot], value) end or nil,
            beforeBind = slider and (slider[4] and WholeNumber or M.UsePercentInput) or nil,
            enabled = not extra.master and function()
                return On(unit, slot) and (not extra.enabled or extra.enabled(unit, slot))
            end or nil,
            reason = extra.why and W.ReasonChain(SlotReason(unit, slot), extra.why(unit, slot)) or nil }
    end)
end

-- The custom path draws the typed texture (a bundled MSUF texture is the PACK source); clearing it returns to the
-- SharedMedia texture.
local function SetCustomPath(unit, slot, value)
    local UP, path = M.UnitPage, tostring(value or "")
    local mode = path == "" and "SHAREDMEDIA" or "CUSTOM"
    if mode == "CUSTOM" then
        for _, item in ipairs(M.TextureLayerPackItems) do
            if item.texturePreview == path then mode = "PACK" break end
        end
    end
    UP.SetString(unit, SLOT_PREFIXES[slot] .. "SourceMode", mode, REASON, OPTS)
    UP.SetString(unit, SLOT_PREFIXES[slot] .. "CustomTexturePath", path, REASON, OPTS)
end
-- A texture picked from the list is the one drawn: a bundled MSUF texture or an own path gives way to it.
local function UseMediaTexture(unit, slot)
    local conf, prefix = M.UnitPage.GetConf(unit), SLOT_PREFIXES[slot]
    local mode = conf[prefix .. "SourceMode"]
    if (not mode or mode == "SHAREDMEDIA") and (conf[prefix .. "CustomTexturePath"] or "") == "" then return end
    SetCustomPath(unit, slot, "")
end
local function PreviewMediaTexture(conf, prefix, value)
    conf[prefix .. "SourceMode"], conf[prefix .. "Texture"] = "SHAREDMEDIA", value
end
-- Combat state and Current target only share the legacy TARGET visibility: each one retires it on its own write.
local function ReadVisibility(unit, slot)
    local value = M.UnitPage.GetConf(unit)[SLOT_PREFIXES[slot] .. "Visibility"]
    if value ~= "COMBAT" and value ~= "OOC" and value ~= "FADE_OOC" and value ~= "FADE_COMBAT" then return "ALWAYS" end
    return value
end
local function SetVisibility(unit, slot, value)
    local UP, prefix = M.UnitPage, SLOT_PREFIXES[slot]
    local conf = UP.GetConf(unit)
    if conf[prefix .. "Visibility"] == "TARGET" and conf[prefix .. "TargetOnly"] == nil then
        UP.SetBool(unit, prefix .. "TargetOnly", true, REASON, OPTS)
    end
    UP.SetString(unit, prefix .. "Visibility", value or "ALWAYS", REASON, OPTS)
end
local function ReadTargetOnly(unit, slot)
    local conf, prefix = M.UnitPage.GetConf(unit), SLOT_PREFIXES[slot]
    return conf[prefix .. "TargetOnly"] == true or conf[prefix .. "Visibility"] == "TARGET"
end
local function SetTargetOnly(unit, slot, enabled)
    local UP, prefix = M.UnitPage, SLOT_PREFIXES[slot]
    if UP.GetConf(unit)[prefix .. "Visibility"] == "TARGET" then UP.SetString(unit, prefix .. "Visibility", "ALWAYS", REASON, OPTS) end
    UP.SetBool(unit, prefix .. "TargetOnly", enabled, REASON, OPTS)
end

-- A slot's gradient direction pad (the cross of Specs.Bars.PadRows, drawn by the up row): an arrow flips its edge, and the
-- gradient never loses its last one.
local function PadRows(slot)
    Specs.Bars.PadRows(function(value)
        return ("unit.texture_layer.gradient_direction.%s\031%d_advanced"):format(value:lower(), slot)
    end, function(env)
        local unit, UP = env.unit, M.UnitPage
        local function Key(value) return SLOT_PREFIXES[slot] .. PAD[value:lower()] end
        local function Any()
            for edge in pairs(PAD) do if PadActive(unit, slot, edge) then return true end end
        end
        local function GradientOn() return UP.ReadBool(unit, SLOT_PREFIXES[slot] .. "GradientEnabled", false) end
        return { title = "Gradient direction",
            enabled = function() return On(unit, slot) and GradientOn() end,
            reason = W.ReasonChain(SlotReason(unit, slot), W.TurnOnReason("Gradient", GradientOn)),
            lit = function()
                local lit = {}
                for edge in pairs(PAD) do lit[edge:upper()] = PadActive(unit, slot, edge) end
                return lit
            end,
            declaration = function(value)
                local field = unit .. "." .. Key(value)
                return { id = "menu2." .. field, kind = "button", scope = unit, applyDomain = "textureLayer", setting = field }
            end,
            click = function(value)
                return function()
                    UP.SetBool(unit, Key(value), not PadActive(unit, slot, value:lower()), REASON, OPTS)
                    if not Any() then UP.SetBool(unit, Key(value), true, REASON, OPTS) end
                    Refresh(unit)
                end
            end }
    end)
end

local function BlendModeGet(unit, slot) return M.UnitPage.GetConf(unit)[SLOT_PREFIXES[slot] .. "BlendMode"] == "ADD" end
local function BlendModeConvert(value) return value and "ADD" or "BLEND" end

-- Extra rows belong to each existing texture slot. Use the same descriptors for
-- the part list and the row factories so search, undo and preview agree.
local motionRows = {
    { "Motion", "dropdown", "NONE", "Effect", { choices = "motion", dependents = true,
        tip = { "Effect",
            "HP effects keep the frame in place. Frame effects light up the artwork. Use a second layer to run both.",
            { hook = true } } } },
    { "MotionSpeed", "slider", 1, "Animation speed", { slider = { 0.25, 2, 0.05 } } },
    { "MotionStrength", "slider", 0.35, "Effect strength", { slider = { 0, 1, 0.05 } } },
    { "MotionReverse", "toggle", false, "Reverse", {} },
    { "MotionClip", "toggle", true, "Only on filled HP", {} },
}
local function Fitted(unit, slot)
    return M.UnitPage.GetConf(unit)[SLOT_PREFIXES[slot] .. "AnchorTarget"] == "HEALTH_FIT"
end
local function FitReason()
    return function() return M.Tr("Fit to health bar"), "Anchor to" end
end
local fitRows = {
    { "IncludePower", "toggle", false, "Include embedded power bar", {
        enabled = Fitted, why = FitReason,
        tip = { "Include embedded power bar", "Fit the frame around health and embedded power. Detached bars stay separate.", { hook = true } },
    } },
}
local firstFitRows = {
    fitRows[1],
    { "NameBanner", "toggle", false, "Slanted name banner", {
        enabled = Fitted, why = FitReason,
        tip = { "Slanted name banner",
            "Adds a banner behind the name. A dark custom name gets a light banner. Move the name in Text settings. The banner stays visible in combat.",
            { hook = true } },
    } },
}
local function TransitionEnabled(unit, slot)
    local visibility = ReadVisibility(unit, slot)
    return visibility == "FADE_OOC" or visibility == "FADE_COMBAT"
end
local function TransitionReason()
    return function() return M.Tr("Fade out in combat"), "Combat state" end
end
local transitionRows = {
    { "Transition", "dropdown", "FADE", "Combat transition", { choices = "transition",
        enabled = TransitionEnabled, why = TransitionReason,
        tip = { "Combat transition", "Choose the side the texture slides to and from. The health bar stays in place.",
            { hook = true } } } },
    { "TransitionSpeed", "slider", 1, "Transition speed", { slider = { 0.25, 2, 0.05 },
        enabled = TransitionEnabled, why = TransitionReason } },
}
local function CompactEnabled(unit, slot)
    return Fitted(unit, slot) and ReadVisibility(unit, slot) == "FADE_OOC"
end
local function CompactReason(unit, slot)
    if not Fitted(unit, slot) then return FitReason(unit, slot) end
    return TransitionReason()
end
local function ImpactEnabled(unit, slot)
    return Fitted(unit, slot) and MSUF.UFBarTextCommon.CanFlashImpact(M.UnitPage.GetConf(unit))
end
local function ImpactReason(unit, slot)
    if not Fitted(unit, slot) then return FitReason(unit, slot) end
    return function() return M.Tr("Choose a damage trail, healing effect or edge effect first."), "Health change" end
end
local function PortraitEnabled(unit, slot)
    return CompactEnabled(unit, slot) and not M.UnitPage.GetConf(unit).portraitClickable
end
local function PortraitReason(unit, slot)
    if not CompactEnabled(unit, slot) then return CompactReason(unit, slot) end
    return function() return M.Tr("Turn off portrait clicking first."), "Portrait" end
end
local firstRules = {
    transitionRows[1], transitionRows[2],
    { "CombatRail", "toggle", false, "Keep blue line in combat", {
        enabled = CompactEnabled, why = CompactReason,
        tip = { "Keep blue line in combat",
            "Leaves a thin line along the bottom of the health bar when the frame slides away.", { hook = true } },
    } },
    { "CombatPortrait", "toggle", false, "Shrink portrait in combat", {
        enabled = PortraitEnabled, why = PortraitReason,
        tip = { "Shrink portrait in combat",
            "Reduces a non-clickable portrait to 70% until combat ends.", { hook = true } },
    } },
    { "CombatLevel", "toggle", false, "Hide level in combat", {
        enabled = CompactEnabled, why = CompactReason,
        tip = { "Hide level in combat",
            "Hides the level number and badge until combat ends.", { hook = true } },
    } },
    { "ReturnFlash", "toggle", false, "Flash when the frame returns", {
        enabled = CompactEnabled, why = CompactReason,
        tip = { "Flash when the frame returns",
            "Plays one brief blue pulse when combat ends.", { hook = true } },
    } },
    { "ShieldPulse", "toggle", false, "Animate shield gains", {
        enabled = Fitted, why = FitReason,
        tip = { "Animate shield gains",
            "Fades in a growing absorb shield when the shield amount is readable.", { hook = true } },
    } },
    { "Impact", "toggle", false, "Flash on heavy damage", {
        enabled = ImpactEnabled, why = ImpactReason,
        tip = { "Flash on heavy damage",
            "Flashes at the health edge after losing at least 10% of maximum health in one update. Requires readable health and a health change animation.",
            { hook = true } },
    } },
}

function M.EditorSpecs.AddTextureRows(part, setting, scope, suffix)
    local slot = tonumber(setting.prepareValue:match("^(%d)_"))
    local rows, tab = motionRows, "_motion"
    if suffix == "unit.texture_layer.anchortarget" then rows, tab = slot == 1 and firstFitRows or fitRows, "_setup"
    elseif suffix == "unit.texture_layer.combat_state" then rows, tab = slot == 1 and firstRules or transitionRows, "_rules" end
    local value = slot .. tab
    for _, item in ipairs(rows) do
        local control = "menu2.uf_" .. scope .. ".unit.texture_layer." .. item[1]:lower()
        part.settings[#part.settings + 1] = {
            key = control .. "\031unitTextureLayer\031" .. value, control = control, page = setting.page,
            section = "texture_layer", savedKey = scope .. "." .. SLOT_PREFIXES[slot] .. item[1],
            prepareKind = "unitTextureLayer", prepareValue = value, group = setting.group, kind = item[2], label = item[4],
        }
    end
end
for slot = 1, 3 do
    for _, item in ipairs(slot == 1 and firstRules or transitionRows) do
        ValueRow(slot, "rules", item[1]:lower(), item[1], item[2], item[3], item[4], item[5])
    end
end
local frameEffects = { FRAME_GLOW = "Frame glow", FRAME_SCAN = "Frame light sweep", FRAME_BEACON = "Frame pulse" }
for _, item in ipairs(motionRows) do
    local field, extra = item[1], item[5]
    if field ~= "Motion" then
        extra.enabled = function(unit, slot)
            local style = M.UnitPage.GetConf(unit)[SLOT_PREFIXES[slot] .. "Motion"] or "NONE"
            if style == "NONE" then return false end
            if field == "MotionClip" then return not frameEffects[style] end
            if field == "MotionReverse" then return style ~= "PULSE" and style ~= "EDGE_PULSE" and (not frameEffects[style] or style == "FRAME_SCAN") end
            return true
        end
        extra.why = function(unit, slot)
            return function()
                if not extra.enabled(unit, slot) then
                    local style = M.UnitPage.GetConf(unit)[SLOT_PREFIXES[slot] .. "Motion"]
                    if frameEffects[style] then return M.Tr(frameEffects[style]), "Effect" end
                    if style == "PULSE" then return M.Tr("HP pulse"), "Effect" end
                    return M.Tr("Choose a moving effect first."), "Effect"
                end
            end
        end
    end
    for slot = 1, 3 do ValueRow(slot, "motion", field:lower(), field, item[2], item[3], item[4], extra) end
end

local function ManualPlacement(extra)
    extra.enabled = function(unit, slot)
        return M.UnitPage.GetConf(unit)[SLOT_PREFIXES[slot] .. "AnchorTarget"] ~= "HEALTH_FIT"
    end
    extra.why = function(unit, slot)
        return function()
            if not extra.enabled(unit, slot) then return M.Tr("Fit to health bar"), "Anchor to" end
        end
    end
    return extra
end

for slot = 1, 3 do
    -- Setup
    for _, item in ipairs(slot == 1 and firstFitRows or fitRows) do
        ValueRow(slot, "setup", item[1]:lower(), item[1], item[2], item[3], item[4], item[5])
    end
    ValueRow(slot, "setup", "enabled", "Enabled", "toggle", false, "Enable Texture Layer", { master = true, dependents = true })
    ValueRow(slot, "setup", "texture", "Texture", "dropdown", "", "Texture",
        { values = function() return M.StatusBarTextureItems("Same as bar texture") end, dependents = true, reapply = true,
            afterSet = UseMediaTexture, preview = PreviewMediaTexture,
            tip = { "Texture", "Choosing a bar texture replaces the current artwork on this layer. For frame artwork, use MSUF textures above.",
                { hook = true } } })
    ValueRow(slot, "setup", "customtexturepath", "CustomTexturePath", "textinput", "", "Custom texture path",
        { commitOnBlur = true, set = SetCustomPath, companion = "SourceMode",
            tip = { "Custom texture path", "Manual image paths are not checked. Clear the path to use the bar texture. "
                .. "For checked images, use local_media.py from the MSUF GitHub page and select MSUF Local under Texture.", { hook = true } } })
    ValueRow(slot, "setup", "colormode", "ColorMode", "dropdown", "CUSTOM", "Color mode", {
        choices = "colorMode",
        dependents = true,
        tip = { "Color mode", "Single color uses this layer's configured tint. HP gradient follows the shared low, mid and high HP colors.",
            { hook = true } },
    })
    ValueRow(slot, "setup", "colortreatment", "ColorTreatment", "dropdown", "ORIGINAL", "Source color",
        { choices = "colorTreatment" })
    ValueRow(slot, "setup", "anchortarget", "AnchorTarget", "dropdown", "FRAME", "Anchor to", {
        choices = "anchorTarget", dependents = true,
        tip = { "Fit to health bar", "Choose Fit to health bar for automatic sizing. For manual placement choose Whole frame or Health bar.",
            { hook = true } },
    })
    ValueRow(slot, "setup", "anchor", "Anchor", "dropdown", "TOP", "Anchor", ManualPlacement({ choices = "anchor" }))
    ValueRow(slot, "setup", "width", "Width", "slider", 0, "Width",
        ManualPlacement({ slider = { 0, 600, 1, true }, afterSet = KeepManualSize }))
    ValueRow(slot, "setup", "height", "Height", "slider", 16, "Height (0 = auto)",
        ManualPlacement({ slider = { 0, 220, 1, true }, afterSet = KeepManualSize }))
    ValueRow(slot, "setup", "alpha", "Alpha", "slider", 1, "Opacity", { slider = { 0, 1, 0.05 } })
    -- HP & Visibility
    ValueRow(slot, "rules", "healthcondition", "HealthCondition", "dropdown", "ANY", "Show by health", {
        choices = "healthCondition",
        dependents = true,
        tip = { "Show by health", "Below threshold hides this texture until the unit reaches the configured HP threshold.",
            { hook = true } },
    })
    ValueRow(slot, "rules", "healththreshold", "HealthThreshold", "slider", 0.35, "HP threshold", {
        slider = { 0.01, 1, 0.01 },
        enabled = function(unit) local _, used = Conditions(unit, slot) return used end,
        why = function(unit)
            return W.SetValueReason("Show by health", "Below threshold", function() local _, used = Conditions(unit, slot) return used end)
        end,
    })
    ValueRow(slot, "rules", "healthabovemode", "HealthAboveMode", "dropdown", "HEALTH", "Color above threshold", {
        choices = "aboveThreshold",
        dependents = true,
        enabled = function(unit) return (Conditions(unit, slot)) end,
        why = function(unit)
            local function Read(field, default) return M.UnitPage.GetConf(unit)[SLOT_PREFIXES[slot] .. field] or default end
            return W.ReasonChain(W.SetValueReason("Color mode", "HP gradient", function() return Read("ColorMode", "CUSTOM") == "HEALTH" end),
                W.SetValueReason("Show by health", "Any health", function() return Read("HealthCondition", "ANY") ~= "BELOW" end))
        end,
        tip = { "Color above threshold",
            "With HP gradient selected, choose what the texture uses after it passes the threshold.", { hook = true } },
    })
    ValueRow(slot, "rules", "healthlowalphaenabled", "HealthLowAlphaEnabled", "toggle", false, "Change opacity below threshold", {
        dependents = true,
        tip = { "Change opacity below threshold",
            "Uses a separate texture opacity below the HP threshold. The normal Opacity from Setup remains active above it.",
            { hook = true } },
    })
    ValueRow(slot, "rules", "healthlowalpha", "HealthLowAlpha", "slider", 1, "Opacity below threshold", {
        slider = { 0, 1, 0.05 },
        enabled = function(unit) local _, _, low = Conditions(unit, slot) return low end,
        why = function(unit)
            return W.TurnOnReason("Change opacity below threshold", function() local _, _, low = Conditions(unit, slot) return low end)
        end,
    })
    ValueRow(slot, "rules", "combat_state", "Visibility", "dropdown", "ALWAYS", "Combat state",
        { choices = "visibility", get = ReadVisibility, set = SetVisibility, companion = "TargetOnly", reason = NORMALIZES, dependents = true,
            tip = { "Fade out in combat",
                "Fade in or out when combat starts. The reverse transition plays when combat ends. In combat and Out of combat switch instantly.",
                { hook = true } } })
    ValueRow(slot, "rules", "current_target_only", "TargetOnly", "toggle", false, "Current target only",
        { get = ReadTargetOnly, set = SetTargetOnly, companion = "Visibility", reason = NORMALIZES })
    -- Advanced
    ValueRow(slot, "advanced", "level", "Level", "slider", 1, "Layer (0-30)", { slider = { 0, 30, 1, true } })
    ValueRow(slot, "advanced", "cropmode", "CropMode", "dropdown", "FULL", "Texture region", { choices = "cropMode" })
    ValueRow(slot, "advanced", "followframealpha", "FollowFrameAlpha", "toggle", true, "Follow frame transparency")
    ValueRow(slot, "advanced", "roundedclip", "RoundedClip", "toggle", false, "Clip to rounded frame")
    ValueRow(slot, "advanced", "gradientenabled", "GradientEnabled", "toggle", false, "Gradient", { dependents = true, switch = true })
    ValueRow(slot, "advanced", "blendmode", "BlendMode", "toggle", false, "Additive glow",
        { convert = BlendModeConvert, get = BlendModeGet })
    ValueRow(slot, "advanced", "mirrorh", "MirrorH", "toggle", false, "Mirror horizontally")
    ValueRow(slot, "advanced", "mirrorv", "MirrorV", "toggle", false, "Mirror vertically")
    ValueRow(slot, "advanced", "edgesoftness", "EdgeSoftness", "slider", 0, "Edge softness", { slider = { 0, 0.30, 0.02 } })
    PadRows(slot)
end