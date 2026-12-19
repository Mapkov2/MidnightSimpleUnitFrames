-- MSUF_HostAPI.GetFrameShapes().Open and SetFollowSource (Runtime/MSUF_FrameShapes.lua): Open shows All frames > Frame
-- shape; the host's line tops that part only while a source gives text, is read on the menu's refresh and never between,
-- and its click calls the source's Open. Without a source nothing is drawn.
--   lua frame_shapes_follow_line_smoke.lua <root> <client>
local root, client = ...
assert(root and client, "usage: frame_shapes_follow_line_smoke.lua <root> <client>")
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world) World.InstallNativeUnitInputs(world) end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M = mw.M
-- This world loaded the Options graph itself: tell the launcher the addon runs (menu_entry_view_world.lua does the same).
local addons, isLoaded = mw.env.C_AddOns, mw.env.C_AddOns.IsAddOnLoaded
addons.IsAddOnLoaded = function(name)
    if name == "MidnightSimpleUnitFrames_Options" then return true, true end
    return isLoaded(name)
end
local S = assert(mw.env.MSUF_HostAPI.GetFrameShapes(), "no frame shapes interface")
assert(M.Open("home"))
mw:RunTimers()

local function Editor() return M.cache.frame_defaults.editorUI end
local function Link()
    local ui = Editor()
    for _, entry in ipairs(ui.entries) do
        local custom = entry.custom
        if custom and custom.route and custom.key == "route:Frame shape" then return ui.currentRows.widgets[custom.key] end
    end
end
local function Refresh()
    M.Refresh()
    mw:RunTimers()
end

-- Open shows the Frame shape part.
assert(S.Open() == true, "Open did not open")
mw:RunTimers()
local ui = Editor()
assert(M.activeKey == "frame_defaults" and ui.inspectedKey == "Frame shape", "Open missed All frames > Frame shape")
ui.body:SetSize(1250, 2400)
ui.inspectorPanel:SetSize(380, 2300)
ui:Layout()
Refresh()
assert(Link() == nil, "a line without a source")

-- A source: its line tops the part, read on a refresh only.
local text, reads, opens = "Follows Shapes: Rounded", 0, 0
assert(S.SetFollowSource({ Line = function() return text end }) == false, "a source without Open was taken")
assert(S.SetFollowSource({ Line = text, Open = function() end }) == false, "a source whose Line is no function was taken")
assert(S.SetFollowSource({ Line = function() reads = reads + 1 return text end, Open = function() opens = opens + 1 end }))
Refresh()
local link = assert(Link(), "no line with a source")
assert(link:IsVisible() and link._msuf2Label:GetText() == "Follows Shapes: Rounded ›", "wrong line")
local seen = reads
mw:RunTimers()
assert(reads == seen and seen > 0, "the line was read without a refresh")
text = "Own: Square"
Refresh()
assert(Link()._msuf2Label:GetText() == "Own: Square ›", "the line was not read again on a refresh")
World.FireScript(Link(), "OnClick", "LeftButton")
assert(opens == 1, "the line's click did not open the source")

-- No text, or no source: no line.
text = nil
Refresh()
assert(Link() == nil, "a line without text")
text = "Follows Shapes: Slanted"
assert(S.SetFollowSource(nil))
Refresh()
assert(Link() == nil, "a line after the source left")

-- Open("auras") lands on All frames > Aura icons > Icon shape; unknown part fails.
assert(S.Open("nope") == false, "Open accepted unknown part")
assert(S.Open("auras") == true, "Open(auras) did not open")
mw:RunTimers()
local auraUI = Editor()
assert(M.activeKey == "frame_defaults" and auraUI.inspectedKey and auraUI.inspectedKey:find("Aura"),
    "Open(auras) missed All frames > Aura icons: " .. tostring(M.activeKey) .. " / " .. tostring(auraUI.inspectedKey))

-- Combat: nothing opens.
mw.world:EnterCombat()
assert(S.Open() == false and S.Open("auras") == false, "Open in combat")
mw.world:LeaveCombat()
print("PASS frame_shapes_follow_line_smoke " .. client)
