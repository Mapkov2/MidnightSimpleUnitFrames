-- menu_copy_window_smoke.lua <repoRoot> <flavor>
-- The editors' Copy window (MSUF_Menu2_CopyWindow.lua) and its model (Model/MSUF_Menu2_Model_CopyPlan.lua) on the
-- flavor's real core and Options graph:
--   every source and destination frame pair, each part ("chip") alone: the count the window shows equals the saved
--   values the copy really changes, the private profile the count came from equals the profile after the copy, and the
--   copy never changes the destination's position or its on/off switch;
--   every pair with the window's default parts: the same, so a grey card ("Nothing would change") changes nothing;
--   every pair with all parts: one undo step, and Undo restores the whole profile;
--   unit frame to group and back moves the bar and text settings both have;
--   every frame's picture (FramePicture) paints from the active and from a private profile;
--   the window: opens from the Copy… button, counts over several frames (each frame's work under a ceiling), paints the
--   numbers the model counts, runs one copy, and closes on Escape, a click outside, combat and a page change.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    nativeButtonLifecycle = true, beforeCore = World.InstallNativeUnitInputs })
local M = mw.M
local Plan = assert(M.CopyPlan, "CopyPlan did not load")
local checks = 0
local function Check(value, reason)
    checks = checks + 1
    if not value then error(reason .. "\n" .. table.concat(mw.world.reported, "\n"), 2) end
end

local function DeepCopy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = DeepCopy(item) end
    return out
end
local function Snapshot()
    local out = {}
    for key, value in pairs(M.EnsureDB()) do out[key] = DeepCopy(value) end
    return out
end
-- Back to saved, in place: the roots keep their identity (the group runtime caches its conf tables).
local function Restore(saved)
    local live = M.EnsureDB()
    for key in pairs(live) do
        if saved[key] == nil then live[key] = nil end
    end
    for key, value in pairs(saved) do
        local current = live[key]
        if type(value) == "table" and type(current) == "table" then
            for k in pairs(current) do current[k] = nil end
            for k, item in pairs(value) do current[k] = DeepCopy(item) end
        else
            live[key] = DeepCopy(value)
        end
    end
end

-- The destination's position and on/off switch, as the engines name them.
local UNIT_FIXED = { "enabled", "offsetX", "offsetY", "point", "relativePoint", "anchorFrameName", "anchorToUnitframe" }
local GROUP_FIXED = { "enabled", "blizzardFallbackMode", "offsetX", "offsetY", "point", "positionMode", "anchorMode",
    "anchorPoint", "anchorToFrame", "customAnchorFrame", "attachGap", "attachOffset" }
local function Conf(db, scope)
    if Plan.IsGroup(scope) then return db[mw.core.GF.GetConfigDBKey(scope)] or {} end
    return db[scope] or {}
end
local function CheckFixed(saved, scope, what)
    local before, after = Conf(saved, scope), Conf(M.EnsureDB(), scope)
    for _, key in ipairs(Plan.IsGroup(scope) and GROUP_FIXED or UNIT_FIXED) do
        Check(after[key] == before[key], what .. ": " .. scope .. "." .. key .. " changed")
    end
end

-- Sizes and positions as a player reads the saved keys: without the Frame size chip no part copies one of them.
local SIZE_WORDS = { "width", "height", "size", "offset", "spacing", "padding", "anchor", "growth", "perrow", "position",
    "point", "placement", "align" }
local function SizeKey(key)
    if type(key) ~= "string" then return false end
    if key == "x" or key == "y" or key:find("[%l%d][XY]$") or key:find("%lTo$") then return true end
    local low = key:lower()
    for _, word in ipairs(SIZE_WORDS) do
        if low:find(word, 1, true) then return true end
    end
    return false
end
local RUNTIME = "_msufAurasRuntime"
-- The first saved path from a to b that changes a size or position, or nil.
local function SizeChange(a, b, key, path)
    local ta, tb = type(a) == "table", type(b) == "table"
    if not (ta or tb) then return a ~= b and SizeKey(key) and path or nil end
    if not (ta and tb) and SizeKey(key) then return path end
    a, b = ta and a or {}, tb and b or {}
    for k, v in pairs(b) do
        local hit = k ~= RUNTIME and SizeChange(a[k], v, k, path .. "." .. tostring(k))
        if hit then return hit end
    end
    for k, v in pairs(a) do
        local hit = b[k] == nil and k ~= RUNTIME and SizeChange(v, nil, k, path .. "." .. tostring(k))
        if hit then return hit end
    end
end

local frames = Plan.Frames()
local listed = {}
for _, scope in ipairs(frames) do listed[scope] = true end
Check(listed.player and listed.target and listed.pet and listed.party and listed.raid, "the window misses a frame every client has")
for _, scope in ipairs(frames) do Check(M.SupportsFrameScope(scope), scope .. " is listed but the client has no such frame") end
if mw.core.Client.IsForever then
    for _, scope in ipairs(frames) do Check(scope ~= "arena" and scope ~= "mythicraid", "Forever lists " .. scope) end
end
local ALL = {}
for _, chip in ipairs(Plan.CHIPS) do ALL[chip.id] = true end

-- The aura runtime stamps migration marks into the profile when it first resolves a frame's auras: one copy and its
-- refresh first, so the marks are in the profile the copies below start from.
Plan.Run({ { "player", "target" } }, ALL, "Copy warm-up")
mw:RunTimers()
-- One copy on the saved profile, measured against saved and restored. manual: the chips; label: the undo step.
local saved = Snapshot()
local function Measure(src, dst, manual, only, what)
    Plan.Begin()
    local n, trial = Plan.Trial(src, dst, manual, only)
    local runManual = manual
    if only then
        runManual = {}
        for _, chip in ipairs(Plan.CHIPS) do runManual[chip.id] = chip == only end
    end
    Plan.Run({ { src, dst } }, runManual, "Copy test")
    local real = Plan.Changes(saved)
    Check(n == real, what .. ": the window counts " .. tostring(n) .. ", the copy changed " .. real)
    if trial then Check(Plan.Changes(trial) == 0, what .. ": the counted profile differs from the copied one") end
    if not (only and only.size) then
        local moved = SizeChange(saved, M.EnsureDB(), nil, "")
        Check(not moved, what .. ": without the Frame size chip the copy changed " .. tostring(moved))
    end
    CheckFixed(saved, dst, what)
    Restore(saved)
    return n
end

local pairsChecked, chipsChecked, grey = 0, 0, 0
for _, src in ipairs(frames) do
    for _, dst in ipairs(frames) do
        if src ~= dst then
            pairsChecked = pairsChecked + 1
            for _, chip in ipairs(Plan.CHIPS) do
                if Plan.Offers(src, dst, chip) then
                    chipsChecked = chipsChecked + 1
                    Measure(src, dst, {}, chip, src .. " to " .. dst .. ", " .. chip.id)
                end
            end
            local total = Measure(src, dst, {}, nil, src .. " to " .. dst .. ", default parts")
            if total == 0 then grey = grey + 1 end
            -- The ticked chips' counts add up to the card's: each value counts for one chip only.
            local same, shares = Plan.SizeClass(src, dst) == "same", 0
            for _, chip in ipairs(Plan.CHIPS) do
                if Plan.ChipOn(chip, same, {}) then
                    -- A call runs one engine at most: nil while a part is uncounted.
                    local n = Plan.Share(src, dst, {}, chip) or Plan.Share(src, dst, {}, chip)
                    shares = shares + n
                end
            end
            Check(shares == total, src .. " to " .. dst .. ": the chips count " .. shares .. ", the card " .. total)
        end
    end
end
Check(Plan.Changes(saved) == 0, "the measured copies left the profile changed")
print(string.format("%s: %d pairs, %d pair parts counted equal to the copy, %d grey pairs", flavor, pairsChecked, chipsChecked, grey))

-- Undo: one step per copy, and it restores the whole profile.
for _, src in ipairs(frames) do
    for _, dst in ipairs(frames) do
        if src ~= dst then
            local top = M.historyUndo[#M.historyUndo]
            Plan.Run({ { src, dst } }, ALL, "Copy undo test")
            if Plan.Changes(saved) > 0 then
                -- One new step (the stack is full by now, so its depth stays): one Undo restores everything below.
                local step = M.historyUndo[#M.historyUndo]
                Check(step ~= top and step.label == "Copy undo test", src .. " to " .. dst .. ": the copy is no undo step of its own")
                M.Undo()
            end
            Check(Plan.Changes(saved) == 0, src .. " to " .. dst .. ": Undo did not restore the profile")
        end
    end
end

-- The menu window's size is no part of a copy's undo step: resized (written outside history), copied, undone.
local general = M.EnsureDB().general
local windowW, windowH = general.msuf2WindowW, general.msuf2WindowH
general.msuf2WindowW, general.msuf2WindowH = 1700, 1079
Plan.Begin()
local topStep = M.historyUndo[#M.historyUndo]
Plan.Run({ { "player", "target" } }, ALL, "Copy undo test")
Check(M.historyUndo[#M.historyUndo] ~= topStep, "Player to Target made no undo step")
M.Undo()
Check(general.msuf2WindowW == 1700 and general.msuf2WindowH == 1079, "Undo of a copy wrote the menu window size back: "
    .. tostring(general.msuf2WindowW) .. " x " .. tostring(general.msuf2WindowH))
general.msuf2WindowW, general.msuf2WindowH = windowW, windowH
Check(Plan.Changes(saved) == 0, "the window size check left the profile changed")

-- Unit frame to group and back: the shared bar and text settings travel, the frames' own sizes stay.
local GF = mw.core.GF
local db = M.EnsureDB()
local texture = db.player.healthBarTexture == "Flat" and "Blizzard" or "Flat"
db.player.healthBarTexture = texture
saved = Snapshot()
Plan.Begin()
local n = Plan.Try("player", "party", {})
Check(n > 0, "Player to Party counts nothing after the Player texture changed")
Plan.Run({ { "player", "party" } }, {}, "Copy test")
local party = db[GF.GetConfigDBKey("party")]
Check(party.barTexture == texture, "Player's health bar texture did not reach Party")
Check(party.width == saved.gf_party.width, "Player to Party changed the Party frame size")
party.barTexture = "Blizzard" == texture and "Flat" or "Blizzard"
Plan.Begin()
Plan.Run({ { "party", "player" } }, {}, "Copy test")
Check(db.player.healthBarTexture == party.barTexture, "Party's texture did not come back to Player")
Check(db.player.width == saved.player.width, "Party to Player changed the Player frame size")
Restore(saved)

-- Smaller frames keep their own texts: the Health bar (bars) part carries no text switch, content, font size or offset.
local KEEPS = { unit = { showName = false, showHP = false, showPower = false },
    group = { showPowerText = true, powerFontSize = 17, powerOffsetX = 9, powerTextLeft = "PERCENT" } }
local kept, base = 0, Snapshot()
for _, pair in ipairs({ { "player", "pet" }, { "party", "raid" } }) do
    local src, dst = pair[1], pair[2]
    Plan.Begin()
    if Plan.SizeClass(src, dst) ~= "same" then
        kept = kept + 1
        local group = Plan.IsGroup(src)
        local from = group and db[GF.GetConfigDBKey(src)] or M.UnitPage.EnsureUnitDB(src)
        local to = group and db[GF.GetConfigDBKey(dst)] or M.UnitPage.EnsureUnitDB(dst)
        for key, value in pairs(group and KEEPS.group or KEEPS.unit) do from[key] = value end
        saved = Snapshot()
        Plan.Run({ { src, dst } }, {}, "Copy test")
        for key in pairs(group and KEEPS.group or KEEPS.unit) do
            Check(to[key] == Conf(saved, dst)[key], src .. " to smaller " .. dst .. " changed " .. dst .. "." .. key)
        end
        Restore(base)
    end
end
Check(kept > 0, "no smaller frame to check the text rule on")

-- Without Frame size a kept size keeps its owner mark (Target's own absorb height stays Target's after Health bar from a
-- Player that reads the shared one), and a placement stays whole (Portrait between two detached portraits).
local function Only(id)
    local manual = {}
    for _, chip in ipairs(Plan.CHIPS) do manual[chip.id] = chip.id == id end
    return manual
end
do
    local UP, UF = M.UnitPage, mw.core.UF
    local player, target = UP.EnsureUnitDB("player"), UP.EnsureUnitDB("target")
    target.absorbBarHeight, target.barStyle = 17, { absorbBarHeight = true }
    player.absorbBarHeight, player.barStyle, player.hlOverride = nil, nil, nil
    player.portraitPlacement, player.portraitDetachedPoint, player.portraitDetachedTo = "DETACHED", "LEFT", "LEFT"
    target.portraitPlacement, target.portraitDetachedPoint, target.portraitDetachedTo = "DETACHED", "LEFT", "RIGHT"
    Plan.Begin()
    Plan.Run({ { "player", "target" } }, Only("health"), "Copy test")
    Check(target.absorbBarHeight == 17 and UF.BarKeyOwned(target, "absorbBarHeight"),
        "Health bar from Player took Target's own absorb height away")
    -- Also when Target owns it through its whole-frame switch.
    target.absorbBarHeight, target.barStyle, target.hlOverride = 17, nil, true
    Plan.Begin()
    Plan.Run({ { "player", "target" } }, Only("health"), "Copy test")
    Check(target.absorbBarHeight == 17 and UF.BarKeyOwned(target, "absorbBarHeight"),
        "Health bar from Player took the absorb height Target owns through its switch away")
    -- Only for settings the bar switch governs (M.BarsScopeKeys): no marks for portrait offsets, icon sizes or text
    -- positions.
    local marks = 0
    for key in pairs(target.barStyle or {}) do
        marks = marks + 1
        Check(M.BarsScopeKeys[key], "Health bar from Player marked Target's " .. key .. ", which the bar switch does not govern")
    end
    print(string.format("%s: Health bar from Player kept %d bar marks of Target", flavor, marks))
    Restore(base)
    -- A governed size without a shared value keeps its owner too (Raid's aggro outline 7 after Highlight and aggro from
    -- a Party without custom settings).
    local party, raid = db[GF.GetConfigDBKey("party")], db[GF.GetConfigDBKey("raid")]
    raid.hlAggroSize, raid.hlOverride, raid.barStyle = 7, true, nil
    party.hlOverride, party.barStyle, party.hlAggroSize = false, nil, nil
    db.general.hlAggroSize = nil
    Plan.Begin()
    Plan.Run({ { "party", "raid" } }, Only("highlight"), "Copy test")
    Check(raid.hlAggroSize == 7 and UF.BarKeyOwned(raid, "hlAggroSize"),
        "Highlight and aggro from Party took Raid's own aggro outline size away")
    Restore(base)
    player, target = UP.EnsureUnitDB("player"), UP.EnsureUnitDB("target")
    player.portraitPlacement, player.portraitDetachedPoint, player.portraitDetachedTo = "DETACHED", "LEFT", "LEFT"
    target.portraitPlacement, target.portraitDetachedPoint, target.portraitDetachedTo = "DETACHED", "LEFT", "RIGHT"
    Plan.Begin()
    Plan.Run({ { "player", "target" } }, Only("portrait"), "Copy test")
    Check(target.portraitDetachedPoint == "LEFT" and target.portraitDetachedTo == "RIGHT",
        "Portrait from Player moved Target's detached portrait: " .. tostring(target.portraitDetachedPoint) .. "/"
        .. tostring(target.portraitDetachedTo))
    Restore(base)
end

-- Unit frame to group: a text setting both inherit from Frame Defaults stays inherited (the thick outline of Frame
-- Defaults is no Party override "OUTLINE" afterwards).
local GP, UF = M.GlobalPage, mw.core.UF
local UNIT_FONT = { "boldText", "noOutline", "nameFormat", "shortenNames", "shortenNameMaxChars", "shortenNameClipSide",
    "shortenNameShowDots", "nameColorMode", "nameClassColor" }
local GROUP_FONT = { "fontOutline", "nameFormat", "nameShortenEnabled", "nameMaxChars", "nameClipSide", "nameNoEllipsis",
    "nameColorMode" }
GP.G().boldText, GP.G().noOutline = true, false
for _, key in ipairs(UNIT_FONT) do GP.SetFontKeyOwner(db.player, key, false) end
for _, key in ipairs(GROUP_FONT) do GP.SetFontKeyOwner(party, key, false) end
saved = Snapshot()
Plan.Begin()
Plan.Run({ { "player", "party" } }, { texts = true }, "Copy test")
for _, key in ipairs(GROUP_FONT) do
    Check(not (party[key] ~= nil and UF.FontKeyOwned(party, key)), "Player to Party made the inherited Party." .. key .. " its own")
end
Restore(base)

-- A frame that is off takes the copy like any other (its switch stays off); the copy refreshes Party once per kind.
party.enabled = false
db.player.barOutlineThickness = 7
GP.SetBarKeyOwner(db.player, "barOutlineThickness", true)
saved = Snapshot()
local queued, QueueGF = 0, M.GroupPage.QueueGF
M.GroupPage.QueueGF = function(...)
    queued = queued + 1
    return QueueGF(...)
end
Plan.Begin()
Plan.Run({ { "player", "party" } }, { texts = true }, "Copy test")
M.GroupPage.QueueGF = QueueGF
Check(party.barOutlineThickness == 7, "Party is off and did not take Player's bar outline thickness")
Check(party.enabled == false, "the copy turned Party on")
Check(queued <= 2, "Player to Party asked " .. queued .. " Party refreshes")
Restore(base)
mw:RunTimers()

-- FramePicture: every frame paints from the active profile and from a private one (a width there reaches the scene;
-- the active profile's size stays).
local picture = M.FramePicture.Create(mw.env.UIParent, 160, 60)
picture:Show()
for _, scope in ipairs(frames) do
    Check(picture:Paint(scope), scope .. " did not paint")
    local scene = picture.root.units[scope]
    Check(scene and scene:Frame():IsShown(), scope .. ": the picture shows no frame")
    local width = M.FramePicture.Size(scope)
    local trial = Plan.NewTrial()
    local conf = Plan.IsGroup(scope) and trial[GF.GetConfigDBKey(scope)] or trial[scope]
    conf.width = width + 37
    Check(picture:Paint(scope, trial) and scene.spec.width == width + 37, scope .. ": the private profile's width did not reach the picture")
    Check(M.FramePicture.Size(scope) == width, scope .. ": painting a private profile changed the active one")
end
picture:Hide()

-- The window.
Check(M.Open("home"), "the menu did not open")
mw:RunTimers()
World.FireScript(assert(M.navButtons.uf_player), "OnClick", "LeftButton")
mw:RunTimers()
-- Unit Frames opens on its All frames tab (the looks) the first time; Player is the next tab.
assert(M.activeKey == "looks_units", "Unit Frames did not open on All frames")
World.FireScript(M.cache.looks_units.looksUI.selector.buttons[2], "OnClick", "LeftButton")
mw:RunTimers()
local ui = assert(M.cache.uf_editor.editorUI)
ui:SetScope("target")
mw:RunTimers()
Check(ui.headerAction:IsShown() and ui.headerAction._msuf2Label:GetText() == "Copy…", "the Target header has no Copy… button")
local ticks = 0
local function Tick() ticks = ticks + 1 end
local function Count(fn)
    ticks = 0
    debug.sethook(Tick, "", 100)
    fn()
    debug.sethook()
    return ticks / 10
end
local state = M.CopyWindow.State()
-- The window and its pictures run OnShow and OnHide as the client does (created shown; the world fires them only for
-- frames it is told to).
local CreatePanel, CreatePicture = M.CreateMenuPopupPanel, M.FramePicture.Create
M.CreateMenuPopupPanel = function(...)
    local panel = CreatePanel(...)
    World.FireVisibilityScripts(panel)
    return panel
end
M.FramePicture.Create = function(...)
    local made = CreatePicture(...)
    World.FireVisibilityScripts(made)
    return made
end
local steps, worst = { Count(function() World.FireScript(ui.headerAction, "OnClick", "LeftButton") end) }, 0
local popup = assert(ui.copyPopup.GetPopup())
Check(popup:IsShown(), "the Copy… button did not open the window")
Check(state.tab == "from" and state.scope == "target", "the window did not open on Copy from… of Target")
Check(popup:IsEventRegistered("GLOBAL_MOUSE_DOWN") and popup:IsEventRegistered("PLAYER_REGEN_DISABLED"),
    "the first open does not listen for a click outside and combat")
local function Waiting() return state.timer ~= nil and state.timer.active end
while Waiting() do
    state.timer:Cancel()
    steps[#steps + 1] = Count(M.CopyWindow.Paint)
end
mw:RunTimers()
for i = 2, #steps do worst = math.max(worst, steps[i]) end
Check(#steps > 2, "the window counted everything in one frame")
-- Ceilings in thousands of VM instructions: the 2026-12-16 measurement (both flavors, worst 679k for the first frame,
-- 323k for a later one) plus about 20 %. The first frame also builds the window and its cards.
Check(steps[1] <= 820, string.format("the window's first frame cost %.1fk instructions", steps[1]))
Check(worst <= 390, string.format("one frame of counting cost %.1fk instructions", worst))
print(string.format("%s: window counted in %d frames, first %.1fk, worst later %.1fk instructions", flavor, #steps, steps[1], worst))
for _, card in ipairs(popup.cards) do
    if card:IsShown() then
        local count = Plan.Try(card.scope, "target", state.manual)
        local text = card.line:GetText()
        Check(text:find(count == 0 and "Nothing would change" or count == 1 and "1 change" or count .. " changes", 1, true) == 1,
            "card " .. card.scope .. " says " .. text .. ", the model counts " .. count)
        Check(card.picture.scope == card.scope, "card " .. card.scope .. " pictures " .. tostring(card.picture.scope))
    end
end
Check(popup.run:GetText() == "Copy from Player", "the run button says " .. tostring(popup.run:GetText()))
-- The ticked chips' counts add up to what the copy writes.
local function ChipSum()
    local sum = 0
    for _, button in ipairs(popup.chips) do
        if button:IsShown() and button.on then sum = sum + (tonumber(button.count:GetText():match("^%d+")) or 0) end
    end
    return sum
end
local fromCount = Plan.Try("player", "target", state.manual)
Check(ChipSum() == fromCount, "the chips of Copy from Player count " .. ChipSum() .. ", the copy " .. fromCount)
-- A ticked chip whose sizes wait for the size chip (Frame size; Size and layout between groups) says so.
local function Holding(src, dst, sizeChip)
    dst, sizeChip = dst or "target", sizeChip or "Frame size"
    local holding = 0
    for _, button in ipairs(popup.chips) do
        if button:IsShown() and button.on and not button.chip.size then
            local _, back = Plan.Share(src, dst, state.manual, button.chip, true)
            local text = button.count:GetText()
            local says = text:find("sizes with ", 1, true) ~= nil
            Check(says == ((back or 0) > 0) and (not says or text:find("sizes with " .. sizeChip, 1, true) ~= nil),
                src .. ": " .. button.chip.id .. " holds back " .. tostring(back) .. " sizes, its chip says " .. text)
            if says then holding = holding + 1 end
        end
    end
    print(string.format("%s: %d chips of Copy from %s say their sizes go with %s", flavor, holding, src, sizeChip))
    return holding
end
Holding("player")
-- Also with parts that write the same values (both aura chips ticked, from a smaller frame).
M.CopyWindow.Pick("pet")
state.manual.auras, state.manual.aurastyle, state.shares = true, true, {}
M.CopyWindow.Paint()
while Waiting() do
    state.timer:Cancel()
    M.CopyWindow.Paint()
end
fromCount = Plan.Try("pet", "target", state.manual)
Check(ChipSum() == fromCount, "the chips of Copy from Pet count " .. ChipSum() .. ", the copy " .. fromCount)
-- From a smaller frame without Frame size the sizes stay: the chips that would write some say so.
Check(Holding("pet") > 0, "no chip of Copy from Pet says its sizes go with Frame size")
state.manual.auras, state.manual.aurastyle, state.shares = nil, nil, {}
M.CopyWindow.Pick("player")
-- Between groups the sizes wait for Size and layout, the size chip a group copy offers (Party like Raid; the bars chip
-- ticked, as between other sizes it writes nothing but the power height it holds).
do
    local party, raid = db[GF.GetConfigDBKey("party")], db[GF.GetConfigDBKey("raid")]
    local partyH, raidH = party.powerHeight, raid.powerHeight
    party.powerHeight, raid.powerHeight = 4, 9
    M.CopyWindow.Toggle(state.anchor, state.ui, "party")
    state.manual.bars = true
    M.CopyWindow.Pick("raid")
    while Waiting() do
        state.timer:Cancel()
        M.CopyWindow.Paint()
    end
    Check(Holding("raid", "party", "Size and layout") > 0, "no chip of Party like Raid says its sizes go with Size and layout")
    party.powerHeight, raid.powerHeight = partyH, raidH
    M.CopyWindow.Toggle(state.anchor, state.ui, "target")
    while Waiting() do
        state.timer:Cancel()
        M.CopyWindow.Paint()
    end
end
-- A card shows its dot or its tick box, never a tick of the other; the dot is round.
local function Visible(region)
    while region do
        if not region:IsShown() then return false end
        region = region:GetParent()
    end
    return true
end
local function CheckMarks(tab)
    for _, card in ipairs(popup.cards) do
        if card:IsShown() then
            local shown, hidden = card.dot, card.mark
            if tab == "to" then shown, hidden = card.mark, card.dot end
            Check(Visible(shown) and not Visible(hidden.tick), tab .. ": card " .. card.scope .. " shows a stale mark")
        end
    end
end
CheckMarks("from")
-- A card's picture draws its texts over the window, which sits high in its strata (the client puts a child one level
-- over its parent; the world leaves that to the test).
for _, card in ipairs(popup.cards) do
    local scene = card:IsShown() and not Plan.IsGroup(card.scope) and card.picture.root.units[card.scope]
    local text = scene and (scene:Frame().nameText or scene:Frame().hpText)
    if text then
        local over = popup:GetFrameLevel() + 3
        card.picture.body:SetFrameLevel(over)
        card.picture:Paint(card.scope)
        local level = text:GetParent():GetFrameLevel()
        Check(text:IsShown() and text:GetText() ~= "" and level > over, string.format(
            "card %s draws its text at level %d under its picture's %d", card.scope, level, over))
    end
end
Check(popup.cards[1].dot.rim:GetTexture():find("circle", 1, true), "the choice dot is not round")
M.CopyWindow.SetTab("to")
M.CopyWindow.Pick("player")
M.CopyWindow.Pick("pet")
mw:RunTimers()
CheckMarks("to")
Check(popup.run:GetText() == "Copy to 2 frames", "the Copy to button says " .. tostring(popup.run:GetText()))
saved = Snapshot()
World.FireScript(popup.run, "OnClick", "LeftButton")
mw:RunTimers()
Check(not popup:IsShown(), "the window stayed open after the copy")
Check(M.historyUndo[#M.historyUndo].label == "Copy Target to 2 frames", "the copy's undo step is " .. M.historyUndo[#M.historyUndo].label)
Check(Plan.Changes(saved) > 0, "Copy to 2 frames changed nothing")
CheckFixed(saved, "player", "window copy")
CheckFixed(saved, "pet", "window copy")
M.Undo()
mw:RunTimers()

local function Reopen()
    if not popup:IsShown() then World.FireScript(ui.headerAction, "OnClick", "LeftButton") end
    Check(popup:IsShown(), "the window did not reopen")
end
local function Settle()
    for _ = 1, 400 do
        if not Waiting() then return end
        mw:RunTimers()
    end
end
local function Same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for key, value in pairs(a) do if not Same(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

-- The menu's quiesce cancels the counting task: the next open counts to the end.
Reopen()
Check(Waiting(), "the window counted everything in its first frame")
M.MenuRuntime:CancelPendingTasks("test")
popup:Hide()
Reopen()
Settle()
for _, card in ipairs(popup.cards) do
    Check(not card:IsShown() or card.line:GetText() ~= "Counting…", "card " .. tostring(card.scope) .. " counts forever after a quiesce")
end

-- Copy to… and back: the Result pictures paint again and the Copy to… section heads go.
M.CopyWindow.SetTab("to")
Settle()
M.CopyWindow.SetTab("from")
Settle()
Check(popup.now.root:IsActive() and popup.after.root:IsActive(), "the Result pictures stay blank after Copy to… and back")
for _, head in ipairs(popup.heads) do
    Check(not head:IsShown() and not head.rest:IsShown(), "a Copy to… heading stays over the Copy from… cards")
end
-- A recycled card never shows another frame's picture, also in the first frame after a tab switch with counts left.
local function PicturesMatch(what)
    for _, card in ipairs(popup.cards) do
        Check(not card:IsShown() or not card.picture:IsShown() or card.picture.scope == card.scope,
            what .. ": the " .. tostring(card.scope) .. " card shows " .. tostring(card.picture.scope))
    end
end
-- Pet as large as Target: Copy to… then lists it among the same size first, so the cards change frames.
local petConf = M.UnitPage.EnsureUnitDB("pet")
local petSize = { petConf.width, petConf.height }
petConf.width, petConf.height = M.FramePicture.Size("target"), select(3, M.FramePicture.Size("target"))
Plan.Begin()
M.CopyWindow.SetTab("to")
PicturesMatch("Copy to…")
M.CopyWindow.Pick("player")
state.manual.texts = false
M.CopyWindow.SetTab("from")
PicturesMatch("Copy from… after unticking Texts")
Settle()
PicturesMatch("Copy from… counted")
for _, card in ipairs(popup.cards) do
    Check(not card:IsShown() or card.picture:IsShown(), "the " .. tostring(card.scope) .. " card's picture stays hidden")
end
state.manual.texts = nil
petConf.width, petConf.height = petSize[1], petSize[2]

-- All frames while counting: the button stays off until every picked frame is counted, and the copy takes exactly the
-- frames the button names. Counting keeps no private profile it does not paint; closing lets go of all of them.
local alive, NewTrial = setmetatable({}, { __mode = "k" }), Plan.NewTrial
Plan.NewTrial = function()
    local trial = NewTrial()
    alive[trial] = true
    return trial
end
popup:Hide()
Reopen()
M.CopyWindow.SetTab("to")
M.CopyWindow.PickAll()
Check(Waiting(), "All frames counted everything in one frame")
Check(not popup.run._msuf2DesiredEnabled, "the Copy to button is on while frames are still being counted")
saved = Snapshot()
M.CopyWindow.Run()
Check(Plan.Changes(saved) == 0, "a copy ran while frames were still being counted")
-- Each frame of counting all frames stays under the counting ceiling, and a repaint of what is counted is cheap (the
-- 2026-12-16 measurement, 54k Mainline and 48k Forever, plus about 20 %).
local passes, worstAll, totalAll = 0, 0, 0
while Waiting() do
    state.timer:Cancel()
    passes = passes + 1
    local c = Count(M.CopyWindow.Paint)
    worstAll, totalAll = math.max(worstAll, c), totalAll + c
end
local repaint = Count(M.CopyWindow.Paint)
print(string.format("%s: All frames counted in %d frames, %.0fk in all, worst %.1fk, a counted repaint %.1fk instructions",
    flavor, passes, totalAll, worstAll, repaint))
Check(worstAll <= 390, string.format("one frame of counting all frames cost %.1fk instructions", worstAll))
Check(repaint <= 65,string.format("a counted All frames repaint cost %.1fk instructions", repaint))
collectgarbage("collect")
local kept = 0
for _ in pairs(alive) do kept = kept + 1 end
Check(kept <= 1, "the open window keeps " .. kept .. " private profiles")
local label = popup.run:GetText()
local named = tonumber(label:match("^Copy to (%d+) frames$") or "") or (label:find("^Copy to ") and 1 or 0)
Check(named > 0 and popup.run._msuf2DesiredEnabled, "All frames would copy nothing: " .. label)
M.CopyWindow.Run()
mw:RunTimers()
local changed = 0
for _, scope in ipairs(frames) do
    if scope ~= "target" and not Same(Conf(saved, scope), Conf(M.EnsureDB(), scope)) then changed = changed + 1 end
end
Check(changed == named, label .. " changed " .. changed .. " frames")
M.Undo()
mw:RunTimers()
Reopen()
popup:Hide()
collectgarbage("collect")
Check(next(alive) == nil, "the closed window keeps private profiles")
Plan.NewTrial = NewTrial
-- Both aura chips ticked for all frames: every other chip's share then runs the aura copy too, still one a frame.
Reopen()
M.CopyWindow.SetTab("to")
state.manual.auras, state.manual.aurastyle = true, true
local worstAura = Count(M.CopyWindow.PickAll)
while Waiting() do
    state.timer:Cancel()
    worstAura = math.max(worstAura, Count(M.CopyWindow.Paint))
end
print(string.format("%s: All frames with both aura chips, worst frame %.1fk instructions", flavor, worstAura))
Check(worstAura <= 390, string.format("one frame of counting all frames with both aura chips cost %.1fk instructions", worstAura))
popup:Hide()

-- The window opens at the menu's scale.
local menuScale = M.frame:GetScale()
M.frame:SetScale(0.69)
Reopen()
Check(math.abs(popup:GetEffectiveScale() - M.frame:GetEffectiveScale()) < 0.001, string.format(
    "the window's scale is %.3f, the menu's %.3f", popup:GetEffectiveScale(), M.frame:GetEffectiveScale()))
local solid = popup._msuf2SolidFill
Check(solid and solid:IsShown() and solid.colorTexture and solid.colorTexture[4] == 1, "the window is see-through")
popup:Hide()
M.frame:SetScale(menuScale)

-- A frame of the same size that has no castbar says so on its card.
local UP = M.UnitPage
local bare
for _, scope in ipairs(frames) do
    if not Plan.IsGroup(scope) and scope ~= "target" and not UP.CASTBAR_FIELDS[scope] then bare = bare or scope end
end
if UP.CASTBAR_FIELDS.target and bare then
    local base = Snapshot()
    local w, _, h = M.FramePicture.Size("target")
    local conf = UP.EnsureUnitDB(bare)
    conf.width, conf.height = w, h
    Reopen()
    M.CopyWindow.SetTab("to")
    Settle()
    Check(Plan.SizeClass("target", bare) == "same", bare .. " did not get Target's size")
    local said
    for _, card in ipairs(popup.cards) do
        if card:IsShown() and card.scope == bare then said = card.line:GetText() end
    end
    Check(said and said:find("Has no castbar", 1, true), bare .. "'s card says " .. tostring(said))
    print(string.format("%s: same-size %s card says %q", flavor, bare, said))
    popup:Hide()
    Restore(base)
end
Reopen()
World.FireScript(popup, "OnKeyDown", "ESCAPE")
Check(not popup:IsShown(), "Escape did not close the window")
Reopen()
local inside, anchorOver = popup.IsMouseOver, ui.headerAction.IsMouseOver
popup.IsMouseOver = function() return false end
ui.headerAction.IsMouseOver = function() return false end
World.FireScript(popup, "OnEvent", "GLOBAL_MOUSE_DOWN")
popup.IsMouseOver, ui.headerAction.IsMouseOver = inside, anchorOver
Check(not popup:IsShown(), "a click outside did not close the window")
Reopen()
World.FireScript(popup, "OnEvent", "PLAYER_REGEN_DISABLED")
Check(not popup:IsShown(), "combat start did not close the window")
Reopen()
ui:SetScope("player")
mw:RunTimers()
Check(not popup:IsShown(), "a scope change did not close the window")
Reopen()
-- A page change hides the editor and with it the Copy… button (the world does not pass a parent's hide down).
World.FireScript(ui.headerAction, "OnHide")
Check(not popup:IsShown(), "a page change did not close the window")
-- The world has no Blizzard_AuraContainer (a fixture limit the aura copy reports); nothing else may be reported.
for _, message in ipairs(mw.world.reported) do
    Check(message == "MSUF Auras3: Blizzard_AuraContainer is not loaded: MISSING", "reported: " .. message)
end
print(string.format("menu_copy_window_smoke %s passed (%d checks)", flavor, checks))
