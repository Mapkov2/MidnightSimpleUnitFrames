-- menu_header_search_smoke.lua <root> <client>
-- The menu has one search field, in the window header, on every page (Dashboard, MSUF pages, Suite pages). It never takes
-- the keyboard by itself; Ctrl+F gives it the keyboard. Typing lists matches under it, as wide as the field; arrows move the
-- pick, Enter opens it on the right page; Escape clears first, then closes the list and lets go of the keyboard, so the
-- next Escape closes the menu directly. The header lays out without overlap from the smallest window (with long
-- German-length labels, a long profile name and the page reset button) to a wide one. Opening a hit keeps the search in the
-- field and its pick (owner 2026-12-18: only the player or closing the menu clears it); hits name frames as their tabs do.
-- Closed, the menu keeps no work and an empty field.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { open = false, clientScriptBindings = true, locale = "enUS" })
local M, env = mw.M, mw.env
local palettes, create = {}, M.CreateNavSearchPalette
M.CreateNavSearchPalette = function(...)
    local palette = create(...)
    palettes[#palettes + 1] = palette
    return palette
end
M.BuildFirstLoadDashboardScene = function() return false end

local function Drain()
    for _ = 1, 1000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("menu timers did not drain")
end
local function Visible(frame)
    while frame do
        if not frame:IsShown() then return false end
        frame = frame:GetParent()
    end
    return true
end
local function CountSearchFields(frame)
    local count = frame._msuf2SearchPlaceholder and frame:GetObjectType() == "EditBox" and 1 or 0
    for _, child in ipairs({ frame:GetChildren() }) do count = count + CountSearchFields(child) end
    return count
end

-- Opening the menu builds the field but does no search work and never focuses it.
local focusCalls = 0
local methods = getmetatable(env.UIParent).__index
local setFocus = methods.SetFocus
methods.SetFocus = function(self, ...)
    focusCalls = focusCalls + 1
    if setFocus then return setFocus(self, ...) end
end
assert(M.Open("home") ~= false)
Drain()
MenuWorld.FireVisibilityScripts(M.frame)
methods.SetFocus = setFocus
local status = M.frame.status
local box = assert(status.searchField, "the header has no search field")
assert(M.nav.searchBox == box, "M.nav.searchBox is not the header field")
assert(box:GetParent() == status, "the search field is not in the window header")
assert(focusCalls == 0, "opening the menu gave the search field the keyboard")
assert(#palettes == 1 and palettes[1].searchBox == box, "expected exactly one suggestion list, the header field's")
local palette = palettes[1]
assert(palette.frame == nil, "the suggestion list was built before anyone typed")
assert(not M.Search.StaticIndex.IsDecoded(), "opening the menu decoded the search index")
assert(box._msuf2SearchPlaceholder:GetText() == M.Tr("Search or ask a question"), "wrong placeholder")

env.GetCurrentKeyBoardFocus = function() return nil end
-- No Blizzard binding runs in this harness. The shell must finish the close itself.
local function EscapeAndReopen(page)
    local win = M.frame
    local propagate, original = nil, win.SetPropagateKeyboardInput
    win.SetPropagateKeyboardInput = function(_, value) propagate = value end
    MenuWorld.FireScript(win, "OnKeyDown", "ESCAPE")
    Drain()
    assert(not win:IsShown(), "Escape left the MSUF window open on " .. page)
    assert(propagate == false, "Escape leaked to the game menu")
    assert(M.Open(page) ~= false)
    Drain()
    assert(win:IsShown() and propagate == true, "reopening the menu kept the keyboard captured")
    win.SetPropagateKeyboardInput = original
end
EscapeAndReopen("home")

-- One field on every page: the Dashboard, an MSUF page and a Suite page.
M.RegisterPage("suite_header_search_test", { title = "Suite test page", build = function(ctx) ctx:SetContentHeight(40) end })
for _, key in ipairs({ "home", "opt_colors", "suite_header_search_test" }) do
    M.SelectPage(key)
    Drain()
    assert(M.activeKey == key, "could not open " .. key)
    assert(Visible(box), key .. ": the header search field is not shown")
    assert(CountSearchFields(M.frame) == 1, key .. ": expected exactly one search field in the window")
end
M.SelectPage("home")
Drain()

-- Ctrl+F gives the field the keyboard.
local focused = false
function box:HasFocus() return focused end
function box:SetFocus()
    if focused then return end
    focused = true
    MenuWorld.FireScript(self, "OnEditFocusGained")
end
function box:ClearFocus()
    if not focused then return end
    focused = false
    MenuWorld.FireScript(self, "OnEditFocusLost")
end
local setText = box.SetText
function box:SetText(text)
    setText(self, text)
    MenuWorld.FireScript(self, "OnTextChanged", false)
end
env.GetCurrentKeyBoardFocus = function() return focused and box or nil end
env.IsControlKeyDown = function() return true end
MenuWorld.FireScript(M.frame, "OnKeyDown", "F")
env.IsControlKeyDown = function() return false end
assert(focused, "Ctrl+F did not focus the header search field")
assert(box._msuf2SearchPlaceholder:IsShown() and box._msuf2SearchPlaceholder:GetText() == M.Tr("How do I hide the combat timer?"),
    "an empty focused field did not show a usable example question")
assert(M.Search._RenderContext.SEARCH_STATE.sliceQueued and not M.Search._RenderContext.SEARCH_STATE.request and not M.searchResultsPending,
    "focus alone must build the index and ask for nothing")

-- Typing lists matches under the field, as wide as the field; arrows move the pick; Enter opens it.
local function Type(text)
    setText(box, text)
    MenuWorld.FireScript(box, "OnTextChanged", true)
    Drain()
end
Type("global font")
assert(palette:IsShown() and #palette.visibleResults > 1, "typing did not list matches")
local frame = palette.frame
local p1, r1, rp1 = frame:GetPoint(1)
local p2, r2, rp2 = frame:GetPoint(2)
assert(p1 == "TOPLEFT" and r1 == box and rp1 == "BOTTOMLEFT" and p2 == "TOPRIGHT" and r2 == box and rp2 == "BOTTOMRIGHT",
    "the list is not hung under the field at its width")
assert(palette.selectedIndex == 1, "the first match is not picked")
MenuWorld.FireScript(box, "OnArrowPressed", "DOWN")
assert(palette.selectedIndex == 2, "Down did not move the pick")
MenuWorld.FireScript(box, "OnArrowPressed", "UP")
assert(palette.selectedIndex == 1, "Up did not move the pick back")
local where = palette.rows[1]._msuf2PaletteBreadcrumb:GetText() or ""
assert(not where:find(" > ", 1, true) and not where:find("^" .. M.Tr("Frames")), "the hit's place is not in plain words: " .. where)
local first = palette.visibleResults[1]
MenuWorld.FireScript(box, "OnEnterPressed")
Drain()
assert(first.key == "opt_fonts" and M.activeKey == "opt_fonts", "Enter did not open Global Font: " .. tostring(M.activeKey))
assert(not palette:IsShown() and not focused, "opening a hit left the list or the keyboard")
-- Opening a hit keeps the search: clicking the field again shows the same matches with the same pick.
assert(box:GetText() == "global font", "opening a hit lost the typed words")
box:SetFocus()
Drain()
assert(palette:IsShown() and not palette.recentMode and palette.visibleResults[palette.selectedIndex]
    and palette.visibleResults[palette.selectedIndex].key == first.key, "the kept search did not come back with its pick")
-- The same for a hit opened from the results page.
Type("global font")
MenuWorld.FireScript(palette.moreResults, "OnClick")
Drain()
local view = assert(M.cache.search and M.cache.search._msuf2SearchView, "the results page did not open")
assert(M.activeKey == "search" and box:GetText() == "global font", "the results page lost the search")
MenuWorld.FireScript(view.rows[1].button, "OnClick")
Drain()
assert(M.activeKey ~= "search" and box:GetText() == "global font", "a hit opened from the results page lost the search")

-- Opening Gameplay for the first time replaces the indexed switch with its live control.
do
    local timer = "combat timer"
    local field = M.Search.StaticIndex.TargetField
    box:SetFocus()
    Type(timer)
    local original = palette.visibleResults
    assert(field(original[1], "settingKey") == "gameplay.enableCombatTimer")
    MenuWorld.FireScript(box, "OnEnterPressed")
    Drain()
    assert(M.activeKey == "gameplay" and box:GetText() == timer)
    box:SetFocus()
    Drain()
    local switch = palette.rows[1]._msuf2SearchSwitch
    assert(switch:IsVisible() and field(switch._result, "settingKey") == "gameplay.enableCombatTimer")
    local initial = switch._current
    for _, expected in ipairs({ not initial, initial }) do
        MenuWorld.FireScript(switch, "OnClick", "LeftButton")
        Drain()
        assert(M.AdvancedPage.Gameplay().enableCombatTimer == expected and switch._current == expected,
            "reopened search did not toggle the combat timer")
    end
    for i, old in ipairs(original) do
        local current = palette.visibleResults[i]
        assert(current.kind == old.kind and current.searchIdentity == old.searchIdentity, "reordered match " .. i)
    end
end

-- Equal labels on one page can open different sections even without a control id or setting key.
local function CheckProviderSections()
    local name, query, values = "TestIdenticalNames", "zzquickbind", {}
    local function Switch(row, value)
        if value ~= nil then values[row.sectionId] = value end
        return values[row.sectionId] == true
    end
    local function Rows()
        return {
            { pageKey = "gameplay", kind = "toggle", section = "Timer", sectionId = "gameplay_timer", label = query, searchSwitch = Switch },
            { pageKey = "gameplay", kind = "toggle", section = "Crosshair", sectionId = "gameplay_crosshair", label = query, searchSwitch = Switch },
        }
    end
    -- The first Enter may only confirm what was visible before the provider changed.
    assert(M.RegisterSearchProvider(name, function() return { Rows()[1] } end))
    Type(query)
    MenuWorld.FireScript(palette.rows[1], "OnClick", "LeftButton")
    Drain()
    box:SetFocus()
    Drain()
    assert(palette:IsShown() and #palette.visibleResults == 1 and palette.visibleResults[1].sectionId == "gameplay_timer")
    assert(M.pageHistoryAnchor == "gameplay_timer")
    assert(M.RegisterSearchProvider(name, function() return { Rows()[2] } end))
    assert(M.searchResultsPending and palette.visibleResults[1].sectionId == "gameplay_timer")
    MenuWorld.FireScript(box, "OnEnterPressed")
    Drain()
    assert(palette:IsShown() and palette.visibleResults[1].sectionId == "gameplay_crosshair"
        and M.pageHistoryAnchor == "gameplay_timer", "Enter opened an unseen provider section")
    MenuWorld.FireScript(box, "OnEnterPressed")
    Drain()
    assert(not palette:IsShown() and M.pageHistoryAnchor == "gameplay_crosshair", "second Enter missed the visible replacement")

    query = "zzbothsections"
    box:SetFocus()
    assert(M.RegisterSearchProvider(name, Rows))
    Type(query)
    local first, second = palette.visibleResults[1].sectionId, palette.visibleResults[2].sectionId
    assert(first ~= second)
    MenuWorld.FireScript(palette.rows[1], "OnClick", "LeftButton")
    Drain()
    assert(not palette:IsShown() and box:GetText() == query)
    assert(M.RegisterSearchProvider(name, Rows))
    Drain()
    box:SetFocus()
    Drain()
    local current = {}
    for _, row in ipairs(M.searchResults) do current[row.sectionId] = row end
    assert(current[first] and current[second] and palette.visibleResults[1] == current[first]
        and palette.visibleResults[2] == current[second], "reopened search mixed up provider sections")
    MenuWorld.FireScript(palette.rows[2]._msuf2SearchSwitch, "OnClick", "LeftButton")
    Drain()
    assert(values[second] and values[first] == nil, "switch wrote to the wrong provider section")
    MenuWorld.FireScript(box, "OnArrowPressed", "DOWN")
    assert(palette.selectedIndex == 2)
    MenuWorld.FireScript(box, "OnEnterPressed")
    Drain()
    assert(not palette:IsShown() and M.pageHistoryAnchor == second, "Enter opened the wrong provider section")
    box:SetFocus()
    Drain()
    assert(palette.selectedIndex == 2, "reopened search lost the second provider section")
    M.RegisterSearchProvider(name, nil)
    Drain()
end
CheckProviderSections()

-- A shared settings hit from Party or All groups is a Unit Frames visit. Only Customize carries the group origin.
for _, page in ipairs({ "gf_editor", "looks_groups" }) do
    if page == "gf_editor" then assert(M.GroupEditor.Open("party")) else assert(M.LooksPage.Open("groups")) end
    Drain()
    box:SetFocus()
    Type("all frames")
    local hit
    for i, result in ipairs(palette.visibleResults) do
        if result.key == "frame_defaults" then hit = i break end
    end
    assert(hit, "missing shared frame settings result")
    for i = 2, hit do MenuWorld.FireScript(box, "OnArrowPressed", "DOWN") end
    MenuWorld.FireScript(box, "OnEnterPressed")
    Drain()
    assert(M.activeKey == "frame_defaults" and M.navButtons.uf_player._msuf2Active and not M.navButtons.gf_layout._msuf2Active,
        "shared settings search kept the Group Frames rail from " .. page)
    assert(flavor == "Forever" or M.frame._msuf2TitleKey:find("Unit Frames", 1, true), "wrong shared settings title")
    MenuWorld.FireScript(M.cache.frame_defaults.editorUI.looksButton, "OnClick", "LeftButton")
    Drain()
    assert(M.activeKey == "looks_units", "Looks returned to the wrong tab after search from " .. page)
end

-- Escape: first clears (the recent searches show), then closes the list and lets go; the next Escape closes the menu.
box:SetFocus()
Type("castbar")
assert(palette:IsShown(), "no matches for castbar")
MenuWorld.FireScript(M.frame, "OnKeyDown", "ESCAPE")
assert(M.frame:IsShown() and focused, "the menu took Escape from the focused search field")
MenuWorld.FireScript(box, "OnEscapePressed")
assert(box:GetText() == "" and focused, "the first Escape did not clear the field and keep the keyboard")
assert(palette:IsShown() and palette.recentMode, "the first Escape did not show the recent searches")
MenuWorld.FireScript(box, "OnEscapePressed")
assert(not palette:IsShown() and not focused, "the second Escape did not close the list and let go of the keyboard")
local special = false
for _, name in ipairs(env.UISpecialFrames) do special = special or name == "MSUF2_Window" end
assert(special, "missing UISpecialFrames fallback")
local popupOpen = M.Widgets.IsDropdownOpen
M.Widgets.IsDropdownOpen = function() return true end
MenuWorld.FireScript(M.frame, "OnKeyDown", "ESCAPE")
assert(M.frame:IsShown(), "the menu took Escape from a dropdown")
M.Widgets.IsDropdownOpen = popupOpen
local promptOpen = mw.core.UI.HasOpenPrompt
mw.core.UI.HasOpenPrompt = function() return true end
MenuWorld.FireScript(M.frame, "OnKeyDown", "ESCAPE")
assert(M.frame:IsShown(), "the menu took Escape from a prompt")
mw.core.UI.HasOpenPrompt = promptOpen
local anyDialog = env.StaticPopup_IsAnyDialogShown
env.StaticPopup_IsAnyDialogShown = function() return true end
MenuWorld.FireScript(M.frame, "OnKeyDown", "ESCAPE")
assert(M.frame:IsShown(), "the menu took Escape from a Blizzard confirmation")
env.StaticPopup_IsAnyDialogShown = anyDialog
EscapeAndReopen(M.activeKey)

-- Header layout: nothing overlaps or leaves the header.
local function Rect(region)
    local point, relative, relativePoint, x, y = region:GetPoint(1)
    local w, h = region:GetWidth() or 0, region:GetHeight() or 0
    if region:GetObjectType() == "FontString" then w, h = w > 0 and w or region:GetStringWidth(), 12 end
    local base
    if relative == status then
        base = { left = 0, right = status:GetWidth(), bottom = 0, top = status:GetHeight() }
    else
        base = Rect(relative)
    end
    local function X(p) return p:find("LEFT") and base.left or p:find("RIGHT") and base.right or (base.left + base.right) / 2 end
    local function Y(p) return p:find("TOP") and base.top or p:find("BOTTOM") and base.bottom or (base.top + base.bottom) / 2 end
    local ax, ay = X(relativePoint) + x, Y(relativePoint) + y
    local left = point:find("LEFT") and ax or point:find("RIGHT") and ax - w or ax - w / 2
    local bottom = point:find("BOTTOM") and ay or point:find("TOP") and ay - h or ay - h / 2
    return { left = left, right = left + w, bottom = bottom, top = bottom + h }
end
local function Label(button, text)
    local T = M.Theme
    T.SetTranslatedText(button._msuf2Label, text)
    T.FitButtonWidth(button, 88)
end
local function CheckHeader(width, label)
    status:SetSize(width, 60)
    MenuWorld.FireScript(status, "OnSizeChanged", width, 60)
    local parts = {
        field = box, back = status.backButton, forward = status.forwardButton, profile = status.profileText,
        version = status.versionText, edit = status.editModeButton, changelog = status.seeNewFeaturesButton,
        reset = status.resetPageButton,
    }
    local rects = {}
    for name, region in pairs(parts) do
        if region:IsShown() then
            local r = Rect(region)
            assert(r.left >= 0 and r.right <= width and r.bottom >= 0 and r.top <= 60,
                string.format("%s: %s leaves the header (%.0f..%.0f x %.0f..%.0f)", label, name, r.left, r.right, r.bottom, r.top))
            rects[name] = r
        end
    end
    for a, ra in pairs(rects) do
        for b, rb in pairs(rects) do
            if a < b then
                local overlap = ra.left < rb.right and rb.left < ra.right and ra.bottom < rb.top and rb.bottom < ra.top
                assert(not overlap, label .. ": " .. a .. " overlaps " .. b)
            end
        end
    end
    local back, forward = rects.back, rects.forward
    assert(back.right == forward.left and back.bottom == forward.bottom and back.top == forward.top,
        label .. ": history buttons do not meet at the divider")
    assert(status.backButton.hitRectInsets.right == 0 and status.forwardButton.hitRectInsets.left == 0,
        label .. ": history click targets overlap or leave a dead strip")
    assert(forward.right - status.forwardButton.hitRectInsets.right < rects.field.left,
        label .. ": forward steals clicks from the search field")
    assert(box:GetWidth() >= 220, label .. ": the field is narrower than 220")
    return rects
end
-- Wide window: the field as drawn, profile and version lines shown.
local wide = CheckHeader(1460, "wide")
assert(box:GetWidth() == 690 and wide.field.left == 186, "wide: the field is not where the picture has it")
assert(status.profileText:IsShown() and status.versionText:IsShown(), "wide: the profile or version line gave way")
-- The profile line opens the profiles page and changes no profile.
do
    local button, page, profile = assert(status.profileButton, "the profile line is no button"), M.activeKey, env.MSUF_ActiveProfile
    local _, text, _, _, _ = button:GetPoint(1)
    assert(button:IsShown() and text == status.profileText, "the button does not cover the profile line")
    button:Click("LeftButton")
    assert(M.activeKey == "profiles" and env.MSUF_ActiveProfile == profile, "the profile line did not open the profiles page")
    M.SelectPage(page)
end
assert(M.ActiveEditUnitKey and status.editModeButton._msuf2Label:GetText() == M.Tr("Move & resize"), "shared Edit Mode label")
-- Each half highlights independently. Our stubs leave the native enable/disable scripts to the caller.
do
    local back, forward = status.backButton, status.forwardButton
    local tip = env.GameTooltip
    local setOwner, addLine = tip.SetOwner, tip.AddLine
    function tip:SetOwner(owner) self.owner = owner end
    function tip:AddLine() end
    local left, right = back._msuf2HistNavFill, forward._msuf2HistNavFill
    local x1, x2 = left:GetTexCoord()
    local x3, x4 = right:GetTexCoord()
    assert(x1 == 0 and x2 == 0.5 and x3 == 0.5 and x4 == 1, "the two highlights must follow the outer caps")
    for _, button in ipairs({ back, forward }) do
        local fill = button._msuf2HistNavFill
        local other = button == back and right or left
        button:Enable()
        MenuWorld.FireScript(button, "OnEnable")
        MenuWorld.FireScript(button, "OnEnter")
        assert(tip.owner == button and tip:IsShown(), "history tooltip did not follow its half")
        local hover = fill:GetAlpha()
        assert(hover > 0 and other:GetAlpha() == 0, "hover must light only the pointed half")
        MenuWorld.FireScript(button, "OnMouseDown")
        assert(fill:GetAlpha() > hover, "missing pressed state")
        MenuWorld.FireScript(button, "OnMouseUp")
        assert(fill:GetAlpha() == hover, "release lost the hover state")
        button:Disable()
        MenuWorld.FireScript(button, "OnDisable")
        assert(fill:GetAlpha() == 0 and select(4, button._msuf2HistNavIcon:GetVertexColor()) < 1,
            "disabled history arrow is still active")
        MenuWorld.FireScript(button, "OnLeave")
    end
    tip.SetOwner, tip.AddLine, tip.owner = setOwner, addLine, nil
    M.RefreshPageHistoryNav()
end
-- Smallest window, long labels (German is about 40 % longer), a long profile name and the reset button.
local activeProfile = env.MSUF_ActiveProfile
env.MSUF_ActiveProfile = "A very long profile name that a player typed once"
M.frame:RefreshStatus()
env.MSUF_ActiveProfile = activeProfile
status.resetPageButton:Show()
Label(status.editModeButton, "Move the things on my screen around")
Label(status.seeNewFeaturesButton, "Changelog entries")
Label(status.resetPageButton, "Reset every group here")
local smallest = 900 - 32 - 200 - M.Theme.spacing.sm
CheckHeader(smallest, "smallest")
assert(status._msuf2HeaderStacked and not status.profileText:IsShown() and not status.profileButton:IsShown() and not status.versionText:IsShown(),
    "smallest: the profile and version lines did not give way")
-- In between the field shrinks before the lines give way.
Label(status.editModeButton, "Move & resize")
Label(status.seeNewFeaturesButton, "Changelog")
status.resetPageButton:Hide()
CheckHeader(900, "medium")
assert(not status._msuf2HeaderStacked and box:GetWidth() < 690 and status.profileText:IsShown(), "medium: the field did not shrink first")

-- Hits name a frame as its tab does, with the shipped English pack ("Target of Target" reads "Target's Target" there);
-- typing either name still finds the frame.
local enUS = assert(io.open(root .. "/MidnightSimpleUnitFrames/Locales/enUS.lua", "rb"))
local pack, english = enUS:read("*a"), {}
enUS:close()
local oldNames = { "Target of Target", "Focus Target", "Pet Target", "Mythic Raid" }
for _, key in ipairs(oldNames) do
    english[key] = pack:match('\nL%["' .. key .. '"%] = "([^"]+)"')
end
mw.core.AddLocale("enUS", english)
assert(M.Tr("Target of Target") == "Target's Target", "the English pack no longer names the page Target's Target")
for _, case in ipairs({ { "target of target", "Target of target", "targettarget" }, { "target's target", "Target of target", "targettarget" },
    { "focus target", "Focus target", "focustarget" }, { "pet target", "Pet target", "pettarget" }, { "boss", "Boss", "boss" },
    { "arena", "Arena", "arena" }, { "mythic raid", "Mythic raid" } }) do
    local shown = M.EditorShell.Module("groupframes").spec.scopeLabels.mythicraid ~= nil
    if case[3] then shown = M.SupportsFrameScope(case[3]) end
    if shown then
        box:SetFocus()
        Type(case[1])
        local named
        for i = 1, #palette.visibleResults do
            local text = palette.rows[i]._msuf2PaletteBreadcrumb:GetText() or ""
            for _, old in ipairs(oldNames) do
                for _, spelled in ipairs({ old, M.Tr(old) }) do
                    assert(spelled == case[2] or not text:find(spelled, 1, true), case[1] .. ": a hit says " .. spelled .. ": " .. text)
                end
            end
            named = named or text:sub(1, #case[2]) == case[2]
        end
        assert(named, case[1] .. ": no hit on the " .. case[2] .. " tab")
    end
end
MenuWorld.FireScript(box, "OnEscapePressed")
MenuWorld.FireScript(box, "OnEscapePressed")

-- A warm-up nobody waits for builds the index in 2 ms slices, the focused field and a waiting query in 8 ms.
local staticIndex = M.Search.StaticIndex
local advance, slices = staticIndex.Advance, {}
staticIndex.Advance = function(deadline)
    slices[#slices + 1] = deadline - env.debugprofilestop()
    return advance(deadline)
end
local function FirstSlice(run)
    slices = {}
    staticIndex.ClearCache()
    M.SearchBridge.MarkSearchIndexDirty()
    run()
    Drain()
    return slices[1]
end
local slice = FirstSlice(M.SearchBridge.WarmSearchIndex)
assert(slice == 2, "a warm-up without a query took a " .. tostring(slice) .. " ms slice")
slice = FirstSlice(function() box:SetFocus() end)
assert(slice == 8, "the focused field did not start the build in 8 ms slices: " .. tostring(slice))
slice = FirstSlice(function() Type("castbar") end)
assert(slice == 8, "a typed query waited on a " .. tostring(slice) .. " ms slice")
-- On a slow computer the wait's share doubles after one and after two seconds. The next search starts smooth again.
do
    local now, spent, getTime, stopwatch, step = 100, 0, env.GetTime, env.debugprofilestop, staticIndex.Advance
    env.GetTime = function() return now end
    env.debugprofilestop = function() return stopwatch() + spent end
    staticIndex.Advance = function(deadline)
        local done = step(deadline)
        if #slices > 5 then return done end
        now, spent = now + 0.6, spent + 40
        return false
    end
    for _ = 1, 2 do
        FirstSlice(function() Type("castbar") end)
        assert(table.concat(slices, " ", 1, 6) == "8 8 16 16 32 32", "a long wait took " .. table.concat(slices, " ") .. " ms")
    end
    env.GetTime, env.debugprofilestop, staticIndex.Advance = getTime, stopwatch, step
end
-- An opened hit leaves its words in the field: the refresh behind the page nobody waits for stays small.
MenuWorld.FireScript(box, "OnEnterPressed")
Drain()
assert(not palette:IsShown() and not focused and box:GetText() == "castbar", "the hit did not open")
slice = FirstSlice(function() assert(M.searchResultsPending, "the kept words did not refresh") end)
assert(slice == 2, "a hidden refresh took a " .. tostring(slice) .. " ms slice")
-- A link that opens once the index is there is waited for.
local opened
slice = FirstSlice(function() M.Search._CoreAPI.WhenIndexReady(function() opened = true end) end)
assert(opened and slice == 8, "a waiting link took a " .. tostring(slice) .. " ms slice")
box:SetFocus()
-- The first letter, and emptying the field again, leave the running build alone.
staticIndex.ClearCache()
M.SearchBridge.MarkSearchIndexDirty()
M.SearchBridge.WarmSearchIndex()
local tick, stopwatch = 0, env.debugprofilestop
env.debugprofilestop = function() tick = tick + 1 return tick end
mw:RunTimers(1)
local searchState = M.Search._RenderContext.SEARCH_STATE
local build = assert(searchState.indexQueue, "the warm-up did not start a build")
for _, text in ipairs({ "c", "" }) do
    setText(box, text)
    MenuWorld.FireScript(box, "OnTextChanged", true)
    assert(searchState.indexQueue == build and searchState.sliceQueued and not searchState.request, "a short query stopped the build")
end
env.debugprofilestop = stopwatch
Drain()
assert(searchState.recordsReady, "the build did not finish after a short query")
MenuWorld.FireScript(box, "OnEscapePressed")
MenuWorld.FireScript(box, "OnEscapePressed")
-- So does emptying it on the results page, which goes back to the page before.
staticIndex.ClearCache()
M.SearchBridge.MarkSearchIndexDirty()
env.debugprofilestop = function() tick = tick + 1 return tick end
M.Search._CoreAPI.OpenSearchResults("castbar")
mw:RunTimers(1)
build = assert(M.activeKey == "search" and searchState.indexQueue, "the results page did not start a build")
setText(box, "")
M.SearchBridge.RunSearchInputQuery("", true)
assert(M.activeKey ~= "search" and searchState.indexQueue == build, "leaving the results page threw the build away")
env.debugprofilestop = stopwatch
Drain()
-- A provider that raises costs its own rows, not the search.
local calls = 0
assert(M.RegisterSearchProvider("broken", function() calls = calls + 1 error("broken provider") end))
M.Search._CoreAPI.OpenSearchResults("castbar")
local fine, message = pcall(Drain)
assert(calls == 1 and not fine and tostring(message):find("broken provider", 1, true), "the provider did not raise")
Drain()
assert(calls == 1 and not M.searchResultsPending and #M.searchResults > 0, "a broken provider left the search waiting")
assert(M.RegisterSearchProvider("broken", function() return {} end))
Drain()
MenuWorld.FireScript(box, "OnEscapePressed")
MenuWorld.FireScript(box, "OnEscapePressed")

-- Closed, the menu keeps no search work and no open list.
box:SetFocus()
Type("castbar")
M.HideSlashMenuAndMinibar(M.frame)
Drain()
assert(not palette:IsShown() and not palette.clickOff:IsEventRegistered("GLOBAL_MOUSE_DOWN"), "the closed menu kept its list or its click watcher")
assert(M.MenuRuntime:PendingTaskCount() == 0 and #mw.world.widgets.timers == 0, "the closed menu kept search work")
slices = {}
M.SearchBridge.MarkSearchIndexDirty()
M.SearchBridge.WarmSearchIndex()
M.SearchBridge.RunSearchInputQuery("castbar", false)
Drain()
assert(#slices == 0, "the closed menu built the search index")
print("menu_header_search_smoke " .. flavor .. ": one header field on Dashboard, MSUF and Suite pages; focus, arrows, Enter, Escape order;"
    .. " layout wide, medium and smallest; closed menu idle")
