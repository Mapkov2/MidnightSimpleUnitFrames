local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local FILE = "Shell/Menu2/Model/MSUF_Menu2_Model_Group.lua"
-- Functions this page calls by their global names: required once at load (a missing
-- one is a wiring bug) and kept in upvalues, so no setting change or drag step resolves them.
M.RequireGlobals(FILE, {
    "MSUF_ShowGroupFrameReloadRequiredPopup",
    "MSUF_GF_EM2_SetActivePreviewKind",
})
local ShowGroupFrameReloadRequiredPopup = MSUF.Require("MSUF_ShowGroupFrameReloadRequiredPopup", FILE)
local ApplyService = MSUF.Require("MSUF_Menu2_ApplyService", FILE)
local GF_AURA_FILTER = MSUF.Require("MSUF_GF_AuraFilter", FILE)

-- Menu2 Group model foundation. UI-free except the reload-required popup the core owns, which an enable or frame provider
-- write opens; the widget helpers and the Copy To popup are Tools/MSUF_Menu2_Tools_Group.lua.
-- Owns party/raid/mythicraid option binding and preview sync. Apply work is routed through
-- the shared Menu2 ApplyService.
local VT = M.ValueTextList
local WL = M.WordList
local Specs = M.GroupSpecs or {}
-- Keep every option domain bound by name. A positional multi-return here made
-- one omitted key shift every following Group dropdown onto the next domain.
-- Explicit reads make additions/removals local and impossible to cascade. The
-- domains this page uses itself are read here; the others are republished on
-- GroupPage by name (SPEC_DOMAINS, at the end of the file).
local SCOPE_VALUES = Specs.SCOPE_VALUES or {}
local GF_STATUS_ICON_SPECS = Specs.GF_STATUS_ICON_SPECS or {}
local GROUP_FRAME_PROVIDER_VALUES = Specs.GROUP_FRAME_PROVIDER_VALUES or {
    { value = "MSUF", text = "MSUF frames" },
    { value = "AUTO", text = "Blizzard frames (WoW settings)" },
    { value = "SHOW", text = "Force Blizzard frames" },
    { value = "NONE", text = "Hide all group frames" },
}
local GROUP_RAID_MANAGER_VALUES = Specs.GROUP_RAID_MANAGER_VALUES or {
    { value = "AUTO", text = "Automatic" },
    { value = "SHOW", text = "Always visible" },
    { value = "MOUSEOVER", text = "Show on mouseover" },
    { value = "HIDDEN", text = "Always hidden" },
}
local SCOPE_LABELS = { party = "Party", raid = "Raid", mythicraid = "Mythic Raid" }
local PortableControlToken = M.PortableControlToken
-- The Party portrait is fixed to the Party row (never CurrentScope), so its key is exact. Scope-resolved
-- group controls declare none: the catalog rejects a release link whose key names another scope.
-- History stays whole-profile (historyScope = false), as before the key existed.
local function DeclarePartySetting(meta, field)
    meta.settingKey, meta.historyScope = "gf_party." .. field, false
    return meta
end
local function GroupControlMeta(ctx, semanticPath, classification)
    local pageKey = PortableControlToken(ctx and ctx.key or M.activeKey, "gf_unknown")
    local pageDomain = pageKey:gsub("^gf_", "")
    local path = PortableControlToken(semanticPath, "control")
    local identity = "group." .. pageDomain .. "." .. path
    local meta = {
        controlId = "menu2." .. pageKey .. ".group." .. path,
        pageKey = pageKey,
        identityKey = identity,
        controlPath = identity:gsub("%.", "/"),
        classification = classification or "setting",
    }
    local field = tostring(semanticPath or ""):match("^field%.(.+)$")
    if field and field:match("^growth%.option%.") then field = "growth" end
    if field and meta.classification == "setting" then meta.setting = M.ControlSchema.GroupKeys(field) end
    local schema = M.ControlSchema
    if semanticPath == "basics.frame_provider" then
        local keys = schema.GroupKeys("enabled").keys
        for _, key in ipairs(schema.GroupKeys("blizzardFallbackMode").keys) do keys[#keys + 1] = key end
        meta.setting = schema.Family(keys)
    elseif semanticPath == "basics.raid_manager" then
        -- One write for all three groups: an undo step of the open group alone would leave the others behind.
        meta.setting, meta.historyScope = schema.GroupKeys("raidManagerMode"), false
    elseif semanticPath == "text.power.show" then
        local keys = schema.GroupKeys("showPowerText").keys
        for _, key in ipairs(schema.GroupKeys("showPower").keys) do keys[#keys + 1] = key end
        meta.setting = schema.Family(keys)
    elseif tostring(semanticPath):match("^sorting%.class_priority%.row%.") then meta.setting = schema.GroupKeys("classOrder")
    elseif tostring(semanticPath):match("^sorting%.role_priority%.row%.") then meta.setting = schema.GroupKeys("roleOrder") end
    -- The control identity describes the visible role. Its command resolves the
    -- currently selected Group scope at runtime, so it is not a static
    -- Search Registry action.
    return meta
end
local function ResolveGroupControlMeta(ctx, semanticPath, fallbackPath)
    if type(semanticPath) == "table" then return semanticPath end
    return GroupControlMeta(ctx, semanticPath or fallbackPath)
end
--- Every status icon, not a hand-picked five. The old list named only pvpIcon and the
--- four status texts, so the enable toggle, size, anchor, offset and layer of the role,
--- leader, assist, raid-marker, ready-check, summon, resurrect and phase icons never
--- copied -- only their icon style did, via the seed below. Deriving the value list
--- from the specs keeps a newly added status icon copyable without another edit here.
local GF_STATUS_ICON_COPY_VALUES = {}
for i = 1, #GF_STATUS_ICON_SPECS do
    GF_STATUS_ICON_COPY_VALUES[i] = GF_STATUS_ICON_SPECS[i].value
end
local GF_INDICATOR_COPY_FIELDS = M.CopyFieldsFromSpecs(GF_STATUS_ICON_SPECS, table.concat(GF_STATUS_ICON_COPY_VALUES, " "),
    [[showGroupNumber groupNumberStyle groupNumberSize groupNumberAnchor groupNumberX groupNumberY groupNumberLayer
            groupBorderEnabled groupBorderSize groupBorderPadding
            iconStyle useMidnightIcons roleIconShowTank roleIconShowHealer roleIconShowDPS roleIconStyle
            leaderIconStyle assistIconStyle raidMarkerStyle readyCheckIconStyle summonIconStyle resurrectIconStyle
            pvpIconStyle phaseIconStyle roleIconCustomIcon leaderIconCustomIcon assistIconCustomIcon
            raidMarkerCustomIcon readyCheckIconCustomIcon summonIconCustomIcon resurrectIconCustomIcon
            pvpIconCustomIcon phaseIconCustomIcon levelTextDifficultyColor threatTextColorCurve threatTextBackground]],
    "enabled iconStyle customIcon size anchor x y layer")
local function GF()
    return MSUF and MSUF.GF
end
local function RequestGFPagePreview()
    if type(M.RequestGFPagePreviewForKey) == "function" then
        return M.RequestGFPagePreviewForKey(M.activeKey)
    end
    if type(M.SyncGFPagePreviewForKey) == "function" then
        return M.SyncGFPagePreviewForKey(M.activeKey)
    end
end
local function RefreshGFPreview(kind, opts)
    -- Preview and live group frames have separate render paths. Refresh both when controls
    -- change so the page does not hide a stale runtime configuration.
    local gf = GF()
    if opts and opts.auraOnly == true and gf and type(gf.RefreshPreviewAuras) == "function" then
        gf.RefreshPreviewAuras(kind)
    elseif opts and opts.spellOnly == true and gf and type(gf.RefreshPreviewSpellIndicators) == "function" then
        gf.RefreshPreviewSpellIndicators(kind)
    elseif gf and type(gf.RefreshPreviewLayout) == "function" then
        gf.RefreshPreviewLayout(kind)
    end
    if type(M.RefreshGFNativePreviews) == "function" then
        M.RefreshGFNativePreviews("GF_PAGE_REFRESH")
    end
    -- Targeted Aura/Spell drag refreshes already update the active Edit Mode
    -- dummies directly. Do not queue the page-preview ownership settle too;
    -- that would perform a delayed full ShowPreview for every slider stream.
    if not (opts and (opts.auraOnly == true or opts.spellOnly == true))
        and (type(M.RequestGFPagePreviewForKey) == "function" or type(M.SyncGFPagePreviewForKey) == "function")
    then
        RequestGFPagePreview()
    end
end
-- The profile root Conf(kind) reads and writes.
local function ConfKey(kind)
    local gf = GF()
    if gf and gf.GetConfigDBKey then return gf.GetConfigDBKey(kind) end
    return kind == "raid" and "gf_raid" or (kind == "mythicraid" and "gf_mythicraid" or "gf_party")
end
local function Conf(kind)
    local gf = GF()
    if gf and type(gf.GetConf) == "function" then return gf.GetConf(kind) end
    local db = M.EnsureDB()
    local key = ConfKey(kind)
    db[key] = db[key] or {}
    return db[key]
end
local function Val(kind, key, default)
    local gf = GF()
    if gf and type(gf.Val) == "function" then
        local value = gf.Val(kind, key)
        if value ~= nil then return value end
    end
    local conf = Conf(kind)
    if conf[key] ~= nil then return conf[key] end
    return default
end
local function QueueGF(kind, mode)
    return ApplyService.RequestGroup(kind, mode or "visual", "GF_PAGE")
end
local function QueueGFDirtyMask(kind, dirtyMask)
    if not dirtyMask then return QueueGF(kind, "visual") end
    return ApplyService.RequestGroupDirtyMask(kind, dirtyMask, "GF_PAGE_DIRTY")
end
-- Factory profiles can have all three roles off. A deliberate enable must show a role.
-- Switching off takes those roles back only together: one the player has edited makes all three a choice to keep.
local ROLE_ICON_KEYS = { "roleIconShowTank", "roleIconShowHealer", "roleIconShowDPS" }
local function SetRoleIcon(conf, value)
    local Schema, all = M.ControlSchema, true
    for _, key in ipairs(ROLE_ICON_KEYS) do
        local _, temporary = Schema.OriginalValue(conf, key)
        if value then all = all and conf[key] == false else all = all and temporary end
    end
    if all then
        for _, key in ipairs(ROLE_ICON_KEYS) do Schema.Companion(conf, key, value, true) end
    end
    conf.roleIcon = value
end
-- Showing a solo header can convert its old center coordinates to grid bounds.
-- Only release that conversion if the player has not moved the frame since.
local soloPositions = setmetatable({}, { __mode = "k" })
local function SoloPosition(conf, show)
    local dx, dy = conf.positionMigrationDX, conf.positionMigrationDY
    if show then
        if dx and dy and conf.offsetX and conf.offsetY then
            soloPositions[conf] = { x = conf.offsetX, y = conf.offsetY, dx = dx, dy = dy,
                mode = conf.positionMode, count = conf.positionMigrationCount }
        end
        return
    end
    local old = soloPositions[conf]
    soloPositions[conf] = nil
    if old and conf.positionMode == "GRID_BOUNDS_V2" and not dx and not dy
        and conf.offsetX == old.x - old.dx and conf.offsetY == old.y - old.dy then
        conf.offsetX, conf.offsetY, conf.positionMode = old.x, old.y, old.mode
        conf.positionMigrationCount, conf.positionMigrationDX, conf.positionMigrationDY = old.count, old.dx, old.dy
    end
end
local function Set(kind, key, value, mode)
    local function Write()
        local conf = Conf(kind)
        local textureKey = key == "barTexture" or key == "barBackgroundTexture" or key == "barBgTexture"
        local activatesTextureOverride = textureKey and type(value) == "string" and value ~= ""
            and (conf.barTextureOverride ~= true or conf.hlOverride ~= true)
        if conf[key] == value and not activatesTextureOverride then return false end
        if key == "showSolo" then SoloPosition(conf, value) end
        if key == "roleIcon" then
            SetRoleIcon(conf, value)
        elseif key == "powerTenths" or key == "statusConsumptionText" then
            conf[key] = M.ControlSchema.ProjectedValue(conf, key, value == true, value, conf[key] ~= nil)
        else
            conf[key] = value
        end
        if activatesTextureOverride then
            conf.barTextureOverride = true
            conf.hlOverride = true
        end
        QueueGF(kind, mode or "visual")
        if key == "enabled" then ShowGroupFrameReloadRequiredPopup() end
        return true
    end
    -- Write touches only Conf(kind), so the undo step compares that one root (MSUF_History CaptureHistory scope).
    return M.RunWithHistory(M.TranslatedHistoryLabel(M.Format("Group %s", tostring(key))),
        "group:" .. tostring(kind) .. ":" .. tostring(key), Write, ConfKey(kind))
end
local function Bool(kind, key, default)
    local value = Val(kind, key, default and true or false)
    return value and true or false
end
local function Num(kind, key, default)
    return tonumber(Val(kind, key, default)) or default or 0
end
local function CurrentScope()
    local groupScope = M.activeKey == "gf_editor" and M.GroupEditor and M.GroupEditor.CurrentScope()
    local scope = M.editorGroupScope or groupScope or M.gfScope or "party"
    return M.NormalizeGroupScope and M.NormalizeGroupScope(scope) or scope
end
local function ScopeLabel(kind)
    return M.Tr(SCOPE_LABELS[kind] or "Party")
end
local function NormalizeFrameProvider(value)
    if value == "MSUF" then return "MSUF" end
    if value == true or value == "SHOW" or value == "BLIZZARD" then return "SHOW" end
    if value == false or value == "NONE" or value == "HIDE" then return "NONE" end
    return "AUTO"
end
local function FrameProvider(kind)
    if Bool(kind, "enabled", false) then return "MSUF" end
    return NormalizeFrameProvider(Val(kind, "blizzardFallbackMode", "AUTO"))
end
-- A reset or undo swaps whole rows past SetFrameProvider and needs the same reload question.
local function FrameProviders()
    local providers = ""
    for i = 1, #SCOPE_VALUES do providers = providers .. FrameProvider(SCOPE_VALUES[i].value) .. "," end
    return providers
end
local function PromptFrameProviderReload(before)
    if before and before ~= FrameProviders() then ShowGroupFrameReloadRequiredPopup() end
end
local function FrameProviderInfo(value)
    value = NormalizeFrameProvider(value)
    for i = 1, #GROUP_FRAME_PROVIDER_VALUES do
        local info = GROUP_FRAME_PROVIDER_VALUES[i]
        if info and info.value == value then return info end
    end
end
local function FrameProviderTooltip(kind)
    local info = FrameProviderInfo(FrameProvider(kind))
    return info and (info.tooltip or info.description) or ""
end
--- Scope-synchronized settings. A few options do not describe a scope's own frames but a
--- single shared piece of Blizzard chrome, so there is exactly one of them for Party,
--- Raid and Mythic Raid together. They still live in the three gf_* rows -- profiles,
--- import/export and reset all walk those -- but every write hits all three at once, the
--- same shape the shared group colors on the Colors page use.
local GF_SYNC_KINDS = { "party", "raid", "mythicraid" }
local function SyncedVal(key, default)
    for i = 1, #GF_SYNC_KINDS do
        local conf = Conf(GF_SYNC_KINDS[i])
        if conf and conf[key] ~= nil then return conf[key] end
    end
    return default
end
local function SetSyncedValue(key, value, apply)
    local function Write()
        local changed = false
        for i = 1, #GF_SYNC_KINDS do
            local conf = Conf(GF_SYNC_KINDS[i])
            if conf and conf[key] ~= value then
                conf[key] = value
                changed = true
            end
        end
        if changed and type(apply) == "function" then apply() end
        return changed
    end
    return M.RunWithHistory(M.TranslatedHistoryLabel(M.Format("Group %s", tostring(key))), "group:synced:" .. tostring(key), Write)
end
--- "DEFAULT" is the pre-release spelling of AUTO; map it so a profile from an in-between
--- build keeps its choice instead of resetting. Mirrors the engine normalizer.
local NormalizeRaidManagerMode = MSUF.Require("MSUF_NormalizeRaidManagerMode", FILE)
local function RaidManagerMode()
    return NormalizeRaidManagerMode(SyncedVal("raidManagerMode", "AUTO"))
end
--- No QueueGF: nothing about MSUF's own frames changes, only Blizzard's tab.
local function SetRaidManagerMode(value)
    value = NormalizeRaidManagerMode(value)
    return SetSyncedValue("raidManagerMode", value, function()
        local gf = GF()
        if gf and type(gf.ApplyBlizzardRaidManagerMode) == "function" then
            gf.ApplyBlizzardRaidManagerMode()
        end
    end)
end
local function SetFrameProvider(kind, provider)
    kind = kind or CurrentScope()
    provider = NormalizeFrameProvider(provider)
    local function Write()
        local conf = Conf(kind)
        local nextEnabled = provider == "MSUF"
        local enabledChanged = conf.enabled ~= nextEnabled
        local fallbackChanged = not nextEnabled and NormalizeFrameProvider(conf.blizzardFallbackMode) ~= provider
        if not enabledChanged and not fallbackChanged then return false end
        conf.enabled = nextEnabled
        if not nextEnabled then conf.blizzardFallbackMode = provider end
        QueueGF(kind, "rebuild")
        if enabledChanged or fallbackChanged then ShowGroupFrameReloadRequiredPopup() end
        return true
    end
    return M.RunWithHistory("Group frame provider", "group:" .. tostring(kind) .. ":frameProvider", Write)
end
--- Placement never travels through Copy To: two group headers sharing a placement
--- land on top of each other and the covered one can no longer be dragged. Frames are
--- positioned in MSUF Edit Mode. The anchor family belongs here for the same reason --
--- it decides WHERE the header sits, not what it looks like.
--- raidManagerMode joins them for a different reason: it is already identical in all
--- three scopes by construction (see SetSyncedValue), so copying it would only ever be
--- a no-op that pretends the value is per scope.
--- enabled and blizzardFallbackMode switch a header on or off and need the reload
--- prompt SetFrameProvider shows, so they are set per scope on the page, never copied.
local GF_COPY_EXCLUDE = M.KeySetFromWords [[
    offsetX offsetY point positionMode positionMigrationCount _hlMigrated
    anchorMode anchorPoint anchorToFrame customAnchorFrame attachGap attachOffset
    raidManagerMode enabled blizzardFallbackMode
]]
-- Local bar overrides include nil (inherit from Frame Defaults).
local GF_BAR_COLOR_KEYS = WL [[
    gfBarMode healthColorMode healthCustomR healthCustomG healthCustomB gfDarkR gfDarkG gfDarkB
    healthGradientLowR healthGradientLowG healthGradientLowB
    healthGradientMidR healthGradientMidG healthGradientMidB
    healthGradientHighR healthGradientHighG healthGradientHighB barBgFillMode barBgColorMode barBgColorOverride
    gfUnifiedR gfUnifiedG gfUnifiedB bgR bgG bgB deadBgEnabled deadBgOffline deadBgR deadBgG deadBgB deadBgA
]]
local SPELL_STYLE_KEYS = WL [[iconZoom iconScale style]]
local GROUP_AURA_STYLE_ROOT_KEYS = { "dynamicScale", "showTooltip", "iconZoom" }
local GROUP_AURA_STYLE_LANE_KEYS = {
    "iconZoom",
    "showCooldown", "showCooldownSwipe", "showTooltip",
    "dispelBorderMode", "showDispelBorder", "showDispelSymbol",
    "cooldownSize", "cooldownAnchor", "cooldownX", "cooldownY",
    "cooldownSwipeReverse", "cooldownDecimalSeconds",
    "showDurationBar", "durationBarHeight", "durationBarDisplay", "durationBarPosition", "durationBarDirection",
    "showStacks", "stackSize", "stackAnchor", "stackX", "stackY",
    "sortMethod", "sortReverse",
}

local GF_COPY_CATEGORIES = {
    { key = "general", label = "Size and layout", keys = WL [[showPlayer showSolo clickCastEnabled width height spacing growth
            groupFilter sortMode sortByRole roleOrder playerFirstInRole sortRolesAcrossRaid sortAlphabeticalWithinRole
            sortClassPriority classOrder unitsPerColumn maxColumns maxFrames autoTanks preserveRaidGroups
            frameBarShape slantedBarDirection hideInClientScene hideInHousing
            hideOfflineEnabled hideOfflineInCombat hideOfflineDelay frameScaleEnabled frameScaleMode frameScaleManual
            scaleAt10 scaleAt20 scaleAt25 scaleOver25 layoutTiersEnabled excludeHiddenGroups collapseEmptyGroups
            hideMythicGroupsFiveToEight centerSolo tier10Width tier10Height tier10Growth tier20Width tier20Height
            tier20Growth tier25Width tier25Height tier25Growth tier40Width tier40Height tier40Growth
            targetsEnabled targetsWidth targetsHeight targetsX targetsY targetsTextSize targetsColumns
            targetsSpacing targetsBarTexture targetsColorMode targetsColorR targetsColorG targetsColorB targetsAttach targetsAttachPoint
            petsEnabled petsHealPrediction petsHoTsEnabled petsHoTsOnlyMine petsWidth petsHeight petsX petsY petsTextSize petsColumns petsMaxCount
            friendlyBossEnabled
            friendlyBossWidth friendlyBossHeight friendlyBossX friendlyBossY friendlyBossTextSize friendlyBossColumns
            healerManaEnabled healerManaWidth healerManaHeight healerManaX healerManaY healerManaTextSize
            targetsIncludePlayer friendlyBossHealerOnly healerManaShowValue healerManaTextR healerManaTextG
            healerManaTextB nameBarEnabled nameBarHeight
            autoScaleIndicatorsOnResize autoScaleAurasOnResize autoScaleTrackedOnResize smallRaidAsParty
            buffCoverageEnabled buffCoverageWild buffCoverageThorns buffCoverageIntellect buffCoverageBlessings
            buffCoverageBlessingPriorities buffCoverageBlessingTank1 buffCoverageBlessingTank2
            buffCoverageBlessingTank3 buffCoverageBlessingHealer1 buffCoverageBlessingHealer2
            buffCoverageBlessingHealer3 buffCoverageBlessingDPS1 buffCoverageBlessingDPS2 buffCoverageBlessingDPS3
            buffCoverageBlessingWARRIOR buffCoverageBlessingPALADIN buffCoverageBlessingHUNTER
            buffCoverageBlessingROGUE buffCoverageBlessingPRIEST buffCoverageBlessingSHAMAN buffCoverageBlessingMAGE
            buffCoverageBlessingWARLOCK buffCoverageBlessingDRUID buffCoverageStamina buffCoverageSpirit
            buffCoverageThornsTankOnly buffCoverageGlow buffCoverageCombat buffCoverageSize buffCoverageAnchor
            buffCoverageX buffCoverageY buffCoverageLayer]] },
    { key = "health", label = "Health and bars", colors = GF_BAR_COLOR_KEYS, keys = WL [[barTextureOverride barTexture
            barBackgroundTexture barBgTexture powerBarTexture powerBarBgTexture opacityEnabled hpBarAlpha hpBgAlpha
            reverseFill verticalFillBars healthTenths powerFillDirection powerTenths
            smoothFill chunkedFill emberFill healFlash healthLossStyle healthGainStyle healthEdgeStyle
            alphaExcludeTextPortrait alphaExcludePredictionBars
            powerBarEnabled powerHeight powerSmoothFill powerChunkedFill
            powerShowTank powerShowHealer powerShowDamager powerBarDetached powerBarBorderEnabled
            powerBarBorderThickness embedPowerBarIntoHealth barOutlineTexture barOutlineClassColor barOutlineInside fadeInOnShow oocFadeEnabled oocFadeAlpha
            healthFadeEnabled healthFadeThreshold healthFadeAlpha]], prefix = WL [[detachedPower]] },
    { key = "dispel", label = "Dispel highlight", keys = WL [[dispelOverlayEnabled dispelOverlayStyle
            dispelOverlayOnHealth dispelOverlayAlpha dispelOverlayTrigger dispelOverlayLayer dispelOverlayStrata]], prefix = WL [[dispelSymbol]] },
    { key = "text", label = "Text and name", keys = WL [[showName hideNameOnDeadOffline deadSkull nameFontSize nameAnchor
            nameOffsetX nameOffsetY nameTextLayer nameColorMode nameColorR nameColorG nameColorB npcNameRed nameNpcClassColor
            npcNameColorR npcNameColorG npcNameColorB
            nameBarR nameBarG nameBarB nameBarAlpha
            textLeftCustom textCenterCustom textRightCustom powerTextLeftCustom powerTextCenterCustom powerTextRightCustom
            nameShortenEnabled nameClipSide nameMaxChars nameNoEllipsis nameFormat showHPText hpFontSize textLeft textCenter textRight
            hpTextLeftHidePercentSymbol hpTextCenterHidePercentSymbol hpTextRightHidePercentSymbol
            hpTextLeftAbsorbIcon hpTextCenterAbsorbIcon hpTextRightAbsorbIcon textDelimiter hpTextReverse
            healthTextDecimals hpTextDecimals hpFullValueShort hpAbsorbIcon hpOffsetX hpOffsetY textLayer
            hpTextLeftFontSize hpTextCenterFontSize hpTextRightFontSize hpTextLeftOffsetX hpTextLeftOffsetY
            hpTextCenterOffsetX hpTextCenterOffsetY hpTextRightOffsetX hpTextRightOffsetY
            showPower showPowerText powerTextLeft powerTextCenter powerTextRight
            powerTextLeftHidePercentSymbol powerTextCenterHidePercentSymbol powerTextRightHidePercentSymbol
            powerTextDelimiter powerFullValueShort powerFontSize powerOffsetX powerOffsetY powerTextLayer
            powerTextLeftFontSize powerTextCenterFontSize powerTextRightFontSize powerTextLeftOffsetX
            powerTextLeftOffsetY powerTextCenterOffsetX powerTextCenterOffsetY powerTextRightOffsetX
            powerTextRightOffsetY]] },
    -- Every key the group font override resolves (GroupFrames/MSUF_GroupFrames_DB_Text.lua).
    { key = "font", label = "Font override", keys = WL [[fontOverride fontStyle savedFontStyle fontFamily fontOutline fontMonochrome
        fontSlug fontTextAlpha fontBaselineOffset textBackdrop fontShadowOpacity fontShadowDistance fontShadowStrength
        useGlobalFontColor fontR fontG fontB
        colorHealthTextByHealth colorPowerTextByType powerTextColorByType
        healthTextColorR healthTextColorG healthTextColorB powerTextColorR powerTextColorG powerTextColorB]] },
    { key = "range", label = "Range fade", keys = WL [[rangeFadeEnabled rangeFadeAlpha rangeFadeLayerMode offlineFadeEnabled offlineAlpha]] },
    { key = "indicators", label = "Status and indicators", keys = GF_INDICATOR_COPY_FIELDS, prefix = WL [[si_ statusIcon indicator]],
        colors = WL [[groupBorderR groupBorderG groupBorderB groupBorderA]] },
    --- No portrait category on purpose: party is the only group scope that owns portrait
    --- settings (CompilePortrait returns a disabled spec for every other kind, and the
    --- Search only registers them for party). There is no second scope to copy them
    --- to, and pushing them into raid/mythicraid would plant exactly the stale imported
    --- keys the engine guards against.
    { key = "auras", label = "Aura Options", description = "Copies Group Aura visibility, layout, filters, exact/category blacklists, Strata " ..
        "and dispel options. Aura Style and the global Appearance theme remain unchanged.", tables = WL [[auras]] },
    { key = "aurastyle", label = "Aura Style", default = true,
        root = GROUP_AURA_STYLE_ROOT_KEYS, lane = GROUP_AURA_STYLE_LANE_KEYS, spell = SPELL_STYLE_KEYS,
        description = "Copies Buff, Debuff, External Defensive and Spell Icon presentation, " ..
        "including icon zoom, text, swipe, duration bars and ordering. Aura Options, tracked Spell Icons and the global Appearance theme remain unchanged." },
    { key = "highlight", label = "Highlight and aggro", colors = WL [[targetR targetG targetB hlFocusColorR hlFocusColorG hlFocusColorB]],
        keys = WL [[targetIndicator aggroEnabled
            aggroMode dispelEnabled dispelOutlineMode dispelBorderEnabled dispelBorderMode dispelBorderTrigger
            dispelBorderShowOn dispelTrigger]], prefix = WL [[hl]] },
    { key = "dstripe", label = "Debuff stripe", prefix = WL [[debuffStripe]],
        colors = WL [[debuffStripeAlpha debuffStripeColorR debuffStripeColorG debuffStripeColorB]] },
    { key = "features", label = "Corner/Spell", colors = WL [[ciAggroColorR ciAggroColorG ciAggroColorB]],
        keys = WL [[ciEnabled ciSize ciAlpha ciLayer ciStrata
            ciSlotTL ciSlotTR ciSlotBL ciSlotBR ciSlotC ciCustomTL ciCustomTR ciCustomBL ciCustomBR ciCustomC]],
        tables = WL [[spellIndicators]], prefix = WL [[ci]] },
}
local function DeepCopy(value)
    local gf = GF()
    if gf and type(gf._DeepCopyTable) == "function" then return gf._DeepCopyTable(value) end
    return M.DeepCopy(value)
end
local function NewGFCopyScopes()
    local scopes = {}
    for i = 1, #GF_COPY_CATEGORIES do
        local category = GF_COPY_CATEGORIES[i]
        scopes[category.key] = category.default ~= false
    end
    return scopes
end
local function GroupCopyDirtyMask(scopes)
    local gf = GF()
    if not gf or type(scopes) ~= "table" then return nil end
    if scopes.general then return nil end
    if scopes.health or scopes.dispel or scopes.text or scopes.range or scopes.indicators or scopes.highlight or scopes.dstripe or scopes.features then
        return gf.DIRTY_CONFIG or gf.DIRTY_ALL or gf.DIRTY_VISUAL
    end
    local dirty
    if scopes.font then dirty = M.ApplyService.AddDirty(dirty, gf.DIRTY_FONT) end
    if scopes.auras or scopes.aurastyle then dirty = M.ApplyService.AddDirty(dirty, gf.DIRTY_AURAS) end
    return dirty or gf.DIRTY_VISUAL
end
-- The conf a copy reads and writes: kind's table in db (a private profile of the Copy window), else the saved one.
local function CopyConf(kind, db)
    if not db then
        if kind == "priority" then return GF().GetPriorityConf() end
        return Conf(kind)
    end
    local key = kind == "priority" and "gf_priority" or ConfKey(kind)
    db[key] = type(db[key]) == "table" and db[key] or {}
    return db[key]
end
local function CaptureGroupAuraStyle(kind, db)
    local srcAuras = CopyConf(kind, db).auras
    if type(srcAuras) ~= "table" then srcAuras = {} end
    local snapshot = { root = {}, lanes = {} }
    for i = 1, #GROUP_AURA_STYLE_ROOT_KEYS do
        local key = GROUP_AURA_STYLE_ROOT_KEYS[i]
        snapshot.root[key] = DeepCopy(srcAuras[key])
    end
    for _, lane in ipairs({ "buff", "debuff", "externals" }) do
        local source = type(srcAuras[lane]) == "table" and srcAuras[lane] or {}
        local values = {}
        snapshot.lanes[lane] = values
        for i = 1, #GROUP_AURA_STYLE_LANE_KEYS do
            local key = GROUP_AURA_STYLE_LANE_KEYS[i]
            values[key] = DeepCopy(source[key])
        end
        if MSUF.Client.IsRetail and (lane == "buff" or lane == "debuff")
            and values.showDurationBar == true and values.durationBarDisplay ~= "OVERLAY" then
            values.showDurationBar = false
        end
    end
    return snapshot
end

local function ApplyGroupAuraStyleSnapshot(dstKind, snapshot, db)
    if type(snapshot) ~= "table" then return false end
    local dstConf = CopyConf(dstKind, db)
    dstConf.auras = type(dstConf.auras) == "table" and dstConf.auras or {}
    local dstAuras = dstConf.auras
    for i = 1, #GROUP_AURA_STYLE_ROOT_KEYS do
        local key = GROUP_AURA_STYLE_ROOT_KEYS[i]
        dstAuras[key] = DeepCopy(snapshot.root and snapshot.root[key])
    end
    for _, lane in ipairs({ "buff", "debuff", "externals" }) do
        local destination = type(dstAuras[lane]) == "table" and dstAuras[lane] or {}
        dstAuras[lane] = destination
        local source = type(snapshot.lanes) == "table" and snapshot.lanes[lane] or nil
        for i = 1, #GROUP_AURA_STYLE_LANE_KEYS do
            local key = GROUP_AURA_STYLE_LANE_KEYS[i]
            destination[key] = DeepCopy(source and source[key])
        end
    end
    return true
end

local function SpellStyle(source)
    local result = {}
    for _, key in ipairs(SPELL_STYLE_KEYS) do result[key] = DeepCopy(source[key]) end
    if type(result.style) == "table" then result.style.iconShape = nil end
    return result
end
local function ApplySpellStyle(dest, style)
    for _, key in ipairs(SPELL_STYLE_KEYS) do dest[key] = style[key] end
end
-- The window assigns geometry to Layout. Direct group copies include all style fields.
local function MirrorAuraStyleKeys(source, target, keys, separateLayout)
    for _, key in ipairs(keys) do
        if not separateLayout or not M.CopyPlan.Geometric(key) then target[key] = DeepCopy(source[key]) end
    end
end
local function CopyBlacklist(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, item in pairs(value) do copy[key] = CopyBlacklist(item) end
    if next(copy) then return copy end
end
-- Raid and Mythic Raid share one aura look, filter and blacklist set: the aura writers fan out to both rows (Model_Auras_Group,
-- the core group filter model) and the menu reads gf_raid. A copy into one of them mirrors exactly what it changed of that set
-- into the other; lane layout, visibility and the category blacklist (a per-row state) stay each row's own.
local function MirrorSharedGroupAuras(fromKind, toKind, scopes, db, separateLayout)
    local from = CopyConf(fromKind, db).auras
    from = type(from) == "table" and from or {}
    local partner = (db or M.EnsureDB())[ConfKey(toKind)]
    local to = type(partner) == "table" and type(partner.auras) == "table" and partner.auras or {}
    if scopes.aurastyle then MirrorAuraStyleKeys(from, to, GROUP_AURA_STYLE_ROOT_KEYS, separateLayout) end
    if scopes.auras then to.renderer = from.renderer end
    for _, lane in ipairs({ "buff", "debuff", "externals" }) do
        local source = type(from[lane]) == "table" and from[lane] or {}
        local target = type(to[lane]) == "table" and to[lane] or {}
        if scopes.aurastyle then MirrorAuraStyleKeys(source, target, GROUP_AURA_STYLE_LANE_KEYS, separateLayout) end
        if scopes.auras and lane ~= "externals" then
            target.filterToken, target.blacklist = source.filterToken, CopyBlacklist(source.blacklist)
            if lane == "debuff" then target.hideBlizzardHidden = source.hideBlizzardHidden end
            GF_AURA_FILTER.InvalidateBlacklistHash(target)
        end
        if next(target) then to[lane] = target end
    end
    if next(to) then CopyConf(toKind, db).auras = to end
    if db then return end
    local gf = GF()
    if gf then gf.InvalidateCompiledSpecs(toKind) end
    QueueGFDirtyMask(toKind, GroupCopyDirtyMask({ auras = true }))
end
local function CopyGroupSpellIndicatorStyle(srcKind, dstKind, db)
    local srcConf = CopyConf(srcKind, db)
    local dstConf = CopyConf(dstKind, db)
    local gf = GF()
    -- Migrate just a private style. Normalizing the source in place would
    -- write to a second frame, including on an otherwise empty copy.
    local temp = { auras = srcConf.auras }
    if type(srcConf.spellIndicators) == "table" then temp.spellIndicators = SpellStyle(srcConf.spellIndicators) end
    if gf and gf.EnsureSpellIndicatorStyle then gf.EnsureSpellIndicatorStyle(temp) end
    if not temp.spellIndicators then return false end
    dstConf.spellIndicators = type(dstConf.spellIndicators) == "table" and dstConf.spellIndicators or {}
    ApplySpellStyle(dstConf.spellIndicators, temp.spellIndicators)
    return true
end
-- The master switch (hlOverride) governs the values of two categories. Each copies only its own and expresses any difference in
-- effective ownership as a per-field mark. Highlight and aggro has what the borders mark, their order and the outline's color and
-- layer; every other value of the switch is the look of the bars, as in a unit frame's Health bar copy.
local HIGHLIGHT_GATED = M.KeySetFromWords [[
    aggroMode aggroOutlineMode dispelOutlineMode dispelBorderTrigger dispelBorderShowOn purgeOutlineMode
    highlightPrioEnabled highlightPrioOrder hlPrioEnabled hlPrioOrder hlHoverSize hlAggroEnabled hlDispelEnabled
    barOutlineColorR barOutlineColorG barOutlineColorB barOutlineColorA barOutlineLayer barOutlineStrata
]]
-- Copied on their own: the switch and its marks, the textures, both thicknesses, the shape (Size and layout) and the fill keys.
local GATED_SKIP = M.KeySetFromWords [[
    hlOverride hpPowerTextOverride barStyle barTextureOverride barTexture barBackgroundTexture barBgTexture
    powerBarTexture powerBarBgTexture
    frameBarShape slantedBarDirection barOutlineThickness highlightBorderThickness hlAggroSize
    reverseFill verticalFillBars healthTenths powerFillDirection powerTenths
]]
local GF_BARS_GATED_COPY_EXTRA = WL [[
    hlHoverSize hlAggroEnabled hlDispelEnabled
    powerGradientDirUp powerGradientDirDown powerGradientDirLeft powerGradientDirRight powerGradientDirection
    healthBarGradientColorR healthBarGradientColorG healthBarGradientColorB powerBarGradientColorR powerBarGradientColorG powerBarGradientColorB
]]
local function CopyOwnership(src, dst, key, resolver)
    local mark
    if type(src.barStyle) == "table" then mark = src.barStyle[key] end
    M.GlobalPage.SetBarKeyOwner(dst, key, mark)
    if mark == nil then
        local own = resolver(src, key)
        if own ~= resolver(dst, key) then M.GlobalPage.SetBarKeyOwner(dst, key, own) end
    end
end
-- A single chip cannot change the whole-frame font switch or replace the other chip's marks.
local function CopyFontFields(src, dst, keys)
    for key in pairs(keys) do
        if M.FontScopeKeys[key] then
            local mark
            if type(src.fontStyle) == "table" then mark = src.fontStyle[key] end
            if mark == nil and (src.fontOverride == true) ~= (dst.fontOverride == true) then mark = src.fontOverride == true end
            M.GlobalPage.SetFontKeyOwner(dst, key, mark)
            dst[key] = src[key]
        end
    end
end
local function CopyGated(src, dst, key)
    local value = src[key]
    dst[key] = type(value) == "table" and DeepCopy(value) or value
    CopyOwnership(src, dst, key, key:find("[Gg]radient") and MSUF.UF.GradientKeyActive or MSUF.UF.BarKeyOwned)
end
-- category: "highlight" or "health".
local function EachGatedField(category, callback, src, dst)
    local highlight = category == "highlight"
    local function Visit(key)
        if (HIGHLIGHT_GATED[key] == true) == highlight then callback(src, dst, key) end
    end
    for key in pairs(M.BarsScopeKeys) do
        if not GATED_SKIP[key] then Visit(key) end
    end
    for _, key in ipairs(GF_BARS_GATED_COPY_EXTRA) do Visit(key) end
end
local function CopyGroupBarLook(src, dst)
    dst.gradientOverride, dst.gradientOverrideVersion = src.gradientOverride, src.gradientOverrideVersion
    dst.gradientOverrideKeys = DeepCopy(src.gradientOverrideKeys)
    EachGatedField("health", CopyGated, src, dst)
    if type(src.gradientOverrideKeys) == "table" then
        for key in pairs(src.gradientOverrideKeys) do
            if type(key) == "string" and key:find("[Gg]radient") and not GF_COPY_EXCLUDE[key] then CopyGated(src, dst, key) end
        end
    end
end
local function CopyGroupTextures(src, dst)
    local owns = M.GlobalPage.GroupEntryOwnsTextures
    local foreground, background = owns(src, "barTexture"), owns(src, "barBackgroundTexture")
    dst.barTextureOverride = src.barTextureOverride
    if dst.barTextureOverride == nil and src.hlOverride == true then dst.barTextureOverride = true end
    dst.barTexture = foreground and src.barTexture or nil
    dst.barBackgroundTexture = background and src.barBackgroundTexture or nil
    dst.barBgTexture = background and src.barBgTexture or nil
    for _, key in ipairs({ "barTexture", "barBackgroundTexture", "barBgTexture" }) do
        CopyOwnership(src, dst, key, owns)
    end
end
-- The selection bar and copies use the same bounds as the group width and height sliders.
local function FrameSizeLimits(axis)
    if axis == "w" then return 40, 400 end
    return 16, 200
end
local function WriteDimension(gf, dst, conf, axis, pixels)
    local w, h = gf.ResolveGroupSizeKeys(dst, conf)
    local key = axis == "width" and w or h
    -- Tier overrides already hold pixels. Only the base dimensions go through frame scale.
    if key == axis then pixels = pixels / gf.ResolveFrameScale(dst) end
    local low, high = FrameSizeLimits(axis == "width" and "w" or "h")
    conf[key] = math.max(low, math.min(high, math.floor(pixels + 0.5)))
end

local function CopyDimension(dst, axis, pixels, db)
    local gf, conf = GF(), CopyConf(dst, db)
    if dst == "priority" then
        local width, height = gf.ResolvePriorityFrameSize({ [axis] = pixels })
        conf[axis] = axis == "width" and width or height
        if not db then gf:RequestPriorityApply("copy") end
    else
        WriteDimension(gf, dst, conf, axis, pixels)
        if not db then QueueGF(dst, "rebuild") end
    end
    if not db then RefreshGFPreview() end
    return true
end

local function ExportPrioritySize(gf, priority, baseKind, dst, conf)
    local w, h = gf.ResolvePriorityFrameSize(priority, gf.GetScaledFrameMetrics(baseKind, nil, true))
    if dst ~= baseKind or (tonumber(priority.width) or 0) > 0 then WriteDimension(gf, dst, conf, "width", w) end
    if dst ~= baseKind or (tonumber(priority.height) or 0) > 0 then WriteDimension(gf, dst, conf, "height", h) end
end

-- A nil local value means the shared setting supplies the look. Ignore dormant overrides.
local function AppearanceValue(conf, field)
    if field == "barTexture" or field == "barBackgroundTexture" then
        if not M.GlobalPage.GroupEntryOwnsTextures(conf, field) then return nil end
        if field == "barBackgroundTexture" and conf[field] == nil then return conf.barBgTexture end
    elseif field ~= "healthBarTexture" and field ~= "powerBarTexture" and field ~= "powerBarBgTexture" then
        return MSUF.UF.ConfigScopedValue(conf, nil, field)
    end
    return conf[field]
end

local function SharedAppearance(key, field)
    if key == "barTexture" or key == "barBackgroundTexture" or key == "barOutlineColor" or key == "barOutlineColorA" then
        local general = M.GlobalPage.G()
        if key == "barBackgroundTexture" and (not general[key] or general[key] == "") then return general.barTexture end
        return general[key == "barTexture" and key or field]
    end
    return M.GlobalPage.Bars()[field]
end

-- Priority inherits its active group. A source inheriting All frames may need an explicit value instead.
local OUTLINE_DEFAULT = { barOutlineInside = false, barOutlineClassColor = false, barOutlineLayer = 0, barOutlineTexture = "", barOutlineStrata = "AUTO" }
local function OutlineChannel(conf, field, unit)
    local general, channel = M.GlobalPage.G(), field:sub(-1)
    local fallback = not unit and conf["border" .. channel] or general["barBorder" .. channel]
    return MSUF.UF.ConfigScopedValue(conf, general, field, fallback or (channel == "A" and 1 or 0))
end
local function PrioritySourceValue(src, conf, baseKind, base, key, field, unit)
    local value = AppearanceValue(conf, field)
    if value ~= nil or conf == base then return value end
    local inherited, shared
    if key == "barOutlineThickness" then
        local borders = M.UnitEditorOverrides.BorderValues
        shared = borders(unit and src or ConfKey(src), conf)
        inherited = borders(ConfKey(baseKind), base)
    elseif key == "barOutlineColorA" then
        shared = OutlineChannel(conf, field, unit)
        inherited = OutlineChannel(base, field)
    else
        inherited = AppearanceValue(base, key)
        if inherited == nil then return end
        shared = SharedAppearance(key, field)
        if shared == nil then shared = OUTLINE_DEFAULT[key] end
    end
    if inherited ~= shared then return shared end
end

-- Priority has its own layout and plain appearance overrides. Its other settings (pins,
-- membership, placement) have no counterpart on a regular frame.
local PRIORITY_LAYOUT = { spacing = 40, unitsPerColumn = 5 }
local POWER_FOLLOWS = { powerBarTexture = "barTexture", powerBarBgTexture = "barBackgroundTexture" }
local function GroupTextureKey(conf, key)
    local value = AppearanceValue(conf, key)
    if value == nil then return SharedAppearance(key, key) end
    if value ~= "" then return value end
    local front = AppearanceValue(conf, "barTexture")
    return front and front ~= "" and front or SharedAppearance("barTexture", "barTexture")
end
local function CopyPrioritySettings(src, dst, scopes, db)
    local gf = GF()
    local priority = CopyConf("priority", db)
    local other = src == "priority" and dst or src
    local unit = not M.CopyPlan.IsGroup(other)
    local conf
    if unit then conf = M.UnitPage.EnsureUnitDB(other, db or M.EnsureDB()) else conf = CopyConf(other, db) end
    if not conf then return false end
    local into = dst == "priority"
    local baseKind = gf.GetPriorityBaseKind() or "party"
    if scopes.general and not unit then
        local from, to = into and conf or priority, into and priority or conf
        if into then
            local w, h = gf.GetScaledFrameMetrics(src, nil, true)
            priority.width, priority.height = gf.ResolvePriorityFrameSize({ width = w, height = h })
        else
            ExportPrioritySize(gf, priority, baseKind, dst, conf)
        end
        for key, limit in pairs(PRIORITY_LAYOUT) do
            local value = from[key]
            if value then to[key] = into and math.min(limit, value) or value end
        end
        if from.growth then to.growth = from.growth end
    end
    if scopes.health or scopes.bar then
        local base = CopyConf(baseKind, db)
        -- Capture before the health rows change the destination, which can be the base group itself.
        local front, back
        if not into and not unit and (priority.barTexture or priority.barBackgroundTexture) then
            front, back = GroupTextureKey(base, "barTexture"), GroupTextureKey(base, "barBackgroundTexture")
        end
        local function Transfer(key, field, index)
            local texture = key == "barTexture" or key == "barBackgroundTexture"
            local gated = not texture and key ~= "powerBarTexture" and key ~= "powerBarBgTexture"
            if into then
                local value = PrioritySourceValue(src, conf, baseKind, base, key, field, unit)
                -- The health rows come first. Empty follows that copied texture, nil follows the base group's power.
                local health = POWER_FOLLOWS[key]
                if value == nil and health and conf ~= base and priority[health] ~= nil and (SharedAppearance(key, field) or "") == "" then
                    value = ""
                end
                priority[key] = value
            else
                local value = priority[key]
                if index then value = value and value[index] end
                local current = AppearanceValue(conf, field)
                if value == nil then
                    local inherited = key == "powerBarTexture" and front or key == "powerBarBgTexture" and back
                    if key == "barBackgroundTexture" and back and AppearanceValue(base, key) == "" and back ~= GroupTextureKey(conf, "barTexture") then
                        value = back
                    elseif inherited and (base[key] or SharedAppearance(key, field) or "") == ""
                        and inherited ~= GroupTextureKey(conf, POWER_FOLLOWS[key]) then
                        value = inherited
                    elseif base == conf then return
                    else value = AppearanceValue(base, index and field or key) end
                    if key == "barOutlineThickness" then
                        local borders = M.UnitEditorOverrides.BorderValues
                        value = borders(ConfKey(baseKind), base)
                        current = borders(unit and dst or ConfKey(dst), conf)
                    elseif value ~= current and (value == nil or current == nil) then
                        local shared = SharedAppearance(key, field)
                        if value == nil and current == shared or current == nil and value == shared then return end
                    end
                end
                if value == current then return end
                conf[field] = value
                if gated or texture and not unit then
                    local own = value ~= nil
                    local mark
                    if own or conf.hlOverride or texture and conf.barTextureOverride then mark = own end
                    M.GlobalPage.SetBarKeyOwner(conf, field, mark)
                end
                if key == "barBackgroundTexture" then conf.barBgTexture = nil end
            end
        end
        for _, row in ipairs(M.GroupFrameAppearance.rows) do
            local key = row[1]
            if key == "barOutlineColor" then
                -- Priority stores one RGB tuple even when only one channel differs.
                local rgb, own = {}, false
                for i, channel in ipairs({ "R", "G", "B" }) do
                    local field = key .. channel
                    if into then
                        rgb[i] = OutlineChannel(conf, field, unit)
                        own = own or AppearanceValue(conf, field) ~= nil or rgb[i] ~= OutlineChannel(base, field)
                    else
                        Transfer(key, field, i)
                    end
                end
                if into then priority.barOutlineColor = own and rgb or nil end
            elseif not unit or key ~= "barBackgroundTexture" and not row.group then
                Transfer(key, unit and key == "barTexture" and "healthBarTexture" or key)
            end
        end
    end
    if db then return true end
    if into then
        if scopes.health or scopes.bar then gf.RefreshPriorityAppearance() end
        gf:RequestPriorityApply("copy")
    elseif unit then
        M.RequestUnitDomains(dst, "MSUF2_COPY_UNIT", { applyUnit = true, preview = true })
    else
        QueueGF(dst, scopes.general and "rebuild" or "visual")
        RefreshGFPreview()
    end
    return true
end
--- Copies the chosen categories from srcKind to dstKind. db: a private profile (the Copy window's count and picture):
--- the copy happens in its tables only and nothing is queued or refreshed. settle() runs after the writes.
local function CopyGroupSettings(srcKind, dstKind, scopes, db, settle)
    if not (srcKind and dstKind) or srcKind == dstKind then return false end
    scopes = (type(scopes) == "table") and scopes or NewGFCopyScopes()
    if srcKind == "priority" or dstKind == "priority" then return CopyPrioritySettings(srcKind, dstKind, scopes, db) end
    local srcConf = CopyConf(srcKind, db)
    local dstConf = CopyConf(dstKind, db)
    local retainedAuraStyle = scopes.auras and CaptureGroupAuraStyle(dstKind, db) or nil
    local retainedSpellStyle
    if scopes.features and not scopes.aurastyle then
        local gf = GF()
        if gf and type(gf.EnsureSpellIndicatorStyle) == "function" then gf.EnsureSpellIndicatorStyle(dstConf) end
        local current = type(dstConf.spellIndicators) == "table" and dstConf.spellIndicators or nil
        retainedSpellStyle = current and SpellStyle(current)
    end
    local allowKeys, allowPrefixes, allowTables = {}, {}, {}
    for i = 1, #GF_COPY_CATEGORIES do
        local cat = GF_COPY_CATEGORIES[i]
        if scopes[cat.key] then
            if cat.colors then
                -- These are local scalar overrides. Clear the destination when the source inherits.
                for _, key in ipairs(cat.colors) do dstConf[key] = srcConf[key] end
            end
            if cat.keys then
                for j = 1, #cat.keys do allowKeys[cat.keys[j]] = true end
            end
            if cat.prefix then
                for j = 1, #cat.prefix do allowPrefixes[#allowPrefixes + 1] = cat.prefix[j] end
            end
            if cat.tables then
                for j = 1, #cat.tables do allowTables[cat.tables[j]] = true end
            end
        end
    end
    if scopes.text or scopes.font then
        if scopes.font and scopes.text then dstConf.fontOverride = srcConf.fontOverride end
        allowKeys.fontOverride, allowKeys.fontStyle = nil, nil
        CopyFontFields(srcConf, dstConf, allowKeys)
    end
    -- Missing explicit fields release stale overrides. Preserve unknown
    -- destination keys. The two owned subtrees retain their separate styles below.
    for key in pairs(allowKeys) do
        if not GF_COPY_EXCLUDE[key] then
            local value = srcConf[key]
            dstConf[key] = type(value) == "table" and DeepCopy(value) or value
        end
    end
    for key in pairs(allowTables) do dstConf[key] = DeepCopy(srcConf[key]) or {} end
    if #allowPrefixes > 0 then
        for key, value in pairs(srcConf) do
            if type(key) == "string" and not allowKeys[key] and not GF_COPY_EXCLUDE[key] and key ~= "hlOverride" and key ~= "hlAggroSize" then
                for _, prefix in ipairs(allowPrefixes) do
                    if key:sub(1, #prefix) == prefix then dstConf[key] = DeepCopy(value) break end
                end
            end
        end
    end
    if scopes.highlight then
        dstConf.targetIndicatorStyle = srcConf.targetIndicatorStyle
        dstConf.targetIndicatorSize = srcConf.targetIndicatorSize
        dstConf.targetIndicatorLayer = srcConf.targetIndicatorLayer
        if scopes.health then dstConf.hlOverride = srcConf.hlOverride end
        EachGatedField("highlight", CopyGated, srcConf, dstConf)
    end
    if scopes.health then
        CopyGroupBarLook(srcConf, dstConf)
        CopyGroupTextures(srcConf, dstConf)
        local overrides = M.UnitEditorOverrides
        overrides.SetBorders(ConfKey(dstKind), dstConf, overrides.BorderValues(ConfKey(srcKind), srcConf))
    end
    if retainedSpellStyle and type(dstConf.spellIndicators) == "table" then
        ApplySpellStyle(dstConf.spellIndicators, retainedSpellStyle)
    end
    if retainedAuraStyle then ApplyGroupAuraStyleSnapshot(dstKind, retainedAuraStyle, db) end
    if scopes.aurastyle then
        ApplyGroupAuraStyleSnapshot(dstKind, CaptureGroupAuraStyle(srcKind, db), db)
        CopyGroupSpellIndicatorStyle(srcKind, dstKind, db)
    end
    if settle then settle() end
    local partner = (dstKind == "raid" and "mythicraid") or (dstKind == "mythicraid" and "raid") or nil
    if partner and partner ~= srcKind and (scopes.auras or scopes.aurastyle) then
        MirrorSharedGroupAuras(dstKind, partner, scopes, db, settle ~= nil)
    end
    if db then return true end
    if scopes.features or scopes.aurastyle then
        local gf = GF()
        local spellIndicators = gf and gf.SpellIndicators
        if spellIndicators and type(spellIndicators.InvalidateRuntimeCaches) == "function" then
            spellIndicators.InvalidateRuntimeCaches()
        end
    end
    if scopes.general then
        QueueGF(dstKind, "rebuild")
    else
        QueueGFDirtyMask(dstKind, GroupCopyDirtyMask(scopes))
    end
    RefreshGFPreview()
    return true
end
-- Sync every visual, text, aura, indicator and highlight category from srcKind to every other
-- supported group scope (Party, Raid, Mythic Raid), keeping each group's own size, columns,
-- growth, spacing, sorting, scaling tiers and placement untouched.
local function SyncLookScopes()
    local scopes = NewGFCopyScopes()
    scopes.general = false
    return scopes
end
local function SyncLookToAllGroups(srcKind)
    if not srcKind then return false end
    local scopes, changed = SyncLookScopes(), false
    for _, item in ipairs(SCOPE_VALUES) do
        local dst = item.value
        if dst and dst ~= srcKind then
            changed = CopyGroupSettings(srcKind, dst, scopes) or changed
        end
    end
    return changed
end
local function RefreshContext(ctx)
    if M.RequestRefresh then return M.RequestRefresh(ctx, "gf-context") end
    if not (ctx and ctx.refreshers) then return end
    for i = 1, #ctx.refreshers do
        local fn = ctx.refreshers[i]
        if type(fn) == "function" then fn() end
    end
end
local GroupPage = M.GroupPage or {}
M.GroupPage = GroupPage
M.Assign(GroupPage, {
    SetRoleIcon = SetRoleIcon,
    Conf = Conf, Val = Val, Set = Set, Bool = Bool, Num = Num, CurrentScope = CurrentScope,
    GROUP_FRAME_PROVIDER_VALUES = GROUP_FRAME_PROVIDER_VALUES,
    GROUP_RAID_MANAGER_VALUES = GROUP_RAID_MANAGER_VALUES,
    FrameProvider = FrameProvider, FrameProviderTooltip = FrameProviderTooltip, SetFrameProvider = SetFrameProvider,
    FrameProviders = FrameProviders, PromptFrameProviderReload = PromptFrameProviderReload,
    RaidManagerMode = RaidManagerMode, SetRaidManagerMode = SetRaidManagerMode,
    GF_COPY_CATEGORIES = GF_COPY_CATEGORIES, NewGFCopyScopes = NewGFCopyScopes, CopyGroupSettings = CopyGroupSettings,
    CopyDimension = CopyDimension, CopyPrioritySettings = CopyPrioritySettings, SyncLookToAllGroups = SyncLookToAllGroups, FrameSizeLimits = FrameSizeLimits,
    EachGatedField = EachGatedField, MirrorSharedGroupAuras = MirrorSharedGroupAuras,
    ResolveControlMeta = ResolveGroupControlMeta,
})

-- Hover reason for every control the turned-off scope locks (the editor's spec rows answer it too).
local function FrameDisabledReason()
    return M.Tr("Frame disabled") .. "\n" .. M.Format("Turn on \"%s\" to change this.", M.Tr("Enable"))
end
-- Spec catalogue domains the group model only republishes; each is bound by name.
local SPEC_DOMAINS = WL [[
    TEXT_MODES DELIMITER_VALUES ANCHORS AURA_ANCHORS SORT_MODES GF_ANCHOR_TO GF_ANCHOR_POINTS STATUS_ICON_ANCHORS
    PLACED_INDICATOR_TYPES FRAME_EFFECT_TYPES ICON_EFFECT_TYPES SPELL_GROWTH_VALUES CI_SLOT_VALUES CI_SLOT_DEFAULTS
    DISPEL_OVERLAY_STYLES DEBUFF_STRIPE_EDGES
]]
for i = 1, #SPEC_DOMAINS do GroupPage[SPEC_DOMAINS[i]] = Specs[SPEC_DOMAINS[i]] or {} end
M.Assign(GroupPage, {
    SCOPE_VALUES = SCOPE_VALUES,
    HEALTH_TEXT_MODES = Specs.HEALTH_TEXT_MODES or GroupPage.TEXT_MODES,
    GF_STATUS_ICON_SPECS = GF_STATUS_ICON_SPECS,
    GF = GF,
    ControlMeta = GroupControlMeta,
    RefreshGFPreview = RefreshGFPreview,
    QueueGF = QueueGF,
    RefreshContext = RefreshContext,
    ScopeLabel = ScopeLabel,
    FrameDisabledReason = FrameDisabledReason,
})

-- Lexical collaborators shared by the group tools, portrait and order modules below this load site.
M.GroupPageParts = {
    VT = VT,
    DeclarePartySetting = DeclarePartySetting,
    GroupControlMeta = GroupControlMeta,
    Conf = Conf,
    Val = Val,
    QueueGF = QueueGF,
    Set = Set,
    Bool = Bool,
    Num = Num,
    RefreshContext = RefreshContext,
}
