local root, flavor = assert(arg[1]):gsub("\\", "/"), arg[2] or "Mainline"
local World = dofile(root .. "/tools/tests/client_world.lua")
local world = World.New(root, flavor):Boot()
assert(not world:FirstFailure(), "core failed to load")
local apply = assert(world.core.PublicGlobals.MSUF_ApplyResolvedFont)
local clear = assert(world.core.PublicGlobals.MSUF_ClearFontStringApplyCaches)
local path = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Fonts\\Expressway.ttf"
local fs = newproxy(true)
local state, modes, lookups, available = {}, {}, 0, true
function state:SetFont(asset, size, flags)
    self.asset, self.size, self.flags = asset, size, flags
    return true
end
function state:GetFont() return self.asset, self.size, self.flags end
local function SetMode(self, value)
    assert(self == fs)
    modes[#modes + 1] = value
end
local mt = getmetatable(fs)
mt.__newindex = state
mt.__index = function(_, key)
    if key == "SetScaleAnimationMode" then
        lookups = lookups + 1
        if available then return SetMode end
    end
    return state[key]
end

world.env.FontStringScaleAnimationMode = false
for i = 1, 16 do assert(apply(fs, path, 12 + i % 2, "OUTLINE")) end
assert(lookups == 0 and #modes == 0, "missing scale-mode enum still probed the FontString")
world.env.FontStringScaleAnimationMode = { Vertex = 9, FontSize = 4 }
assert(apply(fs, path, 13, "SLUG"))
assert(apply(fs, path, 14, "SLUG"))
assert(apply(fs, path, 14, "OUTLINE"))
available = false
assert(apply(fs, path, 13, "SLUG"))
available = true
assert(apply(fs, path, 14, "SLUG"))
clear(fs)
assert(apply(fs, path, 14, "SLUG"))
world.env.FontStringScaleAnimationMode = { Vertex = 11 }
assert(apply(fs, path, 15, "OUTLINE"))
assert(apply(fs, path, 15, "SLUG"))
assert(table.concat(modes, ",") == "9,4,9,9,11", "late availability or cached mode changed")
print("font scale at the resolved-font entry: ok (" .. flavor .. ")")
