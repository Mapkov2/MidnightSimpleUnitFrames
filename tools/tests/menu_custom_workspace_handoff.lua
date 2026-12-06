-- A moved helper must remain lexical; unknown-global stubs must not mask it.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MW.Open(root, flavor, { page = "home", beforeOptions = function(world)
    local meta = getmetatable(world.env)
    local lookup = meta.__index
    meta.__index = function(env, key)
        assert(key ~= "ResetButton" and key ~= "HideInlineSwatch", "moved helper escaped its lexical handoff: " .. key)
        return lookup(env, key)
    end
end })
local M = mw.M
local motionControl, motionWidget, probingDefensives
local bind = M.ControlSchema.Bind
M.ControlSchema.Bind = function(ctx, widget, spec)
    if probingDefensives and spec.id:find("animate-new-icons", 1, true) then
        motionControl, motionWidget = spec, widget
    end
    return bind(ctx, widget, spec)
end
-- The workspace builder no longer belongs to a page: the editor's aura lists hand it a context of their own. This is the same
-- page entry a build creates, held by the test.
local function Context(key)
    local wrapper = mw.env.CreateFrame("Frame", nil, mw.env.UIParent)
    wrapper:SetSize(900, 600)
    local entry = { key = key, wrapper = wrapper, refreshers = {}, fontStrings = {}, searchWidgets = {}, height = 600, editorSource = true }
    return M.CreateContext(key, wrapper, entry)
end
for _, unit in ipairs({ "player", "target" }) do
    local ctx = Context("uf_" .. unit)
    for index = 1, 4 do
        probingDefensives = unit == "player" and index == 4
        for _, tool in ipairs({ "filters", "layout", "appearance", "effect", "behavior", "setup", "whitelist" }) do
            M.BuildAuras3CompactCustomWorkspace(ctx, M.Widgets.PageBuilder(ctx), unit, index, tool)
        end
    end
end
if flavor == "Mainline" or flavor == "Forever" then
    local spec = assert(motionControl, "the player container is missing its new-icon animation switch")
    assert(M.ControlSchema.ResolvePath(spec) == "auras3.customContainers.perUnit.player.items.4.placed.animateNewIcons")
    local click = assert(motionWidget:GetScript("OnClick"))
    local function enabled()
        return M.EnsureDB().auras3.customContainers.perUnit.player.items[4].placed.animateNewIcons
    end
    assert(enabled() ~= true)
    click(motionWidget, "LeftButton")
    assert(enabled() == true)
    click(motionWidget, "LeftButton")
    assert(enabled() == false)
else
    assert(not motionControl, "Native appearance animation switch leaked to a Classic client")
end
print("PASS Custom Aura handoff " .. flavor .. ": all containers and tools use lexical helpers")
