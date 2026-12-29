-- menu_history_follow_up_smoke.lua <repoRoot> [flavor]
--
-- What Undo and Redo leave alone and what they carry along, against the real menu and core.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local mw = MW.Open(root, flavor, { keepFlush = true, beforeCore = function(world)
    MW.InstallNativeUnitInputs(world)
    local env = world.env
    env.C_EncodingUtil = codec.New()
    env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel }, { __index = env.Enum })
end })
mw:Fire("PLAYER_LOGIN")
local M, env, core = mw.M, mw.env, mw.core
env.UnitPower, env.UnitPowerMax = function() return 50 end, function() return 100 end
assert(M.Open("opt_misc") ~= false, "the menu did not open")
mw:RunTimers()

local QUIET = { preview = false, applyAll = false, notify = false }
local function General() return env.MSUF_DB.general end
local function Set(key, value, opts)
    M.SetGeneralValue(key, value, "smoke:" .. key, opts or QUIET)
    mw:RunTimers()
end
local function Step(name)
    assert(M[name](), name .. " refused")
    mw:RunTimers()
end
local function Fresh()
    M.ClearHistory()
    mw:RunTimers()
end
local function Reset(page)
    assert(M.ResetPageToDefaults(page), "the page reset was refused: " .. page)
    mw:RunTimers()
end

-- The shipped factory omits Gameplay. A page reset must restore the whole fresh profile section in one history step.
do
    local g = core.MSUF_EnsureGameplayDefaults()
    local fresh = M.DeepCopy(g)
    assert(fresh.enablePlayerTotems == true and fresh.combatTimerClickThrough == true, "unexpected fresh Gameplay switches")
    assert(fresh.crosshairThickness == 2 and fresh.playerTotemsIconSize == 24, "unexpected fresh Gameplay sizes")
    assert(fresh.cooldownIcons == false and fresh.combatOffsetY == -200, "unexpected fresh Gameplay defaults")
    local function Changes(expected)
        local changes = assert(core.ProfileWorkbench.Changes())
        local first = changes[1]
        assert(#changes == expected, "expected " .. expected .. " changes, got " .. #changes
            .. (first and " starting with " .. table.concat(first.path, ".") .. " = " .. tostring(first.effective) or ""))
        for _, change in ipairs(changes) do
            local path = change.path
            assert(path[1] == "gameplay" and change.default == core.ProfileFields.Read({ gameplay = fresh }, path)
                and change.effective == core.ProfileFields.Read(env.MSUF_DB, path), "unexpected change: " .. table.concat(path, "."))
        end
    end
    Changes(0)
    -- Older page resets saved a current profile without the shell's cooldown switch.
    g.cooldownIcons = nil
    assert(core.MSUF_EnsureGameplayDefaults().cooldownIcons == false, "an older Gameplay reset left the cooldown default missing")
    Changes(0)
    g.cooldownIcons = true
    assert(core.MSUF_EnsureGameplayDefaults().cooldownIcons == true, "an explicit cooldown override was lost")
    Changes(1)
    g.cooldownIcons = false
    g.enablePlayerTotems, g.combatTimerClickThrough = false, false
    g.crosshairThickness, g.playerTotemsIconSize, g.combatOffsetY = 5, 32, -137
    g.combatTimerColor[1] = 0.25
    local edited = M.DeepCopy(g)
    assert(core.ProfileFields.Equal(core.MSUF_EnsureGameplayDefaults(), edited), "default fill overwrote saved Gameplay values")
    assert(mw:Select("gameplay"))
    for _, section in pairs(M.cache.gameplay.sections) do
        local entry = section._msuf2CollapsibleEntry
        if entry and not entry.open then
            entry.SetOpenImmediate(true)
            M.Widgets.EnsureSectionContent(section)
        end
    end
    Fresh()
    local function Check(key, expected)
        local _, control = M.RuntimeControlCatalog.FindBySettingKey("gameplay." .. key, "gameplay")
        assert(control, "missing Gameplay control " .. key)
        local shown
        if type(expected) == "boolean" then shown = control:GetChecked() else shown = control:GetValue() end
        assert(shown == expected, key .. " shows " .. tostring(shown) .. " instead of " .. tostring(expected))
        assert(env.MSUF_DB.gameplay[key] == expected, key .. " stored the wrong value")
    end
    local function CheckPage(expected, count)
        Changes(count)
        assert(core.ProfileFields.Equal(env.MSUF_DB.gameplay, expected), "Gameplay does not match the saved snapshot")
        Check("enablePlayerTotems", expected.enablePlayerTotems)
        Check("combatTimerClickThrough", expected.combatTimerClickThrough)
        Check("crosshairThickness", expected.crosshairThickness)
        Check("playerTotemsIconSize", expected.playerTotemsIconSize)
        Check("combatOffsetY", expected.combatOffsetY)
    end
    CheckPage(edited, 6)
    Reset("gameplay")
    CheckPage(fresh, 0)
    local owner = M.Theme.Button(M.frame, "Choices", 120, 24)
    owner:SetPoint("CENTER", M.frame, "CENTER")
    local function Restore(name)
        local original = env.GameTooltip
        local tip = env.CreateFrame("GameTooltip", nil, env.UIParent)
        function tip:SetOwner(frame) self.owner = frame end
        function tip:GetOwner() return self.owner end
        function tip:IsOwned(frame) return self.owner == frame end
        function tip:SetText() end
        function tip:AddLine() end
        tip:Hide()
        env.GameTooltip = tip
        local choices = { "a", { value = "b", text = "B", disabled = true, tooltip = "Unavailable" } }
        assert(M.Widgets.OpenDropdown(owner, choices, "a", function() error("unexpected pick") end))
        assert(M.Widgets.IsDropdownOpen(owner), "the test dropdown did not open")
        local row
        for _, widget in ipairs(mw.world.widgets.frames) do
            if widget._msuf2Owner == owner and widget._msuf2Value == "b" then row = widget break end
        end
        MW.FireScript(assert(row), "OnEnter")
        assert(tip:IsOwned(row) and tip:IsShown(), "the disabled row did not show its help")
        if name == "Undo" then
            assert(not M.Redo() and M.Widgets.IsDropdownOpen(owner), "a refused Redo closed the dropdown")
            tip:SetOwner(M.frame)
            tip:Show()
        end
        Step(name)
        assert(not M.Widgets.IsDropdownOpen(owner), name .. " left the old choices open")
        if name == "Undo" then
            assert(tip:IsShown() and tip:IsOwned(M.frame), "Undo hid another owner's tooltip")
        else
            assert(not tip:IsShown(), "Redo left the disabled row's tooltip visible")
        end
        tip:Hide()
        env.GameTooltip = original
    end
    Restore("Undo")
    CheckPage(edited, 6)
    Restore("Redo")
    owner:Hide()
    CheckPage(fresh, 0)
    assert(mw:Select("opt_misc"))
end

-- The reset question names every section whose settings the reset puts back, and no other.
for _, page in ipairs({ "opt_misc", "gameplay" }) do
    assert(mw:Select(page))
    mw:RunTimers()
    local sections, rows, named = M.cache[page].sections, {}, {}
    for _, section in pairs(sections) do M.Widgets.EnsureSectionContent(section) end
    for _, record in ipairs(M.RuntimeControlCatalog.GetRecords()) do
        local root, key = tostring(record.pageKey == page and record.settingKey):match("^(%w+)%.(%w+)$")
        if root then
            local section = M.RuntimeControlCatalog.Get(record.controlId).widget
            while not section._msuf2SectionId do section = section:GetParent() end
            rows[#rows + 1], named[section._msuf2SearchTitle] = { root, key }, true
            env.MSUF_DB[root][key] = "edited"
        end
    end
    local question = M.BuildPageResetWarning(page)
    Reset(page)
    for _, row in ipairs(rows) do
        assert(env.MSUF_DB[row[1]][row[2]] ~= "edited", "the reset of " .. page .. " left " .. row[2])
    end
    for _, section in pairs(sections) do
        local title = section._msuf2SearchTitle
        assert((question:find(M.Tr(title), 1, true) ~= nil) == (named[title] == true),
            "the reset question of " .. page .. (named[title] and " leaves out " or " names ") .. title .. ": " .. question)
    end
end
assert(M.BuildPageResetWarning("modules"):find("This resets MSUF Style for the active profile.", 1, true),
    "the reset question of Modules names more than MSUF Style")
assert(mw:Select("opt_misc"))

-- A held slider or an open color picker owns the cursor: Undo and Redo wait for its commit, so each step keeps its own change.
do
    Fresh()
    Set("reduceMotion", true)
    Set("reduceMotion", false)
    Step("Undo")
    assert(M.BeginHistoryTransaction("Drag", "menu:drag", "general"), "history refused the drag")
    General().muteMenuSounds = "drag"
    for _, name in ipairs({ "Undo", "Redo" }) do
        assert(not M[name](), name .. " ran while a slider was held")
        assert(General().reduceMotion == true, name .. " while a slider was held changed the step before it")
    end
    M.CommitHistoryTransaction()
    Step("Undo")
    assert(General().muteMenuSounds ~= "drag" and General().reduceMotion == true, "Undo took more or less than the drag back")
end

-- The mouseover highlight keeps its own copy of its settings: Undo, Redo and the page reset refresh it like an edit does.
do
    local drawn
    local public = core.PublicGlobals
    local Refresh = public.MSUF_RefreshMouseoverHighlight
    public.MSUF_RefreshMouseoverHighlight = function(...)
        drawn = tostring(General().highlightEnabled) .. General().highlightThickness
        return Refresh(...)
    end
    local function Drawn(what, enabled)
        assert(General().highlightEnabled == enabled, what .. " missed the mouseover switch")
        assert(drawn == tostring(enabled) .. General().highlightThickness, what .. " left the old mouseover highlight")
    end
    Fresh()
    Set("highlightEnabled", false, { preview = false, applyAll = false, mouseoverHighlight = true })
    Drawn("The switch", false)
    Step("Undo")
    Drawn("Undo", true)
    Step("Redo")
    Drawn("Redo", false)
    drawn = nil
    Reset("opt_misc")
    Drawn("The page reset", true)
end

-- A look can bring its own font. The followers (nameplates, class resource) copy it, so Undo and Redo hand it on again.
do
    local heard
    local ApplyFonts, Stage = core.SuiteLink.ApplyFonts, M.Looks.Stage
    core.SuiteLink.ApplyFonts = function(...)
        heard = tostring(General().fontKey) .. tostring(env.MSUF_DB.shortenNames)
        return ApplyFonts(...)
    end
    core.MSUF_ApplyGameplayVisuals = function() return true end -- The world has no totem frame.
    local function Follow(what, change)
        M.Looks.Stage = function()
            local look = M.DeepCopy(env.MSUF_DB)
            change(look)
            return look
        end
        Fresh()
        assert(M.Looks.Apply("wayfarer", "units"), "the look was not applied")
        mw:RunTimers()
        for _, name in ipairs({ "Undo", "Redo" }) do
            heard = nil
            Step(name)
            assert(heard == tostring(General().fontKey) .. tostring(env.MSUF_DB.shortenNames),
                name .. " of a look left " .. what .. " in the followers")
        end
    end
    Follow("its font", function(look) look.general.fontKey = "Friz Quadrata TT" end)
    Follow("its name length", function(look) look.shortenNames = not look.shortenNames end)
    M.Looks.Stage = Stage
end

-- The focus interrupt icon hides the focus castbar while it shows: Undo and Redo of a Focus reset switch both, and readiness.
do
    local castbars = core.Castbars
    local bar = castbars.Frames.focus or env.CreateFrame("Frame", nil, env.UIParent)
    castbars.Frames.focus = bar
    local ready, forces, refreshes = nil, 0, 0
    local ForceUpdate = castbars.FocusDriver.FocusKickDriver_ForceUpdate
    local events
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame:GetName() == "MSUF_InterruptReady_EventFrame" then events = frame break end
    end
    local unregister = events.UnregisterAllEvents
    castbars.FocusDriver.FocusKickDriver_ForceUpdate = function(...)
        forces = forces + 1
        return ForceUpdate(...)
    end
    events.UnregisterAllEvents = function(...)
        refreshes = refreshes + 1
        ready = General().enableFocusKickIcon == true
        return unregister(...)
    end
    local function Follows(what, icon)
        assert((General().enableFocusKickIcon == true) == icon, what .. " missed the focus interrupt icon")
        assert((bar._msufFocusKickSuppressed == true) == icon, what .. " left the focus castbar " .. (icon and "beside the icon" or "hidden"))
    end
    local function Once(name)
        forces, refreshes, ready = 0, 0, nil
        Step(name)
        assert(forces == 1 and refreshes == 1, name .. " refreshed the focus driver/readiness " .. forces .. "/" .. refreshes .. " times")
    end
    local function Back(name, icon)
        Once(name)
        Follows(name .. " of the Focus reset", icon)
        assert(ready == icon, name .. " of the Focus reset left the interrupt readiness as it was")
    end
    assert(General().enableFocusKickIcon ~= true and General().focusKickShowCastbar ~= true, "the focus interrupt icon is no default")
    Fresh()
    M.CaptureHistory("Focus interrupt tracker", "opt_castbar:toggle:enableFocusKickIcon", function()
        M.GlobalPage.SetG("enableFocusKickIcon", true, "smoke", { castbar = true, preview = true })
        M.GlobalPage.FocusKickToggled(true)
    end, "general")
    mw:RunTimers()
    Follows("The switch", true)
    Once("Undo")
    Follows("Undo of the castbar switch", false)
    Once("Redo")
    Follows("Redo of the castbar switch", true)
    local setPreviewEnabled = core.Require("MSUF_FocusKick_SetPreviewEnabled", "focus kick history test")
    setPreviewEnabled(true)
    mw:RunTimers()
    local preview
    for _, candidate in ipairs(mw.world.widgets.frames) do
        if candidate.GetName and candidate:GetName() == "MSUF_FocusKickPreviewFrame" then preview = candidate break end
    end
    assert(preview, "the focus-kick preview frame was not created")
    local parent = preview:GetParent()
    local parentX, parentY = parent:GetCenter()
    local initialX, initialY = General().focusKickIconOffsetX, General().focusKickIconOffsetY
    preview.GetCenter = function() return parentX + 41, parentY - 23 end
    Fresh()
    preview:GetScript("OnDragStart")(preview)
    preview:GetScript("OnDragStop")(preview)
    assert(General().focusKickIconOffsetX == 41 and General().focusKickIconOffsetY == -23,
        "dragging the focus-kick preview did not save its position")
    Step("Undo")
    assert(General().focusKickIconOffsetX == initialX and General().focusKickIconOffsetY == initialY,
        "Undo did not restore the focus-kick preview position")
    Step("Redo")
    assert(General().focusKickIconOffsetX == 41 and General().focusKickIconOffsetY == -23,
        "Redo did not restore the moved focus-kick preview position")
    setPreviewEnabled(true)
    mw:RunTimers()
    Fresh()
    local oldFocus, oldCtrl, oldShift = env.GetCurrentKeyBoardFocus, env.IsControlKeyDown, env.IsShiftKeyDown
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
    preview:GetScript("OnMouseDown")(preview, "LeftButton")
    preview:GetScript("OnKeyDown")(preview, "RIGHT")
    assert(General().focusKickIconOffsetX == 42, "nudge did not save the focus-kick preview position")
    Step("Undo")
    assert(General().focusKickIconOffsetX == 41, "Undo did not restore the focus-kick preview nudge")
    Step("Redo")
    assert(General().focusKickIconOffsetX == 42, "Redo did not restore the focus-kick preview nudge")
    local icon = castbars.Frames.Get("focusKick")
    local function Drag(frame, x, y)
        local getCenter = frame.GetCenter
        frame.GetCenter = function() return parentX + x, parentY + y end
        frame:GetScript("OnDragStart")(frame)
        frame:GetScript("OnDragStop")(frame)
        frame.GetCenter = getCenter
    end
    local function At(what, x, y)
        local g = General()
        assert(g.focusKickIconOffsetX == x and g.focusKickIconOffsetY == y,
            ("%s: saved (%s,%s), expected (%d,%d)"):format(what, tostring(g.focusKickIconOffsetX), tostring(g.focusKickIconOffsetY), x, y))
    end
    -- The icon and its preview, the arrow keys and the sliders share one place rule: no step jumps back from a far drop.
    local function NudgeAfterDrag(x, y, key, expectedX, expectedY)
        setPreviewEnabled(false)
        Drag(icon, x, y)
        setPreviewEnabled(true)
        Fresh()
        preview:GetScript("OnKeyDown")(preview, key)
        assert(General().focusKickIconOffsetX == x and General().focusKickIconOffsetY == y, "unselected preview moved after drag")
        preview:GetScript("OnMouseDown")(preview, "LeftButton")
        preview:GetScript("OnKeyDown")(preview, key)
        local g = General()
        assert(g.focusKickIconOffsetX == expectedX and g.focusKickIconOffsetY == expectedY,
            ("%s from (%d,%d) saved (%d,%d)"):format(key, x, y, g.focusKickIconOffsetX, g.focusKickIconOffsetY))
    end
    NudgeAfterDrag(650, 0, "UP", 650, 1)
    NudgeAfterDrag(-620, 0, "DOWN", -620, -1)
    NudgeAfterDrag(0, 515, "RIGHT", 1, 515)
    NudgeAfterDrag(0, -515, "LEFT", -1, -515)
    NudgeAfterDrag(700, 0, "RIGHT", 701, 0)
    NudgeAfterDrag(-700, 0, "RIGHT", -699, 0)
    NudgeAfterDrag(0, 640, "UP", 0, 641)
    -- The right edge of a 5120 wide UI, and the top edge seen from an anchor below the screen centre.
    NudgeAfterDrag(2400, 0, "RIGHT", 2401, 0)
    NudgeAfterDrag(0, 1300, "UP", 0, 1301)
    local limit = core.Gameplay.OFFSET_LIMIT
    NudgeAfterDrag(limit, limit, "RIGHT", limit, limit)
    NudgeAfterDrag(limit, limit, "UP", limit, limit)
    for name, frame in pairs({ icon = icon, preview = preview }) do
        Drag(frame, 5, 5)
        Fresh()
        Drag(frame, 700, -640)
        At("the dragged " .. name, 700, -640)
        Step("Undo")
        At("Undo of the dragged " .. name, 5, 5)
        Step("Redo")
        At("Redo of the dragged " .. name, 700, -640)
        Drag(frame, 2 * limit, -2 * limit)
        At("the " .. name .. " dropped too far away", limit, -limit)
    end
    -- The icon can be dragged in combat; the history is closed then and must neither record nor complain.
    Drag(icon, 5, 5)
    Fresh()
    local complaints = 0
    local combatMessage = core.PublicGlobals.MSUF_ShowConfigCombatLockMessage
    core.PublicGlobals.MSUF_ShowConfigCombatLockMessage = function() complaints = complaints + 1 end
    mw.world:EnterCombat()
    Drag(icon, 650, 20)
    mw.world:LeaveCombat()
    core.PublicGlobals.MSUF_ShowConfigCombatLockMessage = combatMessage
    At("the icon dragged in combat", 650, 20)
    assert(complaints == 0, "dragging the icon in combat was refused")
    env.GetCurrentKeyBoardFocus, env.IsControlKeyDown, env.IsShiftKeyDown = oldFocus, oldCtrl, oldShift
    -- The icon and its preview take a shape or width from Undo and Redo as they do from the page that changed it.
    local function Shaped(frame)
        return frame.icon.masks ~= nil and #frame.icon.masks > 0
    end
    for key, case in pairs({
        focusKickIconShape = { "RECTANGLE", "CIRCLE", Shaped, [false] = false, [true] = true },
        focusKickIconWidth = { 40, 77, function(frame) return frame:GetWidth() end, [false] = 40, [true] = 77 },
    }) do
        local function Paints(what, changed)
            assert(General()[key] == case[changed and 2 or 1], what .. " did not restore " .. key)
            for name, frame in pairs({ icon = icon, preview = preview }) do
                local seen = case[3](frame)
                assert(seen == case[changed], what .. " left " .. key .. " of the " .. name .. " at " .. tostring(seen))
            end
        end
        Set(key, case[1])
        castbars.FocusKick.UpdateFocusKickIconOptions()
        Fresh()
        Set(key, case[2])
        castbars.FocusKick.UpdateFocusKickIconOptions()
        mw:RunTimers()
        Paints("The page", true)
        for _, name in ipairs({ "Undo", "Redo" }) do
            Once(name)
            Paints(name, name == "Redo")
        end
    end
    setPreviewEnabled(false)
    Fresh()
    Reset("uf_focus")
    Follows("The Focus reset", false)
    Back("Undo", true)
    Back("Redo", false)
    Back("Undo", true)
    M.CaptureHistory("Show castbar", "uf_focus:toggle:focusKickShowCastbar", function()
        General().focusKickShowCastbar = true
        M.GlobalPage.FocusKickCastbarChanged()
    end, "general")
    mw:RunTimers()
    assert(not bar._msufFocusKickSuppressed, "the switch did not show the focus castbar beside the icon")
    Once("Undo")
    Follows("Undo of Show castbar", true)
    Once("Redo")
    Reset("uf_focus")
    for _, name in ipairs({ "Undo", "Redo" }) do
        Once(name)
        local on = name == "Undo"
        assert((General().enableFocusKickIcon == true) == on and (General().focusKickShowCastbar == true) == on,
            name .. " did not restore both Focus switches")
        assert(not bar._msufFocusKickSuppressed and ready == on, name .. " left the focus castbar or readiness out of sync")
    end
    M.CaptureHistory("Hide focus castbar", "uf_focus:toggle:enableFocusKickIcon", function()
        General().castbarFocusBackend, General().enableFocusKickIcon = "HIDE", true
        M.GlobalPage.FocusKickToggled(true)
    end, "general")
    mw:RunTimers()
    Once("Undo")
    Once("Redo")
    castbars.FocusDriver.FocusKickDriver_ForceUpdate = ForceUpdate
    events.UnregisterAllEvents = unregister
end

-- With every timer bar off nothing listens for their settings: Undo and Redo that bring the only one back start it.
do
    local bars = core.TimerBars
    local id = bars.Order[1]
    local function Switch(on)
        M.CaptureHistory("Show this timer", "opt_castbar:toggle:timer", function() bars.Set(id, "enabled", on) end, "general")
        mw:RunTimers()
    end
    local function Runs(what, on)
        assert(bars.Get(id, "enabled") == on, what .. " missed the timer bar")
        assert((bars.States[id].enabled == true) == on, what .. " left the timer bar " .. (on and "off" or "running"))
    end
    assert(bars.IsAvailable(id) and not bars.GetEnabled(), "a timer bar is on by default")
    Fresh()
    Switch(true)
    Switch(false)
    for _, step in ipairs({ { "Undo", true }, { "Undo", false }, { "Redo", true }, { "Redo", false } }) do
        Step(step[1])
        Runs(step[1], step[2])
    end
end

-- The module switch and the place of the minimap button are written outside history: no step takes them along.
do
    local switch
    local ModuleSwitchAt = M.Widgets.ModuleSwitchAt
    M.Widgets.ModuleSwitchAt = function(...)
        switch = ModuleSwitchAt(...)
        return switch
    end
    Fresh()
    local motion = General().reduceMotion
    Set("reduceMotion", not motion)
    M.SelectPage("looks_groups")
    mw:RunTimers()
    switch:SetChecked(false)
    switch:GetScript("OnClick")(switch)
    General().minimapIconDB.minimapPos = 42
    mw:RunTimers()
    assert(core.Lifecycle.SystemWantedOff("groupframes"), "the module switch did not turn Group Frames off")
    local function Kept(what)
        assert(General().groupFramesOff == true, what .. " turned Group Frames back on")
        assert(General().minimapIconDB.minimapPos == 42, what .. " moved the minimap button")
    end
    Step("Undo")
    assert(General().reduceMotion == motion, "Undo missed its own step")
    Kept("Undo")
    Step("Redo")
    assert(General().reduceMotion == not motion, "Redo missed its own step")
    Kept("Redo")
    Set("showMinimapIcon", false)
    Step("Undo")
    assert(General().showMinimapIcon ~= false, "Undo no longer brings the minimap button back")
    Kept("Undo of the next step")
    -- Also when minimapIconDB starts absent before the first drag: Undo keeps the new position without wiping the table.
    General().minimapIconDB = nil
    Fresh()
    local motion2 = General().reduceMotion
    Set("reduceMotion", not motion2)
    General().minimapIconDB = { minimapPos = 135 }
    Step("Undo")
    assert(General().reduceMotion == motion2, "Undo missed its step after a fresh minimap drag")
    assert(type(General().minimapIconDB) == "table" and General().minimapIconDB.minimapPos == 135,
        "Undo wiped minimapPos when minimapIconDB started absent")
end

-- Above or below the cooldown row every frame that follows it stands on the Player and Target height: Undo and Redo move all of them.
if core.Client.HostsCooldownManager then
    local UF, db = core.UF, env.MSUF_DB
    local row = env.CreateFrame("Frame", "EssentialCooldownViewer", env.UIParent)
    row:SetSize(300, 40)
    row:SetPoint("CENTER")
    env.EssentialCooldownViewer = row
    db.general.anchorToCooldown, db.general.cooldownAnchorPosition = true, "TOP"
    for _, unit in ipairs({ "player", "target" }) do
        db[unit].height, db[unit].anchorFrameName, db[unit].anchorToUnitframe = 40, nil, "GLOBAL"
    end
    assert(UF.Factory.ForceReanchor() ~= false, "the frames were not placed")
    Fresh()
    local function Target()
        local _, _, _, _, y = UF.GetFrame("target"):GetPoint()
        return y
    end
    local before, player = Target(), UF.GetFrame("player")
    local place, writes = player.SetPoint, 0
    player.SetPoint = function(...) writes = writes + 1 return place(...) end
    M.UnitFrameSize.Write({ key = "player" }, "h", 160)
    -- Combat may start before the queued apply runs: the resized frame already stands where that apply leaves it.
    local immediate = Target()
    mw:RunTimers()
    player.SetPoint = place
    local after = Target()
    assert(after ~= before, "the Player height did not move the Target frame")
    assert(immediate == after, "the row stayed behind the live Player height until the queued apply")
    assert(writes == 1, "one Player height placed the Player frame " .. writes .. " times")
    Step("Undo")
    assert(Target() == before, "Undo of the Player height left the Target frame at " .. Target() .. " instead of " .. before)
    Step("Redo")
    assert(Target() == after, "Redo of the Player height left the Target frame behind")
    -- The Copy window writes a height without the size field.
    db.focus.height = 90
    M.UnitPage.CopyUnitSettings("focus", "player", { layout = true })
    mw:RunTimers()
    assert(Target() ~= after and db.player.height == 90, "a copied Player height left the Target frame at " .. Target())
end

print("menu_history_follow_up_smoke (" .. flavor .. "): ok")
