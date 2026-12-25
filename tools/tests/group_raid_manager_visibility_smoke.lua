-- group_raid_manager_visibility_smoke.lua <root> <flavor>
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local gamepad, legacy, blocked = false, flavor ~= "Mainline" and flavor ~= "Forever", 0
local mw = MenuWorld.Open(root, flavor, { page = "gf_layout", clientScriptBindings = true, beforeCore = function(world)
    local env = world.env
    local manager = env.CreateFrame("Frame", "CompactRaidFrameManager", env.UIParent)
    env.CompactRaidFrameManager = manager
    local display = env.CreateFrame("Frame", nil, manager)
    manager.displayFrame = display
    -- The Classic clients keep one arrow for both ways.
    local forward = env.CreateFrame("Button", nil, manager)
    local back = legacy and forward or env.CreateFrame("Button", nil, manager)
    if legacy then manager.toggleButton = forward else manager.toggleButtonForward, manager.toggleButtonBack = forward, back end
    manager.forward, manager.back = forward, back
    for _, frame in ipairs({ manager, forward, back }) do
        frame.IsProtected = function() return true end
        frame.EnableMouse = function(self, enabled)
            if env.InCombatLockdown() then blocked = blocked + 1 return end
            self.mouseEnabled = enabled
        end
        frame.IsMouseEnabled = function(self) return self.mouseEnabled end
        frame:EnableMouse(true)
    end
    MenuWorld.FireVisibilityScripts(display)
    env.CompactRaidFrameManager_Collapse = function()
        manager.collapsed = true
        display:Hide()
        back:Hide()
        forward:Show()
    end
    env.CompactRaidFrameManager_Expand = function()
        manager.collapsed = false
        display:Show()
        forward:Hide()
        back:Show()
    end
    env.InputUtil = { IsGamepadUIEnabled = function() return gamepad end }
    manager:Show()
    env.CompactRaidFrameManager_Collapse()
end })

local env, gf = mw.env, mw.core.GF
local manager, party = env.CompactRaidFrameManager, gf.GetConf("party")
gf.GetLiveGroupKind = function() return "party" end
party.enabled, party.raidManagerMode = true, "AUTO"
gf.ApplyBlizzardRaidManagerMode()
assert(manager:IsShown() and manager:GetAlpha() == 0 and not manager:IsMouseEnabled(),
    "AUTO exposed a collapsed Blizzard tab while MSUF owns the party frames")
env.CompactRaidFrameManager_Expand()
assert(manager:GetAlpha() == 1 and manager:IsMouseEnabled() and manager.back:IsMouseEnabled(),
    "the expansion invoked by the Suite shortcut stayed invisible or click-through")
gf.ApplyBlizzardRaidManagerMode()
assert(manager:GetAlpha() == 1 and manager:IsMouseEnabled(), "group refresh closed the expanded tray")
env.CompactRaidFrameManager_Collapse()
assert(manager:GetAlpha() == 0 and not manager:IsMouseEnabled() and not manager.forward:IsMouseEnabled(),
    "collapse failed to return to the hidden AUTO tab")

-- An open panel is never invisible: Leave Party and the marker buttons take clicks at alpha 0 as well. The modes steer
-- the closed tab, and the Suite asks before it opens the panel.
for _, before in ipairs({ "SHOW", "AUTO", "MOUSEOVER" }) do
    for _, after in ipairs({ "HIDDEN", "AUTO" }) do
        party.raidManagerMode = before
        assert(gf.ApplyBlizzardRaidManagerMode() == before and not gf.IsRaidManagerHidden(), before .. " kept the panel from the Suite")
        env.CompactRaidFrameManager_Expand()
        party.raidManagerMode = after
        gf.ApplyBlizzardRaidManagerMode()
        assert(manager:GetAlpha() == 1 and manager:IsMouseEnabled() and manager.back:IsMouseEnabled(),
            before .. " to " .. after .. " left an invisible panel open")
        manager:Hide()
        manager:Show()
        assert(manager:GetAlpha() == 1, before .. " to " .. after .. ": the next group got an invisible open panel")
        env.CompactRaidFrameManager_Collapse()
        assert(manager:GetAlpha() == 0 and not manager:IsMouseEnabled() and not manager.forward:IsMouseEnabled(),
            before .. " to " .. after .. " left the closed tab on screen")
    end
end
party.raidManagerMode = "HIDDEN"
gf.ApplyBlizzardRaidManagerMode()
assert(gf.IsRaidManagerHidden(), "the Suite does not learn that the panel stays closed")
env.CompactRaidFrameManager_Expand()
assert(manager:GetAlpha() == 1 and manager:IsMouseEnabled(), "a panel opened past the Hidden mode is invisible")

-- The panel holds secure buttons, so a fight keeps its mouse on: closed there, the tab stays on screen until the client is unlocked.
local widgets = mw.world.widgets
local function Fight(on)
    if not on then widgets:SetCombat(false) end
    widgets:FireEvent(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    if on then widgets:SetCombat(true) end
end
local function Tab(alpha, mouse, message)
    assert(manager:GetAlpha() == alpha and manager:IsMouseEnabled() == mouse and manager.forward:IsMouseEnabled() == mouse, message)
end
for _, mode in ipairs({ "HIDDEN", "AUTO" }) do
    party.raidManagerMode = mode
    gf.ApplyBlizzardRaidManagerMode()
    env.CompactRaidFrameManager_Expand()
    Fight(true)
    env.CompactRaidFrameManager_Collapse()
    Tab(1, true, mode .. ": the tab of a panel closed in a fight takes clicks unseen")
    gf.ApplyBlizzardRaidManagerMode()
    Tab(1, true, mode .. ": a refresh in the fight hid the tab that still takes clicks")
    Fight(false)
    Tab(0, false, mode .. ": the tab stayed after the fight")
    env.CompactRaidFrameManager_Expand()
    Fight(true)
    env.CompactRaidFrameManager_Collapse()
    env.CompactRaidFrameManager_Expand()
    Fight(false)
    assert(manager:GetAlpha() == 1 and manager:IsMouseEnabled() and manager.back:IsMouseEnabled(),
        mode .. ": the end of the fight took the panel opened again in it")
    env.CompactRaidFrameManager_Collapse()
    Tab(0, false, mode .. ": the panel closed after the fight left its tab")
end
party.raidManagerMode = "SHOW"
gf.ApplyBlizzardRaidManagerMode()
Fight(true)
party.raidManagerMode = "HIDDEN"
gf.ApplyBlizzardRaidManagerMode()
Tab(1, true, "Hidden chosen in a fight left an invisible tab that takes clicks")
Fight(false)
Tab(0, false, "Hidden chosen in a fight did not hide the tab after it")
assert(blocked == 0, "a protected mouse write reached the locked client")
gamepad = true
env.CompactRaidFrameManager_Expand()
assert(manager:GetAlpha() == 1 and not manager:IsMouseEnabled(), "native gamepad expansion lost its visibility")
env.CompactRaidFrameManager_Collapse()
assert(manager:GetAlpha() == 0, "native gamepad collapse failed to return to the hidden tab")
print("group_raid_manager_visibility_smoke: PASS " .. flavor)
