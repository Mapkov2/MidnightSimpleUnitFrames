-- Exercise the real page, scan button and menu lifecycle across page splits.
local root = assert(arg[1])
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, "Mainline", { clientScriptBindings = true })
local M = mw.M
assert(M.AuraLists.Open("player", nil, "buff"), "the player editor did not open its buff blacklist")
mw:RunTimers()
local start
for _, frame in ipairs(mw.world.widgets.frames) do
    local label = frame._msuf2Label
    if (frame.GetText and frame:GetText() == "Start combat scan")
        or (label and label.GetText and label:GetText() == "Start combat scan") then start = frame; break end
end
assert(start, "real aura page has no scan control")
local reads, combat, auras, blocked = 0, false, {}, false
mw.core.MSUF_Auras3.MenuModel.LiveBlacklistAuraValues = function()
    reads = reads + 1
    return auras, 0, blocked
end
local locked = M.IsConfigCombatLocked
M.IsConfigCombatLocked = function() return combat end
MenuWorld.FireScript(start, "OnClick", "LeftButton")
local scanner = assert(M._auraCombatScanner, "scan button did not create the scanner")
assert(scanner._scanning and scanner:GetScript("OnUpdate"), "scan session did not start")
scanner:GetScript("OnUpdate")(scanner, 0.4)
assert(reads == 1, "open scanner did not scan")
M.HideSlashMenuAndMinibar(mw.win)
local callback = scanner:GetScript("OnUpdate")
for _ = 1, 25 do if callback then callback(scanner, 0.4) end end
print("scanner closed, 10 s: " .. (reads - 1) .. " aura reads; OnUpdate=" .. tostring(callback ~= nil))
assert(reads == 1 and callback == nil and not next(scanner.events), "closed scanner still polls/listens")
assert(M.frame:HasScript("OnShow"), "scanner has no reopen route")
combat = true
M.frame:Show()
assert(scanner:GetScript("OnUpdate") == nil, "combat resumed a paused scanner")
combat = false
MenuWorld.FireScript(M.frame, "OnShow")
scanner:GetScript("OnUpdate")(scanner, 0.4)
assert(reads == 2 and scanner:IsShown(), "reopen lost scan session")
scanner.Finish(false)
assert(not scanner._scanning and not scanner:GetScript("OnUpdate") and not next(scanner.events), "stopped scanner resumes")
MenuWorld.FireScript(M.frame, "OnShow")
assert(not scanner:GetScript("OnUpdate"), "finished scan restarted")

-- The fight closes the menu; the scan runs on through it, takes what only the fight shows and ends with it.
M.IsConfigCombatLocked = locked
local function Fight(on)
    -- The lockdown starts after PLAYER_REGEN_DISABLED and has ended before PLAYER_REGEN_ENABLED.
    if on then assert(mw:Fire("PLAYER_REGEN_DISABLED") > 0, "the open menu ignores the start of combat") end
    mw.world.widgets:SetCombat(on)
    if not on then
        mw.world.widgets:SetTime(mw.world.widgets:GetTime() + 0.1)
        mw:Fire("PLAYER_REGEN_ENABLED")
        mw:RunTimers()
    end
end
local function Tick(times)
    for _ = 1, times do
        local update = scanner:IsVisible() and scanner:GetScript("OnUpdate")
        if update then update(scanner, 0.4) end
    end
end
local function Captured(id) return M.auraBlacklistCaptured["player|buff"][id] ~= nil end
local function FindControl(match)
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame:IsVisible() and match(frame) then return frame end
    end
end
local rescan = assert(FindControl(function(f)
    local label = f._msuf2Label
    return (f.GetText and f:GetText() == "Rescan") or (label and label.GetText and label:GetText() == "Rescan")
end), "real aura page has no Rescan control")
local liveDrop = assert(FindControl(function(f)
    return f._msuf2ControlKind == "dropdown" and f._msuf2Title and f._msuf2Title:GetText() == "Active auras on this frame"
end), "real aura page has no live aura dropdown")
-- A pre-existing Rescan cache must not hide auras captured during the later combat scan.
auras = { { value = 111, name = "Before the fight", icon = 1111 } }
MenuWorld.FireScript(rescan, "OnClick", "LeftButton")
mw:RunTimers()
MenuWorld.FireScript(start, "OnClick", "LeftButton")
reads = 0
Fight(true)
blocked = true
Tick(1)
assert(scanner:IsShown() and scanner.hint:IsShown(), "blocked access during combat did not keep the scanner alive with its hint")
blocked = false
auras = { { value = 222, name = "Only in the fight", icon = 1234 } }
Tick(2)
assert(not M.frame:IsShown(), "the menu stayed open in combat")
assert(scanner:IsShown() and reads == 3 and Captured(222), "the combat scan read the fight " .. reads .. " times, expected 3")
Fight(false)
assert(not scanner:IsShown() and not scanner:GetScript("OnUpdate") and not next(scanner.events), "the scan outlived its fight")
assert(M.frame:IsShown() and M.auraBlacklistVerify.sessionCount == 2, "the end of the fight did not bring the menu back with the result")
local listed = {}
for _, item in ipairs(liveDrop.values()) do if item.value then listed[item.value] = true end end
assert(listed[111] and listed[222], "the reopened lane dropdown kept a stale Rescan cache instead of showing captured combat auras")
Tick(5)
assert(reads == 3, "a finished scan still reads auras")
-- Stop ends it inside the fight; the menu waits for the player.
MenuWorld.FireScript(start, "OnClick", "LeftButton")
Fight(true)
MenuWorld.FireScript(scanner.stopBtn, "OnClick", "LeftButton")
assert(not scanner._scanning and not scanner:IsShown() and not scanner:GetScript("OnUpdate"), "Stop did not end the scan in combat")
Fight(false)
assert(not M.frame:IsShown(), "a stopped scan reopened the menu")
-- A scan the player paused by closing the menu stays paused through a fight.
M.Open("uf_editor")
MenuWorld.FireScript(start, "OnClick", "LeftButton")
M.HideSlashMenuAndMinibar(mw.win)
reads = 0
mw:Fire("PLAYER_REGEN_DISABLED")
Tick(3)
assert(reads == 0 and not scanner:IsShown(), "combat started a paused scan")
scanner.Finish(false)
