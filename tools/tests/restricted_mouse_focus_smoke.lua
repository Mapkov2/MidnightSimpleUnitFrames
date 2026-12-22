-- restricted_mouse_focus_smoke.lua <root> <flavor>
-- The cursor rests on an icon that denies addon access: an aura icon of a group frame or, since 12.2, an icon of the Cooldown
-- Manager (AccessRestrictions in Blizzard_CooldownViewer/CooldownViewer.xml). While auras or cooldowns are secret every method of such a frame
-- raises for addon code except IsForbidden, which answers false, and CanBeAccessedInContext, whose answer can be secret
-- (SimpleFrameScriptObjectAPIDocumentation.lua). Priority Frames key, raid manager tab, Anchor Picker and /msufgp drivers meet it.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local secretAnswer = Secrets.New("boolean")
local denied, foci = {}, {}
local allowed = { IsForbidden = true, CanBeAccessedInContext = true }
local h = dofile(root .. "/tools/tests/group_header_world.lua").New(root, flavor, { nativeLayout = true, beforeBoot = function(world)
    local env = world.env
    env.issecretvalue = Secrets.IsSecret
    env.GetMouseFoci = function() return foci end
    env.UnitInRaid = function(unit) return tonumber(tostring(unit):match("^raid(%d+)$")) end
    -- The rule belongs to the native method, however addon code got hold of it.
    local native = getmetatable(world.widgets.UIParent).__index
    native.IsForbidden = function() return false end
    if flavor == "Mainline" or flavor == "Forever" then
        native.CanBeAccessedInContext = function(self)
            if denied[self] == nil then return true end
            return denied[self]
        end
    end
    for name, method in pairs(native) do
        if type(method) == "function" and not allowed[name] then
            native[name] = function(self, ...)
                if denied[self] ~= nil then error("access to a restricted frame: " .. name, 2) end
                return method(self, ...)
            end
        end
    end
    local manager = env.CreateFrame("Frame", "CompactRaidFrameManager", env.UIParent)
    env.CompactRaidFrameManager, manager.collapsed = manager, true
end })
local env, GF = h.env, h.GF
GF.GetConf("party").smallRaidAsParty, GF.GetConf("raid").enabled = false, true
GF.GetPriorityConf().enabled, GF.GetPriorityConf().autoTanks = true, false
for _, kind in ipairs({ "party", "raid", "mythicraid" }) do
    local conf = GF.GetConf(kind)
    if conf then conf.raidManagerMode = "MOUSEOVER" end
end
h:SetRaid(6)
GF.RefreshAll()
h:Event("GROUP_ROSTER_UPDATE")
h:RunDeferred()

local member = assert(GF.FrameForUnit("raid5"), "raid5 has no button")
local button = member._msufSecureShell or member
local manager = env.CompactRaidFrameManager
local icon = env.CreateFrame("Button", nil, member)
local managerChild = env.CreateFrame("Button", nil, manager)
local anchorTarget = env.CreateFrame("Frame", "SomeAddonBar", env.UIParent)
GF.ApplyBlizzardRaidManagerMode()

local picker = h.core.Require("MSUF_EnsureAnchorPicker", "restricted_mouse_focus_smoke")()
local picked
picker._onPick = function(name) picked = name end
env.IsControlKeyDown = function() return true end

local function Run(what, action, ...)
    local ok, message = pcall(action, ...)
    assert(ok, what .. " raised a Lua error: " .. tostring(message))
end

local function PressKey(where, cursor, memberUnderCursor, expected)
    foci = cursor
    member.IsMouseOver = function() return memberUnderCursor end
    Run("Priority Frames key " .. where, env.MSUF_Keybind_TogglePriorityFrame)
    h:RunDeferred()
    local pin = GF.GetPriorityPins()[1]
    assert((pin and pin.name) == expected, ("Priority Frames key %s must pin %s, got %s"):format(where, tostring(expected), tostring(pin and pin.name)))
    GF.ClearPriorityPins()
    h:RunDeferred()
end

local function LeaveRaidManager(where, cursor, alpha)
    foci = { manager }
    manager:GetScript("OnEnter")(manager)
    assert(manager:GetAlpha() == 1, "the raid manager tab does not light up under the cursor")
    foci = cursor
    Run("leaving the raid manager tab " .. where, manager:GetScript("OnLeave"), manager)
    assert(manager:GetAlpha() == alpha, ("raid manager tab %s has opacity %s, expected %s"):format(where, manager:GetAlpha(), alpha))
end

local function Pick(where, cursor, expected)
    picker._returnMenu = function() end -- the options window that opened the picker waits for it
    picker:Show()
    if not picker:GetScript("OnUpdate") then picker:GetScript("OnShow")(picker) end
    foci, picked = cursor, nil
    Run("Anchor Picker " .. where, picker:GetScript("OnUpdate"), picker, 1)
    local shown = expected and picker._lHoverFmt:format(expected) or picker._lHoverNone
    assert(picker._hover:GetText() == shown, ("Anchor Picker %s must show '%s', got '%s'"):format(where, shown, tostring(picker._hover:GetText())))
    Run("Anchor Picker click " .. where, picker:GetScript("OnEvent"), picker, "GLOBAL_MOUSE_DOWN", "LeftButton")
    assert(picked == expected, ("Anchor Picker click %s must take %s, got %s"):format(where, tostring(expected), tostring(picked)))
    picker:Hide()
end

local driver = env.CreateFrame("Frame", nil, env.UIParent)
driver.GetDebugName = function() return "SomeAddonDriver" end
driver.IsVisible = function() return true end
driver:SetScript("OnUpdate", function() end)
local walk = { [icon] = driver }
env.EnumerateFrames = function(current) if not current then return icon end return walk[current] end
local function ListDrivers(where)
    local print, lines = env.print, {}
    env.print = function(line) lines[#lines + 1] = tostring(line) end
    local ok, message = pcall(env.SlashCmdList.MSUFGROUPPULSE, "drivers")
    env.print = print
    assert(ok, "/msufgp drivers " .. where .. " raised a Lua error: " .. tostring(message))
    local text = table.concat(lines, "\n")
    assert(text:find("SomeAddonDriver", 1, true) and text:find("1 armed OnUpdate frames", 1, true),
        "/msufgp drivers " .. where .. " did not list the running driver: " .. text)
end

local function CheckAll(where, climbs)
    PressKey("with the cursor " .. where .. " over raid5", { icon, button }, true, "Name-raid5")
    PressKey("with only " .. where .. " under the cursor", { icon }, true, "Name-raid5")
    LeaveRaidManager("onto " .. where, { icon, button }, 0)
    LeaveRaidManager("onto its own button", { managerChild }, 1)
    manager:SetAlpha(0)
    Pick(where .. " in front of a named frame", { icon, anchorTarget }, climbs or "SomeAddonBar")
    ListDrivers(where)
end

local files = {}
for _, file in ipairs({ "Libs/MSUFUnitFrames/MSUF_UF_Secrets.lua", "UnitFrames/Engine/Group/MSUF_UF_Group_Priority.lua",
    "UnitFrames/Engine/Group/MSUF_UF_Group_Blizzard.lua", "Shell/UI/MSUF_AnchorPicker.lua",
    "Features/Diagnostics/MSUF_Feature_GroupPulse.lua" }) do files[#files + 1] = root .. "/MidnightSimpleUnitFrames/" .. file end

CheckAll("a readable icon", button:GetName())
if env.UIParent.CanBeAccessedInContext then
    denied[icon] = false
    CheckAll("a restricted icon")
    -- Nothing usable under the cursor: the key and the picker only give their hint.
    PressKey("on a restricted icon away from the group frames", { icon }, false, nil)
    Pick("on a restricted icon alone", { icon }, nil)
    denied[icon] = secretAnswer
    local stop = Secrets.Watch(files, { strict = true, secretCalls = { "frame:CanBeAccessedInContext", "FrameCanBeAccessed" } })
    CheckAll("a restricted icon with a secret answer")
    -- IsMouseOver is secret for a frame anchored to a restricted one (SimpleScriptRegionAPIDocumentation.lua).
    PressKey("over a frame that keeps the cursor secret", { icon }, secretAnswer, nil)
    local violations = stop()
    assert(#violations == 0, "a secret value was tested: " .. table.concat(violations, "\n"))
end
print("PASS restricted_mouse_focus_smoke " .. flavor)
