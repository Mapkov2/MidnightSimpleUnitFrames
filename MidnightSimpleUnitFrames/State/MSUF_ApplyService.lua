local addonName, MSUF = ...
MSUF = MSUF or {}
local uiBridge
local function UI(name, ...)
    if uiBridge then return uiBridge(name, ...) end
end
local C_Timer = _G.C_Timer
local type = type
local tostring = tostring
local pairs = pairs
local next = next
local CreateFrame = _G.CreateFrame
local InCombatLockdown = _G.InCombatLockdown
local function KeySet(...)
    local out = {}
    for i = 1, select("#", ...) do
        out[select(i, ...)] = true
    end
    return out
end
local Apply = {}
MSUF.ApplyService = Apply
function Apply.AttachUI(bridge) uiBridge = bridge end
-- Moves at every announced write of a saved setting: a history step, an undo or redo, any apply request. A cache of
-- compiled settings compares it instead of the settings themselves (the menu's preview scene). A writer that changes a
-- saved setting with neither calls NoteWrite after the write.
Apply.writeSerial = 0
local function NoteWrite() Apply.writeSerial = Apply.writeSerial + 1 end
Apply.NoteWrite = NoteWrite
Apply.Domains = {
    TEXT = "text",
    POWER = "power",
    ALPHA = "alpha",
    FONTS = "fonts",
    BARS = "bars",
    BAR_GRADIENTS = "barGradients",
    BAR_OUTLINE = "barOutline",
    ROUNDED_BARS = "roundedBars",
    AGGRO_BORDER = "aggroBorder",
    GROUP_AGGRO_ROLE = "groupAggroRole",
    DISPEL_PURGE_BORDER = "dispelPurgeBorder",
    BOSS_TARGET_BORDER = "bossTargetBorder",
    HIGHLIGHT_PRIORITY = "highlightPriority",
    COLORS = "colors",
    MOUSEOVER_HIGHLIGHT = "mouseoverHighlight",
    CASTBAR = "castbar",
    CASTBAR_TEXTURES = "castbarTextures",
    DETACHED_POWER_BAR = "detachedPowerBar",
    CLASSPOWER = "classpower",
    CLASS_POWER_PLAYER_HP = "classPowerPlayerHP",
    ALT_MANA = "altMana",
    VISUAL = "visual",
    FRAMES = "frames",
    AURAS = "auras",
    APPLY_UNIT = "applyUnit",
}
local D = Apply.Domains
local pendingUnits = {}
local pendingOpts = {}
local pendingGeneral
local flushQueued = false
local pendingPreview
local pendingAlphaAll = false
local pendingAlphaUnits = {}
local pendingCastbar = false
local interruptSettingsSent = false
local pendingCastbarUnits = {}
local pendingClassPowerOpts
local bridgeInterruptApplied = false
local pendingCastbarSettingsSource
local pendingAuraScopes = {}
local pendingAuraAll = false
local pendingAuraReason
local pendingAuraVisuals = false
local pendingGroups = {}
local pendingGroupReason
local applyCombatDeferred = false
local applyCombatDeferFrame
local flushTimer
local FlushApply
local APPLY_FLUSH_DELAY = 0.04
local UNIT_KEYS = KeySet("player", "target", "targettarget", "focustarget", "focus", "pet", "pettarget", "boss", "arena")
local UNIT_AURA_SCOPES = KeySet("player", "pet", "target", "focus", "boss", "arena")
local CASTBAR_UNITS = KeySet("player", "target", "focus", "boss", "arena")
local function WipeTable(t)
    for k in pairs(t) do t[k] = nil end
end
local function InCombat()
    return InCombatLockdown and InCombatLockdown()
end
local function EnsureApplyCombatDeferFrame()
    if applyCombatDeferFrame or type(CreateFrame) ~= "function" then
        return applyCombatDeferFrame
    end
    applyCombatDeferFrame = CreateFrame("Frame")
    applyCombatDeferFrame:SetScript("OnEvent", function(self, event)
        if event ~= "PLAYER_REGEN_ENABLED" or InCombat() then return end
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        applyCombatDeferred = false
        if FlushApply then FlushApply() end
    end)
    return applyCombatDeferFrame
end
local function DeferApplyFlushUntilCombatEnds()
    applyCombatDeferred = true
    -- A running cast can outlast the menu. Publish its batched look without applying protected layouts.
    if pendingGeneral and pendingGeneral.interruptLook and not interruptSettingsSent then
        interruptSettingsSent = true
        MSUF.Castbars.KickReady.KickReady_NotifySettings(true)
    end
    local frame = EnsureApplyCombatDeferFrame()
    if frame then frame:RegisterEvent("PLAYER_REGEN_ENABLED") end
    return true
end
local function MergeScopeField(target, field, scope)
    if type(target) ~= "table" or not field then return end
    local value = tostring(scope or "")
    if value == "" then value = "*" end
    local current = target[field]
    if current == nil then
        target[field] = value
    elseif current ~= value then
        target[field] = "*"
    end
end
local function NormalizeApplyScope(scope)
    scope = tostring(scope or ""):lower()
    if scope == "" then return nil end
    return scope
end
local function IsGlobalApplyScope(scope)
    scope = NormalizeApplyScope(scope)
    return scope == nil or scope == "*" or scope == "shared" or scope == "global" or scope == "all"
end
function Apply.NormalizeUnit(unit)
    unit = (unit == "tot") and "targettarget" or unit
    unit = (unit == "focus_target" or unit == "focustargettarget") and "focustarget" or unit
    if not UNIT_KEYS[unit] then return nil end
    return unit
end
local function CoordinatedUnitFrameMask()
    local UF = MSUF and MSUF.UF
    local metadata = UF and UF.Metadata
    return metadata and metadata.coordinatedApplyMask or nil
end
local function ApplyUnitFrame(unit, applyMask)
    local UF = MSUF and MSUF.UF
    if UF and type(UF.Apply) == "function" then
        local result = UF.Apply(unit, applyMask)
        return result == true
    end
    return false
end
-- Config applies retain failed work for the next flush without scheduling a
-- self-retrying timer. Merge any newer request that arrived during the apply.
local function MergeFailedApplyOptions(target, source)
    if not target then return source end
    for key, value in pairs(source) do
        if key == "classpowerApplied" then
            if target[key] == nil or value == false then target[key] = value end
        elseif key == "fontScope" or key == "barsScope" or key == "powerScope" or key == "colorScope" then
            MergeScopeField(target, key, value)
        elseif target[key] == nil or value == true then
            target[key] = value
        end
    end
    return target
end
local function ApplyQueuedUnitFrames(unit, opt, applyMask, general)
    local notify = opt.notify ~= false
    if general then
        if opt.applyAll == false then return false end
        if opt.fullNotify ~= nil then notify = opt.fullNotify end
    elseif not notify and opt.applyUnit ~= true then
        return false
    end
    local applied
    if notify then
        local reason = opt.reason or (general and "MSUF2_GENERAL" or "MSUF2")
        applied = _G.MSUF_UFCore_NotifyConfigChanged(unit, true, true, reason, applyMask) ~= false
    else
        applied = ApplyUnitFrame(unit, applyMask)
    end
    if applied then return true end
    if general then
        pendingGeneral = MergeFailedApplyOptions(pendingGeneral, opt)
    else
        pendingUnits[unit] = true
        pendingOpts[unit] = MergeFailedApplyOptions(pendingOpts[unit], opt)
    end
    return false
end
local function ApplyAuraScope(scope, reason)
    return MSUF.MSUF_Auras3.MenuModel.Apply(scope, reason or "MSUF2_AURAS") ~= false
end
local UNIT_AURA_ELEMENTS = { "Auras" }
local function RefreshEditAuraPreview(a3, unit)
    if a3 and type(a3.RefreshEditPreview) == "function" then
        a3.RefreshEditPreview(unit)
        return true
    end
    return false
end
local function ApplyUnitAuras(unit, reason, configAlreadyApplied)
    reason = reason or "MSUF2_UNIT_AURAS"
    local a3 = MSUF and MSUF.MSUF_Auras3
    if a3 and type(a3.InvalidateUnitRuntimeConfig) == "function" then
        a3.InvalidateUnitRuntimeConfig(unit)
    end
    if configAlreadyApplied == true then
        return ApplyAuraScope(unit, reason)
    end
    MSUF.UF.RefreshElements(unit, UNIT_AURA_ELEMENTS, reason)
    RefreshEditAuraPreview(a3, unit)
    return true
end
local function BumpAuraNativeVisuals()
    local a3 = MSUF and MSUF.MSUF_Auras3
    if not a3 then return false end
    a3.InvalidateNativeVisualInputs()
    return true
end
local function QueueAuraScope(scope, reason, visuals)
    scope = NormalizeApplyScope(scope) or "shared"
    reason = reason or "MSUF2_AURAS"
    if IsGlobalApplyScope(scope) then
        pendingAuraAll = true
        WipeTable(pendingAuraScopes)
    else
        pendingAuraScopes[scope] = reason
    end
    pendingAuraReason = reason
    if visuals == true then
        pendingAuraVisuals = true
    end
    pendingPreview = reason
    return true
end
local function FlushPendingAuras()
    if pendingAuraAll ~= true and next(pendingAuraScopes) == nil then return false end
    local reason = pendingAuraReason or "MSUF2_AURAS"
    local did = false
    if pendingAuraVisuals == true then
        pendingAuraVisuals = false
        did = BumpAuraNativeVisuals() or did
    end
    if pendingAuraAll == true then
        pendingAuraAll = false
        WipeTable(pendingAuraScopes)
        did = ApplyAuraScope("shared", reason) or did
    else
        for scope, scopeReason in pairs(pendingAuraScopes) do
            pendingAuraScopes[scope] = nil
            did = ApplyAuraScope(scope, scopeReason or reason) or did
        end
    end
    pendingAuraReason = nil
    return did
end
local function NormalizeCastbarUnit(unit)
    unit = tostring(unit or "")
    if unit:match("^boss%d+$") then return "boss" end
    if unit:match("^arena%d+$") then return "arena" end
    if CASTBAR_UNITS[unit] == true then return unit end
    return nil
end
local function ApplyUnitCastbar(unit)
    unit = NormalizeCastbarUnit(unit)
    if not unit then return false end
    MSUF.PublicGlobals.MSUF_ApplyCastbarUnitAndSync(unit, true)
    return true
end
local function WantsClassPower(opts)
    return opts and (
        opts.classpower == true
        or opts.classPower == true
        or opts.classPowerPlayerHP == true
        or opts.detachedPowerBar == true
        or opts.altMana == true)
end
local function ClassPowerAlreadyApplied(opts)
    return opts and (opts.classpowerApplied == true or opts.classPowerApplied == true)
end
local function WantsFullClassPower(opts)
    return opts and (
        opts.classpower == true
        or opts.classPower == true
        or opts.altMana == true)
end
local function ClassPowerRuntimeOptions(opts)
    if opts and type(opts.classPowerRuntime) == "table" then
        return opts.classPowerRuntime
    end
    if opts and opts.detachedPowerBar == true and opts.classPowerFull ~= true then
        return { anchor = true, cdm = true, playerHP = true, syncNow = false }
    end
    if opts and opts.classPowerPlayerHP == true and opts.classPowerFull ~= true then
        return { playerHP = true }
    end
    return { full = true, cdm = true }
end
local function EnsurePendingClassPowerOpts()
    if type(pendingClassPowerOpts) ~= "table" then
        pendingClassPowerOpts = {}
    end
    return pendingClassPowerOpts
end
local function MergeClassPowerApplyOptions(target, opts)
    target = target or EnsurePendingClassPowerOpts()
    if type(opts) ~= "table" then
        target.full = true
        target.cdm = true
        return target
    end
    if opts.full == true or opts.structure == true or opts.layout == true then
        target.full = true
    end
    if opts.structure == true then target.structure = true end
    if opts.layout == true then target.layout = true end
    if opts.visuals == true then target.visuals = true end
    if opts.colors == true then target.colors = true end
    if opts.textures == true then target.textures = true end
    if opts.fonts == true then target.fonts = true end
    if opts.text == true then target.text = true end
    if opts.anchor == true then target.anchor = true end
    if opts.reanchor == true then target.reanchor = true end
    if opts.geometry == true then target.geometry = true end
    if opts.playerHP == true then target.playerHP = true end
    if opts.playerHPTextures == true then target.playerHPTextures = true end
    if opts.cdm == true then target.cdm = true end
    if opts.width == true then target.width = true end
    if opts.events == true then target.events = true end
    if opts.syncNow == false then target.syncNow = false end
    return target
end
local function FlushPendingClassPower()
    local opts = pendingClassPowerOpts
    if type(opts) ~= "table" then return false end
    pendingClassPowerOpts = nil
    _G.MSUF_ClassPower_Apply(opts)
    return true
end
local function ApplyPowerLayoutForUnit(unit)
    if unit then
        _G.MSUF_ApplyPowerBarEmbedLayout_ForUnitKey(unit, true)
    else
        MSUF.PublicGlobals.MSUF_ApplyPowerBarEmbedLayout_All()
    end
    return true
end
local function ApplyDetachedPowerBarRuntime(unit, refreshTextures)
    unit = Apply.NormalizeUnit(unit) or "player"
    local did = false
    if refreshTextures ~= false and unit == "player" then
        MSUF.PublicGlobals.MSUF_DetachedPowerBar_RefreshTextures()
did = true
    end
    did = ApplyPowerLayoutForUnit(unit) or did
    return did
end
function Apply.PublishInterruptSettings(current)
    -- Mark only work already queued. A new request from a subscriber needs its own notification.
    interruptSettingsSent = pendingCastbar
    bridgeInterruptApplied = pendingCastbarSettingsSource ~= nil
    MSUF.Castbars.KickReady.KickReady_RefreshAll(current)
end
local function RefreshTargetedGeneral(reason, opt, alphaDeferred)
    opt = opt or {}
    local textScope = Apply.NormalizeUnit(opt.fontScope or opt.textScope or opt.scope)
    local powerScope = Apply.NormalizeUnit(opt.powerScope or opt.barsScope or opt.scope)
    local alphaScope = Apply.NormalizeUnit(opt.alphaScope or opt.scope)
    local textish, powerish, alphaish = opt.text == true, opt.power == true, opt.alpha == true
    local detachedPowerish = opt.detachedPowerBar == true
    if detachedPowerish then powerish = true end
    local classpowerish = WantsClassPower(opt)
    local did = false
    if textish then
        if textScope then
            MSUF.PublicGlobals.MSUF_ForceTextLayoutForUnitKey(textScope)
did = true
        else
            MSUF.PublicGlobals.MSUF_ForceTextLayoutForUnitKey()
did = true
        end
    end
    if powerish then
        if detachedPowerish then
            did = ApplyDetachedPowerBarRuntime(powerScope or "player", true) or did
        elseif powerScope then
            did = ApplyPowerLayoutForUnit(powerScope) or did
        else
            did = ApplyPowerLayoutForUnit(nil) or did
        end
    end
    if alphaish and alphaDeferred ~= true then
        if alphaScope then
            MSUF.PublicGlobals.MSUF_RefreshAllUnitAlphas(alphaScope)
did = true
        else
            MSUF.PublicGlobals.MSUF_RefreshAllUnitAlphas()
did = true
        end
    end
    if classpowerish and not ClassPowerAlreadyApplied(opt) then
        _G.MSUF_ClassPower_Apply(ClassPowerRuntimeOptions(opt))
did = true
    end
    if opt.visual == true or opt.frames == true then
        MSUF.PublicGlobals.MSUF_RefreshAllFrames()
        return true, true
    end
    return did or textish or powerish or alphaish or classpowerish or detachedPowerish or false, false
end
local function WantsBarRuntime(opts)
    return opts and (
        opts.bars == true
        or opts.barGradients == true
        or opts.barOutline == true
        or opts.roundedBars == true
        or opts.aggroBorder == true
        or opts.groupAggroRole == true
        or opts.dispelPurgeBorder == true
        or opts.bossTargetBorder == true
        or opts.highlightPriority == true)
end
-- The live elements write "no unit" over an open sample, so every apply ends by painting it again.
local function RefreshActiveOpponentPreviews(reason)
    local globals = MSUF.PublicGlobals
    local editMode = _G.MSUF_UnitEditModeActive == true
    if globals.MSUF2_BossUnitframePreviewActive == true then
        globals.MSUF_ApplyBossUnitframePreviewState(true, reason or "MSUF2_BOSS_PREVIEW")
    elseif editMode and (globals.MSUF_BossTestMode == true or globals.MSUF_PreviewTestMode == true) then
        globals.MSUF_SyncBossUnitframePreviewWithUnitEdit()
    end
    if globals.MSUF2_ArenaUnitframePreviewActive == true then
        globals.MSUF_ApplyArenaUnitframePreviewState(true, reason or "MSUF2_ARENA_PREVIEW")
    elseif editMode and (globals.MSUF_ArenaTestMode == true or globals.MSUF_PreviewTestMode == true) then
        globals.MSUF_SyncArenaUnitframePreviewWithUnitEdit()
    end
    if editMode then MSUF.PreviewAnimation.RepaintUnitSamples() end
end
local MaskHas = MSUF.PublicGlobals.MSUF_UF_MaskHas
local function AddDirty(mask, flag)
    if not flag then return mask or 0 end
    mask = tonumber(mask) or 0
    flag = tonumber(flag) or 0
    if flag <= 0 or MaskHas(mask, flag) then return mask end
    return mask + flag
end
local function GroupKindsForScope(scope)
    scope = NormalizeApplyScope(scope)
    if scope == "gf_party" or scope == "party" then return "party" end
    if scope == "gf_raid" or scope == "raid" then return "raid", "mythicraid" end
    if scope == "gf_mythicraid" or scope == "mythicraid" then return "mythicraid" end
    if scope == "gf_priority" or scope == "priority" then return "priority" end
    return nil
end
local function GroupKindForApplyScope(scope)
    scope = NormalizeApplyScope(scope)
    if scope == "gf_party" or scope == "party" then return "party" end
    if scope == "gf_raid" or scope == "raid" then return "raid" end
    if scope == "gf_mythicraid" or scope == "mythicraid" then return "mythicraid" end
    if scope == "gf_priority" or scope == "priority" then return "priority" end
    if scope == "group" or scope == "groups" then return "*" end
    if IsGlobalApplyScope(scope) then return "*" end
    return nil
end
local function GroupDirtyForMode(gf, mode)
    if type(gf) ~= "table" then return nil end
    mode = tostring(mode or "visual")
    if mode == "geometry" then
        local dirty = AddDirty(nil, gf.DIRTY_GEOMETRY)
        dirty = AddDirty(dirty, gf.DIRTY_LAYOUT)
        return dirty ~= 0 and dirty or gf.DIRTY_VISUAL
    end
    if mode == "config" then return gf.DIRTY_CONFIG or gf.DIRTY_ALL end
    if mode == "auras" then return gf.DIRTY_AURAS end
    if mode == "fonts" or mode == "font" then return gf.DIRTY_FONT end
    if mode == "border" or mode == "borders" then return gf.DIRTY_BORDER end
    if mode == "aggro" then return gf.DIRTY_AGGRO or gf.DIRTY_COLOR end
    if mode == "colors" or mode == "color" then return gf.DIRTY_COLOR end
    return gf.DIRTY_VISUAL
end
local GROUP_DIRTY_MERGE_BITS = {
    "DIRTY_VISUAL", "DIRTY_FONT", "DIRTY_COLOR", "DIRTY_BORDER", "DIRTY_GEOMETRY",
    "DIRTY_LAYOUT", "DIRTY_AURAS", "DIRTY_UNIT_BINDING", "DIRTY_CONFIG", "DIRTY_AGGRO",
}
local function MergeGroupDirty(gf, current, incoming, skipConfig)
    if not current then return incoming end
    if not incoming then return current end
    if current == true or incoming == true then return true end
    if gf then
        if current == gf.DIRTY_ALL or incoming == gf.DIRTY_ALL then return gf.DIRTY_ALL end
        if current == gf.DIRTY_CONFIG or incoming == gf.DIRTY_CONFIG then return gf.DIRTY_CONFIG end
    end
    if type(current) ~= "number" or type(incoming) ~= "number" then return incoming end
    local out = current
    if gf then
        for i = 1, #GROUP_DIRTY_MERGE_BITS do
            local name = GROUP_DIRTY_MERGE_BITS[i]
            if not (skipConfig and name == "DIRTY_CONFIG") then
                local bit = gf[name]
                out = AddDirty(out, MaskHas(incoming, bit) and bit or nil)
            end
        end
    end
    return out
end
Apply.MergeGroupDirty = MergeGroupDirty
Apply.AddDirty = AddDirty
local function RefreshGroupPreview(kind, reason, dirtyMask)
    if InCombatLockdown and InCombatLockdown() then return end
    if kind == "priority" then return end
    local gf = MSUF and MSUF.GF
    local opts = { reason = reason or "MSUF2_GROUP", dirtyMask = dirtyMask }
    if gf and type(gf.RefreshPreviewLayout) == "function" then
        gf.RefreshPreviewLayout(kind, opts)
    else
        MSUF.PublicGlobals.MSUF_GF_RefreshPreviewLayout(kind, opts)
    end
    UI("RefreshGFNativePreviews", reason or "MSUF2_GROUP")
end
local function ApplyPriorityRecord(gf, reason)
    if type(gf) ~= "table" then return false end
    if type(gf.RequestPriorityApply) == "function" then
        gf.RequestPriorityApply(gf, reason or "MSUF2_PRIORITY")
        return true
    end
    if InCombatLockdown and InCombatLockdown() and type(gf.DeferGroupRuntime) == "function" then
        gf.DeferGroupRuntime("layout", "priority")
        return true
    end
    if type(gf.RefreshPriorityFrames) == "function" then
        gf.RefreshPriorityFrames(reason or "MSUF2_PRIORITY")
        return true
    end
    if type(gf.RefreshGeometry) == "function" then
        gf.RefreshGeometry("priority")
        return true
    end
    return false
end
local function FinishGroupRecord(gf, rec, kind, reason, did)
    if rec and rec.requestAuraRefresh and gf and type(gf.RequestAuraRefresh) == "function" then
        gf.RequestAuraRefresh(kind)
        did = true
    end
    RefreshGroupPreview(kind, reason, rec and rec.dirtyMask or nil)
    return did
end
local function ApplyGroupRecord(kindKey, rec, reason)
    local gf = MSUF and MSUF.GF
    if not rec then return false end
    local kind = kindKey ~= "*" and kindKey or nil
    if kind == "priority" then
        return ApplyPriorityRecord(gf, reason)
    end
    local dirty = rec.dirtyMask
    local did = false
    if rec.invalidateConfCache then
        if gf and type(gf.InvalidateConfCache) == "function" then
            gf.InvalidateConfCache()
            did = true
        else
            MSUF.PublicGlobals.MSUF_GF_InvalidateConfCache()
did = true
        end
    end
    if not gf then
        local refreshAll, refreshVisuals = MSUF.Optional("MSUF_GF_RefreshAll"), MSUF.Optional("MSUF_GF_RefreshVisuals")
        if rec.rebuild and refreshAll then
            refreshAll()
did = true
        elseif dirty and refreshVisuals then
            refreshVisuals(kind, dirty)
did = true
        end
        return FinishGroupRecord(nil, rec, kind, reason, did)
    end
    if _G.InCombatLockdown and _G.InCombatLockdown() then
        if rec.rebuild and type(gf.DeferGroupRuntime) == "function" then
            gf.DeferGroupRuntime("rebuild", kind, dirty)
            did = true
        elseif rec.rebuild and type(gf.Rebuild) == "function" then
            gf.Rebuild(kind)
            did = true
        elseif rec.geometry and type(gf.DeferGroupRuntime) == "function" then
            gf.DeferGroupRuntime("layout", kind, dirty)
            did = true
        elseif dirty and type(gf.DeferGroupRuntime) == "function" then
            gf.DeferGroupRuntime("refresh", kind, dirty)
            did = true
        end
        return FinishGroupRecord(gf, rec, kind, reason, did)
    end
    if rec.rebuild then
        if type(gf.Rebuild) == "function" then
            gf.Rebuild(kind)
            did = true
        elseif kind == nil and type(gf.RebuildAll) == "function" then
            gf.RebuildAll()
            did = true
        else
            if type(gf.RefreshGeometry) == "function" then
                gf.RefreshGeometry(kind)
                did = true
            end
            if type(gf.RefreshUnitBindings) == "function" then
                gf.RefreshUnitBindings(kind)
                did = true
            end
            if type(gf.RefreshVisuals) == "function" then
                gf.RefreshVisuals(kind, gf.DIRTY_ALL or dirty)
                did = true
            end
        end
        return FinishGroupRecord(gf, rec, kind, reason, did)
    end
    if rec.geometry and type(gf.RefreshGeometry) == "function" then
        gf.RefreshGeometry(kind)
        did = true
    end
    if dirty and type(gf.RefreshVisuals) == "function" then
        gf.RefreshVisuals(kind, dirty)
        did = true
    end
    return FinishGroupRecord(gf, rec, kind, reason, did)
end
local function QueueGroupKey(scope)
    local normalized = NormalizeApplyScope(scope)
    local key = GroupKindForApplyScope(normalized)
    if key then return key end
    if normalized == nil or normalized == "" then return "*" end
    return "party"
end
local function QueueGroup(scope, mode, reason)
    local key = QueueGroupKey(scope)
    local rec = pendingGroups[key]
    if not rec then
        rec = {}
        pendingGroups[key] = rec
    end
    mode = tostring(mode or "visual")
    local gf = MSUF and MSUF.GF
    if mode == "reset" then
        rec.invalidateConfCache = true
        rec.requestAuraRefresh = true
        rec.rebuild = true
        rec.dirtyMask = MergeGroupDirty(gf, rec.dirtyMask, gf and gf.DIRTY_ALL or true)
    elseif mode == "rebuild" then
        rec.rebuild = true
        rec.dirtyMask = MergeGroupDirty(gf, rec.dirtyMask, gf and gf.DIRTY_ALL or true)
    else
        if mode == "geometry" then rec.geometry = true end
        rec.dirtyMask = MergeGroupDirty(gf, rec.dirtyMask, GroupDirtyForMode(gf, mode))
    end
    pendingGroupReason = reason or pendingGroupReason or "MSUF2_GROUP"
    pendingPreview = reason or pendingPreview or "MSUF2_GROUP"
end
local function QueueGroupDirtyMask(scope, dirtyMask, reason)
    if not dirtyMask then return QueueGroup(scope, "visual", reason) end
    local key = QueueGroupKey(scope)
    local rec = pendingGroups[key]
    if not rec then
        rec = {}
        pendingGroups[key] = rec
    end
    local gf = MSUF and MSUF.GF
    rec.dirtyMask = MergeGroupDirty(gf, rec.dirtyMask, dirtyMask)
    pendingGroupReason = reason or pendingGroupReason or "MSUF2_GROUP"
    pendingPreview = reason or pendingPreview or "MSUF2_GROUP"
end
local function FlushPendingGroups()
    if next(pendingGroups) == nil then return false end
    local reason = pendingGroupReason or "MSUF2_GROUP"
    pendingGroupReason = nil
    local did = false
    for key, rec in pairs(pendingGroups) do
        pendingGroups[key] = nil
        did = ApplyGroupRecord(key, rec, reason) or did
    end
    return did
end
local function RefreshGroupScope(scope, refresh, mask)
    local kindA, kindB = GroupKindsForScope(scope)
    if not kindA and not IsGlobalApplyScope(scope) then return false end
    refresh(kindA, mask)
    if kindB then refresh(kindB, mask) end
    return true
end
local function RefreshGroupFonts(scope)
    return RefreshGroupScope(scope, MSUF.GF.RefreshFonts)
end
local function RefreshGroupBarVisuals(mask, scope)
    return RefreshGroupScope(scope, MSUF.GF.RefreshVisuals, mask or MSUF.GF.DIRTY_VISUAL)
end
local function RefreshGroupColors(scope)
    return RefreshGroupScope(scope, MSUF.GF.RefreshColors)
end
local function PushVisualUpdates()
    local api = MSUF and MSUF._colorsAPI
    if api and type(api.PushVisualUpdates) == "function" then
        api.PushVisualUpdates()
        return true
    end
    return false
end
local function ApplyFontRuntime(opt, unitFramesApplied, castbarRefreshPending, classPowerRefreshPending)
    local scope = opt and opt.fontScope
    if scope == "nameplates" then
        MSUF.SuiteLink.ApplyFonts(true)
        return
    end
    local globalScope = IsGlobalApplyScope(scope)
    local kindA = GroupKindsForScope(scope)
    local unitScope = (not globalScope and not kindA) and NormalizeApplyScope(scope) or nil
    if globalScope then
        MSUF.PublicGlobals.MSUF_UpdateAllFonts_Immediate(nil, unitFramesApplied == true, castbarRefreshPending == true, classPowerRefreshPending == true)
    elseif unitScope then
        MSUF.PublicGlobals.MSUF_UpdateAllFonts_Immediate(unitScope, unitFramesApplied == true, castbarRefreshPending == true, classPowerRefreshPending == true)
    end
    if unitFramesApplied ~= true and not (opt and opt.colors) then
        if globalScope then
            MSUF.PublicGlobals.MSUF_RefreshAllIdentityColors()
            MSUF.PublicGlobals.MSUF_RefreshAllPowerTextColors()
        elseif unitScope then
            MSUF.PublicGlobals.MSUF_RefreshAllIdentityColors(unitScope)
            MSUF.PublicGlobals.MSUF_RefreshAllPowerTextColors(unitScope)
        end
    end
    -- The target frame draws the Target of Target's name inline.
    if unitScope == "targettarget" and MSUF_DB.targettarget.showToTInTargetName == true then
        MSUF.PublicGlobals.MSUF_ForceTextLayoutForUnitKey("target")
    end
    -- The global runtime already refreshed every group before Auras3 copied the name fonts.
    if kindA then RefreshGroupFonts(scope) end
end
local function ApplyBarRuntime(opt, unitFramesApplied, castbarRefreshPending)
    local scope = opt and opt.barsScope
    local globalScope = IsGlobalApplyScope(scope)
    local kindA = GroupKindsForScope(scope)
    local groupOnly = kindA ~= nil
    local unitScope = (not globalScope and not kindA) and NormalizeApplyScope(scope) or nil
    local wantsTextureRuntime = opt and opt.bars == true
    local borderDirty = (MSUF and MSUF.GF and MSUF.GF.DIRTY_BORDER) or 0x10
    local aggroDirty = (MSUF and MSUF.GF and (MSUF.GF.DIRTY_AGGRO or MSUF.GF.DIRTY_COLOR)) or 0x08
    local didOutlineRefresh = false
    local needsGroupBorderRefresh = false
    local needsGroupAggroRefresh = false
    local castbarTexturesApplied = false
    if wantsTextureRuntime then
        local selectedValue1
        if not (globalScope) then selectedValue1 = (unitScope or scope) end
        local textureScope = selectedValue1
        local skipCastbars = castbarRefreshPending == true
        MSUF.PublicGlobals.MSUF_UpdateAllBarTextures_Immediate(textureScope, unitFramesApplied == true, skipCastbars)
        castbarTexturesApplied = globalScope and not skipCastbars
    end
    if opt and opt.barGradients == true then
        MSUF.PublicGlobals.MSUF_UpdateAllBarGradients(scope, unitFramesApplied == true)
    end
    if opt and opt.barOutline == true then
        if not groupOnly and unitFramesApplied ~= true then
            MSUF.PublicGlobals.MSUF_ApplyBarOutlineThickness_All(unitScope)
        end
        needsGroupBorderRefresh = not (wantsTextureRuntime and globalScope)
        didOutlineRefresh = true
    end
    if opt and opt.highlightPriority == true then
        if not groupOnly and unitFramesApplied ~= true then
            local UF = MSUF and MSUF.UF
            if UF and type(UF.RefreshBorders) == "function" then
                UF.RefreshBorders(unitScope)
            else
                MSUF.PublicGlobals.MSUF_ApplyBarOutlineThickness_All(unitScope)
            end
        end
        needsGroupBorderRefresh = true
        didOutlineRefresh = true
    end
    if opt and opt.roundedBars == true then
        MSUF.PublicGlobals.MSUF_ApplyRoundedUnitframes()
        RefreshGroupBarVisuals(nil, scope)
        MSUF.PublicGlobals.MSUF_GF_RefreshPreviewLayout("party")
        MSUF.PublicGlobals.MSUF_GF_RefreshPreviewLayout("raid")
        MSUF.PublicGlobals.MSUF_GF_RefreshPreviewLayout("mythicraid")
        MSUF.PublicGlobals.MSUF_GF_RefreshPreviewBox()
    end
    if opt and opt.aggroBorder == true then
        if not groupOnly and unitFramesApplied ~= true and not didOutlineRefresh then
            MSUF.PublicGlobals.MSUF_ApplyBarOutlineThickness_All(unitScope)
        end
        needsGroupBorderRefresh = true
        didOutlineRefresh = true
    end
    if opt and opt.groupAggroRole == true then
        needsGroupAggroRefresh = true
    end
    if opt and opt.dispelPurgeBorder == true then
        if not groupOnly and unitFramesApplied ~= true and not didOutlineRefresh then
            MSUF.PublicGlobals.MSUF_ApplyBarOutlineThickness_All(unitScope)
        end
        if not groupOnly then
            MSUF.PublicGlobals.MSUF_RefreshUnitDispelOverlays()
        end
        needsGroupBorderRefresh = true
        didOutlineRefresh = true
    end
    if opt and opt.bossTargetBorder == true and not groupOnly then
        if unitFramesApplied ~= true then
            local UF = MSUF and MSUF.UF
            if UF and type(UF.RefreshBorders) == "function" then
                UF.RefreshBorders("boss")
            else
                MSUF.PublicGlobals.MSUF_ApplyBarOutlineThickness_All("boss")
            end
        end
    end
    if needsGroupAggroRefresh then
        RefreshGroupBarVisuals(aggroDirty, scope)
    elseif needsGroupBorderRefresh then
        RefreshGroupBarVisuals(borderDirty, scope)
    end
    -- On Retail the Dispel and Purge borders are aura containers: they take their thickness, layer and order only from an aura refresh.
    if opt and (opt.dispelPurgeBorder == true
        or MSUF.Client.IsClassic ~= true and (opt.barOutline == true or opt.highlightPriority == true)) then
        ApplyAuraScope(globalScope and "shared" or scope, opt.reason or "MSUF2_DISPEL_BORDER")
    end
    if opt and opt.barOutline == true then
        MSUF.EventBus:Publish("CONFIG_APPLIED", opt.reason)
    end
    return castbarTexturesApplied
end
local function ApplyCastbarRuntime(opt)
    if opt and opt.castbarTextures then
        MSUF.PublicGlobals.MSUF_UpdateCastbarTextures_Immediate()
    end
end
local function QueueCastbarSettingsChanged(source)
    MSUF.Castbars.Config.Invalidate()
    interruptSettingsSent, bridgeInterruptApplied = false, false
    source = tostring(source or "menu")
    if pendingCastbarSettingsSource == nil then
        pendingCastbarSettingsSource = source
    elseif pendingCastbarSettingsSource ~= source then
        pendingCastbarSettingsSource = "menu"
    end
end
local function FlushCastbarSettingsChanged()
    local source = pendingCastbarSettingsSource
    if not source then return false end
    local applied = bridgeInterruptApplied
    pendingCastbarSettingsSource, bridgeInterruptApplied = nil, false
    MSUF.PublicGlobals.MSUF_Castbars_OnSettingsChanged(source, true, pendingCastbar, applied)
    return true
end
local function ApplyColorRuntime(opt, unitFramesApplied)
    local scope = opt and opt.colorScope
    local globalScope = IsGlobalApplyScope(scope)
    local kindA = GroupKindsForScope(scope)
    local unitScope = (not globalScope and not kindA) and NormalizeApplyScope(scope) or nil
    if unitFramesApplied ~= true and globalScope then
        MSUF.PublicGlobals.MSUF_RefreshAllFrameColors()
    elseif unitFramesApplied ~= true and unitScope then
        MSUF.PublicGlobals.MSUF_RefreshAllFrameColors(unitScope)
    end
    if globalScope then
        if uiBridge then
            UI("ApplyGameplay")
        elseif MSUF.MSUF_RequestGameplayApply then
            MSUF.MSUF_RequestGameplayApply()
        elseif MSUF.MSUF_ApplyGameplayVisuals then
            MSUF.MSUF_ApplyGameplayVisuals()
        end
    end
    UI("RefreshHighlightPriorityColors")
    RefreshGroupColors(scope)
    return true
end
local function ApplyMouseoverHighlightRuntime()
    MSUF.PublicGlobals.MSUF_ApplyRoundedUnitframes()
    MSUF.PublicGlobals.MSUF_RefreshMouseoverHighlight()
    return true
end
local function LegacyGeneralOptions(reason, opt)
    opt = opt or {}
    reason = tostring(reason or "")
    local upper = reason:upper()
    local inferFromReason = not (
        opt.text == true or opt.power == true or opt.alpha == true
        or opt.fonts == true or opt.bars == true or opt.barGradients == true
        or opt.barOutline == true or opt.roundedBars == true
        or opt.aggroBorder == true or opt.groupAggroRole == true or opt.dispelPurgeBorder == true
        or opt.bossTargetBorder == true or opt.highlightPriority == true or opt.colors == true
        or opt.mouseoverHighlight == true
        or opt.castbar == true or opt.castbarTextures == true
        or opt.detachedPowerBar == true or WantsClassPower(opt)
        or opt.visual ~= nil or opt.frames == true)
    local textish = opt.text == true
        or (inferFromReason and (upper:find("FONT", 1, true)
        or upper:find("TEXT", 1, true)
        or upper:find("NAME", 1, true)))
    local powerish = opt.power == true or (inferFromReason and upper:find("POWER", 1, true))
    local alphaish = opt.alpha == true
        or (inferFromReason and (upper:find("ALPHA", 1, true)
        or upper:find("OPACITY", 1, true)
        or upper:find("TRANSPARENC", 1, true)))
    local detachedPowerish = opt.detachedPowerBar == true
    if detachedPowerish then powerish = true end
    local classpowerish = WantsClassPower(opt)
        or (inferFromReason and (upper:find("CLASSPOWER", 1, true)
        or upper:find("CLASS_POWER", 1, true)
        or upper:find("CLASS POWER", 1, true)))
    if not inferFromReason then return opt end
    local flags = {}
    for key, value in pairs(opt) do flags[key] = value end
    if textish then flags.text = true end
    if powerish then flags.power = true end
    if alphaish then flags.alpha = true end
    if classpowerish then flags.classpower = true end
    return flags
end
function Apply.RequestGeneral(reason, opts)
    return Apply.RequestGeneralDomains(reason, opts, true)
end
function Apply.RequestUnit(unit, reason, opts)
    return Apply.RequestUnitDomains(unit, reason, opts)
end
function Apply.RefreshTargetedGeneral(reason, opts, alphaDeferred)
    return RefreshTargetedGeneral(reason, LegacyGeneralOptions(reason, opts), alphaDeferred)
end
local function GroupPreviewScope(scope)
    return IsGlobalApplyScope(scope) or GroupKindsForScope(scope) ~= nil
end

-- Selection changes may queue an editor paint before the pending writes
-- update the compiled group spec. In that case the flush owns the paint.
function Apply.GroupPreviewPending()
    local opt = pendingGeneral
    return uiBridge and pendingPreview and opt and
        (opt.fonts and GroupPreviewScope(opt.fontScope)
            or (opt.bars or opt.barGradients) and GroupPreviewScope(opt.barsScope))
end

FlushApply = function()
    if flushTimer and type(flushTimer.Cancel) == "function" then
        flushTimer.Cancel(flushTimer)
    end
    flushTimer = nil
    if InCombat() then
        return DeferApplyFlushUntilCombatEnds()
    end
    flushQueued = false
    local wantPreview = pendingPreview
    local groupPreview = Apply.GroupPreviewPending()
    pendingPreview = nil
    local wantAlphaAll = pendingAlphaAll
    pendingAlphaAll = false
    local castbarSettingsApplied = FlushCastbarSettingsChanged()
    if (pendingUnits.player or (pendingGeneral and pendingGeneral.applyAll ~= false))
        and (castbarSettingsApplied or MSUF.Castbars.Bridge.ApplyPlayerFrameChange()) then
        pendingCastbarUnits.player = true
    end
    local coordinatedApplyMask = CoordinatedUnitFrameMask()
    -- Walk a snapshot: a failed apply puts its unit back into pendingUnits, and
    -- adding a key to a table during its own pairs() traversal is undefined.
    local queuedUnits, targetQueued = {}, pendingUnits.target
    for unit in pairs(pendingUnits) do queuedUnits[#queuedUnits + 1] = unit end
    for index = 1, #queuedUnits do
        local unit = queuedUnits[index]
        local opt = pendingOpts[unit] or {}
        pendingUnits[unit], pendingOpts[unit] = nil, nil
        local unitFramesApplied = ApplyQueuedUnitFrames(unit, opt, coordinatedApplyMask, false)
        if not unitFramesApplied and opt.text then
            MSUF.PublicGlobals.MSUF_ForceTextLayoutForUnitKey(unit)
        end
        -- The target frame draws the Target of Target's name inline, from that unit's settings. A font request sees to it itself.
        if unit == "targettarget" and opt.text and not opt.fonts and not targetQueued then
            MSUF.PublicGlobals.MSUF_ForceTextLayoutForUnitKey("target")
        end
        if not unitFramesApplied and (opt.power or opt.detachedPowerBar) then
            if opt.detachedPowerBar then
                ApplyDetachedPowerBarRuntime(unit, true)
            else
                ApplyPowerLayoutForUnit(unit)
            end
        end
        if unitFramesApplied then pendingAlphaUnits[unit] = nil end
        if (opt.power or opt.detachedPowerBar) and unit == "player" and not opt.classpowerApplied then
            _G.MSUF_ClassPower_Apply({ anchor = true, cdm = true, playerHP = true, syncNow = false })
        end
        if opt.fonts then
            ApplyFontRuntime({ fontScope = unit }, unitFramesApplied, opt.castbar == true, opt.classpowerApplied == true)
        end
        -- The coordinated mask leaves Auras out, but lanes can stand on the portrait or take its shape.
        if opt.auras or MSUF.MSUF_Auras3.AurasMissPortrait(unit) then
            ApplyUnitAuras(unit, opt.reason, unitFramesApplied)
        end
        if opt.castbar then ApplyUnitCastbar(unit) end
    end
    local fullUnitFramesApplied = false
    local generalAlphaCovered = false
    if pendingGeneral then
        local opt = pendingGeneral
        pendingGeneral = nil
        local applyAll = opt.applyAll ~= false
        fullUnitFramesApplied = ApplyQueuedUnitFrames(nil, opt, coordinatedApplyMask, true)
        if opt.fonts then
            ApplyFontRuntime(opt, fullUnitFramesApplied, pendingCastbar == true,
                type(pendingClassPowerOpts) == "table" or ClassPowerAlreadyApplied(opt))
        end
        local castbarTexturesApplied = false
        if WantsBarRuntime(opt) then
            castbarTexturesApplied = ApplyBarRuntime(opt, fullUnitFramesApplied, pendingCastbar == true) == true
            if IsGlobalApplyScope(opt.barsScope) and (opt.aggroBorder or opt.bars) then
                MSUF.SuiteLink.ApplyNameplateHighlights()
            end
        end
        if opt.castbarTextures and pendingCastbar ~= true and not castbarTexturesApplied then
            ApplyCastbarRuntime(opt)
        end
        if opt.colors then ApplyColorRuntime(opt, fullUnitFramesApplied) end
        if opt.mouseoverHighlight then ApplyMouseoverHighlightRuntime() end
        if applyAll and WantsClassPower(opt) and not ClassPowerAlreadyApplied(opt) then
            _G.MSUF_ClassPower_Apply(ClassPowerRuntimeOptions(opt))
        end
        if not applyAll then
            local _, coversAlpha = RefreshTargetedGeneral(opt.reason or "MSUF2_GENERAL",
                opt.legacyReason and LegacyGeneralOptions(opt.legacyReason, opt) or opt, true)
            generalAlphaCovered = coversAlpha == true
        end
    end
    FlushPendingClassPower()
    FlushPendingGroups()
    FlushPendingAuras()
    if pendingCastbar then
        pendingCastbar = false
        WipeTable(pendingCastbarUnits)
        local sent = interruptSettingsSent
        interruptSettingsSent = false
        MSUF.PublicGlobals.MSUF_ApplyAllCastbarsAndSync(true, sent)
    else
        for unit in pairs(pendingCastbarUnits) do
            pendingCastbarUnits[unit] = nil
            ApplyUnitCastbar(unit)
        end
    end
    if fullUnitFramesApplied or generalAlphaCovered then
        wantAlphaAll = false
        WipeTable(pendingAlphaUnits)
    end
    if wantAlphaAll then
        MSUF.PublicGlobals.MSUF_RefreshAllUnitAlphas()
    else
        for unit in pairs(pendingAlphaUnits) do
            MSUF.PublicGlobals.MSUF_RefreshAllUnitAlphas(unit)
        end
    end
    WipeTable(pendingAlphaUnits)
    if wantPreview then
        UI("RefreshUnitPreview", wantPreview)
        RefreshActiveOpponentPreviews(wantPreview)
        if groupPreview then UI("RefreshGFNativePreviews", wantPreview) end
    end
    -- Edit Mode's boxes are snapshots of the frames written above.
    MSUF.EditModeController.Ticker.RequestIdleSync()
end
function Apply.QueueFlush()
    NoteWrite()
    if flushQueued then return true end
    flushQueued = true
    if InCombat() then return DeferApplyFlushUntilCombatEnds() end
    if C_Timer and type(C_Timer.NewTimer) == "function" then
        local fired = false
        local function Run()
            fired = true
            flushTimer = nil
            FlushApply()
        end
        local timer = C_Timer.NewTimer(APPLY_FLUSH_DELAY, Run)
        if (timer or fired) then
            if not fired then flushTimer = timer end
            return true
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(APPLY_FLUSH_DELAY, FlushApply)
    else
        FlushApply()
    end
    return true
end
function Apply.Quiesce(combat)
    if flushTimer and type(flushTimer.Cancel) == "function" then
        flushTimer.Cancel(flushTimer)
    end
    flushTimer = nil
    if not flushQueued then return true end
    if combat == true or InCombat() then return DeferApplyFlushUntilCombatEnds() end
    FlushApply()
    return true
end
function Apply.RequestUnitDomains(unit, reason, opts)
    unit = Apply.NormalizeUnit(unit)
    if not unit then return false end
    local skipCastbar = opts and not opts.castbar and not opts.fonts and not opts.applyUnit
        and not opts.power and not opts.detachedPowerBar
        and (opts.auras or opts.alpha or opts.text)
    if not skipCastbar then
        local castConfig = MSUF.Castbars.Config
        if opts and (opts.castbar or opts.fonts) then
            castConfig.Invalidate()
        elseif castConfig.InvalidateUnit then
            castConfig.InvalidateUnit(unit)
        else
            castConfig.Invalidate()
        end
    end
    pendingUnits[unit] = true
    local o = pendingOpts[unit]
    if not o then
        o = {}
        pendingOpts[unit] = o
    end
    o.reason = reason or o.reason or "MSUF2"
    local wantsNotify = not opts or opts.notify ~= false
    if o.notify == nil then
        o.notify = wantsNotify
    elseif wantsNotify then
        o.notify = true
    end
    if opts then
        if opts.text then o.text = true end
        if opts.power then o.power = true end
        if opts.detachedPowerBar then
            o.power = true
            o.detachedPowerBar = true
        end
        if ClassPowerAlreadyApplied(opts) then o.classpowerApplied = true end
        if opts.applyUnit == true then o.applyUnit = true end
        if opts.fonts then o.fonts = true end
        if opts.castbar then o.castbar = true end
        if opts.auras then o.auras = true end
        if opts.alpha then
            pendingAlphaUnits[unit] = true
        end
        if opts.preview ~= false then pendingPreview = opts.previewReason or reason or "MSUF2" end
    else
        pendingPreview = reason or "MSUF2"
    end
    return Apply.QueueFlush()
end
function Apply.RequestGeneralDomains(reason, opts, legacy)
    local needCastbar = not opts or opts.applyAll ~= false or opts.castbar or opts.castbarTextures
        or opts.fonts or opts.colors or opts.bars or opts.barOutline or opts.roundedBars
        or opts.alpha or opts.frames or opts.visual ~= nil
    if needCastbar then
        interruptSettingsSent, bridgeInterruptApplied = false, false
        MSUF.Castbars.Config.Invalidate()
    end
    if not pendingGeneral then pendingGeneral = {} end
    if legacy == true then
        pendingGeneral.legacyReason = reason or pendingGeneral.legacyReason or "MSUF2_GENERAL"
    end
    pendingGeneral.reason = reason or pendingGeneral.reason or "MSUF2_GENERAL"
    local applyAll = not (opts and opts.applyAll == false)
    if not applyAll then
        if pendingGeneral.applyAll == nil then pendingGeneral.applyAll = false end
    else
        pendingGeneral.applyAll = true
        local wantsNotify = not (opts and opts.notify == false)
        if pendingGeneral.fullNotify == nil then
            pendingGeneral.fullNotify = wantsNotify
        elseif wantsNotify then
            pendingGeneral.fullNotify = true
        end
    end
    if opts then
        if opts.text then pendingGeneral.text = true end
        if opts.power then pendingGeneral.power = true end
        if opts.detachedPowerBar then
            pendingGeneral.power = true
            pendingGeneral.detachedPowerBar = true
            MergeScopeField(pendingGeneral, "powerScope", opts.powerScope or opts.scope or "player")
        end
        if opts.fonts then
            pendingGeneral.fonts = true
            MergeScopeField(pendingGeneral, "fontScope", opts.fontScope)
        end
        if opts.bars or opts.barGradients
            or opts.barOutline or opts.roundedBars or opts.aggroBorder or opts.groupAggroRole
            or opts.dispelPurgeBorder or opts.bossTargetBorder or opts.highlightPriority
        then
            if opts.bars then pendingGeneral.bars = true end
            MergeScopeField(pendingGeneral, "barsScope", opts.barsScope)
            if opts.barGradients then pendingGeneral.barGradients = true end
            if opts.barOutline then pendingGeneral.barOutline = true end
            if opts.roundedBars then pendingGeneral.roundedBars = true end
            if opts.aggroBorder then pendingGeneral.aggroBorder = true end
            if opts.groupAggroRole then pendingGeneral.groupAggroRole = true end
            if opts.dispelPurgeBorder then pendingGeneral.dispelPurgeBorder = true end
            if opts.bossTargetBorder then pendingGeneral.bossTargetBorder = true end
            if opts.highlightPriority then pendingGeneral.highlightPriority = true end
        end
        if opts.castbarTextures then pendingGeneral.castbarTextures = true end
        if opts.colors then
            pendingGeneral.colors = true
            MergeScopeField(pendingGeneral, "colorScope", opts.colorScope)
        end
        if opts.mouseoverHighlight then pendingGeneral.mouseoverHighlight = true end
        if WantsClassPower(opts) then
            pendingGeneral.classpower = true
            if WantsFullClassPower(opts) then pendingGeneral.classPowerFull = true end
            if opts.classPowerPlayerHP == true then pendingGeneral.classPowerPlayerHP = true end
            if opts.detachedPowerBar == true then pendingGeneral.detachedPowerBar = true end
            if opts.altMana == true then pendingGeneral.altMana = true end
            if ClassPowerAlreadyApplied(opts) then
                if pendingGeneral.classpowerApplied == nil then pendingGeneral.classpowerApplied = true end
            else
                pendingGeneral.classpowerApplied = false
            end
        end
        if opts.alpha then
            pendingGeneral.alpha = true
            pendingAlphaAll = true
        end
        if opts.castbar then
            pendingCastbar = true
            if opts.interruptLook then pendingGeneral.interruptLook = true end
            -- Legacy castbar requests retain their historical reason inference.
            if legacy ~= true then pendingGeneral.castbar = true end
        end
        if opts.preview ~= false then pendingPreview = opts.previewReason or reason or "MSUF2_GENERAL" end
        if opts.visual ~= nil then pendingGeneral.visual = opts.visual and true or false end
        if opts.frames then pendingGeneral.frames = true end
    else
        pendingPreview = reason or "MSUF2_GENERAL"
    end
    return Apply.QueueFlush()
end
function Apply.RequestColors(reason, scope)
    NoteWrite()
    MSUF.Castbars.Config.Invalidate()
    local globalScope = IsGlobalApplyScope(scope)
    if globalScope and PushVisualUpdates() then return true end
    return Apply.RequestGeneralDomains(reason or "MSUF2_COLORS", {
        preview = true,
        applyAll = false,
        [D.COLORS] = true,
        colorScope = scope,
    })
end
function Apply.RequestFonts(reason, scope)
    return Apply.RequestGeneralDomains(reason or "MSUF2_FONTS", {
        preview = true,
        applyAll = false,
        [D.FONTS] = true,
        fontScope = scope,
    })
end
function Apply.RequestBars(reason, scope)
    return Apply.RequestGeneralDomains(reason or "MSUF2_BARS", {
        preview = true,
        [D.BARS] = true,
        barsScope = scope,
    })
end
function Apply.RequestBarGradients(reason, scope)
    return Apply.RequestGeneralDomains(reason or "MSUF2_BAR_GRADIENTS", {
        preview = true,
        applyAll = false,
        notify = false,
        [D.BAR_GRADIENTS] = true,
        barsScope = scope,
    })
end
function Apply.RequestBarOutline(reason, scope)
    return Apply.RequestGeneralDomains(reason or "MSUF2_BAR_OUTLINE", {
        preview = true,
        applyAll = false,
        notify = false,
        [D.BAR_OUTLINE] = true,
        barsScope = scope,
    })
end
function Apply.RequestRoundedBars(reason, scope)
    return Apply.RequestGeneralDomains(reason or "MSUF2_ROUNDED_BARS", {
        preview = true,
        applyAll = false,
        notify = false,
        [D.ROUNDED_BARS] = true,
        barsScope = scope,
    })
end
function Apply.RequestAggroBorder(reason, scope)
    return Apply.RequestGeneralDomains(reason or "MSUF2_AGGRO_BORDER", {
        preview = true,
        applyAll = false,
        notify = false,
        [D.AGGRO_BORDER] = true,
        barsScope = scope,
    })
end
function Apply.RequestGroupAggroRole(reason, scope)
    return Apply.RequestGeneralDomains(reason or "MSUF2_GROUP_AGGRO_ROLE", {
        preview = true,
        applyAll = false,
        notify = false,
        [D.GROUP_AGGRO_ROLE] = true,
        barsScope = scope,
    })
end
function Apply.RequestDispelPurgeBorder(reason, scope)
    return Apply.RequestGeneralDomains(reason or "MSUF2_DISPEL_PURGE_BORDER", {
        preview = true,
        applyAll = false,
        notify = false,
        [D.DISPEL_PURGE_BORDER] = true,
        barsScope = scope,
    })
end
function Apply.RequestBossTargetBorder(reason, scope)
    return Apply.RequestGeneralDomains(reason or "MSUF2_BOSS_TARGET_BORDER", {
        preview = true,
        applyAll = false,
        notify = false,
        [D.BOSS_TARGET_BORDER] = true,
        barsScope = scope or "boss",
    })
end
function Apply.RequestHighlightBorders(reason, scope)
    return Apply.RequestGeneralDomains(reason or "MSUF2_HIGHLIGHT_BORDERS", {
        preview = true,
        applyAll = false,
        notify = false,
        [D.AGGRO_BORDER] = true,
        [D.DISPEL_PURGE_BORDER] = true,
        [D.BOSS_TARGET_BORDER] = true,
        barsScope = scope,
    })
end
function Apply.RequestHighlightPriority(reason, scope)
    return Apply.RequestGeneralDomains(reason or "MSUF2_HIGHLIGHT_PRIORITY", {
        preview = true,
        applyAll = false,
        notify = false,
        [D.HIGHLIGHT_PRIORITY] = true,
        barsScope = scope,
    })
end
function Apply.RequestGroup(scope, mode, reason)
    QueueGroup(scope, mode or "visual", reason or "MSUF2_GROUP")
    return Apply.QueueFlush()
end
function Apply.RequestGroupDirtyMask(scope, dirtyMask, reason)
    QueueGroupDirtyMask(scope, dirtyMask, reason or "MSUF2_GROUP_DIRTY")
    return Apply.QueueFlush()
end
function Apply.RequestGroupReset(reason)
    QueueGroup("group", "reset", reason or "MSUF2_GROUP_RESET")
    return Apply.QueueFlush()
end
function Apply.RequestCastbarUnit(unit, reason, source)
    unit = NormalizeCastbarUnit(unit)
    if not unit then return false end
    QueueCastbarSettingsChanged(source or "menu")
    pendingCastbarUnits[unit] = true
    pendingPreview = reason or "MSUF2_CASTBAR_UNIT"
    return Apply.QueueFlush()
end
function Apply.RequestCastbars(reason, source, unit)
    unit = NormalizeCastbarUnit(unit)
    if unit then
        return Apply.RequestCastbarUnit(unit, reason or "MSUF2_CASTBARS", source)
    end
    QueueCastbarSettingsChanged(source or "menu")
    return Apply.RequestGeneralDomains(reason or "MSUF2_CASTBARS", {
        [D.CASTBAR] = true,
        [D.CASTBAR_TEXTURES] = true,
        preview = true,
        applyAll = false,
    })
end
function Apply.RequestAuras(scope, reason, opts)
    scope = NormalizeApplyScope(scope) or "shared"
    reason = reason or "MSUF2_AURAS"
    if UNIT_AURA_SCOPES[scope] == true then
        return Apply.RequestUnitDomains(scope, reason, {
            notify = false,
            auras = true,
            preview = not (opts and opts.preview == false),
        })
    end
    QueueAuraScope(scope, reason, opts and opts.visuals == true)
    return Apply.QueueFlush()
end
function Apply.RequestAuraFonts(scope, reason)
    QueueAuraScope(scope or "shared", reason or "MSUF2_AURA_VISUALS", true)
    return Apply.QueueFlush()
end
function Apply.RequestClassPowerDomains(reason, runtimeOpts, applyFlags)
    MergeClassPowerApplyOptions(EnsurePendingClassPowerOpts(), runtimeOpts)
    if type(applyFlags) == "table" then
        applyFlags.classpowerApplied = true
        if applyFlags.unit and type(Apply.RequestUnit) == "function" then
            return Apply.RequestUnitDomains(applyFlags.unit, reason or "MSUF2_CLASSPOWER", applyFlags)
        end
        return Apply.RequestGeneralDomains(reason or "MSUF2_CLASSPOWER", applyFlags)
    end
    pendingPreview = reason or "MSUF2_CLASSPOWER"
    return Apply.QueueFlush()
end
function Apply.ApplyPowerLayout(unit, detachedPowerBar, refreshTextures)
    if detachedPowerBar == true then
        return ApplyDetachedPowerBarRuntime(unit or "player", refreshTextures ~= false)
    end
    return ApplyPowerLayoutForUnit(unit)
end
Apply.Flush = FlushApply
Apply.RefreshActiveOpponentPreviews = RefreshActiveOpponentPreviews
Apply.UnitKeys = UNIT_KEYS

function Apply.RequestClassPower(reason, runtimeOpts, applyFlags)
    MergeClassPowerApplyOptions(EnsurePendingClassPowerOpts(), runtimeOpts)
    if type(applyFlags) == "table" then
        applyFlags.classpowerApplied = true
        if applyFlags.unit then return Apply.RequestUnit(applyFlags.unit, reason or "MSUF2_CLASSPOWER", applyFlags) end
        return Apply.RequestGeneral(reason or "MSUF2_CLASSPOWER", applyFlags)
    end
    pendingPreview = reason or "MSUF2_CLASSPOWER"
    return Apply.QueueFlush()
end
