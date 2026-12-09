-- The checkbox still belongs to the original Bars or Fonts page and uses its native binding.
local _, MSUF = ...
local M = MSUF.MSUF2
local Overrides = {}
M.UnitEditorOverrides = Overrides
-- The player's words for the two override flags live here: the switch, its help, the line under it (off and on) and the hover
-- of a row it greys.
local TIP = { hook = true, labelHit = true }
local families = {
    { control = "menu2.opt.fonts.global.scope.override.enabled", flag = "fontOverride", label = "Custom text style",
        own = "This frame keeps its own text style", ownMany = "These frames keep their own text style",
        tip = { "Custom text style", "On: these texts keep their own style, and changes in All frames no longer reach them.\n"
            .. "Off: they follow All frames, and the settings that come from there are greyed.\n"
            .. "One switch for all text parts. The font itself always comes from All frames.", TIP } },
    { control = "menu2.opt.bars.global.scope.override.enabled", flag = "hlOverride", label = "Custom bar style",
        own = "This frame keeps its own bar style", ownMany = "These frames keep their own bar style",
        tip = { "Custom bar style", "On: these bars keep their own style, and changes in All frames no longer reach them.\n"
            .. "Off: they follow All frames, and the settings that come from there are greyed.\nOne switch for all bar parts.", TIP } },
}
local byFlag = { fontOverride = families[1], hlOverride = families[2] }
-- The rows of the two switches: the unit editor places them before Decorate names them (Switch overwrites Sections' place).
Overrides.MASTER_CONTROLS = { [families[1].control] = true, [families[2].control] = true }
Overrides.SOURCE = "Greyed settings are set in All frames ›"
-- The line under a switch: off, where the greyed settings are set (a link); on, that the scope keeps its own style. Boss, arena
-- and the group scopes are several frames.
function Overrides.Line(flag, scope, own)
    if not own then return Overrides.SOURCE end
    local family = byFlag[flag]
    return (scope == "boss" or scope == "arena" or scope:sub(1, 3) == "gf_") and family.ownMany or family.own
end

-- A flag's switch as a part lists it: named for what it frees from All frames, with its help, first in Basics.
function Overrides.Switch(setting, flag)
    local family = byFlag[flag]
    setting.overrideSwitch, setting.label, setting.tip = flag, family.label, family.tip
    setting.basics, setting.basicRank, setting.detailGroup = true, 0, nil
    return setting
end
-- The same switch at the head of another part its flag governs.
function Overrides.Copy(master, part)
    local clone = {}
    for k, v in pairs(master) do clone[k] = v end
    clone.key, clone.ownLookCopy = master.key .. "/" .. part.key, true
    table.insert(part.settings, 1, clone)
end
-- The hover of a row such a switch greys: where its value is set, and the switch that frees it. A row without an owner flag
-- (a group row, a stray row of the other family) belongs to the family of its page.
function Overrides.Locked(setting)
    local family = byFlag[setting.ownerFlag or setting.page == "opt_fonts" and "fontOverride" or "hlOverride"]
    return M.Format("Set in All frames. Turn on \"%s\" to change it here.", M.Tr(family.label))
end

-- One switch leads every part a flag governs; its writes stay the original page's native binding.
function Overrides.Decorate(parts, scope)
    if scope == "all frames" then return end
    local masters = {}
    for _, part in ipairs(parts) do
        for index, setting in ipairs(part.settings) do
            if setting.ownerFlag then
                local root, flag = setting.ownerFlag:match("^([^.]+)%.([^.]+)$")
                if root then setting.ownerFlag = root == scope and flag or nil end
            end
            for _, family in ipairs(families) do
                if setting.control == family.control then
                    setting.ownerFlag = nil
                    masters[family.flag] = Overrides.Switch(setting, family.flag)
                    -- The master precedes the fields it enables, including in Basics.
                    table.remove(part.settings, index)
                    table.insert(part.settings, 1, setting)
                    break
                end
            end
        end
    end
    for _, part in ipairs(parts) do
        for _, family in ipairs(families) do
            local master, governed, own = masters[family.flag], false, false
            for _, setting in ipairs(part.settings) do
                governed = governed or setting.ownerFlag == family.flag
                own = own or setting.overrideSwitch == family.flag
            end
            if master and governed and not own then Overrides.Copy(master, part) end
        end
    end
end

function Overrides.CanEdit(scope, setting)
    return not setting.ownerFlag or M.GlobalPage.ScopeHasOverride(scope, setting.ownerFlag)
end

local function SharedIndex(ui)
    local mod = ui.mod
    if mod.sharedSettingLinks then return mod.sharedSettingLinks end
    local links = {}
    for _, part in ipairs(mod.adapter.Parts("all frames")) do
        for _, setting in ipairs(part.settings) do
            local dest = { part = part.key, setting = setting }
            links[setting.control] = dest
            for _, alias in ipairs(setting.aliases or {}) do links[alias] = dest end
        end
    end
    mod.sharedSettingLinks = links
    return links
end
function Overrides.SharedTarget(ui, control)
    return SharedIndex(ui)[control]
end
function Overrides.RevealShared(ui, control)
    local dest = Overrides.SharedTarget(ui, control)
    if dest then return ui:Reveal("all frames", dest.part, dest.setting) end
end
local function SharedAction(ui, part)
    return function()
        local index = SharedIndex(ui)
        local selected = ui.inspectedSetting
        local dest = selected and selected.ownerFlag and index[selected.control]
        if not dest then
            for _, setting in ipairs(part.settings) do
                if setting.ownerFlag and not M.GlobalPage.ScopeHasOverride(ui.scope, setting.ownerFlag) then
                    dest = index[setting.control]
                    if dest then break end
                end
            end
        end
        if dest then ui:Reveal("all frames", dest.part, dest.setting)
        else ui:Reveal("all frames", part.key) end
    end
end
-- While it is off the switch row's line (Overrides.Line) is a link to the shared row; no note or button.
function Overrides.OpenShared(ui)
    local part = ui.partByKey[ui.inspectedKey]
    if ui.mod.adapter.OpenShared then return ui.mod.adapter.OpenShared(ui, part) end
    SharedAction(ui, part)()
end
function Overrides.Actions(_, _, _, actions) return actions end
