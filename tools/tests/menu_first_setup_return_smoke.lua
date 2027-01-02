-- First setup: Import a profile > Back to setup keeps the recommended layout and its two steps, the menu fits the screen again
-- in the profile the setup made, and a refused profile copy keeps the undo steps.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
local exists, hidden = nil, Secrets.New("boolean")
local greetings, finished = 0, 0
local function StylePrompt(mw)
    assert(mw.M.IsPromptShown("MSUF2_MENU_STYLE_8"), "missing first-open menu style choice")
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame._msufPromptSpec and frame:IsShown() and frame._msufPromptSpec.accept == "Modern MSUF" then return frame end
    end
    error("missing Modern MSUF button")
end
-- The 8.0 menu choice belongs to the account, not to the setup or a character.
do
    local key, reload = "MSUF2_MENU_STYLE_8", "MSUF2_APPEARANCE_RELOAD_REQUIRED"
    local function Existing(material, accent, account)
        return MenuWorld.Open(root, flavor, { clientScriptBindings = true, beforeCore = function(world)
            -- A completed fresh 7.x install still says "fresh" after upgrading.
            world.env.MSUF_GlobalDB = account or { global = { firstLoad6 = {
                revision = 1, installKind = "fresh", firstSeenVersion = "7.10", status = "completed",
            } } }
        end, beforeOptions = function(world)
            local g = world.core.History.EnsureDB().general
            g.menuAppearancePreset, g.menuAccent, g.mapkoSkinMenus = material, accent, false
        end })
    end
    local function Offer(material, accent, account)
        local mw = Existing(material, accent, account)
        return mw, StylePrompt(mw), mw.M.GetGeneralDB()
    end
    local mw, prompt, g = Offer("midnight", "midnight")
    local M = mw.M
    assert(prompt._msufPromptButtons[2]:GetText() == M.Tr("My Current Setup"), "wrong keep button")
    assert(M.Theme.menuAppearancePreset == "midnightBlue", "legacy Midnight changed before the answer")
    mw.world:EnterCombat()
    assert(not mw.win:IsShown())
    mw.world:LeaveCombat()
    assert(not M.IsPromptShown(key) and g.menuAppearancePreset == "midnight", "closing chose a style")
    M.Open("home")
    assert(M.IsPromptShown(key), "closing without an answer lost the offer")
    prompt._msufPromptButtons[2]:Click()
    assert(g.menuAppearancePreset == "midnight" and not M.IsPromptShown(reload))
    mw.win:Hide()
    M.Open("home")
    assert(not M.IsPromptShown(key), "answered style choice repeated")
    local nextLogin = Existing("midnight", "midnight", mw.env.MSUF_GlobalDB)
    assert(not nextLogin.M.IsPromptShown(key) and nextLogin.M.Theme.menuAppearancePreset == "midnightBlue")
    local implicit, stay, defaults = Offer(nil, "midnight")
    stay._msufPromptButtons[2]:Click()
    assert(defaults.menuAppearancePreset == nil and not implicit.M.IsPromptShown(reload))
    assert(implicit.M.Theme.menuAppearancePreset == (implicit.core.Client.IsForever and "classicGlass" or "midnightBlue"))
    local custom, keep, prefs = Offer("midnightDark", "jade")
    assert(keep._msufPromptButtons[2]:GetText() == custom.M.Tr("My Current Setup"))
    keep._msufPromptButtons[2]:Click()
    assert(prefs.menuAppearancePreset == "midnightDark" and prefs.menuAccent == "jade")
    assert(not custom.M.IsPromptShown(reload), "keeping the current style requested a reload")
    local old, choose, settings = Offer("classicGlass", "violet", { global = {} })
    choose._msufPromptButtons[1]:Click()
    assert(settings.menuAppearancePreset == "modernMSUF" and settings.menuAccent == "midnight")
    assert(old.M.IsPromptShown(reload) and not old.M.IsPromptShown(key))
    local modern, keepModern, current = Offer("modernMSUF", "midnight")
    keepModern._msufPromptButtons[2]:Click()
    assert(current.menuAppearancePreset == "modernMSUF" and not modern.M.IsPromptShown(reload))
    local beta, retain, active = Offer(nil, "midnight", { global = { firstLoad6 = {
        revision = 1, installKind = "fresh", firstSeenVersion = "8.0.0-beta12", status = "completed",
    } } })
    retain._msufPromptButtons[2]:Click()
    assert(active.menuAppearancePreset == nil and not beta.M.IsPromptShown(reload))
    assert(beta.M.Theme.menuAppearancePreset == beta.M.Theme.defaultMenuAppearancePreset, "8.0 beta default changed")
    local staged = MenuWorld.Open(root, flavor, { open = false, clientScriptBindings = true,
        beforeCore = function(world)
            world.env.MSUF_GlobalDB = { global = { firstLoad6 = {
                revision = 1, installKind = "fresh", firstSeenVersion = "7.10", status = "completed",
            } } }
        end })
    local menu = staged.M
    assert(not menu.IsPromptShown(key), "choice before menu was opened")
    for _ = 1, 30 do if menu.PrepareLauncherWindow() then break end end
    MenuWorld.FireVisibilityScripts(assert(menu.frame))
    menu.ShowLauncherWindow()
    assert(not menu.IsPromptShown(key), "empty launcher shell triggered the choice")
    staged.env.MSUFSuite = { Installer = { IsOpen = function() return true end } }
    menu.Open("home")
    assert(not menu.IsPromptShown(key), "choice covered Suite setup")
    staged.env.MSUFSuite = nil
    menu.HideSlashMenuAndMinibar(menu.frame)
    menu.Open("home")
    local box = StylePrompt(staged)
    menu.frame:GetScript("OnKeyDown")(menu.frame, "ESCAPE")
    assert(not menu.frame:IsShown() and not menu.IsPromptShown(key))
    box._msufPromptButtons[1]:Click()
    assert(staged.env.MSUF_GlobalDB.global.menuStyle8 == "pending", "hidden choice was accepted")
    menu.Open("home")
    StylePrompt(staged)._msufPromptButtons[2]:Click()
    box._msufPromptButtons[1]:Click()
    assert(not menu.IsPromptShown(key) and not menu.IsPromptShown(reload), "a second click changed the answer")
end
-- Closing a released gesture keeps the same dimensions as letting it finish.
do
    local x, y, down = 500, 500, false
    local shell = MenuWorld.Open(root, flavor, { clientScriptBindings = true, beforeCore = function(world)
        world.env.GetCursorPosition = function() return x, y end
        world.env.IsMouseButtonDown = function(button) return button == "LeftButton" and down end
        world.env.GetCurrentKeyBoardFocus = function() return nil end
        world.env.StaticPopup_IsAnyDialogShown = function() return false end
    end })
    local frame, menu, fire = shell.win, shell.M, MenuWorld.FireScript
    local prefs = menu.GetGeneralDB()
    local function Resize(w, h)
        frame.left, frame.bottom = 90, 80
        local scale = frame:GetEffectiveScale()
        x, y, down = (frame:GetRight() - 10) * scale, (frame:GetBottom() + 10) * scale, true
        fire(frame.resizeGrip, "OnMouseDown", "LeftButton")
        x, y = x + (w - frame:GetWidth()) * scale, y - (h - frame:GetHeight()) * scale
        fire(frame._msuf2ResizeProxy, "OnUpdate", 0.016)
        down = false
        fire(frame.resizeGrip, "OnMouseUp", "LeftButton")
    end
    local function Snap()
        frame.left, frame.bottom = 90, 80
        local scale = frame:GetEffectiveScale()
        x, y, down = (frame:GetLeft() + 10) * scale, (frame:GetTop() - 10) * scale, true
        fire(frame, "OnDragStart", "LeftButton")
        frame.left, x = 0, 10 * scale
        fire(frame, "OnUpdate", 0.016)
        local hit = assert(frame._msuf2LastSnapLayout)
        assert(hit.left and not (hit.top or hit.right or hit.bottom))
        down = false
        fire(frame, "OnDragStop", "LeftButton")
    end
    local function Check(w, h, label)
        assert(frame:GetWidth() == w and frame:GetHeight() == h, label .. " reopened at an intermediate size")
        assert(prefs.msuf2WindowW == w and prefs.msuf2WindowH == h, label .. " lost the released size")
    end
    local function Reopen(direct)
        if direct then frame:Hide() else fire(frame, "OnKeyDown", "ESCAPE") end
        local driver = frame._msuf2WindowLayoutDriver
        assert(not frame:IsShown() and not frame._msuf2WindowLayoutAnim)
        assert(not driver:IsShown() and not driver:GetScript("OnUpdate"))
        shell:RunTimers()
        assert(menu.Toggle("home") ~= false and frame:IsShown())
        shell:RunTimers()
    end
    for _, kind in ipairs({ "grip", "snap" }) do
        local w, h
        for _, mode in ipairs({ "complete", "escape", "hide" }) do
            prefs.reduceMotion = true
            Resize(1560, 910)
            Check(1560, 910, "reduced motion")
            prefs.reduceMotion = false
            if kind == "grip" then Resize(1370, 1010) else Snap() end
            local anim = assert(frame._msuf2WindowLayoutAnim)
            if mode == "complete" then
                w, h = anim.target.w, anim.target.h
                assert(w ~= 1560 and h ~= 910)
            end
            local steps = mode == "complete" and 25 or (kind == "grip" and 4 or 9)
            for i = 1, steps do
                if not frame._msuf2WindowLayoutAnim then break end
                fire(frame._msuf2WindowLayoutDriver, "OnUpdate", 0.016)
            end
            if mode == "complete" then
                assert(not frame._msuf2WindowLayoutAnim)
            else
                assert(frame._msuf2WindowLayoutAnim == anim and frame:GetWidth() ~= w)
            end
            Reopen(mode == "hide")
            Check(w, h, kind .. " " .. mode)
        end
    end
    local w, h = frame:GetSize()
    assert(menu.MaximizeSlashMenuWindow(frame) and frame._msuf2WindowLayoutAnim.preview)
    Reopen(false)
    Check(w, h, "cancelled zoom")
end

local function Open(saved)
    return MenuWorld.Open(root, flavor, { page = "home", clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
        beforeCore = function(world)
            MenuWorld.InstallNativeUnitInputs(world)
            local env = world.env
            env.PowerBarColor = { MANA = { r = 0, g = 0, b = 1 } }
            env.GetCursorPosition = function() return 100, 100 end
            env.TotemFrame = env.CreateFrame("Frame", "TotemFrame", env.UIParent)
            env.TotemFrame:Hide()
            local nativeExists, secret = env.UnitExists, env.issecretvalue
            env.issecretvalue = function(value) return Secrets.IsSecret(value) or secret(value) end
            env.UnitExists = function(unit)
                if unit == "target" and exists ~= nil then return exists end
                return nativeExists(unit)
            end
            env.SetPortraitTexture = function(texture, unit) texture.setupPortraitUnit = unit end
            env.PlaySoundFile = function(path, channel)
                local file = path:match("^Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\(MSUF_%a+%.%a%w+)$")
                assert(channel == "SFX" and (file == "MSUF_MoonwellLight.mp3" or file == "MSUF_SetupDone.ogg"), path)
                assert(assert(io.open(root .. "/MidnightSimpleUnitFrames/Media/" .. file, "rb")):close())
                if file == "MSUF_SetupDone.ogg" then finished = finished + 1 else greetings = greetings + 1 end
                return true
            end
            env.C_EncodingUtil = codec.New()
            env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel },
                { __index = env.Enum })
            env.UIParent.GetHeight = function() return 768 end
            env.UIParent.GetWidth = function() return 1365 end
            for key, value in pairs(saved or {}) do env[key] = value end
        end })
end
local function Find(parent, match)
    for _, widget in ipairs({ parent:GetChildren() }) do
        local found = match(widget) and widget or Find(widget, match)
        if found then return found end
    end
end
local function Button(mw, page, text)
    return Find(mw.M.cache[page].wrapper, function(widget)
        if widget:GetObjectType() ~= "Button" or not widget:IsShown() then return false end
        if widget.GetText and widget:GetText() == text then return true end
        for _, region in ipairs({ widget:GetRegions() }) do
            if region:GetObjectType() == "FontString" and region:GetText() == text then return true end
        end
    end)
end
-- The totem sample ends with the menu, whichever way it closes, and gives back its mouse, tooltip and open drag.
do
    local mw = Open()
    local M, env, core = mw.M, mw.env, mw.core
    core.FirstLoad6:Dismiss("existing_installation")
    local tip, owner = env.GameTooltip, nil
    tip.SetOwner = function(_, frame) owner = frame end
    tip.IsOwned = function(_, frame) return owner == frame end
    tip.Hide = function() owner = nil end
    tip.AddLine = function() end
    local sample, overlay
    local function Start()
        assert(M.Open("gameplay") ~= false)
        mw:RunTimers()
        local section = M.cache.gameplay.sections.gameplay_class_specific
        assert(M.Widgets.FocusCollapsibleSection(section) and M.Widgets.EnsureSectionContent(section))
        mw:RunTimers()
        local button = M.RuntimeControlCatalog.Get("menu2.gameplay.advanced.totem.frame.preview").widget
        button:Click()
        for _, frame in ipairs(mw.world.widgets.frames) do
            if frame:GetName() == "MSUF_PlayerTotemsPreviewFrame" then sample = frame end
        end
        overlay = assert(sample)._msufDragOverlay
        MenuWorld.FireVisibilityScripts(overlay)
        assert(core.MSUF_PlayerTotems_IsPreviewActive() and sample:IsShown() and overlay:IsShown(), "totem sample did not open")
        return button
    end
    local function Ended(way)
        assert(not core.MSUF_PlayerTotems_IsPreviewActive() and not sample:IsShown() and not overlay:IsShown(),
            "the totem sample outlived the menu: " .. way)
    end
    Start():Click()
    Ended("second click")
    assert(mw.win:IsShown())
    for _, way in ipairs({ "close", "hide", "combat" }) do
        Start()
        MenuWorld.FireScript(overlay, "OnEnter")
        MenuWorld.FireScript(overlay, "OnMouseDown", "LeftButton")
        assert(owner == overlay and overlay._msufGameplayHistoryTransaction)
        if way == "close" then mw.win.closeButton:Click()
        elseif way == "hide" then mw.win:Hide()
        else mw.world:EnterCombat() end
        assert(not mw.win:IsShown())
        Ended(way)
        assert(owner == nil and not overlay._msufDragging and not overlay._msufGameplayHistoryTransaction
            and not core.History.OpenHistoryTransaction(), "the ended totem sample kept its tooltip or drag: " .. way)
        if way == "combat" then mw.world:LeaveCombat() end
        mw:RunTimers()
        Ended(way .. ", later")
        assert(M.MenuRuntime:PendingTaskCount() == 0)
    end
    -- Every totem change refreshes; an ended sample is torn down once, not with each of them.
    local teardowns, detach = 0, core.EditModeKinds.Detach
    function overlay.EnableMouse() teardowns = teardowns + 1 end
    core.EditModeKinds.Detach = function(...) teardowns = teardowns + 1 return detach(...) end
    for _ = 1, 10 do core.PublicGlobals.MSUF_PlayerTotems_ForceRefresh() end
    core.EditModeKinds.Detach = detach
    assert(teardowns == 0, "the ended totem sample was torn down again: " .. teardowns)
    greetings = 0 -- this world greeted too; the setup below counts its own
end
local function Preset(mw)
    return assert(Find(mw.M.cache.home.wrapper, function(widget)
        return widget._msuf2OnValueChanged and widget._msuf2Title and widget._msuf2Title:GetText() == "Preset"
    end), "no preset choice"):GetValue()
end

-- Use the default viewport here so Maximize has room to grow before testing the small screen.
do
    local x, y, down = 0, 0, false
    local menu = MenuWorld.Open(root, flavor, {
        clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
        beforeCore = function(world)
            MenuWorld.InstallNativeUnitInputs(world)
            world.env.GetCursorPosition = function() return x, y end
            world.env.IsMouseButtonDown = function(button) return button == "LeftButton" and down end
        end,
    })
    local frame = menu.win
    local grip, caption = frame.resizeGrip, frame.maximizeButton
    local function Settle()
        for _ = 1, 60 do
            local anim = frame._msuf2WindowLayoutAnim
            if anim then anim.driver:GetScript("OnUpdate")(anim.driver, 1 / 60) end
            menu:RunTimers()
            if not frame._msuf2WindowLayoutAnim and #menu.world.widgets.timers == 0 then return end
        end
        error("menu window did not settle")
    end
    local function Toggle()
        caption:Click("LeftButton")
        Settle()
    end
    local function Resize(delta, cancel)
        local _, _, _, left, top = frame:GetPoint(1)
        local scale = frame:GetEffectiveScale()
        x, y = (left + frame:GetWidth() - 13) * scale, (top - frame:GetHeight() + 13) * scale
        down = true
        grip:GetScript("OnMouseDown")(grip, "LeftButton")
        assert(frame._msuf2ResizeState, "resize grip did not start")
        x, y = x - delta, y + delta
        local proxy = frame._msuf2ResizeProxy
        proxy:GetScript("OnUpdate")(proxy, 1 / 60)
        down = false
        if cancel then frame:_msuf2CancelWindowInteractions() else grip:GetScript("OnMouseUp")(grip, "LeftButton") end
        Settle()
        assert(not frame._msuf2ResizeState and not proxy:IsShown())
    end
    Settle()
    local w, h = frame:GetWidth(), frame:GetHeight()
    Toggle()
    local maxW, maxH = frame:GetWidth(), frame:GetHeight()
    assert((maxW > w or maxH > h) and grip:IsVisible() and caption._msuf2ControlKind == "restore")
    Resize(0)
    assert(frame:GetWidth() == maxW and frame:GetHeight() == maxH and caption._msuf2ControlKind == "restore",
        "stationary grip click lost Restore")
    Toggle()
    assert(frame:GetWidth() == w and frame:GetHeight() == h, "Restore lost the original window size")
    Toggle()
    Resize(40, true)
    assert(frame:GetWidth() == maxW and frame:GetHeight() == maxH and caption._msuf2ControlKind == "restore",
        "cancelled drag lost Restore")
    Resize(40)
    assert(frame:GetWidth() < maxW and frame:GetHeight() < maxH and caption._msuf2ControlKind == "maximize"
        and frame._msuf2WindowState == "normal" and not frame._msuf2RestoreLayout, "drag did not commit a normal size")

    -- A cached layout must return to the selected tab, including the inspector and the preview's click target.
    local M = menu.M
    menu.core.FirstLoad6:Dismiss("existing_installation")
    local function Tab(ui, scope)
        for i, entry in ipairs(ui.selector.values) do
            if entry.value == scope then return ui.selector.buttons[i] end
        end
        error("missing editor tab " .. scope)
    end
    local function RoundTrip(key, open, before, after)
        local normal = assert(open(before))
        normal.body:SetSize(1250, 640)
        normal:Layout()
        Settle()
        Toggle()
        local expanded = M.cache[key].editorUI
        assert(expanded ~= normal and expanded.scope == before)
        Tab(expanded, after):Click("LeftButton")
        Settle()
        assert(expanded.scope == after and Tab(expanded, after)._msuf2Active)
        Toggle()
        assert(M.cache[key].editorUI == normal and Tab(normal, after)._msuf2Active)
        assert(normal.scope == after and M._persistentMenuState.lastScope == after, key .. " restored " .. normal.scope)
        assert(normal.currentRows.scope == after, key .. " restored stale settings")
        assert(M.EditorPreview.Attached(normal.unitBox or normal.groupBox, after), key .. " restored stale preview")
    end
    RoundTrip("uf_editor", M.EditorPilot.Open, "player", "target")
    RoundTrip("gf_editor", M.GroupEditor.Open, "party", "raid")

    -- A companion tab also selects which group's settings and sample it shows.
    local gf = M.GroupPage.GF()
    local render, painted, hiddenPaints = gf.RenderAdditionalPreview, nil, 0
    function gf.RenderAdditionalPreview(host, owner, scope, ...)
        if scope == "pets" then
            if not M.cache.gf_editor.wrapper:IsShown() then hiddenPaints = hiddenPaints + 1 end
            painted = owner
        end
        return render(host, owner, scope, ...)
    end
    local function CheckPets(owner)
        local ui = M.cache.gf_editor.editorUI
        assert(ui.scope == "pets" and Tab(ui, "pets")._msuf2Active)
        assert(ui.inspectedKey == owner and M.GroupEditor.CurrentScope() == owner,
            "Pets expected " .. owner .. ", restored " .. ui.inspectedKey)
        assert(M._persistentMenuState.lastCompanionOwner == owner and painted == owner and ui.companionHost:IsVisible())
        assert(hiddenPaints == 0, "painted Pets in a hidden layout")
        return ui
    end
    local function TogglePets(owner)
        painted = nil
        Toggle()
        return CheckPets(owner)
    end
    local function ReopenFromRail()
        assert(M.SelectPage("home"))
        Toggle()
        painted = nil
        M.navButtons.gf_layout:Click("LeftButton")
        Settle()
        return CheckPets("raid")
    end
    assert(M.GroupEditor.Open("party"))
    Toggle()
    local expanded = M.cache.gf_editor.editorUI
    Tab(expanded, "pets"):Click("LeftButton")
    assert(expanded:SelectPart("raid", true))
    Settle()
    local normal = TogglePets("raid")
    assert(normal:SelectPart("party", true))
    Settle()
    assert(TogglePets("party") == expanded) -- Same tab, changed owner.
    assert(TogglePets("party") == normal) -- Neither changed.
    assert(TogglePets("party") == expanded)
    assert(expanded:SelectPart("raid", true))
    Settle()
    assert(ReopenFromRail() == normal) -- Restored on Home, both layouts already on Pets.
    assert(M.GroupEditor.Open("pets", "party"))
    Settle()
    CheckPets("party")
    assert(M.GoBackPage())
    Settle()
    CheckPets("raid")
    assert(M.GoForwardPage())
    Settle()
    CheckPets("party")
    assert(M.SelectPage("home"))
    M.InvalidatePage("gf_editor")
    assert(M.GroupEditor.Open("pets", "raid"))
    Settle()
    TogglePets("raid") -- Fresh layout, no saved Pets row.
    assert(M.SelectPage("home"))
    M.InvalidatePage("gf_editor")
    assert(M.GroupEditor.Open("party"))
    assert(M.GroupEditor.Open("pets", "raid"))
    Settle()
    ReopenFromRail() -- Fresh layout reached through the rail.
    -- Explicit destinations and history can land on the correct cached rows while another layout owns the tab.
    local mismatches = {}
    local function CheckReturn(key, open, before, after, viaHistory, owner)
        assert(M.SelectPage("home"))
        M.InvalidatePage(key)
        local ui = assert(open(before, owner))
        ui.body:SetSize(1250, 640)
        ui:Layout()
        Settle()
        assert(M.SelectPage("home"))
        Toggle()
        assert(open(after))
        Settle()
        assert(M.GoBackPage() and M.activeKey == "home")
        Toggle()
        painted = nil
        if viaHistory then assert(M.GoBackPage()) else assert(open(before, owner)) end
        Settle()
        assert(M.cache[key].editorUI == ui and M.activeKey == key and ui.scope == before)
        assert(M._persistentMenuState.lastScope == before)
        if owner then
            assert(ui.inspectedKey == owner and M.GroupEditor.CurrentScope() == owner)
            assert(M._persistentMenuState.lastCompanionOwner == owner and painted == owner and ui.companionHost:IsVisible())
        else
            assert(ui.currentRows.scope == before and M.EditorPreview.Attached(ui.unitBox or ui.groupBox, before))
        end
        if ui.mod.scope ~= before or not Tab(ui, before)._msuf2Active or Tab(ui, after)._msuf2Active then
            mismatches[#mismatches + 1] = (viaHistory and "Back" or "Open") .. " " .. before .. " showed " .. ui.mod.scope
        end
        if before == "party" then
            Tab(ui, "pets"):Click("LeftButton")
            Settle()
            if ui.inspectedKey ~= before then mismatches[#mismatches + 1] = "first Pets tab showed " .. ui.inspectedKey end
        end
    end
    for _, history in ipairs({ false, true }) do
        CheckReturn("uf_editor", M.EditorPilot.Open, "player", "target", history)
        CheckReturn("gf_editor", M.GroupEditor.Open, "party", "raid", history)
        CheckReturn("gf_editor", M.GroupEditor.Open, "pets", "raid", history, "party")
    end
    assert(#mismatches == 0, table.concat(mismatches, ", "))
    -- A retained On filter may exclude the owner explicitly selected in the other layout.
    local function FilteredReturn(raidOn, viaRail, previousOwner)
        local party, raid = gf.GetConf("party"), gf.GetConf("raid")
        party.enabled, party.petsEnabled, party.friendlyBossEnabled = true, true, true
        raid.enabled, raid.petsEnabled = true, previousOwner ~= nil or raidOn
        assert(M.SelectPage("home"))
        M.InvalidatePage("gf_editor")
        local ui = assert(M.GroupEditor.Open(previousOwner and "pets" or "friendlyBoss"))
        if previousOwner then assert(ui:SelectPart(previousOwner, true)) end
        ui.body:SetSize(1250, 640)
        ui:Layout()
        Settle()
        assert(ui.onFilter:IsVisible())
        ui.onFilter:Click("LeftButton")
        Settle()
        assert(ui.onOnly)
        Toggle()
        local max = M.cache.gf_editor.editorUI
        if not previousOwner then Tab(max, "pets"):Click("LeftButton") end
        max.allFilter:Click("LeftButton")
        if previousOwner then raid.petsEnabled = raidOn end
        assert(max:SelectPart("raid", true))
        Settle()
        CheckPets("raid")
        local list = M.EditorShellPanels.List
        local allows, repeats = list.AllowsPart, 0
        function list.AllowsPart(editor, part, ...)
            if editor == ui and part.owner == "raid" and not ui.ctx.wrapper:IsShown() then repeats = repeats + 1 end
            return allows(editor, part, ...)
        end
        if viaRail then assert(ReopenFromRail() == ui) else assert(TogglePets("raid") == ui) end
        list.AllowsPart = allows
        assert(repeats == 0, "repeated owner filter check while restoring: " .. repeats)
        assert(ui.onOnly == raidOn, "On should survive only when the selected owner is enabled")
    end
    FilteredReturn(true, false)
    FilteredReturn(false, false)
    FilteredReturn(false, true)
    FilteredReturn(false, false, "raid")
    FilteredReturn(true, false, "party")
    gf.RenderAdditionalPreview = render

    -- Restoring Priority should show the retained tools only after the wrapper is active.
    assert(M.SelectPage("home"))
    M.InvalidatePage("gf_editor")
    local priority = assert(M.GroupEditor.Open("priority", "Whole group"))
    priority.body:SetSize(1250, 640)
    priority:Layout()
    Settle()
    local tools = assert(priority.priorityTools)
    assert(tools:IsVisible() and priority.inspectedKey == "Whole group")
    Tab(priority, "party"):Click("LeftButton")
    Settle()
    assert(not tools:IsShown() and M.EditorPreview.Attached(priority.groupBox, "party"))
    Toggle()
    Tab(M.cache.gf_editor.editorUI, "priority"):Click("LeftButton")
    Settle()
    local show, hidden, visible = tools.Show, 0, 0
    function tools:Show()
        if priority.ctx.wrapper:IsShown() then visible = visible + 1 else hidden = hidden + 1 end
        return show(self)
    end
    Toggle()
    tools.Show = show
    assert(priority == M.cache.gf_editor.editorUI and Tab(priority, "priority")._msuf2Active)
    assert(priority.scope == "priority" and priority.inspectedKey == "Whole group" and tools:IsVisible())
    assert(hidden == 0 and visible == 1, "Priority tools shown hidden/visible: " .. hidden .. "/" .. visible)
    Tab(priority, "party"):Click("LeftButton")
    Settle()
    assert(not tools:IsShown() and M.EditorPreview.Attached(priority.groupBox, "party"))
end

local function PendingImport(menu, submit, name)
    local review = menu.core.ProfileImportReview
    local begin, job = review.BeginImport
    review.BeginImport = function(...)
        job = assert(begin(...))
        return job
    end
    submit:Click()
    for _ = 1, 100 do
        if job and job.phase == "apply" then break end
        menu:RunTimers(1)
    end
    review.BeginImport = begin
    assert(job and job.phase == "apply" and job.name == name and not submit:IsEnabled())
    return job
end

local mw = Open()
local M, env, first = mw.M, mw.env, mw.core.FirstLoad6
env.ReloadUI = function() end
assert(not M.IsPromptShown("MSUF2_MENU_STYLE_8"), "new users should go straight to setup")
local defaultMenu = mw.core.Client.IsForever and "classicGlass" or "modernMSUF"
assert(M.GetGeneralDB().menuAppearancePreset == defaultMenu, "new profile did not use the client menu default")
assert(mw.core.Client.IsForever or M.GetGeneralDB().mapkoSkinMenus == false, "Suite skin can replace the default menu")
local seeded = env.MSUF_DB.general.slashMenuScale
assert(seeded < 0.8, "the first menu does not fit itself to a 768 unit screen")
-- MenuWorld opens Options without dispatching the real addon bind phase.
mw.core.Lifecycle.Bound = true
M.InvalidatePage("home")
M.SelectPage("home")
mw:RunTimers()
assert(greetings == 1, "opening or rebuilding the first setup must play exactly one greeting")
local suggested, steps = Preset(mw), Button(mw, "home", "Skip") ~= nil
assert(suggested ~= "current", "no recommended layout")
local function Inline(suite)
    local view = assert(M.setupPreview, "the installer is missing its interactive scene")
    assert(view:IsVisible() and view.inline and view.db and view.root:IsActive(), "inactive preset scene")
    assert(not M.setupPreviewKey and not view.panel:IsShown(), "inline preview intercepted keyboard input")
    assert((view.modules ~= nil) == suite, "incorrect module visibility")
    assert(view.root.units.player:IsActive() and view.root.units.target:IsActive())
    return view
end
local toolbarLevel
local function CheckToolbar(view)
    local level = view.panel:GetFrameLevel()
    local top = view:GetFrameLevel() + 2 + mw.core.UF.Layers.ElementLevel(30, 30, 31)
    assert(view.panel:IsVisible() and level > top, "try-on toolbar below preview elements")
    assert(not toolbarLevel or toolbarLevel == level, "try-on toolbar level drifted on remount")
    toolbarLevel = level
end
do
    -- The shared widget stub only stores the parent. A parent change can also reset child levels.
    local view = Inline(false)
    local setParent = view.SetParent
    function view:SetParent(parent)
        local changed = self:GetParent() ~= parent
        setParent(self, parent)
        if changed then self.panel:SetFrameLevel(parent:GetFrameLevel() + 2) end
    end
end
MenuWorld.FireVisibilityScripts(M.setupPreview)
local beforeScale = M.setupPreview.db
for i = 1, 7 do mw.core.EventBus:Publish("CONFIG_APPLIED", "MSUF_ApplyCastbarUnitAndSync") end
assert(Inline(false).db == beforeScale, "live configuration replaced the staged draft")
mw.core.EventBus:Publish("PLAYER_ENTERING_WORLD")
assert(Inline(false).db == beforeScale, "world entry imported the same draft twice")
for i = 1, 3 do mw.core.EventBus:Publish("UI_SCALE_CHANGED") end
assert(Inline(false).db == beforeScale, "scale burst rebuilt a draft for intermediate sizes")
mw.core.Scheduler.frame:GetScript("OnUpdate")()
assert(Inline(false).db ~= beforeScale, "scale change did not rebuild the visible draft")
-- Each named preset is a row: hovering builds no scene, a click shows it without saving.
local scene = Button(mw, "home", "Try on"):GetParent()
local catalog = M.StandaloneFramePresets()
local list = scene.picker
assert(steps, "the fresh standalone setup skipped the guided start on " .. flavor)
assert(list.suggestions and #list.suggestions == 4 and list.toggle:IsVisible(), "missing the four starting choices")
do
    local original, profile = M.setupPreview.db, env.MSUF_ActiveProfile
    local expected = { "preMidnight", "blizzard", "cinematic", "wayfarer" }
    assert(list.suggestions[1].recommendation:GetText() == M.Tr("Recommended"), "missing recommendation")
    for i, button in ipairs(list.suggestions) do
        assert(button:IsVisible() and button.presetKey == expected[i], "wrong starting choice " .. i)
    end
    assert(not list.rows[1]:IsVisible(), "the full list crowds the first screen")
    list.toggle:Click()
    assert(list.rows[1]:IsVisible() and not list.suggestions[1]:IsVisible() and M.setupPreview.db == original)
    list.rows[9]:Click()
    assert(Preset(mw) == "Steam Deck", "the complete list dropped Steam Deck")
    list.toggle:Click()
    assert(Preset(mw) == "Steam Deck" and list.suggestions[4]:IsVisible(), "switching views changed the choice")
    list.suggestions[4]:Click()
    assert(Preset(mw) == "Wayfarer" and env.MSUF_ActiveProfile == profile, "Wayfarer was not a preview")
    list.suggestions[1]:Click()
    list.toggle:Click()
    assert(Preset(mw) == suggested and list.rows[1]:IsVisible(), "could not return to the recommendation")
end
assert(#catalog >= 10 and #list.rows == #catalog + 2 and scene:GetScale() == 1, "the setup shrank its text or lost a preset")
assert(scene.canvas:GetWidth() >= 400 and scene.canvas:GetHeight() == math.floor(scene.canvas:GetWidth() * 9 / 16),
    "the live preview is smaller than half the page")
do
    local before, bottom = M.setupPreview.db, list:GetHeight()
    for _, row in ipairs(list.rows) do
        row:GetScript("OnEnter")(row)
        row:GetScript("OnLeave")(row)
    end
    assert(M.setupPreview.db == before, "hovering a preset built a preview")
    local _, _, _, _, last = list.rows[#list.rows]:GetPoint()
    local _, _, _, _, switch = list.toggle:GetPoint()
    assert(-switch >= list.rows[#list.rows]:GetHeight() - last + 4
        and bottom == list.toggle:GetHeight() - switch, "rows overlap the view switch")
end
-- Compare against a separately installed profile, not a second preview.
-- The other world owns its own emulated SavedVariables and client bindings.
local installed = Open({ PlaySoundFile = function() return true end })
local api = installed.core.PublicGlobals
local fields = { "enabled", "width", "height", "offsetX", "offsetY", "point", "relativePoint", "anchorToUnitframe",
    "anchorFrameName", "portraitMode", "portraitRender", "portraitSizeOverride", "portraitOffsetX", "portraitOffsetY",
    "portraitShape", "healthColorMode", "gfBarMode", "showPowerBar", "powerBarDetached", "showPlayer", "growth",
    "spacing", "frameBarShape", "showName", "showHP" }
local function CheckImport(item, draft)
    local name = "Preview " .. item.key
    if item.factory then
        assert(api.MSUF_CreateProfile(name) and api.MSUF_SwitchProfile(name))
    else
        assert(api.MSUF_ImportIntoNewProfile(name, item.compact))
    end
    for _, key in ipairs({ "player", "target", "targettarget", "boss", "focus", "pet", "gf_party", "gf_raid", "gf_mythicraid" }) do
        local a, b = draft[key], installed.env.MSUF_DB[key]
        assert((a ~= nil) == (b ~= nil), item.key .. "." .. key)
        if a then
            for _, field in ipairs(fields) do
                assert(a[field] == b[field], item.key .. "." .. key .. "." .. field .. " differs after import")
            end
        end
    end
end
-- The installed copy supplies the reference palette while the active profile deliberately disagrees.
local colors = mw.core.Public.Colors
for _, token in ipairs({ "MAGE", "WARLOCK", "HUNTER", "ROGUE", "WARRIOR" }) do
    colors.SetClassColor(token, .111, .222, .333)
end
colors.SetNPCColor("neutral", .166, .344, .699)
mw.core.UF.Config.RefreshSettingsCache()
local function CheckName(sample, label, r, g, b)
    local name = sample:Frame().nameText
    assert(name and name:IsVisible() and name:GetText() and name:GetText() ~= "", label .. " missing name")
    local nr, ng, nb = name:GetTextColor()
    assert(nr == r and ng == g and nb == b, label .. " wrong name color: " .. table.concat({ nr, ng, nb }, "/"))
end
local function CheckTargetFill(sample, preset)
    local bar = sample:Frame().hpBar
    local health = installed.core.UF.Config.CompileSpec("target", {}, false, installed.env.MSUF_DB).health
    assert(sample:Sample().reaction == "neutral" and bar:IsVisible() and bar:GetValue() > 0, preset .. " missing target fill")
    local r, g, b = health.r, health.g, health.b
    if health.mode == "class" then
        r, g, b = api.MSUF_UFCore_GetNPCReactionColorFast("neutral")
    elseif health.mode ~= "dark" and health.mode ~= "unified" then
        return
    end
    local nr, ng, nb, alpha = bar:GetStatusBarColor()
    assert(nr == r and ng == g and nb == b and alpha > 0, preset .. " wrong target fill: " .. table.concat({ nr, ng, nb }, "/"))
end
for index = 1, #catalog do
    local row = list.rows[index + 2]
    local watch
    if catalog[index].key == "blizzard" and (flavor == "Mainline" or flavor == "Forever") then
        exists = hidden
        watch = Secrets.Watch(root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_SetupPreview.lua",
            { strict = true, secretCalls = { "UnitExists" } })
    else
        exists = true
    end
    local checkMana = catalog[index].key == "yulu" or catalog[index].key == "nexus"
    local general = env.MSUF_DB.general
    local previous = general.powerColorOverrides
    if checkMana then general.powerColorOverrides = { MANA = { .91, .12, .34 } } end
    row:Click()
    assert(Button(mw, "home", "Try on")):Click()
    if watch then
        local violations = watch()
        assert(#violations == 0, table.concat(violations, "\n"))
    end
    local room = M.setupPreview
    assert(not room.inline and room.index == index + 2 and room.db and not room.modules, "wrong standalone trial")
    CheckToolbar(room)
    local item = room.choices[room.index]
    assert(item.key == catalog[index].key, "catalog and trial order differ")
    CheckImport(item, room.db)
    if checkMana then
        local group = room.root.groups.party
        local healer = group:Frames()[2]
        local bar = assert(healer.targetPowerBar)
        assert(group:IsActive() and mw.core.GF.PreviewSampleRole(healer) == "HEALER" and bar:IsVisible())
        local colors = installed.env.MSUF_DB.general.powerColorOverrides
        local mana = colors and colors.MANA
        local compiled = healer.MSUFSpec.power.colors.MANA
        local function CheckColor(r, g, b)
            local red, green, blue = bar:GetStatusBarColor()
            assert(red == r and green == g and blue == b, item.key .. " healer power colour differs from the imported profile")
        end
        local expected = mana or env.PowerBarColor.MANA
        local r, g, b = expected.r or expected[1], expected.g or expected[2], expected.b or expected[3]
        assert((mana and compiled and compiled.r == r and compiled.g == g and compiled.b == b) or
            (not mana and not compiled), item.key .. " compiled the active Mana override")
        CheckColor(r, g, b)
        group:SetSample({ powerColor = { .28, .87, .44 } })
        CheckColor(.28, .87, .44)
        group:SetSample(nil)
        CheckColor(r, g, b)
        local painted = bar.color
        room.root:SetClock(.31, true)
        assert(group:RefreshData() and bar.color == painted, item.key .. " animation repainted the healer power colour")
        room.root:SetClock(nil, true)
        if item.key == "nexus" then
            -- Alternative Mana belongs to the class resource, not the ordinary healer bar.
            assert(not mana)
            room.db.general.classPowerColorOverrides = { MANA = { .27, .73, .41 } }
            installed.env.MSUF_DB.general.classPowerColorOverrides = { MANA = { .27, .73, .41 } }
            room.sizes[1]:Click()
            room.sizes[5]:Click()
            healer = room.root.groups.party:Frames()[2]
            bar = assert(healer.targetPowerBar)
            assert(bar:IsVisible() and mw.core.GF.PreviewSampleRole(healer) == "HEALER")
            local red, green, blue = bar:GetStatusBarColor()
            assert(installed.core.UF.elements.Power.PaintSample(healer, "player", 52, 100, 0, "MANA"))
            CheckColor(red, green, blue)
        end
        general.powerColorOverrides = previous
    end
    for key, sample in pairs(room.root.units) do
        if sample:IsActive() then
            local frame, spec = sample:Frame(), sample.spec.portrait
            assert(frame:GetWidth() == sample.spec.width and frame:GetHeight() == sample.spec.height, item.key .. "." .. key .. " dimensions")
            local preset = item.key
            if key == "target" then CheckTargetFill(sample, preset) end
            if (preset == "nexus" or preset == "centered" or preset == "deck")
                and (key == "target" or key == "focus" or key == "pet" or key == "targettarget" or (key == "player" and preset ~= "centered")) then
                CheckName(sample, preset .. "." .. key, installed.core.UF.Config.ResolveClassColor(installed.env.MSUF_DB, sample:Sample().class))
            elseif preset == "preMidnight" and key == "target" then
                CheckName(sample, preset .. ".target", api.MSUF_UFCore_GetNPCReactionColorFast("neutral"))
            elseif preset == "wayfarer" and key == "target" then
                local ref = installed.core.UF.Config.CompileSpec(key, {}, false, installed.env.MSUF_DB)
                local color = ref.text.nameColor or ref.textColor
                CheckName(sample, preset .. ".target", color.r, color.g, color.b)
            end
            local holder = frame.MSUFPortraitHolder
            local visible = holder and holder:IsShown() or false
            assert(visible == spec.enabled, room.choices[room.index].label .. " / " .. key .. " portrait visibility")
            if visible then
                if spec.render == "2D" and (key == "player" or key == "target") then
                    local wanted = key == "target" and not watch and "target" or "player"
                    assert(frame.portrait.setupPortraitUnit == wanted, item.key .. " missing native " .. wanted .. " portrait for " .. key)
                end
                assert(holder:GetWidth() > 0 and holder:GetHeight() > 0 and holder:GetNumPoints() > 0)
                assert(frame._msufPortraitModelActive or frame.portrait:IsShown(), key .. " portrait has no image")
            end
        end
    end
    exists = nil
    assert(M.setupPreviewKey("ESCAPE") and Preset(mw) == item.value and env.MSUF_ActiveProfile == "Default")
end
for index, item in ipairs(list.values) do if item.value == suggested then list.rows[index]:Click() end end
assert(Preset(mw) == suggested)
local originalDB = env.MSUF_DB
local raid = originalDB.gf_raid
local tiers, oldWidth, oldHeight, oldScale = raid.layoutTiersEnabled, raid.tier40Width, raid.tier40Height, raid._resolvedFrameScale
raid.layoutTiersEnabled, raid.tier40Width, raid.tier40Height, raid._resolvedFrameScale = true, 326, 165, .1234
local savedBefore = M.DeepCopy(originalDB)
assert(Button(mw, "home", "Try on")):Click()
local preview = assert(M.setupPreview, "no fitting room")
MenuWorld.FireVisibilityScripts(preview)
assert(preview:IsShown() and preview.db and preview.db ~= originalDB)
assert(preview.root.units.player:IsActive() and preview.root.units.target:IsActive())
for _, n in ipairs({ 1, 5, 20, 40 }) do
    preview.sizes[n]:Click()
    assert(preview.count == n)
end
preview.bossButton:Click()
preview.castButton:Click()
preview.castButton:Click()
local startIndex = preview.index
local seen = {}
for i = 1, #preview.choices do
    local entry = preview.choices[preview.index]
    assert(not seen[entry.value])
    seen[entry.value] = true
    local draft = preview.db
    assert(draft ~= originalDB and draft.general ~= originalDB.general and env.MSUF_DB == originalDB)
    assert(preview.root.units.player.spec.width == draft.player.width)
    local grid = preview.root.groups.raid
    if grid and grid:IsActive() then
        local firstFrame = grid:Frames()[1]
        assert(firstFrame.MSUFSpec.width == firstFrame:GetWidth(), "active raid tier leaked into the preview")
    end
    assert(M.setupPreviewKey("RIGHT"))
end
assert(preview.index == startIndex and #preview.choices >= 12)
assert(M.setupPreviewKey("LEFT"))
assert(M.setupPreviewKey("RIGHT"))
assert(M.setupPreviewKey("ESCAPE"))
assert(Inline(false) == preview and not preview.choices, "Escape did not restore the embedded scene")
assert(env.MSUF_DB == originalDB and Preset(mw) == suggested)
assert(raid._resolvedFrameScale == .1234, "preview wrote the active raid scale")
assert(mw.core.ProfileFields.Equal(originalDB, savedBefore), "preview changed live profile fields")
raid.layoutTiersEnabled, raid.tier40Width, raid.tier40Height, raid._resolvedFrameScale = tiers, oldWidth, oldHeight, oldScale
-- Corrupt entries cannot trap either arrow or apply the previous draft.
local openTrial = assert(Button(mw, "home", "Try on"))
openTrial:Click()
local broken = preview.choices[preview.index + 1]
local compact = broken.compact
broken.compact = "MSUF3:invalid"
assert(M.setupPreviewKey("RIGHT") and not preview.db and not preview.keep._msuf2Enabled)
broken.compact = compact
assert(M.setupPreviewKey("LEFT") and preview.db)
local privateRoot = preview.root
mw.core.Util.InCombat("PLAYER_REGEN_DISABLED")
mw.core.EventBus:Publish("PLAYER_REGEN_DISABLED")
assert(not preview:IsShown() and not privateRoot:IsActive() and not preview.identity)
mw.core.Util.InCombat("PLAYER_REGEN_ENABLED")
mw.core.EventBus:Publish("PLAYER_REGEN_ENABLED")
assert(not preview:IsShown() and not M.setupPreviewKey)
openTrial:Click()
assert(M.setupPreviewKey("RIGHT") and preview.db)
local selected = preview.choices[preview.index].value
preview.keep:Click()
assert(Preset(mw) == selected and selected ~= suggested and env.MSUF_DB == originalDB)
openTrial:Click()
assert(M.setupPreviewKey("LEFT"))
preview.keep:Click()
assert(Preset(mw) == suggested)
if mw.core.Client.IsRetail then
    local link = mw.core.SuiteLink
    local can, present, presets = link.CanPreviewSetup, link.CanContinueSetup, link.SetupFramePresets
    link.CanPreviewSetup, link.CanContinueSetup = function() return true end, function() return true end
    -- With no Suite payload the host supplies raw presets. These need the
    -- cold projection hints, including the fitted portrait and art layers.
    link.SetupFramePresets = function() return nil end
    assert(M.OpenUnitFrameSetup())
    mw:RunTimers()
    Inline(true)
    assert(Button(mw, "home", "Try on")):Click()
    CheckToolbar(preview)
    local tested = 0
    for i = 1, #preview.choices do
        local item = preview.choices[preview.index]
        if item.key then
            tested = tested + 1
            assert(preview.modules and #preview.modules > 0 and preview.slots[1]:IsShown(), item.key)
            local scene = preview.modules
            assert(preview.count == (scene.raid and scene.raid.count or 5) and preview.boss == (scene.boss ~= nil), item.key)
            for _, key in ipairs({ "player", "target", "focus", "pet", "boss1", "targettarget" }) do
                local rect = scene[key == "boss1" and "boss" or key]
                local unit = preview.root.units[key]
                if rect and unit and unit:IsActive() then
                    local frame = unit:Frame()
                    assert(frame:GetWidth() == rect.width and frame:GetHeight() == rect.height, item.key .. " fitted " .. key)
                end
            end
            if item.key == "nexus" then
                assert(preview.db.boss.portraitWidth == 26, "Nexus boss portrait fit")
            elseif item.key == "glow" then
                local player = preview.db.player
                assert(player.texLayer2Width == 188 and player.texLayer2Height == 39, "Glow health border fit")
                assert(player.texLayer3Width == 133 and player.texLayer3Height == 17, "Glow power border fit")
                assert(player.detachedPowerBarWidth == 128 and player.detachedPowerBarHeight == 12, "Glow power fit")
            elseif item.key == "yulu" then
                assert(preview.db.boss.portraitSizeOverride == 28, "Yulu boss portrait fit")
                for _, key in ipairs({ "player", "target" }) do
                    local row, sign = preview.db[key], key == "player" and -1 or 1
                    assert(row.portraitWidth == 40 and row.portraitHeight == 40 and row.portraitSizeOverride == 40,
                        key .. " portrait must use the same 1365 x 768 fit as the frame")
                    assert(row.portraitOffsetX == sign * 90 and row.portraitOffsetY == -7, key .. " portrait origin")
                    assert(row.texLayerWidth == 185 and row.texLayerHeight == 51 and row.texLayerOffsetX == sign * 23
                        and row.texLayerOffsetY == -7, key .. " portrait artwork")
                end
            end
            if scene.w1 then
                assert(preview.anchors.w1.parts[1]:GetHeight() == scene.w1.config.barHeight, item.key .. " cached meter")
            end
            preview.moduleButton:Click()
            assert(not preview.moduleLayer:IsShown())
            preview.moduleButton:Click()
            assert(preview.moduleLayer:IsShown())
        else
            assert(not preview.modules and not preview.moduleButton:IsShown())
        end
        assert(M.setupPreviewKey("RIGHT"))
    end
    assert(tested == #catalog and privateRoot == preview.root)
    assert(M.setupPreviewKey("ESCAPE"))
    -- The Suite supplies a compact already fitted for this exact viewport.
    -- The nearest reference size in the cold catalog is 1536 x 864.
    local width, height = env.UIParent.GetWidth, env.UIParent.GetHeight
    env.UIParent.GetWidth, env.UIParent.GetHeight = function() return 1506 end, function() return 847 end
    local supplied
    for _, item in ipairs(catalog) do
        if item.key == "yulu" then
            local envelope = assert(mw.core.PublicGlobals.MSUF_TryDecodeCompactString(item.compact))
            local row = envelope.payload.player
            row.width, row.height, row.portraitWidth, row.portraitOffsetX = 146, 36, 44, -100
            supplied = { { name = item.name, key = item.key, recommended = true,
                compact = assert(mw.core.PublicGlobals.MSUF_EncodeCompactTable(envelope)) } }
        end
    end
    link.SetupFramePresets = function() return assert(supplied) end
    assert(M.OpenUnitFrameSetup(supplied[1].name))
    mw:RunTimers()
    local function Exact()
        local row = preview.db.player
        assert(row.width == 146 and row.height == 36 and row.portraitWidth == 44 and row.portraitOffsetX == -100,
            "a nearest-size hint overwrote the exact Suite fit")
    end
    Inline(true)
    Exact()
    assert(Button(mw, "home", "Try on")):Click()
    Exact()
    assert(M.setupPreviewKey("ESCAPE"))
    env.UIParent.GetWidth, env.UIParent.GetHeight = width, height
    link.CanPreviewSetup, link.CanContinueSetup, link.SetupFramePresets = can, present, presets
    assert(M.OpenUnitFrameSetup(suggested))
    mw:RunTimers()
end
assert(Button(mw, "home", "Import a profile")):Click()
mw:RunTimers()
assert(M.activeKey == "profiles" and first:GetState().status == "active")
M.Widgets.EnsureSectionContent(M.cache.profiles.sections.profiles_io)
mw:RunTimers()
-- The import of the setup makes a new profile: the name is there, only the text is missing.
assert(M.profileImportNewName == "Imported profile", "the setup asks for a name before it imports: " .. tostring(M.profileImportNewName))
do -- Typing a name does not submit the import, even when the other layout opens.
    local function Field(title)
        local io = M.cache.profiles.sections.profiles_io
        assert(M.Widgets.EnsureSectionContent(io))
        mw:RunTimers()
        return assert(Find(io, function(widget)
            return widget:GetObjectType() == "EditBox" and widget._msuf2Title
                and widget._msuf2Title:GetText() == title and widget:IsVisible()
        end))
    end
    local function Resize()
        mw.win.maximizeButton:Click()
        for _ = 1, 10 do
            local anim = mw.win._msuf2WindowLayoutAnim
            if not anim then break end
            MenuWorld.FireScript(anim.driver, "OnUpdate", .15)
        end
        mw:RunTimers()
        assert(not mw.win._msuf2WindowLayoutAnim)
        return Field("New profile name")
    end
    local function Edit(box, value, cancel)
        MenuWorld.FireScript(box, "OnEditFocusGained")
        box:SetText(value)
        MenuWorld.FireScript(box, "OnTextChanged", true)
        if cancel then MenuWorld.FireScript(box, "OnEscapePressed") end
        MenuWorld.FireScript(box, "OnEditFocusLost")
    end
    local function BlurBeforeNotification(box, value)
        MenuWorld.FireScript(box, "OnEditFocusGained")
        box:SetText(value)
        MenuWorld.FireScript(box, "OnEditFocusLost")
    end
    local normal = Field("New profile name")
    assert(normal:GetText() == "Imported profile")
    Edit(normal, "West")
    M.Refresh()
    assert(normal:GetText() == "West")
    BlurBeforeNotification(normal, " North ")
    local large = Resize()
    assert(large ~= normal and large:GetText() == " North ", "lost import name on maximize: " .. large:GetText())
    Edit(large, "East")
    MenuWorld.FireScript(normal, "OnTextChanged", true)
    MenuWorld.FireScript(normal, "OnEditFocusLost")
    M.Refresh()
    assert(large:GetText() == "East" and M.profileImportNewName == "East", "hidden editor replaced a newer name")
    Edit(large, " North ")
    Edit(large, "Discard", true)
    assert(Resize() == normal and normal:GetText() == " North ")
    Edit(normal, "")
    assert(Resize() == large and large:GetText() == "")
    Edit(large, "South")
    assert(Resize() == normal and normal:GetText() == "South")
    assert(not env.MSUF_GlobalDB.profiles.South and M.profileImportCreateNew)

    -- Edit the target one tick before apply, before the text notification arrives.
    local blob = Field("Profile string")
    local payload = assert(mw.core.PublicGlobals.MSUF_ExportSelectionToString("all"))
    blob:SetText(payload)
    MenuWorld.FireScript(blob, "OnEditFocusLost")
    mw:RunTimers()
    assert(M.profileImportString == payload)
    local submit = assert(Button(mw, "profiles", "Import new profile"))
    for _, action in ipairs({ "blur", "Enter" }) do
        Edit(normal, "  Old  ")
        PendingImport(mw, submit, "Old")
        if action == "Enter" then
            MenuWorld.FireScript(normal, "OnEditFocusGained")
            normal:SetText("New")
            MenuWorld.FireScript(normal, "OnEnterPressed")
        else
            BlurBeforeNotification(normal, "New")
        end
        M.Refresh()
        MenuWorld.FireScript(normal, "OnTextChanged", true)
        mw:RunTimers()
        assert(not env.MSUF_GlobalDB.profiles.Old and not env.MSUF_GlobalDB.profiles.New, action .. " imported a pending target")
        assert(normal:GetText() == "New" and M.profileImportNewName == "New" and submit:IsEnabled())
    end
end
assert(Button(mw, "profiles", "Back to setup")):Click()
mw:RunTimers()
assert(M.activeKey == "home" and Preset(mw) == suggested and (Button(mw, "home", "Skip") ~= nil) == steps,
    "Back to setup dropped the recommended layout: " .. tostring(Preset(mw)))
-- A fight closes the menu but is no answer: the first setup comes back where it was, on its presets and in its import.
-- These worlds have loaded Options themselves: the launcher asks the client for it.
local function OptionsLoaded(menu)
    local addons = menu.env.C_AddOns
    local isLoaded = addons.IsAddOnLoaded
    addons.IsAddOnLoaded = function(name)
        if name == "MidnightSimpleUnitFrames_Options" then return true, true end
        return isLoaded(name)
    end
end
local function Fight(menu)
    menu.world:EnterCombat()
    menu:RunTimers()
    assert(not menu.M.frame:IsShown(), "the menu stays open in combat")
    menu.world:LeaveCombat()
    menu:RunTimers()
    return menu.M.frame:IsShown()
end
do
    OptionsLoaded(mw)
    local picker = Button(mw, "home", "Try on"):GetParent().picker
    if not picker.rows[2]:IsVisible() then picker.toggle:Click() end
    assert(picker.rows[2]:IsVisible(), "MSUF Default cannot be reached before combat")
    picker.rows[2]:Click()
    assert(Fight(mw) and M.activeKey == "home" and Preset(mw) == "default", "the fight ended the first setup")
    assert(Button(mw, "home", "Import a profile")):Click()
    mw:RunTimers()
    assert(Fight(mw) and M.activeKey == "profiles", "the fight ended the import of the first setup")
    assert(Button(mw, "profiles", "Back to setup")):Click()
    mw:RunTimers()
    assert(Preset(mw) == "default")
    -- A menu the player closed stays closed, also after the next fight.
    M.HideSlashMenuAndMinibar(M.frame)
    mw.world:EnterCombat()
    mw.world:LeaveCombat()
    mw:RunTimers()
    assert(not M.frame:IsShown(), "a fight opened the closed menu")
    assert(M.OpenUnitFrameSetup(suggested))
    mw:RunTimers()
    assert(Preset(mw) == suggested)
    -- After a reload the setup waits behind its button. Opened there, it is a page like any other.
    local later = Open({ MSUF_GlobalDB = M.DeepCopy(env.MSUF_GlobalDB), MSUF_DB = M.DeepCopy(env.MSUF_DB),
        PlaySoundFile = function() return true end })
    later.core.Lifecycle.Bound = true
    OptionsLoaded(later)
    assert(later.M.OpenUnitFrameSetup())
    later:RunTimers()
    assert(Preset(later) and not Fight(later), "a setup the player opened came back after the fight")
end

assert(Button(mw, "home", "Full setup")):Click()
mw:RunTimers()
local function SetField(title, choice)
    local widget = assert(Find(M.cache.home.wrapper, function(w)
        return w._msuf2OnValueChanged and w._msuf2Title and w._msuf2Title:GetText() == title
    end), title)
    widget:SetValue(choice)
    widget._msuf2OnValueChanged(choice)
end
SetField("Pet", "off")
-- What the quick setup (Retail and Forever) chose first, the full setup may change, and it stays changed.
if steps then
    local function Field(title)
        return assert(Find(M.cache.home.wrapper, function(w)
            return w._msuf2OnValueChanged and w._msuf2Title and w._msuf2Title:GetText() == title
        end), title)
    end
    local function Go(...)
        for _, label in ipairs({ ... }) do assert(Button(mw, "home", label), label):Click() mw:RunTimers() end
    end
    Go("Back", "Quick setup")
    SetField("Party", "off")
    Go("Back", "Full setup", "Next", "Next")
    assert(Field("Party Frames"):GetValue() == "off")
    SetField("Party Frames", "on")
    Go("Back", "Back", "Back", "Full setup", "Next", "Next")
    assert(Field("Party Frames"):GetValue() == "on", "Back to the presets dropped a choice of the full setup")
    SetField("Party Frames", "preset")
    Go("Back", "Back", "Back", "Quick setup")
    SetField("Party", "preset")
    Go("Back", "Full setup")
end
-- Back to the presets and in again: the choice is still set. The presets alone do not take along what they do not show.
assert(Button(mw, "home", "Back")):Click()
mw:RunTimers()
assert(Button(mw, "home", "Try on")):Click()
assert(preview.db.pet.enabled ~= false, "the presets take along a hidden choice")
assert(M.setupPreviewKey("ESCAPE"))
assert(Button(mw, "home", "Full setup")):Click()
mw:RunTimers()
assert(Find(M.cache.home.wrapper, function(w) return w._msuf2Title and w._msuf2Title:GetText() == "Pet" end):GetValue() == "off",
    "Back to the presets dropped the frame choices")
assert(Button(mw, "home", "Next")):Click()
mw:RunTimers()
SetField("Power Bar", "off")
SetField("Class Power", "off")
SetField("Player Castbar", "off")
assert(Button(mw, "home", "Back")):Click()
mw:RunTimers()
assert(Button(mw, "home", "Next")):Click()
mw:RunTimers()
assert(Button(mw, "home", "Next")):Click()
mw:RunTimers()
-- "Profile colors" is painted like the preset, also after another one was tried on here.
do
    local paint, painted, samples = M.EditorTiles.PaintMode, {}, {}
    local Methods = mw.world.widgets.Methods
    local gradient, vertex = Methods.SetGradient, Methods.SetVertexColor
    Methods.SetGradient = function(self, _, from, to) self.shown = { from.r, from.g, from.b, to.r, to.g, to.b } end
    Methods.SetVertexColor = function(self, ...) self.shown = { ... } end
    M.EditorTiles.PaintMode = function(tile, mode, ...)
        painted[mode] = (painted[mode] or 0) + 1
        paint(tile, mode, ...)
        samples[#samples + 1] = tile.sample
    end
    assert(Button(mw, "home", "Back")):Click()
    mw:RunTimers()
    assert(Button(mw, "home", "Next")):Click()
    mw:RunTimers()
    assert(not painted.profile and painted.class > painted.dark, "Profile colors is not the preset's own mode")
    painted, samples = {}, {}
    assert(Button(mw, "home", "Try on")):Click()
    while preview.choices[preview.index].key ~= "modernDark" do assert(M.setupPreviewKey("RIGHT")) end
    local shared, party = preview.db.general, preview.db.gf_party
    preview.keep:Click()
    assert(not painted.profile and painted.dark > painted.class, "Profile colors kept the colors of the preset before")
    -- Five tiles for the unit frames, then five for the group frames; the first is "Profile colors", the second "Dark mode".
    local function Same(texture, message, ...)
        for index, value in ipairs({ ... }) do
            assert(math.abs(texture.shown[index] - value) < .0005, message .. ": " .. table.concat(texture.shown, " "))
        end
    end
    assert(#samples == 10 and shared.healthGradientLowR ~= 1, "Modern Dark has its own gradient")
    Same(samples[1].low, "Profile colors shows another gradient than the preset", shared.healthGradientLowR, shared.healthGradientLowG,
        shared.healthGradientLowB, shared.healthGradientMidR, shared.healthGradientMidG, shared.healthGradientMidB)
    Same(samples[2].fill, "Dark mode shows another profile's color", shared.darkBarR, shared.darkBarG, shared.darkBarB)
    Same(samples[6].fill, "the group's Profile colors are not the preset's", party.gfDarkR or shared.darkBarR,
        party.gfDarkG or shared.darkBarG, party.gfDarkB or shared.darkBarB)
    M.EditorTiles.PaintMode, Methods.SetGradient, Methods.SetVertexColor = paint, gradient, vertex
    -- Group frames that follow All frames: the picture of a draft has its health gradient too.
    local draft = M.DeepCopy(env.MSUF_DB)
    draft.general.barMode, draft.general.enableHealthGradient, draft.gf_party.gfBarMode = "gradient", true, nil
    assert(mw.core.GF.CompileSpecFromConf("party", draft.gf_party, nil, draft.general).health.mode == "gradient",
        "the draft's group frames lose the shared health gradient")
    assert(Button(mw, "home", "Try on")):Click()
    while preview.choices[preview.index].value ~= suggested do assert(M.setupPreviewKey("RIGHT")) end
    preview.keep:Click()
end
SetField("Party Frames", "on")
assert(Button(mw, "home", "Try on")):Click()
assert(preview == M.setupPreview and preview.db.pet.enabled == false and preview.db.gf_party.enabled == true)
assert(preview.db.player.showPowerBar == false and preview.db.bars.showClassPower == false)
assert(not preview.root.units.pet:IsActive() and not preview.root.surfaces["Castbar:player"]:IsActive())
assert(M.setupPreviewKey("ESCAPE") and env.MSUF_DB == originalDB)
assert(Button(mw, "home", "Apply and reload")):Click()
mw:RunTimers()
assert(first:GetState().status == "completed" and env.MSUF_ActiveProfile ~= "Default")
local after = Open({ MSUF_GlobalDB = env.MSUF_GlobalDB, MSUF_DB = env.MSUF_DB, MSUF_ActiveProfile = env.MSUF_ActiveProfile })
assert(greetings == 1 and finished == 1, "setup navigation or a regular Dashboard replayed the greeting, or the finish stayed silent")
assert(after.env.MSUF_ActiveProfile == env.MSUF_ActiveProfile, "the reload changed the profile")
local installed = after.env.MSUF_DB
assert(not after.M.IsPromptShown("MSUF2_MENU_STYLE_8"), "fresh setup reload offered the menu choice")
assert(after.M.Theme.menuAppearancePreset == defaultMenu, "fresh profile lost its menu default after reload")
assert(installed.pet.enabled == false and installed.gf_party.enabled == true)
assert(installed.player.showPowerBar == false and installed.bars.showClassPower == false)
assert(installed.general.enablePlayerCastbar == false and installed.general.castbarPlayerBackend == "FORCE_OFF")
assert(suggested == "Modern Raid UI" and installed.general.barMode == "class", "recommended setup restored dark mode")
assert(installed.player.healthColorMode ~= "DARK" and installed.gf_party.gfBarMode ~= "dark")
assert(installed.classColors.MAGE.r == after.env.RAID_CLASS_COLORS.MAGE.r * .75, "setup lost the darker palette")
assert(after.env.MSUF_DB.general.slashMenuScale == seeded,
    "the menu fills the screen after the setup: " .. tostring(after.env.MSUF_DB.general.slashMenuScale))
assert(after.env.MSUF_DB.general._fontScopeKey == nil, "Global Font opens on the preset author's last frame, not on All frames")
-- One fit only: a later choice of 100% stays.
after.env.MSUF_DB.general.slashMenuScale = 0.8
local again = Open({ MSUF_GlobalDB = after.env.MSUF_GlobalDB, MSUF_DB = after.env.MSUF_DB, MSUF_ActiveProfile = after.env.MSUF_ActiveProfile })
assert(not mw.core.HostAPI.PlaySetupSound(), "Suite handoff replayed the first setup sound")
local intro = after.core.EditModeController.LogoIntro
after.core.Util.InCombat("PLAYER_REGEN_DISABLED")
assert(not intro.Play() and not after.core.HostAPI.PlaySetupSound() and greetings == 1, "combat consumed the greeting")
after.core.Util.InCombat("PLAYER_REGEN_ENABLED")
local methods = after.world.widgets.Methods
local createGroup, light, reveal = methods.CreateAnimationGroup
methods.CreateAnimationGroup = function(region, ...)
    local group = createGroup(region, ...)
    if region:GetObjectType() == "Texture" then light = group else reveal = group end
    return group
end
assert(intro.Play() and greetings == 2, "first Edit Mode after reload did not play the greeting")
methods.CreateAnimationGroup = createGroup
local overlay, flip = light:GetParent(), light.animations[1]
assert(overlay:GetTexture():match("MSUF_EditModeLichtlauf%.png$") and overlay.blendMode == "ADD", "missing Lichtlauf overlay")
assert(flip:GetObjectType() == "FlipBook" and flip.flipBookRows == 16 and flip.flipBookColumns == 16
    and flip.flipBookFrames == 228 and flip:GetDuration() == 3.8, "Lichtlauf must follow the 60 fps Moonwell master")
assert(light:IsPlaying() and reveal:IsPlaying())
reveal:GetScript("OnFinished")(reveal)
assert(not light:IsPlaying() and not reveal:IsPlaying() and not overlay:GetTexture(), "the intro retained its light sheet")
intro.Stop()
assert(not intro.Play() and greetings == 2, "stopping the intro reset it")
assert(not after.core.HostAPI.PlaySetupSound() and greetings == 2, "Suite setup repeated the greeting")
assert(again.env.MSUF_DB.general.slashMenuScale == 0.8, "a later choice of 100% was fitted again")

local general = again.env.MSUF_DB.general
general.muteMenuSounds, general.reduceMotion = true, true
assert(not again.core.EditModeController.LogoIntro.Play() and greetings == 2, "menu sound or motion preference ignored")
general.muteMenuSounds, general.reduceMotion = nil, nil
M = again.M
M.SelectPage("profiles")
again:RunTimers()
M.RunWithHistory("Test width", "test:width", function() M.SetUnitValue("player", "width", 301, "MSUF2_FRAME_SIZE") end)
local undo = #M.historyUndo
assert(undo > 0)
local input = assert(Find(M.cache.profiles.wrapper, function(widget)
    return widget:GetObjectType() == "EditBox" and widget._msuf2Title and widget._msuf2Title:GetText() == "New profile name"
end), "no profile name field")
input:SetText("Default")
assert(Button(again, "profiles", "Copy current profile")):Click()
again:RunTimers()
assert(#M.historyUndo == undo, "a refused profile copy dropped the undo steps")
-- An import into the current profile has no target name, even in the same page entry.
for _, event in ipairs({ "OnEditFocusLost", "OnTextChanged" }) do
    local section = M.cache.profiles.sections.profiles_io
    assert(M.Widgets.FocusCollapsibleSection(section) and M.Widgets.EnsureSectionContent(section))
    again:RunTimers()
    local function Control(suffix)
        for _, widget in ipairs(M.cache.profiles.searchWidgets) do
            local record = widget._msuf2RuntimeControlRecord
            if record and record.controlId:sub(-#suffix) == suffix then return widget end
        end
        error("missing " .. suffix)
    end
    local mode, name, blob = Control("import.create.new.mode"), Control("import.new.profile.name"), Control("import.export.buffer")
    if not M.profileImportCreateNew then mode:Click() again:RunTimers() end
    assert(name:IsVisible())
    blob:SetText(assert(again.core.PublicGlobals.MSUF_ExportSelectionToString("all")))
    MenuWorld.FireScript(blob, "OnEditFocusLost")
    again:RunTimers()
    MenuWorld.FireScript(name, "OnEditFocusGained")
    name:SetText("Late")
    if event == "OnEditFocusLost" then MenuWorld.FireScript(name, "OnTextChanged", true)
    else MenuWorld.FireScript(name, "OnEditFocusLost") end
    mode:Click()
    again:RunTimers()
    assert(not M.profileImportCreateNew and not name:IsVisible())
    local job = PendingImport(again, assert(Button(again, "profiles", "Import to current profile")), nil)
    local step, applies = job.Step, 0
    job.Step = function(self, ...)
        if self.phase == "apply" then applies = applies + 1 end
        return step(self, ...)
    end
    MenuWorld.FireScript(name, event, true)
    again:RunTimers()
    assert(applies == 1 and job.ok, event .. " interrupted current-profile import: " .. applies)
end

-- Closing during the focus hold cancels its fade timer on a retained page.
do
    local page = M.cache.profiles
    local entry = page.sections.profiles_management._msuf2CollapsibleEntry
    local function Focus()
        local frame = page.context._msuf2OpenSectionFrame
        for i = 1, 30 do
            if not frame or not frame:IsShown() then break end
            again.world.widgets:AdvanceTime(1 / 60)
            MenuWorld.FireScript(frame, "OnUpdate", 1 / 60)
        end
        assert(not frame or not frame:IsShown())
        again:RunTimers()
        assert(Button(again, "profiles", "Switch profile")):Click()
        for i = 1, 100 do
            if entry._msuf2FocusFlash and entry._msuf2FocusFlash:IsShown() then break end
            assert(again:RunTimers(1) == 1, "missing profile focus timer")
        end
        local flash = assert(entry._msuf2FocusFlash)
        assert(flash:IsShown() and flash:GetAlpha() > 0 and M.MenuRuntime:PendingTaskCount() > 0)
        return flash
    end
    for _, reduced in ipairs({ false, true }) do
        general.reduceMotion = reduced
        local flash = Focus()
        again.world.widgets:AdvanceTime(0.05)
        again.win.closeButton:Click()
        assert(not again.win:IsShown() and M.MenuRuntime:PendingTaskCount() == 0)
        assert(M.Open("profiles") ~= false)
        again:RunTimers()
        assert(M.cache.profiles == page and M.activeKey == "profiles" and entry._msuf2FocusFlash == flash)
        assert(not flash:IsShown() and flash:GetAlpha() == 0, "profile header stayed highlighted after reopen")
        assert(Focus() == flash)
        again:RunTimers()
        local fade = assert(flash._msuf2AlphaFade)
        assert(fade:IsPlaying())
        fade:GetScript("OnFinished")(fade)
        assert(not flash:IsShown() and flash:GetAlpha() == 0, "subsequent focus did not fade")
    end
    general.reduceMotion = nil
end
print("menu_first_setup_return_smoke " .. flavor .. ": ok")
