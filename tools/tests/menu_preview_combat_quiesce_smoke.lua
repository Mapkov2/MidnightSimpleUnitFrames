-- menu_preview_combat_quiesce_smoke.lua <repoRoot> [flavor]
--
-- Verifies that UnitPreview and GroupPreview live-state drivers never register
-- combat events while hidden or closed, and quiesce to zero registered Options
-- events after both a manual close and a combat-driven auto-close.
--
-- Plain Lua 5.1, repo root as arg 1.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()

local checks = 0
local function Check(ok, message)
    checks = checks + 1
    if not ok then error("menu_preview_combat_quiesce_smoke: " .. message, 2) end
end

local mw = MW.Open(root, flavor)
mw:Fire("PLAYER_LOGIN")
local M, widgets, env = mw.M, mw.world.widgets, mw.env

local function SnapshotVisibility()
    local vis = {}
    for _, frame in ipairs(widgets.frames) do
        vis[frame] = frame:IsVisible() == true
    end
    return vis
end

local function PropagateVisibility(before)
    local toHide, toShow = {}, {}
    for _, frame in ipairs(widgets.frames) do
        local now = frame:IsVisible() == true
        local prev = before[frame] == true
        if prev and not now then
            toHide[#toHide + 1] = frame
        elseif now and not prev then
            toShow[#toShow + 1] = frame
        end
    end
    for i = 1, #toHide do MW.FireScript(toHide[i], "OnHide") end
    for i = 1, #toShow do MW.FireScript(toShow[i], "OnShow") end
end

local function OptionsEvents()
    local found = {}
    for _, frame in ipairs(widgets.frames) do
        if frame.events and next(frame.events) then
            local handler = frame:GetScript("OnEvent")
            local src = handler and debug.getinfo(handler, "S").source or ""
            if src:find("MidnightSimpleUnitFrames_Options", 1, true) then
                for event in pairs(frame.events) do
                    found[#found + 1] = (src:match("[^/\\]+$") or src) .. ":" .. event
                end
            end
        end
    end
    table.sort(found)
    return found
end

local function OpenPage(key)
    local before = SnapshotVisibility()
    Check(M.Open(key) ~= false, "could not open page " .. tostring(key))
    PropagateVisibility(before)
    mw:RunTimers(200)
end

-- 1. Open unit and group preview pages so both live-state drivers are built.
OpenPage("uf_player")
OpenPage("uf_target")
if M.pages and M.pages.gf_party then
    OpenPage("gf_party")
end
local groupBox = M.GroupPreview and M.GroupPreview.CreateNative
    and M.GroupPreview.CreateNative(mw.win, { width = 720, key = "quiesce_group" })
if groupBox then
    local before = SnapshotVisibility()
    groupBox:Show()
    PropagateVisibility(before)
    groupBox:Refresh("SETTINGS")
end

-- 2. Manual close: every Options frame must quiesce (0 registered events).
local beforeClose = SnapshotVisibility()
M.HideSlashMenuAndMinibar(mw.win)
PropagateVisibility(beforeClose)
mw:RunTimers(500)
Check(not mw.win:IsShown(), "menu window stayed shown after close")
local closedEvents = OptionsEvents()
Check(#closedEvents == 0, "Options frames still listen after close: " .. table.concat(closedEvents, ", "))
Check(M.MenuRuntime:PendingTaskCount() == 0, "pending menu tasks survived close")

-- 3. Refreshing a hidden GroupPreview box while closed must NOT arm combat events.
if groupBox then
    groupBox:Refresh("SETTINGS")
    local hiddenEvents = OptionsEvents()
    Check(#hiddenEvents == 0, "hidden preview refresh armed events: " .. table.concat(hiddenEvents, ", "))
end

-- 4. Re-open unit + group previews, enter combat (PLAYER_REGEN_DISABLED fires
-- while InCombatLockdown() is still false): 0 Options events in combat.
OpenPage("uf_player")
if groupBox then
    local beforeShow = SnapshotVisibility()
    groupBox:Show()
    PropagateVisibility(beforeShow)
    groupBox:Refresh("SETTINGS")
end
assert(M.SetUnitValue("player", "offsetX", env.MSUF_DB.player.offsetX + 9, "test"))
mw:RunTimers(300)
local beforeCombat = SnapshotVisibility()
mw:Fire("PLAYER_REGEN_DISABLED")
widgets:SetCombat(true)
PropagateVisibility(beforeCombat)
mw:RunTimers(300)
local combatEvents = OptionsEvents()
Check(#combatEvents == 0, "Options frames still listen after combat auto-close: " .. table.concat(combatEvents, ", "))
Check(M.MenuRuntime:PendingTaskCount() == 0, "pending menu tasks survived combat auto-close")

-- A retained undo step must be inert. Inspect registered handlers and trace
-- calls in the fixture, without instrumenting the shipped addon.
local sources = {
    ["MSUF_History.lua"] = true, ["MSUF_HistoryProviders.lua"] = true,
    ["MSUF_EditMode_PublicAPI.lua"] = true, ["MSUF_EditMode_State.lua"] = true, ["MSUF_EditMode_Undo.lua"] = true,
}
local function FromHistory(source)
    return sources[source:match("([^/\\]+)$")]
end
local handlers, calls = 0, 0
for _, frame in ipairs(widgets.frames) do
    local tick, event = frame:GetScript("OnUpdate"), frame:GetScript("OnEvent")
    if (tick and FromHistory(debug.getinfo(tick, "S").source))
        or (event and frame.events and next(frame.events) and FromHistory(debug.getinfo(event, "S").source)) then
        handlers = handlers + 1
    end
end
Check(M.GetHistoryState().activeSurfaces == 0 and M.GetHistoryState().undoCount > 0, "missing closed combat step")
Check(handlers == 0, "a history handler survived combat close")
debug.sethook(function()
    if FromHistory(debug.getinfo(2, "S").source) then calls = calls + 1 end
end, "c")
M.GetHistoryState()
local control = calls
calls = 0
mw:Fire("UNIT_HEALTH", "player")
mw:Fire("UNIT_POWER_UPDATE", "player", "MANA")
mw:Fire("PLAYER_TARGET_CHANGED")
for i = 1, 1000 do
    widgets:AdvanceTime(1 / 60)
    mw:RunTimers(50)
end
debug.sethook()
Check(control > 0, "the trace missed a known history call")
Check(calls == 0, "closed history ran in combat")

-- 5. Leave combat while closed: stays completely quiet.
local beforeRegen = SnapshotVisibility()
widgets:SetCombat(false)
mw:Fire("PLAYER_REGEN_ENABLED")
PropagateVisibility(beforeRegen)
mw:RunTimers(300)
local afterCombatEvents = OptionsEvents()
Check(#afterCombatEvents == 0, "Options frames re-armed after combat end: " .. table.concat(afterCombatEvents, ", "))

print(string.format("menu_preview_combat_quiesce_smoke (%s): %d checks passed", flavor, checks))
