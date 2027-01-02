local MSUF = select(2, ...)
MSUF = MSUF or {}
local SELF = "Shell/Menu2/Model/MSUF_Menu2_Model_UnitCopy.lua"
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

-- The unit copy engine: the copy categories, the field lists each category copies, UnitPage.CopyUnitSettings (the active
-- profile) and UnitPage.CopyUnitInto (a private profile: the Copy window counts and pictures a copy before it runs). UI-free.
local WL, KSW, VTP = M.WordList, M.KeySetFromWords, M.ValueTextPairs
local DeepCopy = M.DeepCopy
local UnitPage = M.UnitPage
local DropUnsupportedUnits, CanonUnitKey, EnsureUnitDB = UnitPage.DropUnsupportedUnits, UnitPage.CanonUnitKey, UnitPage.EnsureUnitDB
local CASTBAR_FIELDS, STATUS_CONTROLS, ARENA_SLOTS = UnitPage.CASTBAR_FIELDS, UnitPage.STATUS_CONTROLS, UnitPage.ARENA_SLOTS
--- Appends lead .. prefix .. suffix for every prefix and suffix, in order.
local function AppendCombinedFields(list, lead, prefixes, suffixes)
    for _, prefix in ipairs(prefixes) do
        for _, suffix in ipairs(suffixes) do list[#list + 1] = lead .. prefix .. suffix end
    end
    return list
end
local CASTBAR_COPY_SUFFIXES = WL [[
    IconPosition IconSize IconZoom IconOffsetX IconOffsetY IconSpacing IconBorderThickness IconBorderStyle
    IconShape IconFrameLevelOffset SpellNamePosition SpellNameFontSize TextOffsetX TextOffsetY SpellNameMaxWidth
    SpellNameTruncate TimePosition TimeFontSize TimeOffsetX TimeOffsetY FrameLevelOffset GlowMode SpellNameColorR
    SpellNameColorG SpellNameColorB TimeColorR TimeColorG TimeColorB]]
--- OffsetX/OffsetY mean two different things depending on the detach state: anchored
--- to the unit frame they are a relative gap and safe to copy, detached they are an
--- absolute UIParent position (see MSUF_CastbarAnchors) and copying them would stack
--- both castbars on the same screen spot. Only the relative case travels.
local CASTBAR_TARGET_NAME_COPY_SUFFIXES = WL [[
    TargetNamePosition TargetNameFontSize TargetNameAlign TargetNameOffsetX TargetNameOffsetY TargetNameColorR
    TargetNameColorG TargetNameColorB]]
local COPY_POWER_BAR_FIELDS = WL [[
    showPowerBar powerBarHeight embedPowerBarIntoHealth powerHideMissingResource powerBarBorderEnabled powerBarBorderThickness
    powerBarBorderColorR powerBarBorderColorG powerBarBorderColorB powerSmoothFill powerChunkedFill powerTenths powerFillDirection
    powerBarDetached detachedPowerBarShape detachedPowerOrbSize detachedPowerBarWidth detachedPowerBarHeight
    detachedPowerBarOffsetX detachedPowerBarOffsetY detachedPowerBarAnchorMode detachedPowerBarFrameLevelOffset
    detachedPowerBarTextOnBar detachedPowerBarSyncClassPower detachedPowerBarAnchorToClassPower powerBarTexture
    powerBarBgTexture]]
--- Must cover every per-unit portrait key the engine reads (CompileUnitPortrait in
--- MSUF_UF_Config.lua) and the Visuals page binds. Border/background COLORS are
--- intentionally absent: those live in MSUF_DB.general and are shared by all units.
--- unit_copy_semantics_smoke extracts the bound keys from the Visuals page source and
--- fails when a new portrait control is missing here.
local COPY_PORTRAIT_FIELDS = WL [[
    portraitMode portraitSide portraitRender portraitClassStyle portraitCastSpellIcon portraitCrowdControl portraitClickable portraitBlizzardElite
    portraitBlizzardCorner portraitBlizzardDirection portraitBlizzardStandaloneRing portraitShape
    portraitSizeMode portraitSizeOverride portraitWidth portraitHeight portraitOffsetX portraitOffsetY
    portraitZoom portraitPanX portraitPanY portraitModelRotation portraitPlacement portraitDetachedPoint portraitDetachedTo
    portraitOverlayAlign portraitLevelOffset portraitAlpha portraitBorderStyle portraitEdgeSoftness
    portraitBorderArt portraitBorderDirection portraitBorderThickness portraitBgEnabled portraitBgColorMode
    portraitBgAlpha portraitFillBorder
    portraitDecoOverride portraitFlip portraitInnerShadow portraitDragonArtwork portraitDragonScale
    portraitDragonX portraitDragonY portraitDragonFlip portraitDragonInInstances portraitDragonLayer
    portraitDragonLevel]]
-- Include the legacy offset, decimals and font aliases below. An absent
-- modern key can otherwise resurrect the old destination value on reload.
local COPY_TEXT_FIELDS = WL [[
    nameTextMouseover hpTextMouseover powerTextMouseover
    nameTextMouseoverFadeIn nameTextMouseoverFadeOut hpTextMouseoverFadeIn hpTextMouseoverFadeOut powerTextMouseoverFadeIn powerTextMouseoverFadeOut
    showName showHP showPower showPowerText nameTextAnchor nameOffsetX nameOffsetY nameFontSize
    textLeftCustom textCenterCustom textRightCustom powerTextLeftCustom powerTextCenterCustom powerTextRightCustom
    hpOffsetX hpOffsetY hpFontSize hpTextMode textLeft textCenter textRight
    hpTextLeftHidePercentSymbol hpTextCenterHidePercentSymbol hpTextRightHidePercentSymbol
    hpTextLeftAbsorbIcon hpTextCenterAbsorbIcon hpTextRightAbsorbIcon
    hpTextReverse hpTextSeparator healthTextDecimals hpFullValueShort hpAbsorbIcon
    powerOffsetX powerOffsetY powerFontSize powerTextMode powerTextLeft powerTextCenter powerTextRight
    powerTextLeftHidePercentSymbol powerTextCenterHidePercentSymbol powerTextRightHidePercentSymbol powerTextSeparator powerFullValueShort
    nameTextLayer hpTextLayer powerTextLayer
    hpTextLeftOffsetX hpTextLeftOffsetY hpTextCenterOffsetX hpTextCenterOffsetY hpTextRightOffsetX hpTextRightOffsetY
    powerTextLeftOffsetX powerTextLeftOffsetY powerTextCenterOffsetX powerTextCenterOffsetY powerTextRightOffsetX powerTextRightOffsetY
    hpPowerTextOverride
    fontOverride fontStyle savedFontStyle fontKey fontFamily boldText noOutline textBackdrop fontMonochrome fontSlug fontOutline
    fontShadowStrength fontShadowOpacity fontShadowDistance fontTextAlpha fontBaselineOffset
    useGlobalFontColor fontR fontG fontB nameColorMode nameColorR nameColorG nameColorB nameClassColor npcNameRed nameNpcClassColor
    colorPowerTextByType powerTextColorByType colorHealthTextByHealth
    npcNameColorR npcNameColorG npcNameColorB healthTextColorR healthTextColorG healthTextColorB powerTextColorR powerTextColorG powerTextColorB
    nameShortenEnabled nameClipSide nameMaxChars nameNoEllipsis nameFormat
    shortenNames shortenNameClipSide shortenNameMaxChars shortenNameShowDots
    hpTextLeftFontSize hpTextCenterFontSize hpTextRightFontSize
    powerTextLeftFontSize powerTextCenterFontSize powerTextRightFontSize
    directTextLayout
    nameAnchor nameTextOffsetX nameTextOffsetY hpTextOffsetX hpTextOffsetY
    powerTextOffsetX powerTextOffsetY hpTextDecimals textLayer fontSize
]]
--- With directTextLayout on, these keys ARE the text layout: MSUF_UF_Config resolves
--- every name/health/power slot from direct<Slot>Point/RelativePoint/OffsetX/OffsetY
--- and takes the name color from directNameColor. Skipping them left the destination
--- on its own placement, so a Text copy appeared to do nothing at all.
--- Mirrors DIRECT_TEXT_LAYOUTS in UnitFrames/Engine/MSUF_UF_Config.lua.
AppendCombinedFields(COPY_TEXT_FIELDS, "direct", WL [[Name HealthLeft HealthCenter HealthRight PowerLeft PowerCenter PowerRight]],
    WL [[Point RelativePoint OffsetX OffsetY Color]])
local COPY_STATUSICON_FIELDS = WL [[stateIconsAlpha statusIconsAlpha statusTextEnabled
    levelIndicatorDifficultyColor levelIndicatorForeverBadge]]
local SCOPED_ICONS = {}
for _, spec in ipairs(STATUS_CONTROLS) do
    local fields = COPY_STATUSICON_FIELDS
    if spec.allowed then
        fields = spec.value == "statusThreat" and WL("threatIndicatorColorCurve threatIndicatorBackground") or {}
        SCOPED_ICONS[#SCOPED_ICONS + 1] = { allowed = spec.allowed, fields = fields }
    end
    M.CopyFieldsFromSpecs({ spec }, spec.value, fields, "show iconStyle customIcon x y anchor size layer symbol")
end
--- Most fields below "healthColorMode" are the per-unit Bars override scope (gated by
--- hlOverride, see MSUF_Menu2_Bindings BARS_SCOPE_KEYS). UnitFrame Dispel Overlay/Symbol
--- are the deliberate exception: they are copied with Frame settings but stay owned by
--- the source/destination units regardless of the Bars override. powerSmoothFill is
--- owned by the Power Bar category, hpPowerTextOverride by Text.
--- The frame's own on/off switch never travels: copying a look never turns a frame on or off. The text switches
--- (showName, showHP, showPower) belong to Text only: a smaller frame takes Health bar and keeps its own texts.
local COPY_FRAME_BASIC_FIELDS = WL [[
    reverseFillBars verticalFillBars smoothFill chunkedFill healthColorMode healthBarTexture healthBarBackgroundTexture barStyle frameBarShape
    slantedBarDirection healthBarColorR healthBarColorG healthBarColorB
    healthLossStyle healthGainStyle healthEdgeStyle healthTenths emberFill healFlash hlOverride barTexture barBackgroundTexture barBgTexture
    barOutlineThickness barOutlineLayer barOutlineStrata barOutlineTexture barOutlineClassColor barOutlineInside
    barOutlineColorR barOutlineColorG barOutlineColorB barOutlineColorA
    highlightBorderThickness hlAggroSize aggroOutlineMode dispelOutlineMode purgeOutlineMode dispelBorderTrigger dispelBorderShowOn
    unitDispelOverlayEnabled unitDispelOverlayStyle unitDispelOverlayOnHealth unitDispelOverlayAlpha unitDispelOverlayTrigger
    unitDispelSymbolEnabled unitDispelSymbolStyle unitDispelSymbolMode unitDispelSymbolTrigger
    unitDispelSymbolSize unitDispelSymbolSpacing unitDispelSymbolGrowth unitDispelSymbolAnchor
    unitDispelSymbolX unitDispelSymbolY unitDispelSymbolAlpha unitDispelSymbolLayer unitDispelSymbolStrata
    hlPrioEnabled hlPrioOrder highlightPrioEnabled highlightPrioOrder barOutlineColorMode
    healthGlossEnabled healthGlossStrength powerGlossEnabled powerGlossStrength absorbBarTexture healAbsorbBarTexture
    enableAbsorbBar absorbTextMode absorbAnchorMode absorbBarHeight absorbBarOffsetY absorbBarOpacity
    healAbsorbEnabled healAbsorbAnchorMode healAbsorbBarHeight healAbsorbBarOffsetY healAbsorbBarOpacity
    healPredEnabled healPredAllHealers healPredAnchorMode healPredictionBarHeight healPredictionBarOffsetY healPredictionBarOpacity healPredictionBarTexture
    overAbsorbOverlay fullHealthAbsorbStripe
    enableGradient enablePowerGradient gradientStrength gradientDirection
    powerGradientStrength aggroMode tempMaxHealthEnabled tempMaxHealthTexture tempMaxHealthOpacity
    tempMaxHealthBackgroundOpacity tempMaxHealthColorR tempMaxHealthColorG tempMaxHealthColorB
    gradientDirRight gradientDirLeft gradientDirUp gradientDirDown
    powerGradientDirection powerGradientDirRight powerGradientDirLeft powerGradientDirUp powerGradientDirDown
    gradientOverride gradientOverrideVersion gradientOverrideKeys
    healthBarGradientColorR healthBarGradientColorG healthBarGradientColorB
    powerBarGradientColorR powerBarGradientColorG powerBarGradientColorB
    barBgColorOverride bgR bgG bgB
]]
local COPY_TRANSPARENCY_FIELDS = WL [[
    opacityEnabled
    hpBarAlpha powerBarAlpha hpBgAlpha powerBarBgAlpha alphaExcludeTextPortrait alphaExcludePredictionBars
    fadeInOnShow oocFadeEnabled oocFadeAlpha rangeFadeEnabled rangeFadeAlpha rangeFadeLayerMode]]
-- Keep the first-slot-only field in a WL literal so
-- unit_copy_coverage_smoke.lua can audit the dynamically-prefixed suffix set.
local COPY_TEXLAYER_FIELDS = WL [[texLayerNameBanner
    texLayerCombatRail texLayerCombatPortrait texLayerCombatLevel texLayerReturnFlash texLayerShieldPulse texLayerImpact]]
AppendCombinedFields(COPY_TEXLAYER_FIELDS, "", { "texLayer", "texLayer2", "texLayer3" },
    WL [[
        Enabled SourceMode Atlas Texture CustomTexturePath Alpha FollowFrameAlpha Strata Level AnchorTarget IncludePower
        Anchor OffsetX OffsetY ResponsiveSize SizeMode EdgeAttach Width Height ColorMode ColorTreatment
        ColorR ColorG ColorB GradientEnabled Gradient2R Gradient2G Gradient2B GradientDirRight
        GradientDirLeft GradientDirUp GradientDirDown BlendMode MirrorH MirrorV CropMode EdgeSoftness
        Motion MotionSpeed MotionStrength MotionReverse MotionClip
        Visibility Transition TransitionSpeed RoundedClip TargetOnly HealthCondition HealthThreshold HealthLowAlphaEnabled
        HealthLowAlpha HealthAboveMode]])
local COPY_LOAD_CONDITION_FIELDS = WL [[
    loadCondHideInHousing loadCondHideInCombat loadCondHideInGroup loadCondHideInInstance loadCondHideInVehicle
    loadCondHideMounted loadCondHideNoTarget loadCondHideOutOfCombat loadCondHideOutOfCombatNoTarget
    loadCondHideResting loadCondHideSolo loadCondHideStealthed loadCondShowWhenInjured loadCondActive]]
--- Size only. Placement (offsetX/offsetY, point/relativePoint, anchorFrameName and
--- anchorToUnitframe) must never travel through Copy To: two unit frames sharing a
--- placement land exactly on top of each other, and the covered one is then
--- unreachable for dragging. Frames are positioned in MSUF Edit Mode, not by copying.
--- Boss layout also describes the boss1-boss5 container rather than one unit frame,
--- so it has no semantic equivalent on Player/Target/Focus and must never be cleared
--- when a normal unit's frame size is copied to Boss.
local COPY_LAYOUT_FIELDS = WL [[width height]]
local AURA_COPY_UNITS = DropUnsupportedUnits(KSW("player pet target focus boss arena"))
local AURA_COPY_FLAGS = { player = "showPlayer", pet = "showPet", target = "showTarget", focus = "showFocus", boss = "showBoss", arena = "showArena" }
local AURA_BOSS_RUNTIME_UNITS = WL("boss1 boss2 boss3 boss4 boss5")
local AURA_ARENA_RUNTIME_UNITS = (function()
    local units = WL("arena1 arena2 arena3")
    for arenaIndex = 4, ARENA_SLOTS do units[#units + 1] = "arena" .. arenaIndex end
    return units
end)()
local UF_COPY_CATEGORIES = {
    { key = "basics",       keys = COPY_FRAME_BASIC_FIELDS, label = "Basics",     default = true,
        description = "Copies the frame toggle, fill direction and health coloring, plus " ..
        "this unit's Bars overrides: bar textures, outline, highlight priority, gradient, absorb and heal prediction." },
    { key = "text",         keys = COPY_TEXT_FIELDS, label = "Text",             default = true,
        description = "Copies every text slot with its content, size and position, " ..
        "plus this unit's font overrides: font, outline, shadow, text color and name shortening." },
    { key = "portrait",     keys = COPY_PORTRAIT_FIELDS, label = "Portrait",         default = true },
    { key = "power",        keys = COPY_POWER_BAR_FIELDS, label = "Power bar",        default = true },
    { key = "auras",        label = "Aura Options",     default = true, description = "Copies this UnitFrame's Aura visibility, layout, filters, " ..
        "blacklists, Custom Aura setup and tracked spells. Aura Style and the global Appearance theme remain unchanged." },
    { key = "aurastyle",    label = "Aura Style",       default = true, description = "Copies this UnitFrame's Buff, Debuff, Custom Aura, Player " ..
        "Defensive and Dots on Target presentation, including text, swipe, icon zoom, duration bars, Pandemic and Full-Frame effects. Aura Options " ..
        "and the global Appearance theme remain unchanged." },
    { key = "castbar",      suffixes = CASTBAR_COPY_SUFFIXES, label = "Castbar",          default = true },
    { key = "status",       keys = COPY_STATUSICON_FIELDS, scoped = SCOPED_ICONS, label = "Status icons",     default = true },
    { key = "load",         keys = COPY_LOAD_CONDITION_FIELDS, label = "Visibility",  default = true },
    { key = "transparency", keys = COPY_TRANSPARENCY_FIELDS, label = "Opacity",          default = true },
    { key = "texlayer",     keys = COPY_TEXLAYER_FIELDS, label = "Texture layer",    default = true },
    { key = "layout",       keys = COPY_LAYOUT_FIELDS, label = "Frame size",       default = false,
        description = "Copies the frame width and height only. Position and anchoring never travel with a copy; place frames in MSUF Edit Mode." },
}
local function NewCopyScopeDefaults()
    local t = {}
    for i = 1, #UF_COPY_CATEGORIES do
        local cat = UF_COPY_CATEGORIES[i]
        t[cat.key] = cat.default ~= false
    end
    return t
end
local UNIT_COPY_TARGETS = DropUnsupportedUnits(VTP("player=Player|target=Target|targettarget=Target of Target|focustarget=Focus Target|focus=Focus|" ..
    "pet=Pet|pettarget=Pet Target|boss=Boss Frames|arena=Arena Frames"))
local function DefaultCopyTarget(unit)
    for i = 1, #UNIT_COPY_TARGETS do
        local value = UNIT_COPY_TARGETS[i].value
        if value ~= unit then return value end
    end
    return "target"
end
local function CopyFields(dst, src, fields)
    for i = 1, #fields do
        local key = fields[i]
        local value = src[key]
        --- Table-valued scope keys (highlight priority order, gradient key sets) must be
        --- cloned: a shallow assign would alias both unit configs onto one table, so a
        --- later edit on either unit would silently change the other.
        if type(value) == "table" then value = DeepCopy(value) end
        dst[key] = value
    end
end
local PB_SHOW_KEY_MAP = {
    player = "showPlayerPowerBar",
    target = "showTargetPowerBar",
    focus = "showFocusPowerBar",
    boss = "showBossPowerBar",
    arena = "showArenaPowerBar",
}
-- Frames whose power bar is off until a profile turns it on; every other unit shows it.
local PB_HIDDEN_BY_DEFAULT = { targettarget = true, focustarget = true, pettarget = true }
local function ConfBool(value) if value ~= nil then return true, value ~= false end end
local function ConfTrue(value) if value ~= nil then return true, value == true end end
local function ConfNumber(value) if type(value) == "number" then return true, value end end
local function BarsDB(db)
    return (db or M.EnsureDB()).bars
end
local function SharedBorderThickness()
    local b = BarsDB()
    return tonumber(b and (b.powerBarBorderThickness or b.powerBarBorderSize)) or 1
end
local POWER_COPY_OVERRIDES = {
    { key = "showPowerBar", fn = "MSUF_ReadUnitPowerBarEnabled", read = ConfBool, fallback = function(unitKey)
        local b, bk = BarsDB(), PB_SHOW_KEY_MAP[unitKey]
        if b and bk and b[bk] ~= nil then return b[bk] ~= false end
        return PB_HIDDEN_BY_DEFAULT[unitKey] ~= true
    end },
    { key = "powerBarHeight", fn = "MSUF_ReadUnitPowerBarHeight", read = ConfNumber, fallback = function()
        local b = BarsDB()
        return tonumber(b and b.powerBarHeight) or 3
    end },
    { key = "embedPowerBarIntoHealth", fn = "MSUF_ReadUnitPowerBarEmbed", read = ConfTrue, fallback = function()
        local b = BarsDB()
        return b and b.embedPowerBarIntoHealth == true
    end },
    { key = "powerBarBorderEnabled", fn = "MSUF_ReadUnitPowerBarBorderEnabled", read = ConfTrue, fallback = function()
        local b = BarsDB()
        return b and b.powerBarBorderEnabled == true
    end },
    { key = "powerBarBorderThickness", fn = "MSUF_ReadUnitPowerBarBorderThickness", read = ConfNumber,
        fallback = SharedBorderThickness },
    { key = "powerSmoothFill", read = ConfTrue, fallback = function(unitKey)
        if unitKey ~= "player" then return false end
        local b = BarsDB()
        return b and b.smoothPowerBar == true or false
    end },
    { key = "powerChunkedFill", read = ConfTrue, fallback = function(unitKey)
        if unitKey ~= "player" then return false end
        local b = BarsDB()
        return b and b.chunkedPowerBar == true or false
    end },
}
local function ReadPowerCopyValue(conf, unitKey, spec)
    local fn = spec.fn and MSUF.Optional(spec.fn)
    if type(fn) == "function" then return fn(unitKey) end
    local ok, value = spec.read(conf and conf[spec.key])
    if ok then return value end
    return spec.fallback(unitKey)
end
local function CopyPowerBarFields(db, dst, src, srcKey, dstKey)
    CopyFields(dst, src, COPY_POWER_BAR_FIELDS)
    for i = 1, #POWER_COPY_OVERRIDES do
        local spec = POWER_COPY_OVERRIDES[i]
        dst[spec.key] = ReadPowerCopyValue(src, srcKey, spec)
    end
    -- A detached Player bar saves "border off" as outline 0; its own thickness is what the next border uses.
    if srcKey == "player" and src.powerBarDetached == true and not dst.powerBarBorderEnabled
        and dst.powerBarBorderThickness <= 0 then
        local own = tonumber(src.powerBarBorderThickness) or 0
        dst.powerBarBorderThickness = own > 0 and own or SharedBorderThickness()
    end
    local mode = MSUF.UF.Shared.DetachedPowerWidthMode(srcKey, src, db.bars)
    local widthOwner = dst
    if dstKey == "player" then
        db.bars = db.bars or {}
        widthOwner = db.bars
        local thickness = tonumber(dst.powerBarBorderThickness) or 1
        db.bars.detachedPowerBarOutline = dst.powerBarBorderEnabled == true and thickness or 0
    end
    widthOwner.detachedPowerBarWidthMode = mode ~= "manual" and mode or nil
end
-- Plain castbar keys by CASTBAR_FIELDS name.
local CASTBAR_COPY_FIELDS = WL "time icon text targetName timeFormat w h match"
-- The fields and suffixes no default fills: without a value they are automatic, global or manual (match), so nil travels too.
local CASTBAR_OPTIONAL = KSW [[
    match IconSize IconShape IconFrameLevelOffset SpellNameFontSize TimeFontSize GlowMode SpellNameColorR SpellNameColorG
    SpellNameColorB TimeColorR TimeColorG TimeColorB TargetNameColorR TargetNameColorG TargetNameColorB]]
-- A missing text override means inherit, so copy its absence as well as an explicit false.
for _, part in ipairs({ "SpellName", "Time", "TargetName" }) do
    local suffixes = part == "TargetName" and CASTBAR_TARGET_NAME_COPY_SUFFIXES or CASTBAR_COPY_SUFFIXES
    for _, field in ipairs({ "Own", "Font", "Outline", "Rendering", "Shadow", "ShadowOpacity", "ShadowDistance" }) do
        local suffix = part .. field
        suffixes[#suffixes + 1], CASTBAR_OPTIONAL[suffix] = suffix, true
    end
end
local function CopyCastbarValue(g, sourceKey, destinationKey, optional)
    if not sourceKey or not destinationKey then return end
    local value = g[sourceKey]
    --- General defaults normally hydrate every other castbar key. Still, an older or
    --- partially migrated profile can omit one; absence must not erase a valid
    --- destination value during a copy.
    if value ~= nil or optional then g[destinationKey] = value end
end
-- Boss and Arena offsets count from the frame's bottom edge up to the castbar's top edge, the others from the frame's
-- top edge up to the castbar's bottom edge.
local CASTBAR_BELOW_FRAME = { boss = 1, arena = 1 }
local function CopyCastbar(g, src, dst, frame, destinationFrameWidth)
    src, dst = CanonUnitKey(src), CanonUnitKey(dst)
    local s, d = CASTBAR_FIELDS[src], CASTBAR_FIELDS[dst]
    if not s or not d then return end
    local backend = MSUF.Require("MSUF_NormalizeCastbarBackendForUnit", SELF)(dst, g[s.backend]) or g[s.backend]
    if backend == nil then backend = (g[s.enable] == false) and ((dst == "player") and "BLIZZARD" or "HIDE") or "MSUF" end
    if backend == "BLIZZARD" and dst ~= "player" then backend = "HIDE" end
    local remembered = g[s.providerMemory]
    if remembered == "BLIZZARD" and dst ~= "player" then remembered = "MSUF" end
    g[d.enable] = (backend == "MSUF")
    g[d.backend] = backend
    if remembered ~= nil then g[d.providerMemory] = remembered end
    for i = 1, #CASTBAR_COPY_FIELDS do
        local field = CASTBAR_COPY_FIELDS[i]
        CopyCastbarValue(g, s[field], d[field], CASTBAR_OPTIONAL[field])
    end
    local srcPrefix = s.stylePrefix
    local dstPrefix = d.stylePrefix
    if not srcPrefix or not dstPrefix then return true end
    for i = 1, #CASTBAR_COPY_SUFFIXES do
        local suffix = CASTBAR_COPY_SUFFIXES[i]
        CopyCastbarValue(g, srcPrefix .. suffix, dstPrefix .. suffix, CASTBAR_OPTIONAL[suffix])
    end
    --- Only meaningful while both castbars hang off their own unit frame. A detached
    --- source stores an absolute screen position, and a detached destination would
    --- reinterpret the copied gap as one, so leave the destination where it is.
    --- Under the Utility viewer Player's offsets are a gap from that viewer, not from its frame.
    local utility = MSUF.Client.Family == "Mainline" and g.castbarPlayerAnchorToUtility == true and (src == "player" or dst == "player")
    if not utility and g[s.detached] ~= true and g[d.detached] ~= true then
        CopyCastbarValue(g, s.offsetX, d.offsetX)
        CopyCastbarValue(g, s.offsetY, d.offsetY)
        if not g[s.match] and not g[d.match] then
            local sourceWidth = tonumber(g[s.w])
            local sourceFrameWidth = tonumber(frame.width)
            destinationFrameWidth = tonumber(destinationFrameWidth)
            local destinationWidth = tonumber(g[d.w])
            local x = tonumber(g[s.offsetX])
            if (src == "player" or dst == "player") and sourceWidth and destinationWidth and x
                and sourceFrameWidth and destinationFrameWidth then
                local left = x
                if src == "player" then left = left + (sourceFrameWidth - sourceWidth) / 2 end
                if dst == "player" then left = left - (destinationFrameWidth - destinationWidth) / 2 end
                g[d.offsetX] = left
            end
        end
        local edges = (CASTBAR_BELOW_FRAME[dst] or 0) - (CASTBAR_BELOW_FRAME[src] or 0)
        local y, height, barHeight = tonumber(g[s.offsetY]), tonumber(frame.height), tonumber(g[s.h])
        -- Both edges lie the two heights apart, plus the border and gap the defaults count for old boss offsets.
        if edges ~= 0 and y and height and barHeight then g[d.offsetY] = y + edges * (height + barHeight + 4) end
    end
    if s.targetName and d.targetName then
        for i = 1, #CASTBAR_TARGET_NAME_COPY_SUFFIXES do
            local suffix = CASTBAR_TARGET_NAME_COPY_SUFFIXES[i]
            CopyCastbarValue(g, srcPrefix .. suffix, dstPrefix .. suffix, CASTBAR_OPTIONAL[suffix])
        end
    end
    return true
end
local function AuraRuntimeSource(unit)
    unit = CanonUnitKey(unit)
    if unit == "boss" then return "boss1" end
    if unit == "arena" then return "arena1" end
    return unit
end
local function ForEachAuraRuntimeTarget(unit, callback)
    unit = CanonUnitKey(unit)
    if unit == "boss" then
        for i = 1, #AURA_BOSS_RUNTIME_UNITS do callback(AURA_BOSS_RUNTIME_UNITS[i]) end
        return
    end
    if unit == "arena" then
        for i = 1, #AURA_ARENA_RUNTIME_UNITS do callback(AURA_ARENA_RUNTIME_UNITS[i]) end
        return
    end
    callback(unit)
end
local function ApplyAuras3Unit(unit)
    local apply = M.ApplyService or MSUF.Require("MSUF_Menu2_ApplyService", SELF)
    return apply.RequestAuras(unit, "MSUF2_COPY_UNIT_AURAS")
end
local AURA_COPY_DEFAULTS = { enabled = true, showPlayer = false, showPet = true, showTarget = true, showFocus = true,
    showBoss = true, showArena = true }
-- live false: the aura model reads the private profile it was pointed at (editorReadProfile) or db itself.
local function EnsureAuras3CopyDB(db, live)
    local a3 = MSUF and MSUF.MSUF_Auras3
    local model = a3 and a3.MenuModel
    local auras
    if model and type(model.EnsureDB) == "function" then
        auras = model.EnsureDB()
    elseif live and a3 and type(a3.EnsureDB) == "function" then
        auras = a3.EnsureDB()
    else
        if type(db) ~= "table" then return nil end
        if type(db.auras3) ~= "table" then db.auras3 = {} end
        auras = db.auras3
    end
    if type(auras) ~= "table" then return nil end
    for key, default in pairs(AURA_COPY_DEFAULTS) do
        if auras[key] == nil then auras[key] = default end
    end
    if type(auras.perUnit) ~= "table" then auras.perUnit = {} end
    return auras
end
local function CopyAuras3UnitSettings(db, src, dst, live)
    src, dst = CanonUnitKey(src), CanonUnitKey(dst)
    if not AURA_COPY_UNITS[src] or not AURA_COPY_UNITS[dst] then return false end
    local auras = EnsureAuras3CopyDB(db, live)
    if type(auras) ~= "table" then return false end

    local a3 = MSUF and MSUF.MSUF_Auras3
    local model = a3 and a3.MenuModel
    local destinationStyle = model and type(model.CaptureUnitStyle) == "function"
        and model.CaptureUnitStyle(dst) or nil
    -- Materialize the source's frame-owned lists before copying. This also
    -- completes the one-time legacy Shared whitelist migration when needed.
    if model and type(model.CustomContainers) == "function" then model.CustomContainers(src, true) end

    local srcFlag, dstFlag = AURA_COPY_FLAGS[src], AURA_COPY_FLAGS[dst]
    if srcFlag and dstFlag then
        local enabled = auras[srcFlag] == true
        if enabled then auras.enabled = true end
        auras[dstFlag] = enabled and true or false
    end

    local sourceConfig = auras.perUnit[AuraRuntimeSource(src)]
    ForEachAuraRuntimeTarget(dst, function(runtimeUnit)
        auras.perUnit[runtimeUnit] = type(sourceConfig) == "table" and DeepCopy(sourceConfig) or nil
    end)

    local function CopyScopedAuraRecord(rootKey, preserveIncompatibleSpecial)
        local root = auras[rootKey]
        if type(root) ~= "table" then return end
        root.perUnit = type(root.perUnit) == "table" and root.perUnit or {}
        local destinationSpecial
        if preserveIncompatibleSpecial and model and type(model.CustomContainer) == "function"
            and ((src == "player") ~= (dst == "player"))
        then
            destinationSpecial = DeepCopy(model.CustomContainer(dst, 4, true))
        end
        local source = root.perUnit[src]
        root.perUnit[dst] = type(source) == "table" and DeepCopy(source) or nil
        if destinationSpecial then
            root.perUnit[dst] = type(root.perUnit[dst]) == "table" and root.perUnit[dst] or { items = {} }
            root.perUnit[dst].items = type(root.perUnit[dst].items) == "table" and root.perUnit[dst].items or {}
            root.perUnit[dst].items[4] = destinationSpecial
        end
    end
    -- Custom containers are intentionally outside auras.perUnit. Copy both
    -- the native containers and the legacy per-frame migration record so no
    -- whitelist or Full-Frame configuration is silently left behind.
    CopyScopedAuraRecord("customContainers", true)
    CopyScopedAuraRecord("customDisplays")
    if model and type(model.CustomContainer) == "function" then model.CustomContainer(dst, 4, true) end
    if destinationStyle and type(model.ApplyUnitStyleSnapshot) == "function" then
        model.ApplyUnitStyleSnapshot(dst, destinationStyle)
    end
    return true
end
-- Migrate before taking the destination snapshot. A partial item would suppress the legacy reader forever.
function UnitPage.MaterializeCopyContainers(db, dst, live)
    local auras = db.auras3
    local legacy = auras and auras.customDisplays
    if type(legacy) ~= "table" then return false end
    local records = auras.customContainers and auras.customContainers.perUnit
    if records and type(records[dst]) == "table" and records[dst]._msufA3CustomContainersMigrated_v1 then return false end
    local record = legacy.perUnit and legacy.perUnit[dst]
    local items = record and record.override == true and record.items or legacy.shared and legacy.shared.items
    if type(items) ~= "table" or #items == 0 then return false end
    local model = MSUF.MSUF_Auras3 and MSUF.MSUF_Auras3.MenuModel
    if not model or not model.CustomContainers then return false end
    local prior = model.editorReadProfile
    if not live then
        local guard = M.UnitEditorRows.Guard
        if not guard.on then guard.Watch() end
        model.editorReadProfile = db
    end
    model.CustomContainers(dst, true)
    model.editorReadProfile = prior
    return true
end

-- Both aura readers materialize whole containers. Keep only the selected half, including on a sparse profile.
local function MergeContainerStyle(model, options, style)
    options = options or {}
    options.items = options.items or {}
    for index = 1, model.CustomContainerMax() do
        local item = options.items[index]
        local look = style and style.items and style.items[index]
        if item or look then
            item = item or {}
            options.items[index] = item
            item.frame = look and look.frame
            item._msufA3LocalStyleFromShared_v1 = look and look._msufA3LocalStyleFromShared_v1
            item.placed = item.placed or {}
            for key in pairs(model.CustomContainerStylePlacedKeys) do
                item.placed[key] = look and look.placed and look.placed[key]
            end
        end
    end
    return options
end
local function CopyAurasInto(db, scopes, src, dst, live)
    if not AURA_COPY_UNITS[src] or not AURA_COPY_UNITS[dst] then return false, false end
    local model = MSUF.MSUF_Auras3 and MSUF.MSUF_Auras3.MenuModel
    if not model then
        local copied = scopes.auras and CopyAuras3UnitSettings(db, src, dst, live) or false
        if copied and live then ApplyAuras3Unit(dst) end
        return copied, false
    end
    local prior, guard = model.editorReadProfile, M.UnitEditorRows.Guard
    if not live then
        model.editorReadProfile = db
        if not guard.on then guard.Watch() end
    end
    UnitPage.MaterializeCopyContainers(db, dst, live)
    local containers = db.auras3 and db.auras3.customContainers
    local raw = containers and containers.perUnit
    local source, saved = raw and raw[src], raw and raw[dst]
    if source then raw[src] = DeepCopy(source) end
    if saved and not (scopes.auras and scopes.aurastyle) then raw[dst] = DeepCopy(saved) end
    local auras = model.EnsureDB()
    local records, flags = auras.customContainers.perUnit, {}
    -- Style application recomputes all three switches. Layout belongs to options, even on units
    -- with no saved layout yet. The style switch belongs to appearance alone.
    local layout = scopes.auras and auras.perUnit[AuraRuntimeSource(src)]
    ForEachAuraRuntimeTarget(dst, function(unit)
        local old = auras.perUnit[unit] or {}
        local owner = scopes.auras and (layout or {}) or old
        flags[unit] = { layout = owner.overrideLayout, shared = owner.overrideSharedLayout, style = old.overrideStyle }
    end)
    local options = scopes.auras and CopyAuras3UnitSettings(db, src, dst, live) or false
    local style = scopes.aurastyle and type(model.CopyUnitStyle) == "function" and model.CopyUnitStyle(src, dst) or false
    if style and not options then records[dst] = MergeContainerStyle(model, saved, records[dst]) end
    if options and not style then records[dst] = MergeContainerStyle(model, records[dst], saved) end
    for unit, savedFlags in pairs(flags) do
        local target = auras.perUnit[unit]
        if target then
            target.overrideLayout, target.overrideSharedLayout = savedFlags.layout, savedFlags.shared
            if not style then target.overrideStyle = savedFlags.style end
        end
    end
    if not live then model.editorReadProfile = prior end
    if live and (options or style) then ApplyAuras3Unit(dst) end
    return options, style, records, source
end
local AURA_COPY_SCOPE_KEYS = { auras = true, aurastyle = true }
local function SelectedCopyScopeState(scopes)
    local anySelected, nonAuraSelected, nonCastbarSelected = false, false, false
    for i = 1, #UF_COPY_CATEGORIES do
        local key = UF_COPY_CATEGORIES[i].key
        if scopes[key] == true then
            anySelected = true
            if not AURA_COPY_SCOPE_KEYS[key] then
                nonAuraSelected = true
                if key ~= "castbar" then nonCastbarSelected = true end
            end
        end
    end
    return anySelected, nonAuraSelected, nonCastbarSelected
end
local SupportsPVPFactionBadge = MSUF.UF.Config.Status.SupportsPVPFactionBadge
-- Copies the chosen categories of src (srcKey) to dstKey inside db. live: db is the active profile, so the copy also
-- asks the runtime to apply it; a private profile changes nothing outside its own tables. settle: runs after the writes,
-- before anything is applied. Returns applied, result.
local function CopyOne(db, src, srcKey, toKey, scopes, live, settle)
    local g = db.general
    local anySelected, nonAuraSelected, nonCastbarSelected = SelectedCopyScopeState(scopes)
    local dst, dstKey = EnsureUnitDB(toKey, db)
    local result = {
        source = srcKey,
        destination = dstKey or toKey,
        anySelected = anySelected,
        nonAuraSelected = nonAuraSelected,
        auraOptionsRequested = scopes.auras == true,
        auraStyleRequested = scopes.aurastyle == true,
        castbarRequested = scopes.castbar == true,
    }
    if not anySelected then
        result.reason = "no_categories"
        return false, result
    end
    if not dst or not dstKey then
        result.reason = "invalid_destination"
        return false, result
    end
    if dstKey == srcKey then
        result.reason = "same_destination"
        return false, result
    end
    result.castbarSupported = CASTBAR_FIELDS[srcKey] ~= nil and CASTBAR_FIELDS[dstKey] ~= nil
    result.castbarSkipped = result.castbarRequested and not result.castbarSupported
    if scopes.basics then CopyFields(dst, src, COPY_FRAME_BASIC_FIELDS) end
    --- The override gate flags travel with their values on purpose. Clearing them
    --- here would leave the destination showing the copied values on the frame while
    --- the Global pages still report the shared ones for that scope.
    if scopes.text then CopyFields(dst, src, COPY_TEXT_FIELDS) end
    if scopes.portrait then CopyFields(dst, src, COPY_PORTRAIT_FIELDS) end
    if scopes.power then CopyPowerBarFields(db, dst, src, srcKey, dstKey) end
    local copiedAuraOptions, copiedAuraStyle = false, false
    local records, source
    if scopes.auras or scopes.aurastyle then
        copiedAuraOptions, copiedAuraStyle, records, source = CopyAurasInto(db, scopes, srcKey, dstKey, live)
    end
    local copiedAuras = copiedAuraOptions or copiedAuraStyle
    result.auraOptionsApplied = copiedAuraOptions == true
    result.auraStyleApplied = copiedAuraStyle == true
    result.auraSupported = AURA_COPY_UNITS[srcKey] == true and AURA_COPY_UNITS[dstKey] == true
    result.auraSkipped = (result.auraOptionsRequested and not result.auraOptionsApplied)
        or (result.auraStyleRequested and not result.auraStyleApplied)
    local copiedAny = nonCastbarSelected
        or (result.castbarRequested and result.castbarSupported)
        or copiedAuras
    if not copiedAny then
        if records then records[srcKey] = source end
        if result.castbarSkipped then
            result.reason = "unsupported_castbar_scope"
        else
            result.reason = result.auraSupported and "aura_copy_unavailable" or "unsupported_aura_scope"
        end
        return false, result
    end
    if scopes.status then
        CopyFields(dst, src, COPY_STATUSICON_FIELDS)
        for _, icon in ipairs(SCOPED_ICONS) do
            if icon.allowed(srcKey) and icon.allowed(dstKey) then CopyFields(dst, src, icon.fields) end
        end
        if SupportsPVPFactionBadge(srcKey) and SupportsPVPFactionBadge(dstKey) then
            dst.pvpIndicatorShowOpenWorldFaction = src.pvpIndicatorShowOpenWorldFaction
        end
    end
    if result.castbarRequested and result.castbarSupported then
        dst.showInterrupt = src.showInterrupt
        dst.showInterruptSource = src.showInterruptSource
        if live then MSUF.Castbars.Config.Invalidate() end
        local copiedFrameWidth = scopes.layout and tonumber(src.width) or tonumber(dst.width)
        if CopyCastbar(g, srcKey, dstKey, src, copiedFrameWidth) then result.castbarApplied = true end
    end
    if scopes.load then CopyFields(dst, src, COPY_LOAD_CONDITION_FIELDS) end
    if scopes.transparency then CopyFields(dst, src, COPY_TRANSPARENCY_FIELDS) end
    if scopes.texlayer then CopyFields(dst, src, COPY_TEXLAYER_FIELDS) end
    if scopes.layout then CopyFields(dst, src, COPY_LAYOUT_FIELDS) end
    if settle then settle() end
    -- Enabling a Dispel sensor can seed Player's defensive container again. Restore the source after that last read.
    if records then records[srcKey] = source end
    if live and result.castbarApplied then
        MSUF.Castbars.Config.Invalidate()
        MSUF.Require("MSUF_UpdateCastbarWidthSourceSync", SELF)(g, dstKey)
    end
    if live then
        local sizes = settle and scopes.layout
        M.RequestUnitDomains(dstKey, "MSUF2_COPY_UNIT", {
            preview = true,
            text = scopes.text or scopes.status or sizes,
            power = scopes.power or sizes,
            alpha = scopes.transparency,
            castbar = result.castbarApplied == true or sizes and result.castbarSupported,
            -- Basics carries the Dispel border, overlay and symbol, which the aura runtime draws (and may turn the sensor on).
            auras = copiedAuras or scopes.basics == true or sizes and result.auraSupported,
            --- Text carries this unit's font override scope, which needs the font runtime
            --- rebuilt for the destination rather than a plain layout pass.
            fonts = scopes.text,
        })
        if scopes.status or sizes then MSUF.Require("MSUF_RefreshStatusIndicators", SELF)(dstKey, "MSUF2_COPY_UNIT_STATUS") end
    end
    result.applied = true
    return true, result
end
local function CopyBetween(db, unit, target, scopes, live, settle)
    db.general = db.general or {}
    local src, srcKey = EnsureUnitDB(unit, db)
    if not src or not srcKey then
        return false, { reason = "invalid_source", source = unit, destination = target }
    end
    target = CanonUnitKey(type(target) == "string" and target:lower() or DefaultCopyTarget(srcKey))
    if not target then return false, { reason = "invalid_destination", source = srcKey } end
    return CopyOne(db, src, srcKey, target, type(scopes) == "table" and scopes or NewCopyScopeDefaults(), live, settle)
end
--- Copies the chosen categories (scopes; nil: the default ones) from unit to target in the active profile and asks the
--- runtime to apply them. onComplete(applied, result) runs with the result; settle() after the writes, before the apply.
function UnitPage.CopyUnitSettings(unit, target, scopes, onComplete, settle)
    local applied, result = CopyBetween(M.EnsureDB(), unit, target, scopes, true, settle)
    if type(onComplete) == "function" then onComplete(applied == true, result) end
    return applied == true, result
end
--- The same copy inside db, a private profile table: nothing else changes and nothing is applied.
function UnitPage.CopyUnitInto(db, unit, target, scopes, settle)
    return CopyBetween(db, unit, target, scopes, false, settle)
end

M.Assign(UnitPage, {
    UF_COPY_CATEGORIES = UF_COPY_CATEGORIES,
    AURA_COPY_UNITS = AURA_COPY_UNITS,
    DefaultCopyTarget = DefaultCopyTarget,
    NewCopyScopeDefaults = NewCopyScopeDefaults,
})
