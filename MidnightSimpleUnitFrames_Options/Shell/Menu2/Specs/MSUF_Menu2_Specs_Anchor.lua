local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs

-- The Anchor part of a unit: Anchor To, Anchor Point, the Cooldown Manager switch and the custom anchor frame (a composite
-- row: a text box with Pick and Clear beside it, built by UnitSectionsShared.CustomAnchorEditor, and the Pick and Clear
-- buttons). The composite row is "custom" (the spec builds the shared editor with its own options); Clear and Pick are
-- buttons. tools/tests/menu_editor_spec_equiv.lua holds each row to its control.
local FILE = "Shell/Menu2/Specs/MSUF_Menu2_Specs_Anchor.lua"
local VT = M.ValueTextList
-- Resolved once at load, so the value and refresh paths that call them never resolve a name.
local AutomaticCooldownProvider = MSUF.Require("MSUF_GetAutomaticCooldownAnchorProvider", FILE)
local CooldownEnabled = MSUF.Require("MSUF_IsCooldownAnchorEnabled", FILE)
local SetCooldownEnabled = MSUF.Require("MSUF_SetCooldownAnchorEnabled", FILE)
local function GetConf(unit) return M.UnitPage.GetConf(unit) end
--- The Integrations module answers whether the switch is on.
local function CooldownAnchorEnabled()
    return CooldownEnabled(M.UnitPage.GetGeneral()) == true
end

local ESSENTIAL = "EssentialCooldownViewer"
local UnitAnchor = {
    choices = VT("GLOBAL", "Global anchor", "UIParent", "Screen", ESSENTIAL, "Essential cooldown viewer",
        "UtilityCooldownViewer", "Utility cooldown viewer", "BuffIconCooldownViewer", "Tracked buffs viewer",
        "player", "Player frame", "target", "Target frame", "targettarget", "Target of Target frame",
        "focustarget", "Focus Target frame", "focus", "Focus frame", "pet", "Pet frame"),
    standard = M.KeySetFromWords("GLOBAL global FREE EssentialCooldownViewer UtilityCooldownViewer BuffIconCooldownViewer player target targettarget " ..
        "focustarget focus pet"),
    listed = M.KeySetFromWords "player target targettarget focustarget focus pet EssentialCooldownViewer UtilityCooldownViewer BuffIconCooldownViewer",
}
function UnitAnchor.CustomName(conf)
    local custom = (type(conf.anchorFrameName) == "string" and conf.anchorFrameName) or ""
    if custom ~= "" then return custom end
    local raw = conf.anchorToUnitframe
    if type(raw) == "string" and raw ~= "" and UnitAnchor.standard[raw] ~= true then return raw end
    return ""
end
local function NamedChoice(custom)
    if custom == ESSENTIAL then return ESSENTIAL end
    if custom == "UIParent" or custom == "UI_Parent" then return "UIParent" end
end
-- The closures below are built once per row for its unit, so every dropdown read and
-- every refresh is a single call.
function UnitAnchor.ValuesFor(unit)
    return function()
        local values = {}
        local conf = GetConf(unit)
        local custom = UnitAnchor.CustomName(conf)
        local _, automaticProviderLabel = AutomaticCooldownProvider()
        local cooldownAnchorEnabled = CooldownAnchorEnabled()
        local choice = NamedChoice(custom)
        if custom ~= "" and not choice then
            local text = custom
            if #text > 24 then text = text:sub(1, 21) .. "..." end
            values[#values + 1] = { value = "__CUSTOM", text = M.Format("Custom: %s", text) }
        end
        local available = M.AnchorTargetValues(UnitAnchor.choices, choice or conf.anchorToUnitframe, unit)
        for i = 1, #available do
            local item = available[i]
            if item.value == "GLOBAL" or item.value ~= unit then
                if item.value == "GLOBAL" and automaticProviderLabel and cooldownAnchorEnabled then
                    values[#values + 1] = {
                        value = "GLOBAL",
                        text = M.Format("Global anchor (%s Anchor)", automaticProviderLabel),
                    }
                else
                    values[#values + 1] = item
                end
            end
        end
        return values
    end
end
function UnitAnchor.ValueFor(unit)
    return function()
        local conf = GetConf(unit)
        local custom = UnitAnchor.CustomName(conf)
        if custom ~= "" then return NamedChoice(custom) or "__CUSTOM" end
        local v = conf.anchorToUnitframe
        if UnitAnchor.listed[v] then return v end
        return "GLOBAL"
    end
end
-- The named points come from the shared unit model, which loads after this file: resolved on first use.
function UnitAnchor.Points()
    UnitAnchor.points = UnitAnchor.points or M.UnitSectionsShared.PointValues()
    return UnitAnchor.points
end
function UnitAnchor.PointValueFor(unit, field)
    return function()
        local conf = GetConf(unit)
        local point = conf[field] or conf.point or "CENTER"
        local points = UnitAnchor.Points()
        for i = 1, #points do
            if points[i].value == point then return point end
        end
        return "CENTER"
    end
end
function UnitAnchor.Apply(unit)
    M.RequestUnitDomains(unit, "MSUF2_ANCHORING", { preview = true })
end
-- The first-row rule is a per-frame opt-in. Unlike the global anchor it uses
-- the named viewer even when the frame originally selected it in Attach to.
function Specs.HasCooldownRowAnchor(scope)
    local conf = GetConf(scope)
    local named = conf.anchorFrameName
    return named == ESSENTIAL or (not named or named == "") and conf.anchorToUnitframe == ESSENTIAL
end
-- Essential Cooldowns owns both points for units with an edge rule.
function Specs.AnchorPointsEditable(unit)
    if not M.SupportsAnchorTarget(ESSENTIAL) then return true end
    local conf, general = GetConf(unit), M.UnitPage.GetGeneral()
    local name = conf.anchorFrameName
    if not name or name == "" then name = conf.anchorToUnitframe end
    if not name or name == "" or name == "GLOBAL" or name == "global" or name == "FREE" then
        name = CooldownEnabled(general) and ESSENTIAL or general.anchorName
    end
    return name ~= ESSENTIAL or MSUF.UF.Config.CooldownAnchorRule(unit, conf, general) == nil
end
local relativeLabel = "Point on anchor"
Specs.AddRow("unit.anchoring.relative_point", function(env)
    local unit = env.unit
    return { kind = "dropdown", values = UnitAnchor.Points(), dependents = true,
        row = { "dropdown", "relativePoint", "CENTER", { relativeLabel, UnitAnchor.Points(), env.width },
            get = UnitAnchor.PointValueFor(unit, "relativePoint"), scope = unit,
            write = { source = function() return GetConf(unit) end, after = function() UnitAnchor.Apply(unit) end },
            meta = M.UnitPage.SettingMeta(env.ctx, "anchoring.relative_point", unit, "relativePoint") } }
end)
local firstRowLabel = "Align with the first cooldown row"
Specs.AddRow("unit.anchoring.first_row", function(env)
    local unit = env.unit
    return { kind = "toggle", dependents = true, enabled = Specs.HasCooldownRowAnchor,
        row = { "switch", "cooldownAnchorFrameTop", false, { firstRowLabel }, scope = unit,
            get = function()
                local conf = GetConf(unit)
                return conf.anchorFrameName == ESSENTIAL and conf.cooldownAnchorFrameTop == true
            end,
            set = function(on)
                local conf = GetConf(unit)
                conf.cooldownAnchorFrameTop = on == true
                conf.anchorToUnitframe = on and "GLOBAL" or ESSENTIAL
                conf.anchorFrameName = on and ESSENTIAL or nil
                UnitAnchor.Apply(unit)
            end,
            customSetReason = "The first-row rule needs a named Essential Cooldowns anchor.",
            companionWrites = { unit .. ".anchorFrameName", unit .. ".anchorToUnitframe" },
            meta = M.UnitPage.SettingMeta(env.ctx, "anchoring.first_row", unit, "cooldownAnchorFrameTop") } }
end)

-- Menu offsets keep the same bounds as Edit Mode but also accept a decimal
-- point or comma. Restore the saved number on invalid input.
function Specs.FocusAnchorOffset(ui, key)
    local input = ui.unitEditorWidgets and ui.unitEditorWidgets[key]
    if input and input:IsVisible() and input:IsEnabled() and not ui.partOffNow and not M.IsConfigCombatLocked() then
        input:SetFocus()
        return true
    end
end

local function DecimalOffset(field, label, scope, meta, get, write, env)
    local input
    local function Set(value)
        local n = tonumber((tostring(value):gsub(",", ".")))
        if n and n >= -4096 and n <= 4096 and n ~= get() then write(n) end
        if input then input:SetText(tostring(get())) end
    end
    local function Bind(edit)
        input = edit
        M.PreviewSelectionBar.BindNumberSelection(edit)
        if not env then return end
        local ui, key = env.ui, env.setting.key
        local isY = field == "offsetY"
        local other = env.setting.anchorPeer
        edit:SetScript("OnTabPressed", function(self)
            local current, part = ui.scope, ui.inspectedKey
            local advance = isY == IsShiftKeyDown()
            self:ClearFocus() -- Commit on blur, as for a mouse click outside.
            if advance and ui.scope == current and ui.inspectedKey == part and ui.unitEditorWidgets[key] == self then
                Specs.FocusAnchorOffset(ui, other)
            end
        end)
    end
    return { kind = "textinput", dependents = true, beforeBind = Bind,
        row = { "textinput", field, 0, { label }, get = get, set = Set, scope = scope,
            meta = meta, commitOnBlur = true, customSetReason = "Accept decimal anchor offsets within the Edit Mode limits." } }
end

-- Frame Defaults keeps the on/off switch in Basics. Customize exposes the
-- same alignment as the first-run question, plus the origin of that layout.
local alignLabel, originLabel = "Cooldown alignment", "Layout origin Y"
local alignments = VT("DEFAULT", "Default", "TOP", "Above", "CENTER", "Centered on", "BOTTOM", "Below")
local function Alignment()
    local p = M.UnitPage.GetGeneral().cooldownAnchorPosition
    if p == "TOP" or p == "CENTER" or p == "BOTTOM" then return p end
    return "DEFAULT"
end
local function OriginAvailable() return CooldownAnchorEnabled() and Alignment() ~= "DEFAULT" end
function Specs.AddCooldownLayout(part, source)
    if not M.UnitPage.CooldownAnchorSupported() then return end
    local function Add(field, label, path, kind, available)
        local id = "menu2." .. source.page .. ".unit.anchoring." .. path
        part.settings[#part.settings+1] = { key = id, control = id, savedKey = "general." .. field,
            kind = kind, label = label, page = source.page, section = source.section, group = source.group, cooldownLayout = available }
    end
    Add("cooldownAnchorPosition", alignLabel, "cooldown_alignment", "dropdown", CooldownAnchorEnabled)
    Add("cooldownAnchorLayoutY", originLabel, "cooldown_origin", "textinput", OriginAvailable)
end
-- Read labels only when a selector opens. Opening it must never construct live or preview frames.
function M.FrameAnchorValues(selected, exclude, chat)
    local registry = MSUF.EditModeController.Registry
    local values, found = M.ValueTextList("none", "None"), selected == "none"
    local keys = registry.Order()
    for i = 1, #keys do
        local key = keys[i]
        if key ~= exclude and registry.IsAnchorTarget(key) then
            local element = registry.Get(key)
            local label = M.Tr(element.label)
            if element.externalPublicElement then label = M.Tr(element.group) .. " - " .. label end
            values[#values + 1] = { value = key, text = label, translate = false }
            if key == selected then found = true end
        end
    end
    if chat then
        values[#values + 1] = { value = "chat", text = "Chat" }
        if selected == "chat" then found = true end
    end
    if not found and type(selected) == "string" and selected ~= "" then
        local element = registry.Get(selected)
        values[#values + 1] = { value = selected, disabled = true, translate = false,
            text = M.Format("%s (unavailable on this client)", element and M.Tr(element.label) or M.Tr("Anchor")) }
    end
    return values
end

-- The one Cooldown Manager switch (a global key) and its layout sit in every unit frame's Whole frame > Position, under the catalog
-- alias of that unit; All frames lists them no more (EditorRoutes.MovedFromAllFrames).
function Specs.AddCooldownAnchor(part, scope)
    if not M.UnitPage.CooldownAnchorSupported() then return end
    local page = "uf_" .. scope
    local id = "menu2." .. page .. ".unit.anchoring.cooldown_manager"
    local switch = { key = id, control = id, savedKey = "general.anchorToCooldown", kind = "toggle", label = "Follow Blizzard's Essential Cooldowns",
        page = page, section = "anchoring", group = "size", factoryValue = false, scalarReset = true }
    part.settings[#part.settings + 1] = switch
    Specs.AddCooldownLayout(part, switch)
end
Specs.AddRow("unit.anchoring.cooldown_alignment", function(env)
    return { kind = "dropdown", values = alignments, dependents = true, alwaysOn = true, enabled = CooldownAnchorEnabled,
        row = { "dropdown", "cooldownAnchorPosition", "DEFAULT", { alignLabel, alignments, env.width },
            get = Alignment, scope = "general",
            set = function(value) SetCooldownEnabled(true, false, value) end,
            companionWrites = { "general.cooldownAnchorLayoutY", "general.cooldownAnchorLayoutPlayerY", "general.cooldownAnchorLayoutTargetY" },
            customSetReason = "The first layout choice remembers the existing screen origin.",
            meta = M.UnitPage.SettingMeta(env.ctx, "anchoring.cooldown_alignment", "general", "cooldownAnchorPosition") } }
end)
Specs.AddRow("unit.anchoring.cooldown_origin", function(env)
    local meta = M.UnitPage.SettingMeta(env.ctx, "anchoring.cooldown_origin", "general", "cooldownAnchorLayoutY")
    local decl = DecimalOffset("cooldownAnchorLayoutY", originLabel, "general", meta,
        function() return tonumber(M.UnitPage.GetGeneral().cooldownAnchorLayoutY) or -180 end,
        function(value) SetCooldownEnabled(true, false, Alignment(), value) end)
    decl.alwaysOn, decl.enabled = true, OriginAvailable
    decl.tip = Specs.Tip(originLabel, "This Y value is subtracted from the offsets of frames using the global cooldown anchor.")
    return decl
end)

-- Edit Mode shows rounded screen coordinates. These two fields edit the
-- actual anchor offsets, including fractions. Raid size overrides stay in Scaling.
local function AnchorOffset(env)
    local scope, setting = env.unit, env.setting
    local field = setting.savedKey:match("([^.]+)$")
    local group = scope:match("^gf_(.+)$")
    local gp = M.GroupPage
    local function Get()
        local conf = group and gp.Conf(group) or GetConf(scope)
        return tonumber(conf[field] or conf[field == "offsetX" and "x" or "y"]) or 0
    end
    local function Write(n)
        if group then gp.Set(group, field, n, "rebuild")
        else
            GetConf(scope)[field] = n
            UnitAnchor.Apply(scope)
        end
    end
    local meta = group and gp.ControlMeta(env.ctx, "field." .. field)
        or M.UnitPage.SettingMeta(env.ctx, "anchoring." .. field, scope, field)
    return DecimalOffset(field, setting.label, group and "group" or scope, meta, Get, Write, env)
end
for _, axis in ipairs({ "x", "y" }) do
    Specs.AddRow("unit.anchoring.offset" .. axis, AnchorOffset)
    Specs.AddRow("menu2.gf_layout.group.field.offset" .. axis, AnchorOffset)
end

function Specs.AddAnchorFields(part, scope)
    local group = scope:match("^gf_")
    local page = group and "gf_layout" or "uf_" .. scope
    local prefix = "menu2." .. page .. (group and ".group.field." or ".unit.anchoring.")
    local function Add(field, label, name, kind)
        local id = prefix .. name
        part.settings[#part.settings+1] = { key = id, control = id, savedKey = scope .. "." .. field,
            kind = kind, label = label, page = page, section = group and "anchor" or "anchoring",
            group = "size", anchorOffset = kind == "textinput", cooldownRow = kind == "toggle", anchorPoint = kind == "dropdown" }
    end
    if (scope == "player" or scope == "target") and M.SupportsAnchorTarget(ESSENTIAL) then
        Add("cooldownAnchorFrameTop", firstRowLabel, "first_row", "toggle")
    end
    if not group then Add("relativePoint", relativeLabel, "relative_point", "dropdown") end
    Add("offsetX", "Anchor X", "offsetx", "textinput")
    part.settings[#part.settings].anchorPeer = prefix .. "offsety"
    Add("offsetY", "Anchor Y", "offsety", "textinput")
    part.settings[#part.settings].anchorPeer = prefix .. "offsetx"
end

-- The two dropdowns and the global Cooldown Manager switch.
function UnitAnchor.Rows(ctx, unit, width)
    local SettingMeta = M.UnitPage.SettingMeta
    local _, provider = AutomaticCooldownProvider()
    return {
        anchorTo = { "dropdown", "anchorToUnitframe", "GLOBAL", { "Attach to", UnitAnchor.ValuesFor(unit), width },
            get = UnitAnchor.ValueFor(unit),
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            companionWrites = { unit .. ".anchorFrameName" },
            set = function(v)
                if v == "__CUSTOM" then return end
                local conf = GetConf(unit)
                conf.anchorToUnitframe = v ~= "UIParent" and v or "GLOBAL"
                conf.anchorFrameName = v == "UIParent" and v or nil
                UnitAnchor.Apply(unit)
            end,
            -- Screen stays explicit even if the global anchor later changes.
            meta = SettingMeta(ctx, "anchoring.anchor_to", unit, "anchorToUnitframe"), scope = unit,
        },
        point = { "dropdown", "point", "CENTER", { "Anchor", UnitAnchor.Points(), width },
            get = UnitAnchor.PointValueFor(unit, "point"),
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            companionWrites = { unit .. ".relativePoint" },
            set = function(v)
                local conf = GetConf(unit)
                v = v or "CENTER"
                -- Keep linked points together until the user chose a different point on the anchor.
                if not conf.relativePoint or conf.relativePoint == (conf.point or "CENTER") then conf.relativePoint = v end
                conf.point = v
                UnitAnchor.Apply(unit)
            end,
            -- The linked point belongs to the same unit root.
            meta = SettingMeta(ctx, "anchoring.anchor_point", unit, "point"), scope = unit,
        },
        cooldown = { "switch", "anchorToCooldown", false, { provider and (provider .. " Anchor") or "Follow Blizzard's Essential Cooldowns" },
            get = CooldownAnchorEnabled,
            customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.", set = function(enabled)
                SetCooldownEnabled(enabled, true)
                M.RequestOrRefresh(ctx, "unit-anchoring-cooldown-manager")
            end,
            meta = SettingMeta(ctx, "anchoring.cooldown_manager", "general", "anchorToCooldown"), scope = unit,
        },
    }
end

local function SetCustom(unit, value, ui)
    value = value or ""
    local conf = GetConf(unit)
    conf.anchorFrameName = (value ~= "") and value or nil
    if value ~= "" or UnitAnchor.CustomName(conf) ~= "" then conf.anchorToUnitframe = "GLOBAL" end
    UnitAnchor.Apply(unit)
    if ui and ui.scope == unit then ui:RefreshSelection() end
end
local function Clear(unit, ui)
    local conf = GetConf(unit)
    conf.anchorFrameName = nil
    if UnitAnchor.CustomName(conf) ~= "" then conf.anchorToUnitframe = "GLOBAL" end
    UnitAnchor.Apply(unit)
    if ui and ui.scope == unit then ui:RefreshSelection() end
end
local function CandidateAllowed(unit)
    return function(frame)
        local factory = MSUF.UF and MSUF.UF.Factory
        return not factory or type(factory.IsAnchorCandidateAllowed) ~= "function" or factory.IsAnchorCandidateAllowed(frame, unit)
    end
end

-- The Pick and Clear buttons, with the declaration the page registers for them (an action on the unit's anchor name).
local function Button(path, label, actionKey, action)
    Specs.AddRow("unit.anchoring.custom." .. path, function(env)
        local unit = env.unit
        return { kind = "button", row = { "button", path, nil, { label } },
            spec = function()
                return { id = "menu2." .. env.setting.page .. ".unit.anchoring.custom." .. path, kind = "button", labelKey = label,
                    scope = "unit", applyDomain = "shared", setting = unit .. ".anchorFrameName", actionKey = actionKey }
            end,
            action = function() return action(unit, env.ui) end }
    end)
end
Button("clear", "Clear", "clear_unit_custom_anchor", Clear)
Button("pick", "Pick", "start_unit_custom_anchor_picker", function(unit, ui)
    local overlay = MSUF.Require("MSUF_EnsureAnchorPicker", FILE)()
    if not overlay then return end
    overlay._isCandidateAllowed = CandidateAllowed(unit)
    overlay._onPick = function(frameName)
        M.RunWithHistory("Pick custom anchor", "unit:anchorPick:" .. tostring(unit), function() SetCustom(unit, frameName or "", ui) end)
    end
    M.ShowAnchorPicker(overlay)
end)

-- Anchor To, Anchor Point and the Cooldown Manager switch. The Cooldown Manager switch renames the Global anchor choice, so
-- it repaints its neighbours.
for control, name in pairs({ anchor_to = "anchorTo", anchor_point = "point", cooldown_manager = "cooldown" }) do
    Specs.AddRow("unit.anchoring." .. control, function(env)
        if env.summary and name == "anchorTo" then
            return { kind = "dropdown", reader = UnitAnchor.ValueFor(env.unit), values = UnitAnchor.ValuesFor(env.unit) }
        end
        local row = UnitAnchor.Rows(env.ctx, env.unit, env.width)[name]
        return { kind = row[1] == "switch" and "toggle" or "dropdown", values = row[4][2],
            dependents = true, row = row }
    end)
end

Specs.AddRow("unit.anchoring.custom.value", function(env)
    local unit = env.unit
    return { kind = "custom", build = function(ctx, row, width, Active, Enabled)
        local Shared, W = M.UnitSectionsShared, M.Widgets
        local editor = Shared.CustomAnchorEditor(ctx, row, {
            x = 0, y = 0, width = width - 110,
            getValue = function() if Active() then return UnitAnchor.CustomName(GetConf(unit)) end end,
            setValue = function(value) SetCustom(unit, value, env.ui) end,
            isCandidateAllowed = CandidateAllowed(unit),
            clearValue = function() SetCustom(unit, "", env.ui) end,
            commitTitle = "Set Unit Anchor", commitKey = function() return "unit:anchorCustom:" .. tostring(unit) end,
            pickTitle = "Pick custom anchor", pickKey = function() return "unit:anchorPick:" .. tostring(unit) end,
            attachFocus = function(widget) W.AttachUnitEditFocus(widget, unit, "anchoring") end,
            controlDomain = "unit", controlPageKey = ctx.key, controlPath = "anchoring.custom",
            valueSettingKey = unit .. ".anchorFrameName",
            canWrite = function() return Enabled() and not M.IsConfigCombatLocked() end,
        })
        -- The editor names the row by the control id of its setting, as the page's box is named.
        editor.box._msuf2ControlSchema.id = env.setting.control
        return editor.box
    end }
end)
