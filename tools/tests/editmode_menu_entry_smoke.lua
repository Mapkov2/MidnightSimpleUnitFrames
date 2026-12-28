-- Real Focus, Quick and AuraPopup entries must reuse controls and re-read profiles.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor, route = arg[2] or "Mainline", arg[3] or "focus"
local Open = assert(loadfile(root .. "/tools/tests/menu_entry_view_world.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true })
local M, core, env = mw.M, mw.core, mw.env
local em = assert(core.PublicGlobals.MSUF_EM2)
local function Settle() mw:RunTimers() M.Theme.StopAllMenuAnimations() end
local function Visit()
    if route == "focus" then
        em.Focus.SetSelection("player", "frame", nil, { menu = false })
        assert(em.Focus.OpenFullSettings("uf_player"))
    elseif route == "quick" then
        core.PublicGlobals.MSUF_EM2_Menu2Style.QuickPopup.OpenPage("uf_player")
    else
        core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "custom1")
        assert(em.AuraPopup.Open("player"))
        assert(env.MSUF_EM2_AuraPopup).unitAurasBtn:Click()
        assert(M.cache.uf_editor.editorUI.inspectedKey == "Custom container 1", "popup lost selected custom lane")
    end
    Settle()
    assert(M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI.scope == "player", "entry opened wrong page")
end
Visit()
-- Warm the native disabled-reason overlay as well as the page before measuring.
M.EnsureDB().player.enabled = false
M.MarkMenuDataDirty()
Visit()
M.EnsureDB().player.enabled = true
M.MarkMenuDataDirty()
Visit()
local entry, frames = M.cache.uf_editor, mw:Frames()
local ui = assert(entry.editorUI)
local part = assert(ui.partByKey["Whole frame"])
-- The frame's switch: the pinned row of the parts list, or the Whole frame row of the home list.
local control = assert((ui.homes and ui.visibleByKey["Whole frame"] or ui.pinned).presence)
assert(control:IsVisible() and ui.mod.adapter.BindPresence(ui, part, control), "real Enable switch missing")
for cycle = 1, 4 do
    -- Replace the profile root, as a profile switch does; do not call a menu refresher here.
    local db = M.DeepCopy(M.EnsureDB())
    db.player.enabled = cycle % 2 == 0
    env.MSUF_GlobalDB.profiles[env.MSUF_ActiveProfile] = db
    env.MSUF_DB = db
    Visit()
    assert(M.cache.uf_editor == entry, "Edit Mode entry discarded the warmed page")
    assert(control._msuf2CommandAction.get() == db.player.enabled, "entry getter retained old profile")
    assert(control:GetChecked() == db.player.enabled, "entry displayed old profile value")
end
assert(mw:Frames() == frames, route .. ": warmed shell entry grew " .. (mw:Frames() - frames) .. " frames")
if route == "focus" then
    -- Exercise the actual timer and launcher on a demand-load boundary. Keep
    -- the mounted Options graph and vary only the simulated client loader.
    local addons, options = env.C_AddOns, "MidnightSimpleUnitFrames_Options"
    local isLoaded, load = addons.IsAddOnLoaded, addons.LoadAddOn
    local ready, refuse
    addons.IsAddOnLoaded = function(name)
        if name == options then return ready, ready end
        return isLoaded(name)
    end
    addons.LoadAddOn = function(name)
        assert(name == options)
        ready = not refuse
        return ready
    end
    local function Request()
        ready = false
        em.Focus.SetSelection("player", "power", "right", { menu = false })
        return em.Focus.OpenFullSettings()
    end
    local function NoPendingFocus()
        assert(not core.PublicGlobals.MSUF_EM2_MenuFocusRequest, "aborted edit entry retained a stale part")
    end
    local prior = ui.inspectedKey
    assert(prior == "Whole frame")
    assert(Request() and ready)
    mw.world.widgets:SetCombat(true)
    Settle()
    mw.world.widgets:SetCombat(false)
    NoPendingFocus()
    core.PublicGlobals.MSUF_EM2_Menu2Style.QuickPopup.OpenPage("uf_player")
    Settle()
    assert(ui.inspectedKey == prior, "cancelled edit entry stole a normal page open")

    assert(Request())
    assert(core.OpenOptionsFromLauncher("home"))
    Settle()
    NoPendingFocus()
    assert(M.activeKey == "home", "superseded edit entry won over the latest page")

    assert(Request())
    em.Focus.SetSelection("player", "hp", "center", { menu = false })
    assert(em.Focus.OpenFullSettings())
    Settle()
    assert(ui.inspectedKey == "HP Text" and ui.inspectedSetting.textSlot == "center",
        "the next request on the same page lost its text slot")

    assert(Request())
    em.Focus.SetSelection("gf_raid", "hp", "left", { menu = false })
    assert(em.Focus.OpenFullSettings())
    Settle()
    local group = assert(M.cache.gf_editor.editorUI)
    assert(group.scope == "raid" and group.inspectedKey == "Health text"
        and group.inspectedSetting.textSlot == "left", "cancelled the newer edit entry")
    assert(Request())
    assert(core.Util.InCombat("PLAYER_REGEN_DISABLED"))
    Settle()
    core.Util.InCombat("PLAYER_REGEN_ENABLED")
    NoPendingFocus()
    refuse = true
    assert(not Request())
    NoPendingFocus()
    addons.IsAddOnLoaded, addons.LoadAddOn = isLoaded, load

    local config = assert(em.Registry.Get("castbar_player"))
    local function Rect(left, right, bottom, top)
        return {
            GetLeft = function() return left end, GetRight = function() return right end,
            GetBottom = function() return bottom end, GetTop = function() return top end,
            GetEffectiveScale = function() return 1 end, IsVisible = function() return true end,
        }
    end
    local cast = Rect(10, 210, 10, 30)
    cast.timeText, cast.castText = Rect(160, 200, 15, 25), Rect(20, 100, 15, 25)
    config.getFrame, config.isEnabled = function() return cast end, function() return true end
    local scale = env.UIParent:GetEffectiveScale()
    env.GetCursorPosition = function() return 180 * scale, 20 * scale end
    assert(em.State.Enter("player"))
    em.Movers.Show()
    local mover = assert(em.Movers.Get("castbar_player"))
    local sampleMoves = 0
    core.PublicGlobals.MSUF_EM2_SetPreviewNudgeTarget({ Nudge = function() sampleMoves = sampleMoves + 1 end })
    mover:GetScript("OnClick")(mover, "RightButton")
    em.Nudge.By(1, 0)
    assert(em.State.GetUnitKey() == "castbar_player" and sampleMoves == 0, "a right click left the arrow keys on the selection before it")
    Settle()
    assert(M.cache.uf_editor.editorUI.inspectedKey == "Castbar time", "right-clicking the displayed timer did not open its component")
    assert(core.PublicGlobals.MSUF_EM2_MenuFocusRequest.consumed, "the Options route did not consume the exact component")
    em.Movers.Hide()

    local scope = M.SupportsFrameScope("boss") and "boss" or "target"
    local function CheckEditor(page, unit, part)
        Settle()
        local editor = M.cache[page] and M.cache[page].editorUI
        assert(M.activeKey == page and editor.scope == unit and editor.inspectedKey == part,
            unit .. " > " .. part .. " opened " .. M.activeKey .. " > " .. tostring(editor and editor.inspectedKey))
        return editor
    end
    do
        local power = em.Registry.Get("power_player")
        local get = power.getFrame
        local bar = env.CreateFrame("Frame", nil, env.UIParent)
        bar:SetSize(150, 12)
        bar:SetPoint("CENTER")
        power.getFrame = function() return bar end
        assert(em.ResourcePopup.Open("power_player"))
        env.MSUF_EM2_ResourcePopup.settingsBtn:Click()
        CheckEditor("uf_editor", "player", "Power")
        em.State.Exit("test")
        Settle()
        local function EnterPart(part, key, available, reduced, direct)
            assert(M.EditorPilot.Open("player", part))
            CheckEditor("uf_editor", "player", part)
            local cfg = assert(em.Registry.Get(key))
            local enabled, source = cfg.isEnabled, cfg.getFrame
            cfg.isEnabled, cfg.getFrame = function() return true end, function() if available then return bar end end
            local motion, flash, lit = M.Theme.ReducedMotionEnabled, M.Theme.PlayNeonFlash
            M.Theme.ReducedMotionEnabled = function() return reduced end
            M.Theme.PlayNeonFlash = function(mover) if mover._barKey then lit = mover._barKey end end
            if direct then
                assert(em.State.Enter("player") and M.ParkMenuForEditMode())
            else
                M.frame.status.editModeButton:Click("LeftButton")
            end
            Settle()
            local expected = available and not direct and key or "player"
            assert(em.State.GetUnitKey() == expected, part .. " did not select " .. expected)
            if not reduced then
                local driver = M.frame._msuf2WindowLayoutDriver
                driver:GetScript("OnUpdate")(driver, 1)
            end
            assert(not M.frame._msuf2EditTarget and ((reduced and not lit) or lit == expected and not reduced),
                part .. " marked " .. tostring(lit) .. " instead of " .. expected)
            em.State.Exit("test")
            Settle()
            M.Theme.ReducedMotionEnabled, M.Theme.PlayNeonFlash = motion, flash
            cfg.isEnabled, cfg.getFrame = enabled, source
        end
        EnterPart("Power", "power_player", true)
        EnterPart("Power", "power_player", false)
        EnterPart("Castbar", "castbar_player", true)
        EnterPart("Class resource", "classpower", true)
        EnterPart("Castbar time", "castbar_player", true, true)
        EnterPart("Castbar", "castbar_player", true, false, true)
        power.getFrame = get
        assert(em.State.Enter("player"))
    end
    for _, lane in ipairs({ "debuff", "buff" }) do
        local part = lane == "debuff" and "Debuffs" or "Buffs"
        em.Focus.SetSelection(scope, "auras", lane, { menu = false })
        em.HUD.OpenSelectedSettings()
        CheckEditor("uf_editor", scope, part)
        core.ExportPublic("MSUF_EM2_ActiveAuraGroup", lane)
        assert(em.AuraPopup.Open(scope))
        core.ExportPublic("MSUF_EM2_ActiveAuraUnit", scope)
        em.Focus.SetSelection("player", "frame", nil, { menu = false })
        em.HUD.OpenSelectedSettings()
        CheckEditor("uf_editor", scope, part)
        env.MSUF_EM2_AuraPopup.unitAurasBtn:Click()
        CheckEditor("uf_editor", scope, part)
    end
    assert(em.AuraPopup.Open(scope))
    env.MSUF_EM2_AuraPopup.generalAurasBtn:Click()
    CheckEditor("frame_defaults", "all frames", "Auras")

    for _, detail in ipairs({ { "hp", "right", "Health text", "HP Text" }, { "power", "left", "Power text", "Power Text" } }) do
        em.Focus.SetSelection(scope, detail[1], detail[2], { menu = false })
        em.HUD.OpenSelectedSettings()
        local unit = CheckEditor("uf_editor", scope, detail[4])
        assert(unit.inspectedSetting and unit.inspectedSetting.textSlot == detail[2], "HUD lost unit text slot")
        em.Focus.SetSelection("gf_raid", detail[1], detail[2], { menu = false })
        em.HUD.OpenSelectedSettings()
        local group = CheckEditor("gf_editor", "raid", detail[3])
        assert(group.inspectedSetting and group.inspectedSetting.textSlot == detail[2], "HUD lost group text slot")
    end
    em.Focus.SetSelection("gf_raid", "frame", nil, { menu = false })
    core.PublicGlobals.MSUF_EM2_ShowGFPopup("raid")
    local sizes
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame.frameName == "MSUF_EM2_GFPopup_raid" then sizes = frame end
    end
    assert(sizes and sizes:IsShown(), "Raid size popup missing")
    em.HUD.OpenSelectedSettings()
    CheckEditor("gf_editor", "raid", "Whole group")
    assert(not sizes:IsShown(), "Raid size popup covers full settings")
    core.PublicGlobals.MSUF_EM2_ShowGFPopup("raid")
    assert(sizes:IsShown() and em.Focus.OpenElement("gf_raid", "hp", "right"))
    CheckEditor("gf_editor", "raid", "Health text")
    assert(not sizes:IsShown(), "Raid size popup covers the selected element")
    local function ClickGroup(label, part)
        core.PublicGlobals.MSUF_EM2_ShowGFPopup("raid")
        for _, frame in ipairs(mw.world.widgets.frames) do
            if frame.frameName == "MSUF_EM2_GFPopup_raid" then
                for _, button in ipairs({ frame:GetChildren() }) do
                    if button:GetText() == label then
                        button:Click("LeftButton")
                        CheckEditor("gf_editor", "raid", part)
                        return
                    end
                end
            end
        end
        error("missing raid popup button " .. label)
    end
    ClickGroup("Dispel", "Dispel")
    ClickGroup("Status", "Status icons")
    ClickGroup("Auras", "Auras")
    ClickGroup("Open Raid Frames settings", "Whole group")

    for _, id in ipairs({ "combat_state", "combat_timer", "combat_state" }) do
        local key = "external:msuf_gameplay:" .. id
        em.Focus.SetSelection(key, nil, nil, { menu = false })
        assert(em.Focus.OpenFullSettings(), key .. " settings unavailable")
        Settle()
        local section = M.cache.gameplay.sections["gameplay_" .. id:match("_(%a+)$")]
        assert(M.activeKey == "gameplay" and section._msuf2CollapsibleEntry.open and section:IsVisible()
            and core.PublicGlobals.MSUF_EM2_MenuFocusRequest.consumed, key .. " did not reveal its options")
    end

    -- Entered beside the open window, Edit Mode marks the whole frame it starts on, whatever part the last session ended with.
    em.Popups.CloseAll()
    em.State.Exit()
    Settle()
    em.Focus.SetSelection("player", "auras", "buff", { menu = false })
    local start = assert(em.Registry.Get("target"))
    start.getFrame, start.isEnabled = function() return cast end, function() return true end
    assert(M.frame:IsShown() and em.State.Enter("target") and em.HUDDock.menuPaused)
    em.Movers.Show()
    local key, component = em.Focus.GetSelection()
    assert(key == "target" and component == nil, "Edit Mode started on Target > " .. tostring(component))
    assert(em.Movers.Get("target")._brd:GetFrameLevel() == 511, "the frame Edit Mode started on has no outline")

    -- "Only show this" on the element of another module pauses the unit samples until its popup closes, beside the window too.
    local at = { x = 0, y = 0 }
    assert(core.EditModeAPI.RegisterElement("test.chat", { id = "window", label = "Chat", getFrame = function() return cast end,
        captureState = function() return at end, restoreState = function() end, movePosition = function() end,
        getPosition = function() return at.x, at.y end, setPosition = function() return true end }))
    assert(em.HUD.UnitPageActive() and em.ExternalPopup.Open("external:test.chat:window"), "fixture: no samples or no popup")
    em.Focus.SetSelection("external:test.chat:window", nil, nil, { menu = false })
    em.Movers.SetSelectionOnly(true, true)
    assert(not em.HUD.UnitPageActive(), "the samples lie over the only element on show")
    em.Popups.CloseAll()
    em.HUD.RefreshControls()
    assert(em.HUD.UnitPageActive(), "the unit samples stayed off after the popup had closed")
    em.State.Exit()
elseif route == "quick" then
    local scope = M.SupportsFrameScope("boss") and "boss" or "target"
    assert(em.State.Enter("player"))
    local function FrameAction(label)
        local editor = M.EditorPilot.Open(scope, "Whole frame")
        editor.body:SetSize(1250, 540)
        editor.inspectorPanel:SetSize(380, 470)
        editor:Layout()
        editor:RefreshSelection()
        for _, button in ipairs(editor.actionButtons) do
            if button:IsShown() and button.action.label == label then
                button:Click("LeftButton")
                return editor
            end
        end
        error(scope .. " missing Whole frame action " .. label)
    end
    local homes = M.EditorPilot.Open(scope, "Whole frame").homes ~= nil
    for _, link in ipairs({ { "Health bar", "Health" }, { "Text style", "Text settings" }, { "Visibility", "Visibility" } }) do
        -- A unit frame's homes have no links to related parts: the part opens in its own home from the list.
        local editor = homes and M.EditorPilot.Open(scope, link[2]) or FrameAction(link[1])
        assert(editor.scope == scope and editor.inspectedKey == link[2], scope .. " shortcut lost " .. link[2])
    end
    -- UX12 D2: the toolbar's Edit Mode Off/On is the one way into Edit Mode; Whole frame offers no Move on screen.
    local whole = M.EditorPilot.Open(scope, "Whole frame")
    for _, button in ipairs(homes and whole.homeActionButtons or whole.actionButtons or {}) do
        assert(not (button:IsShown() and button.action.label == "Move on screen"), scope .. " Whole frame still offers Move on screen")
    end

    assert(em.UnitPopup.Open("targettarget"))
    local popup = env.MSUF_EM2_UnitPopup
    assert(not popup.auraSettingsBtn:IsShown() and not popup.castSettingsBtn:IsShown(), "unsupported shortcuts shown")
    assert(em.UnitPopup.Open("pet"))
    assert(popup.auraSettingsBtn:IsShown() and not popup.castSettingsBtn:IsShown(), "pet shortcut availability")
    popup.auraSettingsBtn:Click()
    assert(M.cache.uf_editor.editorUI.scope == "pet" and M.cache.uf_editor.editorUI.inspectedKey == "Buffs")
    assert(em.UnitPopup.Open(scope))
    assert(popup.castSettingsBtn:IsShown())
    -- Cast asks every time: row 1 is this frame's castbar, row 2 the All frames castbar.
    local castMenu = popup.castSettingsBtn._menu
    popup.castSettingsBtn:Click()
    assert(castMenu:IsShown() and castMenu._items[2]._label:GetText() == M.Tr("%s Castbar"):format(M.Tr("All frames")),
        "Cast offers no All frames castbar")
    castMenu._items[1]:Click()
    assert(M.cache.uf_editor.editorUI.scope == scope and M.cache.uf_editor.editorUI.inspectedKey == "Castbar")
    assert(em.UnitPopup.Open(scope))
    popup.castSettingsBtn:Click()
    castMenu._items[2]:Click()
    Settle()
    local allFrames = M.cache[M.activeKey].editorUI
    assert(M.activeKey == "frame_defaults" and allFrames.scope == "all frames" and allFrames.inspectedKey == "Castbar",
        "Cast > All frames opened " .. tostring(allFrames.scope) .. " / " .. tostring(allFrames.inspectedKey))
end
print(string.format("editmode_menu_entry_smoke %s %s: profile replacement x4; %d frames, 0 growth", flavor, route, frames))
