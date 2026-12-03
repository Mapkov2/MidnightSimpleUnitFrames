local _, MSUF = ...
local M = MSUF.MSUF2
local W = M.Widgets
local Rows = {}
M.UnitEditorRows = Rows

local scopeFields = { opt_bars = "editorBarsScope", opt_fonts = "editorFontScope" }
local scopeFlags = { opt_bars = "hlOverride", opt_fonts = "fontOverride" }
local scopePreparations = { barsScope = true, fontScope = true }
local auraViews = { unitAuraWorkspace = true, auraStyleContainer = true }
local function ExistingHeader(control, entry)
    if not entry.editorSource then return end
    local record = M.RuntimeControlCatalog.Get(control)
    if not record or record.virtual or not M.EditorRows.CanBuild(record.widget) then return end
    local parent = record.widget:GetParent()
    while parent do
        if parent == entry.wrapper then return record end
        parent = parent:GetParent()
    end
end
local function ScopedInvoker(field, scope)
    if not field then return end
    return function(fn, ...)
        local previous = M[field]
        M[field] = scope
        local a, b, c, d
        local function Run(...) a, b, c, d = fn(...) end
        local function Restore() M[field] = previous end
        if MSUF.RunLabeledStep("editor native scope", Run, Restore, ...) then return a, b, c, d end
    end
end

local function RefreshScope(entry, page, scope)
    if not scopeFlags[page] then return end
    local owns = scope == "all frames" or M.GlobalPage.ScopeHasOverride(scope, scopeFlags[page])
    local revision = entry._msuf2RefreshRevision
    if entry.editorGateScope == scope and entry.editorGateOwned == owns and entry.editorGateRevision == revision then return end
    entry.editorGateScope, entry.editorGateOwned = scope, owns
    entry.editorGateRevision = revision
    for _, refresh in ipairs(entry.refreshers) do refresh() end
end

function Rows.AddTextSlots(part, setting)
    if not setting.control:match("%.text%.%a+%.slot%.") or not setting.savedKey:find("Center", 1, true) then return end
    local label = M.Tr(setting.label)
    for _, name in ipairs({ "Left", "Right", "Center" }) do
        local row = setting
        if name ~= "Center" then
            row = {}
            for k, v in pairs(setting) do row[k] = v end
            row.savedKey = setting.savedKey:gsub("Center", name, 1)
            row.key = setting.key .. "/" .. name
            part.settings[#part.settings + 1] = row
        end
        row.textSlot = name:lower()
        row.label = label .. " · " .. M.Tr(name)
        row.localizedLabel = true
    end
end

local function Source(setting, scope)
    local kind, direction = setting.control:match("menu2%.opt%.bars%.global%.gradient%.([^.]+)%.direction%.([^.]+)$")
    if setting.prepareKind == "unitTextureLayer" then
        local entry = M.BuildPageEntry(setting.page, "editor")
        if entry then return M.UnitPage.EditorTextureControl(entry, setting, scope) end
        return
    end
    if auraViews[setting.prepareKind] then
        if M.UnitEditorAuraRows then return M.UnitEditorAuraRows.Source(setting, scope) end
        return
    end
    local entry = M.BuildPageEntry(setting.page, "editor")
    if not entry then return end
    if entry.PrepareEditorColors then entry.PrepareEditorColors(setting) end
    if entry.RefreshEditorUnitGate then entry.RefreshEditorUnitGate() end
    RefreshScope(entry, setting.page, scope)
    if entry.editorScopePanel and setting.control:find("%.global%.scope%.") then entry.editorScopePanel() end
    local prepare = entry.editorSections and entry.editorSections[setting.section]
    if prepare then prepare() end
    local section = entry.sections and entry.sections[setting.section]
    local record = ExistingHeader(setting.control, entry)
    if not record then
        if section and not entry.editorSource then
            entry.editorMeasuringSection = true
            MSUF.RunLabeledStep("editor native section", W.EnsureSectionContent, function() entry.editorMeasuringSection = nil end, section)
        elseif section then W.EnsureSectionContent(section) end
        if direction and section and section._msuf2GradientDirectionButtons then
            local pad = section._msuf2GradientDirectionButtons[kind]
            local native = pad and pad[direction:upper()]
            if native then return native, entry end
        end
        if section and section._msuf2BuildEditorTimer then
            local timer = setting.savedKey:match("^general%.castbarTimers%.([^.]+)%.")
            if timer then section._msuf2BuildEditorTimer(timer) end
        end
        record = M.RuntimeControlCatalog.Get(setting.control)
    end
    if not record or record.pageKey ~= setting.page then return end
    local old = record.widget
    if setting.control == "menu2.opt.fonts.global.name.shortening.enabled" then
        local format = M.RuntimeControlCatalog.Get("menu2.opt.fonts.global.name.shortening.format")
        if format and M.EditorRows.CanBuild(format.widget) then return format.widget, entry end
    end
    if setting.kind == "button" and old._msuf2ControlSchema and old._msuf2ControlSchema.action then
        return old, entry
    end
    if setting.kind == "dragrow" then
        if old._msuf2BuildEditorRow then return old, entry end
        return
    end
    if setting.page == "opt_bars" and setting.kind == "color" and old._msuf2ContextColorOptions then return old, entry end
    if not M.EditorRows.CanBuild(old) then return end
    if setting.page == "opt_colors" then
        local path = setting.savedKey
        if scope:match("^gf_") and setting.control == "menu2.opt.colors.advanced.group.frame.health.color" then path = scope .. ".gfDarkR" end
        if M.ControlSchema.MatchesWrite(old._msuf2ControlSchema, path) then return old, entry end
        return
    end
    if setting.textSlot and M.ControlSchema.MatchesWrite(old._msuf2ControlSchema, setting.savedKey) then return old, entry end
    if setting.status then
        if section and section.RefreshEditorStatus then old._msuf2RefreshEditorGate = section.RefreshEditorStatus end
        if M.ControlSchema.ResolvePath(old._msuf2ControlSchema) ~= setting.savedKey
            and not M.ControlSchema.MatchesWrite(old._msuf2ControlSchema, setting.savedKey) then return end
    elseif old.IsShown and not old:IsShown() and not (old._msuf2ContextColorBound and old._msuf2ContextColorSearchAnchor) then return
    elseif setting.prepareKind and setting.prepareKind ~= "" and not scopePreparations[setting.prepareKind] then
        -- Subselectors can repurpose the same control and setter for different values.
        -- Hand their preparation to the native page so sibling inspector rows stay independent.
        local contracts = old._msuf2ExactTargetContracts
        if contracts and contracts[setting.prepareKind] and old._msuf2ControlSchema.setting ~= setting.savedKey then
            -- The global bar pages have one physical writer per field across display tabs.
            -- The Bars scope invoker above isolates the unit/shared record it writes.
            if setting.page == "classpower" then
                -- Resource dropdowns publish both the original profile field and their coupled keys.
                if not M.ControlSchema.Matches(old._msuf2ControlSchema.writes, setting.savedKey) then return end
            else
                if setting.page ~= "opt_bars" and setting.page ~= "opt_castbar" then return end
                if not M.ControlSchema.Matches(old._msuf2ControlSchema.setting, setting.savedKey) then return end
            end
        end
    end
    if setting.page == "auras3_styling" and M.AurasPage.BlizzardVisibilityControlId(setting.savedKey) == setting.control then
        -- Both Blizzard-frame switches own fixed shared settings across all appearance views.
        local slot = M.PageStorageSlot(setting.page, entry.layoutSlot, entry.editorSource)
        return old, entry, function()
            local variants = M._msuf2PageLayoutVariants[setting.page]
            return not entry._msuf2Invalidated and variants and variants[slot] == entry
        end
    end
    return old, entry
end

function Rows.ActionRow(old, setting, parent, width, active, invoke, canWrite, sharedUI)
    local holder = CreateFrame("Frame", nil, parent)
    holder._msuf2EditorRow = true
    holder:SetSize(width, 32)
    local button = M.Theme.Button(holder, M.Tr(setting.label), width, 26)
    button:SetPoint("TOPLEFT")
    local source, declaration = old._msuf2ControlSchema, {}
    for key, value in pairs(source) do declaration[key] = value end
    local function Guard(fn, writes)
        return function(...)
            if active() and not M.IsConfigCombatLocked() and old:IsEnabled() and (not canWrite or canWrite()) then
                if writes and sharedUI and sharedUI.sharedSample then sharedUI.sharedSample:RequestRefresh() end
                if invoke then return invoke(fn, ...) end
                return fn(...)
            end
        end
    end
    local color = old._msuf2ContextColorOptions
    if color then
        W.StyleColorActionButton(button)
        button:ClearAllPoints()
        button:SetPoint("TOPRIGHT")
        button:SetSize(36, 22)
        local title = M.Theme.Font(holder, "GameFontNormal", setting.label, M.Theme.colors.text, "body")
        title:SetPoint("LEFT", holder, "LEFT", 4, 0)
        title:SetPoint("RIGHT", button, "LEFT", -4, 0)
        title:SetJustifyH("LEFT")
        M.AddTooltip(button, color.title or setting.label)
    end
    function declaration.action(_, mouse)
        if active() and not M.IsConfigCombatLocked() and old:IsEnabled() and (not canWrite or canWrite()) then
            if setting.castbarRestore then
                old:Click("LeftButton")
                return M.cache.uf_editor.editorUI:RefreshSelection()
            end
            if color then
                local targets = {}
                for i, t in ipairs(color.getTargets()) do
                    local dest = {}
                    for field, value in pairs(t) do
                        local writes = field == "set" or field == "setRGB" or field == "setColorByClass" or field == "restoreState"
                        dest[field] = type(value) == "function" and Guard(value, writes) or value
                    end
                    targets[i] = dest
                end
                return W.OpenContextColors(holder, color, targets)
            end
            if sharedUI and sharedUI.sharedSample then sharedUI.sharedSample:RequestRefresh() end
            if invoke then return invoke(source.action, source.owner, mouse or "LeftButton") end
            return source.action(source.owner, mouse or "LeftButton")
        end
    end
    declaration.owner = button
    button._msuf2ControlSchema = declaration
    button:SetScript("OnClick", declaration.action)
    if source.setting then M.ControlSchema.SetSetting(button, source.setting) end
    return button, holder
end

function Rows.BuildRow(parent, setting, ui, width, groupScope)
    local editorScope, editorPage = ui.scope, groupScope and "gf_editor" or "uf_editor"
    local scope = groupScope or editorScope
    local old, invoke, entry, valid, refreshView = Rows.ResolveReset(setting, scope)
    local widget, holder
    if old then
        local ctx = { key = setting.page, refreshers = {} }
        if scopeFlags[setting.page] then
            function ctx.refreshNativeGate() invoke(RefreshScope, entry, setting.page, scope) end
        elseif entry.RefreshEditorUnitGate then
            function ctx.refreshNativeGate()
                entry.RefreshEditorUnitGate()
                if old._msuf2RefreshEditorGate then
                    if invoke then invoke(old._msuf2RefreshEditorGate) else old._msuf2RefreshEditorGate() end
                end
            end
        elseif old._msuf2RefreshEditorGate then
            function ctx.refreshNativeGate()
                if invoke then invoke(old._msuf2RefreshEditorGate) else old._msuf2RefreshEditorGate() end
            end
        end
        local changesAuraType = setting.prepareKind == "unitAuraWorkspace" and setting.savedKey:match("%.auraType$")
        if refreshView or old._msuf2RefreshEditorDependents or setting.overrideSwitch or setting.refreshTimerControls or changesAuraType then
            function ctx.afterNativeWrite()
                if refreshView then refreshView() end
                if setting.overrideSwitch then
                    invoke(RefreshScope, entry, setting.page, scope)
                    ui.matchesDirty = true
                end
                ui:RefreshSelection()
            end
        elseif setting.scalarReset then
            function ctx.afterNativeWrite() if ui.RefreshPartReset then ui:RefreshPartReset() end end
        end
        if scope == "all frames" then
            local refreshControls = ctx.afterNativeWrite
            function ctx.afterNativeWrite()
                if refreshControls then refreshControls() end
                if ui.sharedSample then ui.sharedSample:RequestRefresh() end
            end
        end
        local building = true
        local function Valid()
            if valid then return valid() end
            return M.cache[setting.page] == entry and not entry._msuf2Invalidated
        end
        local function Active()
            return building or (M.activeKey == editorPage and ui.scope == editorScope and holder and holder:IsVisible()
                and Valid())
        end
        local canWrite = setting.ownerFlag and function() return M.UnitEditorOverrides and M.UnitEditorOverrides.CanEdit(scope, setting) end
        if setting.opacityControl then
            canWrite = function() return M.UnitPage.ReadBool(scope, "opacityEnabled", true) end
        elseif setting.castbarRestore then
            canWrite = function() local _, restore = M.UnitPage.EditorCastbarNotice(scope) return restore == true end
        elseif setting.prepareKind == "unitTextureLayer" then
            canWrite = function() return M.UnitPage.FrameEnabled(scope) and old:IsShown() end
        end
        if setting.castbarRestore or setting.kind == "button" or (setting.page == "opt_bars" and old._msuf2ContextColorOptions) then
            widget, holder = Rows.ActionRow(old, setting, parent, width, Active, invoke, canWrite, scope == "all frames" and ui)
            ctx.refreshers[1] = function() W.SetControlEnabled(widget, old:IsEnabled() and (not canWrite or canWrite())) end
        else
            ctx.prepareFilterHistory = M.UnitEditorAuraRows.PrepareFilterHistory(setting)
            widget, holder = M.EditorRows.BuildRow(parent, {
                context = ctx, widget = old, width = width, isActive = Active, invoke = invoke, canWrite = canWrite,
            })
        end
        if setting.status or setting.overrideSwitch or setting.textSlot then
            widget._msuf2EditorHistoryWidget = old
            M.Theme.SetTranslatedText(widget._msuf2Label or widget._msuf2Title, setting.localizedLabel and setting.label or M.Tr(setting.label))
        end
        local function Refresh()
            if Active() then
                if ctx.refreshNativeGate then ctx.refreshNativeGate() end
                for _, refresh in ipairs(ctx.refreshers) do refresh() end
            end
        end
        Refresh()
        building = false
        holder:SetScript("OnShow", Refresh)
        holder.RefreshEditorRow = Refresh
        holder.EditorSourceValid = Valid
    else
        widget, holder = M.EditorPilot.ToolRow(parent, setting, width, ui)
    end
    ui.unitEditorWidgets = ui.unitEditorWidgets or {}
    ui.unitEditorWidgets[setting.key], ui.unitEditorWidgets[setting.control] = widget, widget
    for _, alias in ipairs(setting.aliases or {}) do ui.unitEditorWidgets[alias] = widget end
    return widget, holder
end

function Rows.ResolveReset(setting, scope)
    local unit = setting.page:match("^uf_(%a+)$") or scope
    local invoke = setting.textSlot and ScopedInvoker("editorTextSlot", setting.textSlot)
        or setting.status and ScopedInvoker("editorUnitStatus", { unit = unit, value = setting.status })
        or ScopedInvoker(scopeFields[setting.page], scope == "all frames" and "shared" or scope)
    if scope:match("^gf_") and setting.page == "opt_colors" and setting.control:find(".group.frame.", 1, true) then
        invoke = ScopedInvoker("editorGroupColorScope", scope)
    elseif (auraViews[setting.prepareKind] or setting.page == "auras3_styling" or setting.page == "opt_colors") and M.UnitEditorAuraRows then
        invoke = M.UnitEditorAuraRows.Invoker(setting, scope)
    end
    local old, entry, valid, refresh
    if invoke then old, entry, valid, refresh = invoke(Source, setting, scope)
    else old, entry, valid, refresh = Source(setting, scope) end
    return old, invoke, entry, valid, refresh
end

local function PresenceAction(setting, scope, refreshGate)
    local old, invoke, _, valid = Rows.ResolveReset(setting, scope)
    local action = old and old._msuf2CommandAction
    if not action or action.kind ~= "toggle" or (valid and not valid()) then return end
    if refreshGate and old._msuf2RefreshEditorGate and invoke then invoke(old._msuf2RefreshEditorGate) end
    return action, invoke, old
end

local barSwitchDefaults = { healthGlossEnabled = false, powerGlossEnabled = false, enableAbsorbBar = true, healAbsorbEnabled = true }
function Rows.ReadPresence(setting, scope)
    if setting.section == "timer_bars" and setting.control:match("%.enabled$") then
        return MSUF.TimerBars.Get(setting.prepareValue, "enabled") == true
    end
    if setting.status and setting.control:match("%.status%.selected%.enabled$") then
        return M.UnitPage.StatusEnabled(scope, M.UnitPage.FindStatusSpec(scope, setting.status))
    end
    if setting.page == "opt_bars" then
        local field = setting.savedKey:match("%.([%w]+)$")
        if scope == "all frames" and (field == "roundedFramesEnabled" or field == "slantedBarsEnabled") then
            local value = MSUF_DB.bars and MSUF_DB.bars[field]
            if type(value) == "boolean" then return value end
        end
        local default = barSwitchDefaults[field]
        if field == "healPredEnabled" then default = M.GlobalBarsParts.ReadGBool("showSelfHealPrediction", false) end
        if default ~= nil then
            local read = ScopedInvoker("editorBarsScope", scope == "all frames" and "shared" or scope)
            return read(M.GlobalPage.BarScopeGet, field, default) == true
        end
    elseif setting.control:match("%.unit%.text%.%a+%.show$") then
        local field = setting.savedKey:match("%.([%w]+)$")
        local default = field ~= "showPowerText" or M.UnitPage.PowerTextDefault(scope)
        return M.UnitPage.ReadBool(scope, field, default)
    end
    if setting.prepareKind == "unitAuraWorkspace" then
        local lane = setting.control:match("%.lane%.(%a+)%.layout%.visible$")
        local slot = (setting.prepareValue or ""):match("^custom(%d+)_setup$")
        if lane or slot then
            local read = M.UnitEditorAuraRows.Invoker(setting)
            if lane then
                local unit = setting.savedKey:match("^auras3%.perUnit%.([^.]+)") or scope
                return read(M.AurasParts.UnitLaneShown, unit, lane)
            end
            local item = read(M.AurasParts.Model.CustomContainer, scope, tonumber(slot), true)
            return item and item.enabled == true or false
        end
    end
    local value = MSUF_DB
    for key in setting.savedKey:gmatch("[^.]+") do
        if type(value) ~= "table" then value = nil break end
        value = value[tonumber(key) or key]
    end
    local scoped = setting.page == "opt_bars" or setting.page == "opt_fonts"
    local composite = setting.control:match("%.castbar%.enabled$") or setting.control:match("%.lane%.%a+%.layout%.visible$")
    if type(value) == "boolean" and not scoped and not composite then return value end
    if setting.prepareKind == "unitTextureLayer" and setting.control:match("%.texture_layer%.enabled$") then return value == true end
    if not scoped and not composite and value == nil and type(setting.factoryValue) == "boolean" then return setting.factoryValue end
    local action, invoke = PresenceAction(setting, scope)
    if not action then return end
    if invoke then return invoke(action.get) end
    return action.get()
end

function Rows.PresenceEnabled(setting, scope)
    if not M.UnitEditorOverrides.CanEdit(scope, setting) then return false end
    if setting.section == "timer_bars" and setting.control:match("%.enabled$") then
        return MSUF.TimerBars.IsAvailable(setting.prepareValue)
    end
    if setting.page == "opt_bars" then
        local field = setting.savedKey:match("%.([%w]+)$")
        if barSwitchDefaults[field] ~= nil or field == "healPredEnabled" then
            local allowed = ScopedInvoker("editorBarsScope", scope == "all frames" and "shared" or scope)
            return allowed(M.GlobalBarsParts.ScopedControls)
        end
    end
    if setting.prepareKind == "unitTextureLayer" or setting.control:match("%.unit%.text%.%a+%.show$")
        or setting.status and setting.control:match("%.status%.selected%.enabled$") then
        return M.UnitPage.FrameEnabled(scope)
    end
    local _, _, native = PresenceAction(setting, scope, true)
    return native and native:IsEnabled() and native._msuf2AppliedEnabled ~= false
end

function Rows.SetPresence(setting, scope, enabled)
    local group = scope:match("^gf_(.+)$")
    local page = group and "gf_editor" or "uf_editor"
    if M.activeKey ~= page or M.IsConfigCombatLocked() then return false end
    if not group and (not M.cache[page] or M.cache[page].editorUI.scope ~= scope) then return false end
    if group and (not M.cache[page] or M.cache[page].editorUI.scope ~= group) then return false end
    if not M.UnitEditorOverrides.CanEdit(scope, setting) then return false end
    if setting.prepareKind == "unitTextureLayer" and setting.control:match("%.texture_layer%.enabled$") then
        local slot = tonumber(setting.prepareValue:match("^(%d)_"))
        local changed = M.UnitPage.SetTextureLayerShown(scope, slot, enabled, M.cache.uf_editor.editorUI.ctx)
        local entry = M.cache[setting.page]
        local view = entry and entry.editorTextureSlots and entry.editorTextureSlots[slot]
        if view then view.refresh() end
        return changed
    end
    local action, invoke, old = PresenceAction(setting, scope, true)
    if not action or not old:IsEnabled() or old._msuf2AppliedEnabled == false then return false end
    if invoke then
        if invoke(action.get) ~= enabled then invoke(action.set, enabled) end
    elseif action.get() ~= enabled then old:Click("LeftButton") end
    local applied = Rows.ReadPresence(setting, scope) == enabled
    if applied and scope == "all frames" then
        local sample = M.cache.uf_editor.editorUI.sharedSample
        if sample then sample:RequestRefresh() end
    end
    return applied
end

function Rows.BindPresence(ui, part, check)
    local setting, scope = part.presence, ui.scope
    local native = setting and Rows.ResolveReset(setting, scope)
    if not native then return end
    local function Active()
        local hit = check:GetParent().hit
        return M.activeKey == "uf_editor" and ui.scope == scope and check:IsVisible() and hit and hit.part == part and not hit.setting
    end
    local action = {}
    for key, value in pairs(native._msuf2CommandAction) do action[key] = value end
    function action.get() if Active() then return Rows.ReadPresence(setting, scope) end end
    function action.set(value) if Active() then return Rows.SetPresence(setting, scope, value == true) end end
    check._msuf2CommandAction = action
    local declaration = {}
    for key, value in pairs(native._msuf2ControlSchema) do declaration[key] = value end
    if declaration.owner == native then declaration.owner = check end
    check._msuf2ControlSchema = declaration
    M.ControlSchema.SetSetting(check, declaration.setting)
    ui.unitEditorWidgets = ui.unitEditorWidgets or {}
    ui.unitEditorWidgets[setting.key], ui.unitEditorWidgets[setting.control] = check, check
    return check
end
