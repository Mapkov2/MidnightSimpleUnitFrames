-- classpower_controller_state_smoke.lua <root>
-- What the ClassPower controller and its Balance runtime keep, drop and repaint when one setting changes, on the real
-- Mainline stack (classpower_world.lua). Each section boots its own character.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local World = dofile(root .. "/tools/tests/classpower_world.lua")

local function Near(a, b) return type(a) == "number" and math.abs(a - b) < 1e-6 end
local function Start(class, spec, primary, bars, hooks)
    hooks = hooks or {}
    local before = hooks.beforeLoad
    hooks.beforeLoad = function(...)
        Enum = Enum or {}
        Enum.PowerType = Enum.PowerType or { Mana = 0, LunarPower = 8 }
        MSUF_RefreshPlayerPowerBar = function() end
        -- The unit frame engine is not loaded here and the extra health bar stays off.
        MSUF_NS.UFBarTextCommon = setmetatable({ UF = MSUF_NS.UF }, { __index = function() return function() error("unexpected health paint") end end })
        MSUF_NS.Lifecycle = { OwnSystemFrame = function(_, frame) return frame end, SystemOff = function() return false end,
            OnSystemStop = function() end }
        MSUF_NS.Client.SupportsUnit = function() return true end
        -- The names the files ask for (IRONFUR, CHARGED, prediction resources) are Midnight ones.
        MSUF_NS.Client.SupportsClassResource = function() return hooks.client == nil end
        if before then before(...) end
    end
    return World.Start(root, hooks.client or "Mainline", class, spec, primary, bars, hooks)
end

-- Balance Druid: the Eclipse color and the Astral Power prediction belong to a bar that shows Astral Power.
do
    local SOLAR, WRATH = 1233346, 190984
    local ASTRAL, MANA = { 0.3, 0.52, 0.9 }, { 0, 0, 1 }
    local bar
    local t = Start("DRUID", 1, 8, nil, { beforeLoad = function()
        UnitHasPowerType = function() return true end
        C_UnitAuras.GetPlayerAuraBySpellID = function(id)
            if id == SOLAR then return { spellId = id, auraInstanceID = 77, expirationTime = GetTime() + 15 } end
        end
        -- What the Power element does on an ownership change: its own color and stamp for the displayed resource.
        MSUF_RefreshPlayerPowerBar = function()
            local color = MSUF_NS.ClassPowerOwnership.displayMana and MANA or ASTRAL
            bar._msufR, bar._msufG, bar._msufB, bar._msufA = color[1], color[2], color[3], 1
            bar:SetStatusBarColor(color[1], color[2], color[3], 1)
        end
    end })
    local player = t.ns.UF.GetFrame("player")
    bar = CreateFrame("StatusBar", nil, player)
    bar:SetStatusBarTexture("x")
    bar:SetSize(200, 10)
    player.targetPowerBar = bar
    MSUF_RefreshPlayerPowerBar()
    local overlay
    local create = bar.CreateTexture
    function bar:CreateTexture(...) overlay = create(self, ...) return overlay end
    local balance
    for _, frame in ipairs(t.env.frames) do
        if frame ~= t.eventFrame and frame.events and frame.events.UNIT_AURA and frame.events.UPDATE_SHAPESHIFT_FORM then balance = frame end
    end
    assert(balance, "the Balance runtime did not bind its events")
    local function Cast() balance.scripts.OnEvent(balance, "UNIT_SPELLCAST_START", "player", "Cast-A", WRATH) end
    local function Painted(color) return Near(bar.color[1], color[1]) and Near(bar.color[3], color[3]) end
    local function Select(source)
        MSUF_DB.player = { playerPowerSource = source }
        MSUF_ClassPower_Apply({ full = true, cdm = true })
    end
    local solar = { 0.82, 0, 0.25 }
    Select("AUTO")
    Cast()
    assert(Painted(solar) and overlay and overlay:IsShown(), "Solar Eclipse or the Wrath prediction is missing on Astral Power")
    Select("MANA")
    assert(t.ns.ClassPowerOwnership.displayMana == true, "the fixture did not select Mana")
    assert(Painted(MANA), "the Eclipse color covers the selected Mana")
    assert(not overlay:IsShown(), "the Astral Power prediction stayed on the Mana bar")
    assert(not balance.events.UNIT_SPELLCAST_START and not balance.events.UNIT_AURA, "a Mana bar still listens for Astral Power")
    Select("AUTO")
    Cast()
    assert(Painted(solar) and overlay:IsShown(), "Automatic did not bring the Eclipse color and the prediction back")
    local length = overlay:GetWidth()
    for dir, edge in pairs({ lr = "LEFT/RIGHT", rl = "RIGHT/LEFT", bt = "BOTTOM/TOP", tb = "TOP/BOTTOM" }) do
        local power = {}
        t.ns.UF.Shared.ResolvePowerFill(power, dir, false, false)
        bar._msufReverseFill = power.reverse
        bar._msufPowerOrientation = power.vertical and "VERTICAL" or "HORIZONTAL"
        bar:SetSize(power.vertical and 4 or 200, power.vertical and 200 or 4)
        Cast()
        local a, relative, b = overlay:GetPoint()
        assert(overlay:IsShown() and relative == bar:GetStatusBarTexture() and a .. "/" .. b == edge, dir .. " prediction edge")
        assert(Near(overlay:GetWidth(), power.vertical and 4 or length) and Near(overlay:GetHeight(), power.vertical and length or 4),
            dir .. " prediction size")
    end
end
print("classpower_controller_state_smoke: Balance on selected Mana PASS")

local function StartManaEdit()
    local listeners = {}
    local t = Start("DRUID", 1, 8, { showAltMana = true }, { afterCollaborators = function()
        MSUF_NS.ExportPublic("MSUF_RegisterAnyEditModeListener", function(fn) listeners[#listeners + 1] = fn end)
    end })
    local am = World.Upvalue(World.Upvalue(t.module.Enable, "FullRefresh"), "AM")
    local events = t.eventFrame.events
    assert(am.visible and events.UNIT_MAXPOWER)
    MSUF_UnitEditModeActive = true
    for _, fn in ipairs(listeners) do fn(true) end
    MSUF_ClassPower_Apply({ full = true })
    assert(not am.visible and not events.UNIT_POWER_FREQUENT)
    return t, am, events, listeners
end

do
    local t, am, events, listeners = StartManaEdit()
    MSUF_NS.Lifecycle.SystemOff = function(system) return system == "unitframes" end
    t.module.Disable()
    assert(not am.visible and not events.UNIT_POWER_FREQUENT and not events.UNIT_MAXPOWER)
    MSUF_UnitEditModeActive = false
    for _, fn in ipairs(listeners) do fn(false) end
    assert(not am.visible and not events.UNIT_POWER_FREQUENT and not events.UNIT_MAXPOWER, "Edit Mode restarted disabled Mana")
end

do
    local t, am, events, listeners = StartManaEdit()
    MSUF_UnitEditModeActive = false
    for _, fn in ipairs(listeners) do fn(false) end
    assert(am.visible and events.UNIT_POWER_FREQUENT and events.UNIT_MAXPOWER, "no Mana events after Edit Mode")
    MSUF_ClassPower_Apply({ anchor = true, syncNow = false })
    t.S.shards = 4
    t.onEvent(t.eventFrame, "UNIT_POWER_FREQUENT", "player", "MANA")
    assert(am._currentValue == 4, "restored Mana bar is frozen")
    local default = am.bar.color[1]
    MSUF_DB.general.classPowerColorOverrides = { MANA = { 0.8, 0.7, 0.6 } }
    MSUF_ClassPower_Apply({ colors = true, playerHP = true })
    local rgb = am.bar.color
    assert(Near(rgb[1], 0.8) and Near(rgb[2], 0.7) and Near(rgb[3], 0.6), "Mana fill ignored a color change")
    MSUF_DB.general.classPowerColorOverrides.MANA = nil
    MSUF_ClassPower_Apply({ colors = true, playerHP = true })
    assert(Near(am.bar.color[1], default), "Mana fill ignored color reset")
    print("classpower_controller_state_smoke: Mana colors PASS")
end
print("classpower_controller_state_smoke: Edit Mode exit PASS")

do
    local t = Start("HUNTER", 3, 2, { classPowerHeight = 4 }, { beforeLoad = function()
        C_SpellBook.IsSpellKnown = function(id) return id == 260285 end
    end })
    local cast = World.Dispatcher(t, "UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-A", 259489)
    cast()
    local cp, expiry = t.CP, t.CP.spExpires
    assert(cp.spStacks == 1 and expiry > GetTime())
    MSUF_DB.bars.classPowerHeight = 5
    MSUF_ClassPower_Apply({ full = true, cdm = true })
    assert(cp.spStacks == 1 and cp.spExpires == expiry, "resizing lost Tip of the Spear")
    cast()
    assert(cp.spStacks == 2)
    t.module.Disable()
    t.module.Enable()
    assert(cp.spStacks == 0 and not cp.spExpires, "reactivation kept untracked stacks")
end
print("classpower_controller_state_smoke: Tip of the Spear PASS")

do
    local t = Start("MAGE", 1, World.PT.MANA)
    local builders = t.ns.Require("MSUF_CP_CONST", "resource color test").BuilderRegistry("MSUF_CP_CORE_BUILDERS")
    local createColors = assert(builders.CONTROLLER_COLORS, "controller color builder fixture missing")
    local colors = createColors({ _cpDB = MSUF_DB, POWER_TYPE_TOKENS = { [19] = "ESSENCE" } })
    assert(colors and colors.ResolveClassPowerColor, "controller color resolver fixture missing")
    local expected = {
        ICICLES = { 0.50, 0.80, 1.00 }, TIP_OF_THE_SPEAR = { 0.60, 0.80, 0.20 },
        SOUL_FRAGMENTS_VENG = { 0.34, 0.06, 0.46 }, WHIRLWIND = { 0.20, 0.80, 0.20 },
    }
    for token, color in pairs(expected) do
        local r, g, b = colors.ResolveClassPowerColor(token)
        assert(Near(r, color[1]) and Near(g, color[2]) and Near(b, color[3]),
            "factory class resource color mismatch: " .. token)
    end
    MSUF_DB.general.powerColorOverrides = { ESSENCE = { .2, .3, .4 } }
    colors.InvalidateCaches()
    local r, g, b = colors.ResolveClassPowerColor("ESSENCE")
    assert(Near(r, .2) and Near(g, .3) and Near(b, .4), "ESSENCE ignored its explicit power color override")
    colors.InvalidateCaches()
    r, g, b = colors.ResolveClassPowerColor(19)
    assert(Near(r, .2) and Near(g, .3) and Near(b, .4), "numeric ESSENCE token ignored its explicit power color override")
    MSUF_DB.general.powerColorOverrides = nil
    colors.InvalidateCaches()
    r, g, b = colors.ResolveClassPowerColor("ESSENCE")
    assert(Near(r, .8) and Near(g, .8) and Near(b, .8), "ESSENCE reset did not return to its default")
end
print("classpower_controller_state_smoke: resource colors PASS")

do
    local t = Start("ROGUE", 1, World.PT.ComboPoints)
    local apply = t.CP.ApplyFontsPublic
    local config = assert(World.Upvalue(apply, "CPConfig"), "controller config test seam missing")
    local refresh, style = config.RefreshConfig, t.CP.outputs.Style
    local refreshed, targetStyleRan = false, false
    config.RefreshConfig = function(...) refreshed = true return refresh(...) end
    t.CP.outputs.Style = function(...)
        assert(refreshed, "target class resource style ran before the new font size was compiled")
        targetStyleRan = true
        return style(...)
    end
    MSUF_DB.bars.classPowerFontSize = 27
    local ok, err = pcall(apply)
    config.RefreshConfig, t.CP.outputs.Style = refresh, style
    assert(ok, err)
    assert(targetStyleRan, "target class resource style did not run during the font refresh")
end
print("classpower_controller_state_smoke: target resource font refresh order PASS")

do
    local t = Start("ROGUE", 1, World.PT.ComboPoints)
    local owner = t.ns.UF.GetFrame("player")
    local region = CreateFrame("Frame", nil, owner)
    local bars = { resourceExtraIndependentVisibility = true }
    owner:SetScale(1.25)
    t.ns.ResourceVisibility.Bind(region, owner, bars, "resourceExtra", "extra")
    assert(math.abs(region:GetScale() - 1.25) < 1e-6, "independent resource did not inherit the Player scale")
    owner:SetScale(1.5)
    assert(t.CP.RefreshLayoutCurrent(true), "the class resource scale refresh did not run")
    assert(math.abs(region:GetScale() - 1.5) < 1e-6, "an independent resource kept its old scale after Frame Scale changed")
    t.ns.ResourceVisibility.Unbind(region)
end
print("classpower_controller_state_smoke: independent resource scale PASS")

do
    local t = Start("EVOKER", 3, 0, { showEbonMight = false })
    local builders = t.ns.Require("MSUF_CP_CONST", "resource style test").BuilderRegistry("MSUF_CP_CORE_BUILDERS")
    local style = builders.CREATE_EBON_STYLE(t.CP, { bars = {}, colorByType = true }, function() return .8, .1, .2 end)
    MSUF_DB.general.colorPowerTextByType = false
    local font = style()
    MSUF_DB.general.colorPowerTextByType = true
    MSUF_DB.player = { fontStyle = { colorPowerTextByType = true }, colorPowerTextByType = false }
    local selected = style()
    assert(selected.textR == font.textR and selected.textG == font.textG, "Ebon Might ignored Player font color")
    MSUF_DB.player.colorPowerTextByType = true
    assert(style().textR == .8)
    MSUF_DB.player = {}
    assert(style().textR == .8)

    local player = t.ns.UF.GetFrame("player")
    local host = CreateFrame("StatusBar", nil, player)
    local power = {}
    player.targetPowerBar, player.MSUFSpec, t.CP._pf = host, { power = power }, player
    local function Frame(kind, name, parent)
        local f = CreateFrame(kind, name, parent)
        function f:SetOrientation(axis) self.axis, self.flips = axis, (self.flips or 0) + 1 end
        function f:SetReverseFill(reversed) self.reversed, self.edges = reversed, (self.edges or 0) + 1 end
        return f
    end
    local function Sensor(parent, _, _, initialize)
        local slot = CreateFrame("Frame", nil, parent)
        function slot:SetDurationBar(bar)
            assert(bar.axis == "VERTICAL" and bar.reversed == true, "wrong direction at native registration")
        end
        function slot:SetDurationText() end
        initialize(slot)
        return slot
    end
    local ebon = builders.EBON_MIGHT({ CP = t.CP, EBON = { SPELL_ID = 395152 }, GetStyle = style,
        GetHost = function() return host end, CreateFrame = Frame, CreateSensor = Sensor })
    power.vertical, power.reverse = true, true
    assert(ebon.SetActive(true))
    local bar = t.CP.ebonNativeBar
    assert(ebon.RefreshStyle() and bar.flips == 1 and bar.edges == 1, "unchanged direction rewritten")
    for _, dir in ipairs({ "bt", "lr", "rl", "tb" }) do
        power.vertical, power.reverse = dir == "bt" or dir == "tb", dir == "rl" or dir == "tb"
        assert(ebon.RefreshStyle())
        assert(bar.axis == (power.vertical and "VERTICAL" or "HORIZONTAL") and bar.reversed == power.reverse, dir)
    end
    local oldCombat = InCombatLockdown
    InCombatLockdown = function() return true end
    power.vertical, power.reverse = false, false
    assert(not ebon.RefreshStyle() and t.CP.ebonStyleRetryPending and bar.axis == "VERTICAL" and bar.reversed)
    InCombatLockdown = oldCombat
    assert(ebon.RefreshStyle() and not t.CP.ebonStyleRetryPending and bar.axis == "HORIZONTAL" and not bar.reversed)
    host._msufPowerShapeActive, host._msufPowerOrientation = true, "VERTICAL"
    assert(ebon.RefreshStyle() and bar.axis == "VERTICAL", "detached shape lost its native axis")
    power.fillOverride = true
    assert(ebon.RefreshStyle() and bar.axis == "HORIZONTAL", "explicit direction lost to shape")
end
do
    local t = Start("EVOKER", 3, 0, { showEbonMight = true, showClassPower = true }, {
        afterCollaborators = function()
            local player = MSUF_NS.UF.GetFrame("player")
            player.targetPowerBar = CreateFrame("StatusBar", nil, player)
            player.MSUFSpec = { power = {} }
            local auras = MSUF_NS.Require("MSUF_Auras3", "Ebon mount")
            function auras.CreateClassPowerAuraSensor(host, _, _, initialize)
                local slot = CreateFrame("Frame", nil, host)
                function slot:SetDurationText() end
                function slot:SetDurationBar(bar)
                    function bar:SetOrientation(axis) self.seen = axis end
                end
                initialize(slot)
                return slot
            end
        end,
    })
    local player = t.ns.UF.GetFrame("player")
    local mount = t.ns.Require("MSUF_ClassPower_MountEbonMight", "Ebon mount")
    local combat = InCombatLockdown
    InCombatLockdown = function() return true end
    player.MSUFSpec.power.vertical = true
    assert(mount(player.targetPowerBar))
    assert(t.CP.ebonStyleRetryPending and t.eventFrame.events.PLAYER_REGEN_ENABLED, "mount lost combat-end restyle")
    InCombatLockdown = combat
    t.onEvent(t.eventFrame, "PLAYER_REGEN_ENABLED")
    assert(t.CP.ebonNativeBar.seen == "VERTICAL" and not t.CP.ebonStyleRetryPending)
    assert(not t.eventFrame.events.PLAYER_REGEN_ENABLED, "mount left regen bound")
end
print("classpower_controller_state_smoke: Ebon Might PASS")

-- Colors lists Maelstrom Power (Elemental) and Maelstrom Weapon (Enhancement) as two resources; the client names both powers
-- MAELSTROM. A profile that colored only Maelstrom Weapon keeps that look on the Elemental bar.
do
    local general
    local function Paint(t, fill, back, when)
        MSUF_ClassPower_Apply({ colors = true, playerHP = true })
        local bar = t.CP.bars[1]
        for i = 1, 3 do
            assert(Near(bar.color[i], fill[i]), ("%s: fill channel %d is %s"):format(when, i, tostring(bar.color[i])))
            assert(Near(t.CP.visual[({ "bgR", "bgG", "bgB" })[i]], back[i]), when .. ": wrong background")
        end
    end
    local power, weapon, plain = { .9, .2, .1 }, { .1, .8, .2 }, { .3, .4, .5 }
    local powerBg, weaponBg, black = { .4, .5, .6 }, { .15, .25, .35 }, { 0, 0, 0 }
    local t = Start("SHAMAN", 1, 0, { showEleMaelstrom = true })
    local k = t.ns.Require("MSUF_CP_CONST", "resource color test")
    local reads = 0
    local tokens = setmetatable({}, { __index = function(_, key)
        reads = reads + 1
        return k.POWER_TYPE_TOKENS[key]
    end })
    local db = { general = {} }
    local colors = k.BuilderRegistry("MSUF_CP_CORE_BUILDERS").CONTROLLER_COLORS({ scene = true, _cpDB = db, POWER_TYPE_TOKENS = tokens })
    local fill, back = colors.ResolveClassPowerColor, colors.ResolveClassPowerBgColor
    local aliases = 0
    setmetatable(k.CLASS_COLOR_TOKENS, { __index = function() aliases = aliases + 1 end })
    fill(4)
    assert(aliases == 0, "missing fill overrides triggered an alias lookup")
    assert(back("SOUL_FRAGMENTS") == 0 and back("SOUL_FRAGMENTS_META") == 0)
    assert(aliases == 0, "missing background overrides triggered a Meta alias lookup")

    db.colorOverrides = { MAELSTROM = weapon, COMBO_POINTS = { 0, .2, .3 } }
    db.bgColorOverrides = { MAELSTROM = weaponBg, SOUL_FRAGMENTS_META = { r = 0, g = .4, b = .5 } }
    colors.InvalidateCaches()
    -- These four cold reads need only the resolvers in this module. OverrideRGB belongs to Constants.
    local source = debug.getinfo(fill, "S").source
    local calls = 0
    debug.sethook(function()
        if debug.getinfo(2, "S").source == source then calls = calls + 1 end
    end, "c")
    local r, g, b = fill(4)
    assert(r == 0 and g == .2 and b == .3)
    r, g, b = back("SOUL_FRAGMENTS_META")
    assert(r == 0 and g == .4 and b == .5)
    fill("SOUL_FRAGMENTS")
    back("SOUL_FRAGMENTS")
    debug.sethook()
    assert(calls == 4, "cold resource colors without an alias used extra calls: " .. calls)
    aliases = 0
    reads = 0
    fill("SOUL_FRAGMENTS")
    back("SOUL_FRAGMENTS")
    setmetatable(k.CLASS_COLOR_TOKENS, nil)
    assert(reads == 0 and aliases == 0, "warm resource colors repeated token or alias lookups: " .. (reads + aliases))

    -- Maelstrom Weapon uses the event token directly. Count only the two cold color lookups, excluding the token probe.
    local ticks = 0
    debug.sethook(function()
        if debug.getinfo(2, "S").source == source then ticks = ticks + 1 end
    end, "", 1)
    local fillR = fill("MAELSTROM_WEAPON")
    local backR = back("MAELSTROM_WEAPON")
    debug.sethook()
    assert(fillR == weapon[1] and backR == weaponBg[1])
    assert(ticks > 0 and ticks <= 68, "resource colors without an alias: " .. ticks .. " VM instructions")

    fill(999)
    back(999)
    tokens[999] = "MAELSTROM"
    assert(fill(999) == weapon[1] and back(999) == weaponBg[1], "unmapped resource cached its fallback")
    assert(fill(11) == weapon[1] and back(11) == weaponBg[1])
    assert(back("MAELSTROM_POWER") == 0, "literal entry inherited Elemental's legacy fallback")
    db.colorOverrides.MAELSTROM_POWER, db.bgColorOverrides.MAELSTROM_POWER = power, powerBg
    colors.ResetTokens()
    assert(fill(11) == power[1] and back(11) == powerBg[1])
    assert(fill("MAELSTROM_WEAPON") == weapon[1] and back("MAELSTROM_WEAPON") == weaponBg[1])
    assert(fill(11) == power[1] and back(11) == powerBg[1])

    general = MSUF_DB.general
    assert(t.CP.powerType == 11 and t.CP.visible, "the fixture shows no Elemental Maelstrom bar")
    general.powerColorOverrides = { MAELSTROM = plain }
    Paint(t, plain, black, "Elemental, only Power Bar Colors")
    general.classPowerColorOverrides, general.classPowerBgColorOverrides = { MAELSTROM = weapon }, { MAELSTROM = weaponBg }
    Paint(t, weapon, weaponBg, "Elemental, only Maelstrom Weapon")
    general.classPowerColorOverrides.MAELSTROM_POWER, general.classPowerBgColorOverrides.MAELSTROM_POWER = power, powerBg
    t.S.inCombat = true
    Paint(t, power, powerBg, "Elemental, Maelstrom Power")
    t.S.inCombat = false
    -- The client reports this resource as MAELSTROM, whatever its color is called.
    t.S.shards = 4
    t.onEvent(t.eventFrame, "UNIT_POWER_FREQUENT", "player", "MAELSTROM")
    assert(t.CP.bars[1].value == 4, "the Elemental bar no longer follows its power event")

    t = Start("SHAMAN", 2, 0, nil)
    assert(t.CP.powerType == "MAELSTROM_WEAPON", "the fixture shows no Maelstrom Weapon")
    MSUF_DB.general.classPowerColorOverrides = { MAELSTROM = weapon, MAELSTROM_POWER = power }
    MSUF_DB.general.classPowerBgColorOverrides = { MAELSTROM = weaponBg, MAELSTROM_POWER = powerBg }
    Paint(t, weapon, weaponBg, "Enhancement")
end
print("classpower_controller_state_smoke: Maelstrom colors PASS")

-- "Displayed resource" = Mana holds only while the player has a Mana pool: a Mistweaver has one, the other Monks do not.
for _, case in ipairs({ { "Windwalker, class resource off", 3, { showClassPower = false } },
    { "Brewmaster, class resource off", 1, { showClassPower = false } }, { "Brewmaster, Stagger off", 1, { showStagger = false } } }) do
    local label, shown = case[1], nil
    local t = Start("MONK", 2, 0, case[3], { beforeLoad = function(_, S)
        UnitHasPowerType = function(_, power) return power ~= 0 or S.spec == 2 end
        -- What the Power element does on an ownership change: it repaints Player Power for the displayed resource.
        MSUF_RefreshPlayerPowerBar = function()
            shown = MSUF_NS.ClassPowerOwnership.displayMana and "Mana" or S.primary == 0 and "Mana" or "Energy"
        end
    end })
    MSUF_DB.player = { playerPowerSource = "MANA" }
    MSUF_ClassPower_Apply({ full = true })
    assert(t.ns.ClassPowerOwnership.displayMana == true, label .. ": a Mistweaver does not show the chosen Mana")
    local bound = t.eventFrame.events
    t.S.spec, t.S.primary = case[2], 3
    for _, event in ipairs({ "UNIT_DISPLAYPOWER", "PLAYER_SPECIALIZATION_CHANGED", "PLAYER_TALENT_UPDATE" }) do
        if bound[event] then t.onEvent(t.eventFrame, event, "player") end
    end
    t.env:RunTimers()
    assert(t.ns.ClassPowerOwnership.displayMana ~= true and shown == "Energy",
        label .. ": Player Power stays an empty Mana bar after the change from Mistweaver")
    MSUF_DB.player = nil
end
print("classpower_controller_state_smoke: Mana source without a Mana pool PASS")

-- Resource marks on a Brewmaster's class resource. Stagger is no power type (Enum.PowerType starts at 0): the bar runs from 0 to
-- the player's maximum health, and so do its marks and their threshold color. The fixture answers a power API that is asked for
-- it with Energy.
do
    local red = { 1, 0, 0 }
    local marks = {
        { enabled = true, target = "CLASS", resource = "ALL", mode = "PERCENT", value = 45, threshold = true, direction = "ABOVE", color = red },
    }
    local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
    local energy, staggerReads, maxReads = 50, 0, 0
    local boundUnits = {}
    local t = Start("MONK", 1, 3, { resourceMarks = marks }, { beforeLoad = function(env)
        local register = env.Methods.RegisterUnitEvent
        env.Methods.RegisterUnitEvent = function(frame, event, ...)
            boundUnits[event] = table.concat({ ... }, "+")
            return register(frame, event, ...)
        end
        local stagger, health = UnitStagger, UnitHealthMax
        UnitStagger = function(...) staggerReads = staggerReads + 1 return stagger(...) end
        UnitHealthMax = function(...) maxReads = maxReads + 1 return health(...) end
        local original = issecretvalue
        issecretvalue = function(value) return Secrets.IsSecret(value) or original(value) end
        hooksecurefunc = function(object, name, hook)
            local original = object[name]
            object[name] = function(...) original(...) hook(...) end
        end
        for name, answer in pairs({ UnitPower = function() return energy end, UnitPowerMax = function() return 100 end }) do
            local api = _G[name]
            _G[name] = function(unit, power, ...)
                if power and power < 0 then return answer() end
                return api(unit, power, ...)
            end
        end
    end })
    local bar = t.CP.bars[1]
    assert(t.CP.visible and bar:IsShown(), "the fixture shows no Stagger bar")
    local function Threshold(stagger, wanted, message)
        t.S.stagger = stagger
        t.onEvent(t.eventFrame, "UNIT_AURA", "player", {})
        t.env:RunTimers()
        local r, g, b = bar:GetStatusBarColor()
        assert((r == 1 and g == 0 and b == 0) == wanted, message)
    end
    energy = 100
    Threshold(100, false, "Stagger at 10 % shows the threshold color of a mark at 45 % because Energy is full")
    energy = 0
    Threshold(350, false, "Stagger at 35 % shows the threshold color of a mark at 45 %")
    Threshold(500, true, "Stagger at 50 % does not show the threshold color of a mark at 45 %")
    Threshold(350, false, "the threshold color of a mark at 45 % stays when Stagger falls back to 35 %")
    Threshold(700, true, "heavy Stagger covers the threshold color of a mark")

    local overlay
    for _, frame in ipairs(t.env.frames) do if frame.marks then overlay = frame end end
    local function MarkAt() return select(4, overlay.marks[1]:GetPoint(1)) / t.CP.container:GetWidth() end
    assert(Near(MarkAt(), .45), "a mark at 45 % is not at 45 % of the Stagger bar")
    marks[1].mode, marks[1].value = "ABSOLUTE", 300
    MSUF_ClassPower_Apply({ full = true })
    assert(overlay.marks[1]:IsShown() and Near(MarkAt(), .3), "a mark at 300 is not at 300 of 1000 health on the Stagger bar")
    Threshold(200, false, "Stagger of 200 shows the threshold color of a mark at 300")
    Threshold(400, true, "Stagger of 400 does not show the threshold color of a mark at 300")
    local function Health(maximum)
        t.S.healthMax = maximum
        t.onEvent(t.eventFrame, "UNIT_MAXHEALTH", "player")
        t.env:RunTimers()
    end
    t.S.inCombat = true
    t.S.stagger = 350
    staggerReads, maxReads = 0, 0
    Health(2000)
    assert(staggerReads == 1 and maxReads == 1, "a tier change re-read the Stagger sample")
    for _, frame in ipairs(t.env.frames) do
        assert(frame == t.eventFrame or not (frame.events and frame.events.UNIT_MAXHEALTH), "a second maximum-health listener was added")
    end
    assert(Near(MarkAt(), .15), "a mark at 300 stayed at 30% after maximum health doubled in combat")
    Threshold(350, true, "350 Stagger lost its threshold color at 300 after maximum health doubled")
    local mark, writes = overlay.marks[1], 0
    local setPoint = mark.SetPoint
    function mark:SetPoint(...)
        writes = writes + 1
        return setPoint(self, ...)
    end
    Health(2000)
    Threshold(200, false, "200 Stagger crossed the threshold at 300")
    assert(writes == 0, "an unchanged maximum repositioned the mark")
    Health(250)
    assert(not mark:IsShown(), "an out-of-range absolute mark stayed visible")
    Health(1000)
    assert(mark:IsShown() and Near(MarkAt(), .3), "the absolute mark did not return in combat")
    local dir = root .. "/MidnightSimpleUnitFrames/ClassPower/"
    local stop = Secrets.Watch({ dir .. "MSUF_CP_ResourceMarks.lua", dir .. "MSUF_CP_Modes.lua" }, { strict = true })
    Health(Secrets.New("number"))
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
    assert(not mark:IsShown(), "a restricted maximum left an obsolete absolute mark")
    Health(1000)
    assert(mark:IsShown() and Near(MarkAt(), .3), "a readable maximum did not restore the mark")
    -- An effect changes the maximum health. The client documents SecretPayloads for this event: its unit and its percentage are
    -- secret, so the bar relies on the binding for the player. The maximum itself is readable or secret.
    local MODIFIERS = "UNIT_MAX_HEALTH_MODIFIERS_CHANGED"
    assert(t.eventFrame.events[MODIFIERS] and boundUnits[MODIFIERS] == "player" and boundUnits.UNIT_MAXHEALTH == "player",
        "the Stagger bar does not listen to the player's maximum health alone")
    for _, maximum in ipairs({ 1500, Secrets.New("number") }) do
        t.S.healthMax = maximum
        stop = Secrets.Watch({ dir .. "MSUF_CP_Controller.lua", dir .. "MSUF_CP_ResourceMarks.lua", dir .. "MSUF_CP_Modes.lua" }, { strict = true })
        t.onEvent(t.eventFrame, MODIFIERS, Secrets.New("string"), Secrets.New("number"))
        violations = stop()
        assert(#violations == 0, "an effect on the maximum health raises a Lua error on the Stagger bar: " .. table.concat(violations, "\n"))
        assert(rawequal(select(2, bar:GetMinMaxValues()), maximum), "the Stagger bar keeps the old maximum after an effect changed the maximum health")
    end
    Health(1000)
    t.S.inCombat = false
    Health(1200)
    assert(Near(MarkAt(), .25), "a mark at 300 did not move with the player's maximum health")
    marks[1].threshold, marks[1].value = false, 1500
    MSUF_ClassPower_Apply({ full = true })
    assert(not mark:IsShown(), "an initially out-of-range mark is visible")
    t.S.inCombat = true
    Health(2000)
    assert(mark:IsShown() and Near(MarkAt(), .75), "a mark without a threshold did not enter range")
    local protected = t.CP.container.IsProtected
    t.CP.container.IsProtected = function() return true end
    writes = 0
    Health(3000)
    assert(writes == 0 and not mark:IsShown(), "protected placement was not deferred")
    t.S.inCombat = false
    t.CP.container.IsProtected = protected
    for _, frame in ipairs(t.env.frames) do
        if frame ~= t.eventFrame and frame.events and frame.events.PLAYER_REGEN_ENABLED and frame.scripts.OnEvent then
            frame.scripts.OnEvent(frame, "PLAYER_REGEN_ENABLED")
        end
    end
    assert(mark:IsShown() and Near(MarkAt(), .5), "the deferred mark did not return after combat")
end
print("classpower_controller_state_smoke: marks on Stagger PASS")

-- Vengeance Soul Fragments: a pip without a fragment shows Empty opacity, like every other pip resource.
do
    local fragments
    local t = Start("DEMONHUNTER", 2, 17, { classPowerFilledAlpha = .9, classPowerEmptyAlpha = .2 })
    C_Spell.GetSpellCastCount = function() return fragments end
    assert(t.CP.powerType == "SOUL_FRAGMENTS_VENG" and t.CP.currentMax == 6, "the fixture shows no Soul Fragments")
    -- A restricted count leaves the filled pips open: they all keep Filled opacity, the client clamps their fill.
    for _, case in ipairs({ { 3, 3 }, { 5, 5 }, { nil, 0 }, { { __secret = true }, 6 }, { 1, 1 }, { 6, 6 } }) do
        fragments = case[1]
        t.CP.updateFn(t.CP.powerType, t.CP.currentMax)
        for i = 1, 6 do
            local shown, wanted = t.CP.bars[i]:GetAlpha(), i <= case[2] and .9 or .2
            assert(Near(shown, wanted), ("%d Soul Fragments: pip %d has opacity %s, wants %s"):format(case[2], i, shown, wanted))
        end
    end
end
print("classpower_controller_state_smoke: Soul Fragments PASS")

-- A background colour also reaches the surface behind the pips and their gaps; a pip shape keeps that surface clear.
do
    local t = Start("ROGUE", 1, World.PT.ENERGY, { classPowerBgAlpha = .4 })
    MSUF_DB.general.classPowerBgColorOverrides = { COMBO_POINTS = { 1, 0, 0 } }
    local r, g, b, a
    t.CP.bgTex.SetVertexColor = function(_, ...) r, g, b, a = ... end
    MSUF_ClassPower_Apply({ colors = true, playerHP = true })
    assert(r == 1 and g == 0 and b == 0 and a == .4, "the resource background kept its old colour")
    MSUF_DB.general.classPowerBgColorOverrides.COMBO_POINTS = nil
    MSUF_ClassPower_Apply({ colors = true, playerHP = true })
    assert(r == 0 and g == 0 and b == 0 and a == .4, "a reset left the old resource background")
    MSUF_DB.bars.classPowerShape = "CIRCLE"
    MSUF_ClassPower_Apply({ full = true })
    MSUF_ClassPower_Apply({ colors = true, playerHP = true })
    assert(a == 0, "a colour change filled the area around the pip shapes")
end
print("classpower_controller_state_smoke: background colour PASS")

-- Moving or resizing the row, or its Target copy alone, runs without the painter: the backgrounds stay as it coloured them.
do
    local META = 1217607
    local t = Start("DEMONHUNTER", 3, 17, { showTargetClassPower = true }, { beforeLoad = function()
        C_UnitAuras.GetPlayerAuraBySpellID = function(id)
            if id == META then return { spellId = id, auraInstanceID = id, applications = 7, expirationTime = 0 } end
        end
    end })
    local target = CreateFrame("Frame", nil, UIParent)
    target:SetSize(200, 30)
    t.ns.UF.frames.target = target
    local meta = { .9, .1, .2 }
    MSUF_DB.general.classPowerBgColorOverrides = { SOUL_FRAGMENTS = { .1, .1, .1 }, SOUL_FRAGMENTS_META = meta }
    MSUF_ClassPower_Apply({ full = true, cdm = true })
    local copy = assert(t.CP.outputs.target, "the fixture shows no Target copy")
    local function InMeta(label)
        for name, view in pairs({ Player = t.CP, Target = copy }) do
            local red = view.bars[1]._bg.vertexColor[1]
            assert(red == meta[1], ("%s: the %s row lost its Void Metamorphosis background, red %s"):format(label, name, red))
        end
    end
    InMeta("full refresh")
    MSUF_DB.bars.targetClassPowerWidth = 140
    t.ns.ClassPowerConfig.PlaceTarget()
    InMeta("Target copy placed again")
    MSUF_DB.bars.classPowerHeight = 9
    MSUF_ClassPower_Apply({ anchor = true, cdm = true, syncNow = false })
    assert(t.CP.container:GetHeight() == 9, "the fixture did not lay the row out again")
    InMeta("row laid out again")
end
print("classpower_controller_state_smoke: background of a moved row PASS")

-- A resource with one color entry per state paints the background of the entry whose fill it shows.
do
    local GREEN, YELLOW, RED = { .1, .5, .1 }, { .5, .5, .1 }, { .5, .1, .1 }
    local SOLAR, LUNAR, BOTH = GREEN, YELLOW, RED
    local function Background(t, color, alpha, label)
        local shown = t.CP.bars[1]._bg.vertexColor
        for i = 1, 3 do
            assert(Near(shown[i], color[i]), ("%s: background %s/%s/%s"):format(label, tostring(shown[1]), tostring(shown[2]), tostring(shown[3])))
        end
        assert(Near(shown[4], alpha), label .. ": background opacity " .. tostring(shown[4]))
    end
    local t = Start("MONK", 1, World.PT.ENERGY, { classPowerBgAlpha = .6 })
    local function Stagger(value)
        t.S.stagger = value
        t.CP.updateFn(t.CP.powerType, t.CP.currentMax)
    end
    Stagger(100)
    Background(t, { 0, 0, 0 }, .6, "unset Stagger Light")
    MSUF_DB.general.classPowerBgColorOverrides = { STAGGER_GREEN = GREEN, STAGGER_YELLOW = YELLOW, STAGGER_RED = RED }
    MSUF_ClassPower_Apply({ colors = true, playerHP = true })
    Background(t, GREEN, .6, "Stagger Light")
    Stagger(400)
    Background(t, YELLOW, .6, "Stagger Moderate")
    Stagger(900)
    Background(t, RED, .6, "Stagger Heavy")
    MSUF_ClassPower_Apply({ anchor = true, syncNow = false })
    Background(t, RED, .6, "Stagger Heavy after a move")
    -- A restricted amount has no readable tier: a refresh keeps the last one.
    t.S.stagger = { __secret = true }
    MSUF_ClassPower_Apply({ full = true })
    Background(t, RED, .6, "restricted Stagger")

    t = Start("DRUID", 1, World.PT.MANA, { classPowerBgAlpha = .6 }, { client = "Mists" })
    assert(t.CP.powerType == 26, "the fixture shows no Eclipse bar")
    MSUF_DB.general.classPowerBgColorOverrides = { ECLIPSE_SOLAR = SOLAR, ECLIPSE_LUNAR = LUNAR, ECLIPSE_CA = BOTH }
    MSUF_ClassPower_Apply({ colors = true, playerHP = true })
    local function Eclipse(value, label, color)
        t.S.shards = value
        t.CP.updateFn(t.CP.powerType, t.CP.currentMax)
        Background(t, color, .6, label)
    end
    Eclipse(40, "Eclipse, solar side", SOLAR)
    Eclipse(-40, "Eclipse, lunar side", LUNAR)
    Eclipse(60, "Eclipse, solar side again", SOLAR)

    t = Start("DRUID", 1, 8, { showAltMana = true })
    local am = World.Upvalue(World.Upvalue(t.module.Enable, "FullRefresh"), "AM")
    assert(am.visible, "the fixture shows no Alternative Mana")
    Background({ CP = { bars = { { _bg = am.bgTex } } } }, { 0, 0, 0 }, .4, "unset Alternative Mana")
    MSUF_DB.general.classPowerBgColorOverrides = { MANA = RED }
    MSUF_ClassPower_Apply({ colors = true, playerHP = true })
    Background({ CP = { bars = { { _bg = am.bgTex } } } }, RED, .4, "Alternative Mana")
end
print("classpower_controller_state_smoke: background per color entry PASS")

-- A recharging Essence runs on a native timer: its update skips a stable pip, but not a new text format.
do
    local now, cur, partial = 1000, 4, 300
    local t = Start("EVOKER", 1, 0, { classPowerShowText = true, classPowerTextMode = "AUTO" }, { beforeLoad = function(env)
        Enum.StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 }
        Enum.StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 }
        C_DurationUtil = { CreateDuration = function()
            return { SetTimeFromStart = function() end, SetTimeFromEnd = function() end, Reset = function() end }
        end }
        env.Methods.SetTimerDuration = function() end
        GetTime = function() return now end
        UnitPower = function(_, power) return power == World.PT.ESSENCE and cur or 50 end
        UnitPowerMax = function(_, power) return power == World.PT.ESSENCE and 6 or 100 end
        UnitPartialPower = function() return partial end
        GetPowerRegenForPowerType = function() return .2, .2 end
    end })
    assert(t.CP.essenceNativeAny and tostring(t.CP.text:GetText()) == "4", "the fixture shows no recharging Essence")
    now, partial = now + .04, 308
    MSUF_DB.bars.classPowerTextMode = "CURMAX"
    MSUF_ClassPower_Apply({ fonts = true, text = true })
    assert(t.CP.text:GetText() == "4 / 6", "a recharging Essence kept the old text format: " .. tostring(t.CP.text:GetText()))
    assert(t.CP.essenceNativeAny, "the text format stopped the recharge timer")
end
print("classpower_controller_state_smoke: Essence text format PASS")
