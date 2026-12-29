-- Edit Mode shows every unit and group frame without its out-of-combat fade and with a visible health fill,
-- from the moment it opens; closing it, also by combat, brings each frame's own opacity back.
-- A new colour (another target, falling health, a member who leaves, the colour page) keeps the health fill's opacity.
-- Range fade and conditional texture layers rest while Edit Mode is open and follow the fight that closes it.
local root, flavor = assert(arg[1], "repository root required"):gsub("\\", "/"), arg[2] or "Mainline"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local FADE, FILL, EDIT_FILL = 0, 0.1, 0.35
local absent = { target = true, targettarget = true, focus = true, focustarget = true, pet = true, pettarget = true }
local classes, health, offline, colours, far = {}, 100, nil, 0, {}
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    MenuWorld.InstallNativeUnitInputs(h.world)
    local env, exists, guid = h.env, h.env.UnitExists, h.env.UnitGUID
    env.MAX_BOSS_FRAMES = 5
    env.GetCursorPosition = function() return 300, 400 end
    env.UnitExists = function(unit) return absent[unit] == false or not absent[unit] and exists(unit) end
    env.UnitGUID = function(unit) return unit == "target" and "Player-1-" .. (classes.target or "") or guid(unit) end
    env.UnitIsPlayer = function() return true end
    env.UnitClass = function(unit) local class = classes[unit] or "HUNTER" return class, class, 1 end
    env.UnitClassBase = function(unit) return classes[unit] or "HUNTER" end
    env.UnitHealth = function() return health end
    env.UnitHealthMax = function() return 100 end
    env.UnitHealthPercent = function() return health end
    env.UnitIsConnected = function(unit) return unit ~= offline end
    env.UnitCanAssist = function() return true end
    env.UnitInRange = function(unit) return not far[unit], true end
    -- A texture has one opacity: SetAlpha and the fourth colour value write the same one (FloatingChatFrame.lua reads the
    -- window opacity it wrote with SetAlpha back from GetVertexColor). A StatusBar's colour is its fill texture's.
    local M = h.widgets.Methods
    function M:SetStatusBarColor(r, g, b, a)
        self.color, colours = { r, g, b, a }, colours + 1
        self:GetStatusBarTexture():SetAlpha(a or 1)
    end
    function M:SetAlphaFromBoolean(value, yes, no) self:SetAlpha(value and yes or no) end
end })
local UF, GF = h.UF, h.GF
local db = UF.Config.GetDB()
for _, key in ipairs({ "player", "target", "pet" }) do
    local conf = db[key]
    conf.enabled, conf.oocFadeEnabled, conf.oocFadeAlpha, conf.hpBarAlpha = true, true, FADE, FILL
end
local party = GF.GetConf("party")
party.enabled, party.rangeFadeEnabled = true, false
party.oocFadeEnabled, party.oocFadeAlpha, party.hpBarAlpha = true, FADE, FILL
assert(UF.Factory.SpawnAll(), "unit frames did not spawn")
GF.RefreshAll()
h:SetRoster({ "player", "party1" })
h:Event("GROUP_ROSTER_UPDATE")
h:RunDeferred()

local function Check(moment, opacity, fill)
    for _, label in ipairs({ "player", "target", "pet", "party1" }) do
        local frame = assert(UF.frames[label] or GF.FrameForUnit(label), "the fixture has no frame for " .. label)
        local seen, health = frame:GetAlpha(), frame.hpBar:GetStatusBarTexture():GetAlpha()
        assert(seen == opacity, ("%s: the %s frame is at %d %% opacity, not %d %%"):format(moment, label, seen * 100, opacity * 100))
        assert(health == fill, ("%s: the %s health fill is at %d %% opacity, not %d %%"):format(moment, label, health * 100, fill * 100))
    end
end
local SetEditMode = h.core.PublicGlobals.MSUF_SetMSUFEditModeDirect
Check("out of combat", FADE, FILL)
SetEditMode(true, "player")
h:RunDeferred()
Check("in Edit Mode", 1, EDIT_FILL)
SetEditMode(false)
h:RunDeferred()
Check("after Edit Mode", FADE, FILL)
SetEditMode(true, "player")
h:RunDeferred()
Check("in Edit Mode again", 1, EDIT_FILL)
h:EnterCombat()
Check("when combat closed Edit Mode", 1, FILL)
h:LeaveCombat()
h:RunDeferred()
Check("after that fight", FADE, FILL)

-- No range event reports the second unit; Vanilla has no focus.
local OUT, player, second = 0.4, db.player, flavor == "Vanilla" and "targettarget" or "focus"
absent.target, absent[second] = false, false
for _, key in ipairs({ "target", second }) do
    db[key].enabled, db[key].rangeFadeEnabled, db[key].rangeFadeAlpha = true, true, OUT
end
for prefix, visibility in pairs({ texLayer = "OOC", texLayer2 = "COMBAT", texLayer3 = "ALWAYS" }) do
    player[prefix .. "Enabled"], player[prefix .. "Visibility"] = true, visibility
    player[prefix .. "SourceMode"], player[prefix .. "Texture"], player[prefix .. "Alpha"] = "SHAREDMEDIA", "", 1
end
player.texLayer2TargetOnly, player.texLayer3HealthCondition = true, "BELOW"
UF.Config.dirty = true
UF.Config.Refresh()
UF.Apply()
h:RunTimers()
h:Event("PLAYER_TARGET_CHANGED")
h:Event("PLAYER_FOCUS_CHANGED")
local function Walk(secondFar, targetFar)
    far[second], far.target = secondFar, targetFar
    h:Event("PLAYER_STARTED_MOVING")
end
local function Live(moment, secondAlpha, targetAlpha, outOfCombat, combatTarget, lowHealth)
    for unit, wanted in pairs({ [second] = secondAlpha, target = targetAlpha }) do
        local seen = UF.frames[unit]:GetAlpha()
        assert(seen == wanted, ("%s: the %s frame is at %s, not %s"):format(moment, unit, seen, wanted))
    end
    for slot, wanted in ipairs({ outOfCombat, combatTarget, lowHealth }) do
        local layer = UF.frames.player._msufTexLayers[slot]
        local shown = layer ~= nil and layer:IsShown() and layer:GetAlpha() > 0
        assert(shown == wanted, ("%s: texture layer %d is %s"):format(moment, slot, shown and "shown" or "hidden"))
    end
end
local function Fight(moment, edit)
    Walk(true)
    Live(moment .. ", before", OUT, FADE, true, false, false)
    if edit then
        SetEditMode(true, "player")
        edit(moment)
    end
    h:EnterCombat()
    Live(moment .. ", at the pull", OUT, 1, false, false, false)
    Walk(false, true)
    Live(moment .. ", in the fight", 1, OUT, false, false, false)
    h:Event("PLAYER_TARGET_CHANGED")
    Live(moment .. ", another target", 1, OUT, false, false, false)
    h:LeaveCombat()
    h:RunTimers()
    Walk()
    Live(moment .. ", after", 1, FADE, true, false, false)
end
Fight("Edit Mode closed")
local function Settle(moment)
    h:RunTimers()
    Live(moment .. ", in Edit Mode", 1, 1, true, true, true)
end
Fight("closed by combat", Settle)
Fight("a moved frame, closed by combat", function(moment)
    Settle(moment)
    UF.Apply(second) UF.Apply("target") UF.Apply("player")
    Live(moment .. ", edited", 1, 1, true, true, true)
end)
Fight("closed by combat in the moment it opens", function() end)

db.general.useClassColors, db.general.darkMode = true, false
local function Recolour(moment, unit, fill, change)
    local before = colours
    change()
    h:RunTimers()
    local frame = UF.frames[unit] or GF.FrameForUnit(unit)
    local seen = frame.hpBar:GetStatusBarTexture():GetAlpha()
    assert(colours > before, moment .. ": the fixture painted no colour")
    assert(math.abs(seen - fill) < 1e-6, ("%s: the %s health fill is at %d %% opacity, not %d %%"):format(moment, unit, seen * 100, fill * 100))
end
local function Mode(mode)
    db.general.barMode, party.gfBarMode = mode, nil
    UF.Config.dirty = true
    UF.Config.Refresh()
    UF.Apply("target")
    GF.InvalidateCompiledSpecs("party")
    GF.RefreshAll()
    h:RunTimers()
    health = 100
end
local function Pick(class) return function() classes.target = class h:Event("PLAYER_TARGET_CHANGED") end end
local function Fall() health = health - 30 h:Event("UNIT_HEALTH", "target") end
Mode("class")
Recolour("another target", "target", FILL, Pick("DRUID"))
Recolour("a member who leaves", "party1", FILL, function() offline = "party1" h:Event("UNIT_CONNECTION", "party1", false) end)
Recolour("a member who returns", "party1", FILL, function() offline = nil h:Event("UNIT_CONNECTION", "party1", true) end)
local target = UF.frames.target
target._msufAlphaRangeHealthLayer = true
if UF.ApplyRangeBoolean(target, false, true) then
    -- The range the client keeps to itself fades the bars alone here ("Health only").
    local out = FILL * target._msufRangeBooleanOutAlpha
    Recolour("another target out of range", "target", out, Pick("WARRIOR"))
    UF.ApplyRangeModifier(target, 1)
    Recolour("another target in range", "target", FILL, Pick("DRUID"))
end
Mode("gradient")
Recolour("falling health", "target", FILL, Fall)
Mode("dark")
Recolour("the colour page", "target", FILL, function() UF.elements.Health.RefreshColor("target") end)
-- The samples of the group preview carry the fill opacity too: the menu's own scene and the frames on the screen.
h.core.ExportPublic("MSUF2_GFPagePreviewActive", true)
local scene = GF.NewPreviewScene(h.env.CreateFrame("Frame", nil, h.env.UIParent))
scene:Activate()
local cell = scene:Group("party")
cell:Show(2, { immediate = true })
GF.ShowPreview("party", 2, { immediate = true })
for place, sample in pairs({ menu = cell:Frames()[1], screen = GF._previewFrames.party[1] }) do
    local seen = sample.hpBar:GetStatusBarTexture():GetAlpha()
    assert(seen == FILL, ("the %s sample's health fill is at %d %% opacity, not %d %%"):format(place, seen * 100, FILL * 100))
end
assert(#h.eventErrors == 0, h.eventErrors[1])
print("PASS " .. flavor .. ": frames are visible while Edit Mode is open and keep their own opacity outside it")
