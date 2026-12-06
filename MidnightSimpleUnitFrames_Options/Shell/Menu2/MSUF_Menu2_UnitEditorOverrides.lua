-- The checkbox still belongs to the original Bars or Fonts page and uses its native binding.
local _, MSUF = ...
local M = MSUF.MSUF2
local Overrides = {}
M.UnitEditorOverrides = Overrides
local families = {
    { control = "menu2.opt.fonts.global.scope.override.enabled", flag = "fontOverride" },
    { control = "menu2.opt.bars.global.scope.override.enabled", flag = "hlOverride" },
}

-- One "Own look" switch leads every part a flag governs; its writes stay the original page's native binding.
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
                    setting.overrideSwitch, setting.ownerFlag, setting.label = family.flag, nil, "Own look"
                    setting.basics, setting.basicRank, setting.detailGroup = true, 0, nil
                    masters[family.flag] = setting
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
            if master and governed and not own then
                local clone = {}
                for k, v in pairs(master) do clone[k] = v end
                clone.key, clone.ownLookCopy = master.key .. "/" .. part.key, true
                table.insert(part.settings, 1, clone)
            end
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
-- The switch row says "Uses All frames" while it is off and links to the shared row; no note or button.
function Overrides.OpenShared(ui)
    local part = ui.partByKey[ui.inspectedKey]
    if ui.mod.adapter.OpenShared then return ui.mod.adapter.OpenShared(ui, part) end
    SharedAction(ui, part)()
end
function Overrides.Actions(_, _, _, actions) return actions end
