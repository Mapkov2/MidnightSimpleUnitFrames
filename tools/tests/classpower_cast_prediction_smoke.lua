-- classpower_cast_prediction_smoke.lua <root>
-- A predicted cast loses its Astral Power overlay or Soul Shard mark only when
-- that cast ends. A refused press, an instant or a stale stop reports the same
-- events with another cast identity.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local ClassPower = dofile(root .. "/tools/tests/classpower_world.lua")

local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")

local CLASS_POWER = root .. "/MidnightSimpleUnitFrames/ClassPower/MSUF_CP_"
local BAR = 41
local X, Y = Secrets.New("string"), Secrets.New("string")
local secretSpell

local function Start(token, spec, powerType)
    local h = Harness.New(root, "Mainline", { beforeBoot = function(h)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local env = h.env
        env.Enum.PowerType.LunarPower, env.Enum.PowerType.SoulShards = 8, 7
        env.UnitClass = function() return token, token end
        env.issecretvalue = function(value)
            return Secrets.IsSecret(value) or value ~= nil and value == secretSpell
        end
        env.MAX_BOSS_FRAMES = 5
        env.C_SpecializationInfo.GetSpecialization = function() return spec end
        env.UnitPowerType = function() return powerType end
        if powerType == 8 then
            env.UnitPower, env.UnitPowerMax = function() return 50 end, function() return 100 end
        end
        env.C_UnitAuras.GetPlayerAuraBySpellID = function() return nil end
    end })
    local bars = h.UF.Config.GetDB().bars
    bars.classPowerShowPrediction = true
    local player = h.env.CreateFrame("Frame", nil, h.env.UIParent)
    player:SetSize(200, 30)
    local power = h.env.CreateFrame("StatusBar", nil, player)
    power:SetSize(200, 12)
    local create = power.CreateTexture
    function power:CreateTexture(name, layer, template, sublevel)
        local texture = create(self, name, layer, template, sublevel)
        if layer == "ARTWORK" and sublevel == 1 then h.overlay = texture end
        return texture
    end
    player.targetPowerBar = power
    h.UF.frames.player = player
    function h.SetEnabled(on)
        bars.showClassPower = on
        h.core.Require("MSUF_ClassPower_Refresh", "cast prediction test")()
    end
    h.SetEnabled(true)
    h:Event("PLAYER_ENTERING_WORLD")
    return h
end

local function Check(token, h, spell, instant, Shown)
    local errors = #h.eventErrors
    local stop = Secrets.Watch({ CLASS_POWER .. "Constants.lua", CLASS_POWER .. "Core.lua", CLASS_POWER .. "Controller.lua",
        CLASS_POWER .. "BalanceDruid.lua" }, { strict = true })
    local function Send(kind, guid, id, bar)
        local event = "UNIT_SPELLCAST_" .. kind
        if kind == "INTERRUPTED" then h:Event(event, "player", guid, id, X, bar)
        else h:Event(event, "player", guid, id, bar) end
    end
    local function Case(label, keeps, startGUID, startBar, kind, guid, id, bar)
        Send("START", startGUID, spell, startBar)
        assert(Shown(), token .. ": no prediction before " .. label)
        Send(kind, guid, id, bar)
        assert(Shown() == keeps, token .. (keeps and ": lost the running cast's prediction to " or ": kept the prediction after ") .. label)
        Send("STOP", startGUID, spell, startBar)
        assert(not Shown(), token .. ": the cast's own stop kept the prediction")
    end
    Case("a refused press of the same spell", true, "A", BAR, "FAILED", "B", spell, nil)
    Case("another cast bar", true, "A", BAR, "FAILED", "B", spell, 42)
    Case("an instant", true, "A", BAR, "SUCCEEDED", "C", instant, nil)
    Case("an instant with a restricted id", true, "A", BAR, "SUCCEEDED", Y, instant, nil)
    Case("a stale stop", true, "A", BAR, "STOP", "D", spell, 40)
    Case("a stale interrupt", true, "A", BAR, "INTERRUPTED", "D", spell, 40)
    Case("another cast without cast bar ids", true, "A", nil, "FAILED", "B", spell, nil)
    Case("its own stop", false, "A", BAR, "STOP", "A", spell, BAR)
    Case("its own interrupt", false, "A", BAR, "INTERRUPTED", "A", spell, BAR)
    Case("its own success", false, "A", BAR, "SUCCEEDED", "A", spell, BAR)
    Case("its own success without cast bar ids", false, "A", nil, "SUCCEEDED", "A", spell, nil)
    Case("a stop with nothing to compare", false, X, nil, "STOP", Y, spell, nil)
    Case("an interrupt with nothing to compare", false, nil, nil, "INTERRUPTED", nil, spell, nil)

    Send("START", "A", spell, BAR)
    Send("START", "B", spell, BAR + 1)
    Send("STOP", "A", spell, BAR)
    assert(Shown(), token .. ": the late stop of the last cast ended the next one")
    Send("START", "C", 1, BAR + 2)
    assert(not Shown(), token .. ": a cast without a prediction kept the last one")
    secretSpell = spell
    Send("START", "D", spell, BAR + 3)
    secretSpell = nil
    assert(not Shown(), token .. ": a restricted spell was predicted")
    local violations = stop()
    assert(#violations == 0, "unsafe use of a restricted cast id: " .. tostring(violations[1]))

    Send("START", "E", spell, BAR + 4)
    h:Event("PLAYER_ENTERING_WORLD")
    h:RunTimers()
    assert(not Shown(), token .. ": a loading screen kept the prediction")
    Send("START", "F", spell, BAR + 5)
    h.SetEnabled(false)
    h.SetEnabled(true)
    assert(not Shown(), token .. ": switching the class resource off and on kept the prediction")
    Send("START", "G", spell, BAR + 6)
    assert(Shown(), token .. ": no prediction after the class resource came back")
    assert(#h.eventErrors == errors, h.eventErrors[errors + 1])
end

do
    local h = Start("WARLOCK", 2, 0)
    local cp
    for _, frame in ipairs(h.widgets.frames) do
        local handler = frame.scripts and frame.scripts.OnEvent
        if handler and debug.getinfo(handler, "S").source:find("MSUF_CP_Controller.lua", 1, true) then
            cp = ClassPower.Upvalue(handler, "CP")
        end
    end
    Check("Soul Shards", h, 686, 104773, function() return cp.wlPredDelta ~= 0 end)
end
do
    local h = Start("DRUID", 1, 8)
    Check("Astral Power", h, 190984, 22812, function() return h.overlay ~= nil and h.overlay:IsShown() end)
end
print("PASS cast predictions end with their own cast")
