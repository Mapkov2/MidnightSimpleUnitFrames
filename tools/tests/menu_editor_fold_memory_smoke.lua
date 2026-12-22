-- menu_editor_fold_memory_smoke.lua <repoRoot> <client>
--
-- The unit editor lists homes now (MSUF_Menu2_UnitEditorHomes.lua): no groups fold. What the parts list kept, the homes keep: the
-- open home of each frame, its open tab and its open sections survive a resize, maximizing and restoring, minimizing, Edit Mode
-- parking, a re-layout and a page rebuild; entering (another page and back, the menu closed and opened, a frame switch and back, a
-- reload) opens the frame's remembered home again (the parts list's fold rule of 2026-12-06, for homes).
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local saved

local function Open()
    local M
    local mw = World.Open(root, client, {
        open = not saved,
        beforeCore = function(world)
            World.InstallNativeUnitInputs(world)
            local env, Methods = world.env, world.widgets.Methods
            env.GetCurrentKeyBoardFocus = function() return nil end
            env.IsControlKeyDown = function() return false end
            env.IsShiftKeyDown = function() return false end
            env.GetCursorPosition = function() return 360, 240 end
            env.UIParent:SetSize(1920, 1080)
            -- What the last session saved (the second world is the reload).
            if saved then env.MSUF_GlobalDB = saved end
            -- The fake text widgets keep no colour: remember the last one each label was given.
            local setTextColor = Methods.SetTextColor
            function Methods.SetTextColor(self, r, g, b, a)
                self.textColor = { r, g, b }
                return setTextColor(self, r, g, b, a)
            end
            -- The client tells a shown frame when an ancestor hides or shows it; the stub does not. The editor body gets that here.
            local function Visible(frame)
                while frame do
                    if not frame.shown then return false end
                    frame = frame.parent
                end
                return true
            end
            for _, name in ipairs({ "Show", "Hide", "SetShown", "SetParent" }) do
                local method = Methods[name]
                Methods[name] = function(self, ...)
                    local entry = M and M.cache and M.cache[M.activeKey]
                    local body = entry and entry.editorUI and entry.editorUI.body
                    local was = body and Visible(body)
                    method(self, ...)
                    if body and Visible(body) ~= was then World.FireScript(body, was and "OnHide" or "OnShow") end
                end
            end
        end,
        clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    })
    M = mw.M
    M.Theme.ReducedMotionEnabled = function() return true end
    return mw, M
end

local mw, M = Open()
local function Settle()
    mw:RunTimers()
    M.Theme.StopAllMenuAnimations()
end
-- The widget fixture does not calculate anchor-driven sizes: the list needs a height to paint its headings.
local function Sized(page)
    local ui = assert(M.cache[page or "uf_editor"].editorUI)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui.listScroll:SetHeight(page == "frame_defaults" and 900 or 460)
    ui:Layout()
    return ui
end
local function WindowStates(page, ui, State, state, changeWide, reveal)
    -- Resizing re-selects the page. It must keep both home sections and category folds.
    local version = M._msuf2LayoutVersion or 0
    mw.win:SetHeight(850)
    local cursorY = 400
    mw.env.GetCursorPosition = function() return 300, cursorY end
    World.FireScript(mw.win.resizeGrip, "OnMouseDown", "LeftButton")
    assert(mw.win._msuf2ResizeState, "the resize grip did not start")
    cursorY = cursorY + 180
    World.FireScript(mw.win.resizeGrip, "OnMouseUp", "LeftButton")
    Settle()
    assert((M._msuf2LayoutVersion or 0) > version, "the grip did not resize the menu")
    ui = Sized(page)
    assert(M.activeKey == page and State(ui) == state, "a resize of the menu showed " .. State(ui) .. ", not " .. state)
    -- Maximizing shows the page's other window layout (a second editor) and restoring returns to the first: both show the same home.
    mw.win.maximizeButton:Click()
    Settle()
    assert(mw.win._msuf2WindowState == "maximized", "the menu did not maximize")
    local wide = Sized(page)
    assert(wide ~= ui, "maximizing did not build the page's other layout")
    assert(State(wide) == state, "maximizing the menu showed " .. State(wide) .. ", not " .. state)
    if changeWide then state = changeWide(wide) end
    mw.win.maximizeButton:Click()
    Settle()
    assert(mw.win._msuf2WindowState == "normal" and Sized(page) == ui, "restoring did not return to the first layout")
    assert(State(ui) == state, "the restored layout shows " .. State(ui))
    if reveal then state = reveal(ui) end
    -- Minimizing the window and restoring it, and Edit Mode parking it in the minimized bar, are window states as well.
    local function Minimized(what, park)
        park()
        Settle()
        assert(not mw.win:IsShown() and mw.win._msuf2Minimized, what .. " did not minimize the menu")
        assert(M.RestoreMinimizedSlashMenu(mw.win))
        Settle()
        assert(mw.win:IsShown() and Sized(page) == ui and State(ui) == state, what .. " showed " .. State(ui) .. ", not " .. state)
    end
    Minimized("minimizing", function() mw.win.minimizeButton:Click() end)
    local editState = assert(mw.env.MSUF_EditState, "the test world has no Edit Mode state")
    local active = editState.active
    editState.active = true
    Minimized("Edit Mode parking", function() assert(M.ParkMenuForEditMode(), "Edit Mode did not park the menu") end)
    local movers = assert(mw.env.MSUF_EM2 and mw.env.MSUF_EM2.Movers, "the test world has no Edit Mode movers")
    assert(not movers.SelectionOnly(), "entering Edit Mode from a frame page left only that frame movable")
    editState.active = active
    -- A re-layout and a page rebuild (undo, redo and resets repaint this way) keep it too.
    ui:Layout()
    assert(State(ui) == state, "a re-layout showed " .. State(ui))
    assert(M.RepaintPageAfterDataChange(page, "fold test", { rebuild = true }))
    Settle()
    assert(M.cache[page].editorUI ~= ui, "the page was not built again")
    ui = Sized(page)
    assert(State(ui) == state, "a page rebuild showed " .. State(ui) .. ", not " .. state)

    return ui
end
do
local function Editor()
    World.FireScript(assert(M.navButtons.uf_player), "OnClick", "LeftButton")
    Settle()
    -- Unit Frames opens on its All frames tab (the looks) the first time; Player is the next tab.
    if M.activeKey == "looks_units" then
        World.FireScript(M.cache.looks_units.looksUI.selector.buttons[2], "OnClick", "LeftButton")
        Settle()
    end
    assert(M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI.scope == "player", "the Player editor did not open")
    return Sized()
end
local Homes = M.UnitEditorHomes
-- The open home, its tab and its open sections, as one line.
local function State(ui)
    local home = assert(ui.homes.byKey[ui.homeKey], "no open home")
    local tab = Homes.Tab(ui, home)
    local open = {}
    for id, on in pairs(Homes.OpenState(ui, home)) do if on then open[#open + 1] = id end end
    table.sort(open)
    return ui.homeKey .. " | " .. (tab and tab.label or "") .. " | " .. table.concat(open, ",")
end
-- The player opens Buffs, its second tab and a closed section of it by hand (a click on the heading).
local function OpenByHand(ui)
    Homes.Open(ui, "Buffs")
    Settle()
    local home = ui.homes.byKey.Buffs
    local tab = home.tabs and home.tabs[2]
    if tab then
        for _, b in ipairs(ui.currentRows.widgets["tabs:Buffs"].buttons) do
            if b.tab == tab then World.FireScript(b, "OnClick", "LeftButton") end
        end
        Settle()
    end
    for _, entry in ipairs(ui.entries) do
        local frame = entry.disclosure and not entry.expanded and ui.currentRows.disclosures[entry.heading]
        if frame then
            World.FireScript(frame, "OnClick", "LeftButton")
            Settle()
            break
        end
    end
    return State(ui)
end

local ui = Editor()
-- The first open: the frame's Health part, in the Health bar home.
assert(ui.inspectedKey == "Health" and ui.homeKey == "Health bar", "the first open shows " .. tostring(ui.homeKey))
do
    -- Health's preview tiles can push the disclosure outside the fixture's lazy viewport.
    local previousHeight = ui.inspectorPanel:GetHeight()
    ui.inspectorPanel:SetHeight(1600)
    ui:Paint()
    local home = ui.homes.byKey["Health bar"]
    local open = Homes.OpenState(ui, home)
    local function ShiftClick()
        mw.env.IsShiftKeyDown = function() return true end
        World.FireScript(assert(ui.currentRows.disclosures[home.byName["Health change"].id]), "OnClick", "LeftButton")
        mw.env.IsShiftKeyDown = function() return false end
        Settle()
    end
    ShiftClick()
    for _, name in ipairs({ "Absorbs", "Heal absorbs", "Heal prediction", "Saved bar style" }) do
        local id = home.byName[name].id
        local expanded
        for _, entry in ipairs(ui.entries) do
            if entry.heading == id then expanded = entry.expanded end
        end
        assert(open[id] and expanded, "Shift-click left " .. name .. " folded")
    end
    ShiftClick()
    for _, section in ipairs(home.sections) do assert(not open[section.id], "Shift-click left " .. section.name .. " open") end
    ui.inspectorPanel:SetHeight(previousHeight)
    ui:Paint()
end
local state = OpenByHand(ui)
assert(ui.homes.byKey.Buffs.tabs[1].owner.byName["Show only"].open, "the main buff filter grid should always be open")
assert(state:find("^Buffs | ") and not state:find("Buffs/Buffs/Show only", 1, true) and select(2, state:gsub(",", "")) == 0
    and select(2, state:gsub(" | ", "")) == 2, "the state " .. state)
assert(not state:find(" | $"), "no section was opened by hand: " .. state)

ui = WindowStates("uf_editor", ui, State, state)

-- Entering: another page and back, the menu closed and opened, the frame changed and back.
assert(M.SelectPage("opt_misc"))
Settle()
ui = Editor()
assert(State(ui) == state, "coming back from another page shows " .. State(ui))
M.HideSlashMenuAndMinibar(mw.win)
Settle()
assert(M.Open("uf_player"))
Settle()
ui = Sized()
assert(State(ui) == state, "opening the menu again shows " .. State(ui))
assert(ui:SetScope("target") and ui.homeKey == "Health bar", "Target starts on " .. tostring(ui.homeKey))
Homes.Open(ui, "Castbar")
Settle()
assert(ui:SetScope("player") and State(ui) == state, "a frame switch back shows " .. State(ui))
assert(ui:SetScope("target") and ui.homeKey == "Castbar", "a frame switch back to Target shows " .. tostring(ui.homeKey))
assert(ui:SetScope("player"))

-- A reload: the menu state carries the home of each frame, the tab of each home and the open sections.
assert(ui:SetScope("target"))
M.GetGeneralDB().slashMenuSnapEnabled = false
mw.win.GetLeft, mw.win.GetTop = function() return 123 end, function() return 954 end
mw.win:_msuf2BeginWindowDrag()
mw.win:_msuf2FinishWindowDrag(true)
saved = mw.env.MSUF_GlobalDB
mw, M = Open()
Homes = M.UnitEditorHomes
assert(M.Open())
Settle()
assert(M.activeKey == "uf_editor" and Sized().scope == "target" and Sized().homeKey == "Castbar", "reload lost the last editor page")
local point, parent, relative, x, y = M.frame:GetPoint(1)
assert(point == "TOPLEFT" and parent == mw.env.UIParent and relative == "BOTTOMLEFT" and x == 123 and y == 954, "reload lost the window position")
assert(M.Open("uf_player"))
Settle()
ui = Editor()
assert(State(ui) == state, "after a reload Player shows " .. State(ui) .. ", not " .. state)
assert(ui:SetScope("target") and ui.homeKey == "Castbar", "after a reload Target shows " .. tostring(ui.homeKey))
end

local function Reload(page)
    saved = mw.env.MSUF_GlobalDB
    -- Release the previous client and all of its widgets before booting the next one.
    mw, M = nil, nil
    collectgarbage("collect")
    mw, M = Open()
    assert(M.Open())
    Settle()
    assert(M.activeKey == page, "reload lost " .. page)
    return M.cache[page].editorUI
end
-- All frames lists its ten steps as homes (no groups fold): the open step and its open sections are kept like a frame's home
-- (window states, a page rebuild, another page and back, the menu closed and opened, a reload), and so are the steps done.
do
    local page = "frame_defaults"
    mw.win = assert(M.frame)
    local Homes = M.UnitEditorHomes
    local function Defaults()
        assert(M.EditorPilot.Open("all frames"))
        Settle()
        return Sized(page)
    end
    local function State(ui)
        local home = assert(ui.homes.byKey[ui.homeKey], "no open step")
        local open = {}
        for id, on in pairs(Homes.OpenState(ui, home)) do if on then open[#open + 1] = id end end
        table.sort(open)
        return ui.homeKey .. " | " .. table.concat(open, ",")
    end
    local ui = Defaults()
    assert(ui.homeKey == "Bar color", "the first open shows " .. tostring(ui.homeKey))
    for _, h in ipairs(ui.listHeaders or {}) do assert(not h:IsShown(), "the steps list shows the group " .. tostring(h.heading)) end
    -- The player opens Texts and a closed section of it by hand (a click on its heading).
    assert(Homes.Open(ui, "Texts"))
    Settle()
    ui.inspectorPanel:SetHeight(1600)
    ui:Paint()
    local clicked
    for _, entry in ipairs(ui.entries) do
        local frame = entry.disclosure and not entry.expanded and ui.currentRows.disclosures[entry.heading]
        if frame then
            World.FireScript(frame, "OnClick", "LeftButton")
            Settle()
            clicked = entry.heading
            break
        end
    end
    ui = Sized(page)
    local state = State(ui)
    assert(clicked and state:find("^Texts | ") and state:find(clicked, 1, true), "no section of Texts was opened by hand: " .. state)
    ui = WindowStates(page, ui, State, state, nil, function(shown)
        local part = shown.partByKey.Portrait
        assert(shown:Reveal("all frames", part.key, part.settings[1]))
        assert(shown.homeKey == "Portrait", "a reveal did not open the Portrait step")
        return State(shown)
    end)
    state = State(ui)
    assert(state:find("^Portrait | "), "the window states left Portrait: " .. state)
    local Steps = M.FrameDefaultsSteps
    assert(Steps.IsDone("Bar color") and Steps.IsDone("Texts") and not Steps.IsDone("Portrait"), "the steps left are not done")
    assert(M.SelectPage("opt_misc"))
    Settle()
    -- Leaving the page with a step open checks that step too (FrameDefaults OnHide).
    assert(Steps.IsDone("Portrait"), "leaving All frames did not check the open Portrait step")
    ui = Defaults()
    assert(State(ui) == state, "coming back to All frames shows " .. State(ui))
    M.HideSlashMenuAndMinibar(mw.win)
    Settle()
    assert(M.Open(page))
    Settle()
    ui = Sized(page)
    assert(State(ui) == state, "opening the menu again shows " .. State(ui))
    -- A menu state from before the homes (version 6) loses its closed list groups on load.
    local menuState = M.EnsurePersistentMenuState()
    menuState.editorClosedGroups, menuState.version = { [page .. "/all frames"] = { Text = true } }, 6
    ui = nil
    Reload(page)
    Homes = M.UnitEditorHomes
    ui = Sized(page)
    assert(State(ui) == state and not M.EnsurePersistentMenuState().editorClosedGroups, "reload shows " .. State(ui))
    assert(M.FrameDefaultsSteps.IsDone("Texts") and M.FrameDefaultsSteps.IsDone("Portrait"), "reload lost the steps done")
end
-- Companion lists have plain Party/Raid rows. Their Look disclosure folds the selected owner's X and Y settings.
local function CheckLook(group, scope, expanded, owner)
    owner = owner or "raid"
    group.body:SetSize(1250, 540)
    group.inspectorPanel:SetSize(380, 900)
    group:Layout()
    assert(group:SelectPart(owner, true, nil, "all"))
    Settle()
    local look = assert(group.currentRows.disclosures.Look, scope .. " lost its Look fold")
    assert(look:IsVisible() and look.entry.expanded == expanded, scope .. "/" .. owner .. " Look fold was not remembered")
    local seen = {}
    for _, entry in ipairs(group.entries) do
        if entry.setting then seen[entry.setting.savedKey] = true end
    end
    for _, axis in ipairs({ "X", "Y" }) do
        assert((seen["gf_" .. owner .. "." .. scope .. axis] == true) == expanded, scope .. " fold did not control " .. axis)
    end
    return look
end
-- Friendly boss frames exist only where the client has boss units (Era and TBC have none): there the editor refuses the scope.
local companionScopes = { "pets" }
if mw.core.Client.SupportsUnit("boss1") then companionScopes[2] = "friendlyBoss"
else
    local group = assert(M.GroupEditor.Open("party"))
    local before = group.scope
    assert(not group:SetScope("friendlyBoss") and group.scope == before, client .. " offered friendly boss frames")
end
for _, scope in ipairs(companionScopes) do
    local group = assert(M.GroupEditor.Open("party"))
    assert(group:SetScope(scope) and group:SelectPart("raid", true))
    assert(M.GroupEditor.CurrentScope() == "raid")
    World.FireScript(CheckLook(group, scope, true), "OnClick", "LeftButton")
    Settle()
    CheckLook(group, scope, false)
    CheckLook(group, scope, true, "party")
    CheckLook(group, scope, false)
    assert(group:SetScope("party") and group:SetScope(scope) and group.inspectedKey == "raid")
    CheckLook(group, scope, false)
    group = nil
    group = Reload("gf_editor")
    assert(group.scope == scope and group.inspectedKey == "raid" and M.GroupEditor.CurrentScope() == "raid", "reload lost raid " .. scope)
    World.FireScript(CheckLook(group, scope, false), "OnClick", "LeftButton")
    Settle()
    CheckLook(group, scope, true)
end
if client == "Forever" then
    assert(M.SelectPage("swingtimers"))
    for _, hand in ipairs({ "off", "ranged" }) do
        assert(M.cache.swingtimers.editorUI:SetScope(hand))
        local swing = Reload("swingtimers")
        assert(swing.scope == hand and M.swingTimerHand == hand, "reload lost " .. hand)
    end
    M._persistentMenuState.lastScope = "unknown"
    assert(Reload("swingtimers").scope == "main", "invalid hand survived reload")
end
-- Revisiting the same cached frame closes "More parts" unless the open home sits inside it; one click toggles either way.
do
    local reduced = false
    local origRM = M.Theme.ReducedMotionEnabled
    M.Theme.ReducedMotionEnabled = function() return reduced end
    assert(M.Open("uf_player"))
    Settle()
    local ui = Sized("uf_editor")
    ui.listScroll:SetHeight(1300)
    M.EditorShellPanels.List.Layout(ui.elementPanel)
    local Homes = M.UnitEditorHomes
    local function More()
        for _, row in ipairs(ui.listRows or {}) do
            if row:IsShown() and row.hit and row.hit.home and row.hit.home.fold then return row end
        end
    end
    local function ChildListed(key)
        local row = ui.visibleByKey and ui.visibleByKey[key]
        return row ~= nil and row:IsShown()
    end
    local function SettleFold()
        Settle()
        local fold = ui.listFold
        local driver = fold and fold.driver
        local fn = driver and driver:GetScript("OnUpdate")
        if fn then fn(driver, 1) end
        Settle()
    end
    local more = assert(More(), "no More parts row on Player")
    local memberKey = more.hit.home.members[1].key
    for _, rm in ipairs({ false, true }) do
        reduced = rm
        assert(Homes.Open(ui, "Health bar"))
        SettleFold()
        if ui.morePartsOpen then
            World.FireScript(assert(More()), "OnClick", "LeftButton")
            SettleFold()
        end
        assert(not ChildListed(memberKey), "folded home listed before clicking More parts")
        World.FireScript(assert(More()), "OnClick", "LeftButton")
        SettleFold()
        assert(ChildListed(memberKey) and ui.morePartsOpen, "More parts did not expand")
        assert(M.SelectPage("home"))
        World.FireScript(ui.body, "OnHide")
        SettleFold()
        assert(M.Open("uf_player"))
        World.FireScript(ui.body, "OnShow")
        SettleFold()
        assert(not ChildListed(memberKey) and not ui.morePartsOpen,
            "revisiting the same frame left More parts expanded (reduced=" .. tostring(rm) .. ")")
        World.FireScript(assert(More()), "OnClick", "LeftButton")
        SettleFold()
        assert(ChildListed(memberKey) and ui.morePartsOpen, "first click after revisit did not reopen More parts")
        World.FireScript(assert(More()), "OnClick", "LeftButton")
        SettleFold()
        assert(not ChildListed(memberKey) and not ui.morePartsOpen, "second click did not collapse More parts")
    end
    reduced = false
    assert(Homes.Open(ui, memberKey))
    SettleFold()
    assert(ChildListed(memberKey) and ui.morePartsOpen, "opening a folded home did not expand More parts")
    assert(M.SelectPage("home"))
    World.FireScript(ui.body, "OnHide")
    SettleFold()
    assert(M.Open("uf_player"))
    World.FireScript(ui.body, "OnShow")
    SettleFold()
    assert(ChildListed(memberKey) and ui.morePartsOpen, "revisiting a folded home collapsed More parts")
    World.FireScript(assert(More()), "OnClick", "LeftButton")
    SettleFold()
    assert(not ChildListed(memberKey) and not ui.morePartsOpen, "first click did not close the kept fold")
    M.Theme.ReducedMotionEnabled = origRM
end
print("menu_editor_fold_memory_smoke " .. client .. ": resize, maximize, minimize, Edit Mode parking, re-layout and rebuild keep the"
    .. " open home, tab and sections; entering and a reload open the frame's remembered home")
