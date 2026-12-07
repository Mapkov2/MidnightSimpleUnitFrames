-- GroupIndicators: SpellControls responsibility.
local addonName, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.GroupIndicatorsParts
local C_Timer = Parts.C_Timer
local ControlMeta = Parts.ControlMeta
local CurrentAuraColor = Parts.CurrentAuraColor
local CurrentScope = Parts.CurrentScope
local CurrentSpellAura = Parts.CurrentSpellAura
local CurrentSpellConfig = Parts.CurrentSpellConfig
local CurrentSpellIsExternalDefensive = Parts.CurrentSpellIsExternalDefensive
local CurrentSpellMultiSpec = Parts.CurrentSpellMultiSpec
local CustomBuffSpellIDListText = Parts.CustomBuffSpellIDListText
local CustomBuffSpellIDs = Parts.CustomBuffSpellIDs
local EffectiveSpellSpec = Parts.EffectiveSpellSpec
local EnsureSpellDefaults = Parts.EnsureSpellDefaults
local ExternalAutoBlacklistActive = Parts.ExternalAutoBlacklistActive
local FRAME_EFFECT_TYPES = Parts.FRAME_EFFECT_TYPES
local FrameEffectConfig = Parts.FrameEffectConfig
local GP = Parts.GP
local ICON_EFFECT_TYPES = Parts.ICON_EFFECT_TYPES
local IsAllSpecsSpellSpec = Parts.IsAllSpecsSpellSpec
local IsCustomBuffEntry = Parts.IsCustomBuffEntry
local OnOffBadge = Parts.OnOffBadge
local OptionText = Parts.OptionText
local PLACED_INDICATOR_TYPES = Parts.PLACED_INDICATOR_TYPES
local PlacedConfig = Parts.PlacedConfig
local QueueSpellIndicators = Parts.QueueSpellIndicators
local RefreshGFPreview = Parts.RefreshGFPreview
local RegisterControl = Parts.RegisterControl
local ResolvePlacedSpellIndicatorControlVisibility = Parts.ResolvePlacedSpellIndicatorControlVisibility
local SPELL_GROWTH_VALUES = Parts.SPELL_GROWTH_VALUES
local SPELL_INDICATORS_121_PTR_DISABLED = Parts.SPELL_INDICATORS_121_PTR_DISABLED
local STATUS_ICON_ANCHORS = Parts.STATUS_ICON_ANCHORS
local Schema = Parts.Schema
local SetCurrentSpellAura = Parts.SetCurrentSpellAura
local SetManyEnabled = Parts.SetManyEnabled
local SetOptionEnabled = Parts.SetOptionEnabled
local SetOptionsEnabled = Parts.SetOptionsEnabled
local SetSectionBadgesAndStatus = Parts.SetSectionBadgesAndStatus
local SpellAuraValues = Parts.SpellAuraValues
local SpellIndicators = Parts.SpellIndicators
local SpellSpecValues = Parts.SpellSpecValues
local SpellTileGrid = Parts.SpellTileGrid
local SpellTrackedSpecValues = Parts.SpellTrackedSpecValues
local StepMeta = Parts.StepMeta
local T = Parts.T
local Tr = Parts.Tr
local TrackSectionRefresh = Parts.TrackSectionRefresh
local VT = Parts.VT
local W = Parts.W
local floor = Parts.floor
local max = Parts.max
local min = Parts.min
local UsesWeakenedSoulFilter = MSUF.GF.SpellIndicatorUsesWeakenedSoulFilter
local WEAKENED_SOUL_DUPLICATES_REASON = "The debuff filter workaround for Weakened Soul cannot hide duplicate icons."

local function CombatLocked()
    if type(M.IsConfigCombatLocked) == "function" then return M.IsConfigCombatLocked() == true end
    return (InCombatLockdown and InCombatLockdown()) or MSUF.PublicGlobals.MSUF_InCombat == true
end
local function RefreshPreviewOnly(scope)
    if CombatLocked() then return false end
    if type(RefreshGFPreview) == "function" then RefreshGFPreview(scope or CurrentScope(), { spellOnly = true }) end
    return true
end
-- iconScale is the slider the lifecycle hooks (nil when the editor only reads the declaration).
local function IconScaleLifecycle(iconScale)
    local pendingApply, pendingScope, releaseScheduled
    local function FlushRuntime()
        if not pendingApply then return end
        if CombatLocked() then
            releaseScheduled = nil
            return false
        end
        local scope = pendingScope or CurrentScope()
        pendingApply, pendingScope, releaseScheduled = nil, nil, nil
        QueueSpellIndicators(scope, "auras")
        return true
    end
    local function ScheduleRelease()
        if not pendingApply or releaseScheduled or CombatLocked() then return end
        releaseScheduled = true
        if C_Timer and type(C_Timer.After) == "function" then C_Timer.After(0, FlushRuntime) else FlushRuntime() end
    end
    return {
        get = function() return tonumber(SpellIndicators(CurrentScope()).iconScale) or 100 end,
        customSetReason = "Changes preview or editor selection state through its existing owner.", set = function(value)
            value = floor((tonumber(value) or 100) + 0.5)
            local scope = CurrentScope()
            if pendingApply and pendingScope ~= scope then FlushRuntime() end
            local si = SpellIndicators(scope)
            if si.iconScale == value then return end
            si.iconScale = value
            pendingApply = true
            pendingScope = scope
            if (iconScale and iconScale._msuf2SliderActive) == true or releaseScheduled then RefreshPreviewOnly(scope) else FlushRuntime() end
        end,
        default = 100,
        afterBind = function()
            iconScale:HookScript("OnMouseUp", ScheduleRelease)
            iconScale:HookScript("OnHide", FlushRuntime)
            iconScale:HookScript("OnShow", FlushRuntime)
        end,
    }
end

local function Style(kind)
    local si = SpellIndicators(kind or CurrentScope())
    if type(si.style) ~= "table" then si.style = {} end
    return si.style
end
local function StyleMeta(ctx, path, step)
    local meta = step and StepMeta(ctx, path, step) or ControlMeta(ctx, path)
    local suffix = path == "spell.icon_zoom" and "iconZoom"
        or (path == "spell.icon_scale" and "iconScale" or path:match("^spell%.style%.(.+)$"))
    if suffix then
        -- Scope changes refresh this page in place, so a key captured while
        -- building would become stale. The widget command resolves
        -- CurrentScope() at execution time, matching every other Group control.
        meta.searchSettingKeys = nil
        meta.searchSettingKeyPatterns = nil
    end
    return meta
end
-- The binder owner of the Spell Icon Style rows (a fresh table: the page adds its section refresh to it).
local function StyleOwner()
    return { config = Style, scope = CurrentScope, recordPath = "spellIndicators.style.",
        changed = function(scope) QueueSpellIndicators(scope, "auras") end,
        path = "spell.style.", meta = StyleMeta, stepMeta = StyleMeta, strictToggles = true, rawNumber = true }
end
-- The binder owners of the selected spell's records: its Show on Frame placement, its health bar highlight and the spell itself.
local SPELL_RECORDS = {
    placed = { config = PlacedConfig, recordPath = "spellIndicators.specs.{spec}.{spell}.placed.", path = "spell.placed." },
    frame = { config = FrameEffectConfig, recordPath = "spellIndicators.specs.{spec}.{spell}.frame.", path = "spell.frame." },
    selected = { config = CurrentSpellConfig, recordPath = "spellIndicators.specs.{spec}.{spell}.", path = "spell.selected." },
}
local function RecordOwner(which)
    local record = SPELL_RECORDS[which]
    return { config = record.config, scope = CurrentScope, recordPath = record.recordPath,
        companionWrites = { "gf_{scope}.spellIndicators.specs.{spec}" },
        changed = QueueSpellIndicators, path = record.path, meta = ControlMeta, stepMeta = StepMeta }
end
-- Opacity shows percent (kept as a fraction, 0.1 to 1); Swipe Direction shows a name and keeps a flag.
local function StyleAlphaGet() return floor(((tonumber(Style().alpha) or 1) * 100) + 0.5) end
local function StyleAlphaConvert(value) return min(1, max(0.1, (tonumber(value) or 100) / 100)) end
local function SwipeDirectionGet() return Style().cooldownSwipeReverse == true and "REVERSE" or "NORMAL" end
local function SwipeDirectionConvert(value) return value == "REVERSE" end
Parts.StyleAlphaGet, Parts.StyleAlphaConvert, Parts.SwipeDirectionGet, Parts.SwipeDirectionConvert =
    StyleAlphaGet, StyleAlphaConvert, SwipeDirectionGet, SwipeDirectionConvert
Parts.SpellStyle, Parts.SpellStyleOwner, Parts.SpellRecordOwner = Style, StyleOwner, RecordOwner
Parts.IconScaleLifecycle, Parts.RefreshSpellPreviewOnly = IconScaleLifecycle, RefreshPreviewOnly
Parts.WEAKENED_SOUL_DUPLICATES_REASON, Parts.UsesWeakenedSoulFilter = WEAKENED_SOUL_DUPLICATES_REASON, UsesWeakenedSoulFilter

GP.BuildSpellIndicatorStyleSection = function(ctx, b)
    local section = b:CollapsibleSection("si_style", "Spell Icon Style", 844, false)
    local leftX, leftW, rightX, rightW, innerW = Schema.Columns(section, ctx.width, 30, 28, 0.46, 240, 370, 240, 390)
    W.ControlCard(section, "Basics", nil, leftX - 14, -38, leftW + 28, 322)
    W.ControlCard(section, "Cooldown Text", nil, rightX - 14, -38, rightW + 28, 430)
    W.ControlCard(section, "Stack Count", nil, leftX - 14, -376, leftW + 28, 296)
    W.ControlCard(section, "Duration Bar", nil, rightX - 14, -484, rightW + 28, 312)
    local auraPage = M.AurasParts and M.AurasParts.AurasPage
    if auraPage then
        auraPage.BindAuraAnimation(ctx, section, leftX, -278, leftW, "spell.style.animate-new-icons",
            function() RefreshPreviewOnly(CurrentScope()) end)
    end

    local controls = {}
    local RefreshStyleState = M.RefreshProxy()
    local function Track(control)
        controls[#controls + 1] = control
        return control
    end
    local styleOwner = StyleOwner()
    local styleRows, styleControls = Schema.GroupRecordOptions(styleOwner), {}
    styleRows.beforeBind = Track

    local halfRight = max(100, floor((rightW - 12) / 2))
    local halfLeft = max(100, floor((leftW - 12) / 2))
    Schema.Build(ctx, section, {
        { "slider", "iconZoom", 100, { "Icon Zoom (%)", 100, 200, 1, leftW },
            { leftX, -72, leftW, "LEFT" }, path = "spell.icon_zoom", setting = Schema.GroupKeys("spellIndicators.iconZoom"), source = SpellIndicators },
        { "slider", "iconScale", 100, { "Icon Scale (%)", 20, 300, 1, leftW }, { leftX, -128, leftW, "LEFT" },
            path = "spell.icon_scale", setting = Schema.GroupKeys("spellIndicators.iconScale"), lifecycle = IconScaleLifecycle },
        { "slider", "alpha", 100, { "Opacity", 10, 100, 5, leftW }, { leftX, -184, leftW, "LEFT" },
            get = StyleAlphaGet, convert = StyleAlphaConvert },
        { "toggle", "showTooltip", true, { "Show Tooltip", leftX, -240, leftW },
            tip = { "Spell Icon tooltip", "Controls native Aura tooltips for Spell Icons only.", { hook = true } } },
        { "toggle", "showCooldownText", true, { "Show Cooldown Text", rightX, -72, rightW } },
        { "toggle", "showCooldownSwipe", true, { "Show Cooldown Swipe", rightX, -104, rightW } },
        { "slider", "cooldownSize", 8, { "Cooldown Font", 6, 24, 1, rightW }, { rightX, -148, rightW, "LEFT" } },
        { "dropdown", "cooldownAnchor", "CENTER", { "Cooldown Anchor", STATUS_ICON_ANCHORS, rightW }, { rightX, -204, rightW, "LEFT" } },
        { "slider", "cooldownX", 0, { "Cooldown X", -40, 40, 1, halfRight }, { rightX, -260, halfRight, "LEFT" } },
        { "slider", "cooldownY", 0, { "Cooldown Y", -40, 40, 1, halfRight }, { rightX + halfRight + 12, -260, halfRight, "LEFT" } },
        { "dropdown", "cooldownSwipeReverse", "NORMAL",
            { "Swipe Direction", VT("NORMAL", "Normal", "REVERSE", "Reverse"), rightW }, { rightX, -316, rightW, "LEFT" },
            get = SwipeDirectionGet, convert = SwipeDirectionConvert },
        { "slider", "cooldownDecimalSeconds", 3, { "Decimals below sec", 0, 30, 1, rightW }, { rightX, -372, rightW, "LEFT" },
            tip = { "Cooldown text format", "Below this value, remaining whole seconds may show one decimal place. Set 0 for whole seconds only.",
                { hook = true } } },
        { "toggle", "showStacks", true, { "Show Stack Count", leftX, -410, leftW } },
        { "slider", "stackSize", 10, { "Stack Font", 6, 24, 1, leftW }, { leftX, -452, leftW, "LEFT" } },
        { "dropdown", "stackAnchor", "BOTTOMRIGHT", { "Stack Anchor", STATUS_ICON_ANCHORS, leftW }, { leftX, -508, leftW, "LEFT" } },
        { "slider", "stackX", 0, { "Stack X", -40, 40, 1, halfLeft }, { leftX, -564, halfLeft, "LEFT" } },
        { "slider", "stackY", 0, { "Stack Y", -40, 40, 1, halfLeft }, { leftX + halfLeft + 12, -564, halfLeft, "LEFT" } },
        { "toggle", "showDurationBar", false, { "Show Duration Bar", rightX, -520, rightW } },
        { "slider", "durationBarHeight", 2, { "Height", 1, 16, 1, rightW }, { rightX, -562, rightW, "LEFT" } },
        { "dropdown", "durationBarDisplay", "BAR_ONLY", { "Display", VT("BAR_ONLY", "Bar Only", "OVERLAY", "Icon + Bar"), rightW },
            { rightX, -618, rightW, "LEFT" } },
        { "dropdown", "durationBarPosition", "BOTTOM", { "Position", VT("BOTTOM", "Bottom", "TOP", "Top"), halfRight },
            { rightX, -674, halfRight, "LEFT" } },
        { "dropdown", "durationBarDirection", "REMAINING", { "Fill Mode", VT("REMAINING", "Remaining", "ELAPSED", "Elapsed"), halfRight },
            { rightX + halfRight + 12, -674, halfRight, "LEFT" } },
    }, styleRows, styleControls)
    local swipeDirection = styleControls.cooldownSwipeReverse
    W.Text(section, M.Format("%s → %s", M.NavPath("auras3_buffs"), Tr("Icon Skin")),
        leftX, -814, innerW, T.colors.muted)

    RefreshStyleState = RefreshStyleState(function()
        local si = SpellIndicators(CurrentScope())
        local style = Style()
        local enabled = si.enabled == true
        SetOptionsEnabled(controls, enabled)
        SetManyEnabled(enabled and style.showCooldownText ~= false, styleControls.cooldownSize, styleControls.cooldownAnchor,
            styleControls.cooldownX, styleControls.cooldownY, styleControls.cooldownDecimalSeconds)
        SetOptionEnabled(swipeDirection, enabled and style.showCooldownSwipe ~= false)
        SetManyEnabled(enabled and style.showStacks ~= false, styleControls.stackSize, styleControls.stackAnchor,
            styleControls.stackX, styleControls.stackY)
        SetManyEnabled(enabled and style.showDurationBar == true, styleControls.durationBarHeight, styleControls.durationBarDisplay,
            styleControls.durationBarPosition, styleControls.durationBarDirection)
        local scope = CurrentScope()
        local scopeLabel = scope == "party" and "Party" or (scope == "mythicraid" and "Mythic Raid" or "Raid")
        SetSectionBadgesAndStatus(section, {
            { text = scopeLabel, kind = "info", important = true },
            { text = M.Format("Zoom %d%%", floor((tonumber(si.iconZoom) or 100) + 0.5)), kind = "info" },
            { text = "Buff Appearance", kind = "accent" },
            OnOffBadge(enabled, "Active", "Inactive"),
        })
    end)
    styleOwner.afterToggle = RefreshStyleState
    TrackSectionRefresh(ctx, section, RefreshStyleState)
end

-- The Spell Indicators section is assembled by SpellSection.Build from one stage
-- per card. Stages share one per-build `state` table and run in the order the
-- controls used to be created inline; state.RefreshState is a RefreshProxy, so
-- callbacks bound in earlier stages reach the refresh body wired last.
local SpellSection = {}
function SpellSection.Open(state, ctx, b, RefreshPage)
    local spells = b:CollapsibleSection("si", "Spell Indicators", 848, false)
    local siLeftX, siLeftW, siRightX, siRightW = Schema.Columns(spells, ctx.width, 30, 28, 0.46, 240, 370, 240, 390)
    state.spellSetCard = W.ControlCard(spells, "Choose Spells", nil, siLeftX - 14, -38, siLeftW + 28, 404)
    W.ControlCard(spells, "Edit Spell", nil, siRightX - 14, -38, siRightW + 28, 404)
    state.placedIndicatorCard = W.ControlCard(spells, "Show on Frame", nil, siLeftX - 14, -456, siLeftW + 28, 560)
    state.frameHighlightCard = W.ControlCard(spells, "Highlight Health Bar", nil, siRightX - 14, -456, siRightW + 28, 360)
    state.placedRows = Schema.GroupRecordOptions(RecordOwner("placed"))
    state.frameRows = Schema.GroupRecordOptions(RecordOwner("frame"))
    state.selectedRows = Schema.GroupRecordOptions(RecordOwner("selected"))
    state.RefreshState = M.RefreshProxy()
    function state.RequestControlRefresh(reason)
        if M.RequestRefresh then
            return M.RequestRefresh(ctx, reason or "gf-spell-indicators")
        elseif M.Refresh then
            return M.Refresh(ctx)
        end
        return RefreshPage()
    end
    state.b, state.RefreshPage, state.spells = b, RefreshPage, spells
    state.siLeftX, state.siLeftW, state.siRightX, state.siRightW = siLeftX, siLeftW, siRightX, siRightW
end
local function TrackedSpecCommand(RefreshSpellIndicatorState, RequestSpellControlRefresh)
    return {
    get = function()
        local cfg = SpellIndicators(CurrentScope())
        local specKey = CurrentSpellMultiSpec(CurrentScope())
        if IsAllSpecsSpellSpec(specKey) then return true end
        return cfg.spec == "multi" and specKey ~= "" and cfg.multiSpecs and cfg.multiSpecs[specKey] == true
    end,
    companionWrites = { "gf_{scope}.spellIndicators.multiSpecs", "gf_{scope}.spellIndicators.specs.{spec}" },
    write = { source = function()
        local cfg = SpellIndicators(CurrentScope())
        cfg.multiSpecs = cfg.multiSpecs or {}
        return cfg.multiSpecs
    end,
        resolve = function()
            return "gf_" .. CurrentScope() .. ".spellIndicators.multiSpecs." .. CurrentSpellMultiSpec(CurrentScope())
        end,
        accept = function()
            local key = CurrentSpellMultiSpec(CurrentScope())
            return key ~= "" and not IsAllSpecsSpellSpec(key)
        end,
        targetAvailable = function()
            local key = CurrentSpellMultiSpec(CurrentScope())
            return key ~= "" and not IsAllSpecsSpellSpec(key)
        end,
        convert = function(value) return value and true or nil end,
        after = function()
            QueueSpellIndicators(CurrentScope())
            RefreshGFPreview()
            RefreshSpellIndicatorState()
            RequestSpellControlRefresh("gf-spell-multi-track")
        end
    } --[[schema setter: J5.Spell.Tracked]]
    }
end
-- The typed commands of the Show spell indicators, Spec and multi-spec rows. The two functions are the page's own refreshes (the
-- section gates, the page's control refresh); the editor refreshes its rows itself and hands in functions that do nothing.
local function SpellCommands(RefreshSpellIndicatorState, RequestSpellControlRefresh)
    local function ChangedSpec(kind, reason)
        EnsureSpellDefaults(kind, EffectiveSpellSpec(kind))
        CurrentSpellAura(kind)
        QueueSpellIndicators(kind)
        RefreshGFPreview()
        RefreshSpellIndicatorState()
        RequestSpellControlRefresh(reason)
    end
    return {
        enabled = {
        get = function()
            if SPELL_INDICATORS_121_PTR_DISABLED then return false end
            return SpellIndicators(CurrentScope()).enabled == true
        end,
        customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
            writeTargets = Schema.Record({ "gf_{scope}.spellIndicators" }),
        set = function(value)
            if SPELL_INDICATORS_121_PTR_DISABLED then
                SpellIndicators(CurrentScope()).enabled = false
                QueueSpellIndicators(CurrentScope())
                RefreshSpellIndicatorState()
                return
            end
            SpellIndicators(CurrentScope()).enabled = value and true or false
            EnsureSpellDefaults(CurrentScope(), EffectiveSpellSpec(CurrentScope()))
            QueueSpellIndicators(CurrentScope())
            RefreshSpellIndicatorState()
        end,
        },
        spec = {
        get = function() return SpellIndicators(CurrentScope()).spec or "auto" end,
        customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
            writeTargets = Schema.Record({ "gf_{scope}.spellIndicators" }),
        set = function(value)
            local kind = CurrentScope()
            SpellIndicators(kind).spec = value or "auto"
            ChangedSpec(kind, "gf-spell-spec")
        end,
        },
        multiSpec = {
        get = function() return CurrentSpellMultiSpec(CurrentScope()) end,
        customSetReason = "Changes editor selection or input state rather than a fixed profile field.",
            writeTargets = Schema.Record({ "gf_{scope}.spellIndicators" }),
        set = function(value)
            local kind = CurrentScope()
            M.gfSpellMultiSpecSelection = M.gfSpellMultiSpecSelection or {}
            M.gfSpellMultiSpecSelection[kind] = value or ""
            ChangedSpec(kind, "gf-spell-multi-spec")
        end,
        },
        tracked = TrackedSpecCommand(RefreshSpellIndicatorState, RequestSpellControlRefresh),
    }
end
-- The record the selected spell's Layer slider edits: the spell's own, or the section's while no spell is selected.
local function SelectedSpellConfigTable()
    return CurrentSpellConfig(CurrentScope(), true) or SpellIndicators(CurrentScope())
end
Parts.SpellCommands, Parts.SelectedSpellConfigTable = SpellCommands, SelectedSpellConfigTable
-- Preview all spells: menu state of the shown group, read by the group preview. The page's button and the editor's row share it.
local function PreviewAllSpells()
    local previewAllState = M.gfPreviewAllSpecSpellIcons
    return type(previewAllState) == "table" and previewAllState[CurrentScope()] == true
end
local function SetPreviewAllSpells(enabled)
    if type(M.IsConfigCombatLocked) == "function" and M.IsConfigCombatLocked() then return false end
    if (InCombatLockdown and InCombatLockdown()) or MSUF.PublicGlobals.MSUF_InCombat == true then return false end
    M.gfPreviewAllSpecSpellIcons = M.gfPreviewAllSpecSpellIcons or {}
    M.gfPreviewAllSpecSpellIcons[CurrentScope()] = enabled == true or nil
    RefreshGFPreview()
    return true
end
Parts.PreviewAllSpells, Parts.SetPreviewAllSpells = PreviewAllSpells, SetPreviewAllSpells
--- Show spell indicators, Layer, Spec, Preview all spells, the multi-spec pair
--- and the spell tile grid.
function SpellSection.BuildSpecControls(state, ctx)
    local spells, siLeftX, siLeftW, siRightX, siRightW = state.spells, state.siLeftX, state.siLeftW, state.siRightX, state.siRightW
    local RefreshSpellIndicatorState, RequestSpellControlRefresh = state.RefreshState, state.RequestControlRefresh
    local commandRows = Schema.GroupCommands(SpellCommands(RefreshSpellIndicatorState, RequestSpellControlRefresh), ControlMeta, StepMeta)
    local specRows = Schema.Build(ctx, spells, {
        { "switch", "enabled", nil, { "Show spell indicators", siLeftX, -72, siLeftW },
            path = "spell.enabled", setting = Schema.GroupKeys("spellIndicators.enabled"),
            flagsBefore = { _msuf2GroupFrameGateAlwaysEnabled = true } },
        { "slider", "layer", 9, { "Layer (0-30)", 0, 30, 1, siRightW }, { siRightX, -72, siRightW, "LEFT" },
            path = "spell.selected.layer", setting = Schema.Record({
                "gf_{scope}.spellIndicators.specs.{spec}.{spell}.layer", "gf_{scope}.spellIndicators.layer" }),
            source = SelectedSpellConfigTable, bind = Schema.GroupNestedBinding },
        { "dropdown", "spec", nil, { "Spec", SpellSpecValues, siLeftW }, { siLeftX, -116, siLeftW, "LEFT" },
            path = "spell.spec", setting = Schema.GroupKeys("spellIndicators.spec") },
    }, commandRows)
    local siEnable, siLayer, specDrop = specRows.enabled, specRows.layer, specRows.spec
    local PreviewAllSpecIconsEnabled = PreviewAllSpells
    local previewAll = T.Button(spells, "Preview all spells", siLeftW, 28)
    if T.CenterButtonLabel then T.CenterButtonLabel(previewAll) end
    previewAll:SetPoint("TOPLEFT", spells, "TOPLEFT", siLeftX, -162)
    local function RefreshPreviewAllButton()
        local enabled = PreviewAllSpecIconsEnabled()
        if T.ApplyButtonRole then T.ApplyButtonRole(previewAll, enabled and "success" or "danger") end
        if previewAll.SetActive then previewAll:SetActive(true) end
    end
    local function SetPreviewAllSpecIcons(enabled)
        if not SetPreviewAllSpells(enabled) then return false end
        RefreshPreviewAllButton()
        RefreshSpellIndicatorState()
        return PreviewAllSpecIconsEnabled() == (enabled == true)
    end
    previewAll:SetScript("OnClick", function()
        SetPreviewAllSpecIcons(not PreviewAllSpecIconsEnabled())
    end)
    previewAll._msuf2CommandAction = {
        kind = "toggle",
        historyMode = "none",
        get = PreviewAllSpecIconsEnabled,
        set = SetPreviewAllSpecIcons,
    }
    RegisterControl(previewAll, ctx, "spell.preview_all", "Preview all spells", "button", "ephemeral")
    if M.AddTooltip then
        M.AddTooltip(previewAll, "Preview all spells",
            "On previews every enabled spell of every tracked spec, including spells that only draw a frame effect. Off previews only the selected spell.",
            { hook = true })
    end
    RefreshPreviewAllButton()
    -- The Edit Spell column stacks Layer, the multi-spec pair and Aura Spell IDs
    -- above Choose spell. The multi-spec pair only shows in multi-spec mode, but
    -- it keeps its own rows so it never covers the ID input.
    local allSpecsHint
    local function PrepareTrackHint()
        allSpecsHint = W.Text(spells, "Shared entries apply to every spec.", siRightX, -184, siRightW, T.colors.accent)
        if allSpecsHint.SetWordWrap then allSpecsHint:SetWordWrap(true) end
        allSpecsHint:Hide()
    end
    local multiRows = Schema.Build(ctx, spells, {
        { "dropdown", "multiSpec", nil, { "Multi-Spec Entry", function() return SpellTrackedSpecValues() end, siRightW },
            { siRightX, -130, siRightW, "LEFT" }, path = "spell.multi_spec.selector", classification = "ephemeral" },
        { "toggle", "tracked", nil, { "Track selected multi spec", siRightX, -184, siRightW },
            path = "spell.multi_spec.tracked", setting = Schema.Record({ "gf_{scope}.spellIndicators.multiSpecs.{selected}" }), beforeBind = PrepareTrackHint },
    }, commandRows)
    local multiSpecDrop, multiSpecEnabled = multiRows.multiSpec, multiRows.tracked
    state.spellGrid = SpellTileGrid.New(ctx, spells, siLeftX, -254, siLeftW, state.RefreshPage)
    state.siEnable, state.siLayer, state.specDrop, state.RefreshPreviewAllButton = siEnable, siLayer, specDrop, RefreshPreviewAllButton
    state.multiSpecDrop, state.multiSpecEnabled, state.allSpecsHint = multiSpecDrop, multiSpecEnabled, allSpecsHint
end
-- The read, write and policy functions of the selected-spell rows the editor specs share with this page.
local function SpellIDsText(value)
    local ids = CustomBuffSpellIDs(value)
    return ids and CustomBuffSpellIDListText(ids) or ""
end
local ONLY_MINE_SET = "Resolves the currently selected record or text slot at input time."
-- The first edit of Only show my casts materializes this spell's stock placement and frame effect.
local ONLY_MINE_COMPANIONS = {
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}._msufCustomOnlyOwnExplicit",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.enabled",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.type",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.anchor",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.x",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.y",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.size",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.frame.type",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.frame.color",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.frame.priority",
}
local function OnlyMineGet()
    local cfg = CurrentSpellConfig(CurrentScope(), false)
    if not cfg then return false end
    if cfg.custom == true and cfg._msufCustomOnlyOwnExplicit ~= true then return false end
    return cfg.onlyOwn ~= false
end
local function OnlyMineSet(value)
    local cfg = CurrentSpellConfig(CurrentScope(), true)
    if cfg then
        if cfg.custom == true then cfg._msufCustomOnlyOwnExplicit = true end
        cfg.onlyOwn = value and true or false
    end
    QueueSpellIndicators(CurrentScope())
end
local function AutoBlacklistGet()
    local kind = CurrentScope()
    local cfg, specKey, auraName = CurrentSpellConfig(kind, false)
    if UsesWeakenedSoulFilter(specKey, auraName, cfg) then return false end
    if CurrentSpellIsExternalDefensive(kind) and ExternalAutoBlacklistActive(kind) then return true end
    return cfg and cfg.autoBlacklist == true or false
end
local function AutoBlacklistAccept()
    local cfg, specKey, auraName = CurrentSpellConfig(CurrentScope(), false)
    return not UsesWeakenedSoulFilter(specKey, auraName, cfg)
end
-- What choosing a Display as shape or a health bar effect writes into a fresh record.
local function PlacedDefaults(placed)
    placed.type = placed.type or "icon"
    placed.anchor = placed.anchor or "TOPLEFT"
    placed.size = tonumber(placed.size) or 18
    placed.cooldownSize = tonumber(placed.cooldownSize) or 8
    placed.growth = placed.growth or "RIGHTDOWN"
    if placed.barSmoothFill == nil then placed.barSmoothFill = false end
    if placed.barShowTimer == nil then placed.barShowTimer = false end
    placed.barTimerAnchor = placed.barTimerAnchor or "CENTER"
    placed.barTimerX = tonumber(placed.barTimerX) or 0
    placed.barTimerY = tonumber(placed.barTimerY) or 0
    if placed.showCooldownSwipe == nil then placed.showCooldownSwipe = true end
end
local function FrameDefaults(frame)
    if not frame.color then
        local c = CurrentAuraColor(CurrentScope())
        frame.color = { c[1] or 1, c[2] or 1, c[3] or 1, 0.8 }
    end
    frame.priority = frame.priority or 5
    frame.layer = tonumber(frame.layer) or 0
    frame.strata = frame.strata or "AUTO"
end
-- The Selected Spell Color and Health bar highlight color shortcuts: the options W.AttachContextColorShortcut takes (the page adds
-- isRelevant and scopeTag, the editor opens them through its own button).
local function SpellColorOptions()
    return {
        title = "Selected Spell Color",
        note = "The selected spell color is shared by its bar, square, and icon glow.",
        tooltipTitle = "Selected Spell Color",
        tooltipText = "The selected spell color is shared by its bar, square, and icon glow.",
        historySource = "menu:group-spell-indicator-color",
        getTargets = function()
            local kind = CurrentScope()
            return {{
                label = "Selected Spell Color",
                getRGB = function()
                    local cfg = CurrentSpellConfig(kind, false)
                    local color = cfg and type(cfg.color) == "table" and cfg.color or CurrentAuraColor(kind)
                    return color[1] or 1, color[2] or 1, color[3] or 1
                end,
                setRGB = function(r, g, bcol)
                    local cfg = CurrentSpellConfig(kind, true)
                    if cfg then
                        local alpha = type(cfg.color) == "table" and cfg.color[4] or 1
                        cfg.color = { r, g, bcol, alpha }
                        QueueSpellIndicators(kind)
                    end
                end,
            }}
        end,
    }
end
local function FrameColorOptions()
    return {
        title = "Health bar highlight",
        tooltipTitle = "Health bar highlight",
        historySource = "menu:group-spell-frame-color",
        getTargets = function()
            local kind = CurrentScope()
            return {{
                label = "Health bar highlight",
                getRGB = function()
                    local frame = FrameEffectConfig(kind, false)
                    local color = frame and frame.color or CurrentAuraColor(kind)
                    return color[1] or 1, color[2] or 1, color[3] or 1
                end,
                setRGB = function(r, g, bcol)
                    local frame = FrameEffectConfig(kind, true)
                    if frame then
                        -- Same order as the Tint Alpha slider, which keeps both in step.
                        local alpha = frame.alpha or (frame.color and frame.color[4]) or 0.8
                        frame.color = { r, g, bcol, alpha }
                    end
                    QueueSpellIndicators(kind)
                end,
            }}
        end,
    }
end
-- The Tint Alpha slider shows percent, keeps a fraction, and moves the color's own alpha with it.
local function FrameAlphaGet()
    local frame = FrameEffectConfig(CurrentScope(), false)
    return floor(((frame and (frame.alpha or (frame.color and frame.color[4])) or 0.25) * 100) + 0.5)
end
local function FrameAlphaConvert(value) return (tonumber(value) or 25) / 100 end
local function FrameAlphaAfterWrite(frame, alpha) if frame.color then frame.color[4] = alpha end end
Parts.FrameAlphaGet, Parts.FrameAlphaConvert, Parts.FrameAlphaAfterWrite = FrameAlphaGet, FrameAlphaConvert, FrameAlphaAfterWrite
Parts.PlacedDefaults, Parts.FrameDefaults = PlacedDefaults, FrameDefaults
Parts.SpellColorOptions, Parts.FrameColorOptions = SpellColorOptions, FrameColorOptions
Parts.SpellIDsText, Parts.OnlyMineGet, Parts.OnlyMineSet, Parts.ONLY_MINE_COMPANIONS = SpellIDsText, OnlyMineGet, OnlyMineSet, ONLY_MINE_COMPANIONS
Parts.AutoBlacklistGet, Parts.AutoBlacklistAccept, Parts.ONLY_MINE_SET = AutoBlacklistGet, AutoBlacklistAccept, ONLY_MINE_SET

--- Edit Spell: Choose spell, Show this spell, Aura Spell IDs, Only show my
--- casts and Hide duplicate Buff icon.
function SpellSection.BuildSelectedSpell(state, ctx)
    local spells, siRightX, siRightW = state.spells, state.siRightX, state.siRightW
    local RefreshSpellIndicatorState, RequestSpellControlRefresh = state.RefreshState, state.RequestControlRefresh
    local rows = Schema.Build(ctx, spells, {
        { "dropdown", "aura", nil, { "Choose spell", function() return SpellAuraValues(CurrentScope()) end, siRightW },
            { siRightX, -282, siRightW, "LEFT" }, path = "spell.selected_aura", classification = "ephemeral",
            writeTargets = Schema.Record({ "gf_{scope}.spellIndicators.specs.{spec}" }),
            get = function() return CurrentSpellAura(CurrentScope()) end,
            customSetReason = "Changes preview or editor selection state through its existing owner.", set = function(value)
                SetCurrentSpellAura(CurrentScope(), value)
                RefreshGFPreview()
                RefreshSpellIndicatorState()
                RequestSpellControlRefresh("gf-spell-selection")
            end },
        { "switch", "enabled", true, { "Show this spell", siRightX, -342, siRightW } },
        { "textinput", "spells", "", { "Aura Spell IDs", siRightW }, { siRightX, -222, siRightW },
            path = "spell.selected.spell_ids", commitOnBlur = true, requireRecord = true, convert = SpellIDsText },
        { "toggle", "onlyOwn", true, { "Only show my casts", siRightX, -374, siRightW }, path = "spell.selected.only_mine",
            get = OnlyMineGet, customSetReason = ONLY_MINE_SET, companionWrites = ONLY_MINE_COMPANIONS, set = OnlyMineSet },
        { "toggle", "autoBlacklist", false, { "Hide duplicate Buff icon", siRightX, -406, siRightW },
            path = "spell.selected.auto_blacklist", uncheckedNil = true, get = AutoBlacklistGet, accept = AutoBlacklistAccept },
    }, state.selectedRows)
    local spellEnabled, customSpellIDs, onlyMine, autoBlacklist = rows.enabled, rows.spells, rows.onlyOwn, rows.autoBlacklist
    if M.AddTooltip then
        M.AddTooltip(autoBlacklist, "Hide duplicate Buff icon",
            "Hides this aura from the regular Buff icons while this spell indicator is enabled. External-defensive Spell Icons follow the active " ..
                "External Defensives container's Auto-blacklist from Buffs setting.",
            { hook = true, titleAsLine = true, labelHit = true,
                enabled = function(widget) return W.DisabledReasonText(widget) == nil end })
    end
    state.spellEnabled, state.customSpellIDs, state.onlyMine, state.autoBlacklist = spellEnabled, customSpellIDs, onlyMine, autoBlacklist
end
--- Shared color-history label for the selected spell.
function SpellSection.PrepareColorScopeTag(state)
    function state.ColorScopeTag()
        local kind = CurrentScope()
        return M.Format("%s: %s", GP.ScopeLabel(kind), tostring(CurrentSpellAura(kind) or ""))
    end
end
--- Show on Frame: Display as, its shape controls and the selected spell color.
function SpellSection.BuildPlacedCard(state, ctx)
    local siLeftX, siLeftW = state.siLeftX, state.siLeftW
    local RefreshSpellIndicatorState, RefreshPage = state.RefreshState, state.RefreshPage
    local placedType = Schema.Build(ctx, state.spells, {
        { "dropdown", "placed", "none", { "Display as", PLACED_INDICATOR_TYPES, siLeftW },
            { siLeftX, -492, siLeftW, "LEFT" }, subtype = true, path = "spell.selected.placed.type", defaults = PlacedDefaults, afterSet =
        -- Re-gate this section synchronously before the page-level refresh.
        -- A page reselect runs its refreshers behind the menu-data revision
        -- guard, and the surrounding history capture only bumps that revision
        -- after this setter returns. Without the direct call the controls of
        -- the previous shape stay as they were, so switching Icon to Square
        -- left Icon Effect visible until an unrelated interaction refreshed it.
        function()
            RefreshSpellIndicatorState()
            RefreshPage()
        end },
    }, state.selectedRows).placed
    local timerGap = 12
    local timerSliderW = floor((siLeftW - timerGap) * 0.5)
    local rows = Schema.Build(ctx, state.spells, {
        { "dropdown", "anchor", "TOPLEFT", { "Anchor", STATUS_ICON_ANCHORS, siLeftW }, { siLeftX, -546, siLeftW, "LEFT" } },
        { "slider", "size", 18, { "Size", 1, 48, 1, siLeftW }, { siLeftX, -600, siLeftW, "LEFT" } },
        { "slider", "barWidth", 42, { "Bar Width", 8, 120, 1, siLeftW }, { siLeftX, -654, siLeftW, "LEFT" } },
        { "dropdown", "growth", "RIGHTDOWN", { "Growth", SPELL_GROWTH_VALUES, siLeftW }, { siLeftX, -708, siLeftW, "LEFT" } },
        { "dropdown", "iconEffect", "none", { "Icon Effect", ICON_EFFECT_TYPES, siLeftW },
            { siLeftX, -762, siLeftW, "LEFT" }, afterSet = RefreshSpellIndicatorState },
        { "toggle", "barSmoothFill", false, { "Smooth fill", siLeftX, -762, siLeftW }, { siLeftX, -762, siLeftW, "LEFT" } },
        { "toggle", "barShowTimer", false, { "Show Timer Text", siLeftX, -802, siLeftW },
            { siLeftX, -802, siLeftW, "LEFT" }, afterSet = RefreshSpellIndicatorState },
        { "dropdown", "barTimerAnchor", "CENTER", { "Timer Anchor", STATUS_ICON_ANCHORS, siLeftW }, { siLeftX, -842, siLeftW, "LEFT" } },
        { "slider", "barTimerX", 0, { "Timer X", -100, 100, 1, timerSliderW }, { siLeftX, -896, timerSliderW, "LEFT" } },
        { "slider", "barTimerY", 0, { "Timer Y", -100, 100, 1, timerSliderW },
            { siLeftX + timerSliderW + timerGap, -896, timerSliderW, "LEFT" } },
    }, state.placedRows)
    local placedAnchor, placedSize, placedBarWidth, placedGrowth = rows.anchor, rows.size, rows.barWidth, rows.growth
    local placedIconEffect, placedBarSmoothFill, placedBarShowTimer = rows.iconEffect, rows.barSmoothFill, rows.barShowTimer
    local placedBarTimerAnchor, placedBarTimerX, placedBarTimerY = rows.barTimerAnchor, rows.barTimerX, rows.barTimerY
    state.placedColorRelevant = false
    local placedColor = SpellColorOptions()
    placedColor.scopeTag, placedColor.isRelevant = state.ColorScopeTag, function() return state.placedColorRelevant end
    state.placedColorShortcut = W.AttachContextColorShortcut(state.placedIndicatorCard, placedColor)
    RegisterControl(state.placedColorShortcut, ctx, "spell.selected.color", "Selected Spell Color", "button", "action")
    M.ControlSchema.SetSetting(state.placedColorShortcut, Schema.Record({ "gf_{scope}.spellIndicators.specs.{spec}.{spell}.color" }))
    local function RefreshPlacedControlVisibility(placed)
        local iconSelected, barSelected, barTimerSelected = ResolvePlacedSpellIndicatorControlVisibility(placed)
        if placedSize._msuf2Title then placedSize._msuf2Title:SetText(barSelected and "Height" or "Size") end
        W.SetControlShown(placedIconEffect, iconSelected)
        W.SetControlShown(placedBarSmoothFill, barSelected)
        W.SetControlShown(placedBarShowTimer, barSelected)
        W.SetControlShown(placedBarTimerAnchor, barTimerSelected)
        W.SetControlShown(placedBarTimerX, barTimerSelected)
        W.SetControlShown(placedBarTimerY, barTimerSelected)
        return iconSelected, barSelected, barTimerSelected
    end
    -- Dropdowns are visible when constructed. Apply the selected Display-as
    -- shape immediately so a skipped/late page refresh cannot expose controls
    -- from another shape, including after toggling Preview all spells.
    RefreshPlacedControlVisibility(PlacedConfig(CurrentScope(), false))
    if M.AddTooltip then
        M.AddTooltip(placedGrowth, "Growth",
            "For Bar, the first direction controls the fill: Right fills left-to-right; " ..
                "Left fills right-to-left. Up or Down remains the secondary layout direction.",
            { hook = true, titleAsLine = true })
        M.AddTooltip(placedBarSmoothFill, "Smooth fill",
            "Uses Blizzard's native StatusBar interpolation when an active aura duration is refreshed. The countdown itself remains C-side.",
            { hook = true, titleAsLine = true })
    end
    state.placedType, state.placedAnchor, state.placedSize, state.placedBarWidth = placedType, placedAnchor, placedSize, placedBarWidth
    state.placedGrowth, state.placedIconEffect, state.placedBarSmoothFill = placedGrowth, placedIconEffect, placedBarSmoothFill
    state.placedBarShowTimer, state.placedBarTimerAnchor = placedBarShowTimer, placedBarTimerAnchor
    state.placedBarTimerX, state.placedBarTimerY, state.timerGap, state.timerSliderW = placedBarTimerX, placedBarTimerY, timerGap, timerSliderW
    state.RefreshPlacedControlVisibility = RefreshPlacedControlVisibility
end
--- Highlight Health Bar: Effect, its color and the effect sliders.
function SpellSection.BuildFrameCard(state, ctx)
    local spells, siRightX, siRightW = state.spells, state.siRightX, state.siRightW
    state.frameType = Schema.Build(ctx, spells, {
        { "dropdown", "frame", "none", { "Effect", FRAME_EFFECT_TYPES, siRightW },
            { siRightX, -490, siRightW, "LEFT" }, subtype = true, path = "spell.selected.frame.type", defaults = FrameDefaults,
            afterSet = state.RefreshState },
    }, state.selectedRows).frame
    state.frameColorRelevant = false
    local frameColor = FrameColorOptions()
    frameColor.scopeTag, frameColor.isRelevant = state.ColorScopeTag, function() return state.frameColorRelevant end
    state.frameColorShortcut = W.AttachContextColorShortcut(state.frameHighlightCard, frameColor)
    RegisterControl(state.frameColorShortcut, ctx, "spell.frame.color", "Health bar highlight color", "button", "action")
    M.ControlSchema.SetSetting(state.frameColorShortcut, Schema.Record({ "gf_{scope}.spellIndicators.specs.{spec}.{spell}.frame.color" }))
    local rows = Schema.Build(ctx, spells, {
        { "slider", "priority", 5, { "Priority", 1, 10, 1, siRightW }, { siRightX, -544, siRightW, "LEFT" } },
        { "slider", "alpha", 25, { "Tint Alpha", 5, 100, 5, siRightW }, { siRightX, -598, siRightW, "LEFT" },
            get = FrameAlphaGet, convert = FrameAlphaConvert, afterWrite = FrameAlphaAfterWrite },
        { "slider", "thickness", 2, { "Border / Glow Thickness", 1, 8, 1, siRightW }, { siRightX, -652, siRightW, "LEFT" } },
        { "slider", "layer", 0, { "Effect Layer (0-30)", 0, 30, 1, siRightW }, { siRightX, -706, siRightW, "LEFT" } },
    }, state.frameRows)
    state.framePriority, state.frameAlpha, state.frameThickness, state.frameLayer = rows.priority, rows.alpha, rows.thickness, rows.layer
end
--- The spell grid grows by rows; the Show on Frame card and its controls move
--- down with it and the section grows to fit.
function SpellSection.RefreshGridLayout(state, rows)
    rows = max(3, tonumber(rows) or 3)
    if rows == state.spellGridLayoutRows then return end
    state.spellGridLayoutRows = rows
    local spells, spellGrid, siLeftX, siLeftW = state.spells, state.spellGrid, state.siLeftX, state.siLeftW
    local timerSliderW, timerGap = state.timerSliderW, state.timerGap
    local extra = (rows - 3) * (spellGrid.tileSize + spellGrid.gap)
    state.spellSetCard:SetHeight(404 + extra)
    state.placedIndicatorCard:ClearAllPoints()
    state.placedIndicatorCard:SetPoint("TOPLEFT", spells, "TOPLEFT", siLeftX - 14, -456 - extra)
    W.MoveWidget(state.placedType, spells, siLeftX, -492 - extra, siLeftW, "LEFT")
    W.MoveWidget(state.placedAnchor, spells, siLeftX, -546 - extra, siLeftW, "LEFT")
    W.MoveWidget(state.placedSize, spells, siLeftX, -600 - extra, siLeftW, "LEFT")
    W.MoveWidget(state.placedBarWidth, spells, siLeftX, -654 - extra, siLeftW, "LEFT")
    W.MoveWidget(state.placedGrowth, spells, siLeftX, -708 - extra, siLeftW, "LEFT")
    W.MoveWidget(state.placedIconEffect, spells, siLeftX, -762 - extra, siLeftW, "LEFT")
    W.MoveWidget(state.placedBarSmoothFill, spells, siLeftX, -762 - extra, siLeftW, "LEFT")
    W.MoveWidget(state.placedBarShowTimer, spells, siLeftX, -802 - extra, siLeftW, "LEFT")
    W.MoveWidget(state.placedBarTimerAnchor, spells, siLeftX, -842 - extra, siLeftW, "LEFT")
    W.MoveWidget(state.placedBarTimerX, spells, siLeftX, -896 - extra, timerSliderW, "LEFT")
    W.MoveWidget(state.placedBarTimerY, spells, siLeftX + timerSliderW + timerGap, -896 - extra, timerSliderW, "LEFT")
    local contentHeight = max(1040, 1020 + extra)
    local entry = spells._msuf2CollapsibleEntry
    if entry and entry.contentHeight ~= contentHeight then
        entry.contentHeight = contentHeight
        spells:SetHeight(contentHeight)
        entry.outer:SetHeight(entry.headerHeight + (entry.open and contentHeight or 0))
        state.b:RequestRelayoutCollapsibles()
    end
end
--- One refresh gates every control of the section from the selected scope,
--- spec and spell, and sets the section badges.
function SpellSection.Refresh(state)
    local kind = CurrentScope()
    if SPELL_INDICATORS_121_PTR_DISABLED and SpellIndicators(kind).enabled ~= false then
        SpellIndicators(kind).enabled = false
        QueueSpellIndicators(kind)
    end
    EnsureSpellDefaults(kind, EffectiveSpellSpec(kind))
    SpellSection.RefreshGridLayout(state, state.spellGrid:Refresh())
    local spellCfg = SpellIndicators(kind)
    local indicatorsOn = (not SPELL_INDICATORS_121_PTR_DISABLED) and spellCfg.enabled == true
    local multi = spellCfg.spec == "multi"
    local allSpecs = multi and IsAllSpecsSpellSpec(CurrentSpellMultiSpec(kind))
    if W.SetControlShown then
        W.SetControlShown(state.multiSpecDrop, multi)
        W.SetControlShown(state.multiSpecEnabled, multi and not allSpecs)
    else
        state.multiSpecDrop:SetShown(multi)
        state.multiSpecEnabled:SetShown(multi and not allSpecs)
    end
    state.allSpecsHint:SetShown(allSpecs == true)
    local placed = PlacedConfig(kind, false)
    local currentCfg, specKey, auraName = CurrentSpellConfig(kind, false)
    local hasSpell = indicatorsOn and specKey ~= nil and auraName ~= ""
    local weakenedSoulFilter = hasSpell and UsesWeakenedSoulFilter(specKey, auraName, currentCfg)
    local customSpell = hasSpell and IsCustomBuffEntry(auraName, currentCfg)
    local placedEnabled = hasSpell and placed and placed.type and placed.type ~= "none"
    local frame = FrameEffectConfig(kind, false)
    local frameKind = frame and frame.type or "none"
    local hasFrame = hasSpell and frameKind ~= "none"
    state.RefreshPreviewAllButton()
    local iconSelected, barSelected, barTimerSelected = state.RefreshPlacedControlVisibility(placed)
    local cdRelevant = placedEnabled and iconSelected
    local barRelevant = placedEnabled and barSelected
    SetOptionEnabled(state.siEnable, not SPELL_INDICATORS_121_PTR_DISABLED)
    SetManyEnabled(indicatorsOn, state.siLayer, state.specDrop)
    SetOptionEnabled(state.multiSpecDrop, indicatorsOn and multi)
    SetOptionEnabled(state.multiSpecEnabled, indicatorsOn and multi and not allSpecs and CurrentSpellMultiSpec(kind) ~= "")
    local externalBlacklistManaged = hasSpell
        and CurrentSpellIsExternalDefensive(kind)
        and ExternalAutoBlacklistActive(kind)
    SetManyEnabled(hasSpell, state.spellEnabled, state.onlyMine, state.placedType)
    W.SetControlDisabledReason(state.autoBlacklist, weakenedSoulFilter and Tr(WEAKENED_SOUL_DUPLICATES_REASON) or nil)
    SetOptionEnabled(state.autoBlacklist, hasSpell and not externalBlacklistManaged and not weakenedSoulFilter)
    SetOptionEnabled(state.customSpellIDs, customSpell)
    SetManyEnabled(placedEnabled, state.placedAnchor, state.placedSize, state.placedGrowth)
    SetOptionEnabled(state.placedBarWidth, barRelevant)
    state.placedColorRelevant = placedEnabled and true or false
    if state.placedColorShortcut then state.placedColorShortcut:_msuf2RefreshContextColorVisibility() end
    SetOptionEnabled(state.placedIconEffect, cdRelevant)
    SetManyEnabled(barRelevant, state.placedBarSmoothFill, state.placedBarShowTimer)
    SetManyEnabled(barRelevant and barTimerSelected,
        state.placedBarTimerAnchor, state.placedBarTimerX, state.placedBarTimerY)
    SetOptionEnabled(state.frameType, hasSpell)
    state.frameColorRelevant = hasFrame and true or false
    if state.frameColorShortcut then state.frameColorShortcut:_msuf2RefreshContextColorVisibility() end
    SetManyEnabled(hasFrame, state.framePriority, state.frameAlpha, state.frameThickness, state.frameLayer)
    local badges = {
        OnOffBadge(indicatorsOn, "Enabled", "Disabled"),
    }
    if SPELL_INDICATORS_121_PTR_DISABLED then badges[#badges + 1] = { text = "12.1 PTR", kind = "muted", important = true } end
    badges[#badges + 1] = { text = OptionText(SpellSpecValues, SpellIndicators(kind).spec or "auto", "Auto"), kind = indicatorsOn and "info" or "muted" }
    badges[#badges + 1] = { text = hasSpell and tostring(CurrentSpellAura(kind) or "") or "No spell", kind = hasSpell and "accent" or "muted" }
    SetSectionBadgesAndStatus(state.spells, badges)
end
function SpellSection.Build(ctx, b, RefreshPage)
    local state = {}
    SpellSection.Open(state, ctx, b, RefreshPage)
    SpellSection.BuildSpecControls(state, ctx)
    SpellSection.BuildSelectedSpell(state, ctx)
    SpellSection.PrepareColorScopeTag(state)
    SpellSection.BuildPlacedCard(state, ctx)
    SpellSection.BuildFrameCard(state, ctx)
    local refresh = state.RefreshState(function() SpellSection.Refresh(state) end)
    TrackSectionRefresh(ctx, state.spells, refresh)
    GP.BuildSpellIndicatorStyleSection(ctx, b)
end

GP.BuildSpellIndicatorsSection = SpellSection.Build

M.RegisterEditorSource("gf_indicators", { title = "MSUF Group Status & Indicators", version = 20 })
