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
                    local entry = M and M.cache and M.cache.uf_editor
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
local function Sized()
    local ui = assert(M.cache.uf_editor.editorUI)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui.listScroll:SetHeight(460)
    ui:Layout()
    return ui
end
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
local state = OpenByHand(ui)
assert(state:find("^Buffs | ") and state:find(",", 1, true) == nil and select(2, state:gsub(" | ", "")) == 2, "the state " .. state)
assert(not state:find(" | $"), "no section was opened by hand: " .. state)

-- A resize of the menu window (the grip) re-selects the page: the home stays.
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
ui = Sized()
assert(M.activeKey == "uf_editor" and State(ui) == state, "a resize of the menu showed " .. State(ui) .. ", not " .. state)
-- Maximizing shows the page's other window layout (a second editor) and restoring returns to the first: both show the same home.
mw.win.maximizeButton:Click()
Settle()
assert(mw.win._msuf2WindowState == "maximized", "the menu did not maximize")
local wide = Sized()
assert(wide ~= ui, "maximizing did not build the page's other layout")
assert(State(wide) == state, "maximizing the menu showed " .. State(wide) .. ", not " .. state)
mw.win.maximizeButton:Click()
Settle()
assert(mw.win._msuf2WindowState == "normal" and Sized() == ui, "restoring did not return to the first layout")
assert(State(ui) == state, "the restored layout shows " .. State(ui))
-- Minimizing the window and restoring it, and Edit Mode parking it in the minimized bar, are window states as well.
local function Minimized(what, park)
    park()
    Settle()
    assert(not mw.win:IsShown() and mw.win._msuf2Minimized, what .. " did not minimize the menu")
    assert(M.RestoreMinimizedSlashMenu(mw.win))
    Settle()
    assert(mw.win:IsShown() and Sized() == ui and State(ui) == state, what .. " showed " .. State(ui) .. ", not " .. state)
end
Minimized("minimizing", function() mw.win.minimizeButton:Click() end)
local editState = assert(mw.env.MSUF_EditState, "the test world has no Edit Mode state")
local active = editState.active
editState.active = true
Minimized("Edit Mode parking", function() assert(M.ParkMenuForEditMode(), "Edit Mode did not park the menu") end)
editState.active = active
-- A re-layout and a page rebuild (undo, redo and resets repaint this way) keep it too.
ui:Layout()
assert(State(ui) == state, "a re-layout showed " .. State(ui))
assert(M.RepaintPageAfterDataChange("uf_editor", "fold test", { rebuild = true }))
Settle()
assert(M.cache.uf_editor.editorUI ~= ui, "the page was not built again")
ui = Sized()
assert(State(ui) == state, "a page rebuild showed " .. State(ui) .. ", not " .. state)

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
saved = mw.env.MSUF_GlobalDB
mw, M = Open()
Homes = M.UnitEditorHomes
ui = Editor()
assert(State(ui) == state, "after a reload Player shows " .. State(ui) .. ", not " .. state)
assert(ui:SetScope("target") and ui.homeKey == "Castbar", "after a reload Target shows " .. tostring(ui.homeKey))
print("menu_editor_fold_memory_smoke " .. client .. ": resize, maximize, minimize, Edit Mode parking, re-layout and rebuild keep the"
    .. " open home, tab and sections; entering and a reload open the frame's remembered home")
