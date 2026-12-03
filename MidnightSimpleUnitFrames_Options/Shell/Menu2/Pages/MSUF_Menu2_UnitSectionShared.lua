local addonName, MSUF = ...
MSUF = MSUF or {}
local FILE = "Shell/Menu2/Pages/MSUF_Menu2_UnitSectionShared.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
-- Core functions this page calls by their global names: required here at
-- load, called through _G so a hook installed on one later still applies.
M.RequireGlobals(FILE, {
    "MSUF_EnsureAnchorPicker",
})
local W = M.Widgets or {}
local T = M.Theme or {}
local Shared = M.UnitSectionsShared or {}
M.UnitSectionsShared = Shared
local SELF = "Shell/Menu2/Pages/MSUF_Menu2_UnitSectionShared.lua"

local Schema = M.ControlSchema
local ROW_OPTIONS = Schema.UnitOptions()
-- Chrome rows own no setting: one native widget per declaration, nothing to bind.
local function Chrome(parent, kind, id, args)
    return Schema.Build(nil, parent, { { kind, id, nil, args } })[id]
end

function Shared.DeclarePreview(widget, page, scope, label)
    if not widget then return end
    return Schema.Custom(widget, { id = "menu2." .. page .. ".unit.preview", kind = "preview",
        labelKey = label, scope = scope, applyDomain = "preview", owner = widget })
end

-- Read-only summaries stay available while section bodies are still lazy.
-- Each owner supplies exact field contracts; actions never infer settings from
-- labels, runtime search records, or the position of a widget.
function Shared.SectionFieldKeys(spec, conf, defaults)
    local keys, seen = {}, {}
    local function Add(key)
        if not seen[key] then
            seen[key] = true
            keys[#keys + 1] = key
        end
    end
    for key in tostring(spec.fields or ""):gmatch("%S+") do Add(key) end
    for prefix in tostring(spec.prefixes or ""):gmatch("%S+") do
        for _, source in ipairs({ conf or {}, defaults or {} }) do
            for key in pairs(source) do
                if type(key) == "string" and key:sub(1, #prefix) == prefix then Add(key) end
            end
        end
    end
    return keys
end

-- "Custom" header marker: a section is custom when one of its fields holds a
-- value other than the one Reset section restores. A field the defaults do not
-- carry, or one the profile leaves unset, never counts, so a fresh profile shows
-- no marker. Keys and defaults are cached per section and scope; a refresh then
-- costs one comparison per field and nothing runs per frame.
function Shared.SameSettingValue(a, b, depth)
    if a == b then return true end
    local ta, tb = type(a), type(b)
    if ta == "number" and tb == "number" then return math.abs(a - b) < 1e-6 end
    if ta ~= "table" or tb ~= "table" or depth > 4 then return false end
    for key, value in pairs(a) do
        if not Shared.SameSettingValue(value, b[key], depth + 1) then return false end
    end
    for key in pairs(b) do
        if a[key] == nil then return false end
    end
    return true
end
-- Section Reset and the custom badge compare against the factory profile, a
-- constant of the session: decode it once instead of on every Unit or Group page
-- build. Callers only read it; Reset deep-copies each value it restores.
local factoryProfile
function Shared.FactoryProfile()
    if factoryProfile then return factoryProfile end
    local create = MSUF.MSUF_CreateFactoryDefaultProfile or MSUF.Require("MSUF_CreateFactoryDefaultProfile", FILE)
    local profile = create()
    if type(profile) == "table" then factoryProfile = profile end
    return factoryProfile
end
function Shared.CachedSectionDefaults(opts, scope)
    local cache = opts._msuf2SectionDefaultsCache
    if not cache then
        cache = {}
        opts._msuf2SectionDefaultsCache = cache
    end
    local defaults = cache[scope]
    if defaults == nil then
        defaults = type(opts.defaults) == "function" and opts.defaults(scope) or false
        if type(defaults) ~= "table" then defaults = false end
        cache[scope] = defaults
    end
    return defaults or nil
end
function Shared.SectionIsCustom(spec, conf, defaults, cache)
    if type(conf) ~= "table" or type(defaults) ~= "table" then return false end
    local keys = cache.keys
    if not keys or cache.defaults ~= defaults then
        -- Only factory fields can contribute to the badge. Copy and reset
        -- still use the field union to handle old or profile-only settings.
        keys = Shared.SectionFieldKeys(spec, defaults)
        cache.keys, cache.defaults = keys, defaults
    end
    for i = 1, #keys do
        local key = keys[i]
        local default, value = defaults[key], conf[key]
        if default ~= nil and value ~= nil and not Shared.SameSettingValue(value, default, 0) then return true end
    end
    return false
end

-- opts.targets lists only frames this client can show. A target the page
-- reports as turned off (opts.targetOff) stays listed, so the player sees why
-- it cannot be picked: danger tint, "Frame disabled", not selectable.
local function OffTargetText(text)
    text = text .. " - " .. M.Tr("Frame disabled")
    local c = T.colors and T.colors.danger
    if not c then return text end
    return ("|cff%02x%02x%02x%s|r"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5), text)
end

local function CreateSectionActionPopup(ctx, spec, Close, Change, TargetChoices)
    local popup = M.CreateMenuPopupPanel(UIParent)
    popup:SetClampedToScreen(true)
    popup:SetSize(288, 174)
    local title = Chrome(popup, "font", "section.popup.title", { "GameFontHighlight", "", T.colors.text })
    title:SetPoint("TOPLEFT", popup, "TOPLEFT", 14, -12)
    title:SetWidth(242)
    title:SetWordWrap(false)
    popup.title = title
    local close = Chrome(popup, "topButton", "section.popup.close", { "x", 20, 20 })
    close:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -6, -6)
    close:SetScript("OnClick", Close)
    local reset = Chrome(popup, "topButton", "section.popup.reset", { "Reset section", 250, 24 })
    reset:SetPoint("TOPLEFT", popup, "TOPLEFT", 14, -42)
    reset:SetScript("OnClick", function() Change(nil) end)
    popup._msuf2ResetButton = reset
    reset:SetShown(spec.fields ~= nil or spec.prefixes ~= nil)
    local values, destination = TargetChoices()
    local select = Schema.Build(ctx, popup, {
        { "dropdown", "section.destination", nil, { "Copy to another frame", values, 250 },
            beforeBind = function(widget) W.MoveWidget(widget, popup, 14, -76, 250) end,
            bind = function(widget)
                widget:SetValue(destination)
                widget:SetOnValueChanged(function(value) destination = value end)
            end },
    }, ROW_OPTIONS)["section.destination"]
    local copy = Chrome(popup, "topButton", "section.popup.copy", { "Copy section", 250, 24 })
    copy:SetPoint("TOPLEFT", popup, "TOPLEFT", 14, -132)
    copy:SetScript("OnClick", function() if destination then Change(destination) end end)
    local copyAllowed = spec.noCopy ~= true and #values > 0
    select:SetShown(copyAllowed)
    copy:SetShown(copyAllowed)
    if not copyAllowed then popup:SetHeight(82) end
    popup.RefreshTargets = function()
        local choices
        choices, destination = TargetChoices()
        select:SetValues(choices)
        -- With every target off, show the first one as marked and lock Copy.
        select:SetValue(destination or (choices[1] and choices[1].value))
        W.SetControlEnabled(copy, destination ~= nil)
    end
    popup._msuf2ResetSection = function() return Change(nil) end
    popup._msuf2CopySection = function(target) return Change(target) end
    return popup
end

function Shared.RestoreSectionValues(entry, keys, dst, src, reset)
    local claimed = reset and Schema.ResetSection(entry, keys, dst, src, Shared.FactoryProfile()) or {}
    for _, key in ipairs(keys) do
        if not claimed[key] then dst[key] = M.DeepCopy(src[key]) end
    end
    if reset then Schema.ResetSection(entry, keys, dst, src, Shared.FactoryProfile(), true) end
end

local function SectionBelongsToRoot(section, root)
    while section do
        if section == root then return true end
        section = section:GetParent()
    end
    return false
end

-- Let cold page creation and exact search focus finish before reading factory
-- defaults and painting badges. One tracked task services the visible page.
local function QueueSectionBadge(page, refresh)
    local work = page._msuf2SectionBadgeWork
    if not work then
        work = { refreshers = {} }
        page._msuf2SectionBadgeWork = work
    end
    work.refreshers[refresh] = true
    if work.task and work.task.active then return end
    work.task = M.MenuTimer.After(0, function()
        page._msuf2SectionBadgeWork = nil
        if page._msuf2Invalidated then return end
        if M.activeKey ~= page.key or M.cache[page.key] ~= page or not page.wrapper:IsVisible() then
            -- Re-selecting a cached page must retry badges skipped while it was hidden.
            page._msuf2RefreshRevision = nil
            return
        end
        for callback in pairs(work.refreshers) do callback() end
    end)
end

function Shared.AttachSectionUX(ctx, opts, root)
    if not (ctx and ctx.entry) then return end
    for id, spec in pairs(opts.sections) do
        local section = ctx.entry.sections and ctx.entry.sections[id]
        local entry = section and section._msuf2CollapsibleEntry
        if entry and not entry._msuf2UXSummary and (not root or SectionBelongsToRoot(section, root)) then
            local summary = Chrome(entry.header, "font", "section.summary",
                { "GameFontHighlightSmall", "", T.colors.muted, "supporting" })
            summary:SetJustifyH("LEFT")
            summary:SetWordWrap(false)
            summary:SetMaxLines(1)
            entry._msuf2UXSummary = summary
            local popup, popupSource
            local function Close() if popup then popup:Hide() end end
            -- Hidden (search-index) builds are never shown and are rebuilt
            -- before display, so they skip the defaults snapshot entirely.
            local customCache = (spec.fields or spec.prefixes) and W.SetCollapsibleCustomBadge
                and not ctx.entry.hiddenBuild and {} or nil
            local RefreshBadge
            if customCache then
                function RefreshBadge(scope)
                    scope = scope or opts.scope()
                    W.SetCollapsibleCustomBadge(section, Shared.SectionIsCustom(spec, opts.conf(scope),
                        Shared.CachedSectionDefaults(opts, scope), customCache))
                    customCache.scope = scope
                end
            end
            local function Refresh()
                local scope = opts.scope()
                -- Summaries are composed from translated words and numbers already.
                T.SetTranslatedText(summary, spec.summary and spec.summary(opts.conf(scope), scope) or "")
                if RefreshBadge then
                    if customCache.scope == scope then
                        RefreshBadge(scope)
                    else
                        QueueSectionBadge(ctx.entry, RefreshBadge)
                    end
                end
                if entry._msuf2SectionActions then
                    W.SetControlEnabled(entry._msuf2SectionActions, not entry.featureSwitch or entry.featureSwitch:IsEnabled())
                end
                if popupSource and popupSource ~= scope then Close() end
                if entry._msuf2RefreshLayout then entry._msuf2RefreshLayout() end
            end
            M.TrackRefresh(ctx, Refresh)
            entry.header:HookScript("OnShow", Refresh)
            entry.outer:HookScript("OnHide", Close)
            if spec.fields or spec.prefixes or spec.copy then
                local more = Chrome(entry.header, "topButton", "section.actions", { "...", 24, 22 })
                if W.StyleSectionActionButton then W.StyleSectionActionButton(more) end
                more:SetPoint("RIGHT", entry.header, "RIGHT", -10, 0)
                more:SetFrameLevel(entry.header:GetFrameLevel() + 4)
                more._msuf2SkipHistoryCheckpoint = true
                M.ReserveSectionActions(entry, more, 34, true)
                local function GetPopup() return popup end
                local function Change(target)
                    if M.BlockCombatAction() or popupSource ~= opts.scope() then return false end
                    local gate = ctx.entry._msuf2FrameGate
                    if gate and gate.enabled == false then return false end
                    if entry.featureSwitch and not entry.featureSwitch:IsEnabled() then return false end
                    local source = popupSource
                    if target then
                        local allowed = false
                        for _, item in ipairs(opts.targets or {}) do if item.value == target then allowed = true end end
                        if not allowed or spec.noCopy or target == source or (spec.canCopy and not spec.canCopy(source, target)) then return false end
                        if opts.targetOff and opts.targetOff(target) then return false end
                    end
                    local success = M.RunWithHistory(target and "Copy section" or "Reset section",
                        "section:" .. ctx.key .. ":" .. id, function()
                            if target and spec.copy and opts.copy then return opts.copy(source, target, spec.copy) end
                            local defaults = not target and opts.defaults(source) or nil
                            if not target and not defaults then return false end
                            local conf = opts.conf(source)
                            local dst = target and opts.conf(target) or conf
                            local keys = Shared.SectionFieldKeys(spec, conf, target and dst or defaults)
                            local src = target and conf or defaults
                            Shared.RestoreSectionValues(entry, keys, dst, src, not target)
                            opts.apply(target or source, id)
                            return true
                        end)
                    if success == true then
                        if M.ShowStatusFeedback then M.ShowStatusFeedback(target and "Section copied" or "Section reset", "ok", 1.5) end
                        M.Refresh(ctx)
                    elseif M.ShowStatusFeedback then
                        M.ShowStatusFeedback("Action failed", "danger", 1.8)
                    end
                    Close()
                    return success
                end
                -- The destination defaults to the first target that is turned on.
                local function TargetChoices()
                    local choices, first = {}, nil
                    for _, item in ipairs(opts.targets or {}) do
                        if item.value ~= popupSource and (not spec.canCopy or spec.canCopy(popupSource, item.value)) then
                            if opts.targetOff and opts.targetOff(item.value) then
                                item = { value = item.value, text = OffTargetText(M.Tr(item.text or tostring(item.value))), translate = false, disabled = true }
                            elseif first == nil then
                                first = item.value
                            end
                            choices[#choices + 1] = item
                        end
                    end
                    return choices, first
                end
                more:SetScript("OnClick", function()
                    if popup and popup:IsShown() then
                        Close()
                        return
                    end
                    popupSource = opts.scope()
                    if not popup then
                        popup = CreateSectionActionPopup(ctx, spec, Close, Change, TargetChoices)
                        M.SetSectionPopupGetter(more, GetPopup, popup)
                    end
                    popup.RefreshTargets()
                    T.SetTranslatedText(popup.title, opts.label(popupSource) .. " · " .. (entry.label:GetText() or id))
                    popup:ClearAllPoints()
                    popup:SetPoint("TOPRIGHT", more, "BOTTOMRIGHT", 0, -4)
                    M.ApplyPopupFramePriority(popup)
                    popup:Show()
                end)
                M.SetSectionPopupGetter(more, GetPopup)
                if M.AddTooltip then M.AddTooltip(more, "Section actions", nil, { hook = true }) end
            end
            Refresh()
        end
    end
end

-- Shared helpers for Unit page sections.
-- Provides common warning notices, name-anchor filtering, badges, and small UI adapters used
-- by text/status/visual subpages without coupling them to each other's internals.
local CreateFrame = CreateFrame
local pairs = pairs
local tostring = tostring
local type = type
local WARNING_HINT = { 0.90, 0.84, 0.76, 1 }
local WARNING_NOTICE_BG = { 0.105, 0.082, 0.052, 0.34 }
local WARNING_NOTICE_TOP = { 0.48, 0.36, 0.20, 0.55 }
local WARNING_NOTICE_BOTTOM = { 0.28, 0.21, 0.12, 0.48 }
local PortableControlToken = M.PortableControlToken
local function SharedControlMeta(opts, suffix, classification)
    if type(opts) ~= "table" or not opts.controlDomain or not opts.controlPath then return nil end
    local pageKey = PortableControlToken(opts.controlPageKey or M.activeKey, "unknown")
    local domain = PortableControlToken(opts.controlDomain, "shared")
    local path = PortableControlToken(opts.controlPath, "control")
    local tail = PortableControlToken(suffix, "control")
    local semantic = domain .. "." .. path .. "." .. tail
    local resolvedClassification = opts.controlClassification or classification or "ephemeral"
    local meta = {
        controlId = "menu2." .. pageKey .. "." .. semantic,
        pageKey = pageKey,
        identityKey = semantic,
        controlPath = semantic:gsub("%.", "/"),
        classification = resolvedClassification,
        settingKey = opts.settingKey,
        setting = opts.setting,
        actionKey = opts.actionKey,
        actionFixedArgs = opts.actionFixedArgs,
        actionInputArg = opts.actionInputArg,
        searchSettingKeys = opts.searchSettingKeys,
        searchSettingKeyPatterns = opts.searchSettingKeyPatterns,
        command = opts.controlCommand,
    }
    if resolvedClassification == "action" and (suffix == "run" or tostring(suffix):match("^target%.")) then
        meta.setting = opts.copySetting or Schema.Record({ "MSUF_DB" })
    end
    -- Shared section actions inherit the owning page's live scope; the
    -- identity must not masquerade as a static Search Registry action.
    return meta
end
local function RegisterSharedControl(widget, opts, suffix, label, kind, classification)
    local meta = SharedControlMeta(opts, suffix, classification)
    if not (widget and meta and type(M.RegisterSearchWidget) == "function") then return false end
    meta.label, meta.kind = label, kind
    M.RegisterSearchWidget(widget, meta)
    return true
end
local function NotifyGuidedInteraction(widget)
    if type(M.NotifyGuidedTourControlInteraction) == "function" then
        M.NotifyGuidedTourControlInteraction(widget)
    end
end
local function IsNameRelativeAnchor(value)
    return value == "NAMERIGHT" or value == "NAMELEFT"
end
local DISABLED_NAME_ANCHOR_VALUE_CACHE = setmetatable({}, { __mode = "k" })
function Shared.DisabledNameAnchorValues(values)
    if type(values) ~= "table" then return {} end
    local cached = DISABLED_NAME_ANCHOR_VALUE_CACHE[values]
    if cached then return cached end
    local out = {}
    for i = 1, #(values or {}) do
        local item = values[i]
        if type(item) == "table" then
            local value = item.value or item.key or item[2] or item[1]
            local copy = {}
            for k, v in pairs(item) do copy[k] = v end
            copy.disabled = IsNameRelativeAnchor(value)
            out[#out + 1] = copy
        else
            out[#out + 1] = item
        end
    end
    DISABLED_NAME_ANCHOR_VALUE_CACHE[values] = out
    return out
end
function Shared.SetSectionHeaderStatus(sec, opts)
    local entry = sec and sec._msuf2CollapsibleEntry
    if not entry then return end
    T.ApplyCollapseVisual(entry.arrow, entry.hint, entry.open)
    opts = opts or {}
    if W.SetCollapsibleHeaderBaseTone then
        local bg = opts.bg
        W.SetCollapsibleHeaderBaseTone(entry, bg, bg and (bg[4] or 0.48) or nil)
    end
    if entry.label and entry.label.SetTextColor and T and T.colors and T.colors.text then
        local c = entry._msuf2HeaderDisabled and T.colors.disabled
            or (T.fontRoleColors and T.fontRoleColors.accordion or T.colors.text)
        entry.label:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    end
    if opts.labelColor and entry.label and entry.label.SetTextColor then
        local c = opts.labelColor
        entry.label:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1, c[4] or 1)
    end
    if entry.hint and entry.hint.SetText then
        if opts.hint ~= nil then
            entry.hint:SetText(opts.hint)
            if opts.hintColor and entry.hint.SetTextColor then
                local c = opts.hintColor
                entry.hint:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1, c[4] or 1)
            end
        else
            T.ApplyCollapseVisual(entry.arrow, entry.hint, entry.open)
        end
    end
    if entry._msuf2UXSummary and entry._msuf2RefreshLayout then entry._msuf2RefreshLayout() end
end
function Shared.CreateSectionNotice(sec, topY, buttonLabel, buttonWidth, gateKey)
    local notice = PixelLayoutRegion(CreateFrame("Frame", nil, sec))
    notice:SetPoint("TOPLEFT", sec, "TOPLEFT", 16, topY)
    notice:SetPoint("TOPRIGHT", sec, "TOPRIGHT", -16, topY)
    notice:SetHeight(24)
    gateKey = gateKey or "_msuf2UnitFrameGateAlwaysEnabled"
    notice[gateKey] = true
    local bg = PixelLayoutRegion(notice:CreateTexture(nil, "BACKGROUND"))
    bg:SetAllPoints()
    local coreShadow = (T.colors and T.colors.coreShadow) or { 0.006, 0.016, 0.032 }
    local coreSurface = (T.colors and T.colors.coreSurface) or { 0.014, 0.038, 0.072 }
    local coreBlue = (T.colors and T.colors.coreBlue) or { 0.095, 0.360, 0.560 }
    bg:SetColorTexture(coreShadow[1], coreShadow[2], coreShadow[3], 0.30)
    local top = PixelLayoutRegion(notice:CreateTexture(nil, "BORDER"))
    top:SetPoint("TOPLEFT", notice, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", notice, "TOPRIGHT", 0, 0)
    top:SetHeight(1)
    top:SetColorTexture(coreBlue[1], coreBlue[2], coreBlue[3], 0.42)
    local bottom = PixelLayoutRegion(notice:CreateTexture(nil, "BORDER"))
    bottom:SetPoint("BOTTOMLEFT", notice, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", notice, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(1)
    bottom:SetColorTexture(coreSurface[1], coreSurface[2], coreSurface[3], 0.48)
    local text = Chrome(notice, "font", "notice.text", { "GameFontDisableSmall", "", T.colors.dim })
    text:SetPoint("LEFT", notice, "LEFT", 12, 0)
    text:SetJustifyH("LEFT")
    local button
    if buttonLabel and buttonLabel ~= "" then
        button = Schema.Build(nil, notice, {
            { "button", "notice", nil, { buttonLabel, buttonWidth or 92, 20 },
                beforeBind = function(widget) if W.StyleTopActionButton then W.StyleTopActionButton(widget) end end },
        }).notice
        Schema.Custom(button, { id = "shared.notice.action", kind = "button", labelKey = buttonLabel,
            scope = "shared", applyDomain = "notice", owner = button, action = Schema.ButtonAction(button) })
        button:SetPoint("RIGHT", notice, "RIGHT", -2, 0)
        button[gateKey] = true
        text:SetPoint("RIGHT", notice, "RIGHT", -(buttonWidth or 92) - 20, 0)
    else
        text:SetPoint("RIGHT", notice, "RIGHT", -12, 0)
    end
    function notice:SetTone(kind)
        if kind == "warning" then
            bg:SetColorTexture(WARNING_NOTICE_BG[1], WARNING_NOTICE_BG[2], WARNING_NOTICE_BG[3], WARNING_NOTICE_BG[4])
            top:SetColorTexture(WARNING_NOTICE_TOP[1], WARNING_NOTICE_TOP[2], WARNING_NOTICE_TOP[3], WARNING_NOTICE_TOP[4])
            bottom:SetColorTexture(WARNING_NOTICE_BOTTOM[1], WARNING_NOTICE_BOTTOM[2], WARNING_NOTICE_BOTTOM[3], WARNING_NOTICE_BOTTOM[4])
            if text.SetTextColor then text:SetTextColor(WARNING_HINT[1], WARNING_HINT[2], WARNING_HINT[3], WARNING_HINT[4]) end
        else
            bg:SetColorTexture(coreShadow[1], coreShadow[2], coreShadow[3], 0.30)
            top:SetColorTexture(coreBlue[1], coreBlue[2], coreBlue[3], 0.42)
            bottom:SetColorTexture(coreSurface[1], coreSurface[2], coreSurface[3], 0.48)
            if text.SetTextColor and T.colors and T.colors.dim then text:SetTextColor(T.colors.dim[1], T.colors.dim[2], T.colors.dim[3],
                T.colors.dim[4] or 1) end
        end
    end
    function notice:SetMessage(message, tone)
        self:SetTone(tone)
        T.SetTranslatedText(text, tostring(message or ""))
    end
    notice:Hide()
    return notice, text, button
end
local COPY_POPUP_TARGET_STYLE = {
    bg = T.colors and { T.colors.coreShadow[1], T.colors.coreShadow[2], T.colors.coreShadow[3], 0.96 } or { 0.006, 0.016, 0.032, 0.96 },
    border = T.colors and { T.colors.borderSoft[1], T.colors.borderSoft[2], T.colors.borderSoft[3], 0.72 } or { 0.026, 0.070, 0.110, 0.72 },
    textColor = { 0.76, 0.86, 0.98, 1 },
    hoverBg = T.colors and { T.colors.coreSurface[1], T.colors.coreSurface[2], T.colors.coreSurface[3], 0.98 } or { 0.014, 0.038, 0.072, 0.98 },
    hoverBorder = T.colors and { T.colors.coreBlue[1], T.colors.coreBlue[2], T.colors.coreBlue[3], 0.60 } or { 0.095, 0.360, 0.560, 0.60 },
    activeBg = T.colors and { T.colors.coreSurface[1], T.colors.coreSurface[2], T.colors.coreSurface[3], 0.98 } or { 0.014, 0.038, 0.072, 0.98 },
    activeBorder = T.colors and { T.colors.coreBlue[1], T.colors.coreBlue[2], T.colors.coreBlue[3], 0.60 } or { 0.095, 0.360, 0.560, 0.60 },
    activeTextColor = { 0.88, 0.94, 1.00, 1 },
    stripe = false,
}
local function CopyPopupButton(parent, text, width, role)
    local btn
    if role == "target" then
        btn = Chrome(parent, "topButton", "copy.popup.target", { text, width, 24, COPY_POPUP_TARGET_STYLE, false })
    else
        btn = Chrome(parent, "roleButton", "copy.popup.button",
            { text, role == "danger" and "danger" or (role == "action" and "primary" or "normal"), width, 24 })
    end
    btn:SetHeight(24)
    -- Popup chrome and selectors only edit transient menu state. Let their
    -- callbacks run in combat so the owning copy action can report its own
    -- blocked result instead of being swallowed by T.Button's generic proxy.
    -- The mutating callbacks still go through RunWithHistory/BlockCombatAction.
    btn._msuf2AllowCombatClick = true
    btn._msuf2SkipHistoryCheckpoint = true
    return btn
end
-- Category switches flow top-to-bottom into a fixed number of columns. Pages keep
-- adding categories, so the grid has to grow rows instead of wrapping back onto
-- column 1 -- the old "column 1 once past rowsPerColumn" rule stacked entry 11 on
-- top of entry 6 (the last category drawn over Castbar on the Unit page). Grow the
-- panel with it so the last row still clears the All/None/run footer.
local COPY_POPUP_CATEGORY_FOOTER = 66
local function CopyPopupCategoryLayout(opts, count)
    local columns = math.max(1, tonumber(opts.categoryColumns) or 2)
    local rows = math.max(1, tonumber(opts.categoryRowsPerColumn) or 5)
    if count > rows * columns then rows = math.ceil(count / columns) end
    local topY = tonumber(opts.categoryY) or -110
    local rowHeight = tonumber(opts.categoryRowHeight) or 28
    local height = math.max(tonumber(opts.height) or 276, math.abs(topY) + (rows - 1) * rowHeight + COPY_POPUP_CATEGORY_FOOTER)
    return rows, topY, rowHeight, height
end
-- Migrated popup callers declare actual owners after scripts and metadata exist.
local function RegisterOwnedControl(widget, opts, suffix, label, kind, classification)
    local registered = RegisterSharedControl(widget, opts, suffix, label, kind, classification)
    if opts.declareControl then opts.declareControl(widget)
    elseif registered and widget._msuf2RuntimeControlRecord then Schema.Owned(widget, opts.controlDomain, "shared") end
end
local function PopulateCopyPopup(popup, opts, api, scopes, categories, targets, TargetWidth, RefreshTargets, SetAll,
    rowsPerColumn, categoryTopY, categoryRowHeight)
    local title = Chrome(popup, "font", "copy.popup.title", { "GameFontNormal", "", T.colors.accent })
    title:SetPoint("TOPLEFT", popup, "TOPLEFT", 16, -12)
    popup._title = title
    local close = CopyPopupButton(popup, "x", 20, "danger")
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -12, -8)
    close:SetScript("OnClick", function() popup:Hide() end)
    RegisterOwnedControl(close, opts, "close", "Close copy popup", "button", "ephemeral")
    local destLabel = Chrome(popup, "font", "copy.popup.destination",
        { "GameFontDisableSmall", opts.targetLabel or "Destination", T.colors.dim })
    destLabel:SetPoint("TOPLEFT", popup, "TOPLEFT", 16, opts.targetLabelY or -40)
    popup._targetBtns = {}
    for i = 1, #targets do
        local item = targets[i]
        local key = type(item) == "table" and (item.key or item.value) or item
        local label = type(item) == "table" and (item.text or item.label) or nil
        label = label or (opts.targetLabelText and opts.targetLabelText(key)) or tostring(key or "")
        local btn = CopyPopupButton(popup, label, TargetWidth(key), "target")
        btn._msuf2CopyTarget = key
        btn:SetScript("OnClick", function()
            NotifyGuidedInteraction(btn)
            if opts.onTargetClick then opts.onTargetClick(key, api, popup) end
            RefreshTargets()
        end)
        RegisterOwnedControl(btn, opts, "target." .. tostring(key), M.Format("Copy target %s", M.Tr(label)),
            "button", opts.runLabel and "ephemeral" or "action")
        popup._targetBtns[key] = btn
    end
    local catLabel = Chrome(popup, "font", "copy.popup.categories",
        { "GameFontDisableSmall", opts.categoryLabel or "Copy categories", T.colors.dim })
    catLabel:SetPoint("TOPLEFT", popup, "TOPLEFT", 16, opts.categoryLabelY or -90)
    popup._checks = {}
    for i = 1, #categories do
        local cat = categories[i]
        local col = math.floor((i - 1) / rowsPerColumn)
        local row = (i - 1) % rowsPerColumn
        local cb = Schema.Build(nil, popup, {
            { "switch", cat.key, nil,
                { cat.label, 16 + col * (opts.categoryColumnWidth or 198), categoryTopY - row * categoryRowHeight, opts.categoryWidth or 140 },
                bind = function(widget)
                    widget:SetChecked(scopes[cat.key] == true)
                    widget:SetScript("OnClick", function(self)
                        NotifyGuidedInteraction(self)
                        scopes[cat.key] = self:GetChecked() and true or false
                    end)
                    RegisterOwnedControl(widget, opts, "category." .. tostring(cat.key), cat.label, "toggle", "ephemeral")
                end,
                tip = cat.description and { cat.label, cat.description, { hook = true, titleAsLine = true } } or nil },
        }, ROW_OPTIONS)[cat.key]
        popup._checks[i] = cb
    end
    local allBtn = CopyPopupButton(popup, "All", 48, "normal")
    allBtn:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", 16, 12)
    allBtn:SetScript("OnClick", function()
        NotifyGuidedInteraction(allBtn)
        SetAll(true, opts.allFeedback or "All copy categories selected")
    end)
    RegisterOwnedControl(allBtn, opts, "categories.all", "All copy categories", "button", "ephemeral")
    local noneBtn = CopyPopupButton(popup, "None", 58, "normal")
    noneBtn:SetPoint("LEFT", allBtn, "RIGHT", 8, 0)
    noneBtn:SetScript("OnClick", function()
        NotifyGuidedInteraction(noneBtn)
        SetAll(false, opts.noneFeedback or "Copy categories cleared")
    end)
    RegisterOwnedControl(noneBtn, opts, "categories.none", "No copy categories", "button", "ephemeral")
    if opts.runLabel then
        local runBtn = CopyPopupButton(popup, opts.runLabel, opts.runWidth or 128, "action")
        runBtn:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -16, 12)
        runBtn:SetScript("OnClick", function()
            NotifyGuidedInteraction(runBtn)
            if opts.onRun then opts.onRun(api, popup) end
        end)
        RegisterOwnedControl(runBtn, opts, "run", opts.runLabel, "button", "action")
        popup._runBtn = runBtn
    end
    if type(opts.onPopupCreated) == "function" then opts.onPopupCreated(popup, api) end
end
function Shared.MakeScopeCopyPopup(anchorButton, opts)
    -- Unit and group pages both expose a "copy this scope to another scope" popup.
    -- Keep the chrome and checkbox bookkeeping here; callers keep the actual copy action
    -- local so DB writes, history keys, and preview refreshes stay page-specific.
    opts = opts or {}
    local popup
    local categories = opts.categories or {}
    local scopes = opts.scopes or {}
    local targets = opts.targets or {}
    local targetWidths = opts.targetWidths or {}
    local function SourceKey()
        return opts.sourceKey and opts.sourceKey()
    end
    local function TargetWidth(key, button)
        return targetWidths[key] or (button and button.GetWidth and button:GetWidth()) or opts.targetWidth or 48
    end
    local function SyncChecks()
        if not (popup and popup._checks) then return end
        for i = 1, #categories do
            local cat = categories[i]
            local widget, available = popup._checks[i], not opts.isCategoryAvailable or opts.isCategoryAvailable(cat.key)
            if widget then
                if opts.isCategoryAvailable then W.SetControlEnabled(widget, available) end
                widget:SetChecked(available and scopes[cat.key] == true)
            end
        end
    end
    local function SetAll(selected, feedback)
        for i = 1, #categories do
            local cat = categories[i]
            scopes[cat.key] = selected and true or false
        end
        SyncChecks()
        if feedback and M.ShowStatusFeedback then M.ShowStatusFeedback(feedback, "info", 1.15) end
    end
    local function RefreshTargets()
        if not popup then return end
        SyncChecks()
        local source = SourceKey()
        local selected = opts.selectedTarget and opts.selectedTarget(source)
        if popup._title then T.SetTranslatedText(popup._title, M.Format(opts.titleFormat or "Copy from %s", opts.sourceLabel and opts.sourceLabel(source)
            or tostring(source or ""))) end
        local x = opts.targetX or 16
        for i = 1, #targets do
            local item = targets[i]
            local key = type(item) == "table" and (item.key or item.value) or item
            local btn = popup._targetBtns and popup._targetBtns[key]
            if btn then
                local visible = not opts.isTargetVisible or opts.isTargetVisible(key, source) ~= false
                btn:SetShown(visible)
                if visible then
                    btn:ClearAllPoints()
                    btn:SetPoint("TOPLEFT", popup, "TOPLEFT", x, opts.targetY or -60)
                    x = x + TargetWidth(key, btn) + (opts.targetGap or 6)
                end
                if btn.SetActive then
                    btn:SetActive(type(selected) == "table" and selected[key] == true or selected == key)
                end
            end
        end
    end
    local api = {}
    function api.GetPopup() return popup end
    function api.Refresh()
        RefreshTargets()
    end
    function api.Hide()
        if popup then popup:Hide() end
    end
    function api.Show(anchor)
        if popup and popup:IsShown() then
            popup:Hide()
            return
        end
        if not popup then
            local rowsPerColumn, categoryTopY, categoryRowHeight, popupHeight = CopyPopupCategoryLayout(opts, #categories)
            popup = M.CreateMenuPopupPanel(UIParent)
            popup:SetSize(opts.width or 420, popupHeight)
            PopulateCopyPopup(popup, opts, api, scopes, categories, targets, TargetWidth, RefreshTargets, SetAll,
                rowsPerColumn, categoryTopY, categoryRowHeight)
        end
        api.Refresh()
        M.ApplyPopupFramePriority(popup)
        popup:ClearAllPoints()
        popup:SetPoint("TOPRIGHT", anchor or anchorButton, "BOTTOMRIGHT", 0, -8)
        popup:Show()
    end
    return api
end
-- Health change styles for the Basics dropdowns (Unit and Group): value, label,
-- tooltip. Each list row plays its style on a small sample bar while the list
-- is open (MSUF_Menu2_Dropdowns.lua); the core names the same styles
-- (MSUF_UF_Elements_LossFx.lua).
local HEALTH_CHANGE_CHOICES = {
    loss = {
        { "instant", "Instant", "Health jumps to its new value." },
        { "smooth", "Smooth", "Health glides to its new value." },
        { "chunked", "Chunked", "Health drops at once; the lost part stays lit for a moment, then fades." },
        { "smoothtrail", "Smooth with trail", "Health glides down; the lost part stays lit behind it, then fades." },
        { "slide", "Trailing", "Health drops at once; the lost part waits half a second, then slides after it." },
        { "ember", "Ember", "Health glides down; the lost part glows like embers, slides after it and burns out." },
        { "liquid", "Liquid", "Health glides down; the lost part drains after it like liquid, its surface rolling." },
        { "drop", "Falling", "Health drops at once; the lost part breaks off and falls out of the bar." },
        { "flash", "Flash", "Health drops at once; the lost part flashes bright and fades quickly." },
        { "sparks", "Sparks", "Health drops at once; sparks fly out of the lost part while it fades." },
    },
    gain = {
        { "none", "None", "Heals move the fill without an extra effect." },
        { "glow", "Golden glow", "The healed part lights up gold for a moment." },
        { "flash", "Green flash", "The healed part flashes green briefly." },
        { "sweep", "Light sweep", "A band of light runs through the healed part." },
        { "ghost", "Heal preview",
            "The new health shows pale at once and the fill glides into it. The fill always glides with this style." },
    },
    edge = {
        { "none", "None", "The fill edge stays plain." },
        { "flare", "Flare", "The fill edge flares briefly on every health change." },
        { "splash", "Splash", "A liquid wave runs along the fill edge on every health change." },
    },
}
local HEALTH_CHANGE_KEYS = { loss = "healthLossStyle", gain = "healthGainStyle", edge = "healthEdgeStyle" }
local healthChangeLists, healthChangeValid = {}, {}
for kind, rows in pairs(HEALTH_CHANGE_CHOICES) do
    local valid = {}
    for _, row in ipairs(rows) do valid[row[1]] = true end
    healthChangeValid[kind] = valid
end
--- The dropdown rows of one kind. currentConf (optional) returns the settings
--- table the dropdown edits: each row then plays its style together with the
--- frame's current picks of the other two kinds. Without it the heal and edge
--- rows play on a gliding fill.
function Shared.HealthChangeChoices(kind, currentConf)
    local items = not currentConf and healthChangeLists[kind]
    if items then return items end
    items = {}
    local others
    if currentConf then
        others = function()
            local conf = currentConf()
            return Shared.HealthChangeStyle(conf, "loss"), Shared.HealthChangeStyle(conf, "gain"),
                Shared.HealthChangeStyle(conf, "edge")
        end
    end
    for i, row in ipairs(HEALTH_CHANGE_CHOICES[kind]) do
        local style = { loss = kind == "loss" and row[1] or nil, gain = kind == "gain" and row[1] or nil,
            edge = kind == "edge" and row[1] or nil, others = others }
        items[i] = { value = row[1], text = row[2], tooltip = row[3], previewKind = "barOverlay",
            barPreview = { healthChange = style } }
    end
    if not currentConf then healthChangeLists[kind] = items end
    return items
end

-- Style colours (MSUF_UF_Elements_LossFx.lua keeps the same list): context color
-- id, label, general key prefix, default. The style a frame uses names its own.
local HEALTH_FX_COLORS = {
    { "health_fx.ember", "Ember", "healthFxEmberColor", 1, 0.55, 0.08 },
    { "health_fx.spark", "Sparks", "healthFxSparkColor", 1, 0.78, 0.38 },
    { "health_fx.glow", "Golden glow", "healthFxGlowColor", 1, 0.86, 0.45 },
    { "health_fx.flash", "Green flash", "healthFxFlashColor", 0.55, 1, 0.55 },
    { "health_fx.sweep", "Light sweep", "healthFxSweepColor", 1, 1, 0.85 },
    { "health_fx.ghost", "Heal preview", "healthFxGhostColor", 0.8, 1, 0.8 },
    { "health_fx.flare", "Flare", "healthFxFlareColor", 1, 0.95, 0.8 },
    { "health_fx.splash", "Splash", "healthFxSplashColor", 1, 0.96, 0.9 },
}
Shared.HEALTH_FX_COLORS = HEALTH_FX_COLORS
local HEALTH_FX_COLOR_OF = {
    loss = { ember = "health_fx.ember", sparks = "health_fx.spark", liquid = "health_fx.splash" },
    gain = { glow = "health_fx.glow", flash = "health_fx.flash", sweep = "health_fx.sweep", ghost = "health_fx.ghost" },
    edge = { flare = "health_fx.flare", splash = "health_fx.splash" },
}
-- Loss styles that paint the lost part in Health loss glow.
local HEALTH_LOSS_GLOW_STYLES = { chunked = true, smoothtrail = true, slide = true, liquid = true, drop = true,
    flash = true, sparks = true }
--- Appends the context color ids the frame's health change styles paint with.
function Shared.AppendHealthChangeColorRefs(conf, refs)
    local loss = Shared.HealthChangeStyle(conf, "loss")
    if HEALTH_LOSS_GLOW_STYLES[loss] then refs[#refs + 1] = "bar.health_loss" end
    local seen = {}
    for _, kind in ipairs({ "loss", "gain", "edge" }) do
        local id = HEALTH_FX_COLOR_OF[kind][Shared.HealthChangeStyle(conf, kind)]
        if id and not seen[id] then
            seen[id] = true
            refs[#refs + 1] = id
        end
    end
    return refs
end
-- After a pick the page preview plays one hit and one heal with the new style,
-- then repaints its sample. Menu only, skipped while Animate combat runs; the
-- first step waits for the preview apply the pick queued.
local HEALTH_DEMO_STEPS = { { .2, .45 }, { 1.3, .85 }, { 2.5, false } }
local healthDemoToken = 0
local healthDemoFrame
local function StopHiddenHealthDemo(frame)
    if healthDemoFrame == frame then healthDemoFrame = nil end
end
function Shared.PlayHealthChangeDemo()
    local preview = MSUF.UFPreview
    local box = preview and preview.active
    local scene = box and box._unitScene
    if not (scene and scene.StepHealth and C_Timer and C_Timer.After) or (scene.root and scene.root.animating) then return end
    local frame = scene:Frame()
    if not frame or not frame:IsVisible() then return end
    if not frame._msuf2HealthDemoHooked then
        frame:HookScript("OnHide", StopHiddenHealthDemo)
        frame._msuf2HealthDemoHooked = true
    end
    healthDemoFrame = frame
    healthDemoToken = healthDemoToken + 1
    local token = healthDemoToken
    for _, step in ipairs(HEALTH_DEMO_STEPS) do
        C_Timer.After(step[1], function()
            if token ~= healthDemoToken or healthDemoFrame ~= frame or preview.active ~= box
                or box._unitScene ~= scene or (scene.root and scene.root.animating) then return end
            if step[2] then
                scene:StepHealth(step[2])
            else
                healthDemoFrame = nil
                scene:RefreshData(false)
            end
        end)
    end
end
-- Search finds the dropdowns by the names of the toggles they replaced, too.
local HEALTH_CHANGE_KEYWORDS = {
    loss = "smooth fill chunked health loss ember trail damage animation falling flash sparks liquid magma lava",
    gain = "heal highlight heal flash healing animation golden glow light sweep heal preview",
    edge = "fill edge flare splash health change animation",
}
function Shared.RegisterHealthChangeSearch(control, kind)
    local meta = control and control._msuf2SearchMeta
    if not (meta and M.RegisterSearchWidget) then return end
    meta.keywords = HEALTH_CHANGE_KEYWORDS[kind]
    M.RegisterSearchWidget(control, meta)
end
--- The saved key of a health change dropdown ("loss", "gain" or "edge").
function Shared.HealthChangeKey(kind) return HEALTH_CHANGE_KEYS[kind] end
--- The style a frame uses now; an unset style follows the legacy fill switches the
--- same way the core compile does (MSUF_UF_Elements_LossFx.lua). Menu builds that run
--- without the unit frame engine (search index projection) read it too.
function Shared.HealthChangeStyle(conf, kind)
    conf = conf or {}
    local value = conf[HEALTH_CHANGE_KEYS[kind]]
    if healthChangeValid[kind][value] then return value end
    if kind == "loss" then
        if conf.emberFill == true then return "ember" end
        if conf.chunkedFill == true then return "chunked" end
        return conf.smoothFill == true and "smooth" or "instant"
    end
    return kind == "gain" and conf.healFlash == true and "glow" or "none"
end
-- Smooth and chunked fill exclude each other: switching one on switches its peer off.
-- family ("health" or "power") names the refresh reason and the history source.
function Shared.SetFillMode(ctx, unit, family, key, peerKey, value, reason, historyLabel, opts)
    value = value == true
    local function Write()
        local conf = M.GetUnitDB(unit)
        local changed = conf[key] ~= value
        conf[key] = value
        if value and conf[peerKey] ~= false then
            conf[peerKey] = false
            changed = true
        end
        if not changed then return false end
        M.RequestUnitDomains(unit, reason, opts)
        if M.RequestRefresh then M.RequestRefresh(ctx, "unit-" .. family .. "-fill-mode") end
        return true
    end
    return M.RunWithHistory(historyLabel, "unit:" .. tostring(unit) .. ":" .. family .. "FillMode", Write)
end
-- The page header stays pinned while a scope section scrolls.
function Shared.AttachStickyHeader(ctx, builder, sec)
    if not W.AttachStickyPageHeader then return end
    W.AttachStickyPageHeader(sec, { pageKey = ctx and ctx.key, wrapper = ctx and ctx.wrapper, gap = 4,
        builder = builder, ctx = ctx, flowGap = 8 })
end
-- One tile of a picker: a skinned button with a small label along the bottom edge.
function Shared.TileButton(parent, tileW, tileH, x, y, labelText)
    local btn = PixelLayoutRegion(CreateFrame("Button", nil, parent, T.Template and T.Template() or nil))
    btn:SetSize(tileW, tileH)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if btn.SetBackdrop then
        PixelLayoutRegion(btn, "SetBackdrop", { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1 })
    end
    local text = PixelLayoutRegion(btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
    if text.SetFont then text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", T.FontSize("micro"), "OUTLINE") end
    text:SetPoint("BOTTOM", btn, "BOTTOM", 0, 3)
    text:SetText(M.Tr(labelText))
    btn._label = text
    return btn
end
-- The Dispel Symbol style choices the Unit and Group pages offer; each caller gets its own list.
function Shared.DispelSymbolStyles()
    return M.ValueTextList(
        "BLIZZARD", "Blizzard symbol",
        "BLIZZARD_RING", "Blizzard ring + symbol",
        "BLIZZARD_BORDER", "Blizzard ring",
        "MSUF_LETTERS", "MSUF Letters",
        "MSUF_SHAPES", "MSUF Shapes",
        "MSUF_GLYPHS", "MSUF Glyphs",
        "MSUF_MINIMAL", "MSUF Minimal")
end
function Shared.Show3DPortraitWarning(fallsBackInInstanceCombat)
    local text = M.Tr("3D portraits can severely reduce performance.")
    if MSUF.Client.IsRetail and fallsBackInInstanceCombat then
        text = text .. "\n\n" .. M.Tr("During instanced combat, 3D portraits can render unreliably. MSUF automatically uses 2D portraits there.")
    end
    M.ShowPrompt("MSUF2_PORTRAIT_3D_WARNING", {
        text = text, accept = M.Tr("Okay"), single = true, showAlert = true,
    })
end
-- The portrait placement choices the Unit and Group pages offer; each caller gets its own lists.
function Shared.PortraitPlacementValues()
    local VT = M.ValueTextList
    return {
        modes = VT("ATTACHED", "Attached to bar", "DETACHED", "Detached", "OVERLAY", "Overlay on bar"),
        points = VT(
            "TOPLEFT", "Top left", "TOP", "Top", "TOPRIGHT", "Top right",
            "LEFT", "Left", "CENTER", "Center", "RIGHT", "Right",
            "BOTTOMLEFT", "Bottom left", "BOTTOM", "Bottom", "BOTTOMRIGHT", "Bottom right"),
        overlay = VT("LEFT", "Left", "CENTER", "Center", "RIGHT", "Right", "FULL", "Fill bar"),
        borderArt = VT("FLAT", "Flat", "RELIEF", "Relief"),
        borderDirection = VT("UP", "Up", "RIGHT", "Right", "DOWN", "Down", "LEFT", "Left"),
    }
end
function Shared.MakeTabFrame(parent, key, topOffset, width, store)
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, topOffset or -118)
    frame:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 12)
    frame._msuf2Width = width
    if store and key then store[key] = frame end
    return frame
end
function Shared.MakeTabFrames(parent, topOffset, width, store, ...)
    local frames = {}
    for i = 1, select("#", ...) do frames[i] = Shared.MakeTabFrame(parent, select(i, ...), topOffset, width, store) end
    return (table.unpack or unpack)(frames)
end
function Shared.PlaceDropdown(parent, control, x, y, width) return W.MoveWidget(control, parent, x, y, width or 200, "LEFT") end
function Shared.PlaceSlider(parent, control, x, y, width) W.MoveWidget(control, parent, x, y, width, "CENTER") end
function Shared.TextCard(parent, title, subtitle, x, y, width, height)
    return Schema.Build(nil, parent, {
        { "card", "shared.textCard", nil, { title, subtitle, x, y, width, height } },
    })["shared.textCard"]
end
function Shared.PreviewText(parent, text, x, y, width, color)
    local label = Chrome(parent, "text", "shared.preview.label", { "Preview", x, y, width, color or T.colors.dim })
    local value = Chrome(parent, "font", "preview.value", { "GameFontNormalSmall", text, T.colors.text })
    value:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 20)
    value:SetWidth(width or 220)
    value:SetJustifyH("LEFT")
    return label, value
end
-- These are sample inputs only. The runtime slot compiler/writers own number,
-- delimiter, percent and absorb formatting, including the final FontString sink.
function Shared.PaintTextPreview(value, modes, options)
    local state = value._msufTextPreview
    if not state then
        state = { slots = {}, parts = {} }
        state.percentFn = function() return state.percent end
        value._msufTextPreview = state
    end
    options = options or {}
    local text = MSUF.UFText
    local current, maximum, absorb = 630000, 1000000, 125000
    if options.isPower then current, maximum, absorb = 12450, 15000, 0
    elseif options.group then current, maximum, absorb = 12450, 15000, 3750 end
    state.healthMissing, state.healthAbsorb = maximum - current, absorb
    state.percent = current * 100 / maximum
    for i = #state.parts, 1, -1 do state.parts[i] = nil end
    for i = 1, 3 do
        local row = modes[options.reverse and (4 - i) or i]
        local mode = row[1]
        if options.reverse then mode = MSUF.GF.ReverseHealthTextMode(mode) end
        local nextIndex = text.AddTextSlot(state.slots, 1, value, mode, options.delimiter,
            options.short, row[2], options.decimals and 1 or 0, row[3])
        if nextIndex > 1 then
            value._aText, value._aTextPlain = nil, nil
            text.UpdateTextSlots(state.slots, 1, current, maximum, "player", state.percentFn, true, state)
            state.parts[#state.parts + 1] = value:GetText()
        end
    end
    value._aText, value._aTextPlain = nil, nil
    value:SetText(#state.parts > 0 and table.concat(state.parts, "  ") or "(none)")
end
function Shared.TextBadgeValue(value)
    return tostring(value or ""):gsub("%s*/%s*", " + ")
end
Shared.TextBadgeNumber = M.BadgeNumber
local HEALTH_ABSORB_BASE = {
    CURRENTABSORB = "CURRENT", FULLVALUEABSORB = "FULLVALUE", MAXABSORB = "MAX", DEFICITABSORB = "DEFICIT",
    CURMAXABSORB = "CURMAX", PERCENTABSORB = "PERCENT", CURPERCENTABSORB = "CURPERCENT",
    CURMAXPERCENTABSORB = "CURMAXPERCENT", MAXPERCENTABSORB = "MAXPERCENT",
    PERCENTCURABSORB = "PERCENTCUR", PERCENTMAXABSORB = "PERCENTMAX", PERCENTCURMAXABSORB = "PERCENTCURMAX",
}
local HEALTH_ABSORB_MODE = {}
for mode, base in pairs(HEALTH_ABSORB_BASE) do HEALTH_ABSORB_MODE[base] = mode end
function Shared.HealthBaseMode(mode)
    if mode == "ABSORB" then return "NONE" end
    return HEALTH_ABSORB_BASE[mode] or mode or "NONE"
end
function Shared.HealthModeHasAbsorb(mode)
    return mode == "ABSORB" or HEALTH_ABSORB_BASE[mode] ~= nil
end
function Shared.HealthModeSupportsAbsorb(mode)
    local base = Shared.HealthBaseMode(mode)
    return base == "NONE" or HEALTH_ABSORB_MODE[base] ~= nil
end
function Shared.HealthModeWithAbsorb(mode, enabled)
    local base = Shared.HealthBaseMode(mode)
    if enabled ~= true then return base end
    if base == "NONE" then return "ABSORB" end
    return HEALTH_ABSORB_MODE[base] or base
end
function Shared.HealthBaseModeValues(values)
    local filtered = {}
    for i = 1, #(values or {}) do
        local item = values[i]
        local value = item and (item.value or item.key)
        if value ~= "ABSORB" and HEALTH_ABSORB_BASE[value] == nil then filtered[#filtered + 1] = item end
    end
    return filtered
end
function Shared.MakeTextSlotState(owner, scopeKeyFn, slotTableName, moveTableName)
    -- Unit and group text pages both keep transient UI state for the selected text slot
    -- and for the "move all slots together" toggle. Keep the storage names explicit so
    -- callers preserve their existing SavedVariables-free behaviour and focus routing.
    owner = owner or M
    owner[slotTableName] = owner[slotTableName] or {}
    owner[moveTableName] = owner[moveTableName] or {}
    local function ScopeKey()
        local key = scopeKeyFn and scopeKeyFn()
        return key or "default"
    end
    local state = {}
    function state.CurrentSlot(kind)
        if M.editorTextSlot then return M.editorTextSlot end
        local byScope = owner[slotTableName][ScopeKey()]
        local slot = byScope and byScope[kind] or "center"
        return (slot == "left" or slot == "center" or slot == "right") and slot or "center"
    end
    function state.SetCurrentSlot(kind, slot)
        local key = ScopeKey()
        owner[slotTableName][key] = owner[slotTableName][key] or {}
        owner[slotTableName][key][kind] = slot or "center"
    end
    function state.SlotOffsetKeys(kind)
        return M.TextSlotOffsetKeys(kind, state.CurrentSlot(kind))
    end
    function state.SlotFontSizeKey(kind)
        return M.TextSlotFontSizeKey(kind, state.CurrentSlot(kind))
    end
    function state.FontSize(kind, conf, general, fallback)
        return MSUF.UF.Shared.ResolveTextSlotFontSize(conf, general, state.SlotFontSizeKey(kind), fallback)
    end
    function state.MoveTogether(kind)
        local byScope = owner[moveTableName][ScopeKey()]
        local value = byScope and byScope[kind]
        if value == nil then return true end
        return value == true
    end
    function state.SetMoveTogether(kind, value)
        local key = ScopeKey()
        owner[moveTableName][key] = owner[moveTableName][key] or {}
        owner[moveTableName][key][kind] = value ~= false
    end
    return state
end
function Shared.TextSlotSummary(kind, slotsByKind, readValue, modeValues, optionText)
    local slots = slotsByKind and slotsByKind[kind]
    for i = 1, #(slots or {}) do
        local slot = slots[i]
        local value = readValue and readValue(slot)
        if value and value ~= "NONE" then
            local slotText = slot[1]:sub(1, 1):upper() .. slot[1]:sub(2)
            return slotText .. ": " .. Shared.TextBadgeValue(optionText(modeValues, value))
        end
    end
    return "No slot text"
end
-- Value-text control fields in hook order with the slot each one pins: a string
-- pins that slot, true follows the kind's current slot, none leaves the focus open.
local VALUE_TEXT_HOOKS = {
    { "show" }, { "left", "left" }, { "center", "center" }, { "right", "right" },
    { "leftHidePercent", "left" }, { "centerHidePercent", "center" }, { "rightHidePercent", "right" },
    { "mode", true }, { "hidePercent", true }, { "absorb", true }, { "delimiter" }, { "moveTogether" },
    { "slot", true }, { "slotSize", true }, { "size" }, { "layer" },
}
-- The same fields in the order the text controls are returned.
local VALUE_TEXT_FIELDS = { "left", "center", "right", "leftHidePercent", "centerHidePercent", "rightHidePercent",
    "mode", "hidePercent", "absorb", "slot", "delimiter", "size", "slotSize", "moveTogether", "layer" }
function Shared.ValueTextControlSets(kind, controls, layer, hookControls, currentSlot)
    controls = controls or {}
    local delimiter = controls.delimiter or controls.separator
    local function CurrentSlotFocus() return currentSlot and currentSlot(kind) end
    local function Control(field)
        if field == "delimiter" then return delimiter end
        if field == "layer" then return layer end
        return controls[field]
    end
    local hookSpecs = {}
    for i = 1, #VALUE_TEXT_HOOKS do
        local field, focus = VALUE_TEXT_HOOKS[i][1], VALUE_TEXT_HOOKS[i][2]
        local control = Control(field)
        if control then hookSpecs[#hookSpecs + 1] = { control, focus == true and CurrentSlotFocus or focus } end
    end
    local textControls = {}
    for i = 1, #VALUE_TEXT_FIELDS do
        local control = Control(VALUE_TEXT_FIELDS[i])
        if control then textControls[#textControls + 1] = control end
    end
    if controls.reverse then
        hookSpecs[#hookSpecs + 1] = { controls.reverse }
        textControls[#textControls + 1] = controls.reverse
    end
    if hookControls then hookControls(kind, hookSpecs) end
    return textControls, {}
end
function Shared.CustomAnchorEditor(ctx, parent, opts)
    opts = opts or {}
    local x, y, width = opts.x or 14, opts.y or -104, opts.width or 200
    local label = Chrome(parent, "font", "anchor.label",
        { "GameFontHighlightSmall", opts.label or "Custom Anchor Frame", opts.labelColor or { 0.62, 0.74, 0.96, 1 } })
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    label:SetJustifyH("LEFT")
    local box = PixelLayoutRegion(CreateFrame("EditBox", nil, parent, "InputBoxTemplate"))
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 24)
    box:SetSize(width, 24)
    box:SetAutoFocus(false)
    box:SetMaxLetters(opts.maxLetters or 100)
    box:SetJustifyH("LEFT")
    box._msuf2Title, box._msuf2ControlKind = label, "textinput"
    T.SkinEditBox(box)
    local function Attach(widget) if opts.attachFocus then opts.attachFocus(widget) end end
    Attach(box)
    local function Refresh()
        if box and not box:HasFocus() then box:SetText((opts.getValue and opts.getValue()) or "") end
    end
    local function WithHistory(title, key, fn)
        M.RunWithHistory(type(title) == "function" and title() or title, type(key) == "function" and key() or key, fn)
    end
    box:SetScript("OnEnterPressed", function(self)
        if opts.canWrite and not opts.canWrite() then return end
        local value = self:GetText() or ""
        WithHistory(opts.commitTitle or "Set Anchor", opts.commitKey, function() if opts.setValue then opts.setValue(value, "commit") end end)
        self:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self)
        Refresh()
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", Refresh)
    -- Only the value box edits a setting; the Pick and Clear buttons never carry its key.
    local valueOpts = setmetatable({ settingKey = opts.valueSettingKey }, { __index = opts })
    RegisterSharedControl(box, valueOpts, "value", opts.label or "Custom Anchor Frame", "textinput", "setting")
    local function SmallButton(after, labelText, widthText, gap, danger)
        local btn = Schema.Build(ctx, parent, { { "button", "button", nil, { labelText, widthText, 24 } } }).button
        if danger and T.SkinDangerButton then
            btn = T.SkinDangerButton(btn)
        end
        btn:SetPoint("LEFT", after, "RIGHT", gap, 0)
        if T.CenterButtonLabel then
            T.CenterButtonLabel(btn)
        end
        Attach(btn)
        return btn
    end
    local pick = SmallButton(box, opts.pickLabel or "Pick", opts.pickWidth or 50, 6)
    pick:SetScript("OnClick", function()
        if opts.canWrite and not opts.canWrite() then return end
        local overlay = MSUF.Require("MSUF_EnsureAnchorPicker", SELF)()
        if not overlay then return end
        overlay._isCandidateAllowed = opts.isCandidateAllowed
        overlay._onPick = function(frameName)
            if opts.canWrite and not opts.canWrite() then return end
            WithHistory(opts.pickTitle or opts.commitTitle or "Pick Anchor", opts.pickKey or opts.commitKey,
                function()
                    if opts.setValue then opts.setValue(frameName or "", "pick") end
                    box:SetText(frameName or "")
                end)
        end
        overlay:Show()
    end)
    RegisterOwnedControl(pick, opts, "pick", opts.pickLabel or "Pick", "button", "action")
    if pick._msuf2ControlSchema then Schema.SetSetting(pick, opts.valueSetting or opts.valueSettingKey) end
    local clear = SmallButton(pick, opts.clearLabel or "Clear", opts.clearWidth or 50, 4, true)
    clear:SetScript("OnClick", function()
        if opts.canWrite and not opts.canWrite() then return end
        if opts.clearValue then opts.clearValue() elseif opts.setValue then opts.setValue("", "clear") end
        box:SetText("")
    end)
    RegisterOwnedControl(clear, opts, "clear", opts.clearLabel or "Clear", "button", "action")
    if clear._msuf2ControlSchema then Schema.SetSetting(clear, opts.valueSetting or opts.valueSettingKey) end
    M.TrackRefresh(ctx, Refresh)
    Schema.Custom(box, { id = (box._msuf2RuntimeControlRecord or {}).controlId or "shared.customAnchor",
        kind = "textinput", setting = opts.valueSetting or opts.valueSettingKey,
        labelKey = opts.label or "Custom Anchor Frame", scope = opts.controlDomain or "shared",
        applyDomain = "anchoring", owner = box, get = opts.getValue })
    if M.EditorRows and not M.EditorRows.Owns(box) then
        box._msuf2BuildEditorRow = function(rowCtx, rowParent, width, isActive)
            local rowOpts = {}
            for key, value in pairs(opts) do rowOpts[key] = value end
            rowOpts.x, rowOpts.y, rowOpts.width = 0, 0, width - (opts.pickWidth or 50) - (opts.clearWidth or 50) - 10
            rowOpts.getValue = function() if isActive() and opts.getValue then return opts.getValue() end end
            rowOpts.canWrite = function()
                return isActive() and box._msuf2AppliedEnabled ~= false and box:IsEnabled() and not M.IsConfigCombatLocked()
            end
            local row = Shared.CustomAnchorEditor(rowCtx, rowParent, rowOpts)
            row.box._msuf2ControlSchema.id = box._msuf2ControlSchema.id
            return row.box
        end
    end
    return { label = label, box = box, pick = pick, clear = clear, Refresh = Refresh }
end
function Shared.MakeDragSortRows(parent, defs, opts)
    opts = opts or {}
    defs = defs or {}
    local rowW, rowH, rowGap = opts.width or 220, opts.rowHeight or 22, opts.gap or 4
    local rowCount = opts.maxRows or #defs
    local holder = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    holder:SetPoint("TOPLEFT", parent, "TOPLEFT", opts.x or 0, opts.y or 0)
    holder:SetSize(rowW, rowCount * (rowH + rowGap))
    holder.rows, holder._enabled, holder._activeCount = {}, true, rowCount
    local function SlotY(slot) return -((slot - 1) * (rowH + rowGap)) end
    function holder:SnapRows()
        local active = self._activeCount or rowCount
        for i = 1, #self.rows do
            local row = self.rows[i]
            row.frame:ClearAllPoints()
            row.frame:SetPoint("TOPLEFT", self, "TOPLEFT", 0, SlotY(row.slotIndex))
            if row.frame._numText then row.frame._numText:SetText(tostring(row.slotIndex)) end
            if i <= active then row.frame:Show() else row.frame:Hide() end
        end
        self:SetHeight(active * (rowH + rowGap))
    end
    function holder:SetActiveCount(count)
        self._activeCount = math.max(0, math.min(rowCount, tonumber(count) or rowCount))
        self:SnapRows()
    end
    function holder:SetRowsEnabled(enabled)
        self._enabled = enabled and true or false
        for i = 1, #self.rows do
            local row = self.rows[i]
            local frame = row.frame
            frame:SetAlpha(self._enabled and (opts.enabledAlpha or 1) or (opts.disabledAlpha or 0.42))
            frame:EnableMouse(self._enabled)
            if frame._label and frame._label.SetTextColor then
                local c = self._enabled and (opts.enabledLabelColor or T.colors.text) or (opts.disabledLabelColor or T.colors.dim)
                frame._label:SetTextColor(c[1], c[2], c[3], c[4] or 1)
            end
        end
    end
    local function DragAllowed(row) return holder._enabled and (not opts.dragAllowed or opts.dragAllowed(row, holder) ~= false) end
    local function OnEnter(self)
        local row = self._msuf2DragRow
        if not DragAllowed(row) then return end
        if self.SetBackdropBorderColor then
            local c = opts.hoverBorder or (T.colors and T.colors.coreBlue) or { 0.095, 0.360, 0.560, 0.95 }
            self:SetBackdropBorderColor(c[1], c[2], c[3], c[4] or 1)
        end
        if opts.tooltip and GameTooltip then opts.tooltip(self, row, GameTooltip) end
    end
    local function OnLeave(self)
        if GameTooltip then GameTooltip:Hide() end
        if self.SetBackdropBorderColor then
            local c = opts.border or { 0.210, 0.230, 0.300, 0.78 }
            self:SetBackdropBorderColor(c[1], c[2], c[3], c[4] or 1)
        end
    end
    local function OnDragStart(self)
        local row = self._msuf2DragRow
        if not DragAllowed(row) then return end
        if GameTooltip then GameTooltip:Hide() end
        self._msuf2OldStrata = self.GetFrameStrata and self:GetFrameStrata() or nil
        if self.SetFrameStrata then self:SetFrameStrata("TOOLTIP") end
        self:StartMoving()
    end
    local function OnDragStop(self)
        local row = self._msuf2DragRow
        if not row then return end
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
        if self.SetFrameStrata and self._msuf2OldStrata then self:SetFrameStrata(self._msuf2OldStrata) end
        local _, centerY = self:GetCenter()
        local top = holder:GetTop()
        local active, bestSlot, bestDist = holder._activeCount or rowCount, 1, math.huge
        if centerY and top then
            for slot = 1, active do
                local dist = math.abs(centerY - (top + SlotY(slot) - (rowH * 0.5)))
                if dist < bestDist then bestDist, bestSlot = dist, slot end
            end
        end
        local changed = row.slotIndex ~= bestSlot
        if changed then
            for i = 1, #holder.rows do
                if holder.rows[i] ~= row and holder.rows[i].slotIndex == bestSlot then
                    holder.rows[i].slotIndex = row.slotIndex
                    break
                end
            end
            row.slotIndex = bestSlot
        end
        holder:SnapRows()
        if (changed or opts.saveAlways) and opts.onReorder then opts.onReorder(holder.rows, holder) end
    end
    for i = 1, rowCount do
        local def = defs[i] or {}
        local frame = PixelLayoutRegion(CreateFrame("Frame", nil, holder, T.Template and T.Template() or nil))
        frame:SetSize(rowW, rowH)
        frame:SetMovable(true)
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        if frame.SetBackdrop then
            local bg, border = opts.bg or { 0.055, 0.060, 0.075, 0.88 }, opts.border or { 0.210, 0.230, 0.300, 0.78 }
            PixelLayoutRegion(frame, "SetBackdrop", { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
            frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
            frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
        end
        local stripe = PixelLayoutRegion(frame:CreateTexture(nil, "ARTWORK"))
        stripe:SetPoint("LEFT", frame, "LEFT", 2, 0)
        stripe:SetSize(4, rowH - 2)
        stripe:SetColorTexture(def.r or 0.30, def.g or 0.55, def.b or 0.85, 1)
        frame._stripe = stripe
        local label = Chrome(frame, "font", "dragrow.label", { "GameFontHighlightSmall", def.label or "", T.colors.text })
        label:SetPoint("LEFT", stripe, "RIGHT", opts.labelOffsetX or 8, 0)
        label:SetJustifyH("LEFT")
        frame._label = label
        local number = Chrome(frame, "font", "dragrow.number", { "GameFontNormalSmall", tostring(i), T.colors.dim })
        number:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
        number:SetJustifyH("RIGHT")
        frame._numText = number
        frame:SetScript("OnEnter", OnEnter)
        frame:SetScript("OnLeave", OnLeave)
        frame:SetScript("OnDragStart", OnDragStart)
        frame:SetScript("OnDragStop", OnDragStop)
        RegisterOwnedControl(frame, opts, "row." .. tostring(def.key or i), def.label or tostring(def.key or i), "dragrow", "action")
        local row = { frame = frame, key = def.key or "", slotIndex = i, def = def }
        frame._msuf2DragRow, holder.rows[i] = row, row
    end
    holder:SnapRows()
    Schema.Custom(holder, { id = (opts.controlPath or "shared") .. ".dragRows", kind = "dragRows",
        labelKey = "Sorting", scope = opts.controlDomain or "shared", applyDomain = "sorting", owner = holder })
    return holder
end
