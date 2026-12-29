-- Pin: the first visit to Player > Class resource offers the class bar quick setup once, and never again.
-- The offer comes from MaybeOfferQuickSetup (Tools/MSUF_Menu2_Tools_ClassPowerQuickSetup.lua), which the editor calls when the part opens
-- (EditorPilot.PartOpened). Pinned: no offer on other parts, one offer per session even while unanswered, the once-only flag set by
-- an answer (and no setting written by declining), no second offer after reselecting or reopening, no offer when the flag is
-- already saved, and one new offer after MSUF_QuickSetup_ResetFirstRun. The setup saves the width of the Essential Cooldowns only on a
-- client that hosts the Cooldown Manager.
-- The result window's Undo restores only the profile the setup ran on, outside combat and as an undo step of its own.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local OFFER = "MSUF2_CLASSPOWER_QUICK_OFFER"

local function Boot(flagged)
    local mw = World.Open(root, client, { beforeCore = World.InstallNativeUnitInputs,
        nativeButtonLifecycle = true, clientScriptBindings = true, tocMetadata = true })
    local prompts = {}
    function mw.M.ShowPrompt(key, options) prompts[#prompts + 1] = { key = key, options = options } end
    local general = mw.env.MSUF_DB.general
    if flagged then general.quickSetupClassBarOffered = true end
    return mw, prompts, general
end
local function Offers(prompts)
    local count = 0
    for _, prompt in ipairs(prompts) do if prompt.key == OFFER then count = count + 1 end end
    return count
end
local function OpenPlayerEditor(mw)
    local M = mw.M
    assert(M.Open("uf_player"))
    mw:RunTimers()
    local ui = assert(M.cache.uf_editor.editorUI)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    return ui
end
local function Show(mw, ui, part)
    assert(ui.partByKey[part], "missing part " .. part)
    ui:SelectPart(part, true)
    mw:RunTimers()
end
local function Plain(value, depth)
    if type(value) ~= "table" then return tostring(value) end
    if depth > 6 then return "<deep>" end
    local items = {}
    for key, item in pairs(value) do items[#items + 1] = tostring(key) .. "=" .. Plain(item, depth + 1) end
    table.sort(items)
    return "{" .. table.concat(items, ",") .. "}"
end

-- A fresh profile: no offer elsewhere, one offer on Class resource, none again.
do
    local mw, prompts, general = Boot(false)
    local M, db = mw.M, mw.env.MSUF_DB
    assert(general.quickSetupClassBarOffered == nil, "a fresh profile starts with the offer already marked")
    local ui = OpenPlayerEditor(mw)
    Show(mw, ui, "Power")
    assert(Offers(prompts) == 0, "the offer appeared on a part other than Class resource")

    Show(mw, ui, "Class resource")
    assert(Offers(prompts) == 1, "opening Class resource made " .. Offers(prompts) .. " offers, expected 1")
    local offer = prompts[#prompts]
    assert(type(offer.options.onAccept) == "function" and type(offer.options.onCancel) == "function", "the offer lacks its two answers")
    assert(general.quickSetupClassBarOffered == nil, "the offer set its flag before it was answered")

    Show(mw, ui, "Power")
    Show(mw, ui, "Class resource")
    assert(Offers(prompts) == 1, "an unanswered offer came back when the part was reselected")

    -- Declining marks the offer as made and writes nothing else.
    local before = Plain({ bars = db.bars, player = db.player }, 0)
    local undo = #M.historyUndo
    offer.options.onCancel()
    mw:RunTimers()
    assert(general.quickSetupClassBarOffered == true, "declining did not set the once-only flag")
    assert(Plain({ bars = db.bars, player = db.player }, 0) == before, "declining the offer changed a bars or player setting")
    assert(#M.historyUndo == undo, "declining the offer recorded an undo step")

    Show(mw, ui, "Power")
    Show(mw, ui, "Class resource")
    assert(M.Open("home") and M.Open("uf_player"))
    mw:RunTimers()
    Show(mw, M.cache.uf_editor.editorUI, "Class resource")
    assert(Offers(prompts) == 1, "the offer came back after it was answered")

    -- The reset hook (the first-run reset command) re-arms exactly one new offer.
    local reset = assert(mw.core.PublicGlobals.MSUF_QuickSetup_ResetFirstRun, "missing MSUF_QuickSetup_ResetFirstRun")
    reset()
    assert(general.quickSetupClassBarOffered == nil, "the reset hook kept the once-only flag")
    Show(mw, ui, "Power")
    Show(mw, ui, "Class resource")
    assert(Offers(prompts) == 2, "the reset hook did not bring the offer back once")
    Show(mw, ui, "Power")
    Show(mw, ui, "Class resource")
    assert(Offers(prompts) == 2, "the offer repeated after the reset")
end

-- A profile that already carries the flag is never offered.
do
    local mw, prompts = Boot(true)
    local ui = OpenPlayerEditor(mw)
    Show(mw, ui, "Class resource")
    Show(mw, ui, "Power")
    Show(mw, ui, "Class resource")
    assert(Offers(prompts) == 0, "a profile that already answered the offer was offered again")
end

-- A disabled class bar must be applied before the setup chooses the layout and result.
do
    local mw = World.Open(root, client, { keepFlush = true, beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.UnitClass = function() return "Rogue", "ROGUE", 4 end
        env.UnitPowerType = function() return 3, "ENERGY" end
        local create = env.CreateFrame
        env.CreateFrame = function(kind, name, ...)
            local frame = create(kind, name, ...)
            if name == "MSUF_ClassPowerContainer" then env[name] = frame end
            return frame
        end
    end, nativeButtonLifecycle = true, clientScriptBindings = true, tocMetadata = true })
    local core, env, result = mw.core, mw.env
    local viewer = env.CreateFrame("Frame", "EssentialCooldownViewer", env.UIParent)
    viewer:SetSize(300, 40)
    viewer:SetPoint("CENTER")
    viewer:Show()
    env.EssentialCooldownViewer = viewer
    local player = env.CreateFrame("Button", "MSUF_player", env.UIParent)
    player:SetSize(275, 40)
    player:SetPoint("CENTER")
    player:Show()
    core.UF.frames.player = player
    env.MSUF_UFCore_NotifyConfigChanged = function() return true end
    function mw.M.ShowPrompt(key, options)
        if key == "MSUF2_CLASSPOWER_QUICK_RESULT" then result = options.text end
    end
    env.MSUF_DB.bars.showClassPower = false
    core.PublicGlobals.MSUF_ClassPower_Apply({ full = true, cdm = true })
    mw:RunTimers()
    assert(not (env.MSUF_ClassPowerContainer and env.MSUF_ClassPowerContainer:IsShown()))
    core.PublicGlobals.MSUF2_ClassPowerQuickSetup()
    assert(result:find("Class Power is now positioned", 1, true), "quick setup read the old class bar visibility")
    assert(env.MSUF_DB.player.detachedPowerBarAnchorToClassPower == true, "setup detached player power from the class bar")
    local manager, bars = core.Client.HostsCooldownManager == true, env.MSUF_DB.bars
    assert(manager == (client == "Mainline" or client == "Forever"))
    assert(bars.classPowerWidthMode == (manager and "cooldown" or "player")
        and bars.detachedPowerBarWidthMode == (manager and "cooldown" or "manual"),
        "setup saved the width modes " .. tostring(bars.classPowerWidthMode) .. " and " .. tostring(bars.detachedPowerBarWidthMode))
end

-- The result window stays open over a closed menu, a fight and a profile switch.
do
    local mw = World.Open(root, client, { beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        world.env.UnitGUID = function() return "Player-1-1" end
    end, nativeButtonLifecycle = true, clientScriptBindings = true, tocMetadata = true })
    local M, env = mw.M, mw.env
    local RESULT = "MSUF2_CLASSPOWER_QUICK_RESULT"
    local setup = assert(mw.core.PublicGlobals.MSUF2_ClassPowerQuickSetup, "missing MSUF2_ClassPowerQuickSetup")
    local switch = assert(mw.core.Require("MSUF_SwitchProfile", "test"))
    local function Saved()
        local db = M.EnsureDB()
        return Plain({ bars = db.bars, player = db.player }, 0)
    end
    local function Steps() return M.GetHistoryState().undoCount end
    local function Setup()
        setup()
        mw:RunTimers()
        assert(M.IsPromptShown(RESULT), "the quick setup did not show its result")
        for _, frame in ipairs(mw.world.widgets.frames) do
            if frame._msufPromptButtons and frame:IsShown() then return frame._msufPromptButtons[1], frame._msufPromptButtons[2] end
        end
    end
    local function Click(button)
        button:Click("LeftButton")
        mw:RunTimers()
    end
    local own = assert(env.MSUF_ActiveProfile)
    env.MSUF_GlobalDB.profiles.Second = M.DeepCopy(M.EnsureDB())
    assert(switch("Second"))
    mw:RunTimers()
    local db = M.EnsureDB()
    db.bars.classPowerWidthMode, db.bars.classPowerOffsetX = "custom", 77
    db.player.powerBarDetached, db.player.detachedPowerBarWidth, db.player.detachedPowerBarHeight = true, 444, 21
    assert(switch(own))
    mw:RunTimers()

    -- The same profile: a later edit of another setting stays, and the restore is one step the player can take back.
    local before = Saved()
    local _, undo = Setup()
    local ready = Saved()
    assert(ready ~= before, "the quick setup wrote nothing: this test lost its case")
    local scaling = not M.EnsureDB().general.disableScaling
    M.RunWithHistory("Later edit", "test:later", function() M.EnsureDB().general.disableScaling = scaling end)
    local steps = Steps()
    Click(undo)
    assert(Saved() == before and M.EnsureDB().general.disableScaling == scaling, "Undo did not restore exactly the settings from before the setup")
    assert(Steps() == steps + 1, "the result's Undo recorded " .. Steps() - steps .. " undo steps, expected 1")
    assert(M.Undo(), "the result's Undo cannot be taken back")
    mw:RunTimers()
    assert(Saved() == ready, "taking the result's Undo back did not bring the setup back")
    assert(M.Redo())
    mw:RunTimers()

    -- Combat: Undo writes nothing and waits; Okay still closes the window.
    local okay
    okay, undo = Setup()
    mw.world.widgets:SetCombat(true)
    Click(undo)
    assert(Saved() == ready and M.IsPromptShown(RESULT), "Undo of the setup result was answered in combat")
    mw.world.widgets:SetCombat(false)
    Click(undo)
    assert(Saved() == before and not M.IsPromptShown(RESULT), "Undo of the setup result did not work after combat")
    okay = Setup()
    mw.world.widgets:SetCombat(true)
    Click(okay)
    assert(Saved() == ready and not M.IsPromptShown(RESULT), "Okay did not close the setup result in combat")
    mw.world.widgets:SetCombat(false)

    -- Dismissal clears the retained snapshot: a stale Undo click afterwards writes nothing.
    okay, undo = Setup()
    Click(okay)
    assert(not M.IsPromptShown(RESULT) and Saved() == ready, "Okay did not dismiss the setup result")
    undo:GetScript("OnClick")(undo)
    mw:RunTimers()
    assert(Saved() == ready, "a dismissed setup result still restored on a stale Undo click")

    -- Same-name mutation (import/reset into the active profile): the result closes and stale Undo writes nothing.
    _, undo = Setup()
    mw.core.ProfileRuntime.BeforeMutation()
    assert(not M.IsPromptShown(RESULT), "same-profile mutation left the setup result open")
    undo:GetScript("OnClick")(undo)
    mw:RunTimers()
    assert(Saved() == ready, "same-profile mutation allowed a stale Undo click to restore")

    -- Another profile: the window closes with the switch and nothing brings the first profile's values over.
    _, undo = Setup()
    M.HideSlashMenuAndMinibar(mw.win)
    assert(M.IsPromptShown(RESULT), "closing the menu closed the setup result: this test lost its case")
    assert(switch("Second"))
    mw:RunTimers()
    local second = Saved()
    steps = Steps()
    assert(not M.IsPromptShown(RESULT), "the setup result of another profile stayed open")
    undo:GetScript("OnClick")(undo)
    mw:RunTimers()
    assert(Saved() == second and Steps() == steps, "Undo of the setup result wrote into another profile")
    assert(switch(own))
    mw:RunTimers()
    undo:GetScript("OnClick")(undo)
    mw:RunTimers()
    assert(Saved() == ready and not M.IsPromptShown(RESULT), "an expired setup result came back with its profile")
end

print("PASS " .. client .. ": the class bar quick setup is offered once on Player > Class resource")
