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

M.Open("uf_editor")

-- A Rescan's list holds until the session captures change: the picker shows what the combat scanner, or the list of the other
-- window layout, did to them since, without another scan. A pick decides the Block button at once.
local Model, live = mw.core.MSUF_Auras3.MenuModel, { 1459, 6673 }
Model.LiveBlacklistAuraValues = function()
    reads = reads + 1
    local values = {}
    for i, id in ipairs(live) do values[i] = { value = id, name = "Aura " .. id, text = "Aura " .. id, icon = 134400 } end
    return values, 0, false
end
-- The control in the list view the window shows now: each window layout keeps its own copy.
local function Shown(label)
    for _, frame in ipairs(mw.world.widgets.frames) do
        local text, parent = frame._msuf2Title or frame._msuf2Label, frame
        if text and text.GetText and text:GetText() == label then
            while parent and parent ~= M.cache.aura_lists.wrapper do parent = parent:GetParent() end
            if parent then return frame end
        end
    end
    error("the shown list has no control named " .. label, 2)
end
local function Picker() return Shown("Active auras on this frame") end
local function Listed()
    local ids = {}
    for _, item in ipairs(Picker().values()) do ids[#ids + 1] = item.value end
    table.sort(ids)
    return table.concat(ids, " ")
end
local function OpenList(windowState)
    M.frame._msuf2WindowState = windowState
    assert(M.AuraLists.Open("player", nil, "buff"), "the player editor did not reopen its buff blacklist")
    mw:RunTimers()
end
assert(Model.AddBlacklistSpell("player", 1459, "buff"))
OpenList()
-- Clear the previous fight's captures through the same Shift-click used in the menu.
local previousShift = mw.env.IsShiftKeyDown
mw.env.IsShiftKeyDown = function() return true end
MenuWorld.FireScript(Shown("Rescan"), "OnClick", "LeftButton")
mw.env.IsShiftKeyDown = previousShift
assert(Listed() == "1459 6673", "Rescan listed " .. Listed())
local picker, block = Picker(), Shown("Block selected aura")
assert(picker:GetValue() == 1459 and not block:IsEnabled(), "a blocked aura can be blocked again")
picker._msuf2OnValueChanged(6673)
assert(picker:GetValue() == 6673 and block:IsEnabled(), "picking an aura that is not blocked left Block selected aura off")
picker._msuf2OnValueChanged(1459)
assert(not block:IsEnabled(), "picking a blocked aura left Block selected aura on")

MenuWorld.FireScript(Shown("Start combat scan"), "OnClick", "LeftButton")
live = { 21562 }
scanner:GetScript("OnUpdate")(scanner, 0.4)
MenuWorld.FireScript(scanner.stopBtn, "OnClick", "LeftButton")
mw:RunTimers()
local before = reads
assert(M.auraBlacklistVerify.sessionCount == 3 and Listed() == "1459 6673 21562",
    "the picker hides an aura the scan captured: " .. Listed())
OpenList("maximized")
assert(Picker() ~= picker and reads == before, "the maximized window has no list of its own, or opening it scanned")
mw.env.IsShiftKeyDown = function() return true end
MenuWorld.FireScript(Shown("Rescan"), "OnClick", "LeftButton")
mw.env.IsShiftKeyDown = function() return false end
OpenList()
assert(Picker() == picker and Listed() == "21562", "the picker lists cleared captures: " .. Listed())
assert(reads == before + 1, "reading the picker scanned the unit")
-- Both layouts can rescan the same lane while the combat scanner is running.
local function Rescan(ids, clear)
    live = ids
    mw.env.IsShiftKeyDown = function() return clear end
    MenuWorld.FireScript(Shown("Rescan"), "OnClick", "LeftButton")
    mw.env.IsShiftKeyDown = function() return false end
    mw:RunTimers()
end
OpenList("maximized")
Rescan({ 37111 }, true)
OpenList()
assert(Listed() == "37111", "a same-size replacement left the old captured ID in the other layout")
MenuWorld.FireScript(Shown("Start combat scan"), "OnClick", "LeftButton")
live = { 37111, 37112 }
Tick(1)
assert(scanner._count == 2 and Listed() == "37111 37112", "the open picker missed a new combat capture")
assert(M.AuraLists.Open("target", nil, "debuff"))
mw:RunTimers()
Rescan({ 39111, 39112, 39113, 39114 }, true)
assert(scanner._count == 2 and scanner._scope == "player" and scanner._lane == "buff", "another lane changed the player scan")
OpenList()
assert(Listed() == "37111 37112", "another lane replaced player buff captures")
OpenList("maximized")
Rescan({ 37112, 37113 })
assert(scanner._count == 3 and Listed() == "37111 37112 37113", "Rescan left the running scanner count stale")
Rescan({}, true)
assert(scanner._count == 0 and Listed() == "", "the empty hint was counted as an aura")
Rescan({ 37114 }, true)
assert(scanner._count == 1 and Listed() == "37114", "Shift-Rescan left the running scanner count stale")
assert(not scanner.icons[1]:IsShown(), "the scanner retained a cleared icon")
OpenList()
live = { 37114, 37115 }
Tick(1)
MenuWorld.FireScript(scanner.stopBtn, "OnClick", "LeftButton")
mw:RunTimers()
before = reads
assert(M.auraBlacklistVerify.sessionCount == 2 and Listed() == "37114 37115", "Stop reported the wrong shared count")
assert(reads == before, "the capture list reread the unit")

-- A new capture can sort ahead of the displayed default without repainting the field.
local function BlockDuringScan(unit, lane, repick)
    assert(M.AuraLists.Open(unit, nil, lane))
    mw:RunTimers()
    Rescan({ 37122 }, true)
    local field = Picker()
    if repick then field._msuf2OnValueChanged(37122) end
    MenuWorld.FireScript(Shown("Start combat scan"), "OnClick", "LeftButton")
    live = { 37120, 37122 }
    Tick(1)
    local button = Shown("Block selected aura")
    assert(scanner._count == 2 and field:GetValue() == 37122 and field._msuf2Label:GetText():find("37122", 1, true))
    assert(button:IsVisible() and button:IsEnabled())
    local prior = reads
    MenuWorld.FireScript(button, "OnClick", "LeftButton")
    local saved = M.AuraControls.BlockedSet(Model.BlacklistEntries(unit, lane))
    local verified = M.auraBlacklistVerify.enteredID
    assert(saved["37122"] and not saved["37120"] and verified == 37122,
        unit .. " " .. lane .. " displayed 37122 but blocked " .. tostring(verified))
    assert(not button:IsEnabled(), "the displayed aura can be blocked twice before the page refresh")
    assert(reads == prior + 1, "blocking the displayed live aura rescanned the unit")
    scanner.Finish(false)
    mw:RunTimers()
end
BlockDuringScan("player", "buff", false)
BlockDuringScan("target", "debuff", true)

-- Filtering the list keeps the displayed choice until the new first row is picked.
local function PickNewFirst(shown, first, enabled)
    OpenList()
    Rescan({ shown }, true)
    local field, button = Picker(), Shown("Block selected aura")
    MenuWorld.FireScript(Shown("Start combat scan"), "OnClick", "LeftButton")
    live = { first, shown }
    Tick(1)
    local prior = reads
    local search = Shown("Search")
    search:SetText(tostring(shown))
    MenuWorld.FireScript(search, "OnTextChanged", true)
    mw:RunTimers()
    assert(field:GetValue() == shown and button:IsEnabled() == not enabled, "search changed the displayed aura's block state")
    MenuWorld.FireScript(field, "OnClick", "LeftButton")
    local row = assert(FindControl(function(f) return f._msuf2Owner == field and f._msuf2Value == first end))
    MenuWorld.FireScript(row, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(field:GetValue() == first and button:IsEnabled() == enabled,
        "picking " .. first .. " after " .. shown .. " left Block selected aura in the wrong state")
    assert(reads == prior, "searching or picking a capture rescanned the unit")
    scanner.Finish(false)
    mw:RunTimers()
end
PickNewFirst(37122, 37121, true)
PickNewFirst(37123, 37122, false)
print("menu_scanner_lifecycle: ok")
