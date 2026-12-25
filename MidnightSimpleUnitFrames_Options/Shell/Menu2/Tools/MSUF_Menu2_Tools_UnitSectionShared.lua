-- Unit and group editor tools with UI: the section header status, the scope copy popup, the health change demo, the 3D
-- portrait warning, the custom anchor editor and the drag-sort rows. Suite pages open the popup and the rows through
-- M.UnitSectionsShared (MakeScopeCopyPopup, MakeDragSortRows), the table the model file
-- (Model/MSUF_Menu2_Model_UnitSectionShared.lua) creates.
local _, MSUF = ...
local FILE = "Shell/Menu2/Tools/MSUF_Menu2_Tools_UnitSectionShared.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local M = MSUF.MSUF2
-- Core functions these tools call by their global names: required here at
-- load, called through _G so a hook installed on one later still applies.
M.RequireGlobals(FILE, {
    "MSUF_EnsureAnchorPicker",
})
local W = M.Widgets or {}
local T = M.Theme or {}
local Shared = M.UnitSectionsShared

local Schema = M.ControlSchema
local ROW_OPTIONS = Schema.UnitOptions()
-- Chrome rows own no setting: one native widget per declaration, nothing to bind.
local function Chrome(parent, kind, id, args)
    return Schema.Build(nil, parent, { { kind, id, nil, args } })[id]
end

local CreateFrame = CreateFrame
local tostring = tostring
local type = type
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
    if opts.onlyCategories then destLabel:Hide() end
    popup._targetBtns = {}
    for i = 1, #targets do
        local item = targets[i]
        local key = type(item) == "table" and (item.key or item.value) or item
        local label = type(item) == "table" and (item.text or item.label) or nil
        label = label or (opts.targetLabelText and opts.targetLabelText(key)) or tostring(key or "")
        local btn = CopyPopupButton(popup, label, TargetWidth(key), "target")
        btn._msuf2CopyTarget = key
        btn:SetScript("OnClick", function()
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
                        scopes[cat.key] = self:GetChecked() and true or false
                        if opts.onlyCategories or opts.requireTarget then api.Refresh() end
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
        SetAll(true, opts.allFeedback or "All copy categories selected")
    end)
    RegisterOwnedControl(allBtn, opts, "categories.all", "All copy categories", "button", "ephemeral")
    local noneBtn = CopyPopupButton(popup, "None", 58, "normal")
    noneBtn:SetPoint("LEFT", allBtn, "RIGHT", 8, 0)
    noneBtn:SetScript("OnClick", function()
        SetAll(false, opts.noneFeedback or "Copy categories cleared")
    end)
    RegisterOwnedControl(noneBtn, opts, "categories.none", "No copy categories", "button", "ephemeral")
    -- An individual field uses the same recipients and Run button as the category list.
    function api.SetCategoriesShown(shown)
        for _, check in ipairs(popup._checks) do W.SetControlShown(check, shown) end
        allBtn:SetShown(shown)
        noneBtn:SetShown(shown)
    end
    if opts.runLabel then
        local runBtn = CopyPopupButton(popup, opts.runLabel, opts.runWidth or 128, "action")
        runBtn:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -16, 12)
        runBtn:SetScript("OnClick", function()
            if opts.onRun then opts.onRun(api, popup) end
        end)
        RegisterOwnedControl(runBtn, opts, "run", opts.runLabel, "button", "action")
        popup._runBtn = runBtn
    end
    if type(opts.onPopupCreated) == "function" then opts.onPopupCreated(popup, api) end
end
local function LayoutCopyTargets(api, opts, targets, width, source)
    local D, popup, Label = M.CopyDialog, api.GetPopup(), opts.sourceLabel
    local rows, x, y = { {} }, 16, 73
    local first, peer, known = nil, api.peer, false
    local picked = opts.selectedTarget(source)
    local names = {}
    for _, t in ipairs(targets) do
        local visible = (not opts.isTargetVisible or opts.isTargetVisible(t.key, source))
            and not (api.from and t.key == "all")
        t.button:SetShown(visible)
        if visible then
            if opts.dynamicLabels then
                local label = opts.targetLabelText(t.key)
                t.button:SetText(label)
                local text = t.button._msuf2Label
                t.width = math.min(width - 32, math.max(50, math.ceil(text:GetUnboundedStringWidth()) + 15))
            end
            first = first or t.key
            if peer == t.key then known = true end
            if x + t.width > width - 16 and #rows[#rows] > 0 then
                rows[#rows + 1], x = {}, 16
            end
            local row = rows[#rows]
            row[#row + 1] = t
            x = x + t.width + 4
        end
    end
    if not known then api.peer = first end
    if api.from then picked = api.peer end
    for _, row in ipairs(rows) do
        local room = width - 32 - (#row - 1) * 4
        for _, t in ipairs(row) do room = room - t.width end
        x = 16
        for _, t in ipairs(row) do
            local valid = not api.single or not opts.isTargetAvailable or opts.isTargetAvailable(t.key, api.field)
            if opts.isTargetAvailable then W.SetControlEnabled(t.button, valid) end
            local on = valid and (type(picked) == "table" and picked[t.key] == true or picked == t.key)
            if on then names[#names + 1] = t.key == "all" and M.Tr("All") or Label(t.key) end
            t.button:SetActive(on)
            local w = t.width + room / #row
            t.button:SetWidth(w)
            D.Place(t.button, popup, x, y)
            x = x + w + 4
        end
        y = y + 28
    end
    return y + 6, picked, names
end
local function SingleChoice(api, opts, width, y)
    local D, popup = M.CopyDialog, api.GetPopup()
    local picker = popup.picker
    local choices, field = opts.singleChoices(api.source, api.target, api.from)
    for _, item in ipairs(choices) do
        if item.value == api.field then field = item end
    end
    -- A different source must never silently select another setting.
    if not api.field then field = choices[1] end
    if field then api.field = field.value end
    popup.singleField = api.field
    picker:SetValues(choices)
    picker:SetValue(api.field)
    D.Place(picker, popup, 13, y + 3)
    W.SetControlShown(picker, true)
    popup.value:SetText(field and field.display or "")
    D.Place(popup.value, popup, width - 124, y + 6)
    popup.value:Show()
    return field
end
local function PreviewTargets(api, opts, targets, field, y)
    local popup, lines = api.GetPopup()
    if field and opts.singleValue and field.display then
        lines = {}
        local function Add(dst)
            local old = opts.singleValue(dst, api.field)
            if not old then return end
            local value = old ~= field.display and old .. " -> " .. field.display or old
            lines[#lines + 1] = opts.sourceLabel(dst) .. "  " .. value
        end
        if api.from then
            if opts.isTargetAvailable(api.source, api.field) then Add(api.fixed) end
        else
            for _, item in ipairs(targets) do
                local key = item.key
                if key ~= "all" and item.button:IsShown() and api.target[key] and opts.isTargetAvailable(key, api.field) then Add(key) end
            end
        end
    end
    return M.CopyDialog.Comparison(popup, y, lines)
end
local function CopyFooter(api, opts, y, names, count, total, field)
    local D, popup, Label = M.CopyDialog, api.GetPopup(), opts.sourceLabel
    local multi, name = opts.multiple, names[1]
    local path = name or M.Tr("None")
    if #names > 1 then path = table.concat(names, ", ") end
    local fixed = Label(api.fixed)
    local action = M.Tr("Copy")
    if name then
        if api.from then action = M.Format("Copy from %s", name)
        elseif #names == 1 then action = M.Format("Copy to %s", name)
        else action = M.Format(multi, #names) end
    end
    if #names > 2 then path = action
    else path = api.from and path .. "  >  " .. fixed or fixed .. "  >  " .. path end
    local detail = field and (field.text .. "  " .. field.display) or M.Format("%d of %d selected", count, total)
    if opts.note and not field then detail = M.Tr(opts.note) end
    api.ready = name ~= nil and (opts.fixedSetting ~= nil or api.single and field ~= nil or not api.single and count > 0)
    D.Bottom(popup, y, count, not api.single and total or nil, path, detail, action, api.ready)
end
-- Direction is a property of the dialog, not the editor selection. The owner still validates
-- each pair, computes its available categories and performs the complete history transaction.
local function CompactCopy(anchorButton, opts)
    local D, popup = M.CopyDialog
    local api, targets, checks = {}, {}, {}
    local width = math.max(456, opts.width or 0)
    local function Pick(key)
        if api.single and opts.isTargetAvailable and not opts.isTargetAvailable(key, api.field) then return end
        if api.from then api.peer = key else opts.onTargetClick(key, api, popup) end
        api.Refresh()
    end
    local function SetTargets(none)
        local picked = opts.selectedTarget(opts.sourceKey())
        for _, target in ipairs(targets) do
            if target.button:IsShown() and (picked[target.key] == true) == none
                and (none or not api.single or not opts.isTargetAvailable or opts.isTargetAvailable(target.key, api.field)) then
                opts.onTargetClick(target.key, api, popup)
            end
        end
        api.Refresh()
    end
    local function SetChecks(on)
        for i, cat in ipairs(opts.categories) do
            if not on or checks[i].available then opts.scopes[cat.key] = on end
        end
        api.Refresh()
    end
    local Label = opts.sourceLabel
    function api.Refresh()
        if not popup then return end
        local fixed = opts.sourceKey()
        if fixed ~= api.fixed then popup:Hide() return end
        local y, picked, names = LayoutCopyTargets(api, opts, targets, width, fixed)
        if api.from then api.source, api.target = picked, fixed
        else api.source, api.target = fixed, picked end
        if opts.onPair and #names > 0 then opts.onPair(api.source, api.target) end
        D.Top(popup, M.Tr(opts.copyTitle) .. "  /  " .. Label(fixed), api.from, opts.multiple, #names)
        y = D.What(popup, y, api.single)
        local count, total, field = 0, 0
        if not api.single then popup.singleField = nil end
        for i, cat in ipairs(opts.categories) do
            local check = checks[i]
            local valid, why = true
            if opts.isCategoryAvailable then valid, why = opts.isCategoryAvailable(cat.key) end
            check.available = valid
            W.SetControlShown(check, not api.single)
            if not api.single then
                W.MoveWidget(check, popup, 13 + ((i - 1) % 2) * math.floor((width - 22) / 2), -y - math.floor((i - 1) / 2) * 28)
                W.SetControlEnabled(check, valid)
                W.SetControlDisabledReason(check, not valid and why or nil)
                check:SetChecked(valid and opts.scopes[cat.key] == true)
                if valid then total = total + 1 end
                if valid and opts.scopes[cat.key] then count = count + 1 end
            end
        end
        if opts.fixedSetting then
            popup.what:SetText(M.Tr("What to copy") .. "    " .. opts.fixedSetting())
        elseif api.single then
            field = SingleChoice(api, opts, width, y)
            y = y + 45
        else
            if popup.picker then W.SetControlShown(popup.picker, false) popup.value:Hide() end
            y = y + math.ceil(#checks / 2) * 28
        end
        if opts.singleValue then y = PreviewTargets(api, opts, targets, field, y) end
        CopyFooter(api, opts, y, names, count, total, field)
    end
    local function Build()
        popup = M.CreateMenuPopupPanel(UIParent, { solid = true })
        popup:Hide()
        D.New(popup, width, {
            direction = function(from) api.from = from api.Refresh() end,
            checks = SetChecks, targets = opts.multiple and SetTargets,
            single = opts.singleChoices and function(on) api.single = on api.Refresh() end,
            run = function()
                if not popup:IsShown() or M.BlockCombatAction() or api.fixed ~= opts.sourceKey() then popup:Hide() return end
                if api.ready then opts.onRun(api, popup) end
            end,
        })
        popup._targetBtns, popup._checks, popup._runBtn = {}, checks, popup.run
        RegisterOwnedControl(popup.run, opts, "run", opts.runLabel, "button", "action")
        RegisterOwnedControl(popup.close, opts, "close", "Close copy popup", "button", "ephemeral")
        for _, item in ipairs(opts.targets) do
            local key = type(item) == "table" and (item.value or item.key) or item
            if key ~= "all" or not opts.multiple then
                local name = type(item) == "table" and item.text or opts.targetLabelText(key)
                local btn = D.Action(popup, name, 70, function() Pick(key) end)
                local caption = btn._msuf2Label
                local size = math.ceil(caption.GetUnboundedStringWidth and caption:GetUnboundedStringWidth() or caption:GetStringWidth())
                btn._msuf2CopyTarget = key
                targets[#targets + 1] = { key = key, button = btn, width = math.min(width - 26, math.max(28, size + 14)) }
                popup._targetBtns[key] = btn
                RegisterOwnedControl(btn, opts, "target." .. tostring(key), M.Format("Copy target %s", M.Tr(name)), "button", "ephemeral")
                if key ~= "all" then M.AddTooltip(btn, function() return Label(key) end, nil, { hook = true }) end
            end
        end
        for i, cat in ipairs(opts.categories) do
            checks[i] = Schema.Build(nil, popup, {
                { "toggle", cat.key, nil, { cat.label, 13, -120, math.floor(width / 2) - 50 },
                  bind = function(widget)
                      widget._msuf2SkipHistoryCheckpoint = true
                      widget:SetScript("OnClick", function(self)
                          opts.scopes[cat.key] = self:GetChecked() == true
                          api.Refresh()
                      end)
                      RegisterOwnedControl(widget, opts, "category." .. tostring(cat.key), cat.label, "toggle", "ephemeral")
                  end,
                  tip = cat.description and { cat.label, cat.description, { hook = true, titleAsLine = true } } or nil },
            }, ROW_OPTIONS)[cat.key]
        end
        if opts.singleChoices then
            local picker = W.Dropdown(popup, "", {}, width - 148)
            picker._msuf2SkipHistoryCheckpoint = true
            picker:SetOnValueChanged(function(value) api.field = value api.Refresh() end)
            popup.picker = picker
            popup.value = T.Font(popup, "GameFontNormal", "", T.colors.accent, "control")
            popup.value:SetWidth(110)
            popup.value:SetJustifyH("RIGHT")
        end
    end
    function api.GetPopup() return popup end
    function api.Hide() if popup then popup:Hide() end end
    function api.Show(anchor, from)
        if popup and popup:IsShown() then popup:Hide() return end
        if M.BlockCombatAction() then return end
        if not popup then Build() end
        local fixed = opts.sourceKey()
        if api.fixed ~= fixed then api.field = nil end
        api.fixed, api.from, api.single = fixed, from == true, false
        popup.ownerButton = anchor or anchorButton
        api.Refresh()
        M.ApplyPopupFramePriority(popup)
        if M.frame then popup:SetScale(M.frame:GetEffectiveScale() / UIParent:GetEffectiveScale()) end
        popup:ClearAllPoints()
        popup:SetPoint("TOPRIGHT", popup.ownerButton, "BOTTOMRIGHT", 0, -8)
        popup:Show()
    end
    return api
end

function Shared.MakeScopeCopyPopup(anchorButton, opts)
    if opts and opts.copyTitle then return CompactCopy(anchorButton, opts) end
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
        local any = false
        for i = 1, #categories do
            local cat = categories[i]
            local widget, available, why = popup._checks[i], true, nil
            if opts.isCategoryAvailable then available, why = opts.isCategoryAvailable(cat.key) end
            if widget then
                -- A destination that cannot take the copy greys with the reason it gives (UX12 C8-29: "Frame is off").
                if opts.isCategoryAvailable then
                    W.SetControlEnabled(widget, available)
                    W.SetControlDisabledReason(widget, not available and why or nil)
                end
                widget:SetChecked(available and scopes[cat.key] == true)
                any = any or available and scopes[cat.key] == true
            end
        end
        if popup._runBtn and (opts.onlyCategories or opts.requireTarget) then
            local ready = any and (not opts.requireTarget or opts.selectedTarget(SourceKey()) ~= nil)
            W.SetControlEnabled(popup._runBtn, ready)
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
            popup = M.CreateMenuPopupPanel(UIParent, { solid = true })
            popup:SetSize(opts.width or 420, popupHeight)
            if opts.onlyCategories then popup:SetClampedToScreen(true) end
            PopulateCopyPopup(popup, opts, api, scopes, categories, targets, TargetWidth, RefreshTargets, SetAll,
                rowsPerColumn, categoryTopY, categoryRowHeight)
        end
        api.Refresh()
        M.ApplyPopupFramePriority(popup)
        -- On UIParent, at the menu's scale (as the Copy window).
        if M.frame then popup:SetScale(M.frame:GetEffectiveScale() / UIParent:GetEffectiveScale()) end
        popup:ClearAllPoints()
        popup:SetPoint("TOPRIGHT", anchor or anchorButton, "BOTTOMRIGHT", 0, -8)
        popup:Show()
    end
    return api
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
function Shared.StopHealthChangeDemo()
    healthDemoFrame = nil
    healthDemoToken = healthDemoToken + 1
end
function Shared.PlayHealthChangeDemo()
    local preview = MSUF.UFPreview
    local box = preview and preview.active
    local scene = box and box._unitScene
    if not (scene and scene.StepHealth) or (scene.root and scene.root.animating) then return end
    local frame = scene:Frame()
    if not frame or not frame:IsVisible() then return end
    if not frame._msuf2HealthDemoHooked then
        frame:HookScript("OnHide", StopHiddenHealthDemo)
        frame._msuf2HealthDemoHooked = true
    end
    healthDemoFrame = frame
    healthDemoToken = healthDemoToken + 1
    local token = healthDemoToken
    -- Menu timers: the window hide cancels the steps that have not run yet.
    for _, step in ipairs(HEALTH_DEMO_STEPS) do
        M.MenuTimer.After(step[1], function()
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
function Shared.Show3DPortraitWarning(fallsBackInInstanceCombat)
    local text = M.Tr("3D portraits can severely reduce performance.")
    if MSUF.Client.IsRetail and fallsBackInInstanceCombat then
        text = text .. "\n\n" .. M.Tr("During instanced combat, 3D portraits can render unreliably. MSUF automatically uses 2D portraits there.")
    end
    M.ShowPrompt("MSUF2_PORTRAIT_3D_WARNING", {
        text = text, accept = M.Tr("Okay"), single = true, showAlert = true,
    })
end
function Shared.CustomAnchorEditor(ctx, parent, opts)
    opts = opts or {}
    local x, y, width = opts.x or 14, opts.y or -104, opts.width or 200
    -- The label is the box's title, in the title's text role; in an editor row both stand where a titled row's title and
    -- field do (Theme.editorRow).
    local field = parent._msuf2FieldTop
    if field then y = y - T.editorRow.pad end
    local label = Chrome(parent, "font", "anchor.label",
        { "GameFontHighlightSmall", opts.label or "Custom Anchor Frame", opts.labelColor or { 0.62, 0.74, 0.96, 1 }, "control" })
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    label:SetJustifyH("LEFT")
    local box = PixelLayoutRegion(CreateFrame("EditBox", nil, parent, "InputBoxTemplate"))
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - (field or W.TEXT_INPUT_OFFSET))
    box:SetSize(width, T.controlHeights.input)
    box:SetAutoFocus(false)
    box:SetMaxLetters(opts.maxLetters or 100)
    box:SetJustifyH("LEFT")
    box._msuf2Title, box._msuf2ControlKind = label, "textinput"
    T.SkinEditBox(box)
    local function Attach(widget) if opts.attachFocus then opts.attachFocus(widget) end end
    Attach(box)
    local pick, clear
    local function CustomName() return opts.getValue and opts.getValue() or "" end
    local function Refresh()
        local value = CustomName()
        if not box:HasFocus() then box:SetText(value) end
        local enabled = not opts.canWrite or opts.canWrite()
        W.SetControlEnabled(box, enabled)
        W.SetControlEnabled(pick, enabled)
        W.SetControlEnabled(clear, enabled and value ~= "")
    end
    local function WithHistory(title, key, fn)
        M.RunWithHistory(type(title) == "function" and title() or title, type(key) == "function" and key() or key, fn)
    end
    box:HookScript("OnEditFocusGained", function(self) self._msuf2EditProfile = MSUF.ProfileRuntime.Identity() end)
    box:SetScript("OnEnterPressed", function(self)
        if opts.canWrite and not opts.canWrite() then return end
        local value = self:GetText() or ""
        if value == "" and CustomName() == "" or W.TypedForOtherProfile(self) then self:ClearFocus() return end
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
    pick = SmallButton(box, opts.pickLabel or "Pick", opts.pickWidth or 50, 6)
    pick:SetScript("OnClick", function()
        if opts.canWrite and not opts.canWrite() then return end
        local overlay = MSUF.Require("MSUF_EnsureAnchorPicker", FILE)()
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
        M.ShowAnchorPicker(overlay)
    end)
    RegisterOwnedControl(pick, opts, "pick", opts.pickLabel or "Pick", "button", "action")
    if pick._msuf2ControlSchema then Schema.SetSetting(pick, opts.valueSetting or opts.valueSettingKey) end
    clear = SmallButton(pick, opts.clearLabel or "Clear", opts.clearWidth or 50, 4, true)
    clear:SetScript("OnClick", function()
        if opts.canWrite and not opts.canWrite() or CustomName() == "" then return end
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
    local editor = { label = label, box = box, pick = pick, clear = clear, Refresh = Refresh }
    box._msuf2AnchorEditor = editor
    return editor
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
    local function StopDrag(self)
        self._msuf2Dragging = nil
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
        local old = self._msuf2OldStrata
        self._msuf2OldStrata = nil
        if self.SetFrameStrata and old then self:SetFrameStrata(old) end
    end
    local function OnDragStart(self)
        local row = self._msuf2DragRow
        if not DragAllowed(row) then return end
        if GameTooltip then GameTooltip:Hide() end
        self._msuf2OldStrata = self.GetFrameStrata and self:GetFrameStrata() or nil
        if self.SetFrameStrata then self:SetFrameStrata("TOOLTIP") end
        self._msuf2Dragging = true
        self:StartMoving()
    end
    local function OnHide(self)
        if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        if not self._msuf2Dragging then return end
        StopDrag(self)
        local row = self._msuf2DragRow
        if row then
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, SlotY(row.slotIndex))
        end
    end
    local function OnDragStop(self)
        if not self._msuf2Dragging then return end
        local row = self._msuf2DragRow
        if not row then return end
        StopDrag(self)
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
        frame:SetScript("OnHide", OnHide)
        RegisterOwnedControl(frame, opts, "row." .. tostring(def.key or i), def.label or tostring(def.key or i), "dragrow", "action")
        local row = { frame = frame, key = def.key or "", slotIndex = i, def = def }
        frame._msuf2DragRow, holder.rows[i] = row, row
    end
    holder:SnapRows()
    Schema.Custom(holder, { id = (opts.controlPath or "shared") .. ".dragRows", kind = "dragRows",
        labelKey = "Sorting", scope = opts.controlDomain or "shared", applyDomain = "sorting", owner = holder })
    return holder
end
