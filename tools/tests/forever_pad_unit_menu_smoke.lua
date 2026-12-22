-- Unit menu keys on the pad (Game/Forever/PadUnitMenu.lua) override Blizzard's
-- bindings only while gameplay owns the pad. Forever 1.60.1 answers that on
-- GamepadSharedUtility.InputBindingManager, 1.60.2 in the module
-- Blizzard_GamepadInputStack; both run through the real updater.
-- Run: lua forever_pad_unit_menu_smoke.lua <repository root>
local root = assert(arg[1], "repository root required")
local addon = root .. "/MidnightSimpleUnitFrames/"
local chunk = assert(loadfile(addon .. "Game/Forever/PadUnitMenu.lua"))
local STACK = "Blizzard_GamepadInputStack"
local TARGET, PLAYER = "CLICK MSUF_UnitMenuTarget:LeftButton", "CLICK MSUF_UnitMenuPlayer:LeftButton"

local optionalDeps
for line in io.lines(addon .. "MidnightSimpleUnitFrames_Mainline.toc") do
    optionalDeps = optionalDeps or line:match("^## OptionalDeps: (.+)")
end

local function noop() end
local function World(options)
    local world = {
        core = true, keys = { [PLAYER] = "PADRSTICK" }, bound = {}, installs = 0, imports = 0,
        units = {}, modifiers = {}, frames = {},
    }
    local function Frame()
        local frame = setmetatable({ shown = true }, { __index = function() return noop end })
        function frame:CreateFontString() return Frame() end
        function frame:IsVisible() return self.shown end
        function frame:IsShown() return self.shown end
        function frame:Show() self.shown = true end
        function frame:Hide() self.shown = false end
        function frame:SetText(text) self.value = text end
        function frame:SetPoint(_, relative) self.relative = relative end
        function frame:SetScript(_, callback) self.callback = callback end
        world.frames[#world.frames + 1] = frame
        return frame
    end
    _G.CreateFrame, _G.UIParent = Frame, Frame()
    _G.SmartNavigation, _G.GamepadRadial, _G.GetCurrentKeyBoardFocus = nil, nil, nil
    _G.RegisterStateDriver = noop
    _G.InCombatLockdown = function() return world.combat == true end
    _G.UnitExists = function(unit) return world.units[unit] == true end
    _G.GetBindingKey = function(command, mode)
        assert(mode == 1, "pad keys need the gamepad binding mode")
        return world.keys[command]
    end
    _G.GetBindingAction = function(key) return world.bound[key] or "" end
    _G.ClearOverrideBindings = function() world.bound = {} end
    _G.SetOverrideBindingClick = function(_, priority, key, button, click)
        assert(priority == true, "the override must outrank Blizzard's")
        world.bound[key], world.installs = "CLICK " .. button .. ":" .. click, world.installs + 1
    end
    _G.GamepadMode = {}
    for _, name in ipairs({ "IsHUDBindingModifierDown", "IsTargetingModifierDown", "IsLeftModifierDown", "IsRightModifierDown" }) do
        _G.GamepadMode[name] = function() return world.modifiers[name] == true end
    end
    _G.GamepadSharedUtility = {}
    if options.manager then
        _G.GamepadSharedUtility.InputBindingManager = {
            coreSet = options.manager ~= "starting" and {} or nil,
            IsOnlyCoreBindingSetActive = function() return world.core end,
        }
    end
    _G.C_AddOns = { IsAddOnLoaded = function(name) return options.stack ~= nil and name == STACK end }
    _G.import = function(name)
        world.imports = world.imports + 1
        assert(options.stack ~= "refused" and name == STACK, "Invalid import: No module with that name exists")
        assert((", " .. optionalDeps .. ","):find(", " .. name .. ",", 1, true),
            "Invalid import: Modules from other addons may only be imported if the calling addon has a direct dependency")
        return options.stack == "empty" and {} or { IsOnlyCoreBindingSetActive = function() return world.core end }
    end
    world.menus = { TargetBinding = TARGET, PlayerBinding = PLAYER, Target = Frame(), Player = Frame() }
    world.playerFrame, world.targetFrame = Frame(), Frame()
    chunk("MidnightSimpleUnitFrames", {
        Client = { IsForever = true }, UnitMenus = world.menus, Translate = function(text) return text end,
        UF = { frames = { player = world.playerFrame, target = world.targetFrame } },
        PadNavigation = {
            Kit = { PixelLayoutRegion = function(region) return region end },
            IsGamepadUI = function() return true end, IsCapturing = function() return world.capture == true end,
        },
    })
    world.events = world.frames[#world.frames]
    function world.Update() world.menus.UpdateGamepad() end
    function world.Event(name) world.events.callback(world.events, name) end
    function world.Hint()
        for _, frame in ipairs(world.frames) do
            if frame.text and frame.text ~= noop then return frame.shown and frame.relative or nil, frame.text.value end
        end
    end
    return world
end

for client, options in pairs({ ["1.60.1"] = { manager = true }, ["1.60.2"] = { stack = "ready" } }) do
    local world = World(options)
    local function Expect(what, key, action)
        world.Update()
        assert(world.bound[key] == action, "Forever " .. client .. ": " .. what .. " left " .. key .. " on "
            .. tostring(world.bound[key]))
    end
    Expect("gameplay", "PADRSTICK", PLAYER)
    local anchor, text = world.Hint()
    assert(anchor == world.playerFrame and text == "Press right stick: Unit menu", "Forever " .. client .. ": no key hint")
    for _ = 1, 100 do world.Update() end
    assert(world.installs == 1 and world.imports <= 1, "Forever " .. client .. ": an idle poll bound or imported again")
    world.bound.PADRSTICK = "a popped Blizzard binding"
    Expect("a popped Blizzard group", "PADRSTICK", PLAYER)

    -- SmartNavigation has no focused frame here: only the binding stack knows.
    world.core = false
    Expect("another binding group", "PADRSTICK", nil)
    assert(not world.Hint(), "Forever " .. client .. ": the hint outlived the binding")
    world.core, world.capture = true, true
    Expect("a captured pad", "PADRSTICK", nil)
    world.capture = false
    for _, name in ipairs({ "IsHUDBindingModifierDown", "IsTargetingModifierDown", "IsLeftModifierDown", "IsRightModifierDown" }) do
        world.modifiers = { [name] = true }
        Expect(name, "PADRSTICK", nil)
    end
    world.modifiers = {}
    Expect("released modifiers", "PADRSTICK", PLAYER)

    world.combat = true
    world.Event("PLAYER_REGEN_DISABLED")
    local installs = world.installs
    world.Update()
    assert(world.installs == installs and not world.Hint(), "Forever " .. client .. ": bound or hinted in combat")
    world.combat = false
    world.Event("PLAYER_REGEN_ENABLED")
    assert(world.bound.PADRSTICK == PLAYER, "Forever " .. client .. ": the key did not return after combat")

    world.keys, world.units.target = { [TARGET] = "PADRSTICK" }, true
    world.Event("UPDATE_BINDINGS")
    assert(world.bound.PADRSTICK == TARGET and world.Hint() == world.targetFrame,
        "Forever " .. client .. ": the target menu key or its hint went elsewhere")
    world.keys = {}
    world.Event("UPDATE_BINDINGS")
    assert(next(world.bound) == nil and not world.Hint(),
        "Forever " .. client .. ": an unassigned stick press lost Blizzard's ping")
end

for what, options in pairs({ ["no binding stack"] = {}, ["a stack without the question"] = { stack = "empty" },
    ["a manager without its core set"] = { manager = "starting" } }) do
    local world = World(options)
    for _ = 1, 3 do world.Update() end
    assert(world.installs == 0 and world.imports == (options.stack and 1 or 0), what .. " still bound the key or asked twice")
end

-- A client that refuses the import may raise once, not on every poll.
local refused = World({ stack = "refused" })
local raised = coroutine.create(refused.Update)
assert(coroutine.resume(raised) == false, "the refused import did not raise")
for _ = 1, 3 do refused.Update() end
assert(refused.imports == 1 and refused.installs == 0, "a refused import was asked for again")

print("forever_pad_unit_menu_smoke: both binding stacks gate the unit menu keys")
