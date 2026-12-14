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
local SCOPE_SHORT_LABELS = { mythicraid = "Mythic" }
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
    elseif semanticPath == "basics.raid_manager" then meta.setting = schema.GroupKeys("raidManagerMode")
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
            groupBorderEnabled groupBorderSize groupBorderPadding groupBorderR groupBorderG groupBorderB groupBorderA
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
local function SetRoleIcon(conf, value)
    if value and conf.roleIconShowTank == false and conf.roleIconShowHealer == false and conf.roleIconShowDPS == false then
        conf.roleIconShowTank, conf.roleIconShowHealer, conf.roleIconShowDPS = true, true, true
    end
    conf.roleIcon = value
end
local function Set(kind, key, value, mode)
    local function Write()
        local conf = Conf(kind)
        local textureKey = key == "barTexture" or key == "barBackgroundTexture" or key == "barBgTexture"
        local activatesTextureOverride = textureKey and type(value) == "string" and value ~= "" and (conf.barTextureOverride ~= true or conf.hlOverride ~= true)
        if conf[key] == value and not activatesTextureOverride then return false end
        if key == "roleIcon" then SetRoleIcon(conf, value) else conf[key] = value end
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
-- Scope bars, Copy To targets and tooltips translate their label themselves.
local function ScopeShortKey(kind)
    return SCOPE_SHORT_LABELS[kind] or SCOPE_LABELS[kind] or "Party"
end
local function ScopeShortLabel(kind)
    return M.Tr(ScopeShortKey(kind))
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
local GF_SHARED_COLOR_KEYS = M.KeySetFromWords [[
    gfBarMode healthColorMode healthCustomR healthCustomG healthCustomB gfDarkR gfDarkG gfDarkB
    healthGradientLowR healthGradientLowG healthGradientLowB
    healthGradientMidR healthGradientMidG healthGradientMidB
    healthGradientHighR healthGradientHighG healthGradientHighB barBgFillMode barBgColorMode
    gfUnifiedR gfUnifiedG gfUnifiedB bgR bgG bgB deadBgEnabled deadBgOffline deadBgR deadBgG deadBgB deadBgA
    debuffStripeAlpha debuffStripeColorR debuffStripeColorG debuffStripeColorB targetR targetG targetB
    hlFocusColorR hlFocusColorG hlFocusColorB groupBorderR groupBorderG groupBorderB groupBorderA
    ciAggroColorR ciAggroColorG ciAggroColorB
]]
local GF_COPY_CATEGORIES = {
    { key = "general", label = "Basics", keys = WL [[showPlayer showSolo clickCastEnabled width height spacing growth
            groupFilter sortMode sortByRole roleOrder playerFirstInRole sortRolesAcrossRaid sortAlphabeticalWithinRole
            sortClassPriority classOrder unitsPerColumn maxColumns maxFrames autoTanks preserveRaidGroups reverseFill
            smoothFill chunkedFill emberFill healFlash healthLossStyle healthGainStyle healthEdgeStyle
            frameBarShape slantedBarDirection hideInClientScene hideInHousing
            hideOfflineEnabled hideOfflineInCombat hideOfflineDelay frameScaleEnabled frameScaleMode frameScaleManual
            scaleAt10 scaleAt20 scaleAt25 scaleOver25 layoutTiersEnabled excludeHiddenGroups collapseEmptyGroups
            hideMythicGroupsFiveToEight centerSolo tier10Width tier10Height tier10Position tier10X tier10Y
            tier10Growth tier20Width tier20Height tier20Position tier20X tier20Y tier20Growth tier25Width tier25Height
            tier25Position tier25X tier25Y tier25Growth tier40Width tier40Height tier40Position tier40X tier40Y
            tier40Growth targetsEnabled targetsWidth targetsHeight targetsX targetsY targetsTextSize targetsColumns
            targetsSpacing targetsBarTexture targetsColorMode targetsColorR targetsColorG targetsColorB targetsAttach targetsAttachPoint
            petsEnabled petsHoTsEnabled petsHoTsOnlyMine petsWidth petsHeight petsX petsY petsTextSize petsColumns petsMaxCount friendlyBossEnabled
            friendlyBossWidth friendlyBossHeight friendlyBossX friendlyBossY friendlyBossTextSize friendlyBossColumns
            healerManaEnabled healerManaWidth healerManaHeight healerManaX healerManaY healerManaTextSize
            targetsIncludePlayer friendlyBossHealerOnly healerManaShowValue healerManaTextR healerManaTextG
            healerManaTextB nameBarEnabled nameBarHeight nameBarR nameBarG nameBarB nameBarAlpha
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
    { key = "health", label = "Health and bars", keys = WL [[gfBarMode healthColorMode healthCustomR healthCustomG
            healthCustomB gfDarkR gfDarkG gfDarkB gfUnifiedR gfUnifiedG gfUnifiedB barTextureOverride barStyle barTexture
            barBackgroundTexture barBgTexture powerBarTexture powerBarBgTexture opacityEnabled hpBarAlpha hpBgAlpha
            alphaExcludeTextPortrait alphaExcludePredictionBars
            powerBarEnabled powerHeight showPower showPowerText powerTextLeft powerTextCenter powerTextRight
            powerTextLeftHidePercentSymbol powerTextCenterHidePercentSymbol powerTextRightHidePercentSymbol
            powerTextDelimiter powerFullValueShort powerFontSize powerOffsetX powerOffsetY powerTextLayer powerSmoothFill powerChunkedFill
            powerShowTank powerShowHealer powerShowDamager powerBarDetached powerBarBorderEnabled
            powerBarBorderThickness embedPowerBarIntoHealth barOutlineTexture barOutlineClassColor barOutlineInside fadeInOnShow oocFadeEnabled oocFadeAlpha
            healthFadeEnabled healthFadeThreshold healthFadeAlpha deadBgEnabled deadBgOffline deadBgR deadBgG deadBgB
            deadBgA powerTextLeftFontSize powerTextCenterFontSize powerTextRightFontSize powerTextLeftOffsetX
            powerTextLeftOffsetY powerTextCenterOffsetX powerTextCenterOffsetY powerTextRightOffsetX
            powerTextRightOffsetY]], prefix = WL [[detachedPower]] },
    { key = "dispel", label = "Dispel highlight", keys = WL [[dispelOverlayEnabled dispelOverlayStyle
            dispelOverlayOnHealth dispelOverlayAlpha dispelOverlayTrigger dispelOverlayLayer dispelOverlayStrata]], prefix = WL [[dispelSymbol]] },
    { key = "text", label = "Text and name", keys = WL [[showName hideNameOnDeadOffline nameFontSize nameAnchor
            nameOffsetX nameOffsetY nameTextLayer nameColorMode nameColorR nameColorG nameColorB npcNameRed nameNpcClassColor
            nameShortenEnabled nameClipSide nameMaxChars nameNoEllipsis nameFormat showHPText hpFontSize textLeft textCenter textRight
            hpTextLeftHidePercentSymbol hpTextCenterHidePercentSymbol hpTextRightHidePercentSymbol
            hpTextLeftAbsorbIcon hpTextCenterAbsorbIcon hpTextRightAbsorbIcon textDelimiter hpTextReverse
            healthTextDecimals hpTextDecimals hpFullValueShort hpAbsorbIcon hpOffsetX hpOffsetY textLayer
            hpTextLeftFontSize hpTextCenterFontSize hpTextRightFontSize hpTextLeftOffsetX hpTextLeftOffsetY
            hpTextCenterOffsetX hpTextCenterOffsetY hpTextRightOffsetX hpTextRightOffsetY]] },
    -- Every key the group font override resolves (GroupFrames/MSUF_GroupFrames_DB_Text.lua).
    { key = "font", label = "Font override", keys = WL [[fontOverride fontStyle fontOutline fontMonochrome fontSlug fontTextAlpha fontBaselineOffset
        textBackdrop fontShadowOpacity fontShadowDistance fontShadowStrength useGlobalFontColor fontR fontG fontB
        colorHealthTextByHealth colorPowerTextByType powerTextColorByType]] },
    { key = "range", label = "Range fade", keys = WL [[rangeFadeEnabled rangeFadeAlpha rangeFadeLayerMode offlineFadeEnabled offlineAlpha]] },
    { key = "indicators", label = "Status and indicators", keys = GF_INDICATOR_COPY_FIELDS, prefix = WL [[si_ statusIcon indicator]] },
    --- No portrait category on purpose: party is the only group scope that owns portrait
    --- settings (CompilePortrait returns a disabled spec for every other kind, and the
    --- Search only registers them for party). There is no second scope to copy them
    --- to, and pushing them into raid/mythicraid would plant exactly the stale imported
    --- keys the engine guards against.
    { key = "auras", label = "Aura Options", description = "Copies Group Aura visibility, layout, filters, exact/category blacklists, Strata " ..
        "and dispel options. Aura Style and the global Appearance theme remain unchanged.", tables = WL [[auras]] },
    { key = "aurastyle", label = "Aura Style", default = true, description = "Copies Buff, Debuff, External Defensive and Spell Icon presentation, " ..
        "including icon zoom, text, swipe, duration bars and ordering. Aura Options, tracked Spell Icons and the global Appearance theme remain unchanged." },
    { key = "highlight", label = "Highlight and aggro", keys = WL [[targetIndicator targetR targetG targetB aggroEnabled
            aggroMode dispelEnabled dispelOutlineMode dispelBorderEnabled dispelBorderMode dispelBorderTrigger
            dispelBorderShowOn dispelTrigger]], prefix = WL [[hl]] },
    { key = "dstripe", label = "Debuff stripe", prefix = WL [[debuffStripe]] },
    { key = "features", label = "Corner/Spell", keys = WL [[ciEnabled ciAlpha]], tables = WL [[spellIndicators]], prefix = WL [[ci]] },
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

local function CaptureGroupAuraStyle(kind)
    local srcAuras = Conf(kind).auras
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

local function ApplyGroupAuraStyleSnapshot(dstKind, snapshot, activate)
    if type(snapshot) ~= "table" then return false end
    local dstConf = Conf(dstKind)
    dstConf.auras = type(dstConf.auras) == "table" and dstConf.auras or {}
    local dstAuras = dstConf.auras
    if activate == true then dstAuras.renderer = "CUSTOM" end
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

local function CopyGroupAuraStyle(srcKind, dstKind)
    return ApplyGroupAuraStyleSnapshot(dstKind, CaptureGroupAuraStyle(srcKind), true)
end
local function CopyGroupSpellIndicatorStyle(srcKind, dstKind)
    local srcConf = Conf(srcKind)
    local dstConf = Conf(dstKind)
    local gf = GF()
    if gf and type(gf.EnsureSpellIndicatorStyle) == "function" then gf.EnsureSpellIndicatorStyle(srcConf) end
    local src = type(srcConf.spellIndicators) == "table" and srcConf.spellIndicators or nil
    if not src then return false end
    dstConf.spellIndicators = type(dstConf.spellIndicators) == "table" and dstConf.spellIndicators or {}
    dstConf.spellIndicators.iconZoom = DeepCopy(src.iconZoom)
    dstConf.spellIndicators.iconScale = DeepCopy(src.iconScale)
    dstConf.spellIndicators.style = DeepCopy(src.style)
    if type(dstConf.spellIndicators.style) == "table" then
        dstConf.spellIndicators.style.iconShape = nil
    end
    if gf and type(gf.EnsureSpellIndicatorStyle) == "function" then gf.EnsureSpellIndicatorStyle(dstConf) end
    return true
end
--- The Highlight and aggro category copies the scope's Custom settings flag (hlOverride,
--- prefix hl). The Bars values that flag gates (heal prediction, absorb, outline and
--- highlight thickness, gradients) have to arrive with it: the destination otherwise
--- reads its own seeded values under the new flag. Texture, fill and shape keys belong
--- to the Health and bars and Basics categories. A source without the flag changes none
--- of the destination's stored values; they are inert under the flag it copies.
local GF_BARS_GATED_COPY_SKIP = M.KeySetFromWords [[
    hpPowerTextOverride barTextureOverride barTexture barBackgroundTexture barBgTexture
    frameBarShape slantedBarDirection powerSmoothFill powerChunkedFill
]]
-- Read through the same hlOverride gate (UF.ConfigScopedValue) but not part of the Bars scope reset set.
local GF_BARS_GATED_COPY_EXTRA = WL [[absorbBarTexture healAbsorbBarTexture]]
local GF_GRADIENT_OWNERSHIP_KEYS = WL [[gradientOverride gradientOverrideVersion gradientOverrideKeys]]
local function CopyGroupBarsGatedValues(srcConf, dstConf)
    local srcStyle = type(srcConf.barStyle) == "table" and srcConf.barStyle or nil
    if srcConf.hlOverride ~= true and not srcStyle then return end
    if srcStyle then dstConf.barStyle = DeepCopy(srcStyle) end
    for key in pairs(M.BarsScopeKeys) do
        if not GF_BARS_GATED_COPY_SKIP[key] and (srcConf.hlOverride == true or srcStyle and srcStyle[key] == true) then
            dstConf[key] = DeepCopy(srcConf[key])
        end
    end
    for i = 1, #GF_BARS_GATED_COPY_EXTRA do
        local key = GF_BARS_GATED_COPY_EXTRA[i]
        if srcConf.hlOverride == true or srcStyle and srcStyle[key] == true then
            dstConf[key] = DeepCopy(srcConf[key])
        end
    end
    if srcConf.hlOverride ~= true then return end
    for i = 1, #GF_GRADIENT_OWNERSHIP_KEYS do
        local key = GF_GRADIENT_OWNERSHIP_KEYS[i]
        dstConf[key] = DeepCopy(srcConf[key])
    end
    -- The gradient marks name every value the scope's gradient owns (power directions, gradient colours, ...):
    -- exactly those travel, whatever else the source stores.
    local owned = srcConf.gradientOverrideKeys
    if type(owned) ~= "table" then return end
    for key in pairs(owned) do
        if type(key) == "string" and not GF_COPY_EXCLUDE[key] then dstConf[key] = DeepCopy(srcConf[key]) end
    end
end
local function CopyGroupSettings(srcKind, dstKind, scopes)
    local srcConf = Conf(srcKind)
    local dstConf = Conf(dstKind)
    if not (srcConf and dstConf and srcKind and dstKind) or srcKind == dstKind then return false end
    scopes = (type(scopes) == "table") and scopes or NewGFCopyScopes()
    local retainedAuraStyle = scopes.auras and CaptureGroupAuraStyle(dstKind) or nil
    local retainedSpellStyle
    if scopes.features and not scopes.aurastyle then
        local gf = GF()
        if gf and type(gf.EnsureSpellIndicatorStyle) == "function" then gf.EnsureSpellIndicatorStyle(dstConf) end
        local current = type(dstConf.spellIndicators) == "table" and dstConf.spellIndicators or nil
        retainedSpellStyle = current and {
            iconZoom = DeepCopy(current.iconZoom),
            iconScale = DeepCopy(current.iconScale),
            style = DeepCopy(current.style),
        } or nil
        if retainedSpellStyle and type(retainedSpellStyle.style) == "table" then
            retainedSpellStyle.style.iconShape = nil
        end
    end
    local allowKeys, allowPrefixes, allowTables = {}, {}, {}
    for i = 1, #GF_COPY_CATEGORIES do
        local cat = GF_COPY_CATEGORIES[i]
        if scopes[cat.key] then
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
    for key, value in pairs(srcConf) do
        if not GF_COPY_EXCLUDE[key] and not GF_SHARED_COLOR_KEYS[key] then
            local copy = allowKeys[key] or allowTables[key]
            if (not copy) and type(key) == "string" then
                for i = 1, #allowPrefixes do
                    local prefix = allowPrefixes[i]
                    if key:sub(1, #prefix) == prefix then
                        copy = true
                        break
                    end
                end
            end
            if copy then dstConf[key] = DeepCopy(value) end
        end
    end
    if scopes.general then
        -- Nil means inherit; pairs(srcConf) cannot clear an old destination override.
        dstConf.frameBarShape = srcConf.frameBarShape
        dstConf.slantedBarDirection = srcConf.slantedBarDirection
        local gf = GF()
        local policy = gf and gf.BlessingPriorities
        if policy and (srcKind == "party" or srcKind == "raid") and (dstKind == "party" or dstKind == "raid") then
            for key in pairs(policy.Defaults) do dstConf[key] = srcConf[key] end
        end
    end
    if scopes.highlight then
        dstConf.targetIndicatorSize = srcConf.targetIndicatorSize
        dstConf.targetIndicatorLayer = srcConf.targetIndicatorLayer
        CopyGroupBarsGatedValues(srcConf, dstConf)
    end
    if scopes.health then
        dstConf.opacityEnabled = srcConf.opacityEnabled
        dstConf.powerBarTexture, dstConf.powerBarBgTexture = srcConf.powerBarTexture, srcConf.powerBarBgTexture
        -- Texture ownership as GF.ResolveBarTexture reads it: an explicit flag travels as is,
        -- a texture the source shows through Custom settings becomes explicit, and no flag
        -- stays no flag, so the destination's Bars page switch keeps governing its textures.
        local override = srcConf.barTextureOverride
        if override == nil and srcConf.hlOverride == true then override = true end
        dstConf.barTextureOverride = override
        -- Copy the effective texture choice without enabling unrelated highlight overrides.
        dstConf.barTexture = override and DeepCopy(srcConf.barTexture) or nil
        dstConf.barBackgroundTexture = override and DeepCopy(srcConf.barBackgroundTexture) or nil
        dstConf.barBgTexture = override and DeepCopy(srcConf.barBgTexture) or nil
    end
    if retainedSpellStyle and type(dstConf.spellIndicators) == "table" then
        dstConf.spellIndicators.iconZoom = retainedSpellStyle.iconZoom
        dstConf.spellIndicators.iconScale = retainedSpellStyle.iconScale
        dstConf.spellIndicators.style = retainedSpellStyle.style
    end
    if retainedAuraStyle then ApplyGroupAuraStyleSnapshot(dstKind, retainedAuraStyle) end
    if scopes.aurastyle then
        CopyGroupAuraStyle(srcKind, dstKind)
        CopyGroupSpellIndicatorStyle(srcKind, dstKind)
    end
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
    RaidManagerMode = RaidManagerMode, SetRaidManagerMode = SetRaidManagerMode,
    GF_COPY_CATEGORIES = GF_COPY_CATEGORIES, NewGFCopyScopes = NewGFCopyScopes, CopyGroupSettings = CopyGroupSettings,
    SyncLookToAllGroups = SyncLookToAllGroups,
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
    ScopeShortLabel = ScopeShortLabel,
}
