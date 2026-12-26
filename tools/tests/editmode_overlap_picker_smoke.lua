-- Exercise the real Core, Suite API and Auras3 click routes with a Blizzard menu double.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, flavor)
local env, core = world.env, world.core
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
env.issecretvalue = Secrets.IsSecret
local cursorX, cursorY = 100, 100
local modified, locked = false, false
env.GetCursorPosition = function() return cursorX, cursorY end
env.IsModifierKeyDown = function() return modified end
env.InCombatLockdown = function() return locked end
env.UnitAffectingCombat = function() return false end
env.UnitExists = function() return true end
env.UnitClass = function() return "Hunter", "HUNTER", 3 end

local menu, created = nil, 0
local function CloseMenu(expected)
    assert(menu and menu == expected, "invalid menu close")
    menu = nil
    expected.onClose()
end
env.Menu = { GetManager = function()
    return { CloseMenu = function(_, expected) CloseMenu(expected) end }
end }
env.MenuUtil = { CreateContextMenu = function(owner, generator, data)
    assert(not menu, "two overlap menus open")
    local result = { owner = owner, rows = {} }
    local description = {
        SetScrollMode = function(_, height) assert(height > 0) end,
        CreateButton = function(_, label, select, row)
            local button = { label = label, select = select, row = row,
                SetOnEnter = function(self, action) self.enter = action end,
                SetOnLeave = function(self, action) self.leave = action end }
            result.rows[#result.rows + 1] = button
            return button
        end,
    }
    result.SetClosedCallback = function(self, action) self.onClose = action end
    generator(owner, description, data)
    menu, created = result, created + 1
    return result
end }

world:Boot()
local failure = world:FirstFailure()
assert(not failure, failure and failure.message)
local em, api = core.EditModeController, core.EditModeAPI
local ui = env.UIParent
ui:SetScale(0.8)
ui:SetSize(1200, 800)
core.PublicGlobals.MSUF_InitProfiles()
local active = true
em.State.IsActive = function() return active end
em.State.GetProvider = function() return "msuf" end
em.Util.IsConfigCombatLocked = function() return locked end
em.State.SetUnitKey = function() end

local opened, popupAnchor
em.UnitPopup.Open = function(key, anchor) opened, popupAnchor = key, anchor end
em.ExternalPopup.Open = function(key, anchor) opened, popupAnchor = key, anchor end
em.AuraPopup.Open = function(unit, group)
    opened, popupAnchor = unit .. ":" .. core.PublicGlobals.MSUF_EM2_ActiveAuraGroup, group
end

local function Bounds(frame, left, bottom, width, height)
    frame.left, frame.bottom = left, bottom
    frame:SetSize(width, height)
    return frame
end
local player = Bounds(env.CreateFrame("Frame", nil, ui), 100, 100, 100, 40)
local external = Bounds(env.CreateFrame("Frame", nil, ui), 100, 100, 100, 40)
em.Registry.Register({
    key = "player", label = "Player", popupType = "unit", getFrame = function() return player end,
    getSupplementalMoverBounds = function() return { { l = 101, r = 150, b = 101, t = 140 } } end,
})
local function Position() return 0, 0 end
local positionLocked = false
local function RegisterSuite()
    assert(api.RegisterElement("MSUFSuite.cooldownmanager", {
        id = "essential", label = "Essential cooldowns", getFrame = function() return external end,
        getPosition = Position, setPosition = Position, resetPosition = Position,
        isPositionLocked = function() return positionLocked end,
    }))
end
RegisterSuite()
local suiteKey = "external:msufsuite.cooldownmanager:essential"
em.Movers.Show()
-- A live Player already supplies the name. The mover should identify an
-- otherwise unnamed preview without stamping its picker name on top of it.
local preview = core.UF.Preview
local previous = preview.State.all
local mover = assert(em.Movers.Get("player"))
preview.SetAll(true)
em.Movers.SyncAll()
assert(mover._label:IsShown(), "missing name lost the mover caption")
player.nameText = player:CreateFontString(nil, "OVERLAY")
player.nameText:SetText("Mapko")
player.nameText:Show()
em.Movers.SyncAll()
assert(player.nameText:IsVisible() and not mover._label:IsShown(), "mover caption overlaps the real Player name")
mover:GetScript("OnEnter")(mover)
mover:GetScript("OnLeave")(mover)
assert(not mover._label:IsShown() and player.nameText:GetText() == "Mapko", "hover restored a second Player caption")
player.nameText:Hide()
em.Movers.SyncAll()
assert(mover._label:IsShown(), "hidden name lost the mover caption")
player.nameText:Show()
em.Movers.SyncAll()
assert(not mover._label:IsShown() and em.Movers.Get(suiteKey)._label:IsShown(), "preview captions lost their owners")
local unitMover = Bounds(assert(em.Movers.Get("player")), 100, 100, 100, 40)
local suiteMover = Bounds(assert(em.Movers.Get(suiteKey)), 400, 100, 100, 40)
local extra = Bounds(assert(unitMover._msufSupplementalRegions[1]), 101, 101, 49, 39)

local unitLevel, suiteLevel = unitMover:GetFrameLevel(), suiteMover:GetFrameLevel()
em.Movers.MarkSelection("player")
assert(unitMover._brd:GetFrameLevel() > suiteLevel and unitMover:GetFrameLevel() == unitLevel,
    "selecting Player must lift its outline above overlapping panels without raising the click surface")
em.Movers.MarkSelection(suiteKey)
assert(unitMover._brd:GetFrameLevel() < unitLevel and suiteMover._brd:GetFrameLevel() > unitLevel
    and suiteMover:GetFrameLevel() == suiteLevel, "the outline did not follow selection")
em.Movers.MarkSelection(nil)
assert(suiteMover._brd:GetFrameLevel() < suiteLevel and not unitMover._label:IsShown(), "stale selection or duplicate label")

-- X and Y can align to different stationary frames. Neither screen centre
-- nor a member travelling with the drag is an element target.
do
    local snap = em.Snap
    local all, enabled = em.Movers.All, snap.IsEnabled()
    local targets = { player = unitMover, [suiteKey] = suiteMover }
    em.Movers.All = function() return targets end
    snap.SetEnabled(true)
    Bounds(suiteMover, 400, 250, 100, 40)
    local l, _, _, b = snap.GetFrameEdgesUI(unitMover)
    local _, cx, _, _, _, top = snap.GetFrameEdgesUI(suiteMover)
    local function Markers()
        local x, y
        for _, frame in ipairs(world.widgets.frames) do
            if frame.frameName == "MSUF_EM2_SnapGuides" then
                for _, g in ipairs({ frame:GetRegions() }) do
                    if g.target and g.marker and g.marker:IsShown() then
                        if g:GetWidth() == 1 then x = g else y = g end
                    end
                end
            end
        end
        return x, y
    end
    local x, y = snap.Apply(l + 11, top - 8, 10, 9, "drag")
    local gx, gy = Markers()
    assert(x == l + 10 and y == top - 9, "alignment changed drag geometry")
    assert(gx and gx.target == unitMover and gx.edge == 1, "wrong X edge")
    assert(gy and gy.target == suiteMover and gy.edge == 3, "wrong Y edge")
    local marker = gx.marker
    snap.Apply(l + 12, top - 7, 10, 9, "drag")
    assert(Markers() == gx and gx.marker == marker, "unchanged guide recreated")
    snap.ClearBlockedGuides(false, true)
    gx, gy = Markers()
    assert(gx and not gy, "blocked Y axis kept its marker or removed X")
    snap.Apply(l + 11, top - 8, 10, 9, "drag", { player = true })
    gx, gy = Markers()
    local point, parent, anchor = gy.marker:GetPoint()
    assert(not gx and gy.target == suiteMover and point == "LEFT" and parent == suiteMover and anchor == "TOPLEFT",
        "a reused guide kept the moving member or the old axis as its target")
    snap.Apply(cx + 1, b + 1, 10, 9, "drag")
    gx, gy = Markers()
    assert(gx and gx.target == suiteMover and gx.edge == 2 and gy and gy.target == unitMover, "centre / target switch")
    snap.Apply(ui:GetWidth()/2, ui:GetHeight()/2, 10, 9, "drag")
    gx, gy = Markers()
    assert(not gx and not gy, "screen centre retained a target")
    snap.Apply(l + 11, top - 8, 10, 9, "drag")
    snap.HideGuides()
    gx, gy = Markers()
    assert(not gx and not gy, "target outlived drag")
    snap.SetEnabled(enabled)
    snap.HideGuides(true)
    em.Movers.All = all
    Bounds(suiteMover, 400, 100, 100, 40)
end

local function Fire(frame, script, button)
    return assert(frame:GetScript(script), script)(frame, button)
end
local function Click(frame, button)
    Fire(frame, "OnClick", button or "LeftButton")
end
local function Select(label)
    local current = assert(menu)
    for _, entry in ipairs(current.rows) do
        if entry.label == label then
            entry.enter()
            entry.leave()
            entry.select(entry.row)
            CloseMenu(current)
            return
        end
    end
    error("missing candidate " .. label)
end

Click(extra)
assert(opened == "player" and popupAnchor == player and not menu, "supplemental and main counted twice")
suiteMover:SetScale(0.5)
Bounds(suiteMover, 200, 200, 100, 80)
if flavor == "Forever" or flavor == "Mainline" then
    local input = env.InputUtil
    env.InputUtil = { IsGamepadUIEnabled = function() return true end }
    opened, popupAnchor = nil, nil
    Click(unitMover)
    assert(created == 0 and opened == "player" and popupAnchor == player, "Gamepad UI opened a native menu instead of Player")
    Click(suiteMover)
    assert(created == 0 and opened == suiteKey and popupAnchor == suiteMover, "Gamepad UI lost the selected Suite mover")
    env.InputUtil = input
end
opened = nil
Click(unitMover, "RightButton")
assert(menu and menu.owner == unitMover and #menu.rows == 2 and not opened, "scaled overlap did not defer popup")
assert(menu.rows[1].label == "Player Name Position", "clicked frame is not first")
assert(not unitMover._label:IsShown(), "the picker repainted its name over the unit")
Click(suiteMover)
assert(created == 1, "same propagated click reopened chooser")
Select("Essential cooldowns")
assert(opened == suiteKey and popupAnchor == suiteMover, "Suite popup lost its key or anchor")
preview.SetAll(previous)
unitMover:UpdateLabelVisibility()
assert(unitMover._label:IsShown(), "normal edit box lost its caption")
player.nameText:Hide()
player.nameText = nil

assert(api._BeginSession(true))
positionLocked, opened = true, nil
local lockedCaps = api.GetElementCapabilities("MSUFSuite.cooldownmanager", "essential")
assert(lockedCaps.available and not lockedCaps.drag and not lockedCaps.nudge, "locked element lost selection or can move")
assert(not Fire(suiteMover, "OnMouseDown", "LeftButton"), "locked element started moving on mouse down")
assert(not em.ExternalElements.ApplyMove(suiteKey, { x = 0, y = 0 }, 2, 2, nil, nil, "commit")
    and not em.ExternalElements.Nudge(suiteKey, 2, 0) and not em.ExternalElements.Reset(suiteKey),
    "locked element accepted a position change")
Click(suiteMover)
assert(menu and #menu.rows == 2 and not opened, "locked element could not open the overlap chooser")
Select("Essential cooldowns")
assert(opened == suiteKey and popupAnchor == suiteMover, "locked element lost its popup")
local popup = em.ExternalPopup
local originalIsOpen, originalGetKey, originalSync = popup.IsOpen, popup.GetKey, popup.Sync
local refreshes = 0
popup.IsOpen = function() return true end
popup.GetKey = function() return suiteKey end
popup.Sync = function() refreshes = refreshes + 1 end
positionLocked = false
assert(api.RefreshOwner("MSUFSuite.cooldownmanager") and refreshes == 1, "open popup ignored undocking")
popup.IsOpen, popup.GetKey, popup.Sync = originalIsOpen, originalGetKey, originalSync
assert(api.GetElementCapabilities("MSUFSuite.cooldownmanager", "essential").drag, "undocked element stayed locked")
assert(em.ExternalElements.ApplyMove(suiteKey, { x = 0, y = 0 }, 2, 2, nil, nil, "commit"),
    "undocked element refused a valid position change")
assert(api._EndSession("save"))

modified = true
Click(suiteMover)
assert(not menu and opened == suiteKey, "modifier click changed its direct route")
modified = false
unitMover._suppressNextClick = true
Click(unitMover)
assert(not menu and opened == suiteKey, "drag release opened a popup")

Click(unitMover)
assert(menu, "overlap picker did not reopen")
suiteMover:EnableMouse(false)
opened = nil
Select("Essential cooldowns")
assert(not opened, "disabled target was still selectable")
Click(unitMover)
assert(not menu and opened == "player", "disabled target counted as a hit")
suiteMover:EnableMouse(true)
suiteMover:SetAlpha(0)
Click(unitMover)
assert(not menu and opened == "player", "transparent target counted as a hit")
suiteMover:SetAlpha(1)
do
    local stop = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_HUD_Picker.lua", { strict = true })
    for method, kind in pairs({ GetEffectiveAlpha = "number", IsVisible = "boolean" }) do
        local original, private = suiteMover[method], Secrets.New(kind)
        suiteMover[method] = function() return private end
        opened = nil
        Click(unitMover)
        assert(not menu and opened == "player", "unreadable overlap blocked the clicked frame")
        suiteMover[method] = original
    end
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
end
suiteMover._label:SetText(nil)
Click(unitMover)
assert(menu and menu.rows[2].label == "Essential cooldowns", "empty label lost the registered name")
em.Popups.CloseAll()
suiteMover._label:SetText("Essential cooldowns")
assert(not menu, "popup teardown did not close the chooser")

em.Movers.Hide()
em.Movers.Show()
Bounds(unitMover, 100, 100, 100, 40)
Bounds(extra, 101, 101, 49, 39)
Bounds(suiteMover, 200, 200, 100, 80)
Click(unitMover)
assert(menu and #menu.rows == 2, "reused movers lost their overlap registration")
em.Popups.CloseAll()
Bounds(unitMover, 400, 100, 100, 40)
Click(suiteMover)
assert(menu and #menu.rows == 2, "reused supplemental region was missed by another mover's click")
Select("Player Name Position")
assert(opened == "player" and popupAnchor == player, "supplemental hit used the wrong popup anchor")
Bounds(unitMover, 100, 100, 100, 40)
assert(api.UnregisterElement("MSUFSuite.cooldownmanager", "essential"))
RegisterSuite()
em.Movers.Show()
local replacement = Bounds(assert(em.Movers.Get(suiteKey)), 100, 100, 100, 40)
assert(replacement ~= suiteMover, "expected a new Suite mover after unregister")
suiteMover = replacement
Click(unitMover)
assert(menu and #menu.rows == 2, "removed mover leaked or replacement missing")
locked, opened = true, nil
Select("Essential cooldowns")
assert(not opened and not menu, "stale selection opened in combat")
locked = false

local a3 = core.MSUF_Auras3
a3._runtimeFrames = { player = player }
local conf = a3.EnsureDB()
conf.enabled, conf.showPlayer = true, true
core.ExportPublic("MSUF_UnitEditModeActive", true)
core.ExportPublic("MSUF_UnitPreviewActive", true)
a3.EditMode.RefreshUnit("player")
local aura = assert(a3.EditMode.groups.player.buff, "player aura mover missing")
Bounds(aura, 100, 100, 100, 40)
Bounds(aura.Hitbox, 100, 100, 100, 40)
for _, group in pairs(a3.EditMode.groups.player) do
    if group ~= aura then group:Hide() end
end

-- 8.0: a right click on an aura lane opens the editor on that lane's part; the chooser and the popup serve the left click.
local editorPage
-- The full graph is already booted. The launcher checks the client loader
-- before it forwards this page to the window.
env.C_AddOns.IsAddOnLoaded = function(name)
    local ready = name == "MidnightSimpleUnitFrames_Options" and core.OptionsLODReady == true
    return ready, ready
end
-- This fixture owns the launcher boundary. Check the hidden window preparation separately from opening.
local prepared
core.MSUF2.PrepareLauncherWindow = function()
    prepared = true
    core.MSUF2.frame = env.CreateFrame("Frame", nil, env.UIParent)
    core.MSUF2.frame:Hide()
end
core.PublicGlobals.MSUF_OpenStandaloneOptionsWindow = function(page) editorPage = page end
opened = nil
assert(core.PublicGlobals.MSUF_EM2_ActiveAuraGroup == nil, "an aura group was selected before the right click")
Fire(aura.Hitbox, "OnMouseDown", "RightButton")
assert(not prepared and editorPage == nil and not menu and not opened, "aura right press opened before the click completed")
Fire(aura.Hitbox, "OnMouseUp", "RightButton")
world.widgets:RunTimers()
assert(prepared and editorPage == "uf_player" and not menu and not opened, "aura right click did not open the editor: " .. tostring(editorPage))
assert(core.PublicGlobals.MSUF_EM2_ActiveAuraUnit == "player" and core.PublicGlobals.MSUF_EM2_ActiveAuraGroup == "buff",
    "a right click left the arrow keys on the selection before it")
local request = core.PublicGlobals.MSUF_EM2_MenuFocusRequest
assert(request and request.key == "player" and request.component == "auras" and request.slot == "buff"
    and request.pageKey == "uf_player", "editor did not open on the clicked aura lane")

Fire(aura.Hitbox, "OnMouseDown", "LeftButton")
assert(not menu and not opened, "pressed aura opened prematurely")
Fire(aura.Hitbox, "OnMouseUp", "LeftButton")
assert(menu and #menu.rows == 3 and not opened, "aura click omitted another owner or duplicated hitbox")
Click(unitMover, "RightButton")
assert(menu.owner == aura and #menu.rows == 3, "forwarded aura click replaced the chooser")
Select(aura.Label:GetText())
assert(opened == "player:buff" and popupAnchor == aura, "aura popup lost its lane or anchor")
Bounds(aura, 400, 100, 100, 40)
Click(unitMover)
assert(menu and #menu.rows == 3, "aura input region was omitted from a Core click")
em.Popups.CloseAll()
Bounds(aura, 100, 100, 100, 40)

unitMover:Hide()
extra:Hide()
suiteMover:Hide()
opened = nil
Fire(aura.Hitbox, "OnMouseDown", "LeftButton")
Fire(aura.Hitbox, "OnMouseUp", "LeftButton")
assert(opened == "player:buff" and not menu, "single aura did not open directly")

opened = nil
Fire(aura.Hitbox, "OnMouseDown", "LeftButton")
aura._suppressNextAuraClick = true
Fire(aura.Hitbox, "OnMouseUp", "LeftButton")
assert(not opened and not menu, "suppressed aura release opened a popup")

unitMover:Show()
opened = nil
Fire(aura.Hitbox, "OnMouseDown", "LeftButton")
Fire(aura.Hitbox, "OnDragStart", "LeftButton")
Fire(aura.Hitbox, "OnDragStop", "LeftButton")
Fire(aura.Hitbox, "OnMouseUp", "LeftButton")
assert(not menu and not opened, "aura drag release opened a popup")

-- The toolbar's list finds an element by name, also one that lies under others.
do
    local methods, focused = world.widgets.Methods, nil
    for _, name in ipairs({ "SetAutoFocus", "SetNumeric", "SetMaxLetters", "SetTextInsets", "HighlightText" }) do
        methods[name] = methods[name] or function() end
    end
    methods.SetFocus = function(self) focused = self end
    methods.ClearFocus = function(self) if focused == self then focused = nil end end
    local CreateFrame = env.CreateFrame
    env.CreateFrame = function(kind, ...)
        local frame = CreateFrame(kind, ...)
        if kind == "EditBox" then frame:SetText("") end -- the native box starts empty, not nil
        return frame
    end
    local down, over = false, false
    env.IsMouseButtonDown = function() return down end
    methods.IsMouseOver = function() return over end
    local dock = em.HUDDock
    dock.contextBtn, dock.inspectorSelection = env.CreateFrame("Button", nil, ui), env.CreateFrame("Button", nil, ui)
    suiteMover:Show()
    opened = nil
    -- The button's tooltip hangs where the list opens.
    local tip = false
    dock.OwnTooltip = function() tip = true return false end
    dock.ReleaseTooltip = function() tip = false end
    em.HUDKit.SetTip(dock.contextBtn, "tip")
    Fire(dock.contextBtn, "OnEnter")
    assert(tip, "the closed list's button lost its tooltip")
    em.HUD.ToggleFramePicker()
    local list = assert(dock.framePicker, "no frame list")
    assert(not tip, "the button's tooltip covers the search field")
    Fire(dock.contextBtn, "OnEnter")
    assert(not tip, "the tooltip came back over the open list")
    local box = assert(list._search, "the frame list has no search field")
    local function Labels()
        local labels = {}
        for _, row in ipairs(list._rows) do if row:IsShown() then labels[#labels + 1] = row._fs:GetText() end end
        return table.concat(labels, "|")
    end
    local function Type(text)
        box:SetText(text)
        Fire(box, "OnTextChanged")
    end
    local function Open(settings)
        if list:IsShown() then list:Hide() end
        Fire(list, "OnHide")
        assert(box:GetText() == "" and focused == nil, "a closed list kept the query or the keyboard")
        em.HUD[settings and "ToggleMenuPicker" or "ToggleFramePicker"]()
        Fire(list, "OnShow")
        assert(list:IsShown() and focused == box, "the search field is not ready to type")
    end
    Open()
    local all, title = Labels(), aura.Label:GetText()
    assert(all:find("Player", 1, true) and all:find("Essential cooldowns", 1, true) and not all:find(title, 1, true),
        "unexpected full list " .. all)
    Type("COOL essen")
    assert(Labels() == "Essential cooldowns", "the query did not narrow the list: " .. Labels())
    em.HUD.RefreshFramePicker()
    assert(Labels() == "Essential cooldowns", "a refresh dropped the query")
    Fire(box, "OnEnterPressed")
    assert(opened == suiteKey and not list:IsShown(), "Enter did not open the first match")
    -- Aura groups have no mover; the search still finds them, covered or not.
    aura:Hide()
    aura._msufA3Covered = true
    opened = nil
    Open()
    Type(title:upper())
    assert(list._rows[1]._fs:GetText() == title and not Labels():find("cooldowns", 1, true),
        "a covered aura group was not found: " .. Labels())
    Click(list._rows[1])
    assert(opened == "player:buff" and popupAnchor == aura, "the aura match did not open its popup")
    aura._msufA3Covered = nil
    aura:Show()
    -- The settings list selects its frame too: the arrow keys follow the name the toolbar shows.
    local setUnitKey, selected = em.State.SetUnitKey, nil
    em.State.SetUnitKey = function(key) selected = key end
    Open(true)
    Type("COOL essen")
    Fire(box, "OnEnterPressed")
    assert(selected == suiteKey, "the settings list left the arrow keys on the frame before it")
    em.State.SetUnitKey = setUnitKey
    -- Capitals outside ASCII, as in the translated labels.
    local entry = em.Registry.Get(suiteKey)
    local label = entry.label
    entry.label = "\195\156bersicht \208\152\208\147\208\160\208\158\208\154"
    Open()
    Type("\195\188BER")
    assert(Labels() == entry.label, "an umlaut hid the match")
    Type("\208\184\208\179\209\128\208\190\208\186")
    assert(Labels() == entry.label, "a Cyrillic capital hid the match")
    entry.label = label
    opened = nil
    Type("zzz")
    assert(Labels() == "" and list._empty:IsShown() and list._empty:GetText() == "No results", "an empty result says nothing")
    Fire(box, "OnEnterPressed")
    assert(list:IsShown() and not opened, "Enter without a match did something")
    -- A query keeps the list open without the mouse; a click elsewhere ends it.
    local update = assert(list:GetScript("OnUpdate"), "open list has no close check")
    local now = 500
    env.GetTime = function() return now end
    for _ = 1, 3 do now = now + 1 update(list) end
    assert(list:IsShown(), "the list closed under a typed query")
    Fire(box, "OnEscapePressed")
    assert(list:IsShown() and box:GetText() == "", "Escape did not clear the query first")
    Fire(box, "OnTextChanged")
    assert(Labels() == all and not list._empty:IsShown(), "the full list did not come back")
    Fire(box, "OnEscapePressed")
    assert(not list:IsShown(), "Escape did not close the list")
    Open()
    Type("player")
    down = true
    update(list)
    assert(not list:IsShown(), "a click elsewhere left the list open")
    down = false
    Open()
    for _ = 1, 3 do now = now + 1 update(list) end
    assert(not list:IsShown(), "an unused list stayed open")
    -- The settings list opens pages; aura groups have none of their own there.
    Open(true)
    Type(title)
    assert(Labels() == "", "the settings list offers an aura group")
    -- A long list wraps, so the search field never leaves the screen.
    for i = 1, 60 do
        em.Registry.Register({ key = "row" .. i, label = "Row " .. i, popupType = "unit", getFrame = function() return external end })
    end
    Open()
    assert(list:GetHeight() < ui:GetHeight(), "the list is taller than the screen")
    for _, row in ipairs(list._rows) do
        local _, _, _, x, y = row:GetPoint()
        assert(x + row:GetWidth() <= list:GetWidth() and -y + row:GetHeight() <= list:GetHeight(), "a row lies outside the list")
    end
    local _, _, _, _, boxY = box:GetPoint()
    dock.EnsureDockState().dock = "BOTTOM"
    Open()
    assert(boxY < 0 and select(5, box:GetPoint()) > 0, "the search field left the toolbar's side")
    for i = 1, 60 do em.Registry.Unregister("row" .. i) end
    list:Hide()
end

locked = true
Fire(aura.Hitbox, "OnMouseDown", "LeftButton")
Fire(aura.Hitbox, "OnMouseUp", "LeftButton")
assert(not menu and not opened, "aura popup opened in combat")
print("PASS click-only Core, Auras3 and Suite overlap selection on " .. flavor)
