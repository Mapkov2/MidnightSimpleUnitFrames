local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs

-- The custom anchor frame of a unit (7.0 page: Pages/MSUF_Menu2_UnitSections_Layout.lua, BuildLayout): a composite
-- row (a text box with Pick and Clear beside it, built by UnitSectionsShared.CustomAnchorEditor) and the Pick and
-- Clear buttons. The composite row is "custom" (the spec builds the page's own editor with the page's own options);
-- Clear and Pick are buttons. tools/tests/menu_editor_spec_equiv.lua holds each to the page's control.
local FILE = "Shell/Menu2/Specs/MSUF_Menu2_Specs_Anchor.lua"
local STANDARD = M.KeySetFromWords("GLOBAL global FREE EssentialCooldownViewer UtilityCooldownViewer BuffIconCooldownViewer player target "
    .. "targettarget focustarget focus pet")

local function Conf(unit) return M.UnitPage.GetConf(unit) end
local function CustomName(conf)
    local custom = type(conf.anchorFrameName) == "string" and conf.anchorFrameName or ""
    if custom ~= "" then return custom end
    local raw = conf.anchorToUnitframe
    if type(raw) == "string" and raw ~= "" and STANDARD[raw] ~= true then return raw end
    return ""
end
local function Apply(unit) M.RequestUnitDomains(unit, "MSUF2_ANCHORING", { preview = true }) end
local function SetCustom(unit, value)
    value = value or ""
    local conf = Conf(unit)
    conf.anchorFrameName = (value ~= "") and value or nil
    if value ~= "" or CustomName(conf) ~= "" then conf.anchorToUnitframe = "GLOBAL" end
    Apply(unit)
end
local function Clear(unit)
    local conf = Conf(unit)
    conf.anchorFrameName = nil
    if CustomName(conf) ~= "" then conf.anchorToUnitframe = "GLOBAL" end
    Apply(unit)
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
        -- The anchor section is not gated by the frame switch: Pick and Clear work on a hidden frame too.
        return { kind = "button", alwaysOn = true, row = { "button", path, nil, { label } },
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
    overlay:Show()
end)

-- Anchor To, Anchor Point and the Cooldown Manager switch: the page's own rows (UnitPage.AnchorRows) without their card
-- position. The Cooldown Manager switch renames the Global anchor choice, so it repaints its neighbours.
for control, name in pairs({ anchor_to = "anchorTo", anchor_point = "point", cooldown_manager = "cooldown" }) do
    Specs.AddRow("unit.anchoring." .. control, function(env)
        local row = M.UnitPage.AnchorRows(env.ctx, env.unit, env.width)[name]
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
            getValue = function() if Active() then return CustomName(Conf(unit)) end end,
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
