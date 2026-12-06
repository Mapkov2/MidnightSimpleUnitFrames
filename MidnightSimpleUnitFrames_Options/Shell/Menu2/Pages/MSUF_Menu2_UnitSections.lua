local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local FILE = "Shell/Menu2/Pages/MSUF_Menu2_UnitSections.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
-- Core functions this page calls by their global names: required here at load.
M.RequireGlobals(FILE, {
    "MSUF_ShowReloadRecommendedPopup",
    "MSUF_ApplyRoundedUnitframes",
})
-- Resolved once at load, so the value and refresh paths that call them (setters, the apply
-- request, the anchor refresh) never resolve a name.
local Core = {
    ShowReloadPopup = MSUF.Require("MSUF_ShowReloadRecommendedPopup", FILE),
    ApplyRounded = MSUF.Require("MSUF_ApplyRoundedUnitframes", FILE),
    ApplyService = MSUF.Require("MSUF_Menu2_ApplyService", FILE),
    AutomaticProvider = MSUF.Require("MSUF_GetAutomaticCooldownAnchorProvider", FILE),
    CooldownEnabled = MSUF.Require("MSUF_IsCooldownAnchorEnabled", FILE),
    SetCooldownEnabled = MSUF.Require("MSUF_SetCooldownAnchorEnabled", FILE),
}
local EnsureDB = M.EnsureDB

-- Shared Unit page sections.
-- Builds reusable controls for per-unit basics, load rules, target-of-target text behavior,
-- and copy/edit-mode actions. Runtime ownership stays in UnitFrames and EditMode modules.
local W = M.Widgets
local T = M.Theme
local UP = M.UnitPage or {}
local UNIT_PAGES, LOAD_CONDITIONS, BOSS_LAYOUT_OPTIONS = UP.UNIT_PAGES or {}, UP.LOAD_CONDITIONS or {}, UP.BOSS_LAYOUT_OPTIONS or {}
local SEPARATORS, UF_COPY_CATEGORIES = UP.SEPARATORS or {}, UP.UF_COPY_CATEGORIES or {}
local GetConf, GetGeneral, DefaultCopyTarget, UnitTopLabel = UP.GetConf, UP.GetGeneral, UP.DefaultCopyTarget, UP.UnitTopLabel
local UnitTopLabelKey = UP.UnitTopLabelKey
local UnitTopPillWidth, NewCopyScopeDefaults, ConfirmCopyToAll = UP.UnitTopPillWidth, UP.NewCopyScopeDefaults, UP.ConfirmCopyToAll
local CopyUnitSettings, ReadBool = UP.CopyUnitSettings, UP.ReadBool
local SetBool, ReadNumber = UP.SetBool, UP.ReadNumber
local SetControlEnabled, NormalizeBossLayoutMode, UpdateLoadActive = UP.SetControlEnabled, UP.NormalizeBossLayoutMode, UP.UpdateLoadActive
local SettingMeta, RegisterControl = UP.SettingMeta, UP.RegisterControl
local Schema = M.ControlSchema
local ROW_OPTIONS = Schema.UnitOptions()
-- Hover options the Basics and Visibility tips share (AddTooltip only reads them).
local TIP_OPTS = { hook = true, owner = "ANCHOR_RIGHT" }
local UNIT_ANCHOR_SECTION_HEIGHT = 306
local UNIT_AURAS_MENU_UNITS = M.KeySetFromWords "player pet target focus boss arena"
local HEALTH_COLOR_GLOBAL = "GLOBAL"
local HEALTH_COLOR_LABELS = {
    class = "Class / Reaction",
    gradient = "Health Gradient",
    unified = "Unified Color",
    dark = "Dark Mode",
}
local HEALTH_COLOR_ALIASES = {}
local HEALTH_COLOR_OPTIONS = { { value = HEALTH_COLOR_GLOBAL, text = "Use Global" } }
for _, mode in ipairs({ "class", "gradient", "unified", "dark" }) do
    HEALTH_COLOR_ALIASES[mode], HEALTH_COLOR_ALIASES[mode:upper()] = mode, mode
    HEALTH_COLOR_OPTIONS[#HEALTH_COLOR_OPTIONS + 1] = { value = mode, text = HEALTH_COLOR_LABELS[mode] }
end
-- Fill Direction merges the fill axis (verticalFillBars) with the in-axis
-- direction (reverseFillBars) into one control. Compiled by CompileUnitHealth/
-- CompileUnitPower (MSUF_UF_Config.lua) and applied via the SetOrientation +
-- SetReverseFill blocks in the Health/Power elements.
local FILL_DIRECTION_OPTIONS = {
    { value = "lr", text = "Left to Right" },
    { value = "rl", text = "Right to Left" },
    { value = "bt", text = "Bottom to Top" },
    { value = "tb", text = "Top to Bottom" },
}
local FILL_DIRECTION_STATE = {
    lr = { reverse = false, vertical = false },
    rl = { reverse = true,  vertical = false },
    bt = { reverse = false, vertical = true  },
    tb = { reverse = true,  vertical = true  },
}
local function FillDirectionValue(reverse, vertical)
    if vertical then return reverse and "tb" or "bt" end
    return reverse and "rl" or "lr"
end

local function RequestUnitRuntimeApply(unit, reason, opts, flushNow)
    opts = opts or {}
    opts.history = false
    if M and type(M.RequestUnitDomains) == "function" then
        local ok = M.RequestUnitDomains(unit, reason or "MSUF2_UNIT_SECTION", opts) ~= false
        if ok and flushNow then Core.ApplyService.Flush() end
        return ok
    end
    Core.ApplyService.RequestUnitDomains(unit, reason or "MSUF2_UNIT_SECTION", opts)
    if flushNow then Core.ApplyService.Flush() end
    return true
end
local UnitSectionShared = M.UnitSectionsShared or {}

local SectionNumber = M.UnitSectionFactories.Page(
    M, W, UP, UF_COPY_CATEGORIES, DefaultCopyTarget, UnitTopLabel, UnitTopLabelKey, NewCopyScopeDefaults,
    ConfirmCopyToAll, CopyUnitSettings, ReadBool, Schema, UnitSectionShared
)
local NormalizeHealthColorMode, GlobalHealthColorMode, HealthColorModeOptions = M.UnitSectionFactories.Layout(
    { EnsureDB = EnsureDB, GetConf = GetConf, GetGeneral = GetGeneral, ReadBool = ReadBool, ReadNumber = ReadNumber,
        NormalizeBossLayoutMode = NormalizeBossLayoutMode, UpdateLoadActive = UpdateLoadActive },
    { Widgets = W, Theme = T, Schema = Schema, SetControlEnabled = SetControlEnabled, SettingMeta = SettingMeta,
        RegisterControl = RegisterControl, UnitOptions = ROW_OPTIONS, TooltipOptions = TIP_OPTS, Shared = UnitSectionShared },
    { PixelLayoutRegion = PixelLayoutRegion, LoadConditions = LOAD_CONDITIONS, BossLayouts = BOSS_LAYOUT_OPTIONS,
        Separators = SEPARATORS, AnchorSectionHeight = UNIT_ANCHOR_SECTION_HEIGHT },
    { Global = HEALTH_COLOR_GLOBAL, Labels = HEALTH_COLOR_LABELS, Aliases = HEALTH_COLOR_ALIASES, Options = HEALTH_COLOR_OPTIONS },
    { Core = Core, RequestUnitApply = RequestUnitRuntimeApply }
)

function UP.FrameSizeSummary(c)
    return SectionNumber(c.width, 220) .. " x " .. SectionNumber(c.height, 40) .. " px"
end

-- Health Color Scheme and Fill Direction: the two dropdowns of the Basics card, also listed by the editor
-- (Specs/MSUF_Menu2_Specs_Health.lua), which places them itself.
local function BasicsColorRows(ctx, unit, colorW, fillDirW)
    return {
        { "dropdown", "healthColorMode", HEALTH_COLOR_GLOBAL, { "Health Color Scheme", HealthColorModeOptions, colorW },
            get = function()
                return NormalizeHealthColorMode(GetConf(unit).healthColorMode) or HEALTH_COLOR_GLOBAL
            end,
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.", write = {
                source = function() return GetConf(unit) end, convert = NormalizeHealthColorMode,
                after = function()
                    M.RequestUnitDomains(unit, "MSUF2_HEALTH_COLOR_MODE", { preview = true, colors = true })
                    if M.Refresh then M.Refresh(ctx) end
                end
            } --[[schema setter: H4.UnitSections.1]],
            tip = { "Health Color Scheme",
                "Choose All frames to follow the shared health color scheme, or pick a scheme for this frame.",
                TIP_OPTS },
            meta = SettingMeta(ctx, "basics.health_color_mode", unit, "healthColorMode"), scope = unit,
        },
        { "dropdown", "verticalFillBars", "lr", { "Fill Direction", FILL_DIRECTION_OPTIONS, fillDirW },
            get = function()
                return FillDirectionValue(ReadBool(unit, "reverseFillBars", false), ReadBool(unit, "verticalFillBars", false))
            end,
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            companionWrites = { unit .. ".reverseFillBars" },
            set = function(v)
                local state = FILL_DIRECTION_STATE[v] or FILL_DIRECTION_STATE.lr
                -- Write both booleans, then a single apply/preview (mirrors the
                -- Health Color Scheme setter) so a 4-way change never double-applies.
                local conf = GetConf(unit)
                conf.reverseFillBars = state.reverse
                conf.verticalFillBars = state.vertical
                M.RequestUnitDomains(unit, "MSUF2_FILL_DIRECTION", { preview = true })
                if M.Refresh then M.Refresh(ctx) end
            end,
            tip = { "Fill Direction",
                "Axis and direction the Health and Power bars fill. Vertical options fill bottom-to-top or top-to-bottom; combines with Smooth fill.",
                TIP_OPTS },
            meta = SettingMeta(ctx, "basics.fill_direction", unit, "verticalFillBars"), scope = unit,
        },
    }
end

-- Basics row 1: how health shows damage, healing and any change. Writes stay
-- schema-derived; an unset style reads through the legacy fill switches.
local HEALTH_CHANGE_ROWS = {
    { "loss", "Health loss", "basics.health_loss_style", "instant",
        "How health shows damage. Open the list to watch each style. The ::: button on this card sets the colors the styles use." },
    { "gain", "Heal", "basics.health_gain_style", "none", "How health shows healing. Works with every loss style." },
    { "edge", "Fill edge", "basics.health_edge_style", "none",
        "A short accent on the fill edge whenever health changes, for damage and heals alike." },
}

-- The Force Blizzard frame switch and its hover text. The editor's row spec (Specs/MSUF_Menu2_Specs_Health.lua) builds
-- the same row; only the page gives it a card position (x, width).
local function BlizzardFrameRow(ctx, unit, label, x, width)
    local args = { "Force Blizzard frame on" }
    if x then args[2], args[3], args[4] = x, -100, width end
    return { "switch", "useBlizzardFrame", false, args,
        get = function() return ReadBool(unit, "useBlizzardFrame", false) end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.", write = { call = SetBool,
            accept = function(v)
                return unit ~= "pettarget" and ReadBool(unit, "useBlizzardFrame", false) ~= (v == true)
            end,
            args = { "MSUF2_BLIZZARD_FRAME_OWNERSHIP", { preview = false } },
            after = function()
                Core.ShowReloadPopup(M.Format("%s Blizzard frame ownership", label or UnitTopLabel(unit)))
            end
        } --[[schema setter: H4.UnitSections.5]],
        meta = SettingMeta(ctx, "basics.force_blizzard_frame", unit, "useBlizzardFrame"), scope = unit,
    }
end
local function BlizzardFrameTip(unit)
    if unit == "pettarget" then return M.Format("Blizzard has no native Pet Target frame.") end
    local tooltip = M.Format("Keeps Blizzard's native frame active independently of the MSUF frame. Leave MSUF Enable on to show both, or turn " ..
        "MSUF Enable off to use only Blizzard. A UI reload is required.")
    if unit == "targettarget" then
        tooltip = tooltip .. " " .. M.Format("Blizzard Target of Target is a child of Blizzard Target, so both native frames must remain active.")
    elseif unit == "focustarget" then
        tooltip = tooltip .. " " .. M.Format("Blizzard Focus Target is a child of Blizzard Focus, so both native frames must remain active.")
    end
    return tooltip
end

-- The editor owns every unit row, so a unit page's hidden build is empty. It stays a build so PageLifecycle registers the page's
-- copy link (EditorPilot.RegisterCopyLink) after it.
local function BuildUnitPage(ctx) ctx:SetContentHeight(42) end
-- The aura workspace's container tab and tool are the unit page's declared
-- views: a selector click shows that view's cached entry or builds it once.
local UNIT_AURA_VIEW_STATE = { unitAuraTabSelection = true, unitAuraToolSelection = true }
local function UnitAuraViewKey(unit)
    if not UNIT_AURAS_MENU_UNITS[unit] then return nil end
    return function()
        local view = M.UnitAuraWorkspaceView
        return view and view(unit) or nil
    end
end
-- The Basics rows the editor specs rebuild without this page (Specs/MSUF_Menu2_Specs_Health.lua): the health color and
-- fill direction rows, the three health change rows and the hover options of their tips.
UP.BasicsParts = { ColorRows = BasicsColorRows, HealthChangeRows = HEALTH_CHANGE_ROWS,
    BlizzardFrameRow = BlizzardFrameRow, BlizzardFrameTip = BlizzardFrameTip }
for key, info in pairs(UNIT_PAGES) do
    local variantKey = UnitAuraViewKey(info.unit)
    M.RegisterEditorSource(key, {
        title = info.title,
        build = BuildUnitPage,
        version = 29,
        variantKey = variantKey,
        viewStateKeys = variantKey and UNIT_AURA_VIEW_STATE or nil,
    })
end
