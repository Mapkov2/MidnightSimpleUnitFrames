-- menu_editor_fold_memory_smoke.lua <repoRoot> <client>
--
-- The parts list's fold rule (owner 2026-12-06): entering the editor (the menu opens, another page is left for it, the scope
-- changes, a reload) shows every group closed but the one the player opened last in that scope by hand and the one that showed
-- the row of the part the inspector still shows (entering opens no group by itself); a resize of the menu window, minimizing
-- it, a re-layout and a page rebuild close nothing; a reveal still opens the group of its part. The title of the closed group
-- that holds the inspected part reads in the accent (2026-12-07), so the player sees where that part is.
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
    assert(M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI.scope == "player", "the Player editor did not open")
    return Sized()
end
local function OpenGroups(ui)
    local open = {}
    for _, hit in ipairs(ui.listEntries) do
        if hit.heading and not hit.folded then open[#open + 1] = hit.heading end
    end
    table.sort(open)
    return table.concat(open, ",")
end
local function ClickGroup(ui, name)
    for _, header in ipairs(ui.listHeaders) do
        if header:IsShown() and header.heading == name then return World.FireScript(header, "OnClick") end
    end
    error("no heading " .. name .. " in the " .. ui.scope .. " list")
end
-- The headings of the list that read in the accent colour.
local function Accented(ui)
    local accent, names = M.Theme.colors.accent, {}
    for _, header in ipairs(ui.listHeaders) do
        local color = header.title.textColor
        if header:IsShown() and color and color[1] == accent[1] and color[2] == accent[2] and color[3] == accent[3] then
            names[#names + 1] = header.heading
        end
    end
    return table.concat(names, ",")
end
-- Bars holds Health, the part the inspector shows first; the player opens HAND by hand.
local HAND = "Text"
local function Joined(...)
    local names = { ... }
    table.sort(names)
    return table.concat(names, ",")
end
-- A listed group other than those two and a part of it that has a setting to reveal.
local function OtherGroup(ui)
    for _, hit in ipairs(ui.listEntries) do
        if hit.heading and hit.heading ~= "Bars" and hit.heading ~= HAND then
            for _, part in ipairs(ui.parts) do
                if ui.mod.adapter.PartGroup(part, ui.scope) == hit.heading then
                    for _, setting in ipairs(part.settings or {}) do
                        if setting ~= part.presence and ui.mod.adapter.IsAvailable(setting, ui.scope) then return hit.heading, part, setting end
                    end
                end
            end
        end
    end
    error("no second group in the " .. ui.scope .. " list")
end

local ui = Editor()
-- The first open: every group is closed (entering opens none by itself, so none of their rows is built).
assert(ui.inspectedKey == "Health" and OpenGroups(ui) == "", "the first open shows " .. OpenGroups(ui))
-- Health's row is not listed then: Bars, the closed group that holds it, reads in the accent. The accent goes with the pinned
-- part (it is in no group) and with a pick that opens the group, and comes back when the player closes the group around the part.
assert(Accented(ui) == "Bars", "the first open accents " .. Accented(ui))
assert(ui:SelectPart(ui.mod.spec.global) ~= false and Accented(ui) == "", "the pinned part is inspected, the accent is on " .. Accented(ui))
assert(ui:SelectPart("Health") ~= false and OpenGroups(ui) == "Bars" and Accented(ui) == "", "an open group reads in the accent")
ClickGroup(ui, "Bars")
assert(OpenGroups(ui) == "" and Accented(ui) == "Bars", "the group closed around the inspected part accents " .. Accented(ui))
-- The player opens two groups by hand, HAND and then Bars; a part picked in another group opens that group for now. Entering
-- would keep Bars and the picked part's group and close HAND: no window state below may do that.
ClickGroup(ui, HAND)
local pickedGroup, picked, setting = OtherGroup(ui)
assert(ui:SelectPart(picked.key) ~= false)
ClickGroup(ui, "Bars")
local groups = OpenGroups(ui)
assert(groups == Joined("Bars", HAND, pickedGroup), "the three groups are not open: " .. groups)
-- A reveal opens the group of its part beside what is open.
local function RevealPicked(shown, open)
    shown:Reveal("player", picked.key, setting.key)
    assert(OpenGroups(shown) == (open or groups), "a reveal did not open its group: " .. OpenGroups(shown))
end

-- A resize of the menu window (the grip) re-selects the page: no group closes.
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
assert(M.activeKey == "uf_editor" and OpenGroups(ui) == groups, "a resize of the menu closed open groups: " .. OpenGroups(ui) .. " of " .. groups)
-- Maximizing shows the page's other window layout (a second editor) and restoring returns to the first: both show the same folds,
-- a group closed in one included.
mw.win.maximizeButton:Click()
Settle()
assert(mw.win._msuf2WindowState == "maximized", "the menu did not maximize")
local wide = Sized()
assert(wide ~= ui, "maximizing did not build the page's other layout")
assert(OpenGroups(wide) == groups, "maximizing the menu closed open groups: " .. OpenGroups(wide) .. " of " .. groups)
ClickGroup(wide, pickedGroup)
assert(OpenGroups(wide) == Joined("Bars", HAND))
mw.win.maximizeButton:Click()
Settle()
assert(mw.win._msuf2WindowState == "normal" and Sized() == ui, "restoring did not return to the first layout")
assert(OpenGroups(ui) == Joined("Bars", HAND), "the restored layout shows stale folds: " .. OpenGroups(ui))
RevealPicked(ui)
-- Minimizing the window and restoring it, and Edit Mode parking it in the minimized bar, are window states as well.
local function Minimized(what, park)
    park()
    Settle()
    assert(not mw.win:IsShown() and mw.win._msuf2Minimized, what .. " did not minimize the menu")
    assert(M.RestoreMinimizedSlashMenu(mw.win))
    Settle()
    assert(mw.win:IsShown() and Sized() == ui and OpenGroups(ui) == groups, what .. " closed open groups: " .. OpenGroups(ui) .. " of " .. groups)
end
Minimized("minimizing", function() mw.win.minimizeButton:Click() end)
local editState = assert(mw.env.MSUF_EditState, "the test world has no Edit Mode state")
local active = editState.active
editState.active = true
Minimized("Edit Mode parking", function() assert(M.ParkMenuForEditMode(), "Edit Mode did not park the menu") end)
editState.active = active
-- A re-layout and a page rebuild (undo, redo and resets repaint this way) close nothing either.
ui:Layout()
assert(OpenGroups(ui) == groups, "a re-layout closed open groups: " .. OpenGroups(ui))
assert(M.RepaintPageAfterDataChange("uf_editor", "fold test", { rebuild = true }))
Settle()
assert(M.cache.uf_editor.editorUI ~= ui, "the page was not built again")
ui = Sized()
assert(OpenGroups(ui) == groups, "a page rebuild closed open groups: " .. OpenGroups(ui) .. " of " .. groups)

-- Entering: another page and back, the menu closed and opened, the scope changed and back. Bars, the group opened last by hand,
-- stays, and so does the group that shows the row of the part the inspector still shows; HAND, opened by hand before Bars, goes.
assert(ui:SelectPart(picked.key) ~= false)
assert(M.SelectPage("opt_misc"))
Settle()
ui = Editor()
assert(ui.inspectedKey == picked.key and OpenGroups(ui) == Joined("Bars", pickedGroup),
    ("coming back from another page shows %s around %s"):format(OpenGroups(ui), tostring(ui.inspectedKey)))
-- The group opened for a pick goes once the inspector shows another part (the pinned one is in no group).
ClickGroup(ui, HAND)
assert(ui:SelectPart(ui.mod.spec.global) ~= false)
M.HideSlashMenuAndMinibar(mw.win)
Settle()
assert(M.Open("uf_player"))
Settle()
ui = Sized()
assert(OpenGroups(ui) == HAND, "opening the menu again shows " .. OpenGroups(ui))
-- Entering opens no group by itself: Target starts closed, and the group the player closed around the inspected part stays closed.
assert(ui:SelectPart(picked.key) ~= false and OpenGroups(ui) == Joined(HAND, pickedGroup), "a picked part did not open its group")
ClickGroup(ui, pickedGroup)
assert(ui:SetScope("target") and ui.inspectedKey == "Health" and OpenGroups(ui) == "", "Target starts with " .. OpenGroups(ui))
assert(ui:SetScope("player") and ui.inspectedKey == picked.key and OpenGroups(ui) == HAND, "a scope switch back shows " .. OpenGroups(ui))
RevealPicked(ui, Joined(HAND, pickedGroup))

-- The group opened last by hand is the remembered one; closing it by hand falls back to the one opened by hand before it that
-- is still open, then to none. The pinned part is in no group, so the inspector opens none here.
assert(ui:SelectPart(ui.mod.spec.global) ~= false)
ClickGroup(ui, pickedGroup)
ClickGroup(ui, pickedGroup)
assert(ui:SetScope("target") and ui:SetScope("player") and OpenGroups(ui) == pickedGroup, "the group opened last is " .. OpenGroups(ui))
ClickGroup(ui, "Bars")
ClickGroup(ui, "Bars")
assert(ui:SetScope("target") and ui:SetScope("player") and OpenGroups(ui) == pickedGroup, "no fall back to " .. pickedGroup)
ClickGroup(ui, pickedGroup)
assert(ui:SetScope("target") and ui:SetScope("player") and OpenGroups(ui) == "", "closed groups came back: " .. OpenGroups(ui))

-- A reload: the menu state carries one group per scope and nothing of the old closed-groups table.
ClickGroup(ui, "Bars")
assert(ui:SetScope("target"))
local targetGroup = OtherGroup(ui)
ClickGroup(ui, HAND)
ClickGroup(ui, targetGroup)
local state = M.EnsurePersistentMenuState()
assert(state.editorOpenGroup["uf_editor/player"] == "Bars" and state.editorOpenGroup["uf_editor/target"] == targetGroup,
    "the menu state does not hold the group opened last per scope")
assert(state.editorClosedGroups == nil, "the old closed-groups table is still saved")
saved = mw.env.MSUF_GlobalDB
state.editorClosedGroups, state.version = { ["uf_editor/player"] = { Bars = true } }, 6
mw, M = Open()
ui = Editor()
assert(OpenGroups(ui) == "Bars", "after a reload Player shows " .. OpenGroups(ui))
assert(ui:SetScope("target") and OpenGroups(ui) == targetGroup, "after a reload Target shows " .. OpenGroups(ui))
assert(M.EnsurePersistentMenuState().editorClosedGroups == nil, "the old closed-groups table survived the reload")
print("menu_editor_fold_memory_smoke " .. client .. ": resize, minimize, re-layout and rebuild keep the folds; entering keeps the group"
    .. " opened last and the one that shows the inspected part")
