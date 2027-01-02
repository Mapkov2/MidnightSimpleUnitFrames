local _, MSUF = ...
local M = MSUF.MSUF2
local Sections = {}
M.UnitEditorSections = Sections

local sectionParts = { transparency = "Opacity", load_conditions = "Visibility", anchoring = "Anchor",
    unit_dispel_symbol = "Dispel Symbol", unit_dispel_overlay = "Dispel" }
local textParts = { hp = "HP Text", power = "Power Text", name = "Name and texts" }
-- One name per part for the unit editor, the group editor and Frame Defaults: the key stays in code, the name is what shows.
local partNames = { Opacity = "Bar opacity", ["Text settings"] = "Text style",
    Health = "Health bar", Power = "Power bar", Name = "Name and font size", ["Name and texts"] = "Name and font size",
    ["Name bar"] = "Name strip", ["HP Text"] = "Health text",
    ["Dispel Symbol"] = "Dispel icon", ["Dispel Overlay"] = "Dispel highlight", ["Texture layer"] = "Texture 1",
    ["Player power bar"] = "Detached power bar", ["Status icons"] = "Status options", ["Allied boss frames"] = "Friendly boss frames",
    ["Show power bar border"] = "Power bar border", ["Absorb (positive)"] = "Absorbs", ["Absorb (negative)"] = "Heal absorbs",
    ["Heal Prediction"] = "Heal prediction", ["Focus kick"] = "Focus interrupt tracker" }
-- A Frame Defaults part holds what every frame shares, so it is named for that set.
local defaultsNames = { ["Whole frame"] = "Anchoring", Health = "Bar look and textures", Power = "Power bar",
    ["Name and texts"] = "Fonts and shadow", ["HP Text"] = "Health text", ["GCD bar"] = "Player GCD bar", ["Outline and borders"] = "Borders and highlights" }
Sections.PartNames, Sections.DefaultsPartNames = partNames, defaultsNames
-- The unit editor's Dispel part is the highlight alone; the group editor's Dispel part holds the dispel border.
local labels = setmetatable({ Dispel = "Dispel highlight" }, { __index = partNames })
local groups = { Anchor = "Frame", Visibility = "Frame", Opacity = "Opacity", Health = "Bars", ["Stack spacing"] = "Frame",
    ["Borders and highlights"] = "Bars", ["Absorb and heal prediction"] = "Bars", ["Name and texts"] = "Text",
    ["HP Text"] = "Text", ["Power Text"] = "Text", ["Text settings"] = "Text", Portrait = "Portrait",
    Power = "Bars", ["Player power bar"] = "Bars", Dispel = "Auras", ["Dispel Symbol"] = "Auras",
    ["Texture layer"] = "Texture layer", ["Texture 2"] = "Texture layer", ["Texture 3"] = "Texture layer",
    ["Status icons"] = "Status icons", ["Focus kick"] = "Castbar", ["GCD bar"] = "Castbar" }
local ranks = { Anchor = 1, Visibility = 2, Health = 1, Power = 2, ["Borders and highlights"] = 3,
    ["Absorb and heal prediction"] = 4, ["Player power bar"] = 5, ["Name and texts"] = 1,
    ["HP Text"] = 2, ["Power Text"] = 3, ["Text settings"] = 4, ["Texture layer"] = 1, ["Texture 2"] = 2, ["Texture 3"] = 3,
    ["Custom container 1"] = 4, ["Custom container 2"] = 5, ["Custom container 3"] = 6, ["Defensive Buffs"] = 7,
    ["Dots on target"] = 7, Dispel = 8, ["Dispel Symbol"] = 9 }
Sections.Order = { "Frame", "Bars", "Text", "Auras", "Portrait", "Status icons", "Class resources", "Castbar", "Texture layer" }
local function Destination(source, s)
    if s.divisionPart then return s.divisionPart end
    local id = s.control
    -- The first four rules name ".unit." and a segment that starts with r, i or p, the next two ".basics.f": most rows skip them.
    if id:find("%.unit%.[rip]") then
        if id:find(".unit.range_fade.",1,true) then return "Visibility" end
        if id:find(".unit.inline_text.",1,true) then return "Text settings" end
        if id:find(".unit.pet_frames.hots",1,true) then return "Buffs" end
        if id:match("%.unit%.portrait%.portraitcastspellicon$") then return "Portrait" end
    end
    local basics = id:find(".basics.f", 1, true)
    if id == "menu2.opt.bars.global.scope.override.enabled" or basics and id:match("%.basics%.fill_direction$") then return "Health" end
    if id:find(".preview.selection.dispel_symbol_offset_", 1, true) then return "Dispel Symbol" end
    if source == "Player power bar" then return "Power" end
    if s.status and not id:find(".status.preview.", 1, true) then return "status:" .. s.status end
    if source == "Status icons" and id:find(".status.level.", 1, true) then return "status:level" end
    if s.section == "texture_layer" then
        local slot = (s.prepareValue or ""):match("^([123])_")
        return slot and slot ~= "1" and "Texture " .. slot or "Texture layer"
    end
    if sectionParts[s.section] then return sectionParts[s.section] end
    local text
    if id:find(".unit.text.", 1, true) then
        text = id:match("%.unit%.text%.(%a+)%.") or id:match("%.unit%.text%.advanced%.(%a+)textlayer$")
        if text == "advanced" then text = id:match("%.advanced%.(%a+)textlayer$") end
    end
    if textParts[text] then return textParts[text] end
    if source == "Dispel" then return "Borders and highlights" end
    if s.section == "bars_absorb" then return "Absorb and heal prediction" end
    if source == "Whole frame" and (s.section == "bars_textures" or s.section == "bars_slanted") then return "Health" end
    if s.section == "fonts_name_power_colors" then
        if id:find(".health.text.",1,true) then return "HP Text" end
        if id:find(".power.text.",1,true) then return "Power Text" end
    end
    if id == "menu2.classpower.advanced.detached.power.text.outline" then
        s.fontField = "boldText"
        return "Text settings"
    end
    if source == "Name and texts" and (s.ownerFlag or s.section == "fonts_global_font" or s.section == "fonts_text_style"
        or id == "menu2.opt.fonts.global.scope.override.enabled") and not id:find(".name.shortening.",1,true)
        and s.section ~= "fonts_name_power_colors" then return "Text settings" end
    return source
end

-- Part names are sentence case: "Leader Icon" reads "Leader icon"; the first word, acronyms and digits stay.
local sentence = {}
function Sections.Sentence(label)
    if type(label) ~= "string" then return label end
    local result = sentence[label]
    if not result then
        local first = true
        result = label:gsub("%S+", function(word)
            if first then first = false return word end
            return word:match("^%u%l+$") and word:lower() or word
        end)
        sentence[label] = result
    end
    return result
end
function Sections.PartName(part, defaults)
    return Sections.Sentence((defaults and defaultsNames or partNames)[part.key] or part.label)
end
-- The scope tabs of both editors: the full name in sentence case ("Focus target"), never a short form.
function Sections.ScopeTab(value, text) return { value = value, text = Sections.Sentence(text) } end
-- One heading per catalog group in every editor: the six inspector groups by name, a raw catalog id ("Shake & Fill Direction")
-- in sentence case with "and".
-- A feature is named as its on/off switch is ("Focus interrupt tracker").
local groupTitles = { look = "Look", shown = "Visibility", size = "Size", text = "Text", colors = "Colors", layer = "Layer",
    ["Focus Kick"] = "Focus interrupt tracker" }
function Sections.GroupTitle(group)
    local title = groupTitles[group]
    if not title and group then
        title = Sections.Sentence((group:gsub(" [&+] ", " and ")))
        groupTitles[group] = title
    end
    return title
end

-- The up arrow builds a gradient's cross pad; the left, right and down rows only keep their ids for search and stay hidden
-- like any twin row until a reveal asks for them. The advanced status test switch writes the basic one's key and hides the same way.
function Sections.PadStub(control)
    if control:find(".status.preview.msuf2_status_adv_test", 1, true) then return true end
    local edge = control:match("gradient%.%a+%.direction%.(%a+)$") or control:match("texture_layer%.gradient_direction%.(%a+)$")
    return edge ~= nil and edge ~= "up"
end

-- Player elements with no preview route of their own: the GCD bar and the resource bars (UnitPreview_Presentation RESOURCE_HANDLES).
local PLAYER_PARTS = { gcdBar = "GCD bar", extraHealth = "Extra health bar", altMana = "Alt mana bar", resourceExtra = "Class resource" }
function Sections.HandlePart(scope, part, section, key)
    -- The timer bar samples (TimerBarPreview): "timer:<id>" and its label and time handles.
    if scope == "player" and section == "timerBar" then return key:match("^timer:%a+") end
    if scope == "target" and section == "classPower" then return "Class resource" end
    if scope == "player" and PLAYER_PARTS[section] then return PLAYER_PARTS[section] end
    if scope == "all frames" or not part or not key then return part end
    if section == "text" then
        local lane = key:match("^(%l+)")
        if key == "hpText" then lane = "hp" elseif key == "powerText" then lane = "power" end
        return textParts[lane] or part
    end
    if section == "texture_layer" then
        local slot = key:match("^texLayer([23])$")
        return slot and "Texture " .. slot or part
    end
    if part == "Player power bar" then return "Power" end
    if section == "dispel_symbol" then return "Dispel Symbol" end
    if section == "status" then
        local id = MSUF.UFPreview.Model.NormalizeStatusPreviewId(key)
        if id == "elite" then id = "eliteicon" end
        local spec = M.UnitPage.FindStatusSpec(scope, id)
        if spec and spec.value == id then return "status:" .. id end
    end
    return part
end

local auraTitles = { layout = "Layout", setup = "Setup", appearance = "Appearance", bars = "Bars",
    filters = "Filters", ordering = "Sorting", behavior = "Sorting", blacklist = "Blacklist", whitelist = "Whitelist" }
-- The style rows of an aura lane go by the feature they shape: the last word of the row's spec section names it.
local styleTitles = { cooldown = "Cooldown", stack = "Stack count", bar = "Duration bar", pandemic = "Pandemic" }
function Sections.StyleFeature(section) return styleTitles[section:match("%l+$")] end
-- The group a section name alone decides is read once per name (the rules look only at the name).
local sectionNames, sectionDetails = {}, {}
local function SectionName(section)
    local name = section:find("visibility",1,true) and "Visibility" or section:find("textures",1,true) and "Textures"
        or section:find("behavior",1,true) and "Behavior" or false
    sectionNames[section] = name
    return name
end
local function SectionDetail(section)
    local name = section:find("cooldown",1,true) and "Cooldown" or section:find("_stack",1,true) and "Stack count"
        or section:find("duration_bar",1,true) and "Duration bar" or false
    sectionDetails[section] = name
    return name
end
local function DetailGroup(part, s)
    if s.layer then return "Layer" end
    if s.color then return "Colors" end
    local id, section = s.control, s.section or ""
    if part.key == "Opacity" then
        -- Two rows named Foreground need their bar's heading, whatever the part's size.
        if id:find(".hp",1,true) then s.keepHeading = true return "Health bar" end
        if id:find(".power",1,true) then s.keepHeading = true return "Power bar" end
        if id:find(".ooc",1,true) then return "Out of combat" end
    end
    if part.textureSlot then
        local field = id:match("%.texture_layer%.(.+)$") or ""
        if field:match("^combat") or field == "returnflash" or field == "shieldpulse" or field == "impact" then return "Visibility" end
        if field:match("^motion") then return "Motion" end
        if field:find("gradient",1,true) then return "Gradient" end
        if field:find("health",1,true) or field:match("^transition") or field == "combat_state" or field == "current_target_only" then
            return "Visibility"
        end
        if field:find("alpha",1,true) then return "Opacity" end
        if field:find("anchor",1,true) or field == "includepower" or field == "namebanner" or field == "width" or field == "height" then
            return "Placement"
        end
        return "Look"
    end
    if part.key == "Power" then
        if id:find(".detached.",1,true) or s.savedKey:find("detachedPower",1,true) then return "Detached power bar" end
        if id:find(".gradient.",1,true) then return "Gradient" end
    end
    if part.key == "Visibility" then
        if id:find(".range_fade.",1,true) then return "Range fade" end
        local field = s.savedKey
        if field:find("Combat",1,true) or field:find("Injured",1,true) then return "Combat" end
        if field:find("Group",1,true) or field:find("Solo",1,true) or field:find("Instance",1,true) then return "Group" end
        return "Hide frame when"
    end
    local named = sectionNames[section]
    if named == nil then named = SectionName(section) end
    if named then return named end
    if s.prepareKind == "unitAuraWorkspace" then
        local tool = (s.prepareValue or ""):match("_(%w+)$")
        if auraTitles[tool] then return auraTitles[tool] end
        if tool == "style" then return Sections.StyleFeature(section) or "Style" end
    end
    local detail = sectionDetails[section]
    if detail == nil then detail = SectionDetail(section) end
    if detail then return detail end
    if part.key == "Portrait" then
        local field = s.savedKey
        if field:find("Dragon") or field:find("Blizzard") then return "Artwork" end
        if field:find("Border") or field:find("Edge") or field:find("Shadow") then return "Border" end
        if field:find("Detached") or field:find("Placement") or field:find("Offset") then return "Placement" end
    end
    if s.textSlot then return s.textSlot == "left" and "Left" or s.textSlot == "right" and "Right" or "Center" end
    return Sections.GroupTitle(s.group)
end

-- Rank native fields by the task people open each part to do. Unlisted controls stay in More Options.
local common = {
    ["Whole frame"] = "useBlizzardFrame rightClickFocusInCombat",
    Anchor = "anchorToUnitframe cooldownAnchorFrameTop point offsetX offsetY",
    Visibility = "loadCondHideNoTarget loadCondHideOutOfCombat loadCondHideInCombat loadCondHideSolo",
    Opacity = "hpBarAlpha powerBarAlpha oocFadeEnabled oocFadeAlpha",
    Health = "healthColorMode healthBarTexture enableGradient verticalFillBars healthLossStyle",
    ["Borders and highlights"] = "barOutlineThickness barOutlineClassColor aggroOutlineMode",
    ["Absorb and heal prediction"] = "positive.enabled negative.enabled prediction.enabled healPredAllHealers",
    ["Name and texts"] = "nameFontSize nameTextAnchor nameClassColor shortening.format max.length",
    ["Text settings"] = "outline fontTextAlpha textBackdrop fontMonochrome",
    Portrait = "portraitRender portraitPlacement portraitMode portraitShape portraitSizeMode portraitSizeOverride portraitWidth portraitHeight",
    Power = "powerFillDirection powerBarDetached powerBarHeight playerPowerSource embedPowerBarIntoHealth",
    ["Class resource"] = "classPowerHeight classPowerWidthMode classPowerWidth classPowerAnchorToCooldown classPowerShape classPowerTexture"
        .. " classPowerShowText classPowerHideOOC",
    ["Alt mana bar"] = "altManaHeight altManaWidthMode altManaWidth altManaTextAnchor",
    ["Extra health bar"] = "playerHPBarAnchor playerHPBarHeight playerHPBarWidthMode playerHPBarWidth",
    ["Resource marks"] = "marks.select marks.target marks.resource marks.value marks.mark marks.add",
    Castbar = "castbar.provider castbar.detached castbar.width_mode castbar.manual_width castbar.height castbar.show_interrupt",
    ["GCD bar"] = "gcdBarDetached gcdBarCombatOnly gcdBarIdle gcdBarAnchor gcdBarX gcdBarY gcdBarWidth gcdBarHeight",
    ["Castbar icon"] = "msuf2_castbar_icon_position msuf2_castbar_icon_size msuf2_castbar_icon_spacing",
    ["Castbar text"] = "msuf2_castbar_spell_position msuf2_castbar_spell_size spell_text_width_mode",
    ["Castbar time"] = "msuf2_castbar_time_format msuf2_castbar_time_position msuf2_castbar_time_size",
    ["Cast target text"] = "msuf2_castbar_target_name_position msuf2_castbar_target_name_size",
    ["Focus kick"] = "focusKickShowCastbar focusKickIconWidth focusKickIconHeight focusKickTextSize focusKickIconAnchor",
    Dispel = "unitDispelOverlayTrigger unitDispelOverlayStyle unitDispelOverlayAlpha dispelOverlayPreview",
    ["Dispel Symbol"] = "unitDispelSymbolTrigger unitDispelSymbolStyle unitDispelSymbolAnchor unitDispelSymbolMode dispelSymbolPreview",
    ["Texture Layer"] = "texture anchortarget includepower namebanner anchor width height motion motionspeed motionstrength",
    Auras = "aura-type icon-size size max-icons max spacing anchor onlymine showcooldown showcooldowntext showstacks showstackcount cooldownsize stacksize",
}

-- Frame Defaults opens on the feature switches. Appearance and placement live in Customize.
local shared = {
    ["Whole frame"] = "anchorToCooldown",
    Health = "barMode",
    ["Absorb and heal prediction"] = "positive.enabled negative.enabled prediction.enabled",
    ["Bar gradients"] = "enableGradient enablePowerGradient",
    ["Bar animation"] = "animateNewIcons realtimePowerText",
    ["Outline and borders"] = "barOutlineThickness",
    ["Frame shape"] = "roundedFramesEnabled slantedBarsEnabled",
    ["Name and texts"] = "fontKey",
    Castbar = "", -- Defaults.Attach adds the icon, name and time switches.
    ["Channel ticks"] = "castbarShowChannelTicks castbarChannelTickSound",
    ["Empowered Casts"] = "empowerColorStages empowerStageBlink",
    ["Interrupt and latency"] = "castbarShowLatency",
    Power = "powerColorMode powerBarBgMatchBarColor",
    ["GCD bar"] = "showGCDBar gcdBarDetached",
    Auras = "styleBorderEnabled styleShadowEnabled",
    Appearance = "styleBorderEnabled styleShadowEnabled",
}
local function Priorities(spec)
    for key, fields in pairs(spec) do
        local ranks, rank = {}, 0
        for field in fields:gmatch("%S+") do
            rank = rank + 1
            ranks[field] = rank
        end
        spec[key] = ranks
    end
end
Priorities(common)
Priorities(shared)

local function Rank(ranks, s)
    if not ranks then return end
    return ranks[s.savedKey:match("([^.]+)$")] or ranks[s.control:match("([^.]+%.[^.]+)$")] or ranks[s.control:match("([^.]+)$")]
end

-- Feature blocks of a part, in the order they are used. A block with a head opens with the switch that gates the rows after
-- it; a title heads a section of the full list (blocks of one title share it), and once a part has a title every
-- later block has one, so no row reads as part of the section above it; promote keeps a block's rows in Basics. Names are
-- saved keys, or control tails where rows share one saved key. Unlisted Basics rows lead the part and unlisted rows follow
-- the blocks in their detail groups.
local layerGradient = { { head = "gradientenabled", rows = "gradient_direction.up gradient_direction.left"
    .. " gradient_direction.right gradient_direction.down" } }
local blocks = {
    Castbar = { { title = "Colors", head = "playerCastbarOverrideEnabled", rows = "playerCastbarOverrideMode playerCastbarOverrideB" } },
    Health = {
        { title = "Color and fill", rows = "healthColorMode healthBarColor healthBarTexture healthBarBackgroundTexture"
            .. " verticalFillBars slantedBarDirection healthTenths" },
        { title = "Health change", rows = "healthLossStyle healthGainStyle healthEdgeStyle" },
        { title = "Gradient and gloss", head = "enableGradient", promote = true,
            rows = "gradientStrength gradientDirUp gradientDirLeft gradientDirRight gradientDirDown" },
        { title = "Gradient and gloss", head = "healthGlossEnabled", rows = "healthGlossStrength" },
        { title = "Maximum-health loss", head = "tempMaxHealthEnabled",
            rows = "tempMaxHealthTexture tempMaxHealthOpacity tempMaxHealthBackgroundOpacity tempMaxHealthColor" },
        { title = "All frames", rows = "hlOverride" },
    },
    Power = {
        { title = "How it fills", rows = "powerFillDirection powerSmoothFill powerChunkedFill powerTenths" },
        { title = "Texture", rows = "powerBarTexture powerBarBgTexture" },
        { head = "powerBarDetached", rows = "" },
        { title = "Detached bar size", under = true, rows = "detachedPowerBarShape detachedPowerBarSyncClassPower"
            .. " detachedPowerBarAnchorToClassPower detachedPowerBarWidthMode detachedPowerBarWidth detachedPowerBarHeight"
            .. " detachedPowerOrbSize detachedPowerBarOutline detachedPowerBarOffsetX detachedPowerBarOffsetY"
            .. " detachedPowerBarFrameLevelOffset" },
        { title = "Detached bar visibility", under = true, rows = "playerPowerHideOOC playerPowerHideWhenEmpty"
            .. " playerPowerHideWhenFull playerPowerIndependentVisibility" },
        { title = "Detached bar text", under = true, rows = "detachedPowerBarTextOnBar powerFontSize powerTextCenterOffsetX"
            .. " powerTextCenterOffsetY powerTextMode powerTextLeft powerTextCenter powerTextRight powerTextCenterHidePercentSymbol"
            .. " powerTextLeftHidePercentSymbol powerTextRightHidePercentSymbol powerTextLayer" },
        { title = "Gradient and gloss", head = "enablePowerGradient", rows = "powerGradientStrength powerGradientDirUp"
            .. " powerGradientDirLeft powerGradientDirRight powerGradientDirDown" },
        { title = "Gradient and gloss", head = "powerGlossEnabled", rows = "powerGlossStrength" },
    },
    ["Name and texts"] = { { head = "nameTextMouseover", rows = "nameTextMouseoverFadeIn nameTextMouseoverFadeOut" } },
    Opacity = { { head = "oocFadeEnabled", rows = "oocFadeAlpha" } },
    ["Buff coverage"] = {
        { rows = "buffCoverageIntellect buffCoverageSpirit buffCoverageStamina buffCoverageWild buffCoverageThorns"
            .. " buffCoverageThornsTankOnly buffCoverageBlessings" },
        { head = "buffCoverageBlessingPriorities", rows = "" },
        { title = "DPS", under = true, rows = "buffCoverageBlessingDPS1 buffCoverageBlessingDPS2 buffCoverageBlessingDPS3" },
        { title = "Healer", under = true, rows = "buffCoverageBlessingHealer1 buffCoverageBlessingHealer2 buffCoverageBlessingHealer3" },
        { title = "Tank", under = true, rows = "buffCoverageBlessingTank1 buffCoverageBlessingTank2 buffCoverageBlessingTank3" },
        { title = "Classes", under = true, rows = "buffCoverageBlessingDRUID buffCoverageBlessingHUNTER buffCoverageBlessingMAGE"
            .. " buffCoverageBlessingPALADIN"
            .. " buffCoverageBlessingPRIEST buffCoverageBlessingROGUE buffCoverageBlessingSHAMAN buffCoverageBlessingWARLOCK"
            .. " buffCoverageBlessingWARRIOR" },
        { title = "Look", rows = "buffCoverageGlow buffCoverageCombat buffCoverageSize buffCoverageAnchor buffCoverageX"
            .. " buffCoverageY buffCoverageLayer" },
    },
    Scaling = {
        { rows = "frameScaleMode frameScaleManual autoScaleIndicatorsOnResize autoScaleAurasOnResize autoScaleTrackedOnResize" },
        { head = "layoutTiersEnabled", rows = "excludeHiddenGroups" },
        { title = "1–10 players", under = true, rows = "scaleAt10 tier10Width tier10Height tier10Growth tier10Position tier10X tier10Y" },
        { title = "11–20 players", under = true, rows = "scaleAt20 tier20Width tier20Height tier20Growth tier20Position tier20X tier20Y" },
        { title = "21–25 players", under = true, rows = "scaleAt25 tier25Width tier25Height tier25Growth tier25Position tier25X tier25Y" },
        { title = "26+ players", under = true, rows = "scaleOver25 tier40Width tier40Height tier40Growth tier40Position tier40X tier40Y" },
    },
    ["Bar gradients"] = {
        { title = "Health bar gradient", head = "enableGradient", promote = true,
            rows = "gradientStrength gradientDirUp gradientDirLeft gradientDirRight gradientDirDown" },
        { title = "Power bar gradient", head = "enablePowerGradient", promote = true,
            rows = "powerGradientStrength powerGradientDirUp powerGradientDirLeft powerGradientDirRight powerGradientDirDown" },
        { title = "Color by remaining health", head = "enableHealthGradient", promote = true,
            rows = "appearance.gradient.reset" },
    },
    ["Bar animation"] = {
        { title = "Aura animations", rows = "animateNewIcons" },
        { title = "Bar and power animations", rows = "realtimePowerText" },
    },
    ["Absorb and heal prediction"] = {
        { title = "Absorbs", head = "positive.enabled", rows = "absorbBarTexture absorbBarOpacity absorbAnchorMode absorbBarHeight absorbBarOffsetY"
            .. " overAbsorbOverlay fullHealthAbsorbStripe" },
        { title = "Heal absorbs", head = "negative.enabled", rows = "healAbsorbBarTexture healAbsorbBarOpacity healAbsorbAnchorMode healAbsorbBarHeight"
            .. " healAbsorbBarOffsetY" },
        { title = "Heal prediction", head = "prediction.enabled", rows = "healPredAllHealers healPredictionBarTexture healPredictionBarOpacity"
            .. " healPredAnchorMode"
            .. " healPredictionBarHeight healPredictionBarOffsetY" },
    },
    ["Texture layer"] = layerGradient, ["Texture 2"] = layerGradient, ["Texture 3"] = layerGradient,
    -- The class resource itself first (its size leads, unlisted), then what only some classes or the preview use. Color rows are
    -- listed for the times a switch keeps them out of the palette; the reset and quick setup rows are the toolbar's twins.
    ["Class resource"] = {
        { title = "Look", rows = "classPowerShape classPowerShapeAlign classPowerTexture classPowerBgTexture classPowerOutline"
            .. " classPowerGap classPowerTickWidth classPowerFillReverse classPowerSmoothFill" },
        { title = "Colors", rows = "classPowerColorByType classPowerComboPointColorMode COMBO_POINTS slots.mode foreground.color"
            .. " background.color slot.1 slot.2 slot.3 slot.4 slot.5 slot.6 slot.7 slot.8 slot.9 slot.10 classPowerFilledAlpha"
            .. " classPowerEmptyAlpha classPowerBgAlpha chargedComboPointBgMode chargedComboPointBgAlpha reset.foreground"
            .. " reset.background slots.reset" },
        { title = "Colors", head = "classPowerFullColorEnabled", rows = "resource.color resource.reset" },
        { title = "Text", head = "classPowerShowText", rows = "classPowerTextMode classPowerTextAlign classPowerFontSize classPowerTextOffsetX"
            .. " classPowerTextOffsetY" },
        { title = "Visibility", rows = "classPowerHideOOC classPowerHideWhenEmpty classPowerHideWhenFull"
            .. " classPowerIndependentVisibility classPowerSyncPlayerPowerOOC" },
        { title = "Position and layer", rows = "classPowerOffsetX classPowerOffsetY classPowerFrameLevelOffset classPowerTextLayer"
            .. " classPowerCooldownTopAnchor" },
        { title = "Class extras", rows = "showChargedComboPoints classPowerShowPrediction runeShowTime showEbonMight showEleMaelstrom"
            .. " showSweepingStrikes" },
        { title = "Class extras", head = "showGuardianIronfur", rows = "guardianIronfurShowHashLines" },
        { title = "Druid forms", rows = "classPowerCasterVisibility classPowerCatVisibility classPowerBearVisibility"
            .. " classPowerMoonkinVisibility" },
        { title = "Druid forms", head = "druidFormResourceLayout", rows = "druidCatResourceOrder1 druidCatResourceOrder2"
            .. " druidCatResourceOrder3 druidBearResourceOrder1 druidBearResourceOrder2 druidFormResourceGap" },
        { title = "Additional resource bar", rows = "resourceExtraWidth resourceExtraHeight resourceExtraOffsetX resourceExtraOffsetY"
            .. " resourceExtraHideOOC resourceExtraIndependentVisibility" },
        { title = "Ignore Pain", head = "showIgnorePain", rows = "ignorePainTimeMarker" },
        { title = "Arcane Surge window", head = "showArcaneWindow", rows = "arcaneWindowText arcaneWindowTextFrom"
            .. " arcaneWindowWarnSeconds arcaneWindowWarnLastGCD arcaneWindowColor arcaneWindowSoulColor arcaneWindowWarnColor" },
        { title = "Mana", rows = "manaUpcomingCost manaRegenStyle manaRegenPause manaGainPulse manaRegenSparkWidth manaRegenSparkAlpha" },
        { title = "Preview", rows = "effect state" },
    },
}
-- A Player timer bar (Castbar home): its switches first, the warning with its threshold, then look and text, its own size last.
local timerBlocks = { { rows = "hideBlizzard showUnderNumbers" }, { head = "lowWarning", rows = "warningPercent" },
    { rows = "texture backgroundTexture labelPosition labelSize labelX labelY timeFormat timePosition timeSize timeFont timeX timeY "
        .. "timeOutline timeRendering timeShadow timeShadowOpacity timeShadowDistance timeColor" },
    { head = "ownSize", rows = "width height" } }
for _, id in ipairs(MSUF.TimerBars.Order) do blocks["timer:" .. id] = timerBlocks end
local function BlockFields(spec)
    local at, pos = {}, 0
    for index, block in ipairs(spec) do
        for field in ((block.head or "") .. " " .. block.rows):gmatch("%S+") do
            pos = pos + 1
            at[field] = { pos = pos, block = index, head = field == block.head, promote = block.promote, title = block.title,
                under = block.under }
        end
    end
    return at
end
-- The block of each row of a part (false for an unlisted row) and its listed rows in block order, read once. Two rows of one
-- saved key share a place in the table; their order in the part keeps them apart the same way every time.
local function BlockOf(part)
    local of = part.blockOf
    if not of then
        local fields, place, listed = BlockFields(blocks[part.key]), {}, {}
        of = {}
        for index, s in ipairs(part.settings) do
            of[s] = Rank(fields, s) or false
            if of[s] then place[s], listed[#listed + 1] = of[s].pos + index / 100000, s end
        end
        table.sort(listed, function(a, b) return place[a] < place[b] end)
        part.blockOf, part.blockListed = of, listed
    end
    return of
end
-- The block of each row of a part with blocks (nil for a part without): the unit editor's homes order a section's rows by it.
function Sections.BlockOf(part)
    if blocks[part.key] then return BlockOf(part) end
end
-- Lead (unlisted Basics rows), blocked (in block order) and rest (unlisted others); then what Basics shows and what only
-- the full list shows. A Basics row stays in Basics, so does every row of a promoting block.
local function SplitBlocks(part, basics, details)
    local of = BlockOf(part)
    local lead, blocked, rest, view, others, shown = {}, {}, {}, {}, {}, {}
    for _, list in ipairs({ basics, details }) do
        for _, s in ipairs(list) do
            shown[s] = true
            if not of[s] then
                local into = list == basics and lead or rest
                into[#into + 1] = s
            end
        end
    end
    for _, s in ipairs(part.blockListed) do
        if shown[s] then blocked[#blocked + 1] = s end
    end
    for _, s in ipairs(lead) do view[#view + 1] = s end
    for _, s in ipairs(blocked) do
        local into = (s.basicRank or of[s].promote) and view or others
        into[#into + 1] = s
    end
    for _, s in ipairs(rest) do others[#others + 1] = s end
    return lead, blocked, rest, view, others
end
-- A heading of the full list: a section of `count` rows. Every section with at least one row folds. The menu state keeps only what was set
-- (EditorShellPanels RowsForPart: the part's in every scope); unset, it is open, but one a long list shuts (LongList) starts
-- folded. A reveal opens the section that holds its row (revealed). listed: its rows are listed, also while the fold that shuts
-- it still moves.
local function SectionHeading(ui, name, count, revealed, shut)
    local open, moving = ui.currentRows.openDetails, ui.sectionFold
    local folds = count >= 1
    if folds and revealed then open[name] = true end
    local expanded = not folds or open[name] or open[name] == nil and not shut
    return { heading = name, section = true, disclosure = folds, expanded = expanded, count = count,
        listed = expanded or moving ~= nil and moving.heading == name }
end
-- The entry of a head row says "head", every row after it in its block says "row". In the full list (titled) a title heads the
-- section of its rows; in a long one only the section that leads the list starts open.
local function BlockEntries(ui, part, list, titled, long)
    local of, entries, current, headed, title, shown = BlockOf(part), {}, nil, nil, nil, true
    local counts, revealed = {}, nil
    if titled then
        for _, s in ipairs(list) do
            local name = of[s] and of[s].title
            if name then
                counts[name] = (counts[name] or 0) + 1
                if s.key == ui.revealSetting then revealed = name end
            end
        end
    end
    for _, s in ipairs(list) do
        local entry, info = { setting = s }, of[s]
        if info then
            if info.block ~= current then
                -- A block that says "under" stays under the head above it (the rows of a raid size sit under its switch).
                current, headed = info.block, info.under and headed or nil
                if titled and info.title ~= title then
                    title, shown = info.title, true
                    if title then
                        local heading = SectionHeading(ui, title, counts[title], revealed == title, long and #entries > 0)
                        entries[#entries + 1], shown = heading, heading.listed
                    end
                end
            end
            if info.head then entry.block, headed = "head", true
            elseif headed then entry.block = "row" end
        end
        if shown then entries[#entries + 1] = entry end
    end
    return entries
end
-- The same marks on the entries of a part that keeps its own headings (the unit Opacity): no split, so its colour links stay.
local function MarkBlocks(part, entries)
    local of, current, headed = BlockOf(part), nil, nil
    for _, entry in ipairs(entries) do
        local info = entry.setting and of[entry.setting]
        if info then
            if info.block ~= current then current, headed = info.block, info.under and headed or nil end
            if info.head then entry.block, headed = "head", true
            elseif headed then entry.block = "row" end
        end
    end
    return entries
end
-- Rows that only matter while a switch of their own section is on (the switch their "needs" line names): in the full list the
-- switch leads them and they sit one step in under it, moved together inside their section, never out of it. None is a row of
-- Basics, which keeps its order. Keyed by editor page and part, as Frame Defaults has parts of the unit editor's names; names as
-- in `blocks`.
local governed = {
    ["frame_defaults/Castbar"] = { { head = "castbarSpellNameShortening", rows = "castbarSpellNameMaxLen castbarSpellNameReservedSpace" } },
    ["frame_defaults/Channel ticks"] = { { head = "castbarShowChannelTicks", rows = "castbarAccentLastTick" } },
    ["frame_defaults/Health"] = {
        { head = "tempMaxHealthEnabled", rows = "tempMaxHealthBackgroundOpacity tempMaxHealthOpacity tempMaxHealthTexture" },
        { head = "healthGlossEnabled", rows = "healthGlossStrength" },
        { head = "powerGlossEnabled", rows = "powerGlossStrength" },
    },
    ["frame_defaults/Interrupt and latency"] = { { head = "enableFocusKickIcon", rows = "focusKickIconHeight focusKickIconWidth"
        .. " focusKickIconOffsetX focusKickIconOffsetY focusKickShowCastbar focusKickTextSize" } },
    -- The class rows share one saved key.
    ["gf_editor/Sorting"] = { { head = "sortClassPriority", rows = "classOrder" } },
    ["gf_editor/Whole group"] = { { head = "preserveRaidGroups", rows = "collapseEmptyGroups" } },
    -- One section on Vanilla only; elsewhere the switch has a section of its own, so nothing moves there.
    ["uf_editor/Castbar"] = { { head = "focusCastbarOverrideEnabled", rows = "focusCastbarOverrideColor" } },
    ["uf_editor/HP Text"] = { { head = "hpTextMouseover", rows = "hpTextMouseoverFadeIn hpTextMouseoverFadeOut" } },
    ["uf_editor/Power Text"] = { { head = "powerTextMouseover", rows = "powerTextMouseoverFadeIn powerTextMouseoverFadeOut" } },
}
-- In each run of rows between two headings, a switch with rows of its own in the same run takes the place of the first of them
-- and its rows follow it in their order; every other row keeps its place.
local function Govern(ui, part, entries)
    local spec = governed[ui.ctx.key .. "/" .. part.key]
    if not spec then return entries end
    local of = part.governOf
    if not of then
        local fields = BlockFields(spec)
        of = {}
        for _, s in ipairs(part.settings) do of[s] = Rank(fields, s) or false end
        part.governOf = of
    end
    local first, count = 1, #entries
    while first <= count do
        local last, heads, rows = first - 1, {}, {}
        while entries[last + 1] and entries[last + 1].setting do
            last = last + 1
            local entry = entries[last]
            local info = of[entry.setting]
            if info and info.head then heads[info.block] = entry
            elseif info then
                rows[info.block] = rows[info.block] or {}
                rows[info.block][#rows[info.block] + 1] = entry
            end
        end
        local run, placed = {}, {}
        for index = first, last do
            local entry = entries[index]
            local info = of[entry.setting]
            local block = info and heads[info.block] and rows[info.block] and info.block
            if not block then run[#run + 1] = entry
            elseif not placed[block] then
                placed[block], heads[block].block, run[#run + 1] = true, "head", heads[block]
                for _, row in ipairs(rows[block]) do row.block, run[#run + 1] = "row", row end
            end
        end
        for index = first, last do entries[index] = run[index - first + 1] end
        first = last + 2
    end
    return entries
end
-- The unit and group editors' homes lead a section's rows the same way: Governs says whether a part has such a switch here.
function Sections.Governs(ui, part) return governed[ui.ctx.key .. "/" .. part.key] ~= nil end
Sections.Govern = Govern
local interruptColors = { ["general.castbarInterruptFeedbackB"] = true, ["general.castbarInterruptUnavailableB"] = true,
    ["general.kickNotReadyColor"] = true, ["general.kickReadyColor"] = true }
local function SplitSharedCastbars(parts)
    local interrupts
    for _, part in ipairs(parts) do if part.key == "Interrupt and latency" then interrupts = part end end
    for i = #parts, 1, -1 do
        local part = parts[i]
        if part.key == "Castbar" then
            local main, empowered = {}, { key = "Empowered Casts", label = "Empowered Casts", category = "Castbars", rank = 4, settings = {} }
            local foreground, background
            for _, row in ipairs(part.settings) do
                if row.savedKey == "general.castbarTexture" then foreground = row
                elseif row.savedKey == "general.castbarBackgroundTexture" then background = row
                else
                    local target = row.section == "castbar_empowered" and empowered.settings or main
                    if interrupts and interruptColors[row.savedKey] then target = interrupts.settings end
                    target[#target + 1] = row
                end
            end
            -- Keep the texture pair together in Customize, foreground first.
            if background then table.insert(main, 1, background) end
            if foreground then table.insert(main, 1, foreground) end
            M.EditorSpecs.AddSharedCastFonts(main)
            part.settings = main
            if #empowered.settings > 0 then parts[#parts + 1] = empowered end
        elseif part.key == "Timer bars" then
            -- The timer bars are Player's (Castbar home: Sections.Arrange).
            table.remove(parts, i)
        end
    end
end
-- Bar look held 66 rows in eleven groups; its tasks are textures, gradients, outline and borders, and animation.
local barLook = { gradients = { key = "Bar gradients", label = "Gradients", rank = 1.1 },
    outline = { key = "Outline and borders", label = "Outline and borders", rank = 1.2 },
    animation = { key = "Bar animation", label = "Animation", rank = 1.3 } }
local function SplitBarLook(parts)
    for _, part in ipairs(parts) do
        if part.key == "Health" then
            local keep, moved = {}, {}
            for _, row in ipairs(part.settings) do
                local id, section, target = row.control, row.section or ""
                if id:find("gradient", 1, true) then target = "gradients"
                elseif section == "bars_outline" or section == "bars_highlight" then target = "outline"
                elseif section == "bars_power" or id:find(".health.fx.", 1, true) or id:find(".bar.health.loss.", 1, true) then target = "animation" end
                local list = target and moved[target]
                if target and not list then list = {} moved[target] = list end
                if list then list[#list + 1] = row else keep[#keep + 1] = row end
            end
            part.settings, part.rank = keep, 1
            for _, name in ipairs({ "gradients", "outline", "animation" }) do
                local spec = barLook[name]
                if moved[name] then
                    parts[#parts + 1] = { key = spec.key, label = spec.label, category = "Bars", rank = spec.rank, barLook = true, settings = moved[name] }
                end
            end
            return
        end
    end
end
local SHARED_REDUNDANT_PARTS = { ["Texture layer"] = true, Portrait = true, Dispel = true, ["Borders and highlights"] = true }
local SHARED_HIDDEN_TWINS = {
    ["general.hpPowerTextSelectedKey"] = true,
    ["general._fontScopeKey"] = true,
    ["arena.hlOverride"] = true,
    ["arena.fontOverride"] = true,
}
-- A second row of a saved key another row of the same step already shows (All frames steps): Gradient strength, the health and
-- power text color modes.
local SHARED_TWIN_CONTROLS = M.KeySetFromWords [[
    menu2.opt.colors.advanced.appearance.gradient.strength menu2.opt.colors.advanced.font.text.mode.hp.text
    menu2.opt.colors.advanced.font.text.mode.power.text
]]
function Sections.PrepareShared(parts)
    SplitSharedCastbars(parts)
    SplitBarLook(parts)
    local outlinePart, bordersPart, animationPart, aurasPart
    for _, part in ipairs(parts) do
        if part.key == "Outline and borders" then outlinePart = part
        elseif part.key == "Borders and highlights" then bordersPart = part
        elseif part.key == "Bar animation" then animationPart = part
        elseif part.key == "Auras" then aurasPart = part end
    end
    if animationPart and aurasPart then
        for i = #aurasPart.settings, 1, -1 do
            local row = aurasPart.settings[i]
            if row.savedKey == "auras3.shared.animateNewIcons" then
                table.remove(aurasPart.settings, i)
                row.detailGroup = "Aura animations"
                animationPart.settings[#animationPart.settings + 1] = row
            end
        end
    end
    if outlinePart and bordersPart then
        for _, row in ipairs(bordersPart.settings) do
            if row.savedKey ~= "general.barOutlineColorA" then
                outlinePart.settings[#outlinePart.settings + 1] = row
            end
        end
    end
    for i = #parts, 1, -1 do
        if SHARED_REDUNDANT_PARTS[parts[i].key] then table.remove(parts, i) end
    end
    for _, part in ipairs(parts) do
        part.sharedSection = true
        if part.key == "Channel ticks" or part.key == "Empowered Casts" or part.key == "Interrupt and latency" or part.key == "GCD bar" then
            part.sidebarParent = "Castbar"
        end
        -- Glow, spark and latency toggles describe optional effects on these shared settings.
        part.alwaysOn = part.key == "Health" or part.barLook or part.key == "Castbar" or part.key == "Interrupt and latency"
        local ranks = part.appearanceKind and shared.Appearance
            or shared[part.key] or part.barLook and shared.Health or common[part.key]
        for _, s in ipairs(part.settings) do
            if part.key == "GCD bar" then s.previewPlacement = M.TimerBarPreview.IsPlacementKey(s.savedKey) end
            if SHARED_HIDDEN_TWINS[s.savedKey] or SHARED_TWIN_CONTROLS[s.control] then s.editorTwin = true end
            s.basicRank = Rank(ranks, s)
            if part.key == "Bar gradients" then
                if s.savedKey == "general.enableHealthGradient" then s.label = M.AdvancedColorsParts.HEALTH_GRADIENT.label end
                s.detailGroup = s.section == "colors_appearance" and "Color by remaining health"
                    or s.savedKey:lower():find("powergradient", 1, true) and "Power bar gradient" or "Health bar gradient"
            elseif part.key == "Bar animation" then
                s.detailGroup = s.savedKey == "auras3.shared.animateNewIcons" and "Aura animations" or "Bar and power animations"
            else
                s.detailGroup = s.detailGroup or Sections.GroupTitle(s.group)
            end
        end
    end
end

local function BasicRank(part, s)
    if s.layer or s.color then return end
    local id = s.control
    if part.status then
        if id:match("%.selected%.anchor$") then return 1 end
        if id:match("%.selected%.symbol$") then return 2 end
        return
    end
    if part.key == "HP Text" or part.key == "Power Text" then
        local order = s.textSlot == "left" and 0 or s.textSlot == "center" and 2 or 4
        if id:match("%.slot%.mode$") then return order + 1 end
        if id:match("%.slot%.size$") then return order + 2 end
        if s.savedKey:match("%.healthTextDecimals$") then return 7 end
        if s.savedKey:match("%.hpFullValueShort$") or s.savedKey:match("%.powerFullValueShort$") then return 8 end
        return
    end
    local ranks = common[part.key]
    if part.textureSlot then ranks = common["Texture Layer"]
    elseif s.prepareKind == "unitAuraWorkspace" then
        part.auraLane = true
        if id:match("%.filters%.non%-player$") then return end
        local field = s.savedKey:match("([^.]+)$")
        if field then
            local suffix = field:gsub("^debuff", ""):gsub("^buff", ""):lower()
            if suffix == "showcooldown" or suffix == "showcooldowntext" then s.label = "Show remaining time" end
            -- The preview already sizes custom text. Keep the two timer options together on tracked DoTs.
            if part.key == "Dots on target" and suffix == "cooldowndecimalseconds" then return common.Auras.cooldownsize end
            if (part.key == "Dots on target" or part.key:match("^Custom container")) and (suffix == "stacksize" or suffix == "cooldownsize") then return end
            -- Spacing belongs beside count on ordinary buff lanes. Keep the timer and stack controls on tracked effects.
            if suffix == "spacing" and part.key ~= "Buffs" and part.key ~= "Debuffs" then return end
            if (part.key == "Buffs" or part.key == "Debuffs") and suffix == "cooldowntextsize" then return end
            local priority = common.Auras[suffix]
            if priority then return priority end
        end
        if id:find(".layout.",1,true) or id:match("%.setup%.aura%-type$") then ranks = common.Auras end
    end
    return Rank(ranks, s)
end

-- Long sections of single parts, split by what their rows are for: the row's spec section or its saved field names its section.
local regroup = {
    Portrait = { portraitZoom = "Look", portraitBgEnabled = "Colors", portraitDragonLayer = "Artwork" },
    ["Borders and highlights"] = { purgeOutlineMode = "Dispel and purge", purgeBorderTest = "Dispel and purge",
        dispelBorderShowOn = "Dispel and purge", dispelOutlineMode = "Dispel and purge", dispelBorderTest = "Dispel and purge",
        dispelBorderTrigger = "Dispel and purge" },
    ["Power Text"] = { powerFullValueShort = "Format", powerTextLeftHidePercentSymbol = "Format", powerTextCenterHidePercentSymbol = "Format",
        powerTextRightHidePercentSymbol = "Format" },
}
-- Buttons the part's toolbar holds (ClassPowerWorkspace.EditorActions) and 7.0 page preview switches the preview window owns
-- (Animate beside Snap, Guides under Preview Layers): their rows show only for a search that lands on them.
local toolbarTwins = { ["menu2.classpower.advanced.quick.setup.class.bar"] = true,
    ["menu2.classpower.class-power-preview.animation.toggle"] = true, ["menu2.classpower.class-power-preview.layer.guides"] = true,
    ["menu2.opt.colors.advanced.class.power.editor.reset.background"] = true,
    ["menu2.opt.colors.advanced.class.power.editor.reset.foreground"] = true,
    ["menu2.opt.colors.advanced.class.power.full.resource.reset"] = true,
    ["menu2.opt.colors.advanced.class.power.resource.slots.reset"] = true }
-- What its part decides about a row: layer, hidden twin, Basics rank, heading and section. The workspace's Combo point colors row
-- writes what the Colors one does (Model_ClassPower comboColorMode), so the part lists one of them.
local function Place(part, s)
    if part.textureSlot and s.control:match("%.texture_layer%.level$") then s.layer = true end
    if Sections.PadStub(s.control) or toolbarTwins[s.control] or s.savedKey == "bars.classPowerSlotColorModes.COMBO_POINTS" then
        s.editorTwin = true
    end
    s.basicRank, s.detailGroup = BasicRank(part, s), DetailGroup(part, s)
    local names = regroup[part.key]
    if names and not (s.layer or s.color) then
        s.detailGroup = names[s.section] or names[s.savedKey:match("([^.]+)$")] or s.detailGroup
    end
    s.basics = s.basicRank ~= nil
    if s.section == "transparency" then s.opacityControl = true end
end
-- A detached power row hides behind the native row of its saved key. Place marks pad stubs as twins, so this follows it.
local function PowerTwins(part)
    if part.key ~= "Power" then return end
    local native = {}
    for _, row in ipairs(part.settings) do
        if row.control:find(".unit.power.", 1, true) then native[row.savedKey] = row end
    end
    for _, row in ipairs(part.settings) do
        if row.control:find("classpower.advanced.", 1, true) and native[row.savedKey] then row.editorTwin = native[row.savedKey] end
    end
end
-- Pick and Clear already sit beside the name field. Keep their catalog IDs
-- searchable, but reveal the one composite row in both frame editors.
function Sections.LinkAnchorFields(part)
    local value, actions = nil, {}
    for _, row in ipairs(part.settings) do
        row.detailGroup = "Anchor"
        local custom = row.control:match("%.custom%.(%a+)$")
        if custom == "value" then
            value = row
            row.basicRank, row.basics = 1.5, true -- directly below Attach to
        elseif custom == "pick" or custom == "clear" then
            actions[custom] = row
        end
    end
    if not value then return end
    value.anchorActions = actions
    for _, action in pairs(actions) do action.editorTwin, action.revealAs = value, value end
end
-- A part's rows get their place when something first reads part.settings (the inspector, a reset, a reveal that lands there),
-- once. Until then the list is part.pending, which a search and a reveal read instead: a scope opens with one part placed.
local function PlaceOnRead(part, key)
    if key ~= "settings" then return end
    local settings = part.pending
    setmetatable(part, nil)
    part.settings, part.pending = settings, nil
    for _, s in ipairs(part.unplaced) do Place(part, s) end
    part.unplaced = nil
    PowerTwins(part)
    if part.key == "Anchor" then Sections.LinkAnchorFields(part) end
    return settings
end
local placeOnRead = { __index = PlaceOnRead }
-- Both catalog entries use NameFormatEditor. Keep the legacy search term
-- and exact control ID, but show one selector in the name inspector.
function Sections.LinkNameFormat(part)
    if not part then return end
    local legacy, format
    for _, row in ipairs(part.settings) do
        if row.control == "menu2.opt.fonts.global.name.shortening.enabled" then legacy = row
        elseif row.control == "menu2.opt.fonts.global.name.shortening.format" then format = row end
    end
    if legacy and format then legacy.editorTwin, legacy.revealAs = format, format end
end
-- The unit editor calls this after its last change to a scope's lists (Decorate, the aura list cards).
function Sections.PlaceLater(parts)
    for _, part in ipairs(parts) do
        if part.unplaced then
            part.pending, part.settings = part.settings, nil
            setmetatable(part, placeOnRead)
        end
    end
end
-- Additional rows for surfaces that can be positioned independently of a unit.
local function AddFrameAnchor(part, suffix, field)
    if not part then return end
    local id = "menu2.opt.castbar.global." .. suffix
    local row = { key = id, control = id, savedKey = "general." .. field, page = "opt_castbar", section = "global",
        kind = "dropdown", group = "size", label = "Anchor", factoryValue = "none", scalarReset = true }
    part.settings[#part.settings+1], part.unplaced[#part.unplaced+1] = row, row
    if part.resetCandidates then part.resetCandidates[#part.resetCandidates+1] = row end
end

-- Player's timer bars (MSUF_TimerBars): one part per timer this client has, in the Castbar home (UnitEditorHomesData). Its switch is
-- the timer's Enable, its reset reaches the shared keys (resetScope) and the preview places the bar, its label and its time
-- (TimerBarPreview.PlaceRow). Their rows (rows(): the All frames catalog's) are read when one of them is first asked for, as a home,
-- a search, a reset or the switch reads it: the Player list opens without them. They run without the Player frame (outsideFrame):
-- with it off, their switches, rows and Reset stay live (EditorShellPanels, UnitEditorHomes).
local TIMER_ROWS = { settings = true, pending = true, unplaced = true, presence = true, resetCandidates = true }
function Sections.AddTimers(parts, rows)
    local bars, byId, timers, unread = MSUF.TimerBars, {}, {}, {}
    function unread.__index(asked, key)
        if not TIMER_ROWS[key] then return end
        for _, timer in ipairs(timers) do
            setmetatable(timer, nil)
            timer.settings, timer.unplaced, timer.resetCandidates = {}, {}, {}
            AddFrameAnchor(timer, "timers." .. timer.timer .. ".anchor", "castbarTimers." .. timer.timer .. ".anchor")
        end
        for _, s in ipairs(rows()) do
            local id, field = s.savedKey:match("^general%.castbarTimers%.(%a+)%.(%w+)$")
            local timer = byId[id]
            if timer then
                -- Its Reset (UnitEditorReset) takes every row but the switch, the placed ones too: only the preview sets those.
                if field == "enabled" then timer.presence = s
                elseif s.scalarReset then timer.resetCandidates[#timer.resetCandidates + 1] = s end
                M.TimerBarPreview.PlaceRow(s, id, field)
                timer.settings[#timer.settings + 1], timer.unplaced[#timer.unplaced + 1] = s, s
            end
        end
        Sections.PlaceLater(timers)
        return asked[key]
    end
    for index, id in ipairs(bars.Order) do
        if bars.IsAvailable(id) then
            local timer = setmetatable({ key = "timer:" .. id, timer = id, label = bars.Labels[id], category = "Castbar", rank = 5 + index,
                unitSection = true, resetScope = "all frames", resetAccess = {}, outsideFrame = true }, unread)
            byId[id], timers[#timers + 1], parts[#parts + 1] = timer, timer, timer
        end
    end
end
function Sections.Arrange(parts, scope)
    local result, byKey, statusLabels = {}, {}, {}
    for _, spec in ipairs(M.UnitPage.StatusValues(scope)) do statusLabels[spec.value] = spec.text end
    local function Section(key)
        local status = key:match("^status:(.+)$")
        if status and not statusLabels[status] then key, status = "Status icons", nil end
        local part = byKey[key]
        if part then return part end
        part = { key = key, label = labels[key] or key, settings = {}, unplaced = {}, unitSection = true, alwaysOn = key == "Health",
            keepHeadings = key == "Opacity", category = groups[key], rank = ranks[key] }
        if status then
            part.status, part.label, part.category = status, statusLabels[status], "Status icons"
        end
        if part.category == "Texture layer" then part.textureSlot = tonumber(key:match("(%d)$")) or 1 end
        byKey[key], result[#result + 1] = part, part
        return part
    end
    local masters = M.UnitEditorOverrides.MASTER_CONTROLS
    for _, source in ipairs(parts) do
        local switchSet
        if source.switches then
            switchSet = {}
            for _, switch in ipairs(source.switches) do switchSet[switch] = true end
        end
        for _, s in ipairs(source.settings) do
            local destination = Destination(source.key, s)
            local part = byKey[destination] or Section(destination)
            local isSwitch = source.presence == s or switchSet ~= nil and switchSet[s] == true
            if isSwitch and source.key ~= "Player power bar" then
                if source.presence == s or part.status or part.textureSlot or s.control:match("%.unit%.text%.%a+%.show$")
                    or s.control:match("%.unit%.dispel%.%a+%.enabled$") then part.presence = s
                else
                    part.switches = part.switches or {}
                    part.switches[#part.switches + 1] = s
                end
            end
            -- A flag's switch is placed now: Overrides.Decorate, which runs before any part is read, overwrites what Place decides.
            if masters[s.control] then Place(part, s) else part.unplaced[#part.unplaced + 1] = s end
            part.settings[#part.settings+1] = s
        end
    end
    AddFrameAnchor(byKey["Focus kick"], "focus.kick.focus.kick.icon.anchor", "focusKickIconAnchor")
    AddFrameAnchor(byKey["GCD bar"], "gcd.gcd.bar.anchor", "gcdBarAnchor")
    M.EditorSpecs.AddHUDTextRows(byKey["Focus kick"], "focusKickText")
    M.EditorSpecs.AddHUDTextRows(byKey["GCD bar"], "gcdBarSpell")
    M.EditorSpecs.AddHUDTextRows(byKey["GCD bar"], "gcdBarTime")
    -- Like the other Player timers, the GCD can be placed separately even with the unit frame off.
    local gcd = byKey["GCD bar"]
    if gcd then
        gcd.outsideFrame = true
        for _, setting in ipairs(gcd.settings) do setting.outsideFrame = true end
    end
    Sections.LinkNameFormat(byKey["Name and texts"])
    local opacity = byKey.Opacity
    if opacity then
        local id = "menu2.uf_" .. scope .. ".unit.transparency.enabled"
        opacity.presence = { key=id, control=id, savedKey=scope .. ".opacityEnabled", page="uf_" .. scope, section="transparency",
            kind="toggle", label="Opacity", group="shown", factoryValue=true }
        opacity.settings[#opacity.settings+1] = opacity.presence
    end
    -- The Class resource part hosts the example picker of the frame preview.
    local class = byKey["Class resource"]
    if class and scope == "player" then M.ResourceExtrasPreview.AddPicker(class) end
    if byKey["Resource marks"] then M.ResourceExtrasPage.AddSelector(byKey["Resource marks"]) end
    if class and scope == "target" then class.targetOutput = true end
    return result
end

-- Headings only help once a part shows more than six rows, and only over two or more of them. Single rows
-- stay loose above the headed groups.
-- full: the headings are the sections of the full list (SectionHeading); elsewhere (Basics, the layer view) they are plain labels.
-- long: the full list of a part with more than FOLD_ROWS rows; led: rows are listed above these entries.
local FOLD_ROWS = 20
local function DetailEntries(ui, rows, full, total, long, led)
    local entries, categories, ordered, loose = {}, {}, {}, {}
    total = total or #rows
    local keep = false
    for _, s in ipairs(rows) do keep = keep or s.keepHeading end
    if total <= 6 and not keep then
        for _, s in ipairs(rows) do entries[#entries + 1] = { setting = s } end
        return entries
    end
    for _, s in ipairs(rows) do
        local name = s.color and "Colors" or s.detailGroup or "Other settings"
        local list = categories[name]
        if not list then
            list = {}
            categories[name], ordered[#ordered + 1] = list, name
        end
        list[#list + 1] = s
    end
    local headed = {}
    for _, name in ipairs(ordered) do
        if #categories[name] > 1 or categories[name][1].keepHeading then headed[#headed + 1] = name
        else for _, s in ipairs(categories[name]) do loose[#loose + 1] = s end end
    end
    for _, s in ipairs(loose) do entries[#entries + 1] = { setting = s } end
    for _, name in ipairs(headed) do
        local list, heading, revealed = categories[name], { heading = name }, false
        if full then
            for _, s in ipairs(list) do revealed = revealed or s.key == ui.revealSetting end
            -- A long list starts with its sections folded, but for the one that leads it: a part never opens on headings alone.
            heading = SectionHeading(ui, name, #list, revealed, long and (#entries > 0 or led))
        end
        entries[#entries + 1] = heading
        if not full or heading.listed then
            for _, s in ipairs(list) do entries[#entries + 1] = { setting = s } end
        end
    end
    return entries
end
-- A long list opens on its lead section only (owner 2026-12-07): one of more than FOLD_ROWS rows. The rows counted are the part's
-- available ones before the palette and the geometry rows that come and go with the preview take theirs. Not counted: the twins
-- a reveal lists (SectionEntries tells them the same way), the placement and size handles (never a row in any mode) and the test
-- switches (as for the six-row rule). A part is the same in every session, so its sections never change their start under the
-- player's hand.
local function LongList(ui, part)
    local presence, sidebar, IsAvailable, count = part.presence, part.sidebarParent, ui.mod.adapter.IsAvailable, 0
    for _, s in ipairs(part.settings) do
        local twin = s.editorTwin or presence and s.savedKey == presence.savedKey and s.control:match("%.enable_now$")
        if (s ~= presence or sidebar) and not s.ephemeral and not twin and not (s.previewPlacement or s.previewSize)
            and (not IsAvailable or IsAvailable(s, ui.scope)) then
            count = count + 1
            if count > FOLD_ROWS then return true end
        end
    end
    return false
end
Sections.LongList = LongList
local function SectionEntries(ui, part, mode, eligible, previewFields)
    local basics, details, rows, tests = {}, {}, {}, 0
    -- A color the part's palette sets now has no row of its own (EditorRows.InPalette).
    local adapter, offered = ui.mod.adapter, ui.inPalette
    local aura = part.auraLane or part.lane
    local presence, sidebar, reveal, n, nb, nd = part.presence, part.sidebarParent, ui.revealSetting, 0, 0, 0
    for _, s in ipairs(eligible or part.settings) do
        local duplicate = s.editorTwin or presence and s.savedKey == presence.savedKey and s.control:match("%.enable_now$")
        -- Scrolling consumes revealSetting. Keep the chosen shortcut available
        -- on subsequent repaints until the user selects something else.
        if (s ~= presence or sidebar) and (not duplicate or reveal == s.key or s == ui.inspectedSetting)
            and not (offered and offered[s])
            and not (aura and s.layer)
            and (eligible or adapter.IsAvailable(s, ui.scope)) then
            local preview = previewFields and previewFields[s] or not previewFields
                and (s.previewPlacement or s.previewSize or s.geometry and ui.preview and adapter.PreviewField(ui, part, s))
            if not preview then
                n = n + 1
                rows[n] = s
                if s.ephemeral then tests = tests + 1 end
                if s.basicRank then
                    nb = nb + 1
                    basics[nb] = s
                else
                    nd = nd + 1
                    details[nd] = s
                end
            end
        end
    end
    table.sort(basics, function(a,b) return a.basicRank < b.basicRank end)
    local selected = ui.inspectedSetting
    if selected and selected.textSlot then
        -- A preview click picks the size and a search can pick the value. Keep the two together.
        local nextSlot = 1
        for index, row in ipairs(basics) do
            if row.textSlot == selected.textSlot then
                table.insert(basics, row == selected and 1 or nextSlot, table.remove(basics, index))
                nextSlot = nextSlot + 1
            end
        end
    end
    local lead, blocked, rest
    -- A part with kept headings (the unit Opacity) lists its rows under those headings, which carry the colour links.
    if (part.unitSection or part.groupBlocks) and blocks[part.key] and not part.keepHeadings then
        lead, blocked, rest, basics, details = SplitBlocks(part, basics, details)
    end
    local total = #rows
    -- A test switch never pushes a part past the six rows that go without headings.
    local folds = total - tests
    local tabs = (ui.scope == "all frames" or total > M.EditorShell.BasicLimit) and #basics > 0 and #details > 0
    if not tabs then
        rows = basics
        for _, s in ipairs(details) do rows[#rows+1] = s end
    end
    ui.basicButton:SetShown(tabs)
    ui.allButton:SetShown(tabs)
    if part.sharedSection and mode == "layer" and not aura then
        local filtered = {}
        for _, s in ipairs(rows) do if s[mode] then filtered[#filtered+1] = s end end
        ui.inspectorMode = mode
        M.EditorShellPanels.AllCount(ui, total)
        return DetailEntries(ui, filtered, false)
    end
    if not part.sharedSection and not aura then
        if ui.layerButton then ui.layerButton:Hide() end
    end
    if mode ~= "basics" then mode = "all" end
    if ui.revealSetting then
        mode = "all"
        for _, s in ipairs(basics) do if s.key == ui.revealSetting then mode = "basics" break end end
    end
    -- A refresh can briefly filter out the only basic switch. Keep the chosen
    -- view so restoring the switch does not leave Frame Defaults in Customize.
    ui.inspectorMode = (tabs or ui.scope == "all frames") and mode or "all"
    if tabs then M.EditorShellPanels.AllCount(ui, total) end
    -- Keep the selected text slot first, followed by its peers and the number format.
    if tabs and mode == "basics" and (part.hasDefaults or part.lane or part.auraLane or part.key == "Portrait" or basics[1].textSlot) then
        local entries = {}
        for _, row in ipairs(basics) do entries[#entries + 1] = { setting = row } end
        return entries
    end
    if blocked then
        if tabs and mode == "basics" then return BlockEntries(ui, part, basics, false) end
        local long = LongList(ui, part)
        local detail, loose = #rest > 0 and DetailEntries(ui, rest, true, folds, long, #lead + #blocked > 0) or {}, 0
        -- A row of the rest that gets no section of its own would follow the last block's section and read as one of its rows,
        -- also while that section is closed: such rows go above the blocks.
        local last = blocked[#blocked]
        if last and part.blockOf[last].title then
            while detail[loose + 1] and detail[loose + 1].setting do
                loose = loose + 1
                lead[#lead + 1] = detail[loose].setting
            end
        end
        for _, s in ipairs(blocked) do lead[#lead + 1] = s end
        local entries = BlockEntries(ui, part, lead, true, long)
        for index = loose + 1, #detail do entries[#entries + 1] = detail[index] end
        return entries
    end
    -- A part without the two tabs lists all its rows: its full list.
    if not tabs then return DetailEntries(ui, rows, true, folds, LongList(ui, part)) end
    if mode == "basics" then return DetailEntries(ui, basics, false, #basics) end
    local long = LongList(ui, part)
    if part.keepHeadings then
        -- Headings name the bar a row belongs to, so Basics and the rest stay one list.
        for _, s in ipairs(details) do basics[#basics + 1] = s end
        return DetailEntries(ui, basics, true, folds, long)
    end
    -- The full list: the Basics rows first and flat, then the remaining rows in their groups.
    local entries = {}
    for _, s in ipairs(basics) do entries[#entries + 1] = { setting = s } end
    for _, entry in ipairs(DetailEntries(ui, details, true, folds, long, #entries > 0)) do entries[#entries + 1] = entry end
    return entries
end
function Sections.Entries(ui, part, mode, eligible, previewFields)
    local entries = SectionEntries(ui, part, mode, eligible, previewFields)
    if part.keepHeadings then return MarkBlocks(part, entries) end
    local full = ui.inspectorMode == "all" or (ui.scope == "all frames" and not ui.basicButton:IsShown())
    return full and Govern(ui, part, entries) or entries
end
