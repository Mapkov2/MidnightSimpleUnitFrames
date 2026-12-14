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

local UnitAnchor = {
    choices = VT("GLOBAL", "Global anchor", "EssentialCooldownViewer", "Essential cooldown viewer",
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
-- The closures below are built once per row for its unit, so every dropdown read and
-- every refresh is a single call.
function UnitAnchor.ValuesFor(unit)
    return function()
        local values = {}
        local conf = GetConf(unit)
        local custom = UnitAnchor.CustomName(conf)
        local _, automaticProviderLabel = AutomaticCooldownProvider()
        local cooldownAnchorEnabled = CooldownAnchorEnabled()
        if custom ~= "" then
            local text = custom
            if #text > 24 then text = text:sub(1, 21) .. "..." end
            values[#values + 1] = { value = "__CUSTOM", text = M.Format("Custom: %s", text) }
        end
        local available = M.AnchorTargetValues(UnitAnchor.choices, conf.anchorToUnitframe, unit)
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
        if UnitAnchor.CustomName(conf) ~= "" then return "__CUSTOM" end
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
function UnitAnchor.PointValueFor(unit)
    return function()
        local point = GetConf(unit).point or "CENTER"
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
-- The rows of the Anchor part that save a value: the two dropdowns and the Cooldown Manager switch.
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
                conf.anchorToUnitframe = v or "GLOBAL"
                conf.anchorFrameName = nil
                UnitAnchor.Apply(unit)
            end,
            -- Changing the anchor target also clears any custom anchor frame name (same unit root).
            meta = SettingMeta(ctx, "anchoring.anchor_to", unit, "anchorToUnitframe"), scope = unit,
        },
        point = { "dropdown", "point", "CENTER", { "Anchor", UnitAnchor.Points(), width },
            get = UnitAnchor.PointValueFor(unit),
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            companionWrites = { unit .. ".relativePoint" },
            set = function(v)
                local conf = GetConf(unit)
                v = v or "CENTER"
                conf.point = v
                conf.relativePoint = v
                UnitAnchor.Apply(unit)
            end,
            -- The anchor point writes point and relativePoint together (same unit root).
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

local function SetCustom(unit, value)
    value = value or ""
    local conf = GetConf(unit)
    conf.anchorFrameName = (value ~= "") and value or nil
    if value ~= "" or UnitAnchor.CustomName(conf) ~= "" then conf.anchorToUnitframe = "GLOBAL" end
    UnitAnchor.Apply(unit)
end
local function Clear(unit)
    local conf = GetConf(unit)
    conf.anchorFrameName = nil
    if UnitAnchor.CustomName(conf) ~= "" then conf.anchorToUnitframe = "GLOBAL" end
    UnitAnchor.Apply(unit)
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
            action = function() return action(unit) end }
    end)
end
Button("clear", "Clear", "clear_unit_custom_anchor", Clear)
Button("pick", "Pick", "start_unit_custom_anchor_picker", function(unit)
    local overlay = MSUF.Require("MSUF_EnsureAnchorPicker", FILE)()
    if not overlay then return end
    overlay._isCandidateAllowed = CandidateAllowed(unit)
    overlay._onPick = function(frameName)
        M.RunWithHistory("Pick custom anchor", "unit:anchorPick:" .. tostring(unit), function() SetCustom(unit, frameName or "") end)
    end
    M.ShowAnchorPicker(overlay)
end)

-- Anchor To, Anchor Point and the Cooldown Manager switch. The Cooldown Manager switch renames the Global anchor choice, so
-- it repaints its neighbours.
for control, name in pairs({ anchor_to = "anchorTo", anchor_point = "point", cooldown_manager = "cooldown" }) do
    Specs.AddRow("unit.anchoring." .. control, function(env)
        local row = UnitAnchor.Rows(env.ctx, env.unit, env.width)[name]
        return { kind = row[1] == "switch" and "toggle" or "dropdown", values = row[4][2],
            dependents = name == "cooldown" or nil, row = row }
    end)
end

Specs.AddRow("unit.anchoring.custom.value", function(env)
    local unit = env.unit
    return { kind = "custom", build = function(ctx, row, width, Active, Enabled)
        local Shared, W = M.UnitSectionsShared, M.Widgets
        local editor = Shared.CustomAnchorEditor(ctx, row, {
            x = 0, y = 0, width = width - 110,
            getValue = function() if Active() then return UnitAnchor.CustomName(GetConf(unit)) end end,
            setValue = function(value) SetCustom(unit, value) end,
            isCandidateAllowed = CandidateAllowed(unit),
            clearValue = function() SetCustom(unit, "") end,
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
