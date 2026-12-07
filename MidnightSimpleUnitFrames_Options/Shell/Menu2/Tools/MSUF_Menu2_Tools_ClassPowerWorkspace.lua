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
            width = 460, height = 260, categories = COPY, scopes = state.scopes, categoryRowsPerColumn = 2,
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
            runLabel = "Copy Selected", runWidth = 128,
            onRun = function(_, frame)
                local copied, reason = Workspace.CopyResource(state.source, state.target, state.scopes, Resolve,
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
-- Appends the part's Copy to / Reset buttons to the inspector's action list (UnitEditor adapter.Actions).
function Workspace.EditorActions(ui, part, actions)
    local kind = ui.scope == "player" and PART_KIND[part.key]
    if not kind then return actions end
    local state = ui.classPowerCopy
    if state and state.source ~= kind then state.popup.Hide() end
    actions = actions or {}
    local function Refresh() ui:RefreshSelection() end
    if kind ~= "extras" then
        -- The Power part also holds the unit's own power settings, so its buttons name the detached bar.
        local power = kind == "power"
        actions[#actions + 1] = { label = power and "Copy detached power bar to…" or "Copy to…",
            click = function(button) ShowCopy(ui, button, kind) end }
        actions[#actions + 1] = { label = power and "Reset detached power bar" or "Reset",
            click = function() ResetResource(kind, Refresh) end }
    end
    -- The extras rows sit in Class resource and Resource marks; either part resets them as the old workspace did.
    if kind == "extras" or kind == "class" then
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
