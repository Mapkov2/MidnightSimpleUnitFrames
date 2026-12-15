-- Group editor tools with UI: the scope Copy To popup, the section header and badge helpers and the search registration
-- of the group controls. The settings, copy rules and scope state they use are the group model's (Model/MSUF_Menu2_Model_Group.lua).
local _, MSUF = ...
local M = MSUF.MSUF2
local GroupPage = M.GroupPage
local Parts = M.GroupPageParts
local W = M.Widgets
local Schema = M.ControlSchema
local T = M.Theme
local Shared = M.UnitSectionsShared or {}
local GroupControlMeta, CurrentScope, ScopeLabel = GroupPage.ControlMeta, GroupPage.CurrentScope, GroupPage.ScopeLabel
local ScopeShortLabel, RefreshContext, CopyGroupSettings = Parts.ScopeShortLabel, GroupPage.RefreshContext, GroupPage.CopyGroupSettings
local GF_COPY_CATEGORIES, SCOPE_VALUES = GroupPage.GF_COPY_CATEGORIES, GroupPage.SCOPE_VALUES
local GROUP_SECTION_HEADER_BG = { 0.060, 0.070, 0.130, 0.48 }
local GROUP_SECTION_HEADER_TINTED_BG = { 0, 0, 0, 0.48 }
local function GroupSectionHeaderColor()
    -- Preset headers keep the builder's palette and opacity after lazy build.
    if T.classicAtlas or T.menuAppearancePreset == "midnightDark" then return nil end
    if T.MenuAccentSurfacesTinted and T.MenuAccentSurfacesTinted() then
        local color = T.colors and T.colors.coreSurface
        if color then
            GROUP_SECTION_HEADER_TINTED_BG[1] = color[1]
            GROUP_SECTION_HEADER_TINTED_BG[2] = color[2]
            GROUP_SECTION_HEADER_TINTED_BG[3] = color[3]
            return GROUP_SECTION_HEADER_TINTED_BG
        end
    end
    return GROUP_SECTION_HEADER_BG
end
local function RegisterGroupControl(widget, ctx, semanticPath, label, kind, classification, extra)
    if not widget then return widget end
    local meta = GroupControlMeta(ctx, semanticPath, classification)
    meta.label, meta.kind = label, kind
    if type(extra) == "table" then
        for key, value in pairs(extra) do meta[key] = value end
    end
    if type(M.RegisterSearchWidget) == "function" then M.RegisterSearchWidget(widget, meta) end
    if meta.command and meta.command.write then M.RegisterRuntimeControl(widget, meta, "schema-command") end
    return widget
end
local function SetSectionHeaderStatus(sec, opts)
    if not Shared.SetSectionHeaderStatus then return end
    if not (opts and opts.bg) then opts = M.Assign({ bg = GroupSectionHeaderColor() }, opts) end
    Shared.SetSectionHeaderStatus(sec, opts)
end
local function SetSectionBadges(sec, specs)
    if W and W.SetCollapsibleBadges then
        if sec then sec._msuf2CollapsibleBadgesOnlyWhenOpen = true end
        W.SetCollapsibleBadges(sec, specs or {})
    end
end
local function SetSectionBadgesAndStatus(sec, specs, status)
    SetSectionBadges(sec, specs)
    SetSectionHeaderStatus(sec, status)
end
local TrackSectionRefresh = M.TrackCollapsibleRefresh
local OnOffBadge, BadgeNumber = M.OnOffBadge, M.BadgeNumber
local function NewScopeCopyPopup(ctx, copy)
    local destination
    return Shared.MakeScopeCopyPopup(copy, {
        controlDomain = "group",
        controlPageKey = ctx and ctx.key,
        controlPath = "copy",
        declareControl = function(widget) Schema.Owned(widget, "group", "copy") end,
        width = 430,
        height = 334,
        categories = GF_COPY_CATEGORIES,
        scopes = M.gfCopyScopes,
        targets = SCOPE_VALUES,
        targetWidth = 172,
        sourceKey = CurrentScope,
        sourceLabel = ScopeLabel,
        targetLabelText = ScopeShortLabel,
        isTargetVisible = function(kind, source) return kind ~= source end,
        categoryRowsPerColumn = 6,
        categoryColumnWidth = 205,
        categoryWidth = 188,
        categoryLabel = "Keeps position and visibility",
        runLabel = "Copy selected",
        requireTarget = true,
        selectedTarget = function() return destination end,
        onPopupCreated = function(popup)
            popup._msuf2GuidedNoScroll = true
            popup:HookScript("OnHide", function() destination = nil end)
        end,
        onTargetClick = function(kind) destination = kind end,
        onRun = function(_, popup)
            local source, kind = CurrentScope(), destination
            if not kind or source == kind or M.BlockCombatAction() then return end
            local function RunCopy() return CopyGroupSettings(source, kind, M.gfCopyScopes) end
            if not M.RunWithHistory("Copy Group Settings", "group:copy:" .. source .. ":" .. kind, RunCopy) then return end
            popup:Hide()
            RefreshContext(ctx)
            M.GroupEditor.Open(kind)
            if M.ShowStatusFeedback then M.ShowStatusFeedback(M.Format("Copied to %s", ScopeShortLabel(kind)), "ok", 1.3, true) end
        end,
    })
end
M.Assign(GroupPage, {
    NewScopeCopyPopup = NewScopeCopyPopup,
    RegisterControl = RegisterGroupControl,
    SetSectionBadgesAndStatus = SetSectionBadgesAndStatus,
    TrackSectionRefresh = TrackSectionRefresh,
    OnOffBadge = OnOffBadge,
    BadgeNumber = BadgeNumber,
})
