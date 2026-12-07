-- Unit editor tools with UI: the Copy to all prompt, the search registration of unit controls and the Boss and Arena
-- page previews (the engine's preview frames while the page is open, cleared in combat).
local _, MSUF = ...
local SELF = "Shell/Menu2/Tools/MSUF_Menu2_Tools_Unit.lua"
local Preview = MSUF.Require("MSUF", SELF).UF.Preview
local SetArenaPage = Preview.SetArenaPage
local SetBossPage = Preview.SetBossPage
local previewState = Preview.State
local M = MSUF.MSUF2
-- Core functions these tools call by their global names: required here at
-- load, called through _G so a hook installed on one later still applies.
M.RequireGlobals(SELF, {
    "MSUF_ApplyBossUnitframePreviewState",
    "MSUF_ApplyArenaUnitframePreviewState",
})
local C_Timer = M.MenuTimer or C_Timer
local UnitPage = M.UnitPage
local UnitControlMeta, ARENA_SLOTS = UnitPage.ControlMeta, UnitPage.ARENA_SLOTS
local function RegisterUnitControl(widget, ctx, semanticPath, label, kind, classification, extra)
    if not widget then return widget end
    local meta = UnitControlMeta(ctx, semanticPath, classification)
    meta.label, meta.kind = label, kind
    if type(extra) == "table" then
        for key, value in pairs(extra) do meta[key] = value end
    end
    if type(M.RegisterSearchWidget) == "function" then M.RegisterSearchWidget(widget, meta) end
    return widget
end
local function ConfirmCopyToAll(callback)
    if type(callback) ~= "function" then return end
    M.ShowPrompt("MSUF2_COPY_TO_ALL_CONFIRM", {
        text = M.Tr("Copy these settings to ALL unitframes?\n\nThis will overwrite existing settings on Player/Target/Focus/Boss/Pet/Target of " ..
            "Target/Focus Target/Arena/Pet Target."),
        onAccept = callback,
    })
end
local function PagePreviewInCombat()
    return (InCombatLockdown and InCombatLockdown())
        or (UnitAffectingCombat and UnitAffectingCombat("player"))
end
--- The engine's live frame reader, bound the same way every other Menu2
--- file binds it (PagePreviews, UnitPreview_Castbar, UnitPreview_Runtime).
local CoreFrame = MSUF.UF.GetFrame
local function ArenaPreviewFramesVisible()
    local sawFrame = false
    for i = 1, ARENA_SLOTS do
        local unit = "arena" .. i
        local frame = CoreFrame(unit) or _G["MSUF_" .. unit]
        if frame then
            sawFrame = true
            if frame.IsShown and not frame:IsShown() then return false end
        end
    end
    return sawFrame
end
--- Boss and Arena page preview coordinators, one state table each, working
--- against the preview globals/entry points the engine exports. While the page is
--- open the engine shows its preview frames (stateKey is the page flag in the
--- preview state, unitKey the unit flag); combat clears them at once and remembers
--- the out-of-combat rebuild. `events` and `pendingCleanup` are the page's own event
--- frame and rebuild flag, `sync` its shared sync closure.
local function PagePreviewClear(page)
    if not page.clearResolved then
        page.clearResolved = true
        page.clearFn = MSUF.Optional(page.clear)
    end
    local clear = page.clearFn
    return type(clear) == "function" and clear() == true
end
local function SyncPagePreview(page)
    local active = (previewState[page.stateKey] == true)
    if PagePreviewInCombat() then
        local cleared = PagePreviewClear(page)
        page.setPage(nil)
        if active or cleared then page.pendingCleanup = true end
        return
    end
    local apply = page.applyFn or MSUF.Require(page.apply, SELF)
    page.applyFn = apply
    apply(active, active and page.reasonOn or page.reasonOff)
end
local function NewPagePreview(page)
    page.sync = function() SyncPagePreview(page) end
    return page
end
local BOSS_PAGE = NewPagePreview({
    stateKey = "bossPage", unitKey = "boss", setPage = SetBossPage, framesVisible = M.BossPreviewFramesVisible,
    clear = "MSUF_ClearBossUnitframePreviewForCombat", apply = "MSUF_ApplyBossUnitframePreviewState",
    reasonOn = "MSUF2_BOSS_PAGE", reasonOff = "MSUF2_BOSS_PAGE_OFF",
})
local ARENA_PAGE = NewPagePreview({
    stateKey = "arenaPage", unitKey = "arena", setPage = SetArenaPage, framesVisible = ArenaPreviewFramesVisible,
    clear = "MSUF_ClearArenaUnitframePreviewForCombat", apply = "MSUF_ApplyArenaUnitframePreviewState",
    reasonOn = "MSUF2_ARENA_PAGE", reasonOff = "MSUF2_ARENA_PAGE_OFF",
})
local function EnsurePagePreviewEvents(page)
    if page.events then return page.events end
    local events = CreateFrame("Frame")
    page.events = events
    events:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then
            -- Another Menu2 coordinator may already have cleared the global
            -- flag. Always run the frame handoff and remember the OOC rebuild.
            PagePreviewClear(page)
            page.setPage(nil)
            page.pendingCleanup = true
            return
        end
        if event == "PLAYER_REGEN_ENABLED" and page.pendingCleanup then
            page.pendingCleanup = nil
            SyncPagePreview(page)
            if previewState[page.stateKey] ~= true then self:UnregisterAllEvents() end
            return
        end
        if previewState[page.stateKey] == true then SyncPagePreview(page) end
    end)
    return events
end
local function SetPagePreviewActive(page, active)
    active = active and true or false
    if active and PagePreviewInCombat() then
        PagePreviewClear(page)
        page.setPage(nil)
        page.pendingCleanup = nil
        if page.events then page.events:UnregisterAllEvents() end
        return
    end
    local current = previewState[page.stateKey] == true
    if current == active then
        if active and not PagePreviewInCombat() and not page.framesVisible() then SyncPagePreview(page) end
        if not active and previewState[page.unitKey] == true and not PagePreviewInCombat() then SyncPagePreview(page) end
        return
    end
    page.setPage(active or nil)
    local events = EnsurePagePreviewEvents(page)
    if active then
        page.pendingCleanup = nil
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    elseif PagePreviewInCombat() then
        page.pendingCleanup = true
        events:UnregisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    else
        page.pendingCleanup = nil
        events:UnregisterAllEvents()
    end
    SyncPagePreview(page)
    if active then
        C_Timer.After(0, page.sync)
        C_Timer.After(0.12, page.sync)
    end
end
local function SetBossPagePreviewActive(active) return SetPagePreviewActive(BOSS_PAGE, active) end
local function SetArenaPagePreviewActive(active) return SetPagePreviewActive(ARENA_PAGE, active) end
M.Assign(UnitPage, {
    RegisterControl = RegisterUnitControl,
    ConfirmCopyToAll = ConfirmCopyToAll,
    SetBossPagePreviewActive = SetBossPagePreviewActive,
    SetArenaPagePreviewActive = SetArenaPagePreviewActive,
})
