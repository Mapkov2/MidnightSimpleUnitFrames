-- The editor's Copy to / Reset buttons for the resource parts and the bind adapters of the resource rows.
local _, MSUF = ...
local M = MSUF.MSUF2
local AP = M.AdvancedPage
local Workspace = M.ClassPowerWorkspace
local LABELS, COPY = Workspace.LABELS, Workspace.COPY
-- The Player editor parts that show one resource kind (the detached power bar is a group of the Power part).
local PART_KIND = { ["Class resource"] = "class", Power = "power", ["Extra health bar"] = "hp",
    ["Alt mana bar"] = "mana", ["Resource marks"] = "extras" }
-- The unit preview resolves the width of these two bars; Extra Health and Alternative Mana have no frame there.
local PREVIEW_WIDTH = { class = "_runtimeClassPowerW", power = "_runtimeDetachedPowerW" }

-- Asks first, then resets the kind; `after` runs once the history step is closed.
local function ResetResource(kind, after)
    if M.BlockCombatAction() or not LABELS[kind] then return false end
    M.ShowPrompt("MSUF2_RESOURCE_BAR_RESET", {
        text = M.Format("Reset %s to defaults?", M.Tr(LABELS[kind])), accept = M.Tr("Reset"), cancel = CANCEL,
        onAccept = function()
            if M.BlockCombatAction() then return end
            Workspace.ResetToDefaults(kind)
            if after then after() end
        end,
    })
    return true
end
-- The colors of the shown resource back to their defaults in one undo step: the four reset buttons of the Colors page, whose rows
-- the part's list keeps only for a search (UnitEditorSections toolbarTwins).
local function ResetColors(after)
    local rows = M.ColorsPage.ClassPowerRows()
    M.ShowPrompt("MSUF2_RESOURCE_BAR_RESET", {
        text = M.Tr("Reset the class resource colors to defaults?"), accept = M.Tr("Reset"), cancel = CANCEL,
        onAccept = function()
            if M.BlockCombatAction() then return end
            M.RunWithHistory("Reset class resource colors", "classpower:reset:colors", function()
                rows.resetColor.action()
                rows.resetBackground.action()
                if rows.resetSlots.enabled() then
                    rows.resetSlots.action()
                    rows.resetFull.action()
                end
            end)
            M.RequestRefresh(nil, "advanced-colors-button")
            if after then after() end
        end,
    })
end
-- The Class resource part's one Reset button: the whole resource, its colors or the additional resources.
local CLASS_RESET = { { value = "class", text = "Class resource" }, { value = "colors", text = "Colors" },
    { value = "extras", text = "Additional resources" } }
local function ShowClassReset(button, after)
    if M.BlockCombatAction() then return end
    M.Widgets.OpenDropdown(button, CLASS_RESET, nil, function(value)
        if M.BlockCombatAction() then return end
        if value == "colors" then ResetColors(after) else ResetResource(value, after) end
    end)
end

-- The editor's Copy to popup: the page's categories and targets, one popup per editor.
local function ShowCopy(ui, button, source)
    local state = ui.classPowerCopy
    if not state then
        state = { scopes = { size = true, appearance = true, text = true, behavior = false }, target = "power" }
        local function Resolve(kind)
            local box, field = ui.unitBox, PREVIEW_WIDTH[kind]
            local width = box and field and box:IsVisible() and tonumber(box[field])
            return width and width > 0 and width or nil
        end
        state.popup = M.UnitSectionsShared.MakeScopeCopyPopup(button, {
            controlDomain = "classpower", controlPageKey = "classpower", controlPath = "copy",
            copyTitle = "Class resource", width = 460, categories = COPY, scopes = state.scopes, categoryRowsPerColumn = 2,
            targets = { "class", "power", "hp", "mana" }, targetWidths = { class = 108, power = 90, hp = 104, mana = 104 },
            sourceKey = function() return state.source end,
            sourceLabel = function(key) return M.Tr(LABELS[key]) end,
            targetLabelText = function(key) return LABELS[key] end,
            selectedTarget = function()
                if state.target == state.source then state.target = state.source == "power" and "class" or "power" end
                return state.target
            end,
            isTargetVisible = function(key, shown) return key ~= shown end,
            onTargetClick = function(key) state.target = key end,
            isCategoryAvailable = function(key)
                return Workspace.CanCopy(state.popup.source, state.popup.target, key), M.Tr("No compatible settings to copy.")
            end,
            runLabel = "Copy selected", runWidth = 128,
            onRun = function(api, frame)
                local src, dst = state.source, state.target
                if api.from then src, dst = api.source, api.target end
                local copied, reason = Workspace.CopyResource(src, dst, state.scopes, Resolve,
                    function() ui:RefreshSelection() end)
                if copied then
                    frame:Hide()
                    return true
                end
                if reason then M.ShowStatusFeedback(reason, "warning", 2) end
                return false
            end,
        })
        ui.body:HookScript("OnHide", state.popup.Hide)
        ui.classPowerCopy = state
    end
    state.source = source
    state.popup.Show(button)
end
-- The part's colors (its palette, the slot rows, the Colors reset) are those of the Colors page's resource pick: while the part is
-- open that pick is the resource the preview shows, the character's own for its spec.
local colorTokens
local function FollowOwnResource()
    if not colorTokens then
        colorTokens = {}
        for _, item in ipairs(M.ColorsPage.COLOR_CP_TOKENS) do colorTokens[item.value] = true end
    end
    local spec = M.GetClassPowerPreviewSpec()
    local token = spec and spec.token
    if token and token ~= M.colorsCPToken and colorTokens[token] then M.SetMenuStateValue("colorsCPToken", token) end
end
-- Appends the part's Copy to / Reset buttons to the inspector's action list (UnitEditor adapter.Actions).
function Workspace.EditorActions(ui, part, actions)
    local kind = ui.scope == "player" and PART_KIND[part.key]
    if not kind then return actions end
    if kind == "class" then FollowOwnResource() end
    local state = ui.classPowerCopy
    if state and state.source ~= kind then state.popup.Hide() end
    actions = actions or {}
    local function Refresh() ui:RefreshSelection() end
    -- 7.0's page header button: the one-click setup stays at the top of the part, not only at the end of the Full list.
    if kind == "class" then
        actions[#actions + 1] = { label = "Quick Setup: Class Bar", click = function()
            if not M.BlockCombatAction() then M.ClassPowerPageParts.ConfirmQuickSetup() end
        end }
    end
    if kind ~= "extras" then
        -- The Power part also holds the unit's own power settings, so its buttons name the detached bar.
        local power = kind == "power"
        actions[#actions + 1] = { label = power and "Copy detached power bar to…" or "Copy to…",
            click = function(button) ShowCopy(ui, button, kind) end }
        actions[#actions + 1] = { label = power and "Reset detached power bar" or kind == "class" and "Reset…" or "Reset",
            click = function(button)
                if kind == "class" then ShowClassReset(button, Refresh) else ResetResource(kind, Refresh) end
            end }
    end
    -- The extras rows sit in Class resource and Resource marks; either part resets them as the old workspace did (Class resource
    -- through its Reset menu).
    if kind == "extras" then
        actions[#actions + 1] = { label = "Reset additional resources",
            click = function() ResetResource("extras", Refresh) end }
    end
    return actions
end

-- Shared binding adapters retain exact-search preparation only when explicitly
-- registered. Keep this correction local to the resource workspace.
local BINDERS = { toggle = M.BindBoolWidget, dropdown = M.BindDropdownWidget, color = M.BindColor }
function Workspace.Bind(kind, ctx, widget, get, set, fallback, meta)
    if kind == "dropdown" then
        widget._msuf2StableSearchLabel = widget._msuf2StableSearchLabel
            or (widget._msuf2Title and widget._msuf2Title._msuf2SearchText)
    end
    if kind == "slider" then M.BindNumberWidget(ctx, widget, get, set, fallback, meta)
    elseif kind == "textinput" then M.BindTextInput(ctx, widget, get, set, true, meta)
    else BINDERS[kind](ctx, widget, get, set, meta) end
    AP.RegisterControl(widget, meta, nil, kind)
    return widget
end
function Workspace.BindDropdownWidget(ctx, widget, get, set, meta)
    return Workspace.Bind("dropdown", ctx, widget, get, set, nil, meta)
end
