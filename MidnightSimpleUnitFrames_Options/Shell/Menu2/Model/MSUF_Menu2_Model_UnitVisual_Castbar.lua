-- Castbar provider state and the value lists the editor's castbar rows reuse (Specs/MSUF_Menu2_Specs_Castbar.lua).
local _, MSUF = ...
local M = MSUF.MSUF2
local FILE = "Shell/Menu2/Model/MSUF_Menu2_Model_UnitVisual_Castbar.lua"
-- Core functions the backend state calls by their global names: required here at load.
M.RequireGlobals(FILE, {
    "MSUF_SuppressBlizzardPlayerCastbars",
    "MSUF_ShowReloadRecommendedPopup",
})
local UP = M.UnitPage
local VT = M.ValueTextList
local CASTBAR_FIELDS, GetGeneral, UnitTopLabel, ReadBool, ReviewedMeta = UP.CASTBAR_FIELDS, UP.GetGeneral, UP.UnitTopLabel, UP.ReadBool, UP.ReviewedMeta
local CastbarBackend = MSUF.Castbars.Backend
local CastbarsOnSettingsChanged = MSUF.Require("MSUF_Castbars_OnSettingsChanged", FILE)
local SuppressBlizzardPlayerCastbars = MSUF.Require("MSUF_SuppressBlizzardPlayerCastbars", FILE)
local ShowReloadRecommendedPopup = MSUF.Require("MSUF_ShowReloadRecommendedPopup", FILE)

local CASTBAR_BACKEND_VALUES = VT("MSUF", "MSUF castbar", "BLIZZARD", "Blizzard castbar", "FORCE_OFF", "Force Off")
local FORCE_OFF_WARNING = "Blizzard castbar is forced off. Without another castbar addon, you may have no player castbar."
local CASTBAR_PREFIX = { player = "castbarPlayer", target = "castbarTarget", focus = "castbarFocus", boss = "bossCast", arena = "arenaCast" }
-- Castbar width and height an unset key reads as: the values the defaults
-- pass seeds (State/Defaults/MSUF_Defaults_Bars.lua). One table for the
-- sliders, their reset values and the spell text width.
local CASTBAR_DEFAULT_SIZE = {
    player = { width = 271, height = 18 }, target = { width = 272, height = 18 },
    focus = { width = 175, height = 18 }, boss = { width = 176, height = 12 }, arena = { width = 176, height = 12 },
}
-- The width source key a unit uses when MSUF_GetCastbarWidthSourceKey names none.
local CASTBAR_MATCH_WIDTH_KEY = {
    player = "castbarPlayerMatchWidth", target = "castbarTargetMatchWidth", focus = "castbarFocusMatchWidth",
    boss = "bossCastbarMatchWidth", arena = "arenaCastbarMatchWidth",
}
local CASTBAR_ICON_POSITIONS = VT("LEFT", "Left", "RIGHT", "Right", "INSIDE_LEFT", "Inside Left", "INSIDE_RIGHT", "Inside Right")
local CASTBAR_TEXT_POSITIONS = VT("LEFT", "Left", "CENTER", "Center", "RIGHT", "Right", "ABOVE", "Above", "BELOW", "Below")
local CASTBAR_TIME_FORMATS = VT("CURRENT", "Remaining", "ELAPSED", "Elapsed", "ELAPSED_MAX", "Elapsed / Total", "CURRENT_MAX", "Remaining / Total")
--- The thickness slider owns on/off (0 hides the border); this picks how the
--- visible border is painted. "Castbar border color" is the only value the
--- Castbar Icon Border Color shortcut applies to.
local CASTBAR_ICON_BORDER_STYLES = VT("NONE", "None", "DARK", "Dark", "CASTBAR", "Castbar border color")
local CASTBAR_WIDTH_SOURCE_VALUES = VT("manual", "Manual width", "unitframe", "Auto: Unit Frame", "essential", "Auto: Essential Cooldowns", "utility",
    "Auto: Utility Cooldowns")
local CASTBAR_TEXT_ALIGN = VT("LEFT", "Left", "CENTER", "Center", "RIGHT", "Right")
local CASTBAR_TRUNCATE_VALUES = VT("AUTO", "Auto fit", "CLIP", "Manual width", "NONE", "No width limit")
local function PlayerFrameDisabled(unit)
    return unit == "player" and not ReadBool(unit, "enabled", true)
end
local function EditorCastbarNotice(unit)
    if not CASTBAR_FIELDS[unit] then return end
    local general = GetGeneral()
    if unit == "player" and CastbarBackend.IsForceOff(unit, general) then return M.Tr(FORCE_OFF_WARNING), false end
    local disabled = PlayerFrameDisabled(unit)
    local backend = CastbarBackend.Resolve(unit, general, disabled)
    if disabled or backend == "MSUF" then return end
    if backend == "HIDE" then return M.Format("%s castbar is off. Turn it on to use the MSUF castbar.", UnitTopLabel(unit)), true end
    return M.Format("%s castbar uses Blizzard. Select MSUF to adjust castbar layout and text behavior.", UnitTopLabel(unit)), true
end
M.UnitPage.EditorCastbarNotice = EditorCastbarNotice

local function OrdinaryPlayerCastbarHidden()
    local general = GetGeneral()
    return not CastbarBackend.IsForceOff("player", general)
        and CastbarBackend.Resolve("player", general, PlayerFrameDisabled("player")) == "HIDE"
end
CASTBAR_BACKEND_VALUES[1].disabled = function() return PlayerFrameDisabled("player") or OrdinaryPlayerCastbarHidden() end
CASTBAR_BACKEND_VALUES[2].disabled = OrdinaryPlayerCastbarHidden

-- Provider and enabled state of one unit's castbar. The section switch and the editor rows
-- (Specs/MSUF_Menu2_Specs_Castbar.lua, through CastbarSpecKit) read and write through it.
local function NewBackendState(unit)
    local fields = CASTBAR_FIELDS[unit]
    local canUseBlizzardProvider = unit == "player"
    -- Only Player has a choice of provider to restore after hiding.
    local providerMemoryKey = canUseBlizzardProvider and (fields.providerMemory or (fields.backend .. "BeforeHide"))
    local state = {}
    local fnNormalizeForUnit = MSUF.Require("MSUF_NormalizeCastbarBackendForUnit", FILE)
    local fnSetBackend = MSUF.Require("MSUF_SetCastbarBackend", FILE)
    local function NormalizeBackend(value)
        return fnNormalizeForUnit(unit, value) or "MSUF"
    end
    local function ReadCastbarBackend()
        return CastbarBackend.Resolve(unit, GetGeneral(), PlayerFrameDisabled(unit)) or "MSUF"
    end
    local function IsForceOff()
        return canUseBlizzardProvider and CastbarBackend.IsForceOff(unit, GetGeneral())
    end
    local function SetCastbarBackend(value)
        local backend = NormalizeBackend(value)
        local wasForceOff = IsForceOff()
        local forceOff = backend == "FORCE_OFF"
        if PlayerFrameDisabled(unit) and not forceOff and not (wasForceOff and backend == "BLIZZARD") then return false end
        if forceOff and wasForceOff then return false end
        local g = GetGeneral()
        if providerMemoryKey and backend ~= "HIDE" and not forceOff then g[providerMemoryKey] = backend end
        fnSetBackend(unit, backend, g)
        if forceOff or wasForceOff then
            M.ApplyService.RequestCastbarUnit(unit, "MSUF2_CASTBAR_BACKEND", "menu2_backend")
        else
            M.RequestUnitDomains(unit, "MSUF2_CASTBAR_BACKEND", { castbar = true, preview = true })
            CastbarsOnSettingsChanged("menu2_backend")
            if unit == "player" then SuppressBlizzardPlayerCastbars() end
        end
        if state.refreshHeader then state.refreshHeader() end
        if state.refresh then state.refresh() end
        return true
    end
    local function ReadCastbarProvider()
        if not canUseBlizzardProvider then return "MSUF" end
        if IsForceOff() then return "FORCE_OFF" end
        local backend = ReadCastbarBackend()
        if backend == "BLIZZARD" then return "BLIZZARD" end
        if backend == "MSUF" then return "MSUF" end
        local remembered = providerMemoryKey and NormalizeBackend(GetGeneral()[providerMemoryKey]) or nil
        if remembered == "BLIZZARD" then return "BLIZZARD" end
        return "MSUF"
    end
    local function SetCastbarProvider(value)
        if not canUseBlizzardProvider then return end
        local backend = NormalizeBackend(value)
        if backend == "HIDE" then backend = "MSUF" end
        local previousBackend = ReadCastbarBackend()
        local wasForceOff = IsForceOff()
        if previousBackend == "HIDE" and not wasForceOff and backend ~= "FORCE_OFF" then return end
        if not SetCastbarBackend(backend) then return end
        if backend == "BLIZZARD" and previousBackend ~= "BLIZZARD" and not wasForceOff then
            ShowReloadRecommendedPopup("Player Blizzard castbar")
        end
    end
    local function SetCastbarEnabled(enabled)
        if IsForceOff() then return end
        if enabled then
            SetCastbarBackend(canUseBlizzardProvider and ReadCastbarProvider() or "MSUF")
        else
            local backend = ReadCastbarBackend()
            if providerMemoryKey and backend ~= "HIDE" then GetGeneral()[providerMemoryKey] = backend end
            SetCastbarBackend("HIDE")
        end
    end
    state.read, state.set = ReadCastbarBackend, SetCastbarBackend
    state.readProvider, state.setProvider = ReadCastbarProvider, SetCastbarProvider
    state.setEnabled, state.isForceOff = SetCastbarEnabled, IsForceOff
    return state
end
-- The Enable Castbar switch's metadata. The generators need a setting key on a control a spec owns; the enable key
-- belongs to the Use MSUF button and the backend key to the provider row (two records on one key would make Search's
-- first-match lookup arbitrary), so the switch names the remembered-provider key, the one member of its setting family
-- no other control claims.
local function EnabledMeta(ctx, fields)
    local meta = ReviewedMeta(ctx, "castbar.enabled", "setting", "compound",
        "Castbar visibility coordinates backend, enable state, and remembered provider.")
    meta.settingKey = "general." .. (fields.providerMemory or (fields.backend .. "BeforeHide"))
    return meta
end
-- What the editor rows reuse: the same value lists and defaults the page offers, and its backend state.
M.UnitPage.CastbarSpecKit = {
    NewBackendState = NewBackendState, EnabledMeta = EnabledMeta, prefix = CASTBAR_PREFIX, defaultSize = CASTBAR_DEFAULT_SIZE,
    matchWidthKey = CASTBAR_MATCH_WIDTH_KEY,
    values = { glowMode = VT("GLOBAL", "Global", "ON", "On", "OFF", "Off"),
        backend = CASTBAR_BACKEND_VALUES, iconPosition = CASTBAR_ICON_POSITIONS, textPosition = CASTBAR_TEXT_POSITIONS,
        timeFormat = CASTBAR_TIME_FORMATS, iconBorderStyle = CASTBAR_ICON_BORDER_STYLES, widthSource = CASTBAR_WIDTH_SOURCE_VALUES,
        textAlign = CASTBAR_TEXT_ALIGN, truncate = CASTBAR_TRUNCATE_VALUES },
}
