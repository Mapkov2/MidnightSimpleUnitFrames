local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2])
local MW = dofile(root .. "/tools/tests/menu_core_world.lua")
local mw = MW.Open(root, flavor, { page = "opt_fonts", clientScriptBindings = true, nativeButtonLifecycle = true,
    beforeCore = function(world) MW.InstallNativeUnitInputs(world) end })
local M, link = mw.M, mw.core.SuiteLink

local function ReadTooltipControls()
    assert(mw:Select("opt_fonts"), "could not leave Misc")
    M.InvalidatePage("opt_misc")
    assert(mw:Select("opt_misc"), "could not open Misc")
    local entry = assert(M.cache.opt_misc, "Misc did not build")
    assert(not entry._msuf2BuildIncomplete, "Misc stopped building in the tooltip section")
    local section = assert(entry.sections.misc_tooltips, "missing unit frame tooltip section")
    M.Widgets.EnsureSectionContent(section)
    local controls = {}
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame:GetParent() == section and frame._msuf2SearchText then
            controls[frame._msuf2SearchText] = frame
        end
    end
    return controls
end

local function CheckCoreControls(reason)
    local controls = ReadTooltipControls()
    assert(not controls.Skinning, reason .. ": Suite link should be hidden")
    for _, label in ipairs({ "Tooltip source", "Tooltip anchor", "Show unit frame tooltips", "Modifier key" }) do
        assert(controls[label], reason .. ": missing " .. label)
    end
end

CheckCoreControls("Suite absent")

-- The MSUF panel has no addon/Blizzard placement: that anchor choice is greyed with its reason, not picked and thrown back.
local function ExternalAnchorRow(provider)
    mw.env.MSUF_DB.general.unitTooltipProvider = provider
    local anchor = assert(ReadTooltipControls()["Tooltip anchor"], "missing Tooltip anchor")
    anchor:Click()
    for _, row in ipairs(mw.world.widgets.frames) do
        if row:IsShown() and row._msuf2Owner == anchor and row._msuf2Value == "EXTERNAL" then
            local disabled, item = row._msuf2DropdownDisabled, row._msuf2Item
            M.Widgets.CloseDropdown({ immediate = true })
            return disabled, item
        end
    end
    error("Tooltip anchor lists no Addon / Blizzard controlled choice")
end
local disabled, item = ExternalAnchorRow("MSUF")
assert(disabled, "Addon / Blizzard controlled can still be picked with the MSUF custom panel")
local why = type(item.tooltip) == "function" and item.tooltip(item)
assert(why == M.Format("Needs %s: %s", M.Tr("Tooltip source"), M.Tr("GameTooltip (addon-compatible)")),
    "the greyed anchor choice does not say what it needs: " .. tostring(why))
disabled = ExternalAnchorRow("GAME")
assert(not disabled, "Addon / Blizzard controlled is greyed with GameTooltip")
mw.env.MSUF_DB.general.unitTooltipProvider = nil

-- When the tooltips show: five choices, the key row only for the two that need a key, one Undo step per choice and the
-- page reset back to the default. Core repairs an unknown choice, so the new one has to survive the defaults pass.
do
    mw.world.widgets.Methods.IsForbidden = function() return false end
    local factory = assert(mw.core.ProfileFields.CopySnapshot(M.EnsureDB()))
    mw.core.MSUF_CreateFactoryDefaultProfile = function() return assert(mw.core.ProfileFields.CopySnapshot(factory)) end
    local general = mw.env.MSUF_DB.general
    local controls = ReadTooltipControls()
    local shown, key = controls["Show unit frame tooltips"], controls["Modifier key"]
    local function Pick(value)
        shown:Click()
        for _, row in ipairs(mw.world.widgets.frames) do
            if row:IsShown() and row._msuf2Owner == shown and row._msuf2Value == value then
                row:Click("LeftButton")
                mw:RunTimers()
                return
            end
        end
        error("Show unit frame tooltips does not offer " .. value)
    end
    for _, choice in ipairs({ { "OOC", "Only out of combat" }, { "COMBAT_MODIFIER", "In combat only while holding a key", true },
        { "NEVER", "Never" }, { "MODIFIER", "Only while holding a key", true }, { "ALWAYS", "Always, also in combat" } }) do
        local before = general.unitTooltipMode
        Pick(choice[1])
        assert(general.unitTooltipMode == choice[1], "the menu did not save " .. choice[1])
        assert(key:IsEnabled() == (choice[3] == true), "the key row does not follow " .. choice[1])
        assert((M.Widgets.DisabledReasonText(key) == nil) == (choice[3] == true), "the greyed key row has no reason for " .. choice[1])
        assert(M.Undo(), "Undo refused " .. choice[1])
        mw:RunTimers()
        assert(general.unitTooltipMode == before, "Undo did not bring " .. before .. " back")
        Pick(choice[1])
        mw.core.PublicGlobals.MSUF_EnsureDB(true)
        general = mw.env.MSUF_DB.general
        assert(general.unitTooltipMode == choice[1], "the defaults pass replaced " .. choice[1])
    end
    Pick("COMBAT_MODIFIER")
    general.unitTooltipModifier = "CTRL"
    assert(M.ResetPageToDefaults("opt_misc"), "the page reset was refused")
    mw:RunTimers()
    general = mw.env.MSUF_DB.general
    assert(general.unitTooltipMode == "ALWAYS" and general.unitTooltipModifier == "ALT", "the page reset kept the choice or its key")
end

-- A switch the client can never run is not shown there (UX12 C8-12), instead of sitting greyed without a word.
local function BlizzardSwitch(world)
    local external = assert(world.M.cache.opt_misc.sections.misc_external_edit_mode, "missing External Edit Mode section")
    world.M.Widgets.EnsureSectionContent(external)
    for _, frame in ipairs(world.world.widgets.frames) do
        if frame:GetParent() == external and frame._msuf2SearchText == "Show Blizzard frames in MSUF Edit Mode" then return frame end
    end
end
local shown = BlizzardSwitch(mw)
assert(mw.core.Client.SupportsBlizzardEditMode == true and shown and shown:IsEnabled() and M.Widgets.DisabledReasonText(shown) == nil,
    "Blizzard frames switch is missing or greyed on a client with Edit Mode")
local bare = MW.Open(root, flavor, { page = "opt_misc", beforeCore = function(world)
    world.env.Enum = setmetatable({ EditModeSystem = false }, { __index = world.env.Enum })
end })
assert(bare.core.Client.SupportsBlizzardEditMode == false and BlizzardSwitch(bare) == nil,
    "the Blizzard frames switch is shown on a client without Edit Mode, where it can never work")
local opened = 0
local api = { version = 1, HasUnitFrameTooltipSettings = function() return true end }
mw.env.MSUFSuite = { API = api }
api.OpenUnitFrameTooltipSettings = function(...)
    assert(select("#", ...) == 0, "the Suite's opener received button script arguments")
    opened = opened + 1
    return true
end
local controls = ReadTooltipControls()
assert(not controls["Tooltip source"], "Core controls should be delegated to the Suite")
local button = assert(controls.Skinning, "missing Suite Skinning link")
assert(opened == 0, "building Misc opened Suite settings")
button:Click("LeftButton", false)
assert(opened == 1, "click did not open Suite tooltip settings exactly once")

api.HasUnitFrameTooltipSettings = function() return false end
button:Click("LeftButton", false)
assert(opened == 1, "a cached link opened Suite tooltip settings after they became unavailable")
CheckCoreControls("Suite tooltip options unavailable")
api.HasUnitFrameTooltipSettings = function() return true end
api.OpenUnitFrameTooltipSettings = nil
assert(link.OpenUnitFrameTooltipSettings() == false, "a missing Suite opener was called")
CheckCoreControls("Suite opener absent")
api.HasUnitFrameTooltipSettings = nil
CheckCoreControls("older Suite API")

print("menu_unit_tooltip_suite_link_smoke " .. flavor .. ": Suite Skinning link and Core fallback passed")
