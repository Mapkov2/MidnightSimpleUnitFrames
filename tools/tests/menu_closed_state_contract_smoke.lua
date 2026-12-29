-- menu_closed_state_contract_smoke.lua <repoRoot> [flavor]
--
-- Closed-state contract of the Options addon (M6.3b ZERO-IDLE): after an open and
-- a close no menu timer task is pending, no Options frame listens for an event,
-- the core ApplyService UI bridge is detached, the History bridge answers only the
-- reload prompts and the Gameplay runtime apply, and the unit preview refresh
-- export is gone. Deferred work
-- queued before the close (a page refresh, the health change demo steps, the
-- shared sample paint) is cancelled and never refuses the next request. A write
-- while closed wakes nothing and is shown on the next show through M.Open and
-- through a restore from the minimized bar; a menu look setting changed while
-- closed is applied on the next show, also past a show that combat refused; an
-- Edit Mode change while closed repaints the Edit Mode button on the next show,
-- not before; a Gameplay step an undo restores while closed reaches the runtime
-- apply once; a language or accent change an undo brings back while closed prompts
-- for the reload at once, and not again on the next show.
--
-- Plain Lua 5.1, repo root as arg 1.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()

local function Check(condition, message)
    if not condition then error("menu_closed_state_contract_smoke: " .. message, 2) end
    return condition
end

local mw = MenuWorld.Open(root, flavor)
-- The client sends PLAYER_LOGIN once, after this world loaded the addon: its login-once listeners let go.
mw:Fire("PLAYER_LOGIN")
local M, core, widgets = mw.M, mw.core, mw.world.widgets
local Runtime, Preview = M.MenuRuntime, core.UFPreview
local EXPORT = "MSUF_UFPreview_RequestRefresh"
local KEY = "smoke_closed_state"

-- The bridge each core service holds now, seen through its own setter.
local bridges = {}
for name, service in pairs({ history = core.History, apply = core.ApplyService }) do
    local attach = service.AttachUI
    service.AttachUI = function(bridge)
        bridges[name] = bridge
        return attach(bridge)
    end
end
local stored, painted = 1, nil
M.RegisterPage(KEY, { title = "Closed state smoke", build = function(ctx)
    M.AddRefresher(ctx, function() painted = stored end, "smoke")
end })
local function Revision() return tonumber(M._msuf2MenuDataRevision) or 0 end
local function Listeners()
    local names = {}
    for _, frame in ipairs(widgets.frames) do
        local handler = frame.events and next(frame.events) and frame:GetScript("OnEvent")
        local source = handler and debug.getinfo(handler, "S").source or ""
        if source:find("MidnightSimpleUnitFrames_Options", 1, true) then
            for event in pairs(frame.events) do names[#names + 1] = source:match("[^/\\]+$") .. ":" .. event end
        end
    end
    table.sort(names)
    return table.concat(names, ", ")
end
local function Close()
    M.HideSlashMenuAndMinibar(mw.win)
    mw:RunTimers()
    Check(not mw.win:IsShown(), "the menu did not close")
end
-- listeners: what may still listen; the visible minimized bar keeps its combat edge (it hides itself in combat).
local function CheckClosed(state, listeners)
    Check(Runtime:PendingTaskCount() == 0, state .. ": menu tasks still pending: " .. Runtime:PendingTaskCount())
    Check(Listeners() == (listeners or ""), state .. ": Options frames listen while closed: " .. Listeners())
    Check(bridges.apply == nil, state .. ": the ApplyService UI bridge stayed attached")
    local revision = Revision()
    core.History.MarkMenuDataDirty("smoke-probe")
    Check(Revision() == revision, state .. ": the History bridge reached the closed menu")
    Check(core.Optional(EXPORT) == nil, state .. ": the unit preview refresh is still exported")
end

mw:Select(KEY)
M.Refresh()
Check(painted == 1, "the smoke page did not paint")

-- O2: the refresh export exists only while a shown preview listens.
Check(core.Optional(EXPORT) == nil, "the refresh is exported with no listening preview")
local shown = true
local box = { IsShown = function() return shown end }
Preview.RequestRefreshForBox(box, "MSUF2_SMOKE")
Check(core.Optional(EXPORT) == Preview.RequestRefresh, "a listening preview did not export its refresh")
shown = false
core.Optional(EXPORT)("smoke-hidden-box")
Check(core.Optional(EXPORT) == nil and Preview.active == nil, "a hidden preview kept the refresh export")

-- Deferred work queued while open: a page refresh, the health change demo and a shared sample paint.
local steps = 0
local demoFrame = { IsVisible = function() return true end, HookScript = function() end }
local scene = { Frame = function() return demoFrame end,
    StepHealth = function() steps = steps + 1 end, RefreshData = function() steps = steps + 1 end }
Preview.active = { _unitScene = scene, IsShown = function() return false end }
local pending = Runtime:PendingTaskCount()
M.UnitSectionsShared.PlayHealthChangeDemo()
Check(Runtime:PendingTaskCount() == pending + 3, "the health change demo steps are not menu timer tasks")
local sample = { host = { IsVisible = function() return true end }, ui = { scope = "all frames" }, paintPending = function() end }
M.SharedFrameSample.RequestRefresh(sample)
local firstPaint = Check(sample.paintTask and sample.paintTask.active and sample.paintTask, "the shared sample queued no paint task")
M.RequestRefresh(nil, "smoke-open")
Check(Runtime:PendingTaskCount() >= pending + 5, "the open menu queued no page refresh")

Close()
mw:RunTimers()
Check(steps == 0, "a health change demo step ran after the close")
Check(not firstPaint.active, "the shared sample paint outlived the close")
Preview.active = nil
CheckClosed("after close")

-- A write while closed: no task, the data is stale, nothing repaints while hidden.
stored = 2
local revision = Revision()
Check(M.RequestRefresh(nil, "smoke-closed-write") == true, "a closed refresh request was refused")
Check(Runtime:PendingTaskCount() == 0 and Revision() > revision, "a closed refresh request queued work or kept the data fresh")
mw:RunTimers()
Check(painted == 1, "the hidden page repainted")

-- A menu look setting changed while closed is applied on the next show, once.
local refreshAdvanced = M.RefreshAdvancedNavVisibility
local advancedRefreshes = 0
M.RefreshAdvancedNavVisibility = function(...)
    advancedRefreshes = advancedRefreshes + 1
    return refreshAdvanced(...)
end
local general = core.History.EnsureDB().general
general.hideAdvancedMenu = not general.hideAdvancedMenu

Check(M.Open(KEY), "the menu did not reopen")
mw:RunTimers()
Check(painted == 2, "M.Open showed the value written while closed as " .. tostring(painted))
Check(type(bridges.history) == "function" and type(bridges.apply) == "function", "the open menu has no core UI bridge")
Check(advancedRefreshes == 1, "the setting changed while closed was applied " .. advancedRefreshes .. " times on show")
M.SharedFrameSample.RequestRefresh(sample)
Check(sample.paintTask ~= firstPaint and sample.paintTask.active, "the cancelled sample paint refused the next request")
mw:RunTimers()

-- Minimized is closed too; the restore shows a write made meanwhile before the window animation ends.
-- One client frame past the window morph's duration (its driver runs while the window is shown).
local function FinishWindowMorph()
    local driver = mw.win._msuf2WindowLayoutDriver
    local step = driver and driver:GetScript("OnUpdate")
    if step then step(driver, 1) end
end
Check(M.MinimizeSlashMenuWindow(), "the menu did not minimize")
mw:RunTimers()
FinishWindowMorph()
Check(not mw.win:IsShown() and mw.win._msuf2Minimized, "the minimize did not hide the window")
CheckClosed("minimized", "MSUF_Menu2_API.lua:PLAYER_REGEN_DISABLED")
stored = 3
M.RequestRefresh(nil, "smoke-minimized-write")
mw:RunTimers()
Check(painted == 2, "the minimized page repainted")
Check(M.RestoreMinimizedSlashMenu(mw.win), "the menu did not restore")
mw:RunTimers()
Check(painted == 3, "the restore showed the value written while minimized as " .. tostring(painted))
FinishWindowMorph()
Check(mw.win:IsShown() and not mw.win._msuf2Minimized, "the restore did not show the window")
Check(advancedRefreshes == 1, "an unchanged look setting was applied again on show")

-- A new open or a close can arrive while the visible window is still
-- shrinking. The old animation must not hide a reopened page on its last tick.
do
    local motion = M.Theme.ReducedMotionEnabled
    M.Theme.ReducedMotionEnabled = function() return false end
    local frame, bar = mw.win, M.minimizedBar
    local scale, width, height = frame:GetScale(), frame:GetWidth(), frame:GetHeight()
    for _, action in ipairs({ "open", "toggle", "close" }) do
        Check(M.MinimizeSlashMenuWindow(), "cannot start minimizing")
        local driver = frame._msuf2WindowLayoutDriver
        local step = Check(driver and driver:GetScript("OnUpdate"), "no minimize animation")
        step(driver, .016)
        Check(frame:IsShown() and bar:IsShown() and frame:GetAlpha() < 1, "test missed the animation")
        if action == "toggle" then
            M.Toggle(KEY)
        else
            if action == "close" then
                MenuWorld.FireScript(bar.closeButton, "OnClick", "LeftButton")
                Check(not frame:IsShown() and not bar:IsShown() and not driver:GetScript("OnUpdate"), "close kept minimizing")
            end
            Check(M.Open(KEY), "cannot open while minimizing")
        end
        FinishWindowMorph()
        mw:RunTimers()
        Check(frame:IsShown() and not bar:IsShown() and M.activeKey == KEY, action .. " lost the open page")
        Check(not frame._msuf2Minimized and not frame._msuf2PreMinimizeLayout and not frame._msuf2WindowLayoutAnim
            and not driver:GetScript("OnUpdate"), action .. " retained a pending minimize")
        Check(frame:GetScale() == scale and frame:GetAlpha() == 1 and frame:GetWidth() == width and frame:GetHeight() == height,
            action .. " left the page partly scaled or faded")
    end
    M.Theme.ReducedMotionEnabled = motion
end
Close()
CheckClosed("after the second close")

-- An Edit Mode change while closed leaves the hidden toolbar alone; the next show paints the current state.
local toolbar = Check(M.dashboardToolbarEditModeButton, "the window has no Edit Mode toolbar button")
local offText, hiddenPaints, setText = toolbar:GetText(), 0, toolbar.SetText
toolbar.SetText = function(self, ...)
    if not mw.win:IsShown() then hiddenPaints = hiddenPaints + 1 end
    return setText(self, ...)
end
local setEditMode = core.PublicGlobals.MSUF_SetMSUFEditModeDirect
Check(setEditMode(true, "player"), "Edit Mode entry was refused while the menu was closed")
-- The Edit Mode listeners hear the entry one step later.
mw:RunTimers()
Check(core.PublicGlobals.MSUF_IsInEditMode(), "Edit Mode did not start")
Check(hiddenPaints == 0, "the closed menu repainted its Edit Mode button")
Check(M.Open(KEY), "the menu did not reopen during Edit Mode")
Check(toolbar:GetText() ~= offText, "the reopened menu shows the Edit Mode state from before its close")
Check(setEditMode(false), "Edit Mode exit was refused")
mw:RunTimers()
Check(toolbar:GetText() == offText, "the open menu missed the Edit Mode exit")
Close()
CheckClosed("after Edit Mode")

-- A show that combat refuses hides at once; the look changed while closed still applies on the next real show.
general.hideAdvancedMenu = not general.hideAdvancedMenu
widgets:SetCombat(true)
mw.win:Show()
Check(not mw.win:IsShown(), "combat did not refuse the show")
CheckClosed("after a show refused in combat")
widgets:SetCombat(false)
Check(M.Open(KEY), "the menu did not reopen after combat")
Check(advancedRefreshes == 2, "the look changed before a refused show was applied " .. (advancedRefreshes - 1) .. " times")

-- An undo is a user action: a Gameplay step it restores while closed reaches the runtime apply, as when open.
local requestGameplay, gameplayApplies = core.MSUF_RequestGameplayApply, 0
core.MSUF_RequestGameplayApply = function() gameplayApplies = gameplayApplies + 1 end
local combatTimer = core.History.EnsureDB().gameplay.enableCombatTimer
Check(M.CaptureHistory("Combat Timer", "gameplay:Check:Combat Timer", function()
    core.History.EnsureDB().gameplay.enableCombatTimer = not combatTimer
    return true
end), "the open menu recorded no Gameplay step")
Close()
gameplayApplies = 0
Check(core.History.Undo(), "the undo of the Gameplay step was refused while closed")
Check(core.History.EnsureDB().gameplay.enableCombatTimer == combatTimer, "the closed undo did not restore the Gameplay value")
Check(gameplayApplies == 1, "a Gameplay step undone while closed reached the runtime apply " .. gameplayApplies .. " times")
core.MSUF_RequestGameplayApply = requestGameplay
Check(M.Open(KEY), "the menu did not reopen after the Gameplay undo")

-- Switching profiles can restore a unit frame in the same click. Both requests
-- share a reload, even if the unit update lands after the profile receipt.
do
    local unit, profile = "MSUF_RELOAD_RECOMMENDED", "MSUF2_PROFILE_SWITCH_RELOAD"
    local frame = M.ShowReloadPrompt(unit, "Frame")
    Check(frame:IsShown(), "the standalone frame reload is missing")
    local switch = M.ShowReloadPrompt(profile, "Profile")
    Check(switch:IsShown() and not M.IsPromptShown(unit), "reload prompts overlap after a profile switch")
    M.ShowReloadPrompt(unit, "Frame")
    Check(M.IsPromptShown(profile) and not M.IsPromptShown(unit), "a deferred frame update obscures the profile receipt")
    M.HidePrompt(profile)
    M.ShowReloadPrompt(unit, "Frame")
    Check(M.IsPromptShown(unit), "a dismissed prompt swallowed the next frame change")
    M.HidePrompt(unit)
end

-- An undo is a user action: a language or menu accent change it brings back while closed prompts for the reload at once, as when open.
local ACCENT, theme = "MSUF2_ACCENT_RELOAD_REQUIRED", M.Theme
local drawnAccent = theme._menuAccentApplied
Check(M.SetGeneralValue("menuAccent", "ember"), "the accent change was refused")
local localePrompts, showPrompt = 0, M.ShowPrompt
M.ShowPrompt = function(key, ...)
    if key == "MSUF2_LOCALE_RELOAD_REQUIRED" then localePrompts = localePrompts + 1 end
    return showPrompt(key, ...)
end
Check(M.SetGeneralValue("menuLocale", "deDE") and localePrompts == 1, "the open menu did not prompt for a language change")
Check(M.SetGeneralValue("menuLocale", "auto") and localePrompts == 1, "the change back to the client language prompted")
Close()
Check(core.History.Undo(), "the undo of the language change was refused while closed")
Check(localePrompts == 2, "a language change restored while closed did not prompt at once")
-- As after a reload with the accent: undoing it leaves the menu drawn in a color that is no longer saved.
theme._menuAccentApplied = theme.MenuAccentSignature(core.History.EnsureDB().general)
Check(core.History.Undo() and core.History.EnsureDB().general.menuLocale ~= "deDE" and not M.IsPromptShown(ACCENT),
    "the undo of the language prompted for the accent")
Check(core.History.Undo() and M.IsPromptShown(ACCENT), "a menu accent restored while closed did not prompt at once")
M.HidePrompt(ACCENT)
theme._menuAccentApplied = drawnAccent
Check(M.Open(KEY), "the menu did not reopen after the language undo")
-- Last check: the undo queued a full class power apply that this world cannot run, so no timer runs after it.
Check(localePrompts == 2, "the reopened menu prompted again for a language change it already prompted for")
Check(not M.IsPromptShown(ACCENT), "the reopened menu prompted again for the accent")
print("menu_closed_state_contract_smoke " .. flavor .. ": closed tasks, listeners, bridges, preview export, hidden write "
    .. "via open and restore, deferred demo and sample cancel, look resync (also past a show refused in combat), "
    .. "Edit Mode toolbar, Gameplay apply, language and accent prompt on a closed undo passed")
