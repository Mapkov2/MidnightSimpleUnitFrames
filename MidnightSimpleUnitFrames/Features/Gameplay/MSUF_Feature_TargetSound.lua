local _, MSUF = ...
local FILE = "Features/Gameplay/MSUF_Feature_TargetSound.lua"
local Require, Optional = MSUF.Require, MSUF.Optional
local ExportPublic = MSUF.ExportPublic

local CachedAPI = (MSUF.Cache and MSUF.Cache.F) or {}
local UnitExists = type(CachedAPI.UnitExists) == "function" and CachedAPI.UnitExists or UnitExists
local UnitIsEnemy = UnitIsEnemy
local UnitIsFriend = UnitIsFriend
local PlaySound = PlaySound
local IsTargetLoose = IsTargetLoose
local interactionManager = C_PlayerInteractionManager
local IsReplacingUnit = interactionManager and interactionManager.IsReplacingUnit
local EventBusRegister = Require("MSUF_EventBus_Register", FILE)
local EventBusUnregister = Require("MSUF_EventBus_Unregister", FILE)
local soundKit = SOUNDKIT
local LOST_TARGET_SOUND = soundKit and soundKit.INTERFACE_SOUND_LOST_TARGET_UNIT
local HOSTILE_TARGET_SOUND = soundKit and soundKit.IG_CREATURE_AGGRO_SELECT
local FRIENDLY_TARGET_SOUND = soundKit and soundKit.IG_CHARACTER_NPC_SELECT
local NEUTRAL_TARGET_SOUND = soundKit and soundKit.IG_CREATURE_NEUTRAL_SELECT

--- IMPORTANT (Midnight): do not compare UnitGUID values; they can be secret.
do
    local driverEnabled = false
    local hadTarget = false

    local function TargetSoundsEnabled()
        local db = MSUF_DB
        if not db then
            local ensureDB = Optional("MSUF_EnsureDB")
            if type(ensureDB) == "function" then
                ensureDB()
                db = MSUF_DB
            end
        end
        local general = db and db.general
        return general and general.playTargetSelectLostSounds == true
    end

    local function MSUF_TargetSoundDriver_Disable()
        if driverEnabled then
            EventBusUnregister("PLAYER_TARGET_CHANGED", "MSUF_TARGET_SOUND")
        end
        driverEnabled = false
        hadTarget = false
    end

    local function MSUF_TargetSoundDriver_ResetState()
        if not TargetSoundsEnabled() then
            MSUF_TargetSoundDriver_Disable()
            return
        end
        hadTarget = UnitExists and UnitExists("target") or false
    end

    --- Blizzard's TargetFrame plays the same sounds as long as it listens: Unit Frames off, or the target or its
    --- target left to Blizzard. MSUF_BlizzardFrames.lua takes its events when MSUF replaces it.
    local function BlizzardPlaysTargetSounds()
        local frame = TargetFrame
        return frame ~= nil and frame:IsEventRegistered("PLAYER_TARGET_CHANGED") == true
    end

    local function MSUF_TargetSoundDriver_OnTargetChanged()
        local hasTarget = UnitExists and UnitExists("target") or false
        local previouslyHadTarget = hadTarget
        hadTarget = hasTarget
        if BlizzardPlaysTargetSounds() then return end

        if not hasTarget then
            if previouslyHadTarget
                and (not IsTargetLoose or not IsTargetLoose())
                and LOST_TARGET_SOUND
                and PlaySound then
                PlaySound(LOST_TARGET_SOUND, nil, true)
            end
            return
        end

        if IsReplacingUnit and IsReplacingUnit() then
            return
        end

        local targetSound
        if UnitIsEnemy and UnitIsEnemy("target", "player") then
            targetSound = HOSTILE_TARGET_SOUND
        elseif UnitIsFriend and UnitIsFriend("player", "target") then
            targetSound = FRIENDLY_TARGET_SOUND
        else
            targetSound = NEUTRAL_TARGET_SOUND
        end
        if targetSound and PlaySound then
            PlaySound(targetSound)
        end
    end

    local function MSUF_TargetSoundDriver_Ensure()
        if not TargetSoundsEnabled() then
            MSUF_TargetSoundDriver_Disable()
            return false
        end
        if driverEnabled then
            return true
        end
        if not EventBusRegister(
            "PLAYER_TARGET_CHANGED",
            "MSUF_TARGET_SOUND",
            MSUF_TargetSoundDriver_OnTargetChanged
        ) then
            return false
        end
        driverEnabled = true
        MSUF_TargetSoundDriver_ResetState()
        return true
    end

    local function MSUF_TargetSoundDriver_ApplySetting()
        if TargetSoundsEnabled() then
            return MSUF_TargetSoundDriver_Ensure()
        end
        MSUF_TargetSoundDriver_Disable()
        return false
    end

    ExportPublic("MSUF_TargetSoundDriver_Ensure", MSUF_TargetSoundDriver_Ensure)
    ExportPublic("MSUF_TargetSoundDriver_Disable", MSUF_TargetSoundDriver_Disable)
    ExportPublic("MSUF_TargetSoundDriver_ResetState", MSUF_TargetSoundDriver_ResetState)
    ExportPublic("MSUF_TargetSoundDriver_ApplySetting", MSUF_TargetSoundDriver_ApplySetting)

    -- Saved settings must take effect after login/reload without reopening the menu.
    -- Not at file load: the client loads the SavedVariables after every file ran,
    -- so that read built a throwaway profile and always saw the default (off).
    -- PLAYER_LOGIN is the first event with the saved profile; later profile
    -- changes re-apply through State/MSUF_ProfileRuntime.lua.
    EventBusRegister("PLAYER_LOGIN", "MSUF_TARGET_SOUND_LOGIN", MSUF_TargetSoundDriver_ApplySetting, nil, true)
end
