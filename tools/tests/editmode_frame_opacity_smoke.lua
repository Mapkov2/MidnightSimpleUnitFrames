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

local function NextFrame()
    h:RunTimers()
    local driver = h.core.Scheduler.frame
    local update = driver:GetScript("OnUpdate")
    if update then update(driver, 1 / 60) end
end
-- A castbar stays on the screen when the load condition hides its frame: no fade of the unit it had then. Vanilla has no focus.
h:EnterCombat()
for _, unit in ipairs(flavor == "Vanilla" and { "target" } or { "target", "focus" }) do
    local frame, bar = UF.frames[unit], assert(h.core.Castbars.Frames.Get(unit), "the fixture has no castbar for " .. unit)
    local function Flip(shown)
        h.RunSecure(shown and frame.Show or frame.Hide, frame)
        frame:GetScript(shown and "OnShow" or "OnHide")(frame)
        NextFrame()
    end
    local function Retarget(isFar)
        far[unit] = isFar
        h:Event(unit == "target" and "PLAYER_TARGET_CHANGED" or "PLAYER_FOCUS_CHANGED")
        h.core.PublicGlobals.MSUF_UF_ApplyCastbarRangeAlpha(unit, nil, true)
        NextFrame()
    end
    local function Seen(moment, wanted)
        local seen = bar:GetAlpha()
        assert(seen == wanted, ("%s: the %s castbar is at %s, not %s"):format(moment, unit, seen, wanted))
    end
    for _, isFar in ipairs({ true, false }) do
        local first = isFar and "far" or "near"
        Retarget(isFar)
        Seen("frame shown, " .. first, isFar and OUT or 1)
        Flip(false)
        Seen("frame hidden while " .. first, 1)
        Retarget(false)
        Seen("frame hidden while " .. first .. ", next unit near", 1)
        far[unit] = true
        Flip(true)
        Seen("frame back, unit far", OUT)
        assert(frame:GetAlpha() == OUT, "the " .. unit .. " frame came back without its fade")
        Retarget(false)
        Seen("frame back, unit near", 1)
    end
    -- The range the client keeps to itself is painted by the client; hiding drops it as well.
    assert(UF.ApplyRangeBoolean(frame, false, true))
    Seen("protected range, frame shown", OUT)
    local cfg = assert(frame._msufAlphaRuntimeCfg or frame.MSUFSpec.alpha)
    local saved = cfg.hpAlpha
    cfg.hpAlpha = .63
    assert(UF.ApplyRangeBoolean(frame, true, true))
    assert(frame._msufAlphaLastHP == .63, "a range-only repaint ignored an in-place fill change")
    cfg.hpAlpha = saved
    assert(UF.ApplyRangeBoolean(frame, false, true))
    Seen("protected range after changing fill", OUT)
    Flip(false)
    Seen("protected range, frame hidden", 1)
    Flip(true)
end
h:LeaveCombat()
NextFrame()

-- A range poll that falls due in the frame of the hide, before the driver has dropped the unit, leaves the castbar alone.
h:EnterCombat()
for _, unit in ipairs(flavor == "Vanilla" and { "target" } or { "target", "focus" }) do
    local frame, bar = UF.frames[unit], h.core.Castbars.Frames.Get(unit)
    Walk(true, true)
    assert(h.core.Scheduler.IsScheduled("MSUF_UF_RangeFade_Poll") and bar:GetAlpha() == OUT, "no poll samples the far " .. unit)
    h.widgets:AdvanceTime(0.745)
    h.RunSecure(frame.Hide, frame)
    frame:GetScript("OnHide")(frame)
    h.widgets:AdvanceTime(0.01)
    h.widgets:RunTimers(#h.widgets.timers)
    assert(bar:GetAlpha() == 1, "a late poll faded the castbar of the hidden " .. unit .. " frame")
    NextFrame()
    h.RunSecure(frame.Show, frame)
    frame:GetScript("OnShow")(frame)
    NextFrame()
    assert(bar:GetAlpha() == OUT, "the " .. unit .. " castbar came back without its fade")
end
Walk()
h:LeaveCombat()
NextFrame()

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
-- A new shield or heal absorb colour keeps the opacity of its bar, also while "Health only" fades it by range.
-- A frame that keeps these bars visible has them opaque. The second unit has no opacity of its own: only the range writes its bars.
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
-- After SetAlphaFromBoolean, 12.2 answers GetAlpha with a secret that has no Color capability, and SetAlpha refuses that one.
local function Protect(fill, methods)
    local restricted = Secrets.New("number")
    fill.sends = 0
    function fill.GetAlpha() return restricted end
    function fill:SetAlpha(value)
        assert(not Secrets.IsSecret(value), "SetAlpha received a secret without the Color capability")
        self.last = "number"
        return methods.SetAlpha(self, value)
    end
    function fill:SetAlphaFromBoolean(value, yes, no)
        methods.SetAlphaFromBoolean(self, value, yes, no)
        self.sends, self.last, self.value, self.yes, self.no = self.sends + 1, "range", value, yes, no
    end
end
local function Release(fill) fill.GetAlpha, fill.SetAlpha, fill.SetAlphaFromBoolean = nil, nil, nil end

local general, PREDICTION = db.general, { "absorbBar", "healAbsorbBar" }
for _, scope in ipairs({ general, db.player, db.target, db[second] }) do
    scope.enableAbsorbBar, scope.absorbTextMode, scope.healAbsorbEnabled = true, 2, true
end
db.target.alphaExcludePredictionBars, db.player.alphaExcludePredictionBars = false, true
local function RecolourPrediction(moment, blue, targetFill, secondFill)
    general.absorbBarColorR, general.absorbBarColorG, general.absorbBarColorB = 0, 0, blue
    general.healAbsorbBarColorR, general.healAbsorbBarColorG, general.healAbsorbBarColorB = blue, 0, 0
    local before = colours
    UF.RefreshColors()
    assert(colours > before, moment .. ": the fixture painted no colour")
    for unit, fill in pairs({ target = targetFill, player = 1, [second] = secondFill or 1 }) do
        for _, key in ipairs(PREDICTION) do
            local bar = assert(UF.frames[unit][key], "the fixture has no " .. key .. " on " .. unit)
            local seen = h.widgets.Methods.GetAlpha(bar:GetStatusBarTexture())
            assert(bar.color[key == "absorbBar" and 3 or 1] == blue, moment .. ": " .. unit .. " " .. key .. " kept its old colour")
            assert(math.abs(seen - fill) < 1e-6, ("%s: the %s %s is at %d %% opacity, not %d %%"):format(moment, unit, key, seen * 100, fill * 100))
        end
    end
end
UF.Config.dirty = true
UF.Config.Refresh()
UF.Apply()
h:RunTimers()
RecolourPrediction("new prediction colours", 0.9, FILL)
local fill = target.absorbBar:GetStatusBarTexture()
function fill.SetAlpha() error("the same colours wrote the shield's opacity again") end
RecolourPrediction("the same colours again", 0.9, FILL)
fill.SetAlpha = nil
local ranged = UF.frames[second]
db.target.rangeFadeLayerMode, db[second].rangeFadeLayerMode = "health", "health"
UF.Config.Refresh()
UF.Apply("target")
UF.Apply(second)
h:RunTimers()
assert(not ranged._msufActiveElements.Alpha, "the fixture gave the " .. second .. " an opacity of its own")
UF.ApplyRangeModifier(target, OUT)
UF.ApplyRangeModifier(ranged, OUT)
RecolourPrediction("new prediction colours out of range", 0.6, FILL * OUT, OUT)
if UF.ApplyRangeBoolean(target, false, true) and UF.ApplyRangeBoolean(ranged, false, true) then
    local fills = {}
    for _, frame in ipairs({ target, ranged }) do
        for _, key in ipairs(PREDICTION) do
            fills[#fills + 1] = frame[key]:GetStatusBarTexture()
            Protect(fills[#fills], h.widgets.Methods)
        end
    end
    for pass, moment in ipairs({ "new prediction colours", "the same colours" }) do
        RecolourPrediction(moment .. ", the range is protected", 0.5, FILL * OUT, OUT)
        for _, fill in ipairs(fills) do
            assert(fill.sends == 1, ("%s: %d range writes on one fill"):format(moment, fill.sends))
            if pass == 2 then Release(fill) end
        end
    end
end
UF.ApplyRangeModifier(target, 1)
UF.ApplyRangeModifier(ranged, 1)
RecolourPrediction("new prediction colours in range", 0.3, FILL)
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
-- A loss band created while already distant also needs the current HP range multiplier.
for _, native in ipairs({ true, false }) do
    local near = true
    local world = Harness.New(root, flavor, { beforeBoot = function(w)
        MenuWorld.InstallNativeUnitInputs(w.world)
        w.env.MAX_BOSS_FRAMES = 5
        w.env.issecretvalue = Secrets.IsSecret
        w.env.UnitIsVisible = function() return true end
        w.env.UnitIsConnected = function() return true end
        w.env.UnitPhaseReason = function() return nil end
        w.env.UnitInRange = function(unit) return unit ~= "party1" or near, true end
        w.widgets.Methods.SetAlphaFromBoolean = native and h.widgets.Methods.SetAlphaFromBoolean or nil
        w.widgets.Methods.SetStatusBarColor = h.widgets.Methods.SetStatusBarColor
    end })
    local group = world.GF
    group.EnsureDB()
    local cfg = group.GetConf("party")
    cfg.enabled, cfg.rangeFadeEnabled, cfg.rangeFadeLayerMode, cfg.rangeFadeAlpha = true, true, "health", OUT
    cfg.targetIndicator, cfg.healthFadeEnabled = true, false
    local colors = world.UF.Config.GetDB().general
    for _, scope in ipairs({ colors, cfg }) do scope.enableAbsorbBar, scope.absorbTextMode, scope.healAbsorbEnabled = true, 2, true end
    group.InvalidateConfCache()
    group.RefreshHeaderLayout()
    world:SetRoster({ "player", "party1" })
    world:Event("GROUP_ROSTER_UPDATE")
    world:RunDeferred()
    local member = assert(group.FrameForUnit("party1"))
    assert(member._msufActiveElements.GroupVisuals and member.MSUFSpec.group.runtimeOnRangeAlpha, "missing range callback")
    assert((member.hpBar.SetAlphaFromBoolean ~= nil) == native, "wrong HP setter capability")
    local function Move(value)
        near = value
        member:GetScript("OnEvent")(member, "UNIT_IN_RANGE_UPDATE", "party1", value)
        world:RunDeferred()
    end
    Move(false)
    assert(member.hpBar:GetAlpha() == OUT and member:GetAlpha() == 1, "HP-only range control")
    local function Enable(enabled)
        world.core.PublicGlobals.MSUF_SetAbsorbTextureTestMode(enabled, "gf_party", "tempMaxHealth")
        assert(world.UF.RefreshTempMaxHealth("gf_party", "MSUF2_TEMP_MAX_HEALTH_ENABLED"))
        world:RunDeferred()
    end
    assert(not member.tempMaxHealthBar, "expected a late-created loss bar")
    Enable(true)
    local loss = assert(member.tempMaxHealthBar)
    assert((loss.SetAlphaFromBoolean ~= nil) == native, "wrong loss setter capability")
    assert(loss:IsShown() and loss:GetValue() == 0.20, "missing loss sample")
    assert(member.hpBar:GetAlpha() == OUT and loss:GetAlpha() == OUT, "late loss band missed HP range")
    Move(true)
    assert(member.hpBar:GetAlpha() == 1 and loss:GetAlpha() == 1, "loss band stayed faded")
    Move(false)
    assert(member.hpBar:GetAlpha() == OUT and loss:GetAlpha() == OUT, "loss band missed HP range")
    if native then assert(member.healthBackgroundBar:GetAlpha() == OUT, "background missed HP range") end
    if not native then
        local stop = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Range/MSUF_UF_Group_RangeFade.lua", { strict = true })
        Move(Secrets.New("boolean"))
        local violations = stop()
        assert(#violations == 0, violations[1])
        assert(member._msufGFRangeHealthBoolSecret == true, "opaque sample did not reach HP range")
        assert(member.hpBar:GetAlpha() == 1 and loss:GetAlpha() == 1, "opaque range retained stale fade")
        Move(false)
        assert(member.hpBar:GetAlpha() == OUT and loss:GetAlpha() == OUT, "far after opaque range")
    end
    -- This member has no opacity of its own: only the range writes its prediction bars, and a new colour keeps that.
    local methods = world.widgets.Methods
    local function RecolourMember(moment, blue, expected)
        colors.absorbBarColorR, colors.absorbBarColorG, colors.absorbBarColorB = 0, 0, blue
        colors.healAbsorbBarColorR, colors.healAbsorbBarColorG, colors.healAbsorbBarColorB = blue, 0, 0
        group.RefreshColors("party")
        world:RunDeferred()
        for _, key in ipairs(PREDICTION) do
            local bar = assert(member[key], "the party member has no " .. key)
            assert(bar.color[key == "absorbBar" and 3 or 1] == blue, moment .. ": the member's " .. key .. " kept its old colour")
            local seen = methods.GetAlpha(bar:GetStatusBarTexture())
            assert(seen == expected, ("%s: the member's %s is at %s, not %s"):format(moment, key, seen, expected))
        end
    end
    assert(not member._msufActiveElements.Alpha, "the fixture gave the member an opacity of its own")
    RecolourMember("member out of range", 0.9, OUT)
    Move(true)
    RecolourMember("member in range", 0.8, 1)
    if native then
        local protected = Secrets.New("boolean")
        Move(protected)
        for _, key in ipairs(PREDICTION) do Protect(member[key]:GetStatusBarTexture(), methods) end
        for pass, moment in ipairs({ "new colours", "the same colours" }) do
            -- The stub reads any secret as in range; the client gets the boolean and both alphas.
            RecolourMember(moment .. ", protected member range", 0.7, 1)
            for _, key in ipairs(PREDICTION) do
                local fill = member[key]:GetStatusBarTexture()
                assert(fill.sends == 1 and fill.last == "range" and rawequal(fill.value, protected) and fill.yes == 1 and fill.no == OUT,
                    ("%s: the member's %s got %d range writes, the last one a %s"):format(moment, key, fill.sends, tostring(fill.last)))
                if pass == 2 then Release(fill) end
            end
        end
    else
        -- Without a boolean setter and without any group visual, the fade is a plain number.
        local VISUALS, saved = { "targetIndicator", "hlFocusEnabled", "deadBgEnabled", "debuffStripeEnabled", "nameBarEnabled" }, {}
        for _, key in ipairs(VISUALS) do saved[key] = cfg[key] end
        local function Indicator(enabled)
            for _, key in ipairs(VISUALS) do
                if enabled then cfg[key] = saved[key] else cfg[key] = false end
            end
            group.InvalidateConfCache()
            group.RefreshAll()
            world:RunDeferred()
        end
        Indicator(false)
        assert(not member._msufActiveElements.GroupVisuals, "the member still has group visuals")
        Move(false)
        assert(member._msufGFRangeHealthAlpha == OUT, "the member's range is no plain number")
        RecolourMember("member out of range by a number", 0.6, OUT)
        Indicator(true)
    end
    Move(false)
    local writes, setAlpha = 0, loss.SetAlpha
    function loss:SetAlpha(alpha)
        writes = writes + 1
        setAlpha(self, alpha)
    end
    local function Reactivate(value, expected)
        Enable(false)
        assert(not loss:IsShown() and not member._msufActiveElements.TempMaxHealth, "loss still enabled")
        writes = 0
        Move(value)
        assert(writes == 0 and member.hpBar:GetAlpha() == expected, "disabled loss painted")
        Enable(true)
        assert(member.tempMaxHealthBar == loss and loss:IsShown() and loss:GetAlpha() == expected, "stale reused loss")
    end
    Reactivate(true, 1)
    Reactivate(false, OUT)
    if not native then
        Reactivate(Secrets.New("boolean"), 1)
        Move(false)
        assert(member.hpBar:GetAlpha() == OUT and loss:GetAlpha() == OUT, "far after opaque reactivation")
    end
    cfg.rangeFadeLayerMode = "frame"
    group.InvalidateConfCache()
    group.RefreshAll()
    Move(false)
    assert(member:GetAlpha() == OUT and member.hpBar:GetAlpha() == 1 and loss:GetAlpha() == 1, "range reset")
    assert(member.hpBar:GetEffectiveAlpha() == OUT and loss:GetEffectiveAlpha() == OUT, "double range fade")
    Reactivate(true, 1)
    assert(member:GetAlpha() == 1 and loss:GetEffectiveAlpha() == 1, "frame range after reactivation")
    assert(#world.eventErrors == 0, world.eventErrors[1])
end

-- Prediction bars that were off at the login are made when they are switched on. While the unit is far they start with the
-- fade. The target keeps these bars out of its own opacity, the player does not and has no range.
do
    local function Off()
        return { enableAbsorbBar = false, absorbTextMode = 1, healAbsorbEnabled = false, healPredEnabled = false, overAbsorbOverlay = false }
    end
    local world = Harness.New(root, flavor, { beforeBoot = function(w)
        MenuWorld.InstallNativeUnitInputs(w.world)
        w.env.MAX_BOSS_FRAMES = 5
        w.env.issecretvalue = Secrets.IsSecret
        w.env.UnitIsVisible = function() return true end
        w.env.UnitIsConnected = function() return true end
        w.env.UnitPhaseReason = function() return nil end
        w.env.UnitInRange = function() return true, true end
        w.widgets.Methods.SetAlphaFromBoolean = h.widgets.Methods.SetAlphaFromBoolean
        w.widgets.Methods.SetStatusBarColor = h.widgets.Methods.SetStatusBarColor
        w.env.MSUF_DB = { general = Off(), player = Off(), target = Off(), [second] = Off() }
    end })
    local UF, db, methods = world.UF, world.UF.Config.GetDB(), world.widgets.Methods
    local scopes, UNITS = { db.general, db.player, db.target, db[second] }, { "player", "target", second }
    for _, scope in ipairs(scopes) do for key, value in pairs(Off()) do scope[key] = value end end
    for _, unit in ipairs({ "target", second }) do
        db[unit].enabled, db[unit].rangeFadeEnabled, db[unit].rangeFadeLayerMode, db[unit].rangeFadeAlpha = true, true, "health", OUT
    end
    db.target.hpBarAlpha, db.target.alphaExcludePredictionBars = FILL, true
    db.player.enabled, db.player.hpBarAlpha, db.player.alphaExcludePredictionBars = true, FILL, false
    UF.Config.dirty = true
    UF.Config.Refresh()
    assert(UF.Factory.SpawnAll(), "the second login spawned no frames")
    UF.Apply()
    world:RunTimers()
    local function Part(unit, key)
        local part = UF.frames[unit][key]
        -- The glow is a plain frame, the bars carry their opacity on the fill.
        if key == "_msufOverAbsorbFade" then return part end
        return part and part:GetStatusBarTexture()
    end
    local PARTS = { "absorbBar", "_msufOverAbsorbFade", "healAbsorbBar", "incomingHealBar" }
    local function Switch(...)
        for _, scope in ipairs(scopes) do
            for _, key in ipairs({ ... }) do scope[key] = true end
            scope.absorbTextMode = scope.enableAbsorbBar and 2 or 1
        end
        -- What the menu switch of one frame asks for, then a colour refresh, which leaves each frame's own opacity alone.
        world.core.History.RequestGeneralDomains("MSUF2_ABSORB_ENABLED", { preview = true, applyAll = false, bars = true, barsScope = second })
        world.core.ApplyService.Flush()
        UF.RefreshColors()
    end
    local function Made(range, ...)
        for _, key in ipairs({ ... }) do
            for unit, want in pairs({ player = FILL, target = OUT, [second] = OUT }) do
                local seen = methods.GetAlpha(assert(Part(unit, key), unit .. " got no " .. key))
                assert(math.abs(seen - want) < 1e-6,
                    ("%s: the %s %s made late is at %d %% opacity, not %d %%"):format(range, unit, key, seen * 100, want * 100))
            end
        end
    end
    -- The opacity writes on the parts that exist while change runs.
    local function Writes(change)
        local parts, writes = {}, 0
        for _, unit in ipairs(UNITS) do
            for _, key in ipairs(PARTS) do
                local part = Part(unit, key)
                if part then
                    parts[#parts + 1] = part
                    function part:SetAlpha(value) writes = writes + 1 return methods.SetAlpha(self, value) end
                end
            end
        end
        change()
        for _, part in ipairs(parts) do part.SetAlpha = nil end
        return writes, #parts
    end
    local function None(moment)
        for _, unit in ipairs(UNITS) do
            for _, key in ipairs(PARTS) do assert(not Part(unit, key), moment .. ": " .. unit .. " has a switched-off " .. key) end
        end
    end
    None("login")
    UF.ApplyRangeModifier(UF.frames.target, OUT)
    UF.ApplyRangeModifier(UF.frames[second], OUT)
    Switch()
    None("refresh while off")
    Switch("enableAbsorbBar", "overAbsorbOverlay")
    Made("far by a number", "absorbBar", "_msufOverAbsorbFade")
    for unit, want in pairs({ player = FILL, target = OUT, [second] = OUT }) do
        local stripes = UF.frames[unit].absorbBar._msufFillOverlay
        assert(math.abs(stripes:GetAlpha() - want) < 1e-6, "the late shield stripes on " .. unit .. " missed the fade")
    end
    local writes, parts = Writes(Switch)
    assert(writes == 0 and parts == 6, ("the same settings again: %d opacity writes on %d parts"):format(writes, parts))
    for _, unit in ipairs({ "target", second }) do assert(UF.ApplyRangeBoolean(UF.frames[unit], false, true)) end
    writes, parts = Writes(function() Switch("healAbsorbEnabled", "healPredEnabled") end)
    assert(writes == 0 and parts == 6, ("new bars: %d opacity writes on the %d parts beside them"):format(writes, parts))
    Made("far by the client's own answer", unpack(PARTS))
    writes, parts = Writes(Switch)
    assert(writes == 0 and parts == 12, ("the same settings once more: %d opacity writes on %d parts"):format(writes, parts))
    for _, unit in ipairs({ "target", second }) do UF.ApplyRangeModifier(UF.frames[unit], 1) end
    for _, unit in ipairs({ "target", second }) do
        for _, key in ipairs(PARTS) do assert(methods.GetAlpha(Part(unit, key)) == 1, unit .. " " .. key .. " stayed faded in range") end
    end
end

-- A shown target needs an immediate paint and a fresh spell/range sample after
-- registration. Only the range-dependent layers need that second sample.
if flavor == "Mainline" or flavor == "Forever" then
    local opaque = Secrets.New("boolean")
    local near, restricted, reads, writes = true, true, 0, 0
    local world = Harness.New(root, flavor, { beforeBoot = function(w)
        MenuWorld.InstallNativeUnitInputs(w.world)
        local env = w.env
        env.MAX_BOSS_FRAMES = 5
        env.issecretvalue = Secrets.IsSecret
        env.C_Spell.EnableSpellRangeCheck = function() end
        local exists = env.UnitExists
        env.UnitExists = function(unit) return unit == "target" or exists(unit) end
        env.UnitInRange = function(unit)
            if unit == "target" then
                reads = reads + 1
                if restricted then return opaque, true end
                return near, true
            end
            return true, true
        end
        function w.widgets.Methods:SetAlphaFromBoolean(flag, yes, no)
            if rawequal(flag, opaque) then flag = near end
            self:SetAlpha(flag and yes or no)
        end
    end })
    local uf = world.UF
    local cfg = uf.Config.GetDB().target
    cfg.enabled, cfg.rangeFadeEnabled, cfg.rangeFadeAlpha = true, true, OUT
    cfg.oocFadeEnabled, cfg.hpBarAlpha = false, FILL
    uf.Config.dirty = true
    uf.Config.Refresh()
    assert(uf.Factory.SpawnAll())
    uf.Apply("target")
    local driver = world.core.Scheduler.frame
    local function Tick()
        local update = driver:GetScript("OnUpdate")
        if update then world.RunInsecure(update, driver, 1 / 60) end
    end
    Tick()
    local frame = assert(uf.frames.target)
    MenuWorld.FireVisibilityScripts(frame)
    local label = assert(frame.nameText)
    local setAlpha = label.SetAlpha
    function label:SetAlpha(a)
        writes = writes + 1
        setAlpha(self, a)
    end
    local function Show(first, second)
        frame:Hide()
        Tick()
        near, reads, writes = first, 0, 0
        frame:Show()
        assert(reads > 0 and writes > 0 and frame:GetAlpha() == (first and 1 or OUT), "missing initial range paint")
        local before, initial = reads, writes
        near = second
        Tick()
        assert(reads > before and frame:GetAlpha() == (near and 1 or OUT), "skipped the fresh range sample")
        assert(writes == initial, "visibility flush repeated static alpha writes: " .. (writes - initial))
    end
    Show(true, false)
    Show(false, true)
    restricted = false
    Show(false, false)
    Show(false, true)
    Show(true, false)
    assert(#world.eventErrors == 0, world.eventErrors[1])
end

print("PASS " .. flavor .. ": frames are visible while Edit Mode is open and keep their own opacity outside it")
