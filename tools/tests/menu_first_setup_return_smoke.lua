-- First setup: Import a profile > Back to setup keeps the recommended layout and its two steps, the menu fits the screen again
-- in the profile the setup made, and a refused profile copy keeps the undo steps.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local function Open(saved)
    return MenuWorld.Open(root, flavor, { page = "home", clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
        beforeCore = function(world)
            MenuWorld.InstallNativeUnitInputs(world)
            local env = world.env
            env.C_EncodingUtil = codec.New()
            env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel },
                { __index = env.Enum })
            env.UIParent.GetHeight = function() return 768 end
            env.UIParent.GetWidth = function() return 1365 end
            for key, value in pairs(saved or {}) do env[key] = value end
        end })
end
local function Find(parent, match)
    for _, widget in ipairs({ parent:GetChildren() }) do
        local found = match(widget) and widget or Find(widget, match)
        if found then return found end
    end
end
local function Button(mw, page, text)
    return Find(mw.M.cache[page].wrapper, function(widget)
        if widget:GetObjectType() ~= "Button" or not widget:IsShown() then return false end
        if widget.GetText and widget:GetText() == text then return true end
        for _, region in ipairs({ widget:GetRegions() }) do
            if region:GetObjectType() == "FontString" and region:GetText() == text then return true end
        end
    end)
end
local function Preset(mw)
    return assert(Find(mw.M.cache.home.wrapper, function(widget)
        return widget._msuf2OnValueChanged and widget._msuf2Title and widget._msuf2Title:GetText() == "Preset"
    end), "no preset choice"):GetValue()
end

local mw = Open()
local M, env, first = mw.M, mw.env, mw.core.FirstLoad6
env.ReloadUI = function() end
local seeded = env.MSUF_DB.general.slashMenuScale
assert(seeded < 0.8, "the first menu does not fit itself to a 768 unit screen")
M.InvalidatePage("home")
M.SelectPage("home")
mw:RunTimers()
local suggested, steps = Preset(mw), Button(mw, "home", "Skip") ~= nil
assert(suggested ~= "current", "no recommended layout")
assert(Button(mw, "home", "Import a profile")):Click()
mw:RunTimers()
assert(M.activeKey == "profiles" and first:GetState().status == "active")
M.Widgets.EnsureSectionContent(M.cache.profiles.sections.profiles_io)
mw:RunTimers()
assert(Button(mw, "profiles", "Back to setup")):Click()
mw:RunTimers()
assert(M.activeKey == "home" and Preset(mw) == suggested and (Button(mw, "home", "Skip") ~= nil) == steps,
    "Back to setup dropped the recommended layout: " .. tostring(Preset(mw)))

assert(Button(mw, "home", "Apply and reload")):Click()
mw:RunTimers()
assert(first:GetState().status == "completed" and env.MSUF_ActiveProfile ~= "Default")
local after = Open({ MSUF_GlobalDB = env.MSUF_GlobalDB, MSUF_DB = env.MSUF_DB, MSUF_ActiveProfile = env.MSUF_ActiveProfile })
assert(after.env.MSUF_ActiveProfile == env.MSUF_ActiveProfile, "the reload changed the profile")
assert(after.env.MSUF_DB.general.slashMenuScale == seeded,
    "the menu fills the screen after the setup: " .. tostring(after.env.MSUF_DB.general.slashMenuScale))
assert(after.env.MSUF_DB.general._fontScopeKey == nil, "Global Font opens on the preset author's last frame, not on All frames")
-- One fit only: a later choice of 100% stays.
after.env.MSUF_DB.general.slashMenuScale = 0.8
local again = Open({ MSUF_GlobalDB = after.env.MSUF_GlobalDB, MSUF_DB = after.env.MSUF_DB, MSUF_ActiveProfile = after.env.MSUF_ActiveProfile })
assert(again.env.MSUF_DB.general.slashMenuScale == 0.8, "a later choice of 100% was fitted again")

M = again.M
M.SelectPage("profiles")
again:RunTimers()
M.RunWithHistory("Test width", "test:width", function() M.SetUnitValue("player", "width", 301, "MSUF2_FRAME_SIZE") end)
local undo = #M.historyUndo
assert(undo > 0)
local input = assert(Find(M.cache.profiles.wrapper, function(widget)
    return widget:GetObjectType() == "EditBox" and widget._msuf2Title and widget._msuf2Title:GetText() == "New profile name"
end), "no profile name field")
input:SetText("Default")
assert(Button(again, "profiles", "Copy current profile")):Click()
again:RunTimers()
assert(#M.historyUndo == undo, "a refused profile copy dropped the undo steps")
print("menu_first_setup_return_smoke " .. flavor .. ": ok")
