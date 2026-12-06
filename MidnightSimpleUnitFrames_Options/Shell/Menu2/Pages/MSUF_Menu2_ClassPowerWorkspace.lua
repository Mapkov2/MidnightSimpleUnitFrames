-- Resource kinds, exact-search preparation and the editor's Copy to / Reset actions. Gameplay remains in ClassPower.
local _, MSUF = ...
local M = MSUF.MSUF2
local AP = M.AdvancedPage
local Workspace = {}
M.ClassPowerWorkspace = Workspace
local LABELS = { class = "Class Resource", power = "Player Power", hp = "Extra Health Bar",
    mana = "Alternative Mana", extras = "Additional resources" }
-- The Player editor parts that show one resource kind (the detached power bar is a group of the Power part).
local PART_KIND = { ["Class resource"] = "class", Power = "power", ["Extra health bar"] = "hp",
    ["Alt mana bar"] = "mana", ["Resource marks"] = "extras" }
local COPY = {
    { key = "size", label = "Size", fields = { "width", "height", "orb" } },
    { key = "appearance", label = "Appearance", fields = { "texture", "background", "alpha", "outline" } },
    { key = "text", label = "Text size", fields = { "fontSize" } },
    { key = "behavior", label = "Smooth fill", fields = { "smooth" } },
}
local FIELDS = {
    class = { width = "bars.classPowerWidth", height = "bars.classPowerHeight", texture = "bars.classPowerTexture",
        background = "bars.classPowerBgTexture", alpha = "bars.classPowerBgAlpha", outline = "bars.classPowerOutline",
        fontSize = "bars.classPowerFontSize", smooth = "bars.classPowerSmoothFill" },
    power = { width = "player.detachedPowerBarWidth", height = "player.detachedPowerBarHeight", orb = "player.detachedPowerOrbSize",
        outline = "bars.detachedPowerBarOutline", fontSize = "player.powerFontSize", smooth = "player.powerSmoothFill" },
    hp = { width = "bars.playerHPBarWidth", height = "bars.playerHPBarHeight", orb = "bars.playerHPBarOrbSize",
        texture = "bars.playerHPBarTexture", background = "bars.playerHPBarBgTexture", alpha = "bars.playerHPBarBgAlpha",
        outline = "bars.playerHPBarOutline", fontSize = "bars.playerHPBarTextSize", smooth = "bars.playerHPBarSmoothFill" },
    mana = { width = "bars.altManaWidth", height = "bars.altManaHeight", fontSize = "bars.altManaTextSize", smooth = "bars.altManaSmoothFill" },
}
local WIDTH_MODES = { class = "bars.classPowerWidthMode", power = "bars.detachedPowerBarWidthMode",
    hp = "bars.playerHPBarWidthMode", mana = "bars.altManaWidthMode" }
-- The unit preview resolves the width of these two bars; Extra Health and Alternative Mana have no frame there.
local PREVIEW_WIDTH = { class = "_runtimeClassPowerW", power = "_runtimeDetachedPowerW" }
local LIMITS = {
    class = { width = { 30, 800 }, height = { 1, 40 }, fontSize = { 6, 32 }, outline = { 0, 8 }, alpha = { 0, 1 } },
    power = { width = { 20, 800 }, height = { 2, 80 }, fontSize = { 6, 48 }, orb = { 20, 160 }, outline = { 0, 8 } },
    hp = { width = { 20, 1200 }, height = { 2, 80 }, fontSize = { 6, 48 }, orb = { 20, 160 }, outline = { 0, 8 }, alpha = { 0, 1 } },
    mana = { width = { 20, 1200 }, height = { 2, 30 }, fontSize = { 6, 48 } },
}
local function Read(db, path)
    local scope, key = path:match("^(%w+)%.(.+)$")
    return db[scope] and db[scope][key]
end
local function Write(db, path, value)
    local scope, key = path:match("^(%w+)%.(.+)$")
    db[scope] = db[scope] or {}
    db[scope][key] = AP.DeepCopyTable(value)
end
function Workspace.KindForPath(path)
    if path:find("^detached_power%.") or path == "layout.independent_powerbar_shape" then return "power" end
    if path:find("^player_hp%.") then return "hp" end
    if path:find("^alternative_mana%.") then return "mana" end
    if path:find("^resource_extras%.") then return "extras" end
    return "class"
end
function Workspace.Decorate(exact, path)
    local kind = Workspace.KindForPath(path)
    exact.searchPrepareKind, exact.searchPrepareValue = "classPowerWorkspace", kind
    local styleTab = path:match("^style%.(resources)%.") or path:match("^style%.(text)%.")
        or path:match("^style%.(opacity)%.") or path:match("^style%.(pips)%.")
    if styleTab then
        exact.searchPrepareKind, exact.searchPrepareValue = "classPowerStyleTab", styleTab
        exact.searchPrepareSettingKey = exact.settingKey
    end
    exact.prepareExactSearchTarget = function()
        if kind == "extras" then M.ResourceExtrasPreview.FocusPath(path) end
        return Workspace.Select(kind)
    end
    return exact
end
function Workspace.Select(kind)
    if not LABELS[kind] then return false end
    M.classPowerWorkspaceKey = kind
    return true
end

-- Every saved key one resource kind owns: Reset writes the factory value of each.
local function KeysOf(kind)
    local keys = {}
    for path, key in pairs(M.ClassPowerPageParts.CLASSPOWER_SETTING_KEY_BY_PATH) do
        if Workspace.KindForPath(path) == kind then keys[key] = true end
    end
    if kind == "power" then
        keys["player.detachedPowerBarShape"] = true
        keys["player.powerFontSize"] = true
        for _, slot in ipairs({ "Left", "Center", "Right" }) do
            keys["player.powerText" .. slot .. "FontSize"] = true
            keys["player.powerText" .. slot .. "OffsetX"] = true
            keys["player.powerText" .. slot .. "OffsetY"] = true
        end
    elseif kind == "extras" then
        for key in pairs(M.ResourceExtrasPage.SettingKeys()) do keys[key] = true end
    end
    return keys
end
local function ApplyAll()
    local Parts = M.ClassPowerPageParts
    Parts.ApplyClassPower()
    Parts.ApplyDetachedPowerBar()
    Parts.ApplyPlayerHPBar()
end
-- resolve(kind) may return the width the preview shows for the bar; without one the saved width counts.
local function ResolvedWidth(db, kind, resolve)
    local shown = resolve and resolve(kind)
    if shown then return shown end
    local configured = tonumber(Read(db, FIELDS[kind].width))
    if configured and configured >= 20 then return configured end
    return tonumber(db.player.width) or 250
end
-- Copies the chosen categories from one bar to another; `after` runs once the history step is closed.
function Workspace.CopyResource(source, target, scopes, resolve, after)
    if M.BlockCombatAction() or not FIELDS[source] or not FIELDS[target] or target == source then return false end
    local from, to = FIELDS[source], FIELDS[target]
    local selected, changed = false, false
    for _, category in ipairs(COPY) do if scopes[category.key] then selected = true end end
    if not selected then M.ShowStatusFeedback("No copy categories selected.", "warning", 2) return false end
    local Page = M.ClassPowerPageParts.Page
    M.RunWithHistory("Copy resource bar settings", "classpower:copy:" .. source, function()
        local db = M.EnsureDB()
        for _, category in ipairs(COPY) do
            if scopes[category.key] then
                for _, field in ipairs(category.fields) do
                    if from[field] and to[field] then
                        local value = field == "width" and ResolvedWidth(db, source, resolve) or Read(db, from[field])
                        if field == "fontSize" and source == "power" then value = Page.DetachedTextFontSize() end
                        if value ~= nil then
                            local limits = LIMITS[target][field]
                            if limits then value = math.max(limits[1], math.min(limits[2], value)) end
                            local path = to[field]
                            if field == "fontSize" and target == "power" then
                                path = "player." .. Page.DetachedTextSlots.SlotFontSizeKey("power")
                            end
                            Write(db, path, value)
                            if field == "width" then
                                Write(db, WIDTH_MODES[target], target == "power" and "manual" or "custom")
                                if target == "power" then db.player.detachedPowerBarSyncClassPower = false end
                            end
                            changed = true
                        end
                    end
                end
            end
        end
        if changed then ApplyAll() end
    end)
    if not changed then M.ShowStatusFeedback("No compatible settings to copy.", "warning", 2) end
    if changed and after then after() end
    return changed
end
-- Asks first, then writes the factory value of every key the kind owns; `after` runs once the history step is closed.
function Workspace.ResetResource(kind, after)
    if M.BlockCombatAction() or not LABELS[kind] then return false end
    M.ShowPrompt("MSUF2_RESOURCE_BAR_RESET", {
        text = M.Format("Reset %s to defaults?", M.Tr(LABELS[kind])), accept = M.Tr("Reset"), cancel = CANCEL,
        onAccept = function()
            if M.BlockCombatAction() then return end
            local defaults = MSUF.MSUF_CreateFactoryDefaultProfile()
            M.RunWithHistory("Reset resource bar settings", "classpower:reset:" .. kind, function()
                local db = M.EnsureDB()
                for path in pairs(KeysOf(kind)) do Write(db, path, Read(defaults, path)) end
                ApplyAll()
            end)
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
                if Workspace.CopyResource(state.source, state.target, state.scopes, Resolve, function() ui:RefreshSelection() end) then
                    frame:Hide()
                    return true
                end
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
            click = function() Workspace.ResetResource(kind, Refresh) end }
    end
    -- The extras rows sit in Class resource and Resource marks; either part resets them as the old workspace did.
    if kind == "extras" or kind == "class" then
        actions[#actions + 1] = { label = "Reset additional resources",
            click = function() Workspace.ResetResource("extras", Refresh) end }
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
