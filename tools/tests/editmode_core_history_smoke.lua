-- The real core graph owns every Edit Mode gesture before Options is parsed.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local NamespaceView = assert(loadfile(root .. "/tools/tests/namespace_view.lua"))()
local checks = 0
local function Check(ok, message)
    assert(ok, message)
    checks = checks + 1
end
-- Gameplay history applies can reuse a frame that missed plate and zoom changes.
if arg[3] == "positions" and (arg[2] or "Mainline") == "Mainline" then
    local w = World.New(root, "Mainline")
    local e, h = w.env, w.widgets
    e.MAX_BOSS_FRAMES = 5
    e.TotemFrame = e.CreateFrame("Frame", "TotemFrame", e.UIParent)
    local function Plate()
        local plate = e.CreateFrame("Frame", nil, e.UIParent)
        plate:SetSize(120, 20)
        plate.UnitFrame = e.CreateFrame("Frame", nil, plate)
        plate:Show()
        return plate
    end
    local a, b = Plate(), Plate()
    local current, zoom, reads = a, 5, 0
    e.C_NamePlate = { GetNamePlateForUnit = function(unit) if unit == "player" then return current end end }
    e.GetCVar = function(key) if key == "cameraDistanceMaxZoomFactor" then return "2" end end
    e.GetCVarBool = function(key) return key == "nameplateShowSelf" end
    e.GetCameraZoom = function() reads = reads + 1 return zoom end
    e.CameraZoomIn = function(delta) zoom = zoom - delta end
    e.CameraZoomOut = function(delta) zoom = zoom + delta end
    e.UnitAffectingCombat = function(unit) return unit == "player" and h:IsInCombat() end
    w:Boot()
    Check(not w:FirstFailure(), "crosshair graph failed")
    local M = assert(w.core.MSUF2 or w.options.MSUF2)
    local page = M.AdvancedPage
    local function Drain()
        local frame = w.core.Scheduler.frame
        for i = 1, 25 do
            local update = frame:GetScript("OnUpdate")
            if not update and #h.timers == 0 then
                assert(#w.reported == 0, w.reported[1])
                return
            end
            h:AdvanceTime(1 / 60)
            if update then update(frame, 1 / 60) end
            h:RunTimers(100)
        end
        error("crosshair apply did not settle")
    end
    local function Toggle(value)
        page.SetValue(page.Gameplay(), "enableCombatCrosshair", value, M.ApplyGameplay)
        Drain()
        Check(page.Gameplay().enableCombatCrosshair == value, "crosshair toggle lost")
    end
    w.core.MSUF_EnsureGameplayDefaults()
    Toggle(true)
    local f
    for _, frame in ipairs(h.frames) do
        if frame.frameName == "MSUF_CombatCrosshairFrame" then f = frame end
    end
    local function Point(target, y, label)
        local _, anchor, _, _, offset = f:GetPoint(1)
        Check(anchor == target and offset == y, label)
    end
    Point(a.UnitFrame, -18, "initial near anchor")
    e.CameraZoomOut(20)
    Drain()
    Check(select(5, f:GetPoint(1)) ~= -18, "enabled zoom ignored")
    e.CameraZoomIn(20)
    Drain()
    Point(a.UnitFrame, -18, "enabled zoom back")
    e.CameraZoomOut(20)
    Drain()
    local before = reads
    Toggle(false)
    e.CameraZoomIn(20)
    Drain()
    Check(reads == before and not f:IsShown(), "disabled zoom updated crosshair")
    Toggle(true)
    w:EnterCombat()
    Drain()
    Point(a.UnitFrame, -18, "re-enabled crosshair kept old zoom")
    Check(f:IsShown() and reads == before + 1, "expected one resync through combat entry")
    w:LeaveCombat()
    Drain()
    Toggle(false)
    a:Hide()
    current = b
    w:FireEvent("NAME_PLATE_UNIT_ADDED", "player")
    Drain()
    Toggle(true)
    Point(b.UnitFrame, -18, "re-enabled crosshair kept old plate")
    Toggle(false)
    current = nil
    Toggle(true)
    Point(e.UIParent, -20, "missing personal plate must center crosshair")
end

-- Native position popups: core-only first open, real setters and shared history.
if arg[3] == "positions" or arg[3] == "popup-skin" then
    local flavor = arg[2] or "Mainline"
    local w = World.New(root, flavor)
    local env, ns = NamespaceView(w), w.core
    env.GetCursorPosition = function() return 300, 400 end
    env.IsShiftKeyDown = function() return false end
    env.IsControlKeyDown = function() return false end
    for _, name in ipairs({ "EnableKeyboard", "SetPropagateKeyboardInput", "SetNumeric", "SetTextInsets",
        "SetMaxLetters", "ClearFocus", "SetCursorPosition", "HighlightText", "SetAutoFocus" }) do
        w.widgets.Methods[name] = function() end
    end
    w.widgets.Methods.HasFocus = function(self) return self.focused == true end
    w.widgets.Methods.ClearFocus = function(self) self.focused = false end
    local suffix = w.client.tocSuffix or flavor
    local gameType = w.client.isForever and "camelot" or nil
    w:LoadGraph("MidnightSimpleUnitFrames", World.Graph(root, World.CoreTOC(suffix), "enUS", gameType), ns)
    Check(w:FirstFailure() == nil, "position core graph failed")
    env.MSUF_InitProfiles()
    ns.GF.EnsureDB()
    if arg[3] == "popup-skin" then
        local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
        -- Supply only the external provider contract. Core owns all widget colors and refreshes.
        local text = { 0.91, 0.73, 0.52, 1 }
        local muted, accent = { 0.51, 0.42, 0.34, 1 }, { 0.69, 0.48, 0.11, 1 }
        local function OK() return true end
        local client = { SkinFrame = OK, SkinButton = OK, SkinWindowAction = OK, SetActive = OK, Release = OK, ReleaseAll = OK }
        local api = { IsEnabled = OK, OnAppearanceChanged = function() end }
        function api:RegisterAddon() return client end
        function api:GetAppearanceSnapshot() return { windowActionStyle = "custom" } end
        function api:GetColor(token)
            if token == "text" then return unpack(text) end
            if token == "accent" then return unpack(accent) end
            if token == "muted" then return unpack(muted) end
            return 0.32, 0.36, 0.48, 1
        end
        w.env.MapkoSkin = { GetAPI = function() return api end }
        for _, frame in ipairs(w.widgets.frames) do
            local handler = frame:GetScript("OnEvent")
            if frame:IsEventRegistered("PLAYER_LOGIN") and handler
                and debug.getinfo(handler, "S").source:find("MSUF_MapkoSkin.lua", 1, true) then
                handler(frame, "PLAYER_LOGIN")
            end
        end
        Check(ns.MenuSkin.IsActive(), "skin did not connect")
        env.MSUF_DB.player.powerBarDetached = true
        Check(env.MSUF_SetMSUFEditModeDirect(true, "player"), "skin popup entry refused")
        local function PanelLabel(panel, title)
            for _, region in ipairs({ panel:GetRegions() }) do
                if region.GetText and region:GetText() == title then return region end
            end
            error("missing panel label " .. title)
        end
        local em = env.MSUF_EM2
        local function Matches(fs, color)
            local r, g, b = fs:GetTextColor()
            return r == color[1] and g == color[2] and b == color[3]
        end
        -- Build before the Unit factory ever refreshes its own palette.
        local owner = env.CreateFrame("Frame", nil, env.UIParent)
        owner:SetSize(180, 32)
        owner.left, owner.bottom = 100, 120
        Check(ns.EditModeAPI.RegisterElement("PopupTest", {
            id = "bar", label = "Bar", getFrame = function() return owner end,
            getPosition = function() return { x = 0, y = 0 } end, setPosition = OK,
        }), "external summary registration failed")
        local key = "external:popuptest:bar"
        Check(em.ExternalPopup.Open(key), "external summary did not open")
        local external
        for _, f in ipairs(w.widgets.frames) do
            if f:GetName() == "MSUF_EM2_ExternalPopup" then external = f end
        end
        MenuWorld.FireVisibilityScripts(external)
        local summary = external._summaryFS
        local initialSummary = summary:IsShown() and Matches(summary, text)
        local status = em.QuickPopup.FS(external, "caption")
        status:SetTextColor(1, 0.4, 0.35, 1)
        em.ExternalPopup.Close()
        for _, case in ipairs({ { "player", "Unit", { 0.17, 0.82, 0.39, 1 } },
            { "castbar_player", "Cast", { 0.55, 0.29, 0.88, 1 } } }) do
            em.Popups.Open(case[1])
            local popup
            for _, f in ipairs(w.widgets.frames) do
                if f:GetName() == "MSUF_EM2_" .. case[2] .. "Popup" then popup = f end
            end
            Check(popup and popup:IsShown(), case[1] .. ": popup missing")
            MenuWorld.FireVisibilityScripts(popup)
            local labels = { popup.xBoxLabel:GetParent():GetParent()._titleFS,
                popup.wBoxLabel:GetParent():GetParent()._titleFS, popup.xBoxLabel, popup.wBoxLabel, popup._titleFS }
            local quickAccent = em.QuickPopup.FS(popup, "body", em.QuickPopup.RefreshPalette().title)
            local hint
            if case[1] == "player" then
                Check(popup.dpbPanel:IsShown(), "detached power panel hidden")
                labels[#labels + 1] = PanelLabel(popup.dpbPanel, "Detached power bar")
                labels[#labels + 1] = PanelLabel(popup.trinketPanel, "PvP Trinket")
                labels[#labels + 1] = popup.dpbXBoxLabel
                hint = PanelLabel(popup.dpbPanel, "position, size and layer")
                Check(Matches(hint, muted), "wrong initial detached hint")
            end
            Check(Matches(popup.screenSizeText, accent), "wrong initial screen readout")
            for _, fs in ipairs(labels) do Check(Matches(fs, text), case[1] .. ": wrong initial color") end
            local control = ns.UI.Font(popup, "GameFontHighlight", "Control", ns.UI.colors.text)
            local reason = em.QuickPopup.ReasonLine(popup)
            reason:SetReason("Link", true)
            em.Popups.CloseAll()
            local old, reasonColor = text, accent
            text = case[3]
            muted, accent = { 0.19, 0.28, 0.44, 1 }, { 0.93, 0.31, text[3], 1 }
            api:OnAppearanceChanged("color", "text")
            Check(not popup:IsShown() and Matches(control, old), "hidden repaint was not deferred")
            em.Popups.Open(case[1])
            Check(popup:IsShown() and Matches(control, text), "tracked sibling did not update on reopen")
            Check(Matches(reason._label, reasonColor) or Matches(reason._label, accent), "skin replaced clickable reason color")
            for _, fs in ipairs(labels) do
                Check(Matches(fs, text), case[1] .. ": stale popup color for " .. fs:GetText())
            end
            if hint then Check(Matches(hint, muted), "stale detached hint") end
            Check(Matches(popup.screenSizeText, accent), "stale screen readout")
            Check(Matches(quickAccent, accent), "stale explicit Quick.FS accent")
            em.Popups.CloseAll()
        end
        Check(initialSummary, "wrong initial external summary color")
        Check(em.ExternalPopup.Open(key) and external:IsShown(), "external summary did not reopen")
        Check(summary == external._summaryFS and Matches(summary, text), "stale external summary color")
        Check(Matches(status, { 1, 0.4, 0.35 }), "skin replaced layout status red")
        em.ExternalPopup.Close()
        Check(#w.reported == 0, "skin popup reported an error")
        print("PASS popup skin: " .. flavor .. " / " .. checks .. " checks")
        return
    end
    local apply, H, em = ns.ApplyService, ns.History, env.MSUF_EM2
    apply.QueueFlush, apply.Flush, apply.Quiesce = function() return true end, function() end, function() end
    env.MSUF_UFCore_NotifyConfigChanged = function() return true end
    env.MSUF_ForceReanchorAllUnitFrames_Once = function() end
    ns.UF.Apply = function() return true end
    local loads = 0
    env.MSUF_EnsureOptionsLoaded = function() loads = loads + 1 return false end
    local priority = ns.GF.GetPriorityConf()
    priority.enabled, priority.anchorMode = true, "FREE"
    priority.offsetX, priority.offsetY = -123, 47
    local g = env.MSUF_DB.gameplay
    g.combatOffsetX, g.combatOffsetY = 61, -202
    g.combatStateOffsetX, g.combatStateOffsetY = -33, 85
    local prioritySetter, priorityWrites = ns.GF.SetPriorityOption, 0
    ns.GF.SetPriorityOption = function(...)
        priorityWrites = priorityWrites + 1
        return prioritySetter(...)
    end
    local function PopupFrame()
        for _, f in ipairs(w.widgets.frames) do if f._msufPositionKey then return f end end
    end
    Check(PopupFrame() == nil, "position widgets were built at startup")
    Check(env.MSUF_SetMSUFEditModeDirect(true, "player") == true, "position entry refused")
    local cases = {
        { "gf_priority", "gf_priority", "offsetX", "offsetY", 4000 },
        { "external:msuf_gameplay:combat_timer", "gameplay", "combatOffsetX", "combatOffsetY", 4000 },
        { "external:msuf_gameplay:combat_state", "gameplay", "combatStateOffsetX", "combatStateOffsetY", 4000 },
    }
    local function Typed(box, value)
        box:SetText(tostring(value))
        box:GetScript("OnEnterPressed")(box)
        -- A subsequent native blur must not commit again.
        box:GetScript("OnEditFocusLost")(box)
    end
    for _, c in ipairs(cases) do
        local key, section, xKey, yKey, limit = unpack(c)
        if not arg[4] or (arg[4] == "priority") == (section == "gf_priority") then
            local db = env.MSUF_DB[section]
            local x, y = db[xKey], db[yKey]
            Check(em.Popups.Open(key) == true, key .. ": popup did not open")
            local f = assert(PopupFrame(), "position shell missing")
            Check(f:IsShown() and f.xBox:GetText() == tostring(x) and f.yBox:GetText() == tostring(y), key .. ": menu values differ")
            local plus
            for _, button in ipairs(w.widgets.frames) do
                local _, relative = button:GetPoint()
                if relative == f.xBox and button:GetScript("OnClick") then plus = button end
            end
            Check(plus ~= nil, "native plus button missing")
            local depth = H.GetHistoryState().undoCount
            f.xBox.focused = true
            plus:GetScript("OnClick")(plus)
            Check(f.xBox:HasFocus() and f.xBox:GetText() == tostring(x + 1)
                and f.xBox._msufShownText == tostring(x + 1), key .. ": focused step display drift")
            Check(db[xKey] == x + 1 and db[yKey] == y, key .. ": step did not write the axis: " .. tostring(db[xKey]) .. "/" .. tostring(db[yKey]))
            Check(H.GetHistoryState().undoCount == depth + 1, key .. ": step did not make ONE transaction")
            Check(H.historyUndo[#H.historyUndo].label:find("Move", 1, true), "position history is not Move")
            Check(em.Undo.DoUndo() and db[xKey] == x and f.xBox:GetText() == tostring(x), key .. ": undo failed")
            Check(f.xBox:HasFocus() and f.xBox._msufShownText == tostring(x), key .. ": focused undo committed text drift")
            Check(em.Undo.DoRedo() and db[xKey] == x + 1 and f.xBox:GetText() == tostring(x + 1), key .. ": redo failed")
            Check(f.xBox:HasFocus() and f.xBox._msufShownText == tostring(x + 1), key .. ": focused redo committed text drift")
            depth = H.GetHistoryState().undoCount
            f.xBox:ClearFocus()
            f.xBox:GetScript("OnEditFocusLost")(f.xBox)
            Check(H.GetHistoryState().undoCount == depth and db[xKey] == x + 1, key .. ": restored focus blur added history")
            Typed(f.yBox, -12.5)
            Check(db[yKey] == -12 and H.GetHistoryState().undoCount == depth + 1, key .. ": typed rounding/blur transaction drift")
            Typed(f.xBox, 999999)
            Typed(f.yBox, -999999)
            Check(db[xKey] == limit and db[yKey] == -limit, key .. ": range clamp failed")
            depth = H.GetHistoryState().undoCount
            f.xBox.focused = true
            plus:GetScript("OnClick")(plus)
            Check(f.xBox:GetText() == tostring(limit), key .. ": focused step kept an unclamped value")
            f.xBox.focused = false
            Typed(f.xBox, 999999)
            Check(H.GetHistoryState().undoCount == depth, "clamped no-op added history")
            Typed(f.xBox, "nan")
            Check(db[xKey] == limit and f.xBox:GetText() == tostring(limit), "invalid input changed position")
            w.widgets:SetCombat(true)
            depth = H.GetHistoryState().undoCount
            Typed(f.xBox, 7)
            Check(db[xKey] == limit and H.GetHistoryState().undoCount == depth and f.xBox:GetText() == tostring(limit), key .. ": combat write/history escaped")
            w.widgets:SetCombat(false)
            if section == "gf_priority" then
                Check(priorityWrites >= 4, "popup bypassed Priority setter")
                local full, selected = em.Focus.OpenFullSettings, em.Focus.SetSelection
                local opened, placement = 0, false
                em.Focus.SetSelection = function(k, component) placement = k == key and component == "placement" end
                em.Focus.OpenFullSettings = function(page) opened = opened + 1 return page == "gf_priority" end
                f.settingsBtn:GetScript("OnClick")(f.settingsBtn)
                Check(opened == 1 and placement and not f:IsShown(), "Priority full placement route lost")
                em.Focus.OpenFullSettings, em.Focus.SetSelection = full, selected
                priority.anchorMode = "RIGHT"
                em.Popups.Open(key)
                Typed(f.xBox, 15)
                Check(priority.offsetX == limit and priority.anchorMode == "RIGHT", "attached Priority was detached by popup")
                priority.anchorMode = "FREE"
                prioritySetter("offsetX", 36)
                env.MSUF_EM2_SyncGFPopups()
                Check(f.xBox:GetText() == "36", "Priority popup did not follow existing group sync")
            end
            em.Popups.CloseAll()
            Check(not f:IsShown() and not em.Popups.IsAnyOpen(), "router did not close position popup")
        end
    end
    Check(loads == 0, "position popup parsed Options")
    Check(em.State.CancelAll() ~= false, "position Cancel All refused")
    Check(env.MSUF_DB.gf_priority.offsetX == -123 and env.MSUF_DB.gameplay.combatOffsetX == 61
        and env.MSUF_DB.gameplay.combatStateOffsetX == -33, "position Cancel All lost entry values")
    -- Real Gameplay menu sliders and movers share the exact core table setter.
    local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
    local Open = assert(loadfile(root .. "/tools/tests/menu_entry_view_world.lua"))()
    local mw = Open(root, flavor, { page = "gameplay", clientScriptBindings = true,
        beforeCore = function(world)
            -- This smoke has no native totem owner; unknown globals are generic proxies.
            world.env.TotemFrame = false
            -- Forever supplies only the active group in this world, without a selected spec.
            if world.client.isForever then world.env.GetSpecialization = false end
            world.env.IsShiftKeyDown = function() return false end
            world.env.IsControlKeyDown = function() return false end
        end })
    local M, menv, core = mw.M, NamespaceView(mw.world), mw.core
    local mem, mg = menv.MSUF_EM2, menv.MSUF_DB.gameplay
    -- Native unit rendering has its own worlds; this menu fixture covers setters.
    menv.MSUF_UFCore_NotifyConfigChanged = function() return true end
    menv.MSUF_ForceReanchorAllUnitFrames_Once = function() end
    core.UF.Apply = function() return true end
    Check(menv.MSUF_SetMSUFEditModeDirect(true, "player"), "menu world edit entry failed")
    mg.enableCombatTimer, mg.enableCombatStateText = true, true
    -- MenuWorld pumps C_Timer, while ScheduleOnce uses a native OnUpdate.
    -- Drive the real Gameplay apply owner to create the two enabled frames.
    core.MSUF_ApplyGameplayVisuals()
    mw:RunTimers()
    for _, section in pairs(M.cache.gameplay.sections) do
        if section._msuf2CollapsibleEntry then section._msuf2CollapsibleEntry.SetOpenImmediate(true) end
    end
    mw:RunTimers()
    M.Refresh(M.cache.gameplay.ctx)
    local writes, setter = 0, core.History.SetAdvancedValue
    core.History.SetAdvancedValue = function(...)
        writes = writes + 1
        return setter(...)
    end
    for _, c in ipairs({ cases[2], cases[3] }) do
        local key, _, xKey, yKey = unpack(c)
        local mover = assert(mem.Movers.Get(key), "Gameplay mover missing")
        Check(mover:IsShown(), key .. ": Gameplay mover was hidden; enabled="
            .. tostring(mem.Registry.Get(key).isEnabled()) .. "; frame=" .. tostring(mem.Registry.Get(key).getFrame()))
        mover:Click("LeftButton")
        local f
        for _, frame in ipairs(mw.world.widgets.frames) do if frame._msufPositionKey == key then f = frame end end
        Check(f and f:IsShown(), "Gameplay mover click did not open native popup")
        for axis, field in ipairs({ xKey, yKey }) do
            local record, slider = M.RuntimeControlCatalog.FindBySettingKey("gameplay." .. field, "gameplay")
            Check(record and slider, "Gameplay position menu slider lost")
            local box = axis == 1 and f.xBox or f.yBox
            Check(slider:GetValue() == tonumber(box:GetText()), "initial menu/popup mismatch")
            slider:SetValue(-27)
            MenuWorld.FireScript(slider, "OnValueChanged", -27)
            Check(mg[field] == -27 and box:GetText() == "-27", "menu setter did not sync popup")
            Typed(box, 43.6)
            Check(mg[field] == 44 and slider:GetValue() == 44, "popup setter did not sync menu")
            Check(mem.Undo.DoUndo() and mg[field] == -27 and slider:GetValue() == -27
                and box:GetText() == "-27", "menu/popup undo mismatch")
            Check(mem.Undo.DoRedo() and mg[field] == 44 and slider:GetValue() == 44
                and box:GetText() == "44", "menu/popup redo mismatch")
        end
        Check(writes >= 4, "Gameplay popup bypassed shared menu setter")
        mem.Popups.CloseAll()
    end
    -- A missing melee spell disables range coloring, not the crosshair.
    do
        local page = M.cache.gameplay
        local body = assert(page.sections.gameplay_crosshair)
        local preview, hint
        for _, child in ipairs(body.children) do
            if child.horiz and child.vert then preview = child end
        end
        for _, region in ipairs(body.regions) do
            if region.text == "Choose a spell you have learned." then hint = region end
        end
        Check(preview and M.GetGameplayMeleeSpellID(mg) == 0, "expected an empty crosshair spell selection")
        local function Sample(enabled, color, needsSpell)
            mg.enableCombatCrosshairMeleeRangeColor = enabled
            M.Refresh(page.ctx)
            for _, axis in ipairs({ preview.horiz, preview.vert }) do
                local r, g, b, a = axis:GetVertexColor()
                Check(r == color[1] and g == color[2] and b == color[3] and a == 1, "wrong crosshair preview tint")
            end
            Check(hint and hint:IsShown() == needsSpell, "wrong range spell prompt")
        end
        mg.enableCombatCrosshair = true
        Sample(true, mg.crosshairInRangeColor, true)
        Sample(false, mg.crosshairInRangeColor, false)
        mg.crosshairRangeSpellID = 6603
        Sample(true, mg.crosshairOutRangeColor, false)
        Check(M.GetGameplayMeleeSpellID(mg) == 0, "runtime override replaced the editable spell")
        mg.crosshairRangeSpellID, mg.enableCombatCrosshair, mg.enableCombatCrosshairMeleeRangeColor = nil, false, false
    end
    -- Resolve the old Priority placement navigation through the real menu.
    Check(mem.Popups.Open("gf_priority"), "Priority popup with Options did not open")
    local pf
    for _, frame in ipairs(mw.world.widgets.frames) do if frame._msufPositionKey == "gf_priority" then pf = frame end end
    pf.settingsBtn:Click()
    mw:RunTimers()
    local ui = M.cache.gf_editor and M.cache.gf_editor.editorUI
    Check(M.activeKey == "gf_editor" and ui and ui.scope == "priority" and not pf:IsShown(), "Priority full placement editor lost")
    local placement
    for _, row in ipairs(ui.partByKey[ui.inspectedKey].settings) do
        if row.savedKey == "gf_priority.anchorMode" then placement = row end
    end
    Check(placement, "Priority placement setting is not on the opened editor part")
    print("PASS native position popup core: " .. flavor .. " / " .. checks .. " checks")
    return
end
for _, flavor in ipairs(arg[2] and { arg[2] } or { "Mainline", "Forever", "Vanilla", "TBC", "Mists" }) do
    local world = World.New(root, flavor)
    world.env.GetCursorPosition = function() return 300, 400 end
    local nudgeBindings = {}
    world.env.SetOverrideBindingClick = function(_, _, key, button) nudgeBindings[key] = button end
    world.env.ClearOverrideBindings = function() end
    local loadFile, parsedOptions = world.LoadFile, 0
    function world:LoadFile(path, ...)
        if path:find("MidnightSimpleUnitFrames_Options/", 1, true) then parsedOptions = parsedOptions + 1 end
        return loadFile(self, path, ...)
    end
    local suffix = world.client.tocSuffix or flavor
    local gameType = world.client.isForever and "camelot" or nil
    world:LoadGraph("MidnightSimpleUnitFrames", World.Graph(root, World.CoreTOC(suffix), "enUS", gameType), world.core)
    Check(world:FirstFailure() == nil, flavor .. ": core graph failed")
    local ns, env = world.core, NamespaceView(world)
    local widgetMethods = getmetatable(env.UIParent).__index
    for _, name in ipairs({ "EnableKeyboard", "SetPropagateKeyboardInput", "SetNumeric", "SetTextInsets",
        "SetMaxLetters", "ClearFocus", "SetCursorPosition", "HighlightText", "SetAutoFocus" }) do
        widgetMethods[name] = function() end
    end
    widgetMethods.HasFocus = function() return false end
    local H = assert(ns.History, "core history missing")
    local apply = assert(ns.ApplyService, "core apply missing")
    env.MSUF_InitProfiles()
    local loads = 0
    env.MSUF_EnsureOptionsLoaded = function() loads = loads + 1 return false end
    -- Native rendering is checked by the existing apply and drag budget tests.
    -- Here only the history/lifecycle owners run, against the real profile.
    apply.QueueFlush, apply.Flush, apply.Quiesce = function() return true end, function() end, function() end
    env.MSUF_UFCore_NotifyConfigChanged = function() return true end
    env.MSUF_ForceReanchorAllUnitFrames_Once = function() end
    env.MSUF_ForceTextLayoutForUnitKey = function() end
    env.MSUF_ApplyPowerBarEmbedLayout_ForUnitKey = function() end
    ns.UF.Apply = function() return true end
    local em = env.MSUF_EM2
    local initial = env.MSUF_DB.player.offsetX
    local bar = env.CreateFrame("Frame", nil, env.UIParent)
    bar:SetSize(env.MSUF_DB.player.width, env.MSUF_DB.player.height)
    bar.left = env.UIParent:GetWidth() * 0.5 + initial - bar:GetWidth()
    bar.bottom = env.UIParent:GetHeight() * 0.5 + env.MSUF_DB.player.offsetY - bar:GetHeight()
    ns.UF.GetFrame = function(key) if key == "player" then return bar end end
    Check(env.MSUF_SetMSUFEditModeDirect(true, "player") == true, "direct entry refused")
    Check(nudgeBindings["SHIFT-UP"] == "MSUF_EM2_NudgeUP" and nudgeBindings["SHIFT-DOWN"] == "MSUF_EM2_NudgeDOWN",
        flavor .. ": core nudge did not override Shift+Up/Down")
    Check(nudgeBindings["ALT-LEFT"] == "MSUF_EM2_NudgeLEFT" and not nudgeBindings["CTRL-SHIFT-LEFT"],
        flavor .. ": nudge captured an undocumented chord")
    local nudgeUp
    for _, frame in ipairs(world.widgets.frames) do
        if frame:GetName() == "MSUF_EM2_NudgeUP" then nudgeUp = frame break end
    end
    Check(nudgeUp and nudgeUp:GetScript("OnClick"), flavor .. ": nudge button did not load")
    local beforeShiftY = env.MSUF_DB.player.offsetY
    env.IsAltKeyDown, env.IsControlKeyDown = function() return false end, function() return false end
    env.IsShiftKeyDown = function() return true end
    nudgeUp:GetScript("OnClick")(nudgeUp)
    env.IsShiftKeyDown = function() return false end
    Check(env.MSUF_DB.player.offsetY == beforeShiftY + 5,
        flavor .. ": Shift+Up did not nudge by five: " .. tostring(beforeShiftY) .. " -> " .. tostring(env.MSUF_DB.player.offsetY))
    Check(em.Undo.DoUndo() and env.MSUF_DB.player.offsetY == beforeShiftY, flavor .. ": Shift+Up undo failed")
    local focus = env.MSUF_DB.focus
    local focusBar = env.CreateFrame("Frame", nil, env.UIParent)
    focusBar:SetSize(focus.width, focus.height)
    ns.UF.GetFrame = function(key) if key == "player" then return bar elseif key == "focus" then return focusBar end end
    local playerX, focusX = env.MSUF_DB.player.offsetX, focus.offsetX
    Check(em.UnitPopup.Open("player"), flavor .. ": old selection popup did not open")
    Check(em.State.Enter("focus") ~= false and em.State.GetUnitKey() == "focus", flavor .. ": active session did not retarget")
    Check(not em.UnitPopup.IsOpen(), flavor .. ": retarget left old popup open")
    Check(em.Nudge.By(1, 0) and focus.offsetX == focusX + 1 and env.MSUF_DB.player.offsetX == playerX,
        flavor .. ": retargeted arrow nudge still moved Player")
    Check(em.Undo.DoUndo() and focus.offsetX == focusX, flavor .. ": retargeted nudge undo failed")
    em.State.SetUnitKey("player")
    Check(H.GetHistoryState().activeSurfaces == 1, "entry did not start exactly one core surface")
    Check(not ns.MSUF2.CaptureHistory and loads == 0, "entry parsed Options")
    Check(em.UnitPopup.Open("player") == true and em.UnitPopup.IsOpen(), "core-only popup did not open")
    em.UnitPopup.Close()
    -- A drag selects Target without replacing the open popup through a click.
    do
        local movers, player = em.Movers, env.MSUF_DB.player
        local oldTarget, oldClass = ns.UF.frames.target, env.MSUF_ClassPowerContainer
        local oldPower, oldDetached = bar.powerBar, player.powerBarDetached
        local function Region(y, height)
            local frame = env.CreateFrame("Frame", nil, env.UIParent)
            frame:SetSize(180, height)
            frame.left, frame.bottom = 500, y
            return frame
        end
        ns.UF.frames.target = Region(400, 40)
        env.MSUF_ClassPowerContainer = Region(300, 10)
        bar.powerBar, player.powerBarDetached = Region(250, 8), true
        bar.powerBar._msufDetached = true
        local wasShown = movers.IsShown()
        movers.Show()
        for _, key in ipairs({ "player", "classpower", "power_player" }) do
            Check(em.Popups.Open(key), key .. ": popup did not open")
            local button
            for _, frame in ipairs(world.widgets.frames) do
                if frame._onlyThisBtn and frame:IsShown() then button = frame._onlyThisBtn end
            end
            local owner, target = assert(movers.Get(key)), assert(movers.Get("target"))
            movers.SelectDragged("target", em.Registry.Get("target"))
            Check(button and em.Focus.GetPopupKey() == key and em.Focus.GetSelection() == "target",
                key .. ": drag did not preserve the popup")
            movers.SetSelectionOnly(true)
            Check(target:IsShown() and not owner:IsShown(), key .. ": toolbar lost the dragged selection")
            movers.SetSelectionOnly(false)
            button:GetScript("OnClick")(button)
            Check(movers.SelectionOnly() and em.Focus.GetSelection() == key and owner:IsShown() and not target:IsShown(),
                key .. ": Only show this isolated the dragged frame instead of the popup owner")
            button:GetScript("OnClick")(button)
            Check(not movers.SelectionOnly() and target:IsShown() and owner:IsShown(), key .. ": isolation did not clear")
            em.Popups.CloseAll()
        end
        ns.UF.frames.target, env.MSUF_ClassPowerContainer = oldTarget, oldClass
        bar.powerBar, player.powerBarDetached = oldPower, oldDetached
        if wasShown then movers.SyncAll() else movers.Hide() end
        em.State.SetUnitKey("player")
    end
    -- Use the same history calls as the release path of a unit drag.
    Check(em.Undo.BeginChange("unit", "player"), "drag history refused")
    local strategy = ns.EditModeKinds.unit
    local drag = assert(strategy:beginDrag(bar, "player", {
        popupType = "unit", getConf = function() return env.MSUF_DB.player end,
    }, { bar = bar }), "real unit drag refused")
    Check(strategy:applyDrag(drag, drag.startCX + 17, drag.startCY, 1), "real unit drag did not apply")
    Check(strategy:commit(drag, drag.startCX + 17, drag.startCY, 1), "real unit drag did not finish")
    em.Undo.CommitChange()
    Check(H.GetHistoryState().undoCount == 1, "drag did not record one diff")
    Check(H.GetHistoryState().undoLabel == "Move unit frame: Player", "undo label must name the frame as shown, in sentence case")
    Check(em.Undo.DoUndo() and env.MSUF_DB.player.offsetX == initial, "core-only undo failed")
    Check(em.Undo.DoRedo() and env.MSUF_DB.player.offsetX == initial + 17, "core-only redo failed")
    Check(em.Nudge.By(1, 0) and env.MSUF_DB.player.offsetX > initial + 17, "real nudge failed")
    Check(H.GetHistoryState().canUndo, "pending nudge was not undoable")
    Check(em.Undo.DoUndo() and env.MSUF_DB.player.offsetX == initial + 17, "pending nudge undo failed")
    -- The toolbar's Snap, Grid and Backdrop and the place and size of a popup are no steps: Undo and Redo leave them as set.
    do
        local tools, snap, popup = env.MSUF_EditModeGridTools, nil, nil
        Check(em.UnitPopup.Open("player"), "popup for the tools did not open")
        for _, frame in ipairs(world.widgets.frames) do
            if frame.frameName == "MSUF_EM2_UnitPopup" then popup = frame end
            if frame._label and frame._label:GetText() == "Snap" then snap = frame end
        end
        local grid, backdrop, grip = tools._gridWidget, tools._bgWidget, popup._msufEM2ScaleGrip
        local cursorX, isMouseButtonDown = 300, env.IsMouseButtonDown
        env.GetCursorPosition = function() return cursorX, 400 end
        env.IsMouseButtonDown = function() return true end
        local function SetTools(left)
            snap:GetScript("OnClick")(snap)
            grid:GetScript("OnMouseWheel")(grid, 1)
            local enabled = em.Grid.GetEnabled()
            grid:GetScript("OnEnter")(grid)
            grid:GetScript("OnMouseUp")(grid, "LeftButton")
            grid:GetScript("OnLeave")(grid)
            local r, g, b = tools._stepFS:GetTextColor()
            local bg = grid._stateBg.colorTexture
            Check(enabled ~= em.Grid.GetEnabled() and r == bg[1] and g == bg[2] and b == bg[3],
                "leaving Grid restored the label color from before the click")
            backdrop:GetScript("OnMouseUp")(backdrop, "LeftButton")
            grip:GetScript("OnMouseDown")(grip, "LeftButton")
            cursorX = cursorX + 60
            grip:GetScript("OnMouseUp")(grip, "LeftButton")
            popup.left, popup.bottom = left, 90
            popup:GetScript("OnDragStop")(popup)
        end
        local function Tools()
            local place = (env.MSUF_DB.general.editModePopupPos or {}).MSUF_EM2_UnitPopup or {}
            return ("snap %s, grid %s %s, backdrop %s, popup size %s, popup place %s/%s"):format(tostring(em.Snap.IsEnabled()),
                em.Grid.GetGridStep(), tostring(em.Grid.GetEnabled()), em.Grid.GetBgAlpha(), em.GetPopupScale(),
                tostring(place.left), tostring(place.top))
        end
        local x, set = env.MSUF_DB.player.offsetX, nil
        local function Kept(what, step, moved)
            Check(em.Undo[step]() and env.MSUF_DB.player.offsetX == x + moved, what .. ": " .. step .. " missed the nudge")
            Check(Tools() == set, what .. ": " .. step .. " changed the tools from " .. set .. " to " .. Tools())
        end
        SetTools(40)
        set = Tools()
        Check(em.Nudge.By(1, 0), "nudge after the tools failed")
        Kept("tools set before the step", "DoUndo", 0)
        Kept("tools set before the step", "DoRedo", 1)
        SetTools(70)
        Check(Tools() ~= set, "the tools did not change")
        set = Tools()
        Kept("tools set after the step", "DoUndo", 0)
        em.UnitPopup.Close()
        env.IsMouseButtonDown = isMouseButtonDown
    end
    -- An element of the Suite or another addon is a "frame" to the player, named as its owner shows it.
    local extX, refuse, ownerReads, writes = 0, nil, 0, 0
    local element = {
        id = "minimap", label = "Minimap", getFrame = function() return bar end,
        captureState = function()
            ownerReads = ownerReads + 1
            return { x = extX, y = 0 }
        end,
        restoreState = function(saved)
            writes = writes + 1
            if refuse == "before" then return false end
            assert(saved.y == 0, "incomplete external state")
            extX = saved.x
            return extX ~= refuse
        end,
        movePosition = function(request)
            if request.phase == "commit" then extX = request.state.x + request.deltaX end
            return true
        end,
    }
    Check(ns.EditModeAPI.RegisterElement("HistoryTest", element), "external element refused")
    Check(em.ExternalElements.Nudge("external:historytest:minimap", 1, 0) and extX == 1, "external nudge failed")
    Check(H.GetHistoryState().undoLabel == "Nudge frame: Minimap",
        "an external undo label must read \"Nudge frame: <shown name>\": " .. tostring(H.GetHistoryState().undoLabel))
    Check(em.Undo.DoUndo() and extX == 0, "external nudge undo failed")
    -- The unit tooltip's sample: shown only for a place of its own, where the live tooltip opens, and each move is one step.
    do
        local g, showSample = env.MSUF_DB.general, env.MSUF_Tooltip_ShowEditPreview
        local provider, anchor, oldX = g.unitTooltipProvider, g.unitTooltipAnchor, env.MSUF_DB.player.offsetX
        local function Named(name)
            for _, frame in ipairs(world.widgets.frames) do if frame:GetName() == name then return frame end end
        end
        local function Mode(source, place, x, y)
            H.CaptureHistory("Tooltip", "test:tooltip", function()
                g.unitTooltipProvider, g.unitTooltipAnchor, g.tooltipPosX, g.tooltipPosY = source, place, x, y
                ns.Tooltips.Refresh()
            end)
            showSample()
        end
        Mode("MSUF", "FIXED", 500, 300)
        local sample, handle = Named("MSUF_PlayerInfoFrame"), Named("MSUF_TooltipDragHandle")
        Check(sample:IsShown() and handle:IsShown(), "a fixed tooltip has no sample")
        local point, relative, relativePoint, _, y = handle._label:GetPoint(1)
        Check(point == "BOTTOM" and relative == handle and relativePoint == "TOP" and y > 0, "the hint covers the sample's name line")
        local function Place()
            local corner, _, _, x, bottom = sample:GetPoint(1)
            return ("%s %s %s"):format(corner, x, bottom)
        end
        local function Saved() return ("%s %s"):format(tostring(g.tooltipPosX), tostring(g.tooltipPosY)) end
        Check(Place() == "BOTTOMLEFT 500 300", "the sample is not at the saved place: " .. Place())
        local function Drag()
            handle:GetScript("OnDragStart")(handle)
            sample.left, sample.bottom = 777, 222
            handle:GetScript("OnDragStop")(handle)
            sample.left, sample.bottom = nil, nil
        end
        local function Arrow()
            handle:GetScript("OnMouseDown")(handle, "LeftButton")
            Check(em.Nudge.By(-50, 0), "the arrow keys refused the tooltip")
        end
        local function Reset()
            handle._msufTooltipSuppressClick = nil
            handle:GetScript("OnMouseUp")(handle, "LeftButton")
            local popup = Named("MSUF_TooltipMiniSettingsPopup")
            for _, frame in ipairs(world.widgets.frames) do
                if frame:GetParent() == popup and frame._label and frame._label:GetText() == "Reset position" then
                    return frame:GetScript("OnClick")(frame)
                end
            end
            error("Reset position is missing")
        end
        for _, move in ipairs({
            { "drag", Drag, "777 222", "BOTTOMLEFT 777 222" }, { "arrow", Arrow, "450 300", "BOTTOMLEFT 450 300" },
            { "reset", Reset, "nil nil", "BOTTOMRIGHT -16 180" },
        }) do
            local name, act, saved, place = unpack(move)
            Mode("MSUF", "FIXED", 500, 300)
            em.State.SetUnitKey("player")
            local steps = H.GetHistoryState().undoCount
            Check(em.Nudge.By(9, 0), "player nudge before the tooltip failed")
            act()
            world.widgets:RunTimers(100)
            Check(Saved() == saved, name .. ": the tooltip was saved at " .. Saved())
            Check(H.GetHistoryState().undoCount == steps + 2, name .. ": the tooltip move is no step of its own")
            Check(em.Undo.DoUndo() and Saved() == "500 300" and env.MSUF_DB.player.offsetX == oldX + 9, name .. ": Undo took the wrong step")
            Check(Place() == "BOTTOMLEFT 500 300", name .. ": after Undo the sample stands at " .. Place())
            Check(em.Undo.DoRedo() and Saved() == saved and Place() == place, name .. ": Redo left " .. Saved() .. " / " .. Place())
            em.Undo.DoUndo()
            Check(em.Undo.DoUndo() and Saved() == "500 300" and env.MSUF_DB.player.offsetX == oldX, name .. ": the older step touched the tooltip")
        end
        -- The clicked sample takes the arrows from an element that has its own route.
        local ownRoute = em.Registry.Get("external:historytest:minimap")
        for _, kind in ipairs({ "external", "resource" }) do
            em.State.SetUnitKey("external:historytest:minimap")
            if kind == "resource" then ownRoute.externalPublicElement, ownRoute.popupType = false, "resource" end
            local before = g.tooltipPosX
            Arrow()
            Check(g.tooltipPosX == before - 50 and extX == 0, kind .. ": the arrows moved the element selected before the tooltip")
            if kind == "resource" then ownRoute.externalPublicElement, ownRoute.popupType = true, "external" end
        end
        em.State.SetUnitKey("external:historytest:minimap")
        Check(em.Nudge.By(1, 0) and extX == 1, "a newly selected element did not take the arrows back")
        em.Undo.DoUndo()
        -- Samples and aura groups: what was clicked last moves, with the aura popup open or closed.
        do
            em.State.SetUnitKey("player")
            local auras = em.Movers.GetAuraGroupAdapter()
            local buffs, group = auras.KeyFor("player", "buff"), env.CreateFrame("Frame", nil, env.UIParent)
            group._msufA3MoverKind, group._msufA3Unit = "buff", "player"
            local castbarPreview = g.castbarPlayerPreviewEnabled
            g.castbarPlayerPreviewEnabled = true
            ns.Castbars.Previews.UpdatePlayerCastbarPreview()
            local castbar = Named("MSUF_PlayerCastbarPreview")
            local function ClickTooltip() handle:GetScript("OnMouseDown")(handle, "LeftButton") end
            local function ClickCastbar()
                castbar:GetScript("OnMouseDown")(castbar, "LeftButton")
                castbar:GetScript("OnMouseUp")(castbar, "LeftButton")
            end
            local function OpenAuras() env.MSUF_OpenAuras3PositionPopup("player", group) end
            local function Values()
                local unit = env.MSUF_DB.auras3.perUnit and env.MSUF_DB.auras3.perUnit.player
                local layout = unit and unit.layout or {}
                return { tooltip = g.tooltipPosX, castbar = g.castbarPlayerOffsetX or 0,
                    buff = layout.buffGroupOffsetX or 0, debuff = layout.debuffGroupOffsetX or 0 }
            end
            local function CheckMoves(order, wanted)
                local before = Values()
                Check(em.Nudge.By(1, 0), order .. ": the arrows moved nothing")
                local after = Values()
                for name, value in pairs(after) do
                    Check((value ~= before[name]) == (name == wanted), ("%s: %s went from %s to %s"):format(order, name, before[name], value))
                end
                world.widgets:RunTimers(100)
            end
            auras.Select(buffs) ClickTooltip()
            CheckMoves("aura group, then tooltip", "tooltip")
            auras.Select(buffs)
            CheckMoves("tooltip, then aura group", "buff")
            OpenAuras() Check(em.AuraPopup.IsOpen(), "the aura popup did not open")
            CheckMoves("aura popup opened", "buff")
            ClickTooltip()
            CheckMoves("open aura popup, then tooltip", "tooltip")
            local debuffs = Named("MSUF_EM2_AuraPopup").debuffLaneBtn
            debuffs:GetScript("OnClick")(debuffs)
            CheckMoves("tooltip, then the open popup's debuffs", "debuff")
            ClickCastbar()
            CheckMoves("open aura popup, then castbar", "castbar")
            OpenAuras()
            CheckMoves("castbar, then right click on the aura group", "buff")
            em.AuraPopup.Close()
            ClickTooltip()
            CheckMoves("closed aura popup, then tooltip", "tooltip")
            -- The gamepad names its element with every step, also when Edit Mode already has it selected.
            if world.client.isForever then
                local watches, nudge
                for index = 1, 60 do
                    local name, value = debug.getupvalue(ns.PadNavigation.Watch, index)
                    if name == "watches" then watches = value end
                end
                for _, watch in pairs(watches) do
                    if watch.options and watch.options.backLabel == "Leave Edit Mode" then nudge = watch.options.nudge end
                end
                for _, selected in ipairs({ "player", "external:historytest:minimap" }) do
                    em.State.SetUnitKey(selected)
                    ClickTooltip()
                    local tooltipX, playerX, ownX = g.tooltipPosX, env.MSUF_DB.player.offsetX, extX
                    nudge(nil, { _barKey = selected }, 1, 0)
                    Check(g.tooltipPosX == tooltipX and env.MSUF_DB.player.offsetX - playerX + extX - ownX == 1,
                        "gamepad on " .. selected .. ": the clicked tooltip moved instead")
                    em.Undo.DoUndo()
                end
            end
            g.castbarPlayerPreviewEnabled = castbarPreview
            ns.Castbars.Previews.UpdatePlayerCastbarPreview()
            em.State.SetUnitKey("player")
        end
        Mode("GAME", "FIXED")
        Check(Place() == "BOTTOMRIGHT -16 16", "the sample of the game tooltip is not where that one opens: " .. Place())
        Mode("GAME", "FIXED", 400, 250)
        Check(Place() == "BOTTOMLEFT 400 250", "the sample of the game tooltip ignores the saved place")
        for _, source in ipairs({ "MSUF", "GAME" }) do
            Mode("MSUF", "FIXED", 500, 300)
            handle:GetScript("OnMouseUp")(handle, "LeftButton")
            local popup = Named("MSUF_TooltipMiniSettingsPopup")
            Check(popup:IsShown(), "the sample's popup did not open")
            Mode(source, "CURSOR", 500, 300)
            Check(not sample:IsShown() and not handle:IsShown() and not popup:IsShown(), source .. ": a tooltip at the cursor offers a place to drag")
            Check(Saved() == "500 300", source .. ": the cursor tooltip lost the saved place")
        end
        Mode(provider, anchor)
        em.State.SetUnitKey("player")
    end
    -- A dragged timer bar and a dragged boss target marker are steps of their own too.
    do
        local db, player = env.MSUF_DB, env.MSUF_DB.player
        local function CheckStep(name, act, Saved, before, after)
            local x, steps = player.offsetX, H.GetHistoryState().undoCount
            em.State.SetUnitKey("player")
            Check(em.Nudge.By(9, 0), "player nudge before the " .. name .. " failed")
            act()
            Check(Saved() == after, name .. ": saved at " .. Saved())
            Check(H.GetHistoryState().undoCount == steps + 2, name .. ": the move is no step of its own")
            Check(em.Undo.DoUndo() and Saved() == before and player.offsetX == x + 9, name .. ": Undo took the wrong step")
            Check(em.Undo.DoRedo() and Saved() == after, name .. ": Redo lost the move")
            em.Undo.DoUndo()
            Check(em.Undo.DoUndo() and Saved() == before and player.offsetX == x, name .. ": the older step touched the move")
        end
        local bars = ns.TimerBars
        H.CaptureHistory("Timer", "test:timer", function()
            return bars.Set("breath", "enabled", true) and bars.SavePosition("breath", 10, 200)
        end)
        if not bars.IsPreview() then bars.SetPreview(true) end
        local breath = bars.States.breath.frame
        CheckStep("breath timer", function()
            breath:GetScript("OnDragStart")(breath)
            local centerX, centerY = env.UIParent:GetCenter()
            breath.GetCenter = function() return centerX + 140, centerY + 110 end
            breath:GetScript("OnDragStop")(breath)
            breath.GetCenter = nil
            Check(H.GetHistoryState().undoLabel == "Move castbar: Breath", "timer undo label: " .. tostring(H.GetHistoryState().undoLabel))
        end, function() return bars.Get("breath", "x") .. " " .. bars.Get("breath", "y") end, "10 200", "140 110")
        local indicator = ns.BossTargetIndicator
        H.CaptureHistory("Marker", "test:marker", function()
            db.boss.bossTargetIndicatorOffsetX, db.boss.bossTargetIndicatorOffsetY = -28, 0
        end)
        local boss, cfg = env.CreateFrame("Frame", nil, env.UIParent), { bossTarget = true, bossTargetStyle = "ARROW", bossTargetX = -28, bossTargetY = 0 }
        boss._msufBossPreviewForced, boss._msufBorderRuntimeCfg = true, cfg
        local visual = assert(ns.UF.EnsureHealthVisualRoot(boss))
        cfg.bossTargetLayout = "BOTH_IN"
        local marker = indicator.Apply(boss, cfg)
        Check(marker:GetParent() == visual and marker.mirror:GetParent() == marker, "boss markers bypass health visibility")
        indicator.SetPreviewInteractive(boss, true)
        local cursorX, cursorY, cursor = 500, 500, env.GetCursorPosition
        env.GetCursorPosition = function() return cursorX, cursorY end
        CheckStep("boss target marker", function()
            marker:GetScript("OnDragStart")(marker)
            cursorX, cursorY = 420, 540
            marker:GetScript("OnUpdate")(marker, 0.02)
            Check(select(2, marker:GetPoint(1)) == boss and select(2, marker.mirror:GetPoint(1)) == boss,
                "drag moved boss marker anchors off the unit button")
            marker:GetScript("OnDragStop")(marker)
        end, function() return db.boss.bossTargetIndicatorOffsetX .. " " .. db.boss.bossTargetIndicatorOffsetY end, "-28 0", "-108 40")
        -- The drag ends where the marker's sliders end, saved and drawn alike.
        cursorX, cursorY = 500, 500
        marker:GetScript("OnDragStart")(marker)
        for _, side in ipairs({ 1, -1 }) do
            cursorX, cursorY = 500 + side * 2000, 500 - side * 2000
            marker:GetScript("OnUpdate")(marker, 0.02)
            local _, _, _, drawnX, drawnY = marker:GetPoint(1)
            Check(db.boss.bossTargetIndicatorOffsetX == side * 500 and db.boss.bossTargetIndicatorOffsetY == -side * 500,
                "the drag left the marker's range: " .. db.boss.bossTargetIndicatorOffsetX .. " " .. db.boss.bossTargetIndicatorOffsetY)
            Check(drawnX == side * 500 and drawnY == -side * 500, "the marker stands beside its saved place")
        end
        marker:GetScript("OnDragStop")(marker)
        env.GetCursorPosition = cursor
        bars.SetPreview(false)
        em.State.SetUnitKey("player")
    end
    -- Run the real popup input and its deferred history completion.
    bar.left = env.UIParent:GetWidth() * 0.5 + env.MSUF_DB.player.offsetX - bar:GetWidth()
    bar.bottom = env.UIParent:GetHeight() * 0.5 + env.MSUF_DB.player.offsetY - bar:GetHeight()
    em.UnitPopup.Open("player")
    local popup
    for _, frame in ipairs(world.widgets.frames) do
        if frame.frameName == "MSUF_EM2_UnitPopup" then popup = frame end
    end
    assert(popup, "unit popup frame missing")
    local centerX = bar:GetLeft() + bar:GetWidth() * 0.5 - env.UIParent:GetWidth() * 0.5
    popup.xBox:SetText(tostring(centerX + 2))
    assert(popup.xBox:GetScript("OnEnterPressed"))(popup.xBox)
    world.widgets:RunTimers(100)
    em.UnitPopup.Close()
    Check(env.MSUF_DB.player.offsetX == initial + 19,
        "popup input did not reach the profile: " .. tostring(env.MSUF_DB.player.offsetX) .. " expected " .. (initial + 19))
    Check(loads == 0 and parsedOptions == 0 and not ns.MSUF2.CaptureHistory, "gesture parsed Options")
    local undo, redo = H.historyUndo, H.historyRedo
    local depth = H.GetHistoryState().undoCount
    world:LoadGraph("MidnightSimpleUnitFrames_Options", World.Graph(root, World.OptionsTOC(suffix), "enUS", gameType), world.options)
    Check(world:FirstFailure() == nil, "late Options graph failed")
    local M = ns.MSUF2
    Check(M.ApplyService == apply and ns.History == H, "late UI replaced a core service")
    Check(M.historyUndo == undo and M.historyRedo == redo and H.GetHistoryState().undoCount == depth,
        "late UI lost or duplicated steps")
    Check(M.StartHistorySession("menu") and H.GetHistoryState().activeSurfaces == 2, "menu failed to join session")
    Check(M.Undo() and env.MSUF_DB.player.offsetX == initial + 17, "late menu could not undo core popup")
    Check(M.Redo() and env.MSUF_DB.player.offsetX == initial + 19, "late menu could not redo core popup")
    local original, intercepted = M.RequestUnitApply, 0
    M.RequestUnitApply = function(...)
        intercepted = intercepted + 1
        return original(...)
    end
    Check(M.RequestUnitDomains("player", "wrapped", { history = false, preview = false }) ~= false
        and intercepted == 1, "legacy request wrap recursed or lost interception")
    M.RequestUnitApply = original
    Check(em.State.CancelAll() ~= false and env.MSUF_DB.player.offsetX == initial, "Cancel All lost entry marker")
    Check(H.GetHistoryState().activeSurfaces == 1, "Cancel All closed the menu surface")
    M.EndHistorySession("menu")
    Check(H.GetHistoryState().activeSurfaces == 0 and loads == 0, "exit leaked a surface or loaded Options")
    -- A step recorded without a label is stored as "Menu change", never under the addon's internal name.
    Check(H.CaptureHistory(nil, "test:unlabelled", function() env.MSUF_DB.player.offsetX = initial + 5 return true end)
        and H.historyUndo[#H.historyUndo].label == "Menu change",
        "an unlabelled step must be stored as \"Menu change\": " .. tostring((H.historyUndo[#H.historyUndo] or {}).label))

    -- Only one field changes. The owner still needs the complete state after leaving Edit Mode.
    M.ClearHistory()
    local key = "external:historytest:minimap"
    Check(em.State.Enter("player") ~= false, "cross-surface entry refused")
    Check(em.ExternalElements.Nudge(key, 3, 0) and extX == 3, "external move refused")
    em.State.Exit()
    Check(H.GetHistoryState().activeSurfaces == 0, "edit exit left an open surface")
    Check(M.StartHistorySession("menu"), "menu did not reopen")
    local ok, why = M.Undo()
    Check(ok and extX == 0, "menu failed to undo saved Edit Mode change: " .. tostring(why))
    M.EndHistorySession("menu")
    Check(em.State.Enter("player") ~= false, "edit mode did not reopen")
    Check(em.Undo.DoRedo() and extX == 3, "HUD failed to redo menu undo")
    em.State.Exit()
    Check(M.StartHistorySession("menu"), "menu reopen after redo failed")
    Check(M.GetHistoryState().canResetAll and M.GetHistoryState().sessionUndoCount == 1, "Undo all forgot the saved edit")
    Check(M.ResetHistorySession() and extX == 0, "menu Undo all lost the saved edit")
    M.EndHistorySession("menu")

    -- An already settled menu has no pending comparison to seed newly visible owners.
    Check(M.StartHistorySession("menu") and em.State.Enter("player") ~= false, "clean menu join failed")
    Check(em.ExternalElements.Nudge(key, 2, 0) and extX == 2, "first joined move failed")
    em.State.Exit()
    Check(M.Undo() and extX == 0, "the first move on a clean join lost its starting position")
    M.ClearHistory()
    M.EndHistorySession("menu")

    -- A scoped menu change can leave its wider comparison pending at Edit Mode entry.
    local x = env.MSUF_DB.player.offsetX
    Check(M.StartHistorySession("menu"), "menu entry refused")
    Check(M.SetUnitValue("player", "offsetX", x + 7, "test"), "menu write failed")
    Check(em.State.Enter("player") ~= false, "joint entry failed")
    Check(em.ExternalElements.Nudge(key, 5, 0) and extX == 5, "joint move refused")
    em.State.Exit()
    Check(M.Undo() and extX == 0 and env.MSUF_DB.player.offsetX == x + 7, "menu failed to undo joined move")
    M.EndHistorySession("menu")
    Check(em.State.Enter("player") ~= false, "HUD reopen failed")
    Check(em.Undo.DoUndo() and env.MSUF_DB.player.offsetX == x, "HUD could not undo a closed menu step")
    Check(em.Undo.DoRedo() and env.MSUF_DB.player.offsetX == x + 7, "HUD could not redo a closed menu step")
    Check(em.ExternalElements.Nudge(key, 4, 0), "move before discard refused")
    em.State.CancelAll()
    Check(extX == 0 and env.MSUF_DB.player.offsetX == x + 7, "discard crossed the earlier menu boundary")
    Check(M.StartHistorySession("menu") and M.GetHistoryState().sessionUndoCount == 1, "discard lost earlier change")
    Check(M.ResetHistorySession() and env.MSUF_DB.player.offsetX == x, "reset missed earlier menu step")
    M.EndHistorySession("menu")

    -- A registered element has a baseline even when the owner joined during editing.
    Check(ns.EditModeAPI.UnregisterElement("HistoryTest", "minimap"), "unregister failed")
    Check(em.State.Enter("player") ~= false, "late entry failed")
    Check(ns.EditModeAPI.RegisterElement("HistoryTest", element), "late registration refused")
    Check(em.ExternalElements.Nudge(key, 6, 0) and extX == 6, "late registration move failed")
    em.State.Exit()
    Check(M.StartHistorySession("menu") and M.ResetHistorySession() and extX == 0, "Undo all missed late owner")
    M.EndHistorySession("menu")

    -- An owner may reject the restored position after a partial write.
    Check(em.State.Enter("player") ~= false and em.ExternalElements.Nudge(key, 8, 0), "move before refusal failed")
    em.State.Exit()
    Check(M.StartHistorySession("menu"), "menu reopen before refusal failed")
    refuse = 0
    local entry = H.historyUndo[#H.historyUndo]
    local reports = {}
    world.env.geterrorhandler = function() return function(message) reports[#reports + 1] = message end end
    ok, why = M.Undo()
    Check(not ok and why == "history_restore_failed" and extX == 8, "owner refusal lost its rollback")
    Check(H.historyUndo[#H.historyUndo] == entry and #reports == 1, "refusal consumed the step or lost its error")
    refuse = nil
    Check(ns.EditModeAPI.UnregisterElement("HistoryTest", "minimap"), "owner removal failed")
    ok, why = M.Undo()
    Check(not ok and why == "history_snapshot_failed" and H.historyUndo[#H.historyUndo] == entry,
        "an unavailable owner must block the step before any write")
    Check(ns.EditModeAPI.RegisterElement("HistoryTest", element), "owner return failed")
    Check(M.Undo() and extX == 0, "retry after refusal lost the complete state")
    M.EndHistorySession("menu")

    -- Combat during a drag: the place held last stays, as one step of its own once combat is over.
    do
        local db = env.MSUF_DB
        local g = db.general
        local function Tick(frame) local update = frame:GetScript("OnUpdate") if update then update(frame, 0.02) end end
        local function Named(name)
            for _, frame in ipairs(world.widgets.frames) do if frame:GetName() == name then return frame end end
        end
        M.StartHistorySession("menu")
        local function CombatDrag(name, prepare, hold, drop, Saved, before, after)
            M.CaptureHistory(name, "test:combat", prepare)
            Check(em.State.Enter("player") ~= false, name .. ": entry before combat failed")
            world.widgets:RunTimers(100)
            local steps, playerX = M.GetHistoryState().undoCount, db.player.offsetX
            local frame = hold()
            Tick(frame)
            world:EnterCombat()
            Check(not em.State.IsActive(), name .. ": combat left Edit Mode open")
            drop(frame)
            Check(Saved() == after, name .. ": combat left it at " .. Saved())
            world:LeaveCombat()
            world.widgets:RunTimers(100)
            Check(em.State.Enter("player") ~= false and em.Nudge.By(7, 0), name .. ": nudge after combat failed")
            world.widgets:RunTimers(100)
            Check(em.Undo.DoUndo() and db.player.offsetX == playerX and Saved() == after, name .. ": Undo after combat took the drag along")
            if before ~= after then
                Check(em.Undo.DoUndo() and Saved() == before, name .. ": the drag cut by combat cannot be undone")
            end
            Check(M.GetHistoryState().undoCount == steps, name .. ": the drag cut by combat is not one step")
            em.State.Exit()
        end
        local oldSource, oldAnchor = g.unitTooltipProvider, g.unitTooltipAnchor
        local function Tooltip() return tostring(g.tooltipPosX) .. " " .. tostring(g.tooltipPosY) end
        local function FixTooltip() g.unitTooltipProvider, g.unitTooltipAnchor, g.tooltipPosX, g.tooltipPosY = "MSUF", "FIXED", 500, 300 end
        local sample, handle, moving = Named("MSUF_PlayerInfoFrame"), Named("MSUF_TooltipDragHandle")
        local start, stop, hide = sample.StartMoving, sample.StopMovingOrSizing, handle.Hide
        -- This world hides a frame without its OnHide.
        handle.Hide = function(self)
            local shown, script = self:IsShown(), self:GetScript("OnHide")
            hide(self)
            if shown and script then script(self) end
        end
        sample.StartMoving = function() moving = true end
        sample.StopMovingOrSizing = function() moving = false end
        local function HoldTooltip()
            handle:GetScript("OnDragStart")(handle)
            sample.left, sample.bottom = 900, 100
            return handle
        end
        CombatDrag("tooltip", FixTooltip, HoldTooltip, function()
            Check(not sample:IsShown() and not moving, "the tooltip still follows the cursor in combat")
            sample.left, sample.bottom = 640, 480
            handle:GetScript("OnDragStop")(handle)
            sample.left, sample.bottom = nil, nil
        end, Tooltip, "500 300", "900 100")
        -- Cancel All during a drag: a late drop does not bring the place back.
        Check(em.State.Enter("player") ~= false, "entry before Cancel All failed")
        world.widgets:RunTimers(100)
        Tick(HoldTooltip())
        em.State.CancelAll()
        handle:GetScript("OnDragStop")(handle)
        sample.left, sample.bottom, sample.StartMoving, sample.StopMovingOrSizing = nil, nil, start, stop
        handle.Hide = hide
        Check(Tooltip() == "500 300" and not moving, "Cancel All during a drag left the tooltip at " .. Tooltip())
        M.CaptureHistory("Tooltip", "test:combat", function()
            g.unitTooltipProvider, g.unitTooltipAnchor, g.tooltipPosX, g.tooltipPosY = oldSource, oldAnchor, nil, nil
        end)
        -- The marker writes while it moves, like the frames.
        local boss, cfg = env.CreateFrame("Frame", nil, env.UIParent), { bossTarget = true, bossTargetStyle = "ARROW", bossTargetX = -28, bossTargetY = 0 }
        boss._msufBossPreviewForced, boss._msufBorderRuntimeCfg = true, cfg
        local marker = ns.BossTargetIndicator.Apply(boss, cfg)
        ns.BossTargetIndicator.SetPreviewInteractive(boss, true)
        local cursorX, cursorY, cursor = 500, 500, env.GetCursorPosition
        env.GetCursorPosition = function() return cursorX, cursorY end
        CombatDrag("boss target marker", function()
            db.boss.bossTargetIndicatorOffsetX, db.boss.bossTargetIndicatorOffsetY = -28, 0
        end, function()
            marker:GetScript("OnDragStart")(marker)
            cursorX, cursorY = 420, 540
            return marker
        end, function()
            cursorX, cursorY = 100, 100
            Tick(marker)
            marker:GetScript("OnDragStop")(marker)
        end, function() return db.boss.bossTargetIndicatorOffsetX .. " " .. db.boss.bossTargetIndicatorOffsetY end, "-28 0", "-108 40")
        env.GetCursorPosition = cursor
        -- A timer bar can be needed in combat at once: it drops the drag and stands at its saved place, also outside Edit Mode.
        local bars = ns.TimerBars
        local breath = bars.States.breath.frame
        local release = breath.StopMovingOrSizing
        -- The client leaves a moved frame anchored where it was let go.
        breath.StopMovingOrSizing = function(self)
            release(self)
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", env.UIParent, "BOTTOMLEFT", 900, 100)
        end
        local function Timer() return bars.Get("breath", "x") .. " " .. bars.Get("breath", "y") end
        local function PlaceTimer() return bars.Set("breath", "enabled", true) and bars.SavePosition("breath", 10, 200) end
        local function HoldTimer() breath:GetScript("OnDragStart")(breath) return breath end
        local function AtSavedPlace(when)
            local point, _, _, pointX, pointY = breath:GetPoint(1)
            Check(not breath.moving, when .. ": the timer still follows the cursor")
            Check(point == "CENTER" and pointX == 10 and pointY == 200, ("%s: the timer stands at %s %s %s"):format(when, point, pointX, pointY))
        end
        CombatDrag("breath timer", PlaceTimer, HoldTimer, function() AtSavedPlace("Edit Mode") end, Timer, "10 200", "10 200")
        -- Edit Mode can hear the combat start first; its exit then ends the bars' own combat event.
        local function HoldTimerHeardLast()
            local frames, moved = world.widgets.frames, false
            for index, frame in ipairs(frames) do
                local events = rawget(frame, "events")
                if events and events.PLAYER_REGEN_DISABLED and events.MIRROR_TIMER_START then
                    table.insert(frames, (table.remove(frames, index)))
                    moved = true
                    break
                end
            end
            Check(moved, "the timer bars do not listen for combat in Edit Mode")
            return HoldTimer()
        end
        CombatDrag("breath timer after Edit Mode", PlaceTimer, HoldTimerHeardLast, function() AtSavedPlace("Edit Mode first") end, Timer, "10 200", "10 200")
        -- Escape or Done can close Edit Mode while the mouse button is still down.
        Check(em.State.Enter("player") ~= false, "entry before closing on a held timer failed")
        world.widgets:RunTimers(100)
        HoldTimer()
        em.State.Exit()
        AtSavedPlace("Edit Mode closed")
        Check(bars.SetPreview(true), "the menu's timer preview did not open")
        HoldTimer()
        world:EnterCombat()
        AtSavedPlace("menu preview")
        world:LeaveCombat()
        breath.StopMovingOrSizing = release
        M.EndHistorySession("menu")
    end
    -- A pending external drag takes no snapshots in combat and commits after the lock clears.
    Check(em.State.Enter("player") ~= false, "entry before combat failed")
    M.ClearHistory()
    Check(em.Undo.BeginChange("external", key), "external drag refused")
    extX = 11
    local reads = ownerReads
    ns.Util.InCombat("PLAYER_REGEN_DISABLED")
    em.State.Exit("combat")
    world.widgets:SetCombat(true)
    Check(not M.StartHistorySession("menu") and not M.FlushDeferredHistory(), "history opened in combat")
    Check(ownerReads == reads and H.GetHistoryState().activeSurfaces == 0, "combat exit took a snapshot or kept an editor open")
    world.widgets:SetCombat(false)
    ns.Util.InCombat("PLAYER_REGEN_ENABLED")
    world:FireEvent("PLAYER_REGEN_ENABLED")
    Check(M.StartHistorySession("menu") and M.GetHistoryState().undoCount == 1, "combat edit was lost or duplicated")
    Check(M.Undo() and extX == 0 and M.Redo() and extX == 11, "deferred owner state incomplete")
    Check(M.ResetHistorySession() and extX == 0, "reset missed deferred drag")
    M.EndHistorySession("menu")

    -- The first editor after a combat-cut menu write can be Edit Mode.
    Check(M.StartHistorySession("menu") and M.BeginHistoryTransaction("menu drag", "menu:drag"), "menu drag refused")
    env.MSUF_DB.player.offsetX = x + 3
    ns.Util.InCombat("PLAYER_REGEN_DISABLED")
    M.EndHistorySession("menu")
    ns.Util.InCombat("PLAYER_REGEN_ENABLED")
    Check(em.State.Enter("player") ~= false and em.ExternalElements.Nudge(key, 9, 0), "move after menu combat failed")
    em.State.Exit()
    Check(M.StartHistorySession("menu") and M.Undo() and extX == 0, "deferred menu step swallowed an owner")
    Check(ns.EditModeAPI.UnregisterElement("HistoryTest", "minimap"), "unregister after undo failed")
    Check(M.ResetHistorySession() and env.MSUF_DB.player.offsetX == x, "an undone external move blocked menu reset")
    M.EndHistorySession("menu")

    -- Changes in registration are never themselves user edits.
    Check(em.State.Enter("player") ~= false, "entry before lazy registration failed")
    Check(M.CaptureHistory("lazy registration", "test:registration", function()
        assert(ns.EditModeAPI.RegisterElement("HistoryTest", element))
        env.MSUF_DB.player.offsetX = x + 2
        return true
    end), "registration transaction failed")
    Check(em.Undo.DoUndo() and env.MSUF_DB.player.offsetX == x, "registration poisoned the HUD step")
    em.State.Exit()

    -- Replay the same gestures through the core service and both editor surfaces.
    local function MoveAndOpenMenu()
        M.ClearHistory()
        Check(em.State.Enter("player") ~= false and em.ExternalElements.Nudge(key, 3, 0), "move before menu failed")
        em.State.Exit()
        Check(M.StartHistorySession("menu") and extX == 3, "menu failed to retain the edit")
    end
    MoveAndOpenMenu()
    Check(M.Undo() and extX == 0, "menu undo failed")
    M.EndHistorySession("menu")
    Check(H.Redo() and extX == 3, "closed redo failed")
    Check(M.StartHistorySession("menu") and M.GetHistoryState().canResetAll, "closed redo lost its reset point")
    Check(M.ResetHistorySession() and extX == 0, "closed redo could not be reset")
    M.EndHistorySession("menu")

    MoveAndOpenMenu()
    Check(em.State.Enter(nil, { provider = "ellesmere" }) ~= false, "alternate editor failed to join")
    Check(M.Undo() and extX == 0, "alternate editor lost the full owner payload")
    em.State.Exit()
    M.EndHistorySession("menu")

    MoveAndOpenMenu()
    local registered = true
    assert(H.RegisterHistoryProvider("test-rejoin", function() return { on = registered } end, function(payload)
        if payload.on and not registered then assert(ns.EditModeAPI.RegisterElement("HistoryTest", element)) end
        registered = payload.on
        return true
    end))
    assert(H.CaptureHistory("Disable owner", "test:unload", function()
        registered = false
        assert(ns.EditModeAPI.UnregisterElement("HistoryTest", "minimap"))
        return true
    end))
    Check(M.Undo() and registered and M.Undo() and extX == 0, "owner rejoining during restore received a partial payload")
    local function MovePlayer()
        assert(M.CaptureHistory("Move native", "unit:player:offsetX", function()
            env.MSUF_DB.player.offsetX = x + 17
            return true
        end))
    end
    MovePlayer()
    H.UnregisterHistoryProvider("test-rejoin")
    Check(M.Undo() and env.MSUF_DB.player.offsetX == x, "stale provider blocked an unrelated undo")
    M.EndHistorySession("menu")

    local chat, warnings = ns.Chat, 0
    ns.Chat = function(tone, message)
        if tone == "warn" and message then warnings = warnings + 1 end
    end
    MoveAndOpenMenu()
    assert(ns.EditModeAPI.UnregisterElement("HistoryTest", "minimap"))
    Check(not M.Undo() and H.GetHistoryState().undoCount == 1 and warnings == 1, "missing owner lost its step or warning")
    MovePlayer()
    warnings = 0
    Check(M.ResetHistorySession() and env.MSUF_DB.player.offsetX == x and warnings == 1, "missing owner blocked native reset")
    Check(H.GetHistoryState().undoCount == 0 and not H.GetHistoryState().canResetAll, "partial reset left stale steps")
    M.EndHistorySession("menu")
    extX = 0
    assert(ns.EditModeAPI.RegisterElement("HistoryTest", element))
    for _, fault in ipairs({ "absent", "refused", "before", "none" }) do
        assert(M.StartHistorySession("menu") and em.State.Enter("player") ~= false)
        assert(em.ExternalElements.Nudge(key, 3, 0))
        MovePlayer()
        if fault == "absent" then assert(ns.EditModeAPI.UnregisterElement("HistoryTest", "minimap")) end
        if fault == "refused" then refuse = 0 end
        if fault == "before" then refuse = "before" end
        warnings, writes = 0, 0
        em.State.CancelAll()
        local result = H.GetHistoryState()
        Check(env.MSUF_DB.player.offsetX == x and result.activeSurfaces == 1, "discard left native edits: " .. fault)
        Check(not result.canUndo and not result.canResetAll and result.sessionUndoCount == 0, "discard leaked steps: " .. fault)
        Check(warnings == (fault == "none" and 0 or 1), "discard warning count: " .. fault)
        Check(writes == (fault == "absent" and 0 or 1), "discard repeated the owner write: " .. fault)
        if fault == "absent" then
            extX = 0
            assert(ns.EditModeAPI.RegisterElement("HistoryTest", element))
        end
        refuse = nil
        if fault == "before" then
            Check(extX == 3 and not M.CheckpointHistory("Refresh", "test:refresh"), "discard left an incorrect owner cursor")
            extX = 0
        end
        M.EndHistorySession("menu")
        M.ClearHistory()
    end

    -- Unavailable owners cannot consume the only step. A mixed reset still
    -- rolls back atomically on an explicit rejection from a registered owner.
    MoveAndOpenMenu()
    assert(ns.EditModeAPI.UnregisterElement("HistoryTest", "minimap"))
    warnings = 0
    Check(not M.ResetHistorySession() and H.GetHistoryState().undoCount == 1 and warnings == 1, "empty reset lost the step")
    assert(ns.EditModeAPI.RegisterElement("HistoryTest", element))
    MovePlayer()
    refuse = 0
    Check(not M.ResetHistorySession() and extX == 3 and env.MSUF_DB.player.offsetX == x + 17
        and H.GetHistoryState().undoCount == 2, "rejected reset lost its rollback or steps")
    refuse = nil
    Check(M.ResetHistorySession() and extX == 0 and env.MSUF_DB.player.offsetX == x, "reset retry failed")
    M.EndHistorySession("menu")

    -- A failed profile restore must leave the opening marker available.
    local reject = false
    assert(H.RegisterHistoryProvider("test-reject", function() return {} end, function() return not reject end))
    assert(em.State.Enter("player") ~= false)
    MovePlayer()
    reject = true
    Check(em.State.CancelAll() == false and em.State.IsActive() and H.GetHistoryState().canUndo, "failed discard closed editor")
    reject = false
    Check(em.State.CancelAll() ~= false and not em.State.IsActive() and env.MSUF_DB.player.offsetX == x, "discard retry failed")
    H.UnregisterHistoryProvider("test-reject")
    ns.Chat = chat

    -- The scoped diff settles only after combat. Undo All must include the second root.
    local target = env.MSUF_DB.target.offsetX
    for _, firstUndo in ipairs({ false, true }) do
        assert(M.StartHistorySession("menu"))
        assert(H.CaptureHistory("Two roots", "unit:player:offsetX", function()
            env.MSUF_DB.player.offsetX = x + 27
            env.MSUF_DB.target.offsetX = target + 17
            return true
        end, "player"))
        Check(#H.historyUndo[1].diff == 1, "fixture did not leave the second root pending")
        ns.Util.InCombat("PLAYER_REGEN_DISABLED")
        M.EndHistorySession("menu")
        Check(#H.historyUndo[1].diff == 1, "history settled in combat")
        ns.Util.InCombat("PLAYER_REGEN_ENABLED")
        Check(M.StartHistorySession("menu") and #H.historyUndo[1].diff == 2, "reopen did not settle both roots")
        if firstUndo then Check(M.Undo() and not M.GetHistoryState().canResetAll, "undo left a phantom reset") end
        Check(M.ResetHistorySession() and env.MSUF_DB.player.offsetX == x and env.MSUF_DB.target.offsetX == target,
            "reset left or reinstated an edit after combat")
        M.EndHistorySession("menu")
    end

    -- A step can live only in the opening marker when the budget evicts it.
    assert(M.StartHistorySession("menu"))
    assert(H.CaptureHistory("First", "test:one", function()
        env.MSUF_DB.player.offsetX = x + 3
        env.MSUF_DB.testChunk = ("a"):rep(300000)
        return true
    end))
    M.EndHistorySession("menu")
    assert(em.State.Enter("player") ~= false and H.Undo() and env.MSUF_DB.player.offsetX == x)
    assert(H.CaptureHistory("Second", "test:two", function()
        env.MSUF_DB.testChunk = ("b"):rep(4000000)
        return true
    end))
    em.State.CancelAll()
    assert(M.StartHistorySession("menu"))
    local trimmed = H.GetHistoryState()
    Check(not trimmed.canUndo and trimmed.stepsDropped and trimmed.canResetAll, "discard hid eviction from the opening stack")
    Check(env.MSUF_DB.player.offsetX == x + 3 and M.ResetHistorySession() and env.MSUF_DB.player.offsetX == x
        and env.MSUF_DB.testChunk == nil, "eviction damaged the session reset point")
    M.EndHistorySession("menu")

    -- A listener changing registration during teardown must not change the
    -- already accepted discard target, with or without a surviving menu.
    ns.Chat = function(tone) if tone == "warn" then warnings = warnings + 1 end end
    local removeOnClose
    env.MSUF_RegisterAnyEditModeListener(function(active)
        if not active and removeOnClose then
            removeOnClose = false
            assert(ns.EditModeAPI.UnregisterElement("HistoryTest", "other"))
        end
    end)
    for _, menuOpen in ipairs({ false, true }) do
        M.ClearHistory()
        if menuOpen then assert(M.StartHistorySession("menu")) end
        assert(ns.EditModeAPI.RegisterElement("HistoryTest", {
            id = "other", label = "Other", getFrame = element.getFrame,
            captureState = function() return { x = 0, y = 0 } end, restoreState = function() return true end,
            movePosition = element.movePosition,
        }))
        local schedule = em.State.After
        em.State.After = function(name, delay, run)
            if name == "EditMode.Enter" then return run() end
            return schedule(name, delay, run)
        end
        assert(em.State.Enter("player") ~= false and em.ExternalElements.Nudge(key, 3, 0))
        em.State.After = schedule
        removeOnClose = true
        em.State.CancelAll()
        Check(not removeOnClose and extX == 0, "teardown callback rewrote the discard target")
        if menuOpen then
            Check(not M.GetHistoryState().canResetAll and not M.CheckpointHistory("Refresh", "test:refresh"), "stale menu after teardown")
            M.EndHistorySession("menu")
        end
    end

    for _, discard in ipairs({ false, true }) do
        M.ClearHistory()
        registered = true
        assert(H.RegisterHistoryProvider("test-rejoin", function() return { on = registered } end, function(payload)
            if payload.on and not registered then assert(ns.EditModeAPI.RegisterElement("HistoryTest", element)) end
            if not payload.on and registered then assert(ns.EditModeAPI.UnregisterElement("HistoryTest", "minimap")) end
            registered = payload.on
            return true
        end))
        assert(em.State.Enter("player") ~= false and em.ExternalElements.Nudge(key, 3, 0))
        if not discard then em.State.Exit() assert(M.StartHistorySession("menu")) end
        assert(H.CaptureHistory("Disable owner", "test:unload", function()
            registered = false
            assert(ns.EditModeAPI.UnregisterElement("HistoryTest", "minimap"))
            return true
        end))
        warnings = 0
        if discard then
            em.State.CancelAll()
        else
            refuse = 0
            Check(not M.ResetHistorySession() and extX == 3 and H.GetHistoryState().undoCount == 2,
                "refusal on rejoin lost owner data or steps")
            refuse = nil
            assert(M.ResetHistorySession())
        end
        Check(registered and extX == 0 and warnings == 0, "bulk restore skipped a returning element: " .. tostring(discard))
        if not discard then M.EndHistorySession("menu") end
        H.UnregisterHistoryProvider("test-rejoin")
    end

    M.ClearHistory()
    local value = 5
    local function CaptureValue() return { amount = value } end
    local function RestoreValue(payload) value = payload.amount return true end
    assert(H.RegisterHistoryProvider("test-deferred", CaptureValue, RestoreValue))
    assert(M.StartHistorySession("menu") and M.BeginHistoryTransaction("menu drag", "menu:drag"))
    env.MSUF_DB.player.offsetX = x + 3
    ns.Util.InCombat("PLAYER_REGEN_DISABLED")
    M.EndHistorySession("menu")
    H.UnregisterHistoryProvider("test-deferred")
    ns.Util.InCombat("PLAYER_REGEN_ENABLED")
    Check(M.StartHistorySession("menu") and M.Undo() and env.MSUF_DB.player.offsetX == x,
        "an unregistered provider blocked deferred native undo")
    M.ClearHistory()
    assert(H.RegisterHistoryProvider("test-deferred", CaptureValue, RestoreValue))
    assert(H.CaptureHistory("Provider", "test:provider", function() value = 9 return true end))
    assert(M.Undo() and value == 5)
    H.UnregisterHistoryProvider("test-deferred")
    MovePlayer()
    Check(M.Undo() and not M.GetHistoryState().canResetAll, "undone provider left a phantom reset")
    M.EndHistorySession("menu")
    M.ClearHistory()
    assert(em.State.Enter("player") ~= false and em.ExternalElements.Nudge(key, 3, 0))
    assert(M.Undo() and extX == 0)
    assert(ns.EditModeAPI.UnregisterElement("HistoryTest", "minimap"))
    warnings = 0
    em.State.CancelAll()
    Check(warnings == 0, "discard warned about an already undone owner")
    assert(ns.EditModeAPI.RegisterElement("HistoryTest", element))

    local controller = em.ExternalProviders and em.ExternalProviders.Get and em.ExternalProviders.Get("ellesmere")
    if flavor == "Mainline" or flavor == "Forever" then Check(controller, "external shell bridge missing") end
    local function ExternalDiscard()
        if controller then return controller:OnModeChanged(false, "discard") end
        return em.State.CancelAll()
    end
    -- The alternate shell has already closed when it asks MSUF to discard.
    M.ClearHistory()
    assert(H.RegisterHistoryProvider("test-reject", function() return {} end, function() return not reject end))
    assert(em.State.Enter(nil, { provider = "ellesmere" }) ~= false)
    MovePlayer()
    reject = true
    ExternalDiscard()
    reject = false
    Check(not em.State.IsActive() and H.Undo() and env.MSUF_DB.player.offsetX == x, "alternate rejection stranded editor")
    H.UnregisterHistoryProvider("test-reject")
    M.ClearHistory()
    assert(em.State.Enter(nil, { provider = "ellesmere" }) ~= false)
    MovePlayer()
    ns.Util.InCombat("PLAYER_REGEN_DISABLED")
    ExternalDiscard()
    if controller then env.MSUF_SetMSUFEditModeDirect(false) end
    Check(em.State.IsExternalPreviewSuspended(), "duplicate close lost the deferred discard")
    Check(env.MSUF_DB.player.offsetX == x + 17, "alternate discard wrote in combat")
    ns.Util.InCombat("PLAYER_REGEN_ENABLED")
    world:FireEvent("PLAYER_REGEN_ENABLED")
    Check(not em.State.IsActive() and env.MSUF_DB.player.offsetX == x, "alternate combat discard never completed")
    ns.Chat = chat
    M.ClearHistory()

    -- A provider first loaded while a native step is deferred or partial
    -- contributes its current value, never a synthetic nil-to-table edit.
    for _, scoped in ipairs({ true, false }) do
        value = 5
        assert(M.StartHistorySession("menu"))
        if scoped then
            assert(M.SetUnitValue("player", "offsetX", x + 7, "test"))
        else
            assert(M.BeginHistoryTransaction("menu drag", "menu:drag"))
            env.MSUF_DB.player.offsetX = x + 7
        end
        ns.Util.InCombat("PLAYER_REGEN_DISABLED")
        M.EndHistorySession("menu")
        assert(H.RegisterHistoryProvider("test-late", CaptureValue, RestoreValue))
        ns.Util.InCombat("PLAYER_REGEN_ENABLED")
        assert(M.StartHistorySession("menu"))
        for _, change in ipairs(H.historyUndo[1].diff) do
            Check(change.path[1] ~= "externalProviders", "late provider registration leaked into native gesture")
        end
        assert(H.CaptureHistory("Provider", "test:provider", function() value = 9 return true end))
        Check(M.ResetHistorySession() and value == 5 and env.MSUF_DB.player.offsetX == x,
            "late provider did not return to its initial value")
        M.EndHistorySession("menu")
        H.UnregisterHistoryProvider("test-late")
    end

    -- A failed capture cannot supply a valid history marker or deferred step.
    assert(H.RegisterHistoryProvider("test-bad-capture", function() return false end, function() return true end))
    Check(not M.StartHistorySession("menu") and not M.BeginHistoryTransaction("bad", "menu:drag"), "accepted a missing baseline")
    ns.Util.InCombat("PLAYER_REGEN_DISABLED")
    M.EndHistorySession("menu")
    ns.Util.InCombat("PLAYER_REGEN_ENABLED")
    Check(not H.DeferPreparedHistory({ _msuf2PreparedHistory = true }), "accepted a deferred nil snapshot")
    Check(em.State.Enter("player") ~= false, "local snapshot fallback refused entry")
    env.MSUF_DB.player.offsetX = x + 11
    Check(em.State.CancelAll() ~= false and not em.State.IsActive() and env.MSUF_DB.player.offsetX == x,
        "failed history capture stranded the editor or lost its native fallback")
    H.UnregisterHistoryProvider("test-bad-capture")
    M.ClearHistory()

    -- A restored native leaf cannot justify clearing the sole unavailable change.
    assert(M.StartHistorySession("menu"))
    MovePlayer()
    assert(M.Undo() and em.State.Enter("player") ~= false and em.ExternalElements.Nudge(key, 3, 0))
    em.State.Exit()
    assert(ns.EditModeAPI.UnregisterElement("HistoryTest", "minimap"))
    Check(not M.ResetHistorySession() and H.GetHistoryState().undoCount == 1, "no-op reset lost the remaining external step")
    assert(ns.EditModeAPI.RegisterElement("HistoryTest", element))
    Check(M.ResetHistorySession() and extX == 0, "missing owner retry failed")

    -- A refused reset must leave the entire two-root step available for Undo.
    local rejectOnce = true
    assert(H.RegisterHistoryProvider("test-rollback", function() return {} end, function()
        if rejectOnce then rejectOnce = false return false end
        return true
    end))
    assert(H.CaptureHistory("Two roots", "unit:player:offsetX", function()
        env.MSUF_DB.player.offsetX = x + 10
        env.MSUF_DB.target.offsetX = target + 9
        return true
    end, "player"))
    Check(not M.ResetHistorySession() and env.MSUF_DB.target.offsetX == target + 9, "test reset was not rejected")
    Check(M.Undo() and env.MSUF_DB.player.offsetX == x and env.MSUF_DB.target.offsetX == target,
        "failed reset truncated the scoped step")
    M.EndHistorySession("menu")
    H.UnregisterHistoryProvider("test-rollback")
    M.ClearHistory()

    for _, scoped in ipairs({ false, true }) do
        local failNext
        assert(H.RegisterHistoryProvider("test-retry", function()
            if failNext then failNext = false return false end
            return {}
        end, function() return true end))
        assert(M.StartHistorySession("menu"))
        if scoped then
            assert(H.CaptureHistory("Two roots", "unit:player:offsetX", function()
                env.MSUF_DB.player.offsetX = x + 3
                env.MSUF_DB.target.offsetX = target + 4
                return true
            end, "player"))
        else
            assert(M.BeginHistoryTransaction("menu drag", "menu:drag"))
            env.MSUF_DB.player.offsetX = x + 3
        end
        ns.Util.InCombat("PLAYER_REGEN_DISABLED")
        M.EndHistorySession("menu")
        ns.Util.InCombat("PLAYER_REGEN_ENABLED")
        failNext = true
        Check(not M.StartHistorySession("menu"), "failed post-combat capture replaced the pending cursor")
        Check(M.StartHistorySession("menu") and M.Undo() and env.MSUF_DB.player.offsetX == x and env.MSUF_DB.target.offsetX == target,
            "capture retry lost a deferred or partial change")
        M.EndHistorySession("menu")
        M.ClearHistory()
        H.UnregisterHistoryProvider("test-retry")
    end

    local veto
    assert(H.RegisterHistoryProvider("test-drag-rejection", function() return {} end, function()
        if veto then veto = false return false end
        return true
    end))
    assert(em.State.Enter(nil, { provider = "ellesmere" }) ~= false)
    assert(M.StartHistorySession("menu") and M.BeginHistoryTransaction("menu drag", "menu:drag"))
    env.MSUF_DB.player.offsetX = x + 3
    ns.Util.InCombat("PLAYER_REGEN_DISABLED")
    M.EndHistorySession("menu")
    ExternalDiscard()
    veto = true
    ns.Util.InCombat("PLAYER_REGEN_ENABLED")
    world:FireEvent("PLAYER_REGEN_ENABLED")
    Check(not em.State.IsActive() and env.MSUF_DB.player.offsetX == x + 3, "rejected combat discard did not retain the drag")
    Check(H.Undo() and env.MSUF_DB.player.offsetX == x, "alternate rejection lost the deferred menu step")
    H.UnregisterHistoryProvider("test-drag-rejection")
    M.ClearHistory()

    -- The menu can remain visible after its first post-combat capture
    -- fails. A new edit must not overtake the pending drag.
    for _, prepared in ipairs({ false, true }) do
        local failures = 0
        assert(H.RegisterHistoryProvider("test-order", function()
            if failures > 0 then failures = failures - 1 return false end
            return {}
        end, function() return true end))
        assert(M.StartHistorySession("menu") and M.BeginHistoryTransaction("menu drag", "menu:drag"))
        env.MSUF_DB.player.offsetX = x + 3
        ns.Util.InCombat("PLAYER_REGEN_DISABLED")
        M.EndHistorySession("menu")
        ns.Util.InCombat("PLAYER_REGEN_ENABLED")
        failures = 2
        assert(not M.StartHistorySession("menu"))
        local savedChat, notices = ns.Chat, 0
        ns.Chat = function(tone) if tone == "warn" then notices = notices + 1 end end
        Check(not H.Undo() and notices == 1, "failed pending undo did not warn")
        ns.Chat = savedChat
        if prepared then
            local change = assert(H.PrepareHistoryChange("second", "test:second"))
            env.MSUF_DB.player.offsetX = x + 5
            assert(H.CommitPreparedHistory(change))
        else
            assert(H.CaptureHistory("second", "test:second", function()
                env.MSUF_DB.player.offsetX = x + 5
                return true
            end))
        end
        Check(H.Undo() and env.MSUF_DB.player.offsetX == x + 3, "new edit overtook the interrupted drag")
        Check(H.Undo() and env.MSUF_DB.player.offsetX == x, "second undo did not reach the initial value")
        H.UnregisterHistoryProvider("test-order")
        M.EndHistorySession("menu")
        M.ClearHistory()
    end

    -- A suspended shell can outlive a provider of a synthetic profile root.
    -- The root must return on the next comparison, without a combat capture.
    local rootReads, modules = 0, { enabled = true }
    ns.ProfileFields.RegisterExternal("suiteModules", {
        Resolve = function() rootReads = rootReads + 1 return modules end,
    })
    assert(H.RegisterHistoryProvider("test-covered", function() return { modules = modules } end,
        function() return true end, { roots = { suiteModules = true }, covers = function() return true end }))
    assert(em.State.Enter(nil, { provider = "ellesmere" }) ~= false)
    ns.Util.InCombat("PLAYER_REGEN_DISABLED")
    em.State.SuspendExternalPreview()
    local beforeRemoval = rootReads
    H.UnregisterHistoryProvider("test-covered")
    Check(rootReads == beforeRemoval, "provider removal captured the root in combat")
    ns.Util.InCombat("PLAYER_REGEN_ENABLED")
    MovePlayer()
    for _, change in ipairs(H.historyUndo[1].diff) do
        Check(change.path[2] ~= "suiteModules" and change.path[1] ~= "_msuf2HistoryOwners", "provider root leaked into native undo")
    end
    ExternalDiscard()
    Check(not em.State.IsActive() and env.MSUF_DB.player.offsetX == x and modules.enabled, "owner handoff broke discard")
    M.ClearHistory()

    -- Simulate a generation change whose normal rebase was blocked at the combat edge.
    Check(M.StartHistorySession("menu"), "profile test entry failed")
    Check(M.SetUnitValue("player", "offsetX", x + 9, "test"), "profile test write failed")
    M.EndHistorySession("menu")
    ns.ProfileRuntime.BeforeMutation()
    Check(M.StartHistorySession("menu"), "profile test reopen refused")
    Check(not M.GetHistoryState().canResetAll and not M.GetHistoryState().canUndo, "opened a previous profile's history")
    Check(env.MSUF_DB.player.offsetX == x + 9, "profile boundary wrote old values")
    M.EndHistorySession("menu")
end
print("PASS core-only Edit Mode history and late Options bridge: " .. checks .. " checks; selected client set")
