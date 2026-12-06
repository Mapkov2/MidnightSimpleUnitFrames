local _, MSUF = ...
local M = MSUF.MSUF2
local W = M.Widgets
local Rows = {}
M.UnitEditorRows = Rows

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

Rows.ScopedInvoker = ScopedInvoker

function Rows.AddTextSlots(part, setting)
    if not setting.control:match("%.text%.%a+%.slot%.") or not setting.savedKey:find("Center", 1, true) then return end
    local label = M.Tr(setting.control:match("%.slot%.size$") and "Font size" or setting.label)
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

-- A context-color shortcut row (the page's three-dot button): the row's name with the painter button at its right edge.
function Rows.StylePainterButton(holder, button, label, options)
    W.StyleColorActionButton(button)
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT")
    button:SetSize(36, 22)
    local title = M.Theme.Font(holder, "GameFontNormal", label, M.Theme.colors.text, "body")
    title:SetPoint("LEFT", holder, "LEFT", 4, 0)
    title:SetPoint("RIGHT", button, "LEFT", -4, 0)
    title:SetJustifyH("LEFT")
    M.AddTooltip(button, options.title or label)
end
-- Opens the painter with the targets the row's options name, every function of a target wrapped by the editor's guard
-- (Guard(fn, writes) is told which ones write).
function Rows.OpenPainter(holder, options, Guard)
    local targets = {}
    for i, t in ipairs(options.getTargets()) do
        local dest = {}
        for field, value in pairs(t) do
            local writes = field == "set" or field == "setRGB" or field == "setColorByClass" or field == "restoreState"
            dest[field] = type(value) == "function" and Guard(value, writes) or value
        end
        targets[i] = dest
    end
    return W.OpenContextColors(holder, options, targets)
end

-- Who may write a row: an owner flag asks the part's override state, an opacity control the Opacity switch.
function Rows.CanWrite(setting, scope)
    if setting.opacityControl then
        local group = scope:match("^gf_(.+)$")
        if group then return function() return M.GroupPage.Bool(group, "opacityEnabled", true) end end
        return function() return M.UnitPage.ReadBool(scope, "opacityEnabled", true) end
    end
    return setting.ownerFlag and function() return M.UnitEditorOverrides and M.UnitEditorOverrides.CanEdit(scope, setting) end
end
-- The "Own look" switch row names the source while it is off ("Uses All frames ›") and opens the shared row.
function Rows.OwnLookLink(holder, ui, Active)
    local rowHeight, T = holder:GetHeight(), M.Theme
    local link = CreateFrame("Button", nil, holder)
    local text = T.Font(link, "GameFontHighlightSmall", "", T.colors.accent, "control")
    text:SetPoint("LEFT", link, "LEFT", 0, 0)
    T.SetTranslatedText(text, M.Tr("Uses All frames ›"))
    link:SetSize(math.max(24, (text:GetStringWidth() or 0) + 6), 18)
    link:SetScript("OnEnter", function() text:SetTextColor(1, 1, 1, 1) end)
    link:SetScript("OnLeave", function() local c = T.colors.accent text:SetTextColor(c[1], c[2], c[3], c[4] or 1) end)
    link:SetScript("OnClick", function()
        if Active() and not M.BlockCombatAction() then M.UnitEditorOverrides.OpenShared(ui) end
    end)
    link:SetPoint("TOPLEFT", holder, "TOPLEFT", 2, -rowHeight)
    holder.inheritedSource = link
    return link, rowHeight
end
-- A greyed row names what it waits for in one line under it: "Needs: Health gradient".
function Rows.NeedsText(old, invoke)
    -- The page's own reason closures read their scope through the editor's invoke, like every other native gate.
    local reason
    if invoke then reason = invoke(W.DisabledReasonText, old) else reason = W.DisabledReasonText(old) end
    if not reason then return end
    local on = reason:match('^Turn on "(.+)" to change this%.$')
    local off = not on and reason:match('^Turn off "(.+)" to change this%.$')
    -- The page words the unit/group scope lock as "Use custom settings for this scope"; the editor calls that switch "Own look".
    if on then return M.Format("Needs: %s", on == M.Tr("Use custom settings for this scope") and M.Tr("Own look") or on) end
    if off then return M.Format("Needs: %s off", off) end
end
function Rows.NeedsLine(holder, line, text, base)
    if not text then
        if line and line:IsShown() then
            line:Hide()
            holder:SetHeight(base)
        end
        return line
    end
    local T = M.Theme
    if not line then
        line = T.Font(holder, "GameFontHighlightSmall", "", T.colors.muted, "control")
        line:SetPoint("TOPLEFT", holder, "TOPLEFT", 2, -base)
        line:SetJustifyH("LEFT")
        line:SetWordWrap(false)
    end
    if line.needs ~= text then
        line.needs = text
        T.SetTranslatedText(line, text)
    end
    line:SetWidth(math.max(40, (holder:GetWidth() or 0) - 4))
    line:Show()
    holder:SetHeight(base + 16)
    return line
end
-- The refresh every unit-editor row shares: the row's refreshers, then the "Own look" link or the "Needs:" line and the
-- row height. Runs once now and on every show. old/invoke give the disabled reason for the "Needs:" line.
function Rows.WireRefresh(holder, ctx, setting, scope, ui, Active, widget, old, invoke)
    local inherited, rowHeight
    if setting.overrideSwitch and scope ~= "all frames" then
        inherited, rowHeight = Rows.OwnLookLink(holder, ui, Active)
    end
    local needs, baseHeight = nil, holder:GetHeight()
    local function Refresh()
        if not Active() then return end
        for _, refresh in ipairs(ctx.refreshers) do refresh() end
        if inherited then
            local shared = not M.GlobalPage.ScopeHasOverride(scope, setting.overrideSwitch)
            inherited:SetShown(shared)
            holder:SetHeight(shared and rowHeight + 20 or rowHeight)
        elseif old and (widget._msuf2AppliedEnabled == false or needs) then
            needs = Rows.NeedsLine(holder, needs, widget._msuf2AppliedEnabled == false and Rows.NeedsText(old, invoke) or nil, baseHeight)
            holder.needsLine = needs
        end
    end
    Refresh()
    holder:SetScript("OnShow", Refresh)
    holder.RefreshEditorRow = Refresh
end

-- A switch row reads as the thing it turns on: "Show heal prediction" becomes "Heal prediction".
function Rows.SwitchLabel(row)
    local label = row.label
    if row.kind ~= "toggle" or type(label) ~= "string" then return label end
    local rest = label:match("^Show (.+)$") or label:match("^Enable (.+)$")
    return rest and (rest:sub(1, 1):upper() .. rest:sub(2)) or label
end
function Rows.PlainSwitchLabel(widget, setting)
    local label = setting.plainLabel and widget and (widget._msuf2Label or widget._msuf2Title)
    if not label then return end
    -- History and undo keep the full wording the page row writes under.
    if not widget._msuf2EditorHistoryWidget then
        local full = label:GetText()
        widget._msuf2EditorHistoryWidget = { _msuf2Label = { GetText = function() return full end } }
    end
    M.Theme.SetTranslatedText(label, M.Tr(setting.label))
end

-- Every row is built once from its spec (Specs/MSUF_Menu2_Specs_*.lua); a setting without a spec is a missing spec, not a fallback.
function Rows.BuildRow(parent, setting, ui, width, groupScope)
    local scope = groupScope or ui.scope
    local widget, holder = M.EditorSpecRows.Build(parent, setting, ui, width, scope, M.EditorSpecs.Row(setting, scope))
    Rows.PlainSwitchLabel(widget, setting)
    ui.unitEditorWidgets = ui.unitEditorWidgets or {}
    ui.unitEditorWidgets[setting.key], ui.unitEditorWidgets[setting.control] = widget, widget
    for _, alias in ipairs(setting.aliases or {}) do ui.unitEditorWidgets[alias] = widget end
    return widget, holder
end

local barSwitchDefaults = { healthGlossEnabled = false, powerGlossEnabled = false, enableAbsorbBar = true, healAbsorbEnabled = true }
function Rows.ReadPresence(setting, scope)
    -- A group scope ("gf_<group>") has no unit: its status switch reads like any saved value below.
    local isUnit = not scope:find("^gf_")
    if setting.section == "timer_bars" and setting.control:match("%.enabled$") then
        return MSUF.TimerBars.Get(setting.prepareValue, "enabled") == true
    end
    if isUnit and setting.status and setting.control:match("%.status%.selected%.enabled$") then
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
            return M.EditorSpecs.Bars.Invoker(M.EditorSpecs.UnitOf(setting, scope))(M.GlobalPage.BarScopeGet, field, default) == true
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
    local spec = M.EditorSpecs.PresenceFor(setting, scope)
    if spec and spec.read then return spec.read(M.EditorSpecs.UnitOf(setting, scope)) end
    local access = M.EditorSpecs.Access(setting, scope)
    return access and access.get()
end

function Rows.PresenceEnabled(setting, scope)
    if not M.UnitEditorOverrides.CanEdit(scope, setting) then return false end
    if setting.section == "timer_bars" and setting.control:match("%.enabled$") then
        return MSUF.TimerBars.IsAvailable(setting.prepareValue)
    end
    if setting.page == "opt_bars" then
        local field = setting.savedKey:match("%.([%w]+)$")
        if barSwitchDefaults[field] ~= nil or field == "healPredEnabled" then
            return M.EditorSpecs.Bars.Invoker(M.EditorSpecs.UnitOf(setting, scope))(M.GlobalBarsParts.ScopedControls)
        end
    end
    if not scope:find("^gf_") and (setting.prepareKind == "unitTextureLayer" or setting.control:match("%.unit%.text%.%a+%.show$")
        or setting.status and setting.control:match("%.status%.selected%.enabled$")) then
        return M.UnitPage.FrameEnabled(scope)
    end
    local spec = M.EditorSpecs.PresenceFor(setting, scope)
    if spec and spec.enabled then return spec.enabled(M.EditorSpecs.UnitOf(setting, scope)) end
    local access = M.EditorSpecs.Access(setting, scope)
    return access and access.enabled and access.enabled()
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
        return M.UnitPage.SetTextureLayerShown(scope, slot, enabled, M.cache.uf_editor.editorUI.ctx)
    end
    local access = M.EditorSpecs.Access(setting, scope)
    if not access or not Rows.PresenceEnabled(setting, scope) then return false end
    if access.get() ~= enabled then access.write(enabled) end
    local applied = Rows.ReadPresence(setting, scope) == enabled
    if applied and scope == "all frames" then
        local sample = M.cache.uf_editor.editorUI.sharedSample
        if sample then sample:RequestRefresh() end
    end
    return applied
end

function Rows.BindPresence(ui, part, check)
    local setting, scope = part.presence, ui.scope
    if not setting then return end
    local function Active()
        local hit = check:GetParent().hit
        return M.activeKey == "uf_editor" and ui.scope == scope and check:IsVisible() and hit and hit.part == part and not hit.setting
    end
    if not M.EditorSpecs.BindPresence(setting, scope, check, Active) then return end
    ui.unitEditorWidgets = ui.unitEditorWidgets or {}
    ui.unitEditorWidgets[setting.key], ui.unitEditorWidgets[setting.control] = check, check
    return check
end
