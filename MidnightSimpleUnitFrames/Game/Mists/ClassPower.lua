--- Mists Classic ClassPower provider.
--- Contracts follow Blizzard_UnitFrame/{Cata,Mists} and ElvUI's Mists oUF
--- classpower/eclipse elements.  This module is loaded only by the Mists TOC.

local _, MSUF = ...

local TargetCombo = assert(MSUF.CPTargetCombo, "shared target-combo module must load first")
local K = MSUF.Require("MSUF_CP_CONST", "Game/Mists/ClassPower.lua")
local CPK = K.CPK or {}
local MODE = CPK.MODE or {}
local PT = K.PT or {}
local NativeUnitPowerDisplayMod = UnitPowerDisplayMod
local NativeUnitPowerMax = UnitPowerMax
--- Blizzard Mists ShardBar.lua: MAX_POWER_PER_EMBER = 10 raw power per ember.
local EMBER_POWER_SCALE = 10
--- Blizzard_FrameXMLBase/Classic/Constants.lua WARLOCK_BURNING_EMBERS: Mists
--- ShardBar.lua shows the ember bar only while this spell is known.
local BURNING_EMBERS_SPELL = 108647
--- Blizzard_FrameXMLBase/Classic/Constants.lua WARLOCK_SOULBURN: Mists
--- ShardBar.lua shows the Affliction shard bar only while this spell is known
--- (not the Soulburn ability spell 74434).
local AFFLICTION_SHARD_SPELL = 117198

local Provider = {
    Flavor = "Mists",
    -- UnitPowerMax passes the native maximum through for every other power.
    ConvertedMaxPowerType = PT.BurningEmbers,
    SampleRuneColors = { { 1, 0, 0 }, { 0, 1, 1 }, { 0, 0.5, 0 }, { 0.8, 0.1, 1 } },
}

--- MoP combo points are target-owned, like every other client that has them.
--- SetComboUnit switches the owner to "vehicle" while the vehicle route is
--- active; every caller still passes "player".
local SetComboUnit
Provider.UnitPower, SetComboUnit = TargetCombo.NewPowerReader()

--- Burning Embers use a fixed 10-per-ember scale (Blizzard ShardBar, ElvUI
--- `cur * 0.1`) instead of trusting the client display modifier.
function Provider.UnitPowerDisplayMod(powerType)
    if powerType == PT.BurningEmbers then return EMBER_POWER_SCALE end
    if type(NativeUnitPowerDisplayMod) == "function" then
        return NativeUnitPowerDisplayMod(powerType)
    end
    return nil
end

--- The ember count follows Blizzard's Mists ShardBar.lua too:
--- floor(UnitPowerMax(unit, BurningEmbers, true) / MAX_POWER_PER_EMBER), on
--- the same fixed scale, never the client's modified maximum.
function Provider.UnitPowerMax(unit, powerType, unmodified)
    if type(NativeUnitPowerMax) ~= "function" then return nil end
    if powerType == PT.BurningEmbers and not unmodified then
        local raw = NativeUnitPowerMax(unit, powerType, true)
        if type(raw) == "number" then return math.floor(raw / EMBER_POWER_SCALE) end
    end
    return NativeUnitPowerMax(unit, powerType, unmodified)
end

local function CreateResolver(SetComboUnit)
    return function(env)
        local class = env.playerClass
        local spec = env.spec
        SetComboUnit("player")

        if env.inVehicle then
            local vehiclePower = type(UnitPowerType) == "function" and UnitPowerType("vehicle") or nil
            if env.vehicleHasCombo or vehiclePower == PT.ComboPoints then
                SetComboUnit("vehicle")
                return true, PT.ComboPoints, MODE.SEGMENTED, false
            end
            return true, nil, MODE.NONE, false
        end

        if class == "DEATHKNIGHT" then
            return true, PT.Runes, MODE.RUNE_CD, false
        elseif class == "ROGUE" then
            return true, PT.ComboPoints, MODE.SEGMENTED, false
        elseif class == "PALADIN" then
            return true, PT.HolyPower, MODE.SEGMENTED, false
        elseif class == "WARLOCK" then
            if spec == 2 then return true, PT.DemonicFury, MODE.CONTINUOUS, false end
            if spec == 3 and env.isPlayerSpell(BURNING_EMBERS_SPELL) then
                return true, PT.BurningEmbers, MODE.FRACTIONAL, false
            end
            if spec == 1 and env.isPlayerSpell(AFFLICTION_SHARD_SPELL) then
                return true, PT.SoulShards, MODE.SEGMENTED, false
            end
            return true, nil, MODE.NONE, false
        elseif class == "MAGE" then
            if spec == 1 then
                return true, "MISTS_ARCANE_CHARGES", MODE.AURA_SEGMENTED, true
            end
            return true, nil, MODE.NONE, false
        elseif class == "MONK" then
            return true, PT.Chi, MODE.SEGMENTED, false
        elseif class == "PRIEST" then
            if spec == 3 then return true, PT.ShadowOrbs, MODE.SEGMENTED, false end
            return true, nil, MODE.NONE, false
        elseif class == "DRUID" then
            if env.primaryPower == PT.Energy then
                return true, PT.ComboPoints, MODE.SEGMENTED, false
            end
            local form = env.formID
            local moonkin = MOONKIN_FORM
            if spec == 1 and (form == nil or (moonkin ~= nil and form == moonkin)) then
                return true, PT.Balance, MODE.SIGNED_CONTINUOUS, false
            end
            return true, nil, MODE.NONE, false
        end

        --- Retail-only class resource trackers must never become active on MoP.
        return true, nil, MODE.NONE, false
    end
end
Provider.Resolve = CreateResolver(SetComboUnit)
local function IgnoreSampleComboUnit() end
function Provider.CreateSampleResolver(sample)
    local resolve = CreateResolver(IgnoreSampleComboUnit)
    return function()
        local _, power, mode, aura = resolve(sample)
        return power, mode, aura
    end
end

function Provider.UseFrequentPower(powerType, mode)
    if powerType == PT.HolyPower then return false end
    if powerType == PT.ComboPoints or powerType == PT.SoulShards
        or powerType == PT.Chi or powerType == PT.ShadowOrbs
        or powerType == PT.DemonicFury or powerType == PT.BurningEmbers
        or powerType == PT.Balance then
        return true
    end
    return nil
end

Provider.NeedsTargetChanged = TargetCombo.NeedsTargetChanged
Provider.AcceptPowerToken = TargetCombo.AcceptPowerToken

local function RestoreShown(frame, method)
    local fn = frame and frame[method]
    if type(fn) == "function" then fn(frame) end
end

local _, playerClass = UnitClass("player")
local comboFrame = TargetCombo.ComboFrameDefinition(playerClass)
if comboFrame then
    Provider.BlizzardFrames = { comboFrame }
    if playerClass == "DRUID" then
        Provider.BlizzardFrames[#Provider.BlizzardFrames + 1] = {
            name = "EclipseBarFrame",
            restore = function(frame) RestoreShown(frame, "UpdateShown") end,
        }
    end
elseif playerClass == "DEATHKNIGHT" then
    Provider.BlizzardFrames = {
        { name = "RuneFrame", restore = function(frame) frame:Show() end },
    }
    --- Mists runes carry a type: Blizzard_UnitFrame/Classic/RuneFrame_Shared.lua
    --- reads GetRuneType(rune) and colours by runeColors, Cata/RuneFrame.lua
    --- repaints on RUNE_TYPE_UPDATE(runeIndex). A Death rune replaces a Blood,
    --- Frost or Unholy one. Indexed by rune type: 1 Blood, 2 Frost, 3 Unholy,
    --- 4 Death.
    local getRuneType = GetRuneType
    if type(getRuneType) == "function" then
        Provider.RuneTypes = {
            Get = getRuneType,
            event = "RUNE_TYPE_UPDATE",
            colors = Provider.SampleRuneColors,
        }
    end
elseif playerClass == "PALADIN" then
    Provider.BlizzardFrames = {
        { name = "PaladinPowerBar", restore = function(frame)
            frame:Show()
            RestoreShown(frame, "Update")
        end },
    }
elseif playerClass == "WARLOCK" then
    Provider.BlizzardFrames = {
        { name = "WarlockPowerFrame", restore = function(frame) RestoreShown(frame, "SetUpCurrentPower") end },
    }
    --- Affliction shards (117198) and Destruction embers (108647) require a
    --- known spell. Blizzard Mists ShardBar.lua re-checks on SPELLS_CHANGED;
    --- the controller binds it as a structural event and rebuilds only when the
    --- route really changed.
    Provider.StructuralEvents = { "SPELLS_CHANGED" }
elseif playerClass == "MONK" then
    Provider.BlizzardFrames = {
        { name = "MonkHarmonyBar", restore = function(frame)
            frame:Show()
            RestoreShown(frame, "Update")
        end },
    }
elseif playerClass == "PRIEST" then
    Provider.BlizzardFrames = {
        { name = "PriestBarFrame", restore = function(frame) RestoreShown(frame, "CheckAndShow") end },
    }
else
    Provider.BlizzardFrames = {}
end

MSUF.CPClient = Provider
