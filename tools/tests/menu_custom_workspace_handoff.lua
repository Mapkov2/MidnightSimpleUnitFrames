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
-- The aura list tool builds every container's list (Custom 1-3, Defensive Buffs, Dots on target).
for _, unit in ipairs({ "player", "target" }) do
    for index = 1, 4 do assert(M.AuraListTool.Show(unit, "custom" .. index, 900), unit .. " custom" .. index) end
end
-- The Defensive Buffs container's new-icon animation switch is a row of the editor's Custom container Style part.
local ui = assert(M.EditorPilot.Open("player"))
mw:RunTimers()
local motion
for _, part in ipairs(ui.parts) do
    for _, row in ipairs(part.settings) do
        if row.prepareValue == "custom4_style" and row.control:find("%.custom%-container%.appearance%.animate%-new%-icons$") then motion = row end
    end
end
if flavor == "Mainline" or flavor == "Forever" then
    local access = assert(M.EditorSpecs.RowAccess(assert(motion, "the player container is missing its new-icon animation switch"), ui.scope))
    local function enabled()
        return M.EnsureDB().auras3.customContainers.perUnit.player.items[4].placed.animateNewIcons
    end
    assert(enabled() ~= true)
    access.set(true)
    assert(enabled() == true and access.get() == true)
    access.set(false)
    assert(enabled() == false and access.get() == false)
else
    assert(not motion, "Native appearance animation switch leaked to a Classic client")
end
print("PASS Custom Aura handoff " .. flavor .. ": all containers and tools use lexical helpers")
