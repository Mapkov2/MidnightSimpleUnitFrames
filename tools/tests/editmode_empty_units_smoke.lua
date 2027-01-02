-- The real EM2 entry, identity notifications and exit on an empty target.
local root, client = assert(arg[1]), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, client)
local env, core = world.env, world.core
local live = { player = true, boss3 = true, arena1 = true }
local secrets = assert(loadfile(root .. "/tools/tests/classpower_secrets.lua"))()
env.issecretvalue = secrets.IsSecret
env.MAX_BOSS_FRAMES = 5
env.TotemFrame = false
env.UnitClass = function(u) if live[u] then return "Hunter", "HUNTER", 3 end end
env.RAID_CLASS_COLORS = { HUNTER = { r = 0.67, g = 0.83, b = 0.45 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 },
    ROGUE = { r = 1, g = 0.96, b = 0.41 }, PRIEST = { r = 1, g = 1, b = 1 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 },
    DRUID = { r = 1, g = 0.49, b = 0.04 }, DEATHKNIGHT = { r = 0.77, g = 0.12, b = 0.23 } }
env.UnitExists = function(u) return live[u] end
-- 12.2 hides an opponent's name and level from addons in restricted content.
local restricted
-- Health and power are secret for every unit on Retail.
local secretValues
-- A unit without health and power, such as a corpse or a warrior without rage.
local drained
local function Value(amount, current)
    return function(u) if not live[u] or current and u == drained then return 0 end return secretValues and secrets.New("number") or amount end
end
env.UnitName = function(u) if live[u] then return restricted and secrets.New("string") or "Real" .. u end end
env.UnitIsConnected = env.UnitExists
env.UnitHealth, env.UnitHealthMax, env.UnitHealthPercent = Value(800, true), Value(1000), Value(80, true)
env.UnitPower, env.UnitPowerMax, env.UnitPowerPercent = Value(50, true), Value(100), Value(50, true)
env.UnitGetTotalAbsorbs, env.UnitHealthMissing = Value(40), Value(200)
local withoutResource
env.UnitHasPowerType = function(u) return live[u] == true and u ~= withoutResource end
local powerMax = env.UnitPowerMax
env.UnitPowerMax = function(u) return u == withoutResource and 0 or powerMax(u) end
env.UnitLevel = function(u) return live[u] and (restricted and secrets.New("number") or 60) or 0 end
env.AbbreviateLargeNumbers = tostring
env.AbbreviateNumbers = tostring
env.BreakUpLargeNumbers = tostring
-- A target the player meets last: it fights and is being resurrected.
local fighting
env.UnitAffectingCombat = function(u) return u == "target" and fighting == true end
env.UnitHasIncomingResurrection = env.UnitAffectingCombat
env.UnitIsPlayer = function(u) return env.UnitAffectingCombat(u) or u == "arena2" and live[u] == true end
env.C_Texture.GetAtlasInfo = function() if client == "Mainline" or client == "Forever" then return { width = 32, height = 32 } end end
env.C_PetInfo = { GetPetHappiness = function() return 3, 1.25, 0 end }
world:Boot()
local failure = world:FirstFailure()
assert(not failure, failure and failure.message)
local function Public(name) return core.PublicGlobals[name] or env[name] end
for _, unit in ipairs(core.UF.unitOrder) do env[core.UF.FrameName(unit)] = false end
Public("MSUF_InitProfiles")()
local db = env.MSUF_DB
local oldPlayerOocFade, oldPlayerOocAlpha = db.player.oocFadeEnabled, db.player.oocFadeAlpha
local oldPlayerHPAlpha = db.player.hpBarAlpha
local oldTargetHPAlpha = db.target.hpBarAlpha
db.player.oocFadeEnabled, db.player.oocFadeAlpha, db.player.hpBarAlpha = true, 0, 0
db.target.hpBarAlpha = 0
local units = { "player", "target", "pet", "pettarget", "focus", "targettarget", "focustarget", "boss1", "boss2", "boss3", "arena1", "arena2" }
for _, unit in ipairs(units) do
    if core.Client.SupportsUnit(unit) then
        local conf = db[unit:match("^boss") or unit:match("^arena") or unit]
        conf.enabled = true
        if unit == "targettarget" then conf.showName = false end
        if unit == "boss1" or unit == "arena2" then conf.hpBarAlpha = 0.6 end
    end
end
db.target.powerHideMissingResource = true
db.bars.barOutlineClassColor = true
db.arena.portraitMode, db.arena.portraitRender, db.arena.portraitShape = "LEFT", "2D", "SQUARE"
db.arena.portraitBorderStyle, db.arena.portraitBorderArt = "CLASS_COLOR", "FLAT"
db.target.combatStateIndicatorSymbol, db.target.incomingResIndicatorSymbol = "weapon_axes_crossed", "resurrection_ankh"
local CAST_FORMATS = { player = "ELAPSED_MAX", target = "MAX_CURRENT", focus = "ELAPSED", boss = "CURRENT_MAX", arena = "MAX_ELAPSED" }
for kind, field in pairs({ player = "castbarPlayerTimeFormat", target = "castbarTargetTimeFormat", focus = "castbarFocusTimeFormat",
    boss = "bossCastTimeFormat", arena = "arenaCastTimeFormat" }) do
    db.general[field] = CAST_FORMATS[kind]
end
local CAST_ICONS = { player = false, target = true, focus = true, boss = false, arena = true }
db.general.castbarPlayerShowIcon, db.general.showBossCastIcon = false, false
core.UF.Factory.SpawnAll()
assert(core.UF.frames.player:GetAlpha() == 0, "player was not faded before Edit Mode entry")
local playerHealthTexture = core.UF.frames.player.hpBar:GetStatusBarTexture()
assert(playerHealthTexture and playerHealthTexture:GetAlpha() == 0,
    "player HP alpha did not start at zero before Edit Mode entry")
local EM2 = Public("MSUF_EM2")
local function settle()
    local scheduler = core.Scheduler.frame
    for i = 1, 16 do
        world.widgets:RunTimers(600)
        local tick = scheduler:GetScript("OnUpdate")
        if not tick then return end
        tick(scheduler, 0.016)
    end
end
assert(EM2.State.Enter("player"))
settle()
assert(core.UF.frames.player:GetAlpha() == 1,
    "Edit Mode entry left the Player at its out-of-combat alpha without another setting apply")
assert(playerHealthTexture:GetAlpha() == 0.35,
    "Edit Mode entry did not raise the Player HP alpha to its 35 percent minimum without another setting apply")
local targetHealthTexture = core.UF.frames.target.hpBar:GetStatusBarTexture()
assert(targetHealthTexture and targetHealthTexture:GetAlpha() == 0.35,
    "Edit Mode entry did not raise the non-OOC Target HP alpha to its 35 percent minimum")
do
    local auras = core.MSUF_Auras3
    local defensive = auras.MenuModel.CustomContainer("player", 4, true)
    local enabled, portraitIcon, spellIDs = defensive.enabled, defensive.portraitIcon, defensive.spellIDs
    defensive.enabled, defensive.portraitIcon, defensive.spellIDs = true, true, "774"
    auras.BumpRuntimeConfig()
    core.UF.Config.RefreshUnit("player")
    local resolve, received = auras.ResolveUnitFrameConfig, {}
    auras.ResolveUnitFrameConfig = function(unit, spec)
        if unit == "player" or unit == "target" then received[unit] = spec end
        return resolve(unit, spec)
    end
    for _, unit in ipairs({ "player", "target" }) do
        if core.Client.SupportsUnit(unit) then auras.EditMode.RefreshUnit(unit) end
    end
    auras.ResolveUnitFrameConfig = resolve
    for _, unit in ipairs({ "player", "target" }) do
        if core.Client.SupportsUnit(unit) then
            local frame = core.UF.frames[unit]
            assert(received[unit] == frame.MSUFSpec, unit .. ": aura Edit Mode did not resolve with the runtime frame spec")
            local runtime = resolve(unit, frame.MSUFSpec)
            local portraitLane = runtime and runtime.lanes
                and (runtime.lanes.defensivePortrait or runtime.lanes.targetDotPortrait)
            local laneGroup = auras.EditMode.groups[unit] and auras.EditMode.groups[unit].custom4
            if unit == "player" then
                assert(portraitLane, "test fixture did not compile Player Defensive portrait placement")
            end
            if portraitLane then
                assert(not (laneGroup and laneGroup:IsShown()), unit .. ": portrait aura was also offered as a draggable normal lane")
            end
        end
    end
    defensive.enabled, defensive.portraitIcon, defensive.spellIDs = enabled, portraitIcon, spellIDs
    auras.BumpRuntimeConfig()
    core.UF.Config.RefreshUnit("player")
    auras.EditMode.RefreshUnit("player")
end

local function Fraction(bar)
    local _, top = bar:GetMinMaxValues()
    return bar:GetValue() / top
end
local function Sample(unit)
    local f = core.UF.frames[unit]
    local sample = core.UF.UnitScene.SAMPLES[unit]
    assert(f and f:IsShown() and f.hpBar:IsShown() and Fraction(f.hpBar) == sample.hp, unit .. ": empty health bar")
    assert(f.hpText:GetText():find(math.floor(100 * sample.hp + 0.5) .. "%", 1, true), unit .. ": " .. f.hpText:GetText())
    if f.MSUFSpec.power.enabled then
        assert(f.targetPowerBar:IsShown() and Fraction(f.targetPowerBar) == sample.power, unit .. ": empty resource")
    else
        assert(not f.targetPowerBar or not f.targetPowerBar:IsShown())
    end
    local caption = EM2.Movers.Get(unit)._label
    if f._msufTextRuntime.showName then
        assert(f.nameText:IsShown() and f.nameText:GetText() == core.Translate(EM2.HUDSelection.LABEL_BY_KEY[unit]), unit)
        assert(not caption:IsShown(), unit .. ": duplicate caption")
    else
        assert(caption:IsShown() and caption:GetPoint() ~= "CENTER", unit .. ": caption on top of health")
    end
end
local function Live(unit)
    local f = core.UF.frames[unit]
    assert(not f._msufPreviewAnimUnitRestore and not f._msufPreviewNameText, unit .. ": sample still owns live frame")
    assert(math.abs(Fraction(f.hpBar) - 0.8) < 0.001 and f.hpText:GetText():find("800 - 80%", 1, true), unit .. ": stale sample")
    if f.MSUFSpec.power.enabled then assert(Fraction(f.targetPowerBar) == 0.5, unit .. ": stale power") end
    if f._msufTextRuntime.showName then assert(f.nameText:GetText() == "Real" .. unit, unit .. ": stale name") end
end
-- A sample opponent wears its own class color on the portrait border and on a class colored outline.
local function ArenaTint(token)
    local f, want = core.UF.frames.arena2, assert(env.RAID_CLASS_COLORS[token], token)
    local edge = f.MSUFPortraitHolder.edges[1]
    local function Same(r, g, b) return r == want.r and g == want.g and b == want.b end
    return Same(edge._msufVertexR, edge._msufVertexG, edge._msufVertexB),
        Same(f._msufBorderNormalR, f._msufBorderNormalG, f._msufBorderNormalB)
end
for _, unit in ipairs(units) do
    if core.Client.SupportsUnit(unit) then
        if live[unit] then Live(unit)
        elseif unit == "arena2" then
            local f = core.UF.frames[unit]
            assert(f._msufArenaPreviewForced, "missing arena sample")
            local portrait, outline = ArenaTint(f._msufUnitState.classToken)
            assert(portrait, "the arena sample's portrait border missed its class color")
            assert(outline, "the arena sample's outline missed its class color")
        elseif unit:find("^boss") then
            local boss = core.UF.frames[unit]
            assert(boss.nameText:GetText() == core.Translate("Boss") .. " " .. unit:sub(-1), "long or ambiguous boss name")
        else Sample(unit) end
    end
end
for _, change in ipairs({ { "target", "PLAYER_TARGET_CHANGED" }, { "focus", "PLAYER_FOCUS_CHANGED" },
    { "pet", "UNIT_PET", "player" }, { "focustarget", "UNIT_TARGET", "focus" }, { "targettarget", "UNIT_TARGET", "target" } }) do
    local unit = change[1]
    if core.Client.SupportsUnit(unit) then
        live[unit] = true
        world:FireEvent(change[2], change[3])
        settle()
        Live(unit)
        live[unit] = nil
        world:FireEvent(change[2], change[3])
        settle()
        Sample(unit)
    end
end
-- "Hide when resource is missing" follows the boss that is there, also under the open preview: the pull only drops the
-- samples and reads no resource again. The sample that takes the place of such a boss has its bar.
if core.Client.SupportsUnit("boss1") then
    local boss = core.UF.frames.boss1
    local function HideMissing(hide)
        db.boss.powerHideMissingResource = hide
        core.UF.Config.Refresh()
        core.UF.ApplyBossPreviewState(true, "missing-resource")
        settle()
    end
    HideMissing(true)
    assert(boss.MSUFSpec.power.enabled and boss.targetPowerBar:IsShown(), "the boss sample shows no power bar")
    withoutResource, live.boss1 = "boss1", true
    world:FireEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    settle()
    assert(not boss.targetPowerBar:IsShown(), "a boss without a resource shows an empty power bar under the open preview")
    withoutResource, live.boss1 = nil, nil
    world:FireEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    settle()
    assert(boss.targetPowerBar:IsShown() and Fraction(boss.targetPowerBar) == 1, "the boss sample lost its power bar")
    HideMissing(false)
end
live.target = true
Public("MSUF_EM2_ReforcePreviewFrames")()
settle()
Live("target")
if core.Client.SupportsUnit("boss2") then
    local disabled = core.UF.frames.boss2
    disabled.MSUFSpec.enabled, disabled._msufDisabledByConfig = false, true
    disabled:Hide()
    Public("MSUF_EM2_ReforcePreviewFrames")()
    core.UF.ApplyBossPreviewState(true, "disabled-frame-regression")
    assert(not disabled:IsShown() and not disabled:IsMouseEnabled(),
        "disabled boss frame flashed or accepted mouse input in Edit Mode: shown=" .. tostring(disabled:IsShown()) .. ", mouse=" .. tostring(disabled:IsMouseEnabled()) .. ", forced=" .. tostring(disabled._msufBossPreviewForced))
    disabled.MSUFSpec.enabled, disabled._msufDisabledByConfig = true, nil
    core.UF.ApplyBossPreviewState(true, "disabled-frame-regression-restore")
end
do
    -- A profile variant holds the frames hidden while a preview opens and closes: they return clickable.
    local variants, instance = core.ProfileVariants, "none"
    env.IsInInstance = function() return instance ~= "none", instance end
    local function Zone(kind)
        instance = kind
        world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
        world:FireEvent("ZONE_CHANGED_NEW_AREA")
        settle()
    end
    for _, family in ipairs({ "boss", "arena" }) do
        if core.Client.SupportsUnit(family .. "1") then
            EM2.State.Exit("save")
            settle()
            assert(variants.Replace(db, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
                patch = { { path = { family, "enabled" }, value = false } } } } }))
            local frame = core.UF.frames[family .. "2"]
            Zone("raid")
            assert(frame._msufVariantOff == true, client .. ": the variant did not switch " .. family .. " off")
            assert(EM2.State.Enter("player"))
            settle()
            EM2.State.Exit("save")
            settle()
            Zone("none")
            assert(frame.MSUFSpec.enabled ~= false and frame:IsMouseEnabled(),
                client .. ": " .. family .. " came back from a profile variant without its mouse")
            assert(variants.Replace(db, { version = 1, entries = {} }))
            assert(EM2.State.Enter("player"))
            settle()
        end
    end
end
local animation = core.PreviewAnimation
do
    local a3, settings = core.MSUF_Auras3, db.auras3
    local savedFocus = settings.showFocus
    settings.showFocus = true
    a3.BumpRuntimeConfig()
    local button, clock
    for _, f in ipairs(world.widgets.frames) do
        local label = f._label
        if type(label) == "table" and label.GetText and label:GetText() == "Auras" and f:IsVisible() then
            button = f
        end
    end
    local function Toggle()
        button:GetScript("OnClick")(button, "LeftButton")
    end
    local function Frames(count)
        local scheduler = core.Scheduler.frame
        for i = 1, count do
            world.widgets:AdvanceTime(1 / 60)
            local pending = #world.widgets.timers
            if pending > 0 then world.widgets:RunTimers(pending) end
            local tick = scheduler:GetScript("OnUpdate")
            if tick then tick(scheduler, 1 / 60) end
            if clock and clock:IsShown() then clock:GetScript("OnUpdate")(clock, 1 / 60) end
        end
    end
    local function Check(shown)
        assert(settings.shared.showInEditMode == shown)
        for _, unit in ipairs({ "target", "focus", "boss1", "arena1" }) do
            if core.Client.SupportsUnit(unit) then
                local groups = a3.EditMode.groups[unit]
                assert((groups and groups.buff and groups.buff:IsShown() or false) == shown,
                    unit .. ": aura preview ignored the HUD toggle")
            end
        end
    end
    assert(button and settings.shared.showInEditMode and not animation.IsEnabled())
    Toggle()
    Frames(30)
    Check(false)
    Toggle()
    Frames(30)
    Check(true)
    assert(animation.SetEnabled(true, "edit_mode"))
    for _, f in ipairs(world.widgets.frames) do
        if f.frameName == "MSUF_PreviewAnimationDriver" then clock = f end
    end
    assert(clock and clock:IsShown())
    Frames(30)
    Toggle()
    Frames(30)
    Check(false)
    Toggle()
    Frames(30)
    Check(true)
    local unit = core.Client.SupportsUnit("arena1") and "arena1" or "target"
    local icon = a3.EditMode.groups[unit].buff._icons[1]
    local width = icon.Swipe:GetWidth()
    Frames(30)
    assert(animation.IsEnabled() and icon.Swipe:GetWidth() ~= width, unit .. ": Motion left the aura swipe frozen")
    local scope = unit == "arena1" and "arena" or unit
    local function MenuTick()
        local before = icon.Swipe:GetWidth()
        assert(not a3.RefreshEditPreviewAnimation(scope, 0.1), "Menu2 repainted native Motion samples")
        assert(icon.Swipe:GetWidth() == before, "Menu2 rewound the shared swipe")
    end
    MenuTick()
    Frames(3)
    MenuTick()
    Frames(3)
    assert(animation.SetEnabled(false))
    settle()
    local staticWidth = icon.Swipe:GetWidth()
    assert(a3.RefreshEditPreviewAnimation(scope, 0.1), "Menu2 did not regain the shared samples")
    local writes = 0
    local function CountWrite(region, method)
        local fn, calls = region[method], 0
        region[method] = function(...)
            calls = calls + 1
            writes = writes + 1
            return fn(...)
        end
        return function()
            region[method] = fn
            return calls
        end
    end
    local restoreAnchor = CountWrite(icon.Swipe, "ClearAllPoints")
    local restoreWidth = CountWrite(icon.Swipe, "SetWidth")
    local restoreText = CountWrite(icon.CooldownText, "SetText")
    assert(a3.RefreshEditPreviewAnimation(scope, 0.1))
    restoreAnchor()
    restoreWidth()
    restoreText()
    assert(writes == 0, "unchanged animation sample rewrote its swipe or text")
    local initial = icon.Swipe:GetWidth()
    assert(a3.RefreshEditPreviewAnimation(scope, 2) and icon.Swipe:GetWidth() ~= initial,
        "Menu2 did not advance after Motion stopped")
    a3.RefreshEditPreview(scope)
    assert(icon.Swipe:GetWidth() == staticWidth, "Menu2 stop left a moving swipe")
    a3.RefreshEditPreview()
    assert(a3.RefreshEditPreviewAnimation(scope, 0.1))
    local movingWidth = icon.Swipe:GetWidth()
    assert(movingWidth ~= staticWidth)
    settle()
    assert(icon.Swipe:GetWidth() == movingWidth, "deferred refresh rewound the Menu2 swipe")
    a3.RefreshEditPreview()
    assert(a3.RefreshEditPreviewAnimation(scope, 0.1))
    a3.RefreshEditPreview(scope)
    settle()
    assert(icon.Swipe:GetWidth() == staticWidth, "deferred refresh revived a stopped Menu2 sample")

    local barUnit = core.Client.SupportsUnit("focus") and "focus" or "target"
    local model = a3.MenuModel
    do
        local keys = { "buffDurationBarDisplay", "buffShowDurationBar", "buffDurationBarPosition", "buffShowCooldownSwipe" }
        local saved = {}
        for _, key in ipairs(keys) do saved[key] = model.ReadValue(barUnit, key) end
        model.WriteValue(barUnit, keys[1], "OVERLAY")
        model.WriteValue(barUnit, keys[2], true)
        model.WriteValue(barUnit, keys[3], "BOTTOM")
        model.WriteValue(barUnit, keys[4], true)
        a3.BumpRuntimeConfig()
        a3.RefreshEditPreview(barUnit)
        local sample = a3.EditMode.groups[barUnit].buff._icons[1]
        local swipe, strip = sample.Swipe, sample.DurationBar
        assert(swipe:IsShown() and strip:IsShown() and strip:GetNumPoints() == 2, "missing static overlay")
        assert(animation.SetEnabled(true, "edit_mode"))
        Frames(30)
        assert(strip:GetNumPoints() == 1 and strip:GetPoint() == "BOTTOMLEFT")
        local oldSwipe, oldStrip = swipe:GetWidth(), strip:GetWidth()
        local restore = {}
        for _, region in ipairs({ swipe, strip }) do
            for _, method in ipairs({ "ClearAllPoints", "SetPoint", "SetWidth", "SetHeight" }) do
                restore[#restore + 1] = CountWrite(region, method)
            end
        end
        a3.RefreshEditPreview(barUnit)
        a3.RefreshEditPreview(barUnit)
        a3.RefreshEditPreview()
        settle()
        assert(writes == 0, "unchanged native refresh rewrote swipe or overlay geometry")
        local oldColor = db.general.aurasCooldownTextSafeColor
        db.general.aurasCooldownTextSafeColor = { 0.17, 0.38, 0.59 }
        a3.RefreshEditPreview(barUnit)
        local r, g, b = strip:GetVertexColor()
        assert(r == 0.17 and g == 0.38 and b == 0.59 and writes == 0, "overlay tint required a new layout")
        db.general.aurasCooldownTextSafeColor = oldColor
        for _, undo in ipairs(restore) do undo() end
        animation.elapsed = 1.8
        a3.RefreshEditPreview(barUnit)
        assert(swipe:GetWidth() ~= oldSwipe and strip:GetWidth() ~= oldStrip, "native refresh froze animated progress")
        model.WriteValue(barUnit, keys[3], "TOP")
        a3.BumpRuntimeConfig()
        a3.RefreshEditPreview(barUnit)
        assert(strip:GetNumPoints() == 1 and strip:GetPoint() == "TOPLEFT", "changed overlay geometry was skipped")
        assert(animation.SetEnabled(false))
        settle()
        assert(strip:GetNumPoints() == 2 and strip:GetPoint(2) == "TOPRIGHT", "static overlay anchors not restored")
        for _, key in ipairs(keys) do model.WriteValue(barUnit, key, saved[key]) end
    end
    local classic = core.Client.IsClassic
    local savedBars, savedDisplay
    if classic then
        -- Classic uses a bar-only duration strip on the pooled icon.
        savedBars = model.ReadValue(barUnit, "buffShowDurationBar")
        savedDisplay = model.ReadValue(barUnit, "buffDurationBarDisplay")
        model.WriteValue(barUnit, "buffDurationBarDisplay", "BAR_ONLY")
        model.WriteValue(barUnit, "buffShowDurationBar", true)
    else
        savedBars = model.ReadLaneAuraBars(barUnit, "buff")
        model.WriteLaneAuraBars(barUnit, "buff", true)
    end
    a3.BumpRuntimeConfig()
    a3.RefreshEditPreview(barUnit)
    local group = a3.EditMode.groups[barUnit].buff
    local cell = group._icons[1]
    local field = classic and "DurationBar" or "_msufA3AuraBarSample"
    local bar = assert(cell[field], "missing Edit Mode buff bar")
    local timer = classic and cell.CooldownText or bar.time
    local counter = classic and cell.Count or bar.stacks
    local setter = classic and "SetWidth" or "SetValue"
    local function Fill()
        if not classic then return bar:GetValue() end
        if bar:GetNumPoints() == 1 then return bar:GetWidth() end
        -- Static strips span both anchors. The widget stub retains the last explicit width.
        return cell:GetWidth() + select(4, bar:GetPoint(2)) - select(4, bar:GetPoint(1))
    end
    local fill, time, stacks = Fill(), timer:GetText(), counter:GetText()
    assert(type(fill) == "number" and fill > 0 and (classic and fill > 1 or not classic and fill < 1)
        and time == "1m" and stacks == (classic and "3" or "2"), "missing static buff bar sample")
    local function CheckBar(seconds, stage)
        local moving = seconds > 0
        assert(group:IsShown() and group.Body:IsShown() and group._icons[1] == cell and cell:IsShown()
            and cell[field] == bar and bar:IsShown() and timer:IsShown() == not classic
            and counter:IsShown() == not classic and not cell.Swipe:IsShown(),
            stage .. ": missing pooled aura bar or extra icon swipe")
        local value = Fill()
        if classic then
            assert(not cell._msufA3AuraBarSample and not cell.Icon:IsShown() and not cell.Shade:IsShown()
                and bar:GetNumPoints() == (moving and 1 or 2) and value > 0 and value <= fill,
                stage .. ": invalid Classic bar-only strip")
        end
        -- Buff 1 starts with 86.04 of 120 seconds left. At 32 s Classic rounds to nearest, Retail rounds up.
        local share = (86.04 - seconds) / 120
        local expected = classic and (moving and math.floor(fill * share + 0.5) or fill) or share
        local label = seconds == 32 and (classic and "54" or "55") or "1m"
        local count = seconds == 32 and "4" or (classic and not moving and "3" or "2")
        assert((value ~= fill) == moving and math.abs(value - expected) < 0.000001
            and timer:GetText() == label and counter:GetText() == count, stage .. ": stale bar fill, time or stacks")
    end
    CheckBar(0, "static")
    assert(animation.SetEnabled(true, "edit_mode"))
    Frames(30)
    -- At 32 seconds the first buff changes all three fields, including its minute label.
    clock:GetScript("OnUpdate")(clock, 32 - animation.Elapsed())
    CheckBar(32, "Motion")
    assert(not a3.RefreshEditPreviewAnimation(barUnit, 0), "Menu2 repainted the moving bar")
    a3.RefreshEditPreview(barUnit)
    CheckBar(32, "refresh during Motion")
    assert(animation.SetEnabled(false))
    settle()
    CheckBar(0, "Motion stop")
    a3.EditMode.HideUnit(barUnit)
    assert(not group:IsShown())
    a3.RefreshEditPreview(barUnit)
    CheckBar(0, "pooled re-show")
    assert(a3.RefreshEditPreviewAnimation(barUnit, 32))
    CheckBar(32, "Menu2")
    local restoreFill = CountWrite(bar, setter)
    local restoreTime = CountWrite(timer, "SetText")
    local restoreStacks = CountWrite(counter, "SetText")
    assert(a3.RefreshEditPreviewAnimation(barUnit, 32))
    restoreFill()
    restoreTime()
    restoreStacks()
    assert(writes == 0, "identical bar sample wrote its fill or labels twice")
    a3.RefreshEditPreview(barUnit)
    CheckBar(0, "Menu2 stop")
    local savedX = model.ReadValue(barUnit, "buffGroupOffsetX")
    -- With zero or one frame, the startup aura phase will supersede the stop pass after Menu2 takes over.
    for _, run in ipairs({ { frames = 30 }, { frames = 30, move = 37 }, { frames = 0, move = 74 }, { frames = 1 } }) do
        assert(animation.SetEnabled(true, "edit_mode"))
        Frames(run.frames)
        assert(animation.SetEnabled(false))
        local oldX = select(4, group:GetPoint())
        if run.move then
            model.WriteValue(barUnit, "buffGroupOffsetX", (savedX or 0) + run.move)
            a3.BumpRuntimeConfig()
        end
        assert(a3.RefreshEditPreviewAnimation(barUnit, 32))
        CheckBar(32, "Menu2 before deferred restore")
        local value, label, count = Fill(), timer:GetText(), counter:GetText()
        local releaseFill = CountWrite(bar, setter)
        local releaseTime = CountWrite(timer, "SetText")
        local releaseStacks = CountWrite(counter, "SetText")
        Frames(30)
        local fillWrites, timeWrites, stackWrites = releaseFill(), releaseTime(), releaseStacks()
        CheckBar(32, "Menu2 after deferred restore")
        assert(Fill() == value and timer:GetText() == label and counter:GetText() == count,
            "older Motion restore rewound the new Menu2 bar")
        -- A moved Classic strip is laid out once with its current width.
        assert(fillWrites == (classic and run.move and 1 or 0) and timeWrites == 0 and stackWrites == 0,
            "older Motion restore repainted the new Menu2 bar")
        if run.move then assert(select(4, group:GetPoint()) ~= oldX, "Menu2 blocked the pending layout change") end
        a3.RefreshEditPreview(barUnit)
        CheckBar(0, "Menu2 stop after handoff")
        a3.EditMode.HideUnit(barUnit)
        a3.RefreshEditPreview(barUnit)
        CheckBar(0, "pooled re-show after handoff")
    end
    assert(a3.RefreshEditPreviewAnimation(barUnit, 32))
    CheckBar(32, "Menu2 before native takeover")
    assert(animation.SetEnabled(true, "edit_mode"))
    CheckBar(0.05, "native takeover on the first tick")
    assert(animation.SetEnabled(false))
    Frames(30)
    CheckBar(0, "native takeover followed by immediate stop")
    assert(a3.RefreshEditPreviewAnimation(barUnit, 32))
    CheckBar(32, "Menu2 before hide")
    a3.EditMode.HideUnit(barUnit)
    assert(not group:IsShown(), "running Menu2 group stayed visible after hide")
    a3.RefreshEditPreview()
    Frames(30)
    CheckBar(0, "hidden menu sample returned on queued re-show")
    model.WriteValue(barUnit, "buffGroupOffsetX", savedX)
    if classic then
        model.WriteValue(barUnit, "buffShowDurationBar", savedBars)
        model.WriteValue(barUnit, "buffDurationBarDisplay", savedDisplay)
    else
        model.WriteLaneAuraBars(barUnit, "buff", savedBars)
    end
    a3.BumpRuntimeConfig()
    a3.RefreshEditPreview(barUnit)
    assert(not bar:IsShown() and cell.Swipe:IsShown(), "return to icon preview left a duplicate bar")
    settings.showFocus = savedFocus
    a3.BumpRuntimeConfig()
    a3.RefreshEditPreview()
    settle()
end
assert(animation.SetEnabled(true, "edit_mode"))
do
    local targetConf = db.target
    local oldCombatEnabled, oldResurrectionEnabled = targetConf.showCombatStateIndicator, targetConf.showIncomingResIndicator
    targetConf.showCombatStateIndicator, targetConf.showIncomingResIndicator = true, true
    core.UF.Config.RefreshUnit("target")
    local frame = core.UF.frames.target
    local status = frame.MSUFSpec.status
    assert(status.combat.enabled == true and status.incomingRes.enabled == true,
        "enabled Motion status icons did not compile from the unit profile")
    local oldCombat, oldResurrection, oldReady = status.combat, status.incomingRes, status.readyCheck
    local combat = frame.combatStateIndicatorIcon or frame:CreateTexture(nil, "OVERLAY")
    local resurrection = frame.incomingResIndicatorIcon or frame.resurrectIcon or frame:CreateTexture(nil, "OVERLAY")
    local ready = frame.readyCheckIcon or frame:CreateTexture(nil, "OVERLAY")
    frame.combatStateIndicatorIcon, frame.incomingResIndicatorIcon, frame.readyCheckIcon = combat, resurrection, ready
    status.combat = { enabled = false }
    status.incomingRes = { enabled = false }
    status.readyCheck = { enabled = false }
    combat:Show()
    resurrection:Show()
    ready:Show()
    animation.ApplyUnitFrame(frame, 1, "target")
    assert(not combat:IsShown() and not resurrection:IsShown() and not ready:IsShown(),
        "Motion showed combat, resurrection, or ready-check icons disabled in the status spec")
    status.combat, status.incomingRes, status.readyCheck = oldCombat, oldResurrection, oldReady
    animation.ApplyUnitFrame(frame, 1, "target")
    assert(oldCombat and oldCombat.enabled == true and combat:IsShown(),
        "Motion did not show an enabled combat icon from the compiled unit settings")
    targetConf.showCombatStateIndicator, targetConf.showIncomingResIndicator = oldCombatEnabled, oldResurrectionEnabled
    core.UF.Config.RefreshUnit("target")
    animation.SetEnabled(false)
    assert(animation.SetEnabled(true, "edit_mode"))
end
settle()
Live("target")
if core.Client.SupportsUnit("arena1") then Live("arena1") end
if core.Client.SupportsUnit("boss3") then Live("boss3") end
local driver
for _, f in ipairs(world.widgets.frames) do
    if f.frameName == "MSUF_PreviewAnimationDriver" then driver = f end
end
for _, change in ipairs({ { "boss1", "INSTANCE_ENCOUNTER_ENGAGE_UNIT" }, { "arena2", "ARENA_OPPONENT_UPDATE" } }) do
    local unit = change[1]
    if core.Client.SupportsUnit(unit) then
        live[unit] = true
        world:FireEvent(change[2], unit, "seen")
        settle()
        driver:GetScript("OnUpdate")(driver, 0.1)
        Live(unit)
        if unit == "arena2" then
            local portrait, outline = ArenaTint("HUNTER")
            assert(portrait, "a real opponent's portrait border kept the sample's class color")
            assert(outline, "a real opponent's outline kept the sample's class color")
        end
        live[unit] = nil
        world:FireEvent(change[2], unit, "cleared")
        settle()
        local f = core.UF.frames[unit]
        assert(f._msufBossPreviewForced or f._msufArenaPreviewForced, unit .. ": missing sample on departure")
        local fill = f.hpBar:GetStatusBarTexture():GetAlpha()
        assert(fill == 0.6, ("%s: the sample's health fill is at %d %% after an opponent event, not 60 %%"):format(unit, fill * 100))
    end
end
local previews = core.Castbars.Frames
local function CheckCastIcon(moment, kind, preview)
    local icon = preview.icon
    assert((icon:IsShown() and icon:GetParent():IsShown()) == CAST_ICONS[kind], kind .. " castbar, " .. moment
        .. (CAST_ICONS[kind] and ": the icon is switched on but hidden" or ": the icon is switched off but shown"))
end
for kind, castFormat in pairs(CAST_FORMATS) do
    local pool = previews.indexed[kind .. "Preview"]
    local preview = pool and pool[1] or previews[kind .. "Preview"]
    local shown = preview and preview:IsShown()
    assert(shown or kind ~= "player", "no castbar preview for Motion")
    if shown then
        CheckCastIcon("Motion", kind, preview)
        local text = preview.timeText:GetText()
        local _, numbers = text:gsub("%d+%.%d", "")
        assert(preview._msufCastTimeFormat == castFormat and numbers == (castFormat:find("_", 1, true) and 2 or 1),
            kind .. ": Motion drew " .. text .. " for " .. castFormat)
    end
end
for _, hidden in ipairs({ "arena", "boss" }) do
    db.general.showArenaCastTime, db.general.showBossCastTime = hidden ~= "arena", hidden ~= "boss"
    driver:GetScript("OnUpdate")(driver, 0.1)
    for _, kind in ipairs({ "arena", "boss" }) do
        local preview = previews.indexed[kind .. "Preview"][1]
        if preview and preview:IsShown() then
            local text, off = preview.timeText, kind == hidden
            assert(text:GetAlpha() == (off and 0 or 1) and (text:GetText() == "") == off,
                kind .. " timer ignored its own switch: '" .. text:GetText() .. "', " .. hidden .. " switched off")
        end
    end
end
db.general.showArenaCastTime, db.general.showBossCastTime = true, true
assert(core.UF.frames.pet.nameText:GetText() == core.Translate("Pet"))
live.pet = true
world:FireEvent("UNIT_PET", "player")
settle()
Live("pet")
live.pet = nil
world:FireEvent("UNIT_PET", "player")
settle()
assert(animation.SetEnabled(false))
settle()
Sample("pet")
for _, kind in ipairs({ "player", "target" }) do
    local test = core.PublicGlobals[kind == "player" and "MSUF_SetPlayerCastbarTestMode" or "MSUF_SetTargetCastbarTestMode"]
    test(true)
    CheckCastIcon("test cast", kind, previews[kind .. "Preview"])
    test(false)
    CheckCastIcon("after the test cast", kind, previews[kind .. "Preview"])
end
-- A running boss castbar test cast in Edit Mode must keep its fill after popup/drag applies.
if core.Client.SupportsUnit("boss1") then
    local cb = core.Castbars
    db.general.castbarPlayerPreviewEnabled = true
    cb.Backend.Set("boss", "MSUF", db.general)
    cb.Config.Invalidate()
    cb.Previews.UpdatePlayerCastbarPreview()
    local bossPreview = assert(cb.Frames.Get("bossPreview", 1), "missing boss castbar preview 1")
    assert(bossPreview.statusBar.MSUF_hideFillTexture == true, "idle boss castbar preview did not hide its fill")
    cb.Previews.SetBossCastbarTestMode(true)
    CheckCastIcon("test cast", "boss", bossPreview)
    assert(bossPreview.MSUF_testMode == true and bossPreview.statusBar.MSUF_hideFillTexture ~= true,
        "boss test cast did not reveal bar fill")
    cb.Core.ApplyCastbarUnitAndSync("boss")
    local tex = bossPreview.statusBar:GetStatusBarTexture()
    assert(bossPreview.MSUF_testMode == true and bossPreview.statusBar.MSUF_hideFillTexture ~= true
        and (not tex or tex:GetAlpha() == 1),
        "applying boss castbar settings hid the running test cast fill")
    cb.Previews.UpdatePlayerCastbarPreview()
    assert(bossPreview.statusBar.MSUF_hideFillTexture ~= true and (not tex or tex:GetAlpha() == 1),
        "refreshing Edit Mode previews hid the running boss test cast fill")
    cb.Previews.SetBossCastbarTestMode(false)
    assert(bossPreview.statusBar.MSUF_hideFillTexture == true, "stopping boss test cast did not hide its fill")
end
if core.Client.SupportsUnit("boss1") then
    local cb = core.Castbars
    local savedIcon = db.general.showBossCastIcon
    db.general.showBossCastIcon = false
    cb.Config.Invalidate()
    cb.Config.Compile()
    cb.Previews.SetBossCastbarTestMode(true)
    assert(animation.SetEnabled(true, "edit_mode"))
    settle()
    for index = 1, 5 do
        local preview = assert(cb.Frames.Get("bossPreview", index), "missing animated boss castbar preview")
        assert(preview.icon and not preview.icon:IsShown(),
            "Motion or a test cast forced the disabled boss castbar icon visible")
    end
    assert(animation.SetEnabled(false))
    cb.Previews.SetBossCastbarTestMode(false)
    db.general.showBossCastIcon = savedIcon
    cb.Config.Invalidate()
    cb.Config.Compile()
    cb.Previews.UpdatePlayerCastbarPreview()
end
local function Outside()
    for _, unit in ipairs(units) do
        local f = core.UF.frames[unit]
        if f and core.Client.SupportsUnit(unit) then
            assert(not f._msufBossPreviewForced and not f._msufArenaPreviewForced, "opponent preview leaked on " .. unit)
            assert(not f._msufPreviewAnimUnitRestore and not f._msufPreviewNameText, "preview marker leaked on " .. unit)
            if live[unit] then Live(unit)
            else
                assert(f.hpBar:GetValue() == 0, unit .. ": leaked health sample")
                if f.MSUFSpec.power.enabled then assert(f.targetPowerBar:GetValue() == 0, unit .. ": leaked resource") end
                assert(not (f.nameText and f.nameText:GetText() ~= ""), unit .. ": leaked name")
            end
        end
    end
end
EM2.State.Exit("save")
settle()
Outside()
assert(core.UF.frames.player:GetAlpha() == 0, "Edit Mode exit did not restore the Player out-of-combat alpha")
db.player.oocFadeEnabled, db.player.oocFadeAlpha = oldPlayerOocFade, oldPlayerOocAlpha
db.player.hpBarAlpha = oldPlayerHPAlpha
db.target.hpBarAlpha = oldTargetHPAlpha
world:FireEvent("UNIT_TARGET", "pet")
settle()
Outside()

-- On 12.2, GetAlpha can return a secret that SetAlpha refuses. GetText
-- can also return a secret, which SetText accepts without a Lua truth test.
if client == "Mainline" then
    live.target = nil
    local target, cast = core.UF.frames.target, previews.playerPreview
    local alpha, text = secrets.New("number"), secrets.New("string")
    local function RestrictedAlpha() return alpha end
    local function RestrictedText() return text end
    local function RejectSecretAlpha(self, value)
        assert(not secrets.IsSecret(value), "SetAlpha received a secret without the Color capability")
        return world.widgets.Methods.SetAlpha(self, value)
    end
    local source = world.root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/MSUF_UF_PreviewAnimation.lua"
    for _, motion in ipairs({ false, true }) do
        local regions = { target.nameText, target.hpText }
        if motion then regions[3], regions[4] = cast.statusBar:GetStatusBarTexture(), cast.timeText end
        for _, region in ipairs(regions) do
            region.GetAlpha, region.SetAlpha = RestrictedAlpha, RejectSecretAlpha
        end
        target.nameText.GetText = RestrictedText
        assert(EM2.State.Enter("player"))
        settle()
        target.nameText.GetText = nil
        assert(secrets.IsSecret(target._msufPreviewAnimUnitRestore.nameText.text))
        Sample("target")
        local group = assert(core.MSUF_Auras3.EditMode.groups.target.buff)
        assert(group:IsShown(), "missing target aura preview before save")
        local stop = secrets.Watch(source, { strict = true })
        if motion then
            cast.castText.GetText, cast.timeText.GetText = RestrictedText, RestrictedText
            assert(animation.SetEnabled(true, "edit_mode"))
            cast.castText.GetText, cast.timeText.GetText = nil, nil
            assert(secrets.IsSecret(cast._msufPreviewAnimCastRestore.timeText))
        end
        EM2.State.Exit("save")
        local violations = stop()
        assert(#violations == 0, table.concat(violations, "\n"))
        for _, region in ipairs(regions) do region.GetAlpha, region.SetAlpha = nil, nil end
        settle()
        assert(not group:IsShown(), "target aura preview leaked after save")
        assert(not cast._msufPreviewAnimCastRestore and not animation.IsEnabled(), "Motion did not stop")
        Outside()
    end

    -- Cancel applies the profile before notifying the preview listeners. A target
    -- acquired just before cancel must win over the empty sample held by Motion.
    assert(EM2.State.Enter("player"))
    settle()
    Sample("target")
    assert(animation.SetEnabled(true, "edit_mode"))
    live.target = true
    world:FireEvent("PLAYER_TARGET_CHANGED")
    EM2.State.CancelAll()
    settle()
    Live("target")
end

live.target = secrets.New("boolean")
assert(EM2.State.Enter("player"))
settle()
Live("target")
live.target = nil
world:FireEvent("PLAYER_TARGET_CHANGED")
settle()
Sample("target")
assert(animation.SetEnabled(true, "edit_mode"))
settle()
world:EnterCombat()
settle()
Outside()
world:LeaveCombat()
settle()
Outside()
assert(not core.UF.frames.target.targetPowerBar:IsShown(), "fake power persisted without a resource")
live.target, fighting = true, true
world:FireEvent("PLAYER_TARGET_CHANGED")
settle()
for field, symbol in pairs({ combatStateIndicatorIcon = "weapon_axes_crossed", incomingResIndicatorIcon = "resurrection_ankh" }) do
    local icon = core.UF.frames.target[field]
    assert(icon:IsShown() and not icon:GetAtlas() and icon:GetTexture():find(symbol, 1, true)
        and table.concat(icon.texCoord, ",") == "0,1,0,1", "Motion replaced the chosen symbol: " .. symbol)
end
EM2.State.Exit("save")
db.player.hpBarAlpha = 0
assert(EM2.State.Enter("player", { provider = "ellesmere" }), "external preview entry failed")
settle()
assert(core.UF.CompileAlphaRuntime, "missing alpha runtime compiler")
core.UF.CompileAlphaRuntime(core.UF.frames.player, core.UF.frames.player.MSUFSpec)
EM2.State.SuspendExternalPreview()
core.UF.frames.player.hpBar:GetStatusBarTexture():SetAlpha(0)
assert(EM2.State.ResumeExternalPreview(), "external preview resume failed")
settle()
assert(core.UF.frames.player.hpBar:GetStatusBarTexture():GetAlpha() == 0.35,
    "external preview resume did not restore the Edit Mode HP alpha floor")
EM2.State.Exit("save")
db.player.hpBarAlpha = oldPlayerHPAlpha
settle()
-- Motion animates only the status icons that are switched on; one that is switched off keeps its hidden texture.
live.target, fighting = nil, nil
world:FireEvent("PLAYER_TARGET_CHANGED")
local function SwitchStatusIcons(on)
    db.target.showCombatStateIndicator, db.target.showIncomingResIndicator = on, on
    core.UF.Config.Refresh()
    assert(core.UF.Apply("target"))
    settle()
end
local function CheckMotionIcons(on, moment)
    local target, shown = core.UF.frames.target, {}
    for _ = 1, 80 do
        driver:GetScript("OnUpdate")(driver, 0.1)
        for _, field in ipairs({ "combatStateIndicatorIcon", "incomingResIndicatorIcon" }) do shown[field] = shown[field] or target[field]:IsShown() end
    end
    for field, seen in pairs(shown) do
        assert(seen == on, field .. " was switched " .. (on and "on " or "off ") .. moment .. (on and ", but Motion never showed it" or ", but Motion showed it"))
    end
end
SwitchStatusIcons(false)
assert(EM2.State.Enter("target"))
settle()
assert(animation.SetEnabled(true, "edit_mode"))
settle()
CheckMotionIcons(false, "before Edit Mode")
for _, on in ipairs({ true, false }) do
    SwitchStatusIcons(on)
    CheckMotionIcons(on, "while Motion runs")
end
EM2.State.Exit("save")
settle()
-- Percent texts skip a value they already wrote. The sample paints over them, so its release has to write again: a target
-- at 0% before and after Edit Mode shows 0%, without waiting for a health or power event.
do
    local target, general = core.UF.frames.target, db.general
    local PERCENT = { textLeft = "NONE", textCenter = "NONE", textRight = "PERCENT", powerTextLeft = "NONE",
        powerTextCenter = "NONE", powerTextRight = "PERCENT", showPowerText = true, powerHideMissingResource = false }
    local saved, savedByType = {}, general.colorPowerTextByType
    for key, value in pairs(PERCENT) do saved[key], db.target[key] = db.target[key], value end
    general.colorPowerTextByType = false
    local function ApplyTarget()
        core.UF.Config.Refresh()
        assert(core.UF.Apply("target"))
        settle()
    end
    ApplyTarget()
    assert(target._msufTextRuntime.healthHotFromPercent and target._msufTextRuntime.powerHotFromPercent,
        "the Target texts do not use the percent writers")
    local wrong = {}
    local function Expect(health, power, moment)
        for _, text in ipairs({ { "health", target.hpTextRight, health }, { "power", target.powerTextRight, power } }) do
            local shown = text[2]:GetText()
            if shown ~= text[3] then
                wrong[#wrong + 1] = ("%s: %s text %s, not %s"):format(moment, text[1], tostring(shown), text[3])
            end
        end
    end
    local function Pick(present, empty)
        live.target, drained = present or nil, empty and "target" or nil
        world:FireEvent("PLAYER_TARGET_CHANGED")
        settle()
    end
    local function Open(motion)
        assert(EM2.State.Enter("player"))
        settle()
        if motion then
            assert(animation.SetEnabled(true, "edit_mode"))
            driver:GetScript("OnUpdate")(driver, 0.1)
        end
        assert(target.hpTextRight:GetText() ~= "0%" and target.powerTextRight:GetText() ~= "0%", "no Target percent sample")
    end
    local function Close()
        EM2.State.Exit("save")
        settle()
    end
    for _, motion in ipairs({ false, true }) do
        local how = motion and " (Motion)" or " (static)"
        Pick(true)
        Expect("80%", "50%", "control, live target" .. how)
        Pick(true, true)
        Expect("0%", "0%", "control, empty target" .. how)
        Pick(false)
        Open(motion)
        Close()
        Expect("0%", "0%", "exit without a target" .. how)
        Pick(true, true)
        Expect("0%", "0%", "same values after exit" .. how)
        Pick(true)
        Expect("80%", "50%", "control, changed values after exit" .. how)
        Pick(true, true)
        Pick(false)
        Open(motion)
        Pick(true, true)
        Expect("0%", "0%", "same values in open Edit Mode" .. how)
        Close()
        Expect("0%", "0%", "same values, met in Edit Mode, after exit" .. how)
        Pick(false)
    end
    if client == "Mainline" or client == "Forever" then
        -- The client formats a secret into the text; the stub's string.format cannot.
        local methods = world.widgets.Methods
        local setFormattedText = methods.SetFormattedText
        methods.SetFormattedText = function(self, ...)
            if secretValues then return self:SetText(secrets.New("string")) end
            return setFormattedText(self, ...)
        end
        Pick(true, true)
        Pick(false)
        Open(false)
        secretValues = true
        Pick(true)
        Close()
        for _, text in ipairs({ target.hpTextRight, target.powerTextRight }) do
            assert(secrets.IsSecret(text:GetText()), "a secret Target percent kept the sample text")
        end
        secretValues = nil
        Pick(true, true)
        Expect("0%", "0%", "empty target after a secret one")
        Pick(false)
        methods.SetFormattedText = setFormattedText
    end
    assert(#wrong == 0, client .. ": a percent text kept its Edit Mode sample\n" .. table.concat(wrong, "\n"))
    for key in pairs(PERCENT) do db.target[key] = saved[key] end
    general.colorPowerTextByType = savedByType
    ApplyTarget()
end
-- A boss or arena sample shows only what the options show, and the live opponent after it starts clean:
-- the page preview and Edit Mode, with Motion, closed by hand, by combat, or by the opponent itself.
do
    local FAMILIES = {}
    for _, family in ipairs({ { "boss", "INSTANCE_ENCOUNTER_ENGAGE_UNIT", "Boss" }, { "arena", "ARENA_OPPONENT_UPDATE", "Arena" } }) do
        if core.Client.SupportsUnit(family[1] .. "1") then FAMILIES[#FAMILIES + 1] = family end
    end
    local optionsOn
    local function Options(on)
        if optionsOn == on then return end
        optionsOn = on
        for _, family in ipairs(FAMILIES) do
            local conf = db[family[1]]
            conf.showName, conf.showLevelIndicator, conf.showPowerBar = on, on, on
        end
        core.UF.Config.Refresh()
        for _, family in ipairs(FAMILIES) do assert(core.UF.Apply(family[1])) end
        settle()
    end
    local function Visit(family, present)
        local unit = family[1] .. "1"
        live[unit] = present or nil
        world:FireEvent(family[2], unit, present and "seen" or "cleared")
        settle()
        core.UF.frames[unit]:SetShown(present)
        if present then core.UF.RunLeanIdentity(core.UF.frames[unit], family[2]) end
        settle()
    end
    local function Regions(family, on, moment)
        local unit = family[1] .. "1"
        local f = core.UF.frames[unit]
        for _, field in ipairs({ "nameText", "levelText", "targetPowerBar" }) do
            assert(f[field]:IsShown() == on, ("%s.%s is switched %s, but it is %s %s"):format(
                unit, field, on and "on" or "off", on and "hidden" or "shown", moment))
            assert(f[field]._msufShown == on, ("%s.%s: the shown state its element keeps is wrong %s"):format(unit, field, moment))
        end
    end
    local function Page(family, on)
        Public("MSUF_Apply" .. family[3] .. "UnitframePreviewState")(on, "MSUF2_" .. family[1]:upper() .. (on and "_PAGE" or "_PAGE_OFF"))
        settle()
    end
    for _, family in ipairs(FAMILIES) do
        if family[1] == "arena" then
            local oldMode, oldMage = db.arena.healthColorMode, db.classColors and db.classColors.MAGE
            db.arena.healthColorMode = "class"
            core.Public.Colors.SetClassColor("MAGE", 1, 0, 1)
            Options(false)
            Visit(family, false)
            Page(family, true)
            local f = core.UF.frames.arena1
            assert(f._msufArenaPreviewForced and f:IsShown() and f.hpBar:IsShown() and not f.MSUFSpec.power.enabled)
            assert(f.MSUFSpec.health.mode == "class" and f._msufUnitState.classToken == "MAGE")
            local r, g, b = core.UF.Config.ClassColor("MAGE")
            assert(r == 1 and g == 0 and b == 1, "Mage override missing from the class palette")
            local hr, hg, hb, ha = f.hpBar:GetStatusBarColor()
            assert(hr == r and hg == g and hb == b and ha == 1, "arena sample health ignored the Mage override")
            local fr, fg, fb, fa = core.UF.ResolveArenaPreviewHealthColor(f, 0.65)
            assert(fr == 0.85 and fg == 0.10 and fb == 0.10 and fa == 1, "missing arena class lost its hostile fallback")
            Page(family, false)
            db.arena.healthColorMode, db.classColors.MAGE = oldMode, oldMage
        end
    end
    local ROUTES = {
        { "the page preview", page = true },
        { "the page preview with Motion", page = true, motion = true },
        { "combat closed the page preview", page = true, combat = true },
        { "the opponent met the open page preview", page = true, met = true },
        { "the opponent met the page preview with Motion", page = true, motion = true, met = true },
        { "combat closed the page preview with Motion on a met opponent", page = true, motion = true, met = true, combat = true },
        { "Edit Mode" },
        { "Edit Mode with Motion", motion = true },
        { "combat closed Edit Mode with Motion", motion = true, combat = true },
    }
    local function Each(run, ...)
        for _, family in ipairs(FAMILIES) do run(family, ...) end
    end
    local function CheckLive(family, options, moment)
        local unit = family[1] .. "1"
        local f = core.UF.frames[unit]
        Regions(family, options == "on", moment)
        assert(math.abs(Fraction(f.hpBar) - 0.8) < 0.001, unit .. ": the health bar keeps the sample's range " .. moment)
        if options == "on" then
            assert(Fraction(f.targetPowerBar) == 0.5, unit .. ": the power bar keeps the sample's range " .. moment)
            assert(f.nameText:GetText() == "Real" .. unit, unit .. ": name '" .. tostring(f.nameText:GetText()) .. "' " .. moment)
            assert(f.levelText:GetText() == "60", unit .. ": level '" .. tostring(f.levelText:GetText()) .. "' " .. moment)
        end
        if client ~= "Mainline" then return end
        restricted = true
        Visit(family, true)
        assert(not f.levelText:IsShown(), unit .. ": a sample level stands for an unreadable one " .. moment)
        assert(f.nameText:IsShown() == (options == "on"), unit .. ": name switch ignored for a secret name " .. moment)
        assert(options ~= "on" or secrets.IsSecret(f.nameText:GetText()), unit .. ": a sample name stands for a secret one " .. moment)
        restricted = nil
    end
    for _, options in ipairs(#FAMILIES > 0 and { "on", "off", "off while open" } or {}) do
        for _, route in ipairs(ROUTES) do
            local moment = ("after %s, options %s"):format(route[1], options)
            -- The opponent of the last pull left its name, level and values in the writers' caches.
            Options(true)
            Each(Visit, true)
            Each(Visit, false)
            if options == "off" then Options(false) end
            if route.page then Each(Page, true) else assert(EM2.State.Enter("player")); settle() end
            if route.motion then
                assert(animation.SetEnabled(true, route.page and "page" or "edit_mode"))
                settle()
            end
            Each(Regions, options ~= "off", "in the sample, " .. moment)
            if options == "off while open" then Options(false) end
            if route.met then Each(Visit, true) end
            if route.combat then
                world:EnterCombat()
                if route.page then
                    for _, family in ipairs(FAMILIES) do Public("MSUF_Clear" .. family[3] .. "UnitframePreviewForCombat")() end
                end
                settle()
            elseif route.page then
                if route.motion then animation.SetEnabled(false) end
                -- The page is still open here, so nothing but the end of Motion hands the frame back.
                if route.met and options == "on" then
                    Each(function(family)
                        local unit = family[1] .. "1"
                        local name = core.UF.frames[unit].nameText:GetText()
                        assert(name == "Real" .. unit, unit .. ": name '" .. tostring(name) .. "' " .. moment .. ", page still open")
                    end)
                end
                Each(Page, false)
            else
                EM2.State.Exit("save")
                settle()
            end
            if not route.met then Each(Visit, true) end
            Each(CheckLive, options, moment)
            Each(Visit, false)
            if route.combat then world:LeaveCombat(); settle() end
        end
    end
    Options(true)
    -- A first opponent with secret health and power walks into the open page while Motion runs. When Motion ends,
    -- its bars hold its own range: a value of at most 100 in the sample's 1,000,000 looks empty.
    if client == "Mainline" or client == "Forever" then
        -- The client formats a secret into the text; the stub's string.format cannot.
        local methods = world.widgets.Methods
        local setFormattedText = methods.SetFormattedText
        methods.SetFormattedText = function(self, ...)
            if secretValues then return self:SetText(secrets.New("string")) end
            return setFormattedText(self, ...)
        end
        for _, combat in ipairs({ false, true }) do
            Each(Page, true)
            assert(animation.SetEnabled(true, "page"))
            settle()
            secretValues = true
            Each(Visit, true)
            if combat then world:EnterCombat() else animation.SetEnabled(false) end
            Each(function(family)
                local unit = family[1] .. "1"
                for _, field in ipairs({ "hpBar", "targetPowerBar" }) do
                    local bar = core.UF.frames[unit][field]
                    local _, maximum = bar:GetMinMaxValues()
                    assert(maximum == 100, ("%s.%s holds the range 0 to %s after Motion ended by %s on a secret value"):format(
                        unit, field, tostring(maximum), combat and "combat" or "hand"))
                    assert(secrets.IsSecret(bar:GetValue()), unit .. "." .. field .. " keeps the sample's value after Motion")
                end
            end)
            if combat then
                for _, family in ipairs(FAMILIES) do Public("MSUF_Clear" .. family[3] .. "UnitframePreviewForCombat")() end
                settle()
                world:LeaveCombat()
            else
                Each(Page, false)
            end
            settle()
            secretValues = nil
            Each(Visit, true)
            Each(Visit, false)
        end
        methods.SetFormattedText = setFormattedText
    end
    -- An applied option or a font pass runs the live elements over an open sample; the sample stands again after it.
    db.general.powerColorMode = "power"
    db.general.powerColorOverrides = { MANA = { 1, 0, 0 } }
    for _, family in ipairs(FAMILIES) do
        local conf = db[family[1]]
        conf.opacityEnabled, conf.powerBarAlpha = true, 0.37
    end
    core.UF.Config.Refresh()
    local function CheckMana(family, place)
        local bar = core.UF.frames[family[1] .. "1"].targetPowerBar
        local color = bar.color
        assert(bar:IsShown() and color[1] == 1 and color[2] == 0 and color[3] == 0 and color[4] == 0.37,
            ("%s %s Mana RGBA: %s"):format(family[1], place, table.concat(color, ", ")))
        assert(bar:GetAlpha() == 1 and bar:GetStatusBarTexture():GetAlpha() == 1, "power opacity applied twice")
    end
    local APPLIES = {
        { "an applied frame option", function(family)
            core.ApplyService.RequestUnitDomains(family[1], "TEST_FRAME", { applyUnit = true, preview = true })
        end },
        { "an applied level option", function(family)
            core.ApplyService.RequestUnitDomains(family[1], "TEST_LEVEL", { text = true, fonts = true, preview = true })
        end },
        { "a font recovery and its later probe", function() Public("MSUF_RequestFontRecovery")() end },
    }
    local function Sample(family)
        local f = core.UF.frames[family[1] .. "1"]
        return ("name '%s', level '%s' %s, health %.2f, power %.2f"):format(tostring(f.nameText:GetText()),
            tostring(f.levelText:GetText()), f.levelText:IsShown() and "shown" or "hidden", Fraction(f.hpBar), Fraction(f.targetPowerBar))
    end
    for _, apply in ipairs(APPLIES) do
        for _, place in ipairs({ "page", "Edit Mode" }) do
            for _, family in ipairs(FAMILIES) do
                local closed = Sample(family)
                if place == "page" then Page(family, true) else assert(EM2.State.Enter("player")); settle() end
                local open = Sample(family)
                assert(open ~= closed, family[1] .. ": no sample on the " .. place)
                CheckMana(family, place)
                apply[2](family)
                settle()
                CheckMana(family, place)
                assert(Sample(family) == open, ("%s sample on the %s after %s: %s, was %s"):format(
                    family[1], place, apply[1], Sample(family), open))
                if place == "page" then Page(family, false) else EM2.State.Exit("save"); settle() end
                closed = Sample(family)
                apply[2](family)
                settle()
                assert(Sample(family) == closed, ("%s: %s painted a sample although the %s is closed"):format(family[1], apply[1], place))
            end
        end
    end
    -- Edit Mode's own writers (arrow keys, drag, popup and the bar's buttons) apply directly, not through the apply service.
    assert(EM2.State.Enter("player"))
    settle()
    -- A scoped write must leave other samples alone, even when they are visible.
    local targetBar = core.UF.frames.target.hpBar
    local writes, set = 0, targetBar.SetValue
    targetBar.SetValue = function(bar, ...)
        writes = writes + 1
        return set(bar, ...)
    end
    EM2.Util.ApplySettingsForKeySafe("player")
    targetBar.SetValue = set
    assert(writes == 0, "applying Player repainted the Target sample")
    do
        -- The popup can still refresh the live frame after applying its layout.
        local methods = world.widgets.Methods
        for _, name in ipairs({ "EnableKeyboard", "SetPropagateKeyboardInput", "SetNumeric", "SetTextInsets",
            "SetMaxLetters", "ClearFocus", "SetCursorPosition", "HighlightText", "SetAutoFocus" }) do
            methods[name] = methods[name] or function() end
        end
        methods.HasFocus = methods.HasFocus or function() return false end
        EM2.State.SetUnitKey("target")
        EM2.Popups.Open("target", EM2.Movers.Get("target"))
        local popup
        for _, frame in ipairs(world.widgets.frames) do
            if frame.frameName == "MSUF_EM2_UnitPopup" then popup = frame end
        end
        local target = core.UF.frames.target
        assert(popup and popup.parent == target and popup:IsShown())
        local label, detached = target.hpText:GetText(), db.target.powerBarDetached == true
        local function Toggle()
            popup.detachBtn:GetScript("OnClick")(popup.detachBtn, "LeftButton")
            settle()
            assert(target.hpText:GetText() == label, "detaching or embedding power cleared the Target sample")
        end
        Toggle()
        assert((db.target.powerBarDetached == true) ~= detached)
        Toggle()
        db.target.offsetX = (db.target.offsetX or 0) + 5
        popup._onResetPosition(popup)
        settle()
        assert(target.hpText:GetText() == label, "resetting position cleared the Target sample")
        EM2.UnitPopup.Close()
    end
    for _, key in ipairs({ "target", "focus", "pet", "boss", "arena" }) do
        local unit = (key == "boss" or key == "arena") and key .. "1" or key
        local f = core.Client.SupportsUnit(unit) and db[key].enabled ~= false and core.UF.frames[unit]
        if f and f:IsShown() then
            local function Shown()
                local power = f.targetPowerBar
                return ("name '%s', health '%s' %.2f, power %.2f"):format(tostring(f.nameText:GetText()), tostring(f.hpText:GetText()),
                    Fraction(f.hpBar), power and power:IsShown() and Fraction(power) or 0)
            end
            EM2.State.SetUnitKey(key)
            settle()
            local open = Shown()
            for label, write in pairs({
                ["an arrow key step"] = function() EM2.Nudge.By(1, 0) end,
                ["a toolbar reset"] = function() EM2.HUD.ResetCurrentPosition() end,
                ["an applied position"] = function() EM2.Util.ApplySettingsForKeySafe(key) end,
                ["a full apply"] = function() EM2.Util.ApplyAllSettingsSafe() end,
            }) do
                write()
                assert(Shown() == open, ("%s in Edit Mode lost its sample after %s: %s, was %s"):format(key, label, Shown(), open))
                settle()
                assert(Shown() == open, ("%s in Edit Mode lost its sample later after %s: %s"):format(key, label, Shown()))
            end
        end
    end
    for _, kind in ipairs({ "boss", "arena" }) do
        local pools = core.Castbars.Pools
        local preview = pools.previews[kind]
        if preview then
            local old = db[kind].enabled
            db[kind].enabled = false
            core.Castbars.Config.Invalidate()
            preview:Update()
            local visible = 0
            preview:ForEach(function(bar) if bar:IsShown() then visible = visible + 1 end end)
            assert((visible > 0) == pools.kinds[kind].Enabled(), client .. ": wrong " .. kind .. " previews without frames")
            db[kind].enabled = old
            core.Castbars.Config.Invalidate()
            preview:Update()
        end
    end
    EM2.State.Exit("save")
    settle()
    -- The sample fills the deficit and absorb slots of both families. An opponent that meets the open page keeps its own
    -- absorb when the page paints its samples again.
    for _, family in ipairs(FAMILIES) do
        local conf = db[family[1]]
        conf.textLeft, conf.textCenter, conf.textRight = "DEFICIT", "CURRENTABSORB", "ABSORB"
    end
    core.UF.Config.Refresh()
    for _, family in ipairs(FAMILIES) do assert(core.UF.Apply(family[1])) end
    settle()
    for _, family in ipairs(FAMILIES) do
        local unit = family[1] .. "1"
        local f = core.UF.frames[unit]
        local function Slots() return ("%s | %s | %s"):format(f.hpTextLeft:GetText(), f.hpTextCenter:GetText(), f.hpText:GetText()) end
        for _, place in ipairs({ "page", "Edit Mode" }) do
            if place == "page" then Page(family, true) else assert(EM2.State.Enter("player")); settle() end
            local _, top = f.hpBar:GetMinMaxValues()
            local hp = f.hpBar:GetValue()
            local want = ("-%d | %d + 125000 | 125000"):format(top - hp, hp)
            assert(f.hpText:IsShown() and Slots() == want, ("%s sample on the %s: %s, not %s"):format(unit, place, Slots(), want))
            if place == "page" then Page(family, false) else EM2.State.Exit("save"); settle() end
        end
        Page(family, true)
        Visit(family, true)
        assert(Slots() == "-200 | 800 + 40 | 40", unit .. ": the opponent on the open page shows " .. Slots())
        Public("MSUF_Apply" .. family[3] .. "UnitframePreviewState")(true, "MSUF2_" .. family[1]:upper() .. "_PAGE_CORE")
        settle()
        core.UFText.UpdateHealth(f, "UNIT_HEALTH", unit)
        assert(Slots() == "-200 | 800 + 40 | 40", unit .. ": the opponent after a repeated page preview shows " .. Slots())
        Page(family, false)
        Visit(family, false)
    end
end
-- A unit frame that is switched off stays hidden in Edit Mode. The client evaluates its visibility driver only every
-- 0.2 s (SecureStateDriver.lua), so each Show() of a preview pass would be on the screen until then.
local off = {}
local function SwitchOff(key, ...)
    db[key].enabled = false
    core.UF.Config.Refresh()
    core.UF.Apply(key)
    for _, unit in ipairs({ ... }) do off[#off + 1] = unit end
end
local function StaysHidden(moment)
    for _, unit in ipairs(off) do
        local f = core.UF.frames[unit]
        assert(not f or not f:IsShown(), unit .. " is switched off, but its frame was shown " .. moment)
        assert(not f or not f._msufBossPreviewForced and not f._msufPreviewAnimUnitRestore, unit .. " is switched off, but holds a sample " .. moment)
    end
end
SwitchOff("pettarget", "pettarget")
if core.Client.SupportsUnit("boss1") then SwitchOff("boss", "boss1", "boss2", "boss3", "boss4", "boss5") end
assert(EM2.State.Enter("player"))
settle()
StaysHidden("when Edit Mode opened")
Public("MSUF_RefreshAllIdentityColors")()
settle()
StaysHidden("by a colour change in Edit Mode")
assert(core.UF.frames.targettarget:IsShown(), "a frame that is switched on lost its sample")
SwitchOff("targettarget", "targettarget")
Public("MSUF_RefreshAllIdentityColors")()
settle()
StaysHidden("after it was switched off in Edit Mode")
EM2.State.Exit("save")
settle()
StaysHidden("when Edit Mode closed")
-- A castbar that is switched off or left to Blizzard has no mover, so Edit Mode shows no clickable preview bar for
-- it either. Switching it on while Edit Mode is open brings its preview.
do
    local cb, g = core.Castbars, db.general
    local off = { player = "BLIZZARD", target = "HIDE", focus = "HIDE" }
    if not core.Client.SupportsUnit("focus") then off.focus = nil end
    local function Shown(unit)
        local preview = cb.Frames.Get(unit .. "Preview")
        return preview ~= nil and preview:IsShown()
    end
    local function ExpectOff(moment)
        for unit in pairs(off) do
            assert(not Shown(unit), unit .. ": a switched-off castbar shows its preview bar " .. moment)
            local mover = EM2.Movers.Get("castbar_" .. unit)
            assert(not (mover and mover:IsShown()), unit .. ": a switched-off castbar has a mover " .. moment)
        end
    end
    local function SetBackend(unit, backend)
        cb.Backend.Set(unit, backend, g)
        cb.Core.ApplyCastbarUnitAndSync(unit)
        settle()
    end
    local existing = {}
    for unit in pairs(off) do existing[unit] = cb.Frames[unit .. "Preview"] end
    for _, fresh in ipairs({ false, true }) do
        local name = fresh and " (first preview)" or " (kept preview)"
        for unit, backend in pairs(off) do
            cb.Frames[unit .. "Preview"] = not fresh and existing[unit] or nil
            SetBackend(unit, backend)
        end
        assert(EM2.State.Enter("player"))
        settle()
        ExpectOff("when Edit Mode opened" .. name)
        cb.Previews.UpdatePlayerCastbarPreview()
        ExpectOff("after a preview refresh" .. name)
        for unit in pairs(off) do assert(cb.Previews.PositionCastbarPreviewUnit(unit) == false, unit .. ": positioned a switched-off preview") end
        ExpectOff("after a position pass" .. name)
        for _, test in ipairs({ "SetPlayerCastbarTestMode", "SetTargetCastbarTestMode", "SetFocusCastbarTestMode" }) do
            cb.Previews[test](true, true)
            cb.Previews[test](false, true)
        end
        ExpectOff("after a test cast" .. name)
        for unit, backend in pairs(off) do
            SetBackend(unit, "MSUF")
            assert(Shown(unit), unit .. ": switching the castbar on in Edit Mode did not show its preview" .. name)
            cb.Previews["Set" .. unit:gsub("^%l", string.upper) .. "CastbarTestMode"](true, true)
            assert(cb.Frames.Get(unit .. "Preview").MSUF_testMode == true, unit .. ": no test cast after switching on" .. name)
            SetBackend(unit, backend)
            assert(not Shown(unit), unit .. ": switching the castbar off in Edit Mode kept its preview" .. name)
        end
        EM2.State.Exit("save")
        settle()
        ExpectOff("after Edit Mode closed" .. name)
    end
    for unit in pairs(off) do SetBackend(unit, "MSUF") end
end
-- The boss and arena test cast follows the same rule: a switched-off castbar shows none, and the switched-on one still runs.
for _, kind in ipairs({ "boss", "arena" }) do
    if core.Client.SupportsUnit(kind .. "1") then
        local cb, g = core.Castbars, db.general
        local setTest = cb.Previews[kind == "boss" and "SetBossCastbarTestMode" or "SetArenaCastbarTestMode"]
        local preview = cb.Pools.previews[kind]
        local function Shown()
            for index = 1, preview.maxFrames do
                local frame = preview:Frame(index)
                if frame and frame:IsShown() then return true end
            end
            return false
        end
        local function SetBackend(backend)
            cb.Backend.Set(kind, backend, g)
            cb.Core.ApplyCastbarUnitAndSync(kind)
            settle()
        end
        -- The boss frames were switched off above, and without its frames a kind has no castbars.
        local frames = db[kind].enabled
        db[kind].enabled = true
        core.UF.Apply(kind)
        SetBackend("HIDE")
        for index = 1, preview.maxFrames do cb.Frames.indexed[preview.frameKind][index] = nil end
        assert(EM2.State.Enter("player"))
        settle()
        for _, name in ipairs({ "first preview", "kept preview" }) do
            setTest(true, true)
            assert(not Shown(), kind .. ": a switched-off castbar shows its preview in a test cast (" .. name .. ")")
            setTest(false, true)
            assert(not Shown(), kind .. ": a switched-off castbar shows its preview after a test cast (" .. name .. ")")
            SetBackend("MSUF")
            setTest(true, true)
            assert(Shown() and preview:Frame(1).MSUF_testMode == true, kind .. ": no test cast for a switched-on castbar (" .. name .. ")")
            SetBackend("HIDE")
        end
        setTest(false, true)
        SetBackend("MSUF")
        EM2.State.Exit("save")
        settle()
        db[kind].enabled = frames
        core.UF.Apply(kind)
    end
end
-- Preview off leaves castbars independent. Motion stops only after consecutive empty ticks.
local function CheckMotionTicks(visible, paused, alreadyEmptyTicks)
    local auras = core.MSUF_Auras3
    local refresh, calls = auras.RefreshEditPreview, 0
    auras.RefreshEditPreview = function(...)
        calls = calls + 1
        return refresh(...)
    end
    local ticks = visible and 10 or 7 - (alreadyEmptyTicks or 0)
    for i = 1, ticks do
        local tick = assert(driver:GetScript("OnUpdate"), "Motion stopped before grace or with a visible castbar")
        tick(driver, 0.05)
    end
    auras.RefreshEditPreview = refresh
    assert(calls == 0, "Motion refreshed hidden aura lanes after Preview off")
    assert(animation.IsEnabled() == (visible or paused) and driver:IsShown() == visible
        and (driver:GetScript("OnUpdate") ~= nil) == visible, "Motion ignored its last preview consumer")
end
do
    local cb = core.Castbars
    local kinds = { "player", "target", "focus", "boss", "arena" }
    local function Preview(on)
        core.UF.Preview.SetUnitPage(on)
        Public("MSUF_SyncAllUnitPreviews")()
        settle()
    end
    local function StartMotion()
        assert(EM2.State.Enter("player"))
        settle()
        Public("MSUF_GF_EM2_HidePreview")()
        assert(animation.SetEnabled(true, "edit_mode"))
        settle()
    end
    for _, backend in ipairs({ "MSUF", "HIDE" }) do
        for _, kind in ipairs(kinds) do
            cb.Backend.Set(kind, kind == "player" and backend or "HIDE", db.general)
        end
        cb.Config.Invalidate()
        StartMotion()
        Preview(false)
        local cast = cb.Frames.Get("playerPreview")
        local visible = backend == "MSUF"
        assert((cast and cast:IsVisible() or false) == visible, "unexpected player castbar after Preview off")
        local before = visible and cast.statusBar:GetValue()
        CheckMotionTicks(visible, false)
        if visible then
            assert(cast.statusBar:GetValue() ~= before, "Motion no longer advanced the visible castbar")
        else
            Preview(true)
            assert(animation.SetEnabled(true, "edit_mode") and driver:GetScript("OnUpdate"), "Motion did not restart")
        end
        EM2.State.Exit("save")
        settle()
        assert(not driver:GetScript("OnUpdate"), "Motion stayed active after exit")
    end

    -- Selection Only pauses samples temporarily, including across a long external selection.
    local external = env.CreateFrame("Frame", nil, env.UIParent)
    external:SetSize(80, 40)
    external:SetPoint("CENTER")
    assert(core.EditModeAPI.RegisterElement("MotionTest", {
        id = "sample", label = "Sample", getFrame = function() return external end,
        getPosition = function() return { x = 0, y = 0 } end, setPosition = function() return true end,
    }))
    local function Select(key)
        assert(EM2.Focus.SetSelection(key, "placement", nil, { menu = false }))
        settle()
    end
    local function Advance(bar)
        local before, changed = bar:GetValue(), false
        for i = 1, 20 do
            local tick = assert(driver:GetScript("OnUpdate"), "independent preview did not wake Motion")
            tick(driver, 0.05)
            changed = changed or bar:GetValue() ~= before
        end
        assert(changed and not core.UF.Preview.State.unitPage,
            "independent preview froze or resumed the unit samples")
    end
    local anchor = env.CreateFrame("Frame", nil, env.UIParent)
    anchor:SetSize(200, 200)
    anchor:SetPoint("CENTER")
    local function Party(hideParent)
        anchor:Show()
        core.GF.SetPreviewAnchor("party", anchor)
        assert(core.GF.ShowPreview("party", 5, { immediate = true }))
        settle()
        local party = assert(core.GF._previewFrames.party[1], "no party sample")
        assert(anchor:IsVisible() and party:IsVisible(), "party sample hidden")
        Advance(party.hpBar or party.Health or party.health)
        if hideParent then
            anchor:Hide()
            assert(party:IsShown(), "child should still be shown under a hidden anchor")
            CheckMotionTicks(false, true)
        end
        core.GF.HidePreview("party")
        core.GF.SetPreviewAnchor("party", nil)
        settle()
    end
    local function PlayerCast(backend)
        cb.Backend.Set("player", backend, db.general)
        cb.Core.ApplyCastbarUnitAndSync("player")
        settle()
    end
    core.GF.EnsureDB()
    local partyConf = core.GF.GetConf("party")
    local enabled = partyConf.enabled
    partyConf.enabled = true
    for _, action in ipairs({ "return", "disable", "exit", "combat" }) do
        StartMotion()
        EM2.Movers.SetSelectionOnly(true)
        Select("external:motiontest:sample")
        assert(not core.UF.Preview.State.unitPage, "external selection did not pause Preview")
        if action == "return" then Party() end
        CheckMotionTicks(false, true)
        if action == "return" then
            Party(true)
            PlayerCast("MSUF")
            local cast = cb.Frames.Get("playerPreview")
            assert(cast and cast:IsVisible(), "no player castbar after enabling backend")
            Advance(cast.statusBar)
            PlayerCast("HIDE")
            CheckMotionTicks(false, true)
        end
        if action == "combat" then
            world:EnterCombat()
            settle()
            world:LeaveCombat()
        else
            if action ~= "exit" then
                if action == "disable" then assert(animation.Toggle("edit_mode")) end
                Select("player")
                assert(core.UF.Preview.State.unitPage, "returning from external selection lost Preview")
                local tick = driver:GetScript("OnUpdate")
                if action == "return" then
                    local elapsed = animation.Elapsed()
                    assert(tick, "Motion did not resume with Preview")(driver, 0.05)
                    assert(animation.Elapsed() > elapsed, "resumed Motion did not advance")
                else
                    assert(not tick and not animation.IsEnabled(), "explicit Motion off was undone")
                end
            end
            EM2.State.Exit("save")
        end
        settle()
        assert(not animation.IsEnabled() and not driver:GetScript("OnUpdate"), "paused Motion survived " .. action)
    end
    partyConf.enabled = enabled
    assert(core.EditModeAPI.UnregisterElement("MotionTest", "sample"))
    for _, kind in ipairs(kinds) do cb.Backend.Set(kind, "MSUF", db.general) end
    cb.Config.Invalidate()
end
-- Unit Frames off also owns the fake Edit Mode samples. A late preview refresh
-- must not show aura lanes or Player/Target/Focus castbars after entering Edit
-- Mode with the system already stopped.
db.general.castbarPlayerPreviewEnabled = true
db.general.playerCastbarTestMode, db.general.targetCastbarTestMode, db.general.focusCastbarTestMode = true, true, true
assert(core.Lifecycle.SetSystemWantedOff("unitframes", true), "Unit Frames off refused the Edit Mode sample check")
assert(EM2.State.Enter("player"), "Unit Frames off preview setup could not enter Edit Mode")
settle()
Public("MSUF_GF_EM2_HidePreview")()
assert(animation.SetEnabled(true, "edit_mode"))
settle()
-- StartDriver already ran the first empty tick synchronously.
CheckMotionTicks(false, false, 1)
local auraEdit = core.MSUF_Auras3.EditMode
core.Castbars.Previews.UpdatePlayerCastbarPreview()
for _, kind in ipairs({ "player", "target", "focus" }) do
    local preview = core.Castbars.Frames.Get(kind .. "Preview")
    assert(not (preview and preview:IsShown()), kind .. ": castbar sample appeared after entering Edit Mode with Unit Frames stopped")
end
core.Castbars.Previews.SetPlayerCastbarTestMode(true, true)
core.Castbars.Previews.SetTargetCastbarTestMode(true, true)
core.Castbars.Previews.SetFocusCastbarTestMode(true, true)
core.Castbars.Previews.UpdatePlayerCastbarPreview()
for unit, byKind in pairs(auraEdit.groups or {}) do
    for kind, group in pairs(byKind) do
        assert(not (group and group.IsShown and group:IsShown()), unit .. "/" .. tostring(kind) .. ": aura sample stayed visible after Unit Frames stopped")
    end
end
core.MSUF_Auras3.RefreshEditPreview()
for unit, byKind in pairs(auraEdit.groups or {}) do
    for kind, group in pairs(byKind) do
        assert(not (group and group.IsShown and group:IsShown()), unit .. "/" .. tostring(kind) .. ": aura sample returned from a refresh while Unit Frames were stopped")
    end
end
core.Castbars.Previews.UpdatePlayerCastbarPreview()
for _, kind in ipairs({ "player", "target", "focus" }) do
    local preview = core.Castbars.Frames.Get(kind .. "Preview")
    assert(not (preview and preview:IsShown()), kind .. ": castbar sample returned from a refresh while Unit Frames were stopped")
end
print("PASS " .. client .. ": empty unit samples, opponent samples per options, live target changes, chosen status art, external resume, save and combat exit")
