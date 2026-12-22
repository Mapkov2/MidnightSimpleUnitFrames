-- Pad button hints (Game/Forever/PadPrompts.lua) show Blizzard's icon for every
-- key. Forever 1.60.2 renamed the icon keys that are no button, so both
-- spellings run through the real Prompts.Show.
-- Run: lua forever_pad_prompt_icons_smoke.lua <repository root>
local root = assert(arg[1], "repository root required")
local chunk = assert(loadfile(root .. "/MidnightSimpleUnitFrames/Game/Forever/PadPrompts.lua"))

local CONSTANTS = { "GAMEPAD_DPAD", "GAMEPAD_DPAD_HORIZONTAL", "GAMEPAD_STICK_RIGHT",
    "GAMEPAD_PROMPT_DIVIDER_PLUS", "GAMEPAD_PROMPT_DIVIDER_SLASH" }
local ATLASES = { "dpadall", "dpadleftright", "rstick", "plus", "slash" }
local OLD_KEYS = { "DIRPAD", "DIRPADHORIZONTAL", "PADRSTICKAXIS", "PLUS", "SLASH" }
local NEW_KEYS = { "<dir-pad>", "<dir-pad-horizontal>", "<pad-rstick-axis>", "<divider-plus>", "<divider-slash>" }
local BUTTONS = { PAD1 = "a", PAD2 = "b", PAD3 = "x", PADRSTICK = "rstick-press", PADFORWARD = "menu" }

local function noop() end
-- Draws a list and returns what the shown icons and key texts hold, in order.
local function Draw(keys, constants, icons, list)
    local textures = {}
    for index, name in ipairs(CONSTANTS) do
        _G[name] = constants[index]
        if icons then textures[keys[index]] = { ATLASES[index] } end
    end
    if icons then for key, atlas in pairs(BUTTONS) do textures[key] = { atlas } end end
    _G.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key)
        assert(type(key) == "string", "Blizzard's icon lookup takes a string key")
        return textures[key]
    end }
    local drawn = {}
    local function Widget()
        local widget = setmetatable({}, { __index = function() return noop end })
        function widget:CreateTexture() return Widget() end
        function widget:CreateFontString() return Widget() end
        function widget:GetEffectiveScale() return 1 end
        function widget:GetStringWidth() return 8 end
        function widget:SetAtlas(atlas) drawn[#drawn + 1] = "icon " .. atlas end
        function widget:SetText(text) drawn[#drawn + 1] = "text " .. text end
        return widget
    end
    _G.UIParent = Widget()
    local nav = { Kit = {
        PixelLayoutRegion = function(region) return region end, CreateUnhookedFrame = Widget,
        AddBorder = function() return {} end, Plain = function(value) return value end,
        Rect = function() return 0, 100, 100, 200 end, RING_LEVEL = 99,
    } }
    chunk("MidnightSimpleUnitFrames", { Client = { IsForever = true }, PadNavigation = nav })
    nav.Prompts.Show(list, { UIParent })
    local first = table.concat(drawn, ", ")
    drawn = {}
    nav.Prompts.Show(list, { UIParent })
    assert(table.concat(drawn, ", ") == first, "drawing the same hints again changed them")
    return first
end

local MOVE = { "DIRPAD", "Move", "DIRPADHORIZONTAL", "Adjust", "PADRSTICKAXIS", "Scroll", "PAD1+PAD2/PAD3", "Combo" }
local MOVE_ICONS = "icon dpadall, text Move, icon dpadleftright, text Adjust, icon rstick, text Scroll, "
    .. "icon a, icon plus, icon b, icon slash, icon x, text Combo"
local MOVE_TEXT = "text +, text Move, text <>, text Adjust, text RS, text Scroll, "
    .. "text A, text +, text B, text /, text X, text Combo"
-- PadKeyboard.lua's list holds the stick's motion and its click.
local KEYBOARD = { "PADRSTICKAXIS", "Scroll", "PADRSTICK", "Select", "PADFORWARD", "Confirm", "PAD2", "Close" }
local KEYBOARD_ICONS = "icon rstick, text Scroll, icon rstick-press, text Select, icon menu, text Confirm, icon b, text Close"

for client, keys in pairs({ ["1.60.1"] = OLD_KEYS, ["1.60.2"] = NEW_KEYS }) do
    local function Expect(what, got, want)
        assert(got == want, "Forever " .. client .. ": " .. what .. " drew " .. got)
    end
    Expect("the eight hint icons", Draw(keys, keys, true, MOVE), MOVE_ICONS)
    Expect("the keyboard hints", Draw(keys, keys, true, KEYBOARD), KEYBOARD_ICONS)
    Expect("a controller without icons", Draw(keys, keys, false, MOVE), MOVE_TEXT)
end
assert(Draw(OLD_KEYS, {}, true, MOVE) == MOVE_ICONS, "a client without the constants lost its icons")

print("forever_pad_prompt_icons_smoke: icons on both key spellings, text without icons")
