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
env.UnitClass = function() return "Hunter", "HUNTER", 3 end
env.UnitExists = function(u) return live[u] end
env.UnitName = function(u) if live[u] then return "Real" .. u end end
env.UnitIsConnected = env.UnitExists
env.UnitHealth = function(u) return live[u] and 800 or 0 end
env.UnitHealthMax = function(u) return live[u] and 1000 or 0 end
env.UnitHealthPercent = function(u) return live[u] and 80 or 0 end
env.UnitPower = function(u) return live[u] and 50 or 0 end
env.UnitPowerMax = function(u) return live[u] and 100 or 0 end
env.UnitPowerPercent = function(u) return live[u] and 50 or 0 end
env.UnitHasPowerType = function(u) return live[u] == true end
env.UnitLevel = function(u) return live[u] and 60 or 0 end
env.AbbreviateLargeNumbers = tostring
env.AbbreviateNumbers = tostring
env.BreakUpLargeNumbers = tostring
-- A target the player meets last: it fights and is being resurrected.
local fighting
env.UnitAffectingCombat = function(u) return u == "target" and fighting == true end
env.UnitHasIncomingResurrection = env.UnitAffectingCombat
env.UnitIsPlayer = env.UnitAffectingCombat
env.C_Texture.GetAtlasInfo = function() if client == "Mainline" or client == "Forever" then return { width = 32, height = 32 } end end
env.C_PetInfo = { GetPetHappiness = function() return 3, 1.25, 0 end }
world:Boot()
local failure = world:FirstFailure()
assert(not failure, failure and failure.message)
local function Public(name) return core.PublicGlobals[name] or env[name] end
for _, unit in ipairs(core.UF.unitOrder) do env[core.UF.FrameName(unit)] = false end
Public("MSUF_InitProfiles")()
local db = env.MSUF_DB
local units = { "player", "target", "pet", "pettarget", "focus", "targettarget", "focustarget", "boss1", "boss2", "boss3", "arena1", "arena2" }
for _, unit in ipairs(units) do
    if core.Client.SupportsUnit(unit) then
        local conf = db[unit:match("^boss") or unit:match("^arena") or unit]
        conf.enabled = true
        if unit == "targettarget" then conf.showName = false end
    end
end
db.target.powerHideMissingResource = true
db.target.combatStateIndicatorSymbol, db.target.incomingResIndicatorSymbol = "weapon_axes_crossed", "resurrection_ankh"
local CAST_FORMATS = { player = "ELAPSED_MAX", target = "MAX_CURRENT", focus = "ELAPSED", boss = "CURRENT_MAX", arena = "MAX_ELAPSED" }
for kind, field in pairs({ player = "castbarPlayerTimeFormat", target = "castbarTargetTimeFormat", focus = "castbarFocusTimeFormat",
    boss = "bossCastTimeFormat", arena = "arenaCastTimeFormat" }) do
    db.general[field] = CAST_FORMATS[kind]
end
local CAST_ICONS = { player = false, target = true, focus = true, boss = false, arena = true }
db.general.castbarPlayerShowIcon, db.general.showBossCastIcon = false, false
core.UF.Factory.SpawnAll()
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
for _, unit in ipairs(units) do
    if core.Client.SupportsUnit(unit) then
        if live[unit] then Live(unit)
        elseif unit == "arena2" then
            assert(core.UF.frames[unit]._msufArenaPreviewForced, "missing arena sample")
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
live.target = true
Public("MSUF_EM2_ReforcePreviewFrames")()
settle()
Live("target")
local animation = core.PreviewAnimation
assert(animation.SetEnabled(true, "edit_mode"))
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
        live[unit] = nil
        world:FireEvent(change[2], unit, "cleared")
        settle()
        local f = core.UF.frames[unit]
        assert(f._msufBossPreviewForced or f._msufArenaPreviewForced, unit .. ": missing sample on departure")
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
world:FireEvent("UNIT_TARGET", "pet")
settle()
Outside()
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
print("PASS " .. client .. ": empty unit samples, live target changes, chosen status art and switches, frames switched off, save and combat exit")
