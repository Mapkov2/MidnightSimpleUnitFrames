--- Menu2 page-driven preview coordination.
---
--- Keeps shell routing side effects out of the window builder. These helpers
--- synchronize Menu2 page visibility with boss unit previews and group-frame
--- runtime previews without owning the preview renderers themselves.
local _, MSUF = ...
MSUF = MSUF or {}
local FILE = "Shell/Menu2/MSUF_Menu2_PagePreviews.lua"
local Preview = MSUF.UF.Preview
local previewKind = type(Preview)
assert(previewKind == "table",
  "MSUF: missing required dependency 'UF.Preview' required by Shell/Menu2/MSUF_Menu2_PagePreviews.lua")
local validateKind = type(Preview.Validate)
assert(validateKind == "function",
  "MSUF: missing required dependency 'UF.Preview.Validate' required by Shell/Menu2/MSUF_Menu2_PagePreviews.lua")
Preview.Validate("Shell/Menu2/MSUF_Menu2_PagePreviews.lua")
local SetArenaPage = Preview.SetArenaPage
local SetBossPage = Preview.SetBossPage
local previewState = Preview.State
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
-- The Boss and Arena page preview entry points: required here at load, resolved on first use.
M.RequireGlobals(FILE, {
    "MSUF_ApplyBossUnitframePreviewState",
    "MSUF_ApplyArenaUnitframePreviewState",
})
local C_Timer = M.MenuTimer or C_Timer
local Optional = MSUF.Optional
local PublicGlobals = MSUF.PublicGlobals
local MAX_ARENA_FRAMES = MSUF.Client.MaxArenaOpponents
local function PagePreviewInCombat()
    return (InCombatLockdown and InCombatLockdown())
        or (UnitAffectingCombat and UnitAffectingCombat("player"))
end
-- The core publishes the preview entry points; a client without one skips that step.
local function CallOptional(name, ...)
    local fn = Optional(name)
    if type(fn) == "function" then return fn(...) end
end
local CoreFrame = MSUF.UF.GetFrame
local function PreviewFramesVisible(prefix, count)
    local sawFrame = false
    for i = 1, count do
        local unit = prefix .. i
        local frame = CoreFrame(unit) or _G["MSUF_" .. unit]
        if frame then
            sawFrame = true
            if frame.IsShown and not frame:IsShown() then return false end
        end
    end
    return sawFrame
end
local function BossPreviewFramesVisible()
    return PreviewFramesVisible("boss", 5)
end
-- Boss and Arena page previews, one state table each, driving the same core entry points under different names. While the
-- page is open the engine shows its preview frames (stateKey is the page flag in the preview state, unitKey the unit flag);
-- combat clears them at once and remembers the out-of-combat rebuild. `events` and `pendingCleanup` are the family's own
-- event frame and rebuild flag, `sync` its shared sync closure. `reasonCore` is a reason the core treats as light: it
-- only repaints while its readiness test passes and runs the full apply otherwise.
local BOSS_FAMILY = {
    stateKey = "bossPage", unitKey = "boss", setPage = SetBossPage, framesVisible = BossPreviewFramesVisible,
    clear = "MSUF_ClearBossUnitframePreviewForCombat", apply = "MSUF_ApplyBossUnitframePreviewState",
    reasonOn = "MSUF2_BOSS_PAGE", reasonOff = "MSUF2_BOSS_PAGE_OFF", reasonCore = "MSUF2_BOSS_PAGE_CORE",
}
local ARENA_FAMILY = {
    stateKey = "arenaPage", unitKey = "arena", setPage = SetArenaPage,
    framesVisible = function() return PreviewFramesVisible("arena", MAX_ARENA_FRAMES) end,
    clear = "MSUF_ClearArenaUnitframePreviewForCombat", apply = "MSUF_ApplyArenaUnitframePreviewState",
    reasonOn = "MSUF2_ARENA_PAGE", reasonOff = "MSUF2_ARENA_PAGE_OFF", reasonCore = "MSUF2_ARENA_PAGE_CORE",
}
local function ClearPagePreviewForCombat(family)
    return CallOptional(family.clear) == true
end
-- Returns the core's apply result, nil when combat cleared the preview instead.
local function SyncPagePreview(family, reasonOn)
    local active = (previewState[family.stateKey] == true)
    if PagePreviewInCombat() then
        local cleared = ClearPagePreviewForCombat(family)
        family.setPage(nil)
        if active or cleared then family.pendingCleanup = true end
        return
    end
    -- Resolved on first use, so a hook installed on the entry point after load still applies.
    local apply = family.applyFn or MSUF.Require(family.apply, FILE)
    family.applyFn = apply
    return apply(active, active and (reasonOn or family.reasonOn) or family.reasonOff)
end
for _, family in ipairs({ BOSS_FAMILY, ARENA_FAMILY }) do
    -- The timer retries repeat an apply that already ran, so they pass the light reason.
    family.sync = function() SyncPagePreview(family, family.reasonCore) end
end
local function EnsurePagePreviewEvents(family)
    if family.events then return family.events end
    local events = CreateFrame("Frame")
    family.events = events
    events:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then
            -- Another Menu2 coordinator may already have cleared the global
            -- flag. Always run the frame handoff and remember the OOC rebuild.
            ClearPagePreviewForCombat(family)
            family.setPage(nil)
            family.pendingCleanup = true
            return
        end
        if event == "PLAYER_REGEN_ENABLED" and family.pendingCleanup then
            family.pendingCleanup = nil
            SyncPagePreview(family)
            if previewState[family.stateKey] ~= true then self:UnregisterAllEvents() end
            return
        end
        if previewState[family.stateKey] == true then SyncPagePreview(family) end
    end)
    return events
end
-- Returns the core's apply result when this call applied the preview, nil when it returned before applying.
local function SetPagePreviewActive(family, active)
    active = active and true or false
    if active and PagePreviewInCombat() then
        ClearPagePreviewForCombat(family)
        family.setPage(nil)
        family.pendingCleanup = nil
        if family.events then family.events:UnregisterAllEvents() end
        return
    end
    local current = previewState[family.stateKey] == true
    if current == active then
        if active and not PagePreviewInCombat() and not family.framesVisible() then return SyncPagePreview(family) end
        if not active and previewState[family.unitKey] == true and not PagePreviewInCombat() then return SyncPagePreview(family) end
        return
    end
    family.setPage(active or nil)
    local events = EnsurePagePreviewEvents(family)
    if active then
        family.pendingCleanup = nil
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    elseif PagePreviewInCombat() then
        family.pendingCleanup = true
        events:UnregisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    else
        family.pendingCleanup = nil
        events:UnregisterAllEvents()
    end
    local applied = SyncPagePreview(family)
    if active and (applied ~= true or not family.framesVisible()) then
        C_Timer.After(0, family.sync)
        C_Timer.After(0.12, family.sync)
    end
    return applied
end
local function SetBossPagePreviewActive(active) return SetPagePreviewActive(BOSS_FAMILY, active) end
local function SetArenaPagePreviewActive(active) return SetPagePreviewActive(ARENA_FAMILY, active) end
local lastBossPreviewActive
local lastCastbarPagePreviewUnit

-- Out-of-menu castbar preview target: while the editor shows an All frames castbar part, the preview's
-- unit selector picks which castbar runs a fake cast on the real frames. partForScope is the part the
-- scope shows even before a scope change has finished selecting it, so a stale selection never starts it.
local function CastbarPagePreviewUnitForKey(key)
    if key ~= "frame_defaults" or M.activeKey ~= key then return nil end
    local entry = M.cache[key]
    local ui = entry and entry.editorUI
    if not (ui and ui.scope == "all frames" and M.GlobalPage.IsEditorCastbarPart(ui.partForScope[ui.scope])) then return nil end
    if not (M.frame and M.frame.IsShown and M.frame:IsShown()) then return nil end
    local unit = tostring(M._msuf2CastbarPreviewUnit or "player"):lower()
    if unit ~= "player" and unit ~= "target" and unit ~= "focus" and unit ~= "boss" and unit ~= "arena" then unit = "player" end
    return unit
end

local function SyncCastbarPagePreviewForKey(unit, force)
    local apply = MSUF.Require("MSUF_ApplyCastbarPagePreviewState", FILE)
    if not force and lastCastbarPagePreviewUnit == unit then return end
    lastCastbarPagePreviewUnit = apply(unit) or nil
end

-- Boss and Arena aura lanes render on the out-of-menu preview frames only while
-- their page owns the preview; Auras3 edit-mode reads these flags. The change
-- test reads the live namespace flag, never a copy. Callers pass a boolean and clear it themselves in combat.
local function SyncPageAuraPreviewFlag(unit, auraActive)
    if unit == "boss" then
        if (PublicGlobals.MSUF2_BossPageAuraPreviewActive == true) == auraActive then return end
        MSUF.ExportPublic("MSUF2_BossPageAuraPreviewActive", auraActive or nil)
    else
        if (PublicGlobals.MSUF2_ArenaPageAuraPreviewActive == true) == auraActive then return end
        MSUF.ExportPublic("MSUF2_ArenaPageAuraPreviewActive", auraActive or nil)
    end
    local a3 = MSUF.MSUF_Auras3
    if a3 and type(a3.RefreshEditPreview) == "function" then a3.RefreshEditPreview(unit) end
end

--- Arena page preview coordination: mirrors the boss lanes against the arena
--- preview globals so the same Window call sites drive both stacks.
local lastArenaPreviewActive
local function UnitFamilyPage(key)
    if key == "uf_boss" then return "boss" end
    if key == "uf_arena" then return "arena" end
    if key == "uf_editor" and M.activeKey == key then
        local entry = M.cache[key]
        local scope = entry and entry.editorUI and entry.editorUI.scope
        if scope == "boss" or scope == "arena" then return scope end
    end
end
-- The boss sync resolves what both families share: the unit family a shown window page owns and the castbar preview target.
local function SyncArenaPagePreview(force, inCombat, family, castbarUnit)
    if inCombat then
        ClearPagePreviewForCombat(ARENA_FAMILY)
        SetArenaPage(nil)
        SyncPageAuraPreviewFlag("arena", false)
        lastArenaPreviewActive = nil
        return
    end
    local active = family == "arena"
    SyncPageAuraPreviewFlag("arena", active)
    -- The castbar page's arena segment borrows the Arena frame preview so its
    -- three castbar previews keep their live unit-frame-relative anchors.
    local arenaActive = active or castbarUnit == "arena"
    local globalActive = (previewState.arenaPage == true)
    local visible = (not arenaActive) or ARENA_FAMILY.framesVisible()
    if not force and lastArenaPreviewActive == arenaActive
        and globalActive == arenaActive and visible
        and lastCastbarPagePreviewUnit == castbarUnit then
        return
    end
    lastArenaPreviewActive = arenaActive
    -- The direct core call is skipped when the page apply just succeeded in this call.
    local applied = SetArenaPagePreviewActive(arenaActive)
    if applied ~= true and arenaActive and not PagePreviewInCombat() then CallOptional(ARENA_FAMILY.apply, true, ARENA_FAMILY.reasonCore) end
end
local function SyncBossPagePreviewForKey(key, force)
    local family = M.frame and M.frame.IsShown and M.frame:IsShown() and UnitFamilyPage(key)
    local inCombat = PagePreviewInCombat()
    local castbarUnit = not inCombat and CastbarPagePreviewUnitForKey(key) or nil
    -- Keep the arena preview in step for every Window-driven page change.
    SyncArenaPagePreview(force, inCombat, family, castbarUnit)
    if inCombat then
        ClearPagePreviewForCombat(BOSS_FAMILY)
        SetBossPage(nil)
        SyncPageAuraPreviewFlag("boss", false)
        lastBossPreviewActive = nil
        SyncCastbarPagePreviewForKey(nil, false)
        return
    end
    local active = family == "boss"
    SyncPageAuraPreviewFlag("boss", active)
    -- The castbar page's boss segment borrows the boss frame preview so its
    -- castbar previews anchor under visible boss frames, exactly like live.
    local bossActive = active or castbarUnit == "boss"
    local globalActive = (previewState.bossPage == true)
    local visible = (not bossActive) or BossPreviewFramesVisible()
    if not force and lastBossPreviewActive == bossActive
        and globalActive == bossActive and visible
        and lastCastbarPagePreviewUnit == castbarUnit then
        return
    end
    lastBossPreviewActive = bossActive
    local applied = SetBossPagePreviewActive(bossActive)
    if applied ~= true and bossActive and not PagePreviewInCombat() then CallOptional(BOSS_FAMILY.apply, true, BOSS_FAMILY.reasonCore) end
    SyncCastbarPagePreviewForKey(castbarUnit, force)
end
-- A newer request (or a cache reset) bumps its serial, which retires a still queued sync.
local requestSerial = { boss = 0, group = 0 }
local function RequestPagePreviewSync(which, delay, sync, key, force, immediate)
    requestSerial[which] = requestSerial[which] + 1
    local timer = C_Timer
    if force or immediate or not (timer and type(timer.After) == "function") then
        sync(key, force)
        return
    end
    local serial = requestSerial[which]
    timer.After(delay, function()
        if serial ~= requestSerial[which] then return end
        if M.activeKey ~= key then return end
        sync(key, force)
    end)
end
local function RequestBossPagePreviewForKey(key, force)
    RequestPagePreviewSync("boss", 0.05, SyncBossPagePreviewForKey, key, force, not UnitFamilyPage(key))
end
local function ResetBossPagePreviewCache()
    lastBossPreviewActive = nil
    lastArenaPreviewActive = nil
    lastCastbarPagePreviewUnit = nil
    requestSerial.boss = requestSerial.boss + 1
end
local GF_PAGE_KEYS = M.KeySetFromWords "gf_layout gf_bars gf_auras gf_indicators"
local GF_BAR_MENU_PREVIEW_KEYS = M.KeySetFromWords "opt_bars"
local GF_SECTION_MENU_PREVIEW_KEYS = {
    opt_colors = {
        colors_group_frames = true,
    },
}
local gfMenuPreviewSectionOpen = M._gfMenuPreviewSectionOpen
if type(gfMenuPreviewSectionOpen) ~= "table" then
    gfMenuPreviewSectionOpen = {}
    M._gfMenuPreviewSectionOpen = gfMenuPreviewSectionOpen
end
local function IsGroupPageKey(key)
    return GF_PAGE_KEYS[key or ""] == true
end
local function IsGFBarMenuPreviewKey(key)
    return GF_BAR_MENU_PREVIEW_KEYS[key or ""] == true
end
local function GFPreviewSectionStateKey(pageKey, sectionId)
    return tostring(pageKey or "") .. "\031" .. tostring(sectionId or "")
end
local function IsGFMenuPreviewSection(pageKey, sectionId)
    local sections = GF_SECTION_MENU_PREVIEW_KEYS[tostring(pageKey or "")]
    return sections and sections[tostring(sectionId or "")] == true
end
local function IsGFSectionMenuPreviewKey(key)
    key = tostring(key or "")
    local sections = GF_SECTION_MENU_PREVIEW_KEYS[key]
    if not sections then return false end
    for sectionId in pairs(sections) do
        if gfMenuPreviewSectionOpen[GFPreviewSectionStateKey(key, sectionId)] == true then return true end
    end
    return false
end
local function IsGFDualMenuPreviewKey(key)
    return IsGFBarMenuPreviewKey(key) or IsGFSectionMenuPreviewKey(key)
end

-- Status test mode is a temporary visual aid from the menu. Clear it when Menu2 closes so
-- runtime frames do not keep fake dead/ghost/AFK indicators after the preview is gone.
local function ResetStatusIndicatorTestModeOnMenuExit()
    local db = M.EnsureDB()
    if type(db) ~= "table" then return false end
    local changed = false
    local generalChanged = false
    db.general = (type(db.general) == "table") and db.general or {}
    if db.general.stateIconsTestMode == true then
        db.general.stateIconsTestMode = false
        changed = true
        generalChanged = true
    end
    local unitsToApply = {}
    local seenUnits = {}
    local unitPages = M.UnitPage and M.UnitPage.UNIT_PAGES
    if type(unitPages) == "table" then
        for _, page in pairs(unitPages) do
            local unit = page and page.unit
            if unit == "tot" then unit = "targettarget" end
            if unit and not seenUnits[unit] then
                seenUnits[unit] = true
                local unitConf = db[unit]
                if type(unitConf) == "table" and unitConf.stateIconsTestMode == true then
                    unitConf.stateIconsTestMode = false
                    changed = true
                    unitsToApply[#unitsToApply + 1] = unit
                elseif generalChanged then
                    unitsToApply[#unitsToApply + 1] = unit
                end
            end
        end
    end
    if not changed then return false end
    -- The combat edge refuses menu requests, but the frames still take their own refresh until the lockdown.
    local combat = M.IsConfigCombatLocked()
    for i = 1, #unitsToApply do
        local unit, reason = unitsToApply[i], "MSUF2_STATUS_TEST_MENU_EXIT"
        if combat then
            MSUF.UF.RefreshStatusIndicators(unit, reason)
        else
            M.RequestUnitDomains(unit, reason, { preview = false })
        end
    end
    return true
end
local function CurrentGFMenuScope()
    local scope = M.gfScope
    if scope == "party" or scope == "raid" or scope == "mythicraid" then return scope end
    return "party"
end
local gfScalingBreakpointPreview = M._gfScalingBreakpointPreview
if type(gfScalingBreakpointPreview) ~= "table" then
    gfScalingBreakpointPreview = {}
    M._gfScalingBreakpointPreview = gfScalingBreakpointPreview
end
local function ApplyGFScalingBreakpointTransform(gf, kind)
    local layout = gf and gf._previewLayoutFrame and gf._previewLayoutFrame[kind]
    if not (layout and layout.SetScale) then return false end
    local state = gfScalingBreakpointPreview[kind]
    local ratio = 1
    if state then
        local liveScale = type(gf.ResolveFrameScale) == "function" and tonumber(gf.ResolveFrameScale(kind)) or 1
        if not liveScale or liveScale <= 0 then liveScale = 1 end
        local targetScale = (tonumber(state.scalePct) or 100) / 100
        if targetScale < 0.5 then targetScale = 0.5 elseif targetScale > 1.5 then targetScale = 1.5 end
        ratio = targetScale / liveScale
        if ratio < 0.2 then ratio = 0.2 elseif ratio > 3 then ratio = 3 end
    end
    if layout._msufGFMenuBreakpointScale ~= ratio then
        layout._msufGFMenuBreakpointScale = ratio
        layout:SetScale(ratio)
    end
    return true
end
local function GFPreviewCount(kind)
    local state = gfScalingBreakpointPreview[kind]
    local count = state and tonumber(state.count)
    if count and count > 0 then return math.floor(count + 0.5) end
    if kind == "mythicraid" then return 20 end
    if kind == "raid" then return 30 end
    return 5
end
local BARS_MENU_PREVIEW_OPTIONS = { singleSample = true }
local function LiveRaidKind(gf)
    local kind = gf and type(gf.GetLiveRaidKind) == "function" and gf.GetLiveRaidKind() or nil
    if kind == "mythicraid" then return "mythicraid" end
    return "raid"
end
local function LiveGroupKind(gf)
    if gf and type(gf.GetLiveGroupKind) == "function" then return gf.GetLiveGroupKind() end
    if IsInRaid and IsInRaid() then return LiveRaidKind(gf) end
    if IsInGroup and IsInGroup() then return "party" end
    return nil
end
local function GroupPreviewRosterState(gf)
    local inGroup = IsInGroup and IsInGroup() and true or false
    local inRaid = IsInRaid and IsInRaid() and true or false
    local count = GetNumGroupMembers and tonumber(GetNumGroupMembers()) or 0
    if count < 0 then count = 0 end
    return inGroup, inRaid, math.floor(count + 0.5), LiveGroupKind(gf)
end
local function GroupConfEnabled(gf, kind)
    local conf = gf and type(gf.GetConf) == "function" and gf.GetConf(kind) or nil
    return conf and conf.enabled == true
end
local function LiveGroupFramesCoverKind(gf, kind)
    kind = kind == "gf_party" and "party" or (kind == "gf_raid" and "raid" or (kind == "gf_mythicraid" and "mythicraid" or kind))
    local liveKind = LiveGroupKind(gf)
    if kind == "party" then
        if not GroupConfEnabled(gf, "party") then return false end
        local conf = gf and type(gf.GetConf) == "function" and gf.GetConf("party") or nil
        return liveKind == "party" or (liveKind == nil and conf and conf.showSolo == true) or false
    elseif kind == "raid" or kind == "mythicraid" then
        return liveKind == kind and GroupConfEnabled(gf, kind)
    end
    return false
end
local GF_KINDS = { "party", "raid", "mythicraid" }
local function RestoreGFHeaders(gf)
    if InCombatLockdown and InCombatLockdown() then return end
    if gf and type(gf.UpdateGroupVisibility) == "function" then gf.UpdateGroupVisibility() end
end
local function ShowGFPreviewWhenNoLiveFrames(gf, kind, count, opts)
    if not (gf and type(gf.ShowPreview) == "function" and type(gf.HidePreview) == "function") then return false end
    local useLive
    if opts == BARS_MENU_PREVIEW_OPTIONS then
        useLive = gf.WantsLiveGroupHeader(kind)
    else
        useLive = LiveGroupFramesCoverKind(gf, kind)
    end
    if useLive then
        ApplyGFScalingBreakpointTransform(gf, kind)
        gf.HidePreview(kind)
        -- The preview itself suppresses the matching secure header. Hand live
        -- ownership back only after clearing that suppression; restoring first
        -- leaves the runtime with neither a preview nor a live header.
        RestoreGFHeaders(gf)
        return false
    end
    local shown = gf.ShowPreview(kind, count, opts) == true
    ApplyGFScalingBreakpointTransform(gf, kind)
    return shown
end

-- The global Bars page only needs one representative frame per group scope to show textures,
-- gradients, outlines, and highlights. Building the normal 5 + 30 full preview frames here
-- needlessly applies unit specs, auras, and spell indicators when the page opens.
local function ShowGFBarMenuPreviews(gf)
    if not gf then return end
    gf.HidePreview("mythicraid")
    ShowGFPreviewWhenNoLiveFrames(gf, "party", nil, BARS_MENU_PREVIEW_OPTIONS)
    ShowGFPreviewWhenNoLiveFrames(gf, "raid", nil, BARS_MENU_PREVIEW_OPTIONS)
end
local function SetGFPagePreviewFlag(active)
    MSUF.ExportPublic("MSUF2_GFPagePreviewActive", active and true or nil)
end
local function GFPreviewRuntimeActive(gf)
    if PublicGlobals.MSUF2_GFPagePreviewActive == true then return true end
    local active = gf and gf._previewActive
    return active and (active.party or active.raid or active.mythicraid) and true or false
end
local function ClearGFPreviewAnchors(gf)
    if not gf.SetPreviewAnchor then return end
    for i = 1, #GF_KINDS do gf.SetPreviewAnchor(GF_KINDS[i], nil) end
end
local function HideGFRuntimePreviews(gf, restoreHeaders)
    if not (gf and type(gf.HidePreview) == "function") then return end
    SetGFPagePreviewFlag(false)
    for i = 1, #GF_KINDS do
        gfScalingBreakpointPreview[GF_KINDS[i]] = nil
        ApplyGFScalingBreakpointTransform(gf, GF_KINDS[i])
    end
    for i = 1, #GF_KINDS do gf.HidePreview(GF_KINDS[i]) end
    ClearGFPreviewAnchors(gf)
    if restoreHeaders ~= false then RestoreGFHeaders(gf) end
end
-- The last synced inputs: active, kind, edit mode, runtime present, in group, in
-- raid, roster count and live raid kind. The sync compares them field by field.
local lastGFPreviewInputs = {}
-- The group Edit Mode preview kind setter, a core export resolved once; every
-- sync calls it.
local SetActiveGFPreviewKind = MSUF.Require("MSUF_GF_EM2_SetActivePreviewKind", FILE)

-- Page previews borrow runtime group headers only while the menu owns focus. This cache avoids
-- repeatedly hiding/restoring secure headers when the selected page key has not changed.
local function SyncGroupPagePreviewForKey(key, force)
    if InCombatLockdown and InCombatLockdown() then
        SetGFPagePreviewFlag(false)
        SetActiveGFPreviewKind(nil)
        return
    end
    local frameVisible = M.frame and M.frame.IsShown and M.frame:IsShown()
    local dualMenuPreviews = IsGFDualMenuPreviewKey(key)
    -- Group frames that are off are never shown, not even as a preview.
    local active = frameVisible and (IsGroupPageKey(key) or dualMenuPreviews) and not M.LooksPage.Off("groups")
    local gf = MSUF and MSUF.GF
    local kind = dualMenuPreviews and "bars" or CurrentGFMenuScope()
    local editMode = M.IsMSUFEditModeActive and M.IsMSUFEditModeActive() and true or false
    local hasRuntime = gf and type(gf.ShowPreview) == "function" and type(gf.HidePreview) == "function"
    local inGroup, inRaid, rosterCount, liveRaidKind = GroupPreviewRosterState(gf)
    local last = lastGFPreviewInputs
    local unchanged = last.active == active and last.kind == kind and last.editMode == editMode
        and last.runtime == hasRuntime and last.inGroup == inGroup and last.inRaid == inRaid
        and last.rosterCount == rosterCount and last.liveRaidKind == liveRaidKind
    if not unchanged then
        last.active, last.kind, last.editMode, last.runtime = active, kind, editMode, hasRuntime
        last.inGroup, last.inRaid, last.rosterCount, last.liveRaidKind = inGroup, inRaid, rosterCount, liveRaidKind
    end
    if not force and unchanged and (active or not GFPreviewRuntimeActive(gf)) then return end
    if editMode then
        SetActiveGFPreviewKind(nil)
        SetGFPagePreviewFlag(false)
        return
    end
    SetActiveGFPreviewKind((active and not dualMenuPreviews) and kind or nil)
    if not hasRuntime then
        SetGFPagePreviewFlag(active)
        return
    end
    if not active then
        HideGFRuntimePreviews(gf, true)
        return
    end
    SetGFPagePreviewFlag(true)
    RestoreGFHeaders(gf)
    ClearGFPreviewAnchors(gf)
    if dualMenuPreviews then
        ShowGFBarMenuPreviews(gf)
        return
    end
    for i = 1, #GF_KINDS do
        if kind ~= GF_KINDS[i] then gf.HidePreview(GF_KINDS[i]) end
    end
    ShowGFPreviewWhenNoLiveFrames(gf, kind, GFPreviewCount(kind))
end
local function RequestGroupPagePreviewForKey(key, force)
    RequestPagePreviewSync("group", 0.09, SyncGroupPagePreviewForKey, key, force,
        not (IsGroupPageKey(key) or IsGFDualMenuPreviewKey(key)))
end
local previousCollapsibleSectionStateChanged = M.OnCollapsibleSectionStateChanged
function M.OnCollapsibleSectionStateChanged(pageKey, sectionId, open, entry)
    if type(previousCollapsibleSectionStateChanged) == "function" then previousCollapsibleSectionStateChanged(pageKey, sectionId, open, entry) end
    if not IsGFMenuPreviewSection(pageKey, sectionId) then return end
    gfMenuPreviewSectionOpen[GFPreviewSectionStateKey(pageKey, sectionId)] = open and true or nil
    if M.activeKey == pageKey then RequestGroupPagePreviewForKey(pageKey, true) end
end
M.SyncBossPagePreviewForKey = SyncBossPagePreviewForKey
M.RequestBossPagePreviewForKey = RequestBossPagePreviewForKey
M.ResetBossPagePreviewCache = ResetBossPagePreviewCache
M.ResetStatusIndicatorTestModeOnMenuExit = ResetStatusIndicatorTestModeOnMenuExit
M.SyncGFPagePreviewForKey = SyncGroupPagePreviewForKey
M.RequestGFPagePreviewForKey = RequestGroupPagePreviewForKey
