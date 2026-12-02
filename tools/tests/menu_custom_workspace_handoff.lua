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
for _, unit in ipairs({ "player", "target" }) do
    local key = "uf_" .. unit
    assert(mw:Select(key))
    local entry = M.cache[key]
    local ctx = M.CreateContext(key, entry.wrapper, entry)
    for index = 1, 4 do
        probingDefensives = unit == "player" and index == 4
        for _, tool in ipairs({ "filters", "layout", "appearance", "effect", "behavior", "setup", "whitelist" }) do
            capturingMotion = unit == "player" and index == 4 and tool == "appearance"
            M.BuildAuras3CompactCustomWorkspace(ctx, M.Widgets.PageBuilder(ctx), unit, index, tool)
            capturingMotion = false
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
