-- The checkbox still belongs to the original Bars or Fonts page and uses its native binding.
local _, MSUF = ...
local M = MSUF.MSUF2
local Overrides = {}
M.UnitEditorOverrides = Overrides
local families = {
    { control = "menu2.opt.fonts.global.scope.override.enabled", flag = "fontOverride",
        title = "Own font settings", inherited = "Text style follows All frames." },
    { control = "menu2.opt.bars.global.scope.override.enabled", flag = "hlOverride",
        title = "Own bar settings", inherited = "Bar effects and borders follow All frames." },
}

function Overrides.Decorate(parts, scope)
    if scope == "all frames" then return end
    local switches = {}
    for _, part in ipairs(parts) do
        for index, setting in ipairs(part.settings) do
            if setting.ownerFlag then
                local root, flag = setting.ownerFlag:match("^([^.]+)%.([^.]+)$")
                if root then setting.ownerFlag = root == scope and flag or nil end
            end
            for _, family in ipairs(families) do
                if setting.control == family.control then
                    setting.overrideSwitch, setting.ownerFlag, setting.label = family.flag, nil, family.title
                    setting.basics = true
                    switches[family.flag] = { part = part, setting = setting }
                    -- The master precedes the fields it enables, including in Basics.
                    table.remove(part.settings, index)
                    table.insert(part.settings, 1, setting)
                    break
                end
            end
        end
    end
    for _, part in ipairs(parts) do part.overrideSwitches = switches end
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
function Overrides.RevealShared(ui, control)
    local dest = SharedIndex(ui)[control]
    if dest then return ui:Reveal("all frames", dest.part, dest.setting) end
end
local function LinkTo(ui, scope, part, setting)
    return function() ui:Reveal(scope, part, setting) end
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
function Overrides.Actions(part, scope, ui, actions)
    if not part.overrideSwitches then return actions end
    local inherited = false
    for _, family in ipairs(families) do
        local master = part.overrideSwitches[family.flag]
        if master and not M.GlobalPage.ScopeHasOverride(scope, family.flag) then
            local governed
            for _, setting in ipairs(part.settings) do
                if setting.ownerFlag == family.flag then
                    governed = true
                    break
                end
            end
            if governed then
                actions, inherited = actions or {}, family.inherited
                if master.part ~= part then
                    actions[#actions + 1] = { label = family.title, click = LinkTo(ui, scope, master.part.key, master.setting) }
                end
            end
        end
    end
    if inherited then
        actions.note = actions.note or inherited
        actions[#actions + 1] = { label = "Edit in All frames", click = SharedAction(ui, part) }
    end
    return actions
end
