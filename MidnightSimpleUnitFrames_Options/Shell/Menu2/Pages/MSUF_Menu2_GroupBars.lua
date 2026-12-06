local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.GetMenu2Namespace()
local FILE = "Shell/Menu2/Pages/MSUF_Menu2_GroupBars.lua"

local GP = M.GroupPage or {}
local UnitSectionShared = M.UnitSectionsShared or {}
local VT = M.ValueTextList
local GF, Conf, Val, QueueGF, Set, Bool, Num = GP.GF, GP.Conf, GP.Val, GP.QueueGF, GP.Set, GP.Bool, GP.Num
local CurrentScope = GP.CurrentScope
local GF_DISPEL_OVERLAY_TRIGGERS = VT("BORDER", "Use Dispel border detects", "BY_ME", "Dispellable by me",
    "BY_RAID", "Dispellable by group", "DISPEL_TYPE", "Any dispel type")
local function RequestGroupBarsRefresh(ctx, reason)
    if M.RequestRefresh then M.RequestRefresh(ctx, reason or "gf-bars-ui") elseif M.Refresh then M.Refresh(ctx) end
end
local function ScopeNumberCommand(_, ctx, row)
    local key, default, mode = row[2], row[3], row.domain or "visual"
    return {
        get = function() return Num(CurrentScope(), key, default) end,
        write = { call = Set, group = true, numberDefault = default, args = { mode } }, --[[schema setter: GroupBars.1]]
    }
end
local function NormalizeGFDispelOverlayTrigger(value)
    local gf = GF and GF()
    if gf and type(gf.NormalizeDispelOverlayTrigger) == "function" then return gf.NormalizeDispelOverlayTrigger(value) end
    if value == "BORDER" or value == "INHERIT" or value == "SAME" then return "BORDER" end
    if value == "BY_RAID" or value == "RAID" or value == "GROUP" or value == "BY_GROUP" then return "BY_RAID" end
    if value == "DISPEL_TYPE" or value == "TYPE" or value == "ANY_DISPEL_TYPE" then return "DISPEL_TYPE" end
    if value == "ANY_DEBUFF" or value == "ANY" or value == "ALL_DEBUFFS" then return "DISPEL_TYPE" end
    return "BY_ME"
end
local function DispelTriggerCommand(_, ctx, row)
    return {
        get = function() return NormalizeGFDispelOverlayTrigger(Val(CurrentScope(), row[2], "BORDER")) end,
        customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.", write = {
                call = Set, group = true, convert = NormalizeGFDispelOverlayTrigger, args = { "visual" },
                after = ctx and function() RequestGroupBarsRefresh(ctx, row.reason) end
            } --[[schema setter: H4.GroupBars.1]],
    }
end
-- The runtime preview setter is resolved once, on first use; the core publishes it before this page loads.
local dispelPreview
local function DispelPreviewRunning() return MSUF.PublicGlobals.MSUF_DispelOverlayPreviewMode == true end
local DISPEL_PREVIEW_SET = "Changes preview or editor selection state through its existing owner."
local function SetDispelPreview(value)
    dispelPreview = dispelPreview or MSUF.Require("MSUF_SetDispelOverlayPreview", FILE)
    dispelPreview(value and true or false, value and CurrentScope() or nil)
end
-- Stops the stand-in tint (the switch hides, or the Dispel Overlay master goes off) and clears the switch.
local function StopDispelPreview(control)
    if not DispelPreviewRunning() then return end
    SetDispelPreview(false)
    if control and control.SetChecked then control:SetChecked(false) end
end
local GF_DISPEL_SYMBOL_STYLES = UnitSectionShared.DispelSymbolStyles()
local GF_DISPEL_SYMBOL_MODES = VT("TOP", "Highest priority only", "ALL", "One per dispel type")
local GF_DISPEL_SYMBOL_GROWTH = VT("RIGHT", "Right", "LEFT", "Left", "UP", "Up", "DOWN", "Down")
local GF_DISPEL_SYMBOL_ANCHORS = VT("TOPLEFT", "Top Left", "TOP", "Top", "TOPRIGHT", "Top Right",
    "LEFT", "Left", "CENTER", "Center", "RIGHT", "Right",
    "BOTTOMLEFT", "Bottom Left", "BOTTOM", "Bottom", "BOTTOMRIGHT", "Bottom Right")
-- The dispel value lists and trigger normalizer the editor spec rows (Specs/MSUF_Menu2_Specs_GroupIndicators.lua) share with this page.
M.GroupBarsParts = {
    DispelOverlayTriggers = GF_DISPEL_OVERLAY_TRIGGERS, DispelSymbolStyles = GF_DISPEL_SYMBOL_STYLES,
    DispelSymbolModes = GF_DISPEL_SYMBOL_MODES, DispelSymbolGrowth = GF_DISPEL_SYMBOL_GROWTH,
    DispelSymbolAnchors = GF_DISPEL_SYMBOL_ANCHORS, NormalizeDispelTrigger = NormalizeGFDispelOverlayTrigger,
    ScopeNumberCommand = ScopeNumberCommand, DispelTriggerCommand = DispelTriggerCommand, StopDispelPreview = StopDispelPreview,
    DispelPreviewRunning = DispelPreviewRunning, SetDispelPreview = SetDispelPreview, DISPEL_PREVIEW_SET = DISPEL_PREVIEW_SET,
}

-- The Group Text rules (percent, absorb and power-text switches) the editor spec rows share.
local function TextModeHasPercent(mode)
    return tostring(mode or ""):find("PERCENT", 1, true) ~= nil
end
local function SlotHidePercentSymbol(scope, key)
    local conf = Conf(scope)
    if conf and conf[key] ~= nil then return conf[key] == true end
    local db = M.EnsureDB and M.EnsureDB()
    local g = db and db.general
    return g and g.hidePercentSymbol == true
end
-- The rules the editor spec rows (Specs/MSUF_Menu2_Specs_GroupLayoutAdditional.lua) share with the text tabs.
M.GroupBarsParts.SlotHidePercentSymbol = SlotHidePercentSymbol
local function IsPowerTextEnabled()
    local gf = GF()
    if gf and type(gf.IsPowerTextEnabled) == "function" then return gf.IsPowerTextEnabled(CurrentScope(), Conf(CurrentScope())) and true or false end
    return Bool(CurrentScope(), "showPowerText", false) or Bool(CurrentScope(), "showPower", false)
end
local function SetPowerTextEnabled(enabled)
    local gf = GF()
    if gf and type(gf.SetPowerTextEnabled) == "function" then
        gf.SetPowerTextEnabled(CurrentScope(), enabled and true or false)
        QueueGF(CurrentScope(), "visual")
    else
        Set(CurrentScope(), "showPowerText", enabled and true or false, "visual")
        Set(CurrentScope(), "showPower", enabled and true or false, "visual")
    end
end
M.GroupBarsParts.IsPowerTextEnabled, M.GroupBarsParts.SetPowerTextEnabled = IsPowerTextEnabled, SetPowerTextEnabled
local ABSORB_STYLE_VALUES = VT("off", "Off", "value", "+ Value", "icon", "|TInterface\\Icons\\INV_Shield_06:14|t + Value")
M.GroupBarsParts.AbsorbStyles = ABSORB_STYLE_VALUES
-- The HP and Power value tabs: { kind, value label, switch label, key prefix of the slot modes, key prefix of the slot flags, font size
-- key, font size default, delimiter key }, and the three slots of a tab. The editor spec rows (Specs/MSUF_Menu2_Specs_GroupLayoutAdditional.lua)
-- read the same tables and the slot rules below.
local TEXT_VALUE_TABS = {
    { "hp", "HP value", "Show HP Text", "text", "hpText", "hpFontSize", 10, "textDelimiter" },
    { "power", "Power value", "Show Power Text", "powerText", "powerText", "powerFontSize", 9, "powerTextDelimiter" },
}
local HP_ABSORB_ICON = "hpAbsorbIcon"
local function TextSlotSpecs(tab)
    local slots = {}
    for _, slot in ipairs({ { "left", "Left", "NONE" }, { "center", "Center", "PERCENT" }, { "right", "Right", "NONE" } }) do
        slots[slot[1]] = {
            key = tab[4] .. slot[2], default = slot[3], hidePercentKey = tab[5] .. slot[2] .. "HidePercentSymbol",
            absorbIconKey = tab[1] == "hp" and tab[5] .. slot[2] .. "AbsorbIcon" or nil,
        }
    end
    return slots
end
-- A slot's Mode as the dropdown shows it (an HP mode without its absorb part), the mode a pick writes (it keeps the slot's absorb
-- part when the new mode supports one) and the slot's Absorb style and writes. absorb is true for the HP tab.
local function SlotMode(scope, slot) return Val(scope, slot.key, slot.default) end
local function SlotModeShown(scope, slot, absorb)
    local mode = SlotMode(scope, slot)
    return absorb and M.UnitSectionsShared.HealthBaseMode(mode) or mode
end
local function SlotModeConvert(scope, slot, absorb, value)
    local mode, Shared = value or slot.default, M.UnitSectionsShared
    if absorb and Shared.HealthModeHasAbsorb(SlotMode(scope, slot)) and Shared.HealthModeSupportsAbsorb(mode) then
        mode = Shared.HealthModeWithAbsorb(mode, true)
    end
    return mode
end
local function SlotSupportsAbsorb(scope, slot) return M.UnitSectionsShared.HealthModeSupportsAbsorb(SlotMode(scope, slot)) end
local function AbsorbStyle(scope, slot)
    if not M.UnitSectionsShared.HealthModeHasAbsorb(SlotMode(scope, slot)) then return "off" end
    return Bool(scope, slot.absorbIconKey, Bool(scope, HP_ABSORB_ICON, false)) and "icon" or "value"
end
-- Returns the mode the slot now has.
local function SetAbsorb(scope, slot, value)
    local mode = M.UnitSectionsShared.HealthModeWithAbsorb(SlotMode(scope, slot), value ~= "off")
    Set(scope, slot.key, mode, "visual")
    if value ~= "off" then Set(scope, slot.absorbIconKey, value == "icon", "font") end
    return mode
end
local slotRules = M.GroupBarsParts
slotRules.TextValueTabs, slotRules.TextSlotSpecs, slotRules.TextModeHasPercent = TEXT_VALUE_TABS, TextSlotSpecs, TextModeHasPercent
slotRules.SlotModeShown, slotRules.SlotModeConvert, slotRules.SlotSupportsAbsorb = SlotModeShown, SlotModeConvert, SlotSupportsAbsorb
slotRules.AbsorbStyle, slotRules.SetAbsorb = AbsorbStyle, SetAbsorb
M.RegisterEditorSource("gf_bars", { title = "MSUF Group Dispel Overlay", version = 22 })

