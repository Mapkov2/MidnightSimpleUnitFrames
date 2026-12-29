--- Optional interrupt-readiness indicator for target, focus, and boss castbars.
---
--- This module answers two questions: "is any of my interrupts ready?" and
--- "how should the indicator look for the current cast's interruptibility?" It
--- must not decide castbar ownership or spellcast state; it decorates frames
--- that the castbar drivers already own. Consumers outside MSUF's castbars
--- (the MSUF Suite's nameplates) share the same readiness through
--- MSUF.KickReady, which MSUF_HostAPI.GetKickReady() hands out.

local _, MSUF = ...
local Castbars = MSUF.Require("MSUF", "Castbars/MSUF_InterruptReady.lua").Castbars
local Config = Castbars.Config
local Backend = Castbars.Backend
local FocusKick = Castbars.FocusKick
local Frames = Castbars.Frames
local KickReady = Castbars.KickReady
-- StatusBars on 12.2 require Quantity for secret values. Duration timestamps provide FrameTime.
KickReady.timeProjectionSupported = not MSUF.Client.TaggedSecrets or MSUF.Client.SecretCaps ~= nil
local PublicAPI = Castbars.PublicAPI
local Rounded = Castbars.Rounded
local Style = Castbars.Style
local Publish = PublicAPI.Publish
local IS_FOREVER = MSUF.Client.IsForever == true
local IS_CLASSIC = MSUF.Client.IsClassic == true

local SpellAPI = C_Spell
local GetTime = GetTime
local TimerAPI = C_Timer
-- Kernel/MSUF_Scheduler.lua and Kernel/MSUF_Util.lua load first in every TOC.
local Scheduler = MSUF.Scheduler
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Castbars/MSUF_InterruptReady.lua")
-- Castbars/MSUF_CastbarUtils.lua (loaded first) owns which castbar units the
-- indicator covers and which setting shows it there.
local KickReadyUnits = MSUF.Castbars.KickReadyUnits
local KICK_READY_ROW, KICK_READY_SHOW_KEY = KickReadyUnits.Row, KickReadyUnits.ShowKey
local CurveAPI = C_CurveUtil
local EvaluateColorValueFromBoolean = CurveAPI and CurveAPI.EvaluateColorValueFromBoolean
local EvaluateColorFromBoolean = CurveAPI and CurveAPI.EvaluateColorFromBoolean

local INTERRUPT_SPELLS = {
    DEATHKNIGHT = { DEFAULT = 47528 },
    DEMONHUNTER = { DEFAULT = 183752 },
    DRUID = { DEFAULT = 106839, BALANCE = 78675 },
    EVOKER = { DEFAULT = 351338 },
    HUNTER = { DEFAULT = 147362, SURVIVAL = 187707 },
    MAGE = { DEFAULT = 2139 },
    MONK = { DEFAULT = 116705 },
    PALADIN = { DEFAULT = 96231 },
    PRIEST = { DEFAULT = 15487 },
    ROGUE = { DEFAULT = 1766 },
    SHAMAN = { DEFAULT = 57994 },
    WARLOCK = { DEFAULT = 19647, DEMONOLOGY = 119914 },
    WARRIOR = { DEFAULT = 6552 },
}

-- Spell-book membership handles spec and talent changes without spec shims.
local SECONDARY_INTERRUPT_SPELLS = (IS_FOREVER or MSUF.Client.IsVanilla == true or MSUF.Client.IsTBC == true)
    and {} or { PALADIN = 31935, WARRIOR = 386071 }
local SHIELD_BASH_RANKS = MSUF.Client.IsTBC == true and { 29704, 1672, 1671, 72 } or { 1672, 1671, 72 }

--- Classic clients: the Retail table names spells that do not exist there
--- (Rebuke, Wind Shear, Counter Shot, Skull Bash on Vanilla/TBC), so each
--- era gets its own table. A class without an era interrupt has no entry and
--- therefore no indicator instead of a permanently "ready" unknown spell.
--- WoW Forever is a Mainline client with Classic Era spell data (build
--- 1.60.1.69876): none of the Retail interrupt IDs exist there, Paladins and
--- Hunters have no interrupt, so it takes the Vanilla table. Each of its IDs
--- exists on Forever in the same skill line or talent as on Era, and
--- the ranks of Kick, Pummel, Earth Shock and Spell Lock share one cooldown
--- category.
--- SHARED_COOLDOWN_SPELLS is set only on these ranked clients: the rank-1
--- IDs of other spells in a tracked spell's cooldown category (the Shaman
--- shocks). Its presence turns on the name match in SharesInterruptCooldown.
local SHARED_COOLDOWN_SPELLS
do
    local client = MSUF and MSUF.Client
    if client and (client.IsVanilla == true or client.IsTBC == true or IS_FOREVER) then
        INTERRUPT_SPELLS = {
            DRUID = { DEFAULT = 16979 },   -- Feral Charge (interrupts and locks the school)
            HUNTER = client.IsTBC == true and { DEFAULT = 34490 } or {}, -- Silencing Shot (TBC Marksmanship)
            MAGE = { DEFAULT = 2139 },     -- Counterspell
            PRIEST = { DEFAULT = 15487 },  -- Silence (Shadow talent)
            ROGUE = { DEFAULT = 1766 },    -- Kick
            SHAMAN = { DEFAULT = 8042 },   -- Earth Shock (rank 1; other ranks match by name)
            WARLOCK = { DEFAULT = 19647, PET_RANK_1 = 19244 }, -- Spell Lock (Felhunter; Rank 2 comes at level 52)
            WARRIOR = { DEFAULT = 6552 },  -- Pummel
        }
        SHARED_COOLDOWN_SPELLS = {
            SHAMAN = { 8050, 8056 },       -- Flame Shock, Frost Shock (rank 1)
        }
    elseif client and client.IsMists == true then
        INTERRUPT_SPELLS = {
            DEATHKNIGHT = { DEFAULT = 47528 },                 -- Mind Freeze
            DRUID = { DEFAULT = 106839, BALANCE = 78675 },     -- Skull Bash / Solar Beam
            HUNTER = { DEFAULT = 147362, MARKSMANSHIP = 34490 }, -- Counter Shot / Silencing Shot (replaces it for Marksmanship in 5.4)
            MAGE = { DEFAULT = 2139 },                         -- Counterspell
            MONK = { DEFAULT = 116705 },                       -- Spear Hand Strike
            PALADIN = { DEFAULT = 96231 },                     -- Rebuke
            PRIEST = { DEFAULT = 15487 },                      -- Silence
            ROGUE = { DEFAULT = 1766 },                        -- Kick
            SHAMAN = { DEFAULT = 57994 },                      -- Wind Shear
            WARLOCK = { DEFAULT = 19647 },                     -- Spell Lock (Felhunter)
            WARRIOR = { DEFAULT = 6552 },                      -- Pummel
        }
    end
end

local SPECIALIZATION_KEYS = {
    [102] = "BALANCE",
    [254] = "MARKSMANSHIP",
    [255] = "SURVIVAL",
    [266] = "DEMONOLOGY",
}

local state = {}
local slots = { {}, {} }
local slotCount = 0
local UpdateProjectionSlots
local spellSetGeneration = 0
local cooldownWakeUnsupported = false
local cooldownTimerGeneration = 0
local cooldownTimerArmedGeneration
local cooldownTimerEndTime
local eventFrame
local cooldownEventRegistered = false
local activeIndicatorFrames = {}
local activeIndicatorFrameCount = 0
local fillActiveFrames = {}
local fillActiveFrameCount = 0
-- Consumers outside MSUF's castbars (MSUF.KickReady below): owner -> onChange,
-- and the owners that show readiness on a running cast right now. An active
-- consumer keeps the cooldown event and wake frames armed like an active
-- castbar indicator does.
local consumers = {}
local consumerCount = 0
local activeConsumers = {}
local activeConsumerCount = 0
local independentConsumers, independentConsumerCount = {}, 0
local refreshActiveFrames = {}
local UpdateCooldownEventRegistration
local UpdateLifecycleEventRegistration
local ClearCooldownWake
local HandleCooldownWakeDone
local statusSnapshotFrameStamp
local statusSnapshotGeneration
local statusSnapshotReady
local statusSnapshotRemaining
local statusSnapshotCooldown
local statusSnapshotKnown = false

local function InvalidateCooldownSnapshot()
    for index = 1, #slots do
        local slot = slots[index]
        slot.snapshot = nil
        slot.snapshotFrameStamp = nil
        slot.snapshotKnown = false
    end
    statusSnapshotFrameStamp = nil
    statusSnapshotGeneration = nil
    statusSnapshotReady = nil
    statusSnapshotRemaining = nil
    statusSnapshotCooldown = nil
    statusSnapshotKnown = false
end

local function GeneralDB()
    local db = Config.Read()
    return (db and db.general) or {}
end

local plainIsSecret = issecretvalue
local plainHuge = math.huge

local function HasKnownValue(value)
    if plainIsSecret(value) == true then
        return true
    end

    return value ~= nil
end

local function PlainNumber(value)
    -- A secret has no plain reading here: the client exposes no unwrap helper
    -- (there is no ToPlain in the 12.1 API), so secrets report "unknown" and
    -- the callers fall back to their own defaults.
    if plainIsSecret(value) == true then return nil end

    if value == nil then
        return nil
    end

    -- PERF fast path: a plain finite number needs no tostring/tonumber
    -- round-trip (that round-trip only exists to redact secrets and to map
    -- nan/inf to nil, which the guards below preserve exactly).
    if type(value) == "number"
        and value == value and value ~= plainHuge and value ~= -plainHuge then
        return value
    end

    local valueType = type(value)
    if valueType == "number" then
        if value == value and value ~= plainHuge and value ~= -plainHuge then
            return value
        end
        return nil
    elseif valueType == "string" then
        return tonumber(value)
    end

    return nil
end

local function Now()
    return (GetTimePreciseSec and GetTimePreciseSec()) or GetTime()
end

-- Modern specialization APIs work even with deprecation shims disabled.
local function ActiveSpecID()
    local specInfo = C_SpecializationInfo
    local getSpecialization = (specInfo and specInfo.GetSpecialization) or GetSpecialization
    local getSpecializationInfo = (specInfo and specInfo.GetSpecializationInfo) or GetSpecializationInfo
    if type(getSpecialization) ~= "function" or type(getSpecializationInfo) ~= "function" then
        return nil
    end

    local specIndex = getSpecialization()
    if specIndex == nil then return nil end

    return (select(1, getSpecializationInfo(specIndex)))
end

-- SpellBookDocumentation.lua (live/classic/forever): the Pet bank is the
-- current pet's book; presence in a player's book alone does not mean learned.
-- overrides: only a spec-keyed primary on Mainline clients also accepts an
-- active override (Demonology's Axe Toss on Command Demon), because
-- Blizzard_CooldownBroadcaster.lua:124-133 asks IsSpellKnownOrInSpellBook only
-- for its spec-filtered interrupt list; the book also holds off-spec spells.
local function KnowsInterrupt(spellID, pet, overrides)
    if not spellID then return false end
    local book = C_SpellBook
    local known = book and (book.IsSpellKnown or book.IsSpellKnownOrInSpellBook)
    if known then
        local enums = Enum
        local banks = enums and enums.SpellBookSpellBank
        if pet and not (banks and banks.Pet) then return false end
        if known(spellID, pet and banks.Pet or nil) == true then return true end
        if overrides and not pet then
            local inBook = book.IsSpellKnownOrInSpellBook
            if inBook and inBook ~= known then return inBook(spellID) == true end
        end
        return false
    end
    local legacy = IsSpellKnown
    if legacy then return legacy(spellID, pet == true) == true end
    local playerSpell = IsPlayerSpell
    return not pet and playerSpell ~= nil and playerSpell(spellID) == true
end

local function InterruptAvailable(spellID, classToken, specKeyed)
    local pet = spellID == 19647
    if not KnowsInterrupt(spellID, pet, specKeyed and not IS_CLASSIC) then return false end
    -- Feral Charge and ranked Warrior interrupts have form or gear requirements.
    -- Keep resource starvation separate from availability, as Blizzard's
    -- action buttons do with IsSpellUsable's insufficientPower result.
    local formRestricted = spellID == 16979 or spellID == 106839
        or (SHARED_COOLDOWN_SPELLS and classToken == "WARRIOR")
    local usable = SpellAPI and SpellAPI.IsSpellUsable or IsUsableSpell
    if formRestricted and type(usable) == "function" then
        local canUse, insufficientPower = usable(spellID)
        if not plainIsSecret(canUse) and not plainIsSecret(insufficientPower) then
            return canUse == true or insufficientPower == true
        end
    end
    return true
end

-- Retail TrackedCooldowns.lua lists 132409 separately for Affliction/Destruction.
-- An empty pet book also occurs after dismissal or sacrificing another demon:
-- only Command Demon's current, known override proves that Spell Lock is granted.
local function SacrificedSpellLock(spellID)
    if spellID ~= 19647 or IS_CLASSIC or IS_FOREVER then return nil end
    local getOverride = SpellAPI and SpellAPI.GetOverrideSpell
    if getOverride then
        if PlainNumber(getOverride(119898)) == 132409 then return 132409 end
    elseif KnowsInterrupt(132409) then
        return 132409
    end
end

local function HasKnownShieldBash(classToken)
    if not (SHARED_COOLDOWN_SPELLS and classToken == "WARRIOR") then return false end
    for index = 1, #SHIELD_BASH_RANKS do
        if KnowsInterrupt(SHIELD_BASH_RANKS[index]) then return true end
    end
    return false
end

local function SecondaryInterruptSpellID(classToken)
    if SHARED_COOLDOWN_SPELLS and classToken == "WARRIOR" then
        for index = 1, #SHIELD_BASH_RANKS do
            local rank = SHIELD_BASH_RANKS[index]
            if InterruptAvailable(rank, classToken) then return rank end
        end
        return nil
    end
    local spellID = classToken and SECONDARY_INTERRUPT_SPELLS[classToken]
    if KnowsInterrupt(spellID) then return spellID end
end

-- Resolve spells only on lifecycle/settings changes. Spell-book membership
-- admits Avenger's Shield and the talented Disrupting Shout independently.
local function ResolveInterruptSpellID()
    local previousSpellID = state.spellID
    local previousSecondarySpellID = state.secondarySpellID
    local previousKnowsInterrupt = state.knowsInterrupt
    local classToken
    if UnitClass then
        local _, token = UnitClass("player")
        classToken = token
    end
    state.classToken = classToken

    local classSpells = classToken and INTERRUPT_SPELLS[classToken]
    local spellID = classSpells and classSpells.DEFAULT

    local specID = ActiveSpecID()
    local specKeyed = false
    if specID ~= nil then
        local specKey = SPECIALIZATION_KEYS[specID]
        -- A Demonology warlock with a Felhunter interrupts with Spell Lock: the pet's own book tells.
        if classSpells and specKey and classSpells[specKey]
            and not (specKey == "DEMONOLOGY" and KnowsInterrupt(spellID, true)) then
            spellID = classSpells[specKey]
            specKeyed = true
        end
        state.specID = specID
    end

    local knowsPrimaryInterrupt = KnowsInterrupt(spellID, false, specKeyed and not IS_CLASSIC)
    if not InterruptAvailable(spellID, classToken, specKeyed) then
        local petRank1 = classSpells and classSpells.PET_RANK_1
        spellID = SacrificedSpellLock(spellID) or (KnowsInterrupt(petRank1, true) and petRank1 or nil)
    end
    local secondarySpellID = SecondaryInterruptSpellID(classToken)
    local knowsInterrupt = knowsPrimaryInterrupt or KnowsInterrupt(secondarySpellID)
        or HasKnownShieldBash(classToken)
    if not spellID then spellID, secondarySpellID = secondarySpellID, nil end
    state.knowsInterrupt = knowsInterrupt
    state.spellsResolved = true

    if previousSpellID and previousSpellID ~= spellID then
        state.previousSpellID = previousSpellID
    end
    if previousSecondarySpellID and previousSecondarySpellID ~= secondarySpellID then
        state.previousSecondarySpellID = previousSecondarySpellID
    end

    if previousSpellID ~= spellID or previousSecondarySpellID ~= secondarySpellID
        or previousKnowsInterrupt ~= knowsInterrupt
    then
        spellSetGeneration = spellSetGeneration + 1
        InvalidateCooldownSnapshot()
        if ClearCooldownWake then ClearCooldownWake() end
    end

    state.spellID = spellID
    state.secondarySpellID = secondarySpellID
    slots[1].spellID, slots[2].spellID = spellID, secondarySpellID
    slotCount = secondarySpellID and 2 or (spellID and 1 or 0)
    UpdateProjectionSlots(slotCount)

    return spellID
end

-- Either slot (including base/previous IDs) can change the union.
local function NeedsInterruptCooldownUpdate(spellID, baseSpellID)
    if spellID == nil then return true end

    if not state.spellsResolved then ResolveInterruptSpellID() end

    for index = 1, slotCount do
        local slotSpellID = slots[index].spellID
        if spellID == slotSpellID or baseSpellID == slotSpellID then
            return true
        end
    end

    local previousSpellID = state.previousSpellID
    if previousSpellID ~= nil
        and (spellID == previousSpellID or baseSpellID == previousSpellID)
    then
        return true
    end

    local previousSecondarySpellID = state.previousSecondarySpellID
    return previousSecondarySpellID ~= nil
        and (spellID == previousSecondarySpellID or baseSpellID == previousSecondarySpellID)
end

-- Ranked clients: SPELL_UPDATE_COOLDOWN names the rank or shock that was cast,
-- not the tracked rank-1 ID whose shared category cooldown it started. A spell
-- whose name matches a tracked spell (or one of its class's shared-cooldown
-- spells) counts too. Each spell ID is named once per spell set, so a repeated
-- event costs one table read. Mainline and Mists keep the exact-ID filter.
if SHARED_COOLDOWN_SPELLS then
    local NeedsExactCooldownUpdate = NeedsInterruptCooldownUpdate
    local sharesBySpellID, sharesGeneration = {}, nil

    local function SharesInterruptCooldown(spellID)
        if sharesGeneration ~= spellSetGeneration then
            sharesBySpellID, sharesGeneration = {}, spellSetGeneration
        end
        local shares = sharesBySpellID[spellID]
        if shares ~= nil then return shares end

        -- C_Spell.GetSpellName is lazy-load backed: a spell the client has not
        -- cached yet answers nil, so only a complete answer is remembered.
        local GetSpellName = SpellAPI and SpellAPI.GetSpellName
        local name = GetSpellName and GetSpellName(spellID)
        if name == nil then return false end
        local family = SHARED_COOLDOWN_SPELLS[state.classToken]
        local slotTotal, complete = slotCount, true
        for index = 1, slotTotal + (family and #family or 0) do
            local candidate = GetSpellName(index <= slotTotal and slots[index].spellID or family[index - slotTotal])
            if candidate == name then
                sharesBySpellID[spellID] = true
                return true
            end
            if candidate == nil then complete = false end
        end
        if complete then sharesBySpellID[spellID] = false end
        return false
    end

    NeedsInterruptCooldownUpdate = function(spellID, baseSpellID)
        return NeedsExactCooldownUpdate(spellID, baseSpellID) or SharesInterruptCooldown(spellID)
    end
end

-- A client build without the Duration API reads the plain cooldown table:
-- C_Spell.GetSpellCooldown is what Blizzard's Classic action buttons call
-- (Blizzard_ActionBar/Shared/ActionButton.lua on every Classic branch), and
-- no Classic cooldown value is restricted. One reused view per slot answers
-- the Duration methods this module reads. Like the ignoreGCD argument of the
-- Duration API it ignores the global cooldown: no interrupt recovers in 1.5 s
-- or less, the longest Classic global cooldown. A held cooldown (isEnabled
-- false) never reports ready.
local CLASSIC_GCD_MAX = 1.5
local PlainCooldownView = {}
PlainCooldownView.__index = PlainCooldownView
function PlainCooldownView:GetEndTime() return self.endTime end
function PlainCooldownView:GetStartTime() return self.startTime end
function PlainCooldownView:GetRemainingDuration()
    if self.held then return plainHuge end
    local remaining = self.endTime - GetTime()
    return remaining > 0 and remaining or 0
end
function PlainCooldownView:IsZero() return not self.held and self:GetRemainingDuration() <= 0 end

local function PlainSlotCooldown(slot, spellID)
    local read = SpellAPI.GetSpellCooldown
    local info = type(read) == "function" and read(spellID)
    if type(info) ~= "table" then return nil end
    local view = slot.plainCooldown
    if not view then
        view = setmetatable({}, PlainCooldownView)
        slot.plainCooldown = view
    end
    local start, duration, rate = PlainNumber(info.startTime) or 0, PlainNumber(info.duration) or 0, PlainNumber(info.modRate)
    view.held = info.isEnabled == false
    if duration <= CLASSIC_GCD_MAX or start <= 0 then
        view.startTime, view.endTime = 0, 0
    else
        view.startTime, view.endTime = start, start + duration / ((rate and rate > 0) and rate or 1)
    end
    if view.held then view.endTime = plainHuge end
    return view
end

-- Share each Duration only within this rendered frame. Relevant events must
-- invalidate before reading, including multiple resets within the same frame.
local function SlotCooldown(slot)
    local spellID = slot.spellID
    if not (spellID and SpellAPI and (SpellAPI.GetSpellCooldownDuration or SpellAPI.GetSpellCooldown)) then
        return nil
    end
    local frameStamp = GetTime and GetTime()
    if frameStamp ~= nil
        and slot.snapshotKnown == true
        and slot.snapshotFrameStamp == frameStamp
    then
        return slot.snapshot
    end
    local cooldown
    if SpellAPI.GetSpellCooldownDuration then
        cooldown = SpellAPI.GetSpellCooldownDuration(spellID, true)
    else
        cooldown = PlainSlotCooldown(slot, spellID)
    end
    if frameStamp ~= nil then
        slot.snapshot = cooldown
        slot.snapshotFrameStamp = frameStamp
        slot.snapshotKnown = true
    end
    return cooldown
end

local function InterruptCooldown()
    if not state.spellsResolved then ResolveInterruptSpellID() end
    if slotCount < 1 then return nil end

    return SlotCooldown(slots[1])
end

local function CooldownRemaining(cooldown)
    if not cooldown then
        return nil
    end

    local remaining
    if cooldown.GetRemainingDuration then
        remaining = cooldown:GetRemainingDuration()
    elseif cooldown.GetRemaining then
        remaining = cooldown:GetRemaining()
    end

    return PlainNumber(remaining)
end

local function CooldownReadyValue(cooldown, remaining)
    if remaining ~= nil then
        return remaining <= 0.05
    end

    if cooldown and cooldown.IsZero then
        local ready = cooldown:IsZero()
        if HasKnownValue(ready) then
            return ready
        end
    end

    return nil
end

-- A plain ready slot settles the union. If both booleans are restricted,
-- return one here and compose both at the native color sink below.
local function CombinedStatus(seedCooldown, seedResolved)
    if not state.spellsResolved then ResolveInterruptSpellID() end

    local plainReady = false
    local secretReady
    local hasSecret = false
    local soonestRemaining
    local primaryCooldown

    for index = 1, slotCount do
        local cooldown
        if index == 1 and seedResolved == true then
            cooldown = seedCooldown
        else
            cooldown = SlotCooldown(slots[index])
        end

        if index == 1 then
            primaryCooldown = cooldown
        end

        local remaining = CooldownRemaining(cooldown)
        local ready = CooldownReadyValue(cooldown, remaining)

        if plainIsSecret(ready) == true then
            if not hasSecret then
                hasSecret = true
                secretReady = ready
            end
        elseif ready == true then
            plainReady = true
        end

        if remaining ~= nil and (soonestRemaining == nil or remaining < soonestRemaining) then
            soonestRemaining = remaining
        end
    end

    if plainReady == true then
        return true, soonestRemaining, primaryCooldown
    end

    if hasSecret then
        return secretReady, soonestRemaining, primaryCooldown
    end

    return false, soonestRemaining, primaryCooldown
end

local function InterruptStatus(cooldown, cooldownResolved)
    local useSnapshot = cooldownResolved ~= true
    local frameStamp = useSnapshot and GetTime and GetTime() or nil
    if frameStamp ~= nil
        and statusSnapshotKnown == true
        and statusSnapshotFrameStamp == frameStamp
        and statusSnapshotGeneration == spellSetGeneration
    then
        return statusSnapshotReady, statusSnapshotRemaining, statusSnapshotCooldown
    end

    local ready, remaining, primaryCooldown = CombinedStatus(cooldown, cooldownResolved)

    if not HasKnownValue(ready) then
        ready = false
    end
    if frameStamp ~= nil and plainIsSecret(ready) ~= true then
        statusSnapshotFrameStamp = frameStamp
        statusSnapshotGeneration = spellSetGeneration
        statusSnapshotReady = ready
        statusSnapshotRemaining = remaining
        statusSnapshotCooldown = primaryCooldown
        statusSnapshotKnown = true
    end

    return ready, remaining, primaryCooldown
end

local function ResolveStatus(status)
    if type(status) == "table" then
        if not status.resolved then
            if status.cooldownResolved ~= true then
                status.cooldown = InterruptCooldown()
                status.cooldownResolved = true
            end
            status.ready, status.remaining = InterruptStatus(status.cooldown, true)
            status.resolved = true
        end

        return status.ready
    end

    local ready = InterruptStatus()
    return ready
end

local function InterruptReadyBoolForTint()
    local ready = InterruptStatus()
    return ready
end

local function ColorFromDB(general, key, defaultR, defaultG, defaultB)
    local color = general[key]
    if type(color) == "table" then
        defaultR = tonumber(color[1] or color["1"]) or defaultR
        defaultG = tonumber(color[2] or color["2"]) or defaultG
        defaultB = tonumber(color[3] or color["3"]) or defaultB
    end

    return defaultR, defaultG, defaultB, 1
end

--- Color objects are cached because indicator refreshes can happen from both
--- spellcast events and cooldown timers.
local function ReadyColors(general)
    general = general or GeneralDB()

    local readyR, readyG, readyB, readyA = ColorFromDB(general, "kickReadyColor", 0, 1, 0)
    local notReadyR, notReadyG, notReadyB, notReadyA = ColorFromDB(general, "kickNotReadyColor", 1, 0, 0)

    if state.readyR == readyR
        and state.readyG == readyG
        and state.readyB == readyB
        and state.readyA == readyA
        and state.notReadyR == notReadyR
        and state.notReadyG == notReadyG
        and state.notReadyB == notReadyB
        and state.notReadyA == notReadyA
        and state.readyColor
        and state.notReadyColor
    then
        return state.readyColor, state.notReadyColor
    end

    state.readyR, state.readyG, state.readyB, state.readyA = readyR, readyG, readyB, readyA
    state.notReadyR, state.notReadyG, state.notReadyB, state.notReadyA = notReadyR, notReadyG, notReadyB, notReadyA

    if CreateColor then
        state.readyColor = CreateColor(readyR, readyG, readyB, readyA)
        state.notReadyColor = CreateColor(notReadyR, notReadyG, notReadyB, notReadyA)
        return state.readyColor, state.notReadyColor
    end

    state.readyColor = {
        GetRGBA = function()
            return readyR, readyG, readyB, readyA
        end,
    }
    state.notReadyColor = {
        GetRGBA = function()
            return notReadyR, notReadyG, notReadyB, notReadyA
        end,
    }

    return state.readyColor, state.notReadyColor
end

local function SecondaryReadyForColor()
    if slotCount < 2 then return false end
    local cooldown = SlotCooldown(slots[2])
    return CooldownReadyValue(cooldown, CooldownRemaining(cooldown))
end

local function SelectReadyColor(isReady, readyColor, notReadyColor)
    if plainIsSecret(isReady) ~= true then
        return isReady == true and readyColor or notReadyColor
    end
    if not EvaluateColorFromBoolean then return notReadyColor end
    local secondary = SecondaryReadyForColor()
    if plainIsSecret(secondary) == true then
        -- Nested native selection implements OR without branching on either
        -- restricted boolean (live CurveUtilDocumentation.lua).
        notReadyColor = EvaluateColorFromBoolean(secondary, readyColor, notReadyColor)
    end
    return EvaluateColorFromBoolean(isReady, readyColor, notReadyColor)
end
KickReady.KickReady_SelectColor = SelectReadyColor
Publish("MSUF_KickReady_SelectColor", KickReady.KickReady_SelectColor)

local function ColorForReady(isReady, general)
    local readyColor, notReadyColor = ReadyColors(general)
    return SelectReadyColor(isReady, readyColor, notReadyColor)
end

local function RGBAForReady(isReady, general)
    general = general or GeneralDB()
    if isReady == true then
        return ColorFromDB(general, "kickReadyColor", 0, 1, 0)
    end
    return ColorFromDB(general, "kickNotReadyColor", 1, 0, 0)
end

-- The compiled record is reused and updated in place on every focus revision.
local focusConfig = Config.records.focus
--- The focus castbar also shows readiness for the Focus Interrupt Tracker.
local function ShouldShow(general, unit)
    local key = unit and KICK_READY_ROW[unit]
    if not key then return false end
    if key == "focus" and focusConfig.focusKickEnabled then return true end
    return general[KICK_READY_SHOW_KEY[key]] == true
end

local function CastbarFeatureActive(general, unit, key)
    local shouldUse = Backend.ShouldUseMSUFCastbar
    if type(shouldUse) == "function" then return shouldUse(unit, general) == true end
    return general[key] ~= false
end

local function FeatureEnabled(general)
    general = general or GeneralDB()
    local target = general.kickReadyShowTarget == true and CastbarFeatureActive(general, "target", "enableTargetCastbar")
    local focus = focusConfig.focusKickEnabled or general.kickReadyShowFocus == true
        and CastbarFeatureActive(general, "focus", "enableFocusCastbar")
    local boss = general.kickReadyShowBoss == true and CastbarFeatureActive(general, "boss", "enableBossCastbar")
    local arena = general.kickReadyShowArena == true and CastbarFeatureActive(general, "arena", "enableArenaCastbar")
    return target or focus or boss or arena
end

--- The fill style follows the unit's own toggle: ShouldShow without the Focus
--- Interrupt Tracker, which shows its readiness on the focus castbar. The
--- castbar's unavailable tint (MSUF_CastbarUtils.lua) gates on the same rule.
local function UnitSupportsFillStyle(general, unit)
    local key = unit and KICK_READY_ROW[unit]
    return key and general[KICK_READY_SHOW_KEY[key]] == true or false
end

local function IndicatorStyle(general)
    if general.kickReadyStyle == "fill" then
        return "fill"
    end

    return (general.kickReadyStyle == "border") and "border" or "box"
end

local function EnsureBox(frame)
    local box = frame.kickReadyBox
    if box then
        return box
    end

    box = PixelLayoutRegion(CreateFrame("Frame", nil, frame._msufHealthVisualRoot or frame))
    box.fill = PixelLayoutRegion(box:CreateTexture(nil, "OVERLAY"))
    box.fill:SetAllPoints()
    box.fill:SetTexture("Interface\\Buttons\\WHITE8x8")
    box:Hide()

    -- What ApplyBoxLayout last wrote (false = nothing yet), created here so the
    -- cast path only ever updates existing keys.
    box._kickReadySize, box._kickReadyTarget, box._kickReadyAnchor = false, false, false
    box._kickReadyOffsetX, box._kickReadyOffsetY = false, false

    frame.kickReadyBox = box
    return box
end

-- 2026-10-26 M+ trace: every cast start and interruptibility switch rewrote a
-- size and anchors that only a castbar resize or a setting change moves (432
-- calls, 3.1 ms). Each write now repeats only when its own inputs differ from
-- the ones on the box. They are stored after the write, so a write that raised
-- is retried by the next call.
local function ApplyBoxLayout(frame, general)
    general = general or GeneralDB()
    local box = EnsureBox(frame)
    -- Only auto size follows the castbar height, so only it reads that.
    local boxSize = general.kickReadyAutoSize == false and tonumber(general.kickReadySize)
    if not boxSize then
        boxSize = frame.statusBar and frame.statusBar:GetHeight() or frame:GetHeight() or 16
    end
    boxSize = math.max(8, math.min(boxSize, 80))
    if box._kickReadySize ~= boxSize then
        box:SetSize(boxSize, boxSize)
        box._kickReadySize = boxSize
    end

    local target = frame.statusBar or frame
    local anchor = general.kickReadyAnchor or "RIGHT"
    local offsetX = tonumber(general.kickReadyOffsetX) or 4
    local offsetY = tonumber(general.kickReadyOffsetY) or 0
    if box._kickReadyTarget ~= target or box._kickReadyAnchor ~= anchor
        or box._kickReadyOffsetX ~= offsetX or box._kickReadyOffsetY ~= offsetY
    then
        local relativePoint = anchor == "RIGHT" and "LEFT"
            or anchor == "LEFT" and "RIGHT"
            or anchor == "TOP" and "BOTTOM"
            or anchor == "BOTTOM" and "TOP"
            or anchor
        box:ClearAllPoints()
        box:SetPoint(relativePoint, target, anchor, offsetX, offsetY)
        box._kickReadyTarget, box._kickReadyAnchor = target, anchor
        box._kickReadyOffsetX, box._kickReadyOffsetY = offsetX, offsetY
    end
    return box
end

local function OutlineTextures(frame)
    local outline = frame and frame._msufOutline
    return outline and outline.top, outline and outline.bottom, outline and outline.left, outline and outline.right
end

local function TintOutline(frame, red, green, blue, alpha)
    local tintRounded = Rounded.RoundedCastbar_TintOutline
    if type(tintRounded) == "function" and tintRounded(frame, red, green, blue, alpha) then
        frame._kickReadyBorderTinted = true
        return
    end

    local host = frame and (frame._msufOutlineHost or (frame._msufOutline and frame._msufOutline._host))
    if host and host.SetBackdropBorderColor and host.IsShown and host:IsShown() then
        host:SetBackdropBorderColor(red, green, blue, alpha)
        frame._kickReadyBorderTinted = true
        return
    end

    -- Compatibility with frames created by an older in-session implementation.
    if host and host.IsShown and not host:IsShown() then
        return
    end
    local top, bottom, left, right = OutlineTextures(frame)
    if not top then
        return
    end

    top:SetVertexColor(red, green, blue, alpha)
    bottom:SetVertexColor(red, green, blue, alpha)
    left:SetVertexColor(red, green, blue, alpha)
    right:SetVertexColor(red, green, blue, alpha)
    frame._kickReadyBorderTinted = true
end

local function RestoreOutline(frame)
    if not (frame and frame._kickReadyBorderTinted) then
        return
    end

    frame._kickReadyBorderTinted = nil

    -- Castbars/MSUF_CastbarStyle.lua loads before this file in every TOC.
    Style.ApplyCastbarOutline(frame, true)
end

--- Raw interruptibility can be nil, false, true, or a wrapped/secret value
--- depending on which castbar path produced the state. Preserve "known false"
--- instead of collapsing it with "unknown".
local function ResolveRawNotInterruptible(frame, castState)
    if castState then
        local rawValue = castState.apiNotInterruptibleRaw
        if HasKnownValue(rawValue) then
            return rawValue
        end
    end

    if frame then
        local rawValue = frame._msufApiNotInterruptibleRaw
        if HasKnownValue(rawValue) then
            return rawValue
        end

        return frame.MSUF_apiNotInterruptibleRaw
    end

    return nil
end

local function NotInterruptibleColor()
    if not state.notInterruptibleColor and CreateColor then
        state.notInterruptibleColor = CreateColor(0.6, 0.6, 0.6, 1)
    end

    return state.notInterruptibleColor
end

local function MarkActiveIndicatorFrame(frame)
    if not frame or activeIndicatorFrames[frame] then return end
    activeIndicatorFrames[frame] = true
    activeIndicatorFrameCount = activeIndicatorFrameCount + 1
    if UpdateCooldownEventRegistration then
        UpdateCooldownEventRegistration()
    end
end

local function MarkInactiveIndicatorFrame(frame)
    if not frame or not activeIndicatorFrames[frame] then return end
    activeIndicatorFrames[frame] = nil
    activeIndicatorFrameCount = activeIndicatorFrameCount - 1
    if activeIndicatorFrameCount < 0 then activeIndicatorFrameCount = 0 end
    if UpdateCooldownEventRegistration then
        UpdateCooldownEventRegistration()
    end
end

local function MarkActiveFillFrame(frame)
    if not frame or fillActiveFrames[frame] then return end
    fillActiveFrames[frame] = true
    fillActiveFrameCount = fillActiveFrameCount + 1
    if UpdateCooldownEventRegistration then
        UpdateCooldownEventRegistration()
    end
end

local function MarkInactiveFillFrame(frame)
    if not frame or not fillActiveFrames[frame] then return end
    fillActiveFrames[frame] = nil
    fillActiveFrameCount = fillActiveFrameCount - 1
    if fillActiveFrameCount < 0 then fillActiveFrameCount = 0 end
    if UpdateCooldownEventRegistration then
        UpdateCooldownEventRegistration()
    end
end

local function EvaluateIndicatorRGBA(isReady, rawNotInterruptible, general)
    local readySecret = plainIsSecret(isReady) == true
    local rawSecret = plainIsSecret(rawNotInterruptible) == true
    if not rawSecret and rawNotInterruptible == true then
        return 0.6, 0.6, 0.6, 1, not readySecret
    end
    local red, green, blue, alpha
    if readySecret then
        general = general or GeneralDB()
        local readyR, readyG, readyB, readyA = ColorFromDB(general, "kickReadyColor", 0, 1, 0)
        local notReadyR, notReadyG, notReadyB = ColorFromDB(general, "kickNotReadyColor", 1, 0, 0)

        if EvaluateColorValueFromBoolean then
            local secondary = SecondaryReadyForColor()
            if plainIsSecret(secondary) == true then
                notReadyR = EvaluateColorValueFromBoolean(secondary, readyR, notReadyR)
                notReadyG = EvaluateColorValueFromBoolean(secondary, readyG, notReadyG)
                notReadyB = EvaluateColorValueFromBoolean(secondary, readyB, notReadyB)
            end
            red = EvaluateColorValueFromBoolean(isReady, readyR, notReadyR)
            green = EvaluateColorValueFromBoolean(isReady, readyG, notReadyG)
            blue = EvaluateColorValueFromBoolean(isReady, readyB, notReadyB)
            alpha = readyA
        elseif EvaluateColorFromBoolean then
            local color = ColorForReady(isReady, general)
            if color and color.GetRGBA then
                red, green, blue, alpha = color:GetRGBA()
            end
        end

        if not HasKnownValue(red) then
            red, green, blue, alpha = notReadyR, notReadyG, notReadyB, 1
        end
    else
        red, green, blue, alpha = RGBAForReady(isReady == true, general)
    end

    local cacheable = not readySecret and not rawSecret

    if (rawSecret or (rawNotInterruptible ~= nil and rawNotInterruptible ~= false))
        and EvaluateColorValueFromBoolean
    then
        return EvaluateColorValueFromBoolean(rawNotInterruptible, 0.6, red),
            EvaluateColorValueFromBoolean(rawNotInterruptible, 0.6, green),
            EvaluateColorValueFromBoolean(rawNotInterruptible, 0.6, blue),
            alpha,
            false
    end

    -- Compatibility fallback for clients exposing only the older color-object
    -- evaluator. Current Midnight clients take the allocation-free scalar path.
    if (rawSecret or (rawNotInterruptible ~= nil and rawNotInterruptible ~= false))
        and EvaluateColorFromBoolean
    then
        local color = EvaluateColorFromBoolean(rawNotInterruptible, NotInterruptibleColor(), ColorForReady(isReady, general))
        if color and color.GetRGBA then
            red, green, blue, alpha = color:GetRGBA()
            return red, green, blue, alpha, false
        end
    end

    return red, green, blue, alpha, cacheable
end

local function RawInterruptibleKey(value)
    if plainIsSecret(value) == true then
        return nil
    end
    if value == nil then
        return ""
    end
    if value == true then
        return "1"
    end
    if value == false then
        return "0"
    end
    return tostring(value)
end

local function HideIndicatorVisual(frame)
    if not frame then
        return
    end

    frame._msufKickReadyVisualKey = nil

    if frame.kickReadyBox then
        frame.kickReadyBox:Hide()
        frame.kickReadyBox._kickReadyShown = nil
    end

    RestoreOutline(frame)
end

local function HideProjection(projection)
    if not projection._msufShown then return end
    projection._msufShown = nil
    projection:Hide()
    projection.marker:Hide()
    projection.segment:Hide()
end

local function HideTimeProjection(frame)
    local list = frame and frame._msufKickTimeProjections
    if list then for i = 1, #list do HideProjection(list[i]) end end
end

-- The marker and shade are regions of the castbar's own status bar, drawn on
-- ARTWORK below its OVERLAY cast/time text. A mask covering exactly the bar
-- clips the marker, and the fill's own masks (rounded or slanted bars) are
-- borrowed by both, so they keep the bar's shape. Borrowed references are only re-attached
-- when the fill's mask set changes.
local function SyncProjectionMasks(frame, projection)
    local statusBar = frame.statusBar
    local fill = statusBar.GetStatusBarTexture and statusBar:GetStatusBarTexture()
    local count = fill and fill.GetNumMaskTextures and fill:GetNumMaskTextures() or 0
    if plainIsSecret(count) == true or type(count) ~= "number" then count = 0 end
    local borrowed = projection._msufBorrowedMasks
    local borrowedCount = #borrowed
    if count == 0 and borrowedCount == 0 then return end
    local same = borrowedCount == count
    for index = 1, count do
        if same and borrowed[index] ~= fill:GetMaskTexture(index) then same = false end
    end
    if same then return end
    local marker, segment = projection.marker, projection.segment
    for index = #borrowed, 1, -1 do
        marker:RemoveMaskTexture(borrowed[index])
        segment:RemoveMaskTexture(borrowed[index])
        borrowed[index] = nil
    end
    for index = 1, count do
        local mask = fill:GetMaskTexture(index)
        if mask and plainIsSecret(mask) ~= true then
            marker:AddMaskTexture(mask)
            segment:AddMaskTexture(mask)
            borrowed[#borrowed + 1] = mask
        end
    end
end

local function EnsureProjection(frame, list, index)
    local projection = list[index]
    if projection then return projection end
    local statusBar = frame.statusBar
    -- An invisible native bar locates the cooldown end on the cast interval.
    projection = PixelLayoutRegion(CreateFrame("StatusBar", nil, statusBar))
    projection:SetAllPoints(statusBar)
    projection:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    projection:SetStatusBarColor(0, 0, 0, 0)
    projection:Hide()
    local clip = frame._msufKickProjectionClip
    if not clip then
        clip = PixelLayoutRegion(statusBar:CreateMaskTexture(nil, "ARTWORK"))
        clip:SetTexture("Interface\\Buttons\\WHITE8X8", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        clip:SetAllPoints(statusBar)
        frame._msufKickProjectionClip = clip
    end
    projection.marker = PixelLayoutRegion(statusBar:CreateTexture(nil, "ARTWORK", nil, 7))
    projection.marker:SetWidth(2)
    projection.marker:AddMaskTexture(clip)
    projection.marker:Hide()
    -- The shade spans from the fill edge to the bar end and never leaves it.
    projection.segment = PixelLayoutRegion(statusBar:CreateTexture(nil, "ARTWORK", nil, 6))
    projection.segment:Hide()
    projection._msufBorrowedMasks = {}
    list[index] = projection
    return projection
end

-- Absolute timestamps go directly into native StatusBar sinks. Its fill
-- texture locates the cooldown end within the cast interval without Lua
-- arithmetic or comparisons on possibly restricted times. Each interrupt
-- keeps its own marker; two restricted cooldowns are never sorted in Lua.
-- Only the three value sinks are written per refresh; anchors, colours and
-- masks are rewritten when the direction, options or ready colour change.
local function CreateProjectionPainter(SlotCooldown, slots, state)
local slotCount = 0
local function RefreshTimeProjection(frame, castState, general, active)
    if not KickReady.timeProjectionSupported then return end
    if not active or frame.isNotInterruptible == true or frame.MSUF_kickInterruptibleConfirmed == false
        or (castState and castState.isNotInterruptible == true) or not ShouldShow(general, frame.unit)
        or not (general.kickReadyTimeMarker or general.kickReadyTimeSegment) then
        HideTimeProjection(frame)
        return
    end
    local duration = frame.MSUF_durationObj or (castState and castState.durationObj)
    if not duration or not duration.GetStartTime or not duration.GetEndTime then
        HideTimeProjection(frame)
        return
    end
    if not state.spellsResolved then ResolveInterruptSpellID() end
    local list = frame._msufKickTimeProjections
    if not list then
        list = {}
        frame._msufKickTimeProjections = list
    end
    local raw = ResolveRawNotInterruptible(frame, castState)
    local rawSecret = plainIsSecret(raw) == true
    -- The shade marks the time left after the interrupt recovers, so the
    -- projection fills the way the bar's moving edge travels: a draining
    -- channel runs from the far side of its anchor.
    local reverse = (frame._msufStripeReverseFill == true) ~= (frame._msufCountsDown == true)
    local showMarker, showSegment = general.kickReadyTimeMarker == true, general.kickReadyTimeSegment == true
    local r, g, b, a = RGBAForReady(true, general)
    for index = 1, slotCount do
        local cooldown = SlotCooldown(slots[index])
        if cooldown and cooldown.GetEndTime then
            local projection = EnsureProjection(frame, list, index)
            local marker, segment = projection.marker, projection.segment
            if projection._msufReverse ~= reverse then
                projection._msufReverse = reverse
                projection:SetReverseFill(reverse)
                local fill = projection:GetStatusBarTexture()
                marker:ClearAllPoints()
                segment:ClearAllPoints()
                -- The marker sits just past the fill edge; when the interrupt
                -- recovers only after the cast ends, the full fill pushes it
                -- outside the bar and the clip mask hides it.
                if reverse then
                    marker:SetPoint("TOPRIGHT", fill, "TOPLEFT", 0, 0)
                    marker:SetPoint("BOTTOMRIGHT", fill, "BOTTOMLEFT", 0, 0)
                    segment:SetPoint("TOPLEFT", projection, "TOPLEFT", 0, 0)
                    segment:SetPoint("BOTTOMRIGHT", fill, "BOTTOMLEFT", 0, 0)
                else
                    marker:SetPoint("TOPLEFT", fill, "TOPRIGHT", 0, 0)
                    marker:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT", 0, 0)
                    segment:SetPoint("TOPLEFT", fill, "TOPRIGHT", 0, 0)
                    segment:SetPoint("BOTTOMRIGHT", projection, "BOTTOMRIGHT", 0, 0)
                end
            end
            if projection._msufR ~= r or projection._msufG ~= g or projection._msufB ~= b or projection._msufA ~= a then
                projection._msufR, projection._msufG, projection._msufB, projection._msufA = r, g, b, a
                marker:SetColorTexture(r, g, b, a)
                segment:SetColorTexture(r, g, b, .25 * a)
            end
            SyncProjectionMasks(frame, projection)
            projection:SetMinMaxValues(duration:GetStartTime(), duration:GetEndTime())
            projection:SetValue(cooldown:GetEndTime())
            if rawSecret then
                -- Restricted interruptibility hides both natively.
                marker:SetAlphaFromBoolean(raw, 0, 1)
                segment:SetAlphaFromBoolean(raw, 0, 1)
                projection._msufAlpha = nil
            else
                local alpha = raw == true and 0 or 1
                if projection._msufAlpha ~= alpha then
                    projection._msufAlpha = alpha
                    marker:SetAlpha(alpha)
                    segment:SetAlpha(alpha)
                end
            end
            if not projection._msufShown or projection._msufMarker ~= showMarker or projection._msufSegment ~= showSegment then
                projection._msufShown, projection._msufMarker, projection._msufSegment = true, showMarker, showSegment
                projection:Show()
                marker:SetShown(showMarker)
                segment:SetShown(showSegment)
            end
        elseif list[index] then HideProjection(list[index]) end
    end
    for index = slotCount + 1, #list do HideProjection(list[index]) end
end
return RefreshTimeProjection, function(count) slotCount = count end
end
local RefreshTimeProjection
RefreshTimeProjection, UpdateProjectionSlots = CreateProjectionPainter(SlotCooldown, slots, state)

-- A cooldown reset or reduction moves the recovery point without changing
-- the displayed readiness; re-seat the projections of active casts only.
local function RefreshActiveProjections()
    if not KickReady.timeProjectionSupported then return end
    local general = GeneralDB()
    if not (general.kickReadyTimeMarker or general.kickReadyTimeSegment) then return end
    for frame in pairs(activeIndicatorFrames) do
        RefreshTimeProjection(frame, nil, general, frame.MSUF_castActive)
    end
    for frame in pairs(fillActiveFrames) do
        RefreshTimeProjection(frame, nil, general, frame.MSUF_castActive)
    end
end

-- Stop tracking immediately, but leave the last paint intact for the castbar fade.
function KickReady.ReleaseFrame(frame)
    MarkInactiveIndicatorFrame(frame)
    MarkInactiveFillFrame(frame)
end

local function HideIndicator(frame)
    HideTimeProjection(frame)
    KickReady.ReleaseFrame(frame)
    HideIndicatorVisual(frame)
end

--- Per-frame decorator entry. It never starts or stops casts; it only shows,
--- hides, or recolors the indicator on frames that are already active.
local function CreateFramePainter(MarkActiveIndicatorFrame, MarkInactiveIndicatorFrame,
    MarkActiveFillFrame, MarkInactiveFillFrame, HideIndicator, RefreshTimeProjection)
local function RefreshFrame(frame, castState, status, general, updateFillColor)
    if not frame then
        return
    end

    if not frame.statusBar then
        HideIndicator(frame)
        return
    end

    general = general or GeneralDB()

    local castStateTable = type(castState) == "table" and castState or nil
    local active = frame.MSUF_castActive or (castStateTable and castStateTable.active)
    local style = IndicatorStyle(general)
    RefreshTimeProjection(frame, castStateTable, general, active)

    if style == "fill" then
        MarkInactiveIndicatorFrame(frame)
        HideIndicatorVisual(frame)

        local paintsFill = UnitSupportsFillStyle(general, frame.unit)
        local focusTracker = frame.unit == "focus" and focusConfig.focusKickEnabled
        if not (paintsFill or focusTracker) or not active then
            MarkInactiveFillFrame(frame)
            return
        end

        if frame.isNotInterruptible == true
            or frame.MSUF_kickInterruptibleConfirmed == false
            or (castStateTable and castStateTable.isNotInterruptible == true)
        then
            MarkInactiveFillFrame(frame)
            return
        end

        MarkActiveFillFrame(frame)
        if paintsFill and updateFillColor == true and frame.UpdateColorForInterruptible then
            frame:UpdateColorForInterruptible()
        end
        return
    end

    MarkInactiveFillFrame(frame)
    if not ShouldShow(general, frame.unit) or not active then
        HideIndicator(frame)
        return
    end
    if slotCount == 0 and state.knowsInterrupt ~= true and not frame._msufIsPreview then
        HideIndicator(frame)
        return
    end

    if frame.isNotInterruptible == true
        or frame.MSUF_kickInterruptibleConfirmed == false
        or (castStateTable and castStateTable.isNotInterruptible == true)
    then
        HideIndicator(frame)
        return
    end

    MarkActiveIndicatorFrame(frame)

    local isReady = ResolveStatus(status)
    local rawNotInterruptible = ResolveRawNotInterruptible(frame, castStateTable)
    local red, green, blue, alpha, cacheable = EvaluateIndicatorRGBA(isReady, rawNotInterruptible, general)
    local rawKey = cacheable and RawInterruptibleKey(rawNotInterruptible) or nil
    -- rawKey is nil for anything secret (a secret readiness in combat), so the
    -- cache and ready below only ever read plain values.
    local remember = rawKey ~= nil
    local ready = remember and isReady == true
    -- The last painted visual, field by field (plain values only: rawKey is nil
    -- for anything secret). _msufKickReadyVisualKey is its validity flag; the
    -- outline and layout owners reset it to nil to force the next paint.
    if remember
        and frame._msufKickReadyVisualKey == true
        and frame._msufKickReadyVisualStyle == style
        and frame._msufKickReadyVisualReady == ready
        and frame._msufKickReadyVisualRaw == rawKey
        and frame._msufKickReadyVisualR == red
        and frame._msufKickReadyVisualG == green
        and frame._msufKickReadyVisualB == blue
        and frame._msufKickReadyVisualA == alpha
    then
        return
    end
    if remember then
        frame._msufKickReadyVisualStyle = style
        frame._msufKickReadyVisualReady = ready
        frame._msufKickReadyVisualRaw = rawKey
        frame._msufKickReadyVisualR = red
        frame._msufKickReadyVisualG = green
        frame._msufKickReadyVisualB = blue
        frame._msufKickReadyVisualA = alpha
    end

    if style == "border" then
        if frame.kickReadyBox then
            frame.kickReadyBox:Hide()
            frame.kickReadyBox._kickReadyShown = nil
        end

        TintOutline(frame, red, green, blue, alpha)
        frame._msufKickReadyVisualKey = (remember and frame._kickReadyBorderTinted) and true or nil
        return
    end

    RestoreOutline(frame)

    local box = ApplyBoxLayout(frame, general)
    box.fill:SetVertexColor(red, green, blue, alpha)

    if HasKnownValue(rawNotInterruptible) and box.SetAlphaFromBoolean then
        box:SetAlphaFromBoolean(rawNotInterruptible, 0, 1)
    else
        box:SetAlpha(1)
    end

    box:Show()
    box._kickReadyShown = true
    frame._msufKickReadyVisualKey = remember or nil
end
return RefreshFrame
end
local RefreshFrame = CreateFramePainter(MarkActiveIndicatorFrame, MarkInactiveIndicatorFrame,
    MarkActiveFillFrame, MarkInactiveFillFrame, HideIndicator, RefreshTimeProjection)
local function SampleCooldown(cooldown) return cooldown end
local function IgnoreSampleRegistration() end
function KickReady.CreateSamplePainter(status)
    local projection = status.projection
    local project, setCount = CreateProjectionPainter(SampleCooldown, projection.cooldowns, { spellsResolved = true })
    local function HideSample(frame)
        HideTimeProjection(frame)
        HideIndicatorVisual(frame)
    end
    -- Like the live bar: the cast color while the interrupt is ready, else the unavailable color.
    local function FillSample(frame)
        if not UnitSupportsFillStyle(GeneralDB(), frame.unit) then return end
        local utils = Castbars.Utils
        local r, g, b, nr, ng, nb = utils.ResolveCastbarColors(frame.unit)
        local ur, ug, ub, ua = utils.ResolveInterruptUnavailableCastColor()
        utils.Castbar_ApplyNonInterruptibleTint(frame, frame.isNotInterruptible,
            nr, ng, nb, 1, r, g, b, 1, frame.isNotInterruptible, ur, ug, ub, ua, status.ready, true)
    end
    local paint = CreateFramePainter(IgnoreSampleRegistration, IgnoreSampleRegistration,
        FillSample, IgnoreSampleRegistration, HideSample, project)
    return function(frame, castState, general)
        setCount(#projection.cooldowns)
        frame.MSUF_durationObj = projection.duration
        return paint(frame, castState, status, general)
    end
end

--- PERF: RefreshAll/RefreshActive/KickReady.KickReady_RefreshFrame run per cooldown or
--- castbar event; a fresh status table per call is steady combat garbage. The
--- shared scratch is safe because the status never escapes these calls and the
--- three entry points never nest into each other.
local scratchStatus = {}
local function AcquireScratchStatus()
    scratchStatus.resolved = nil
    scratchStatus.ready = nil
    scratchStatus.remaining = nil
    scratchStatus.cooldown = nil
    scratchStatus.cooldownResolved = nil
    return scratchStatus
end

local function StatusCooldown(status)
    if status.cooldownResolved ~= true then
        status.cooldown = InterruptCooldown()
        status.cooldownResolved = true
    end
    return status.cooldown
end

-- Fill frames and active consumers read readiness outside the castbar pass,
-- so the pass resolves it for them (its result arms the next wake).
local function ResolveFillStatus(status)
    if status.resolved or (fillActiveFrameCount <= 0 and activeConsumerCount <= 0) then
        return
    end

    local cooldown = StatusCooldown(status)
    status.ready, status.remaining = InterruptStatus(cooldown, true)
    status.resolved = HasKnownValue(status.ready)
end

local function RecordDisplayedReady(status)
    if status.resolved ~= true then
        return
    end

    if HasKnownValue(status.ready) and plainIsSecret(status.ready) ~= true then
        state.cooldownDisplayReady = status.ready == true
    else
        -- A readable cooldown from one slot says nothing about the other
        -- slot's secret readiness or the color selected by the native sink.
        state.cooldownDisplayReady = nil
    end
end

local function RefreshAll(updateFillColor)
    local status = AcquireScratchStatus()
    local general = GeneralDB()

    -- Keep this traversal direct. RefreshAll is event-driven and a capturing
    -- callback here produced one short-lived closure on every refresh.
    RefreshFrame(Frames.target, nil, status, general, updateFillColor)
    RefreshFrame(Frames.focus, nil, status, general, updateFillColor)

    -- Boss, then arena: every built pool (MSUF_CastbarPools.lua).
    local pools = MSUF.Castbars and MSUF.Castbars.Pools
    local poolOrder = pools and pools.order
    for poolIndex = 1, poolOrder and #poolOrder or 0 do
        local castbars = poolOrder[poolIndex].Castbars()
        if type(castbars) == "table" then
            for index = 1, #castbars do
                RefreshFrame(castbars[index], nil, status, general, updateFillColor)
            end
        end
    end

    ResolveFillStatus(status)
    RecordDisplayedReady(status)

    return status.remaining, status.resolved == true, status.cooldown, status.cooldownResolved == true
end

local function QueueActiveRefreshFrame(frame)
    if not frame or frame._msufKickReadyQueuedRefresh == true then
        return
    end
    frame._msufKickReadyQueuedRefresh = true
    refreshActiveFrames[#refreshActiveFrames + 1] = frame
end

local function QueueActiveRefreshFrames(frames)
    for frame in pairs(frames) do
        QueueActiveRefreshFrame(frame)
    end
end

local function RefreshActive(updateFillColor, seededReady, seededRemaining, seededCooldown, seededCooldownResolved)
    local status = AcquireScratchStatus()
    if seededCooldownResolved == true then
        status.cooldown = seededCooldown
        status.cooldownResolved = true
    end
    if HasKnownValue(seededReady) then
        status.ready = seededReady
        status.remaining = seededRemaining
        status.resolved = true
    end
    local general = GeneralDB()

    QueueActiveRefreshFrames(activeIndicatorFrames)
    QueueActiveRefreshFrames(fillActiveFrames)

    for index = 1, #refreshActiveFrames do
        local frame = refreshActiveFrames[index]
        refreshActiveFrames[index] = nil
        if frame then
            frame._msufKickReadyQueuedRefresh = nil
            RefreshFrame(frame, nil, status, general, updateFillColor)
        end
    end

    ResolveFillStatus(status)
    RecordDisplayedReady(status)

    return status.remaining, status.resolved == true, status.cooldown, status.cooldownResolved == true
end

local function RefreshExternalReadyConsumers()
    local refreshFocusKick = FocusKick.FocusKick_RefreshReadyColor
    if type(refreshFocusKick) == "function" then
        refreshFocusKick()
    end
end

-- Runs last on every path, after the engine's own state (wakes, event
-- registration, displayed readiness) is settled. reason:
--   "readiness"   readiness may have changed (active consumers)
--   "projection"  readiness is unchanged, a cooldown's end may have moved (active)
--   "settings"    MSUF's indicator settings were applied (every consumer)
-- An inactive consumer reads readiness fresh when its next cast starts.
-- Each callback is another addon's code, so each runs in its own turn
-- (MSUF.RunEach, Kernel/MSUF_Boundary.lua, resolved here at use): a raising
-- one goes to the error handler, the others are still told, and the displayed
-- readiness it never painted cannot dedupe the next event. consumersOpen
-- counts callbacks entered and not yet returned: a pass that leaves it higher
-- had a raise, and puts it back, so a notify from inside a callback still
-- balances.
local consumersOpen = 0
local function NotifyConsumer(owner, onChange, reason, everyone)
    if not (everyone or activeConsumers[owner]) then return end
    consumersOpen = consumersOpen + 1
    onChange(reason)
    consumersOpen = consumersOpen - 1
end

local function NotifyConsumers(reason)
    local open = consumersOpen
    MSUF.RunEach(consumers, NotifyConsumer, reason, reason == "settings")
    if consumersOpen ~= open then
        consumersOpen = open
        state.cooldownDisplayReady = nil
    end
end

-- One native completion callback per slot; no polling or Lua OnUpdate.
local function EnsureCooldownWakeFrame(slot)
    if cooldownWakeUnsupported then
        return nil
    end
    if slot.wakeFrame then
        return slot.wakeFrame
    end

    local frame = PixelLayoutRegion(CreateFrame("Cooldown", nil, eventFrame or UIParent))
    if not (frame and frame.SetCooldownFromDurationObject and frame.SetScript) then
        cooldownWakeUnsupported = true
        return nil
    end

    if frame.SetSize then frame:SetSize(1, 1) end
    if frame.SetAlpha then frame:SetAlpha(0) end
    if frame.SetDrawSwipe then frame:SetDrawSwipe(false) end
    if frame.SetDrawEdge then frame:SetDrawEdge(false) end
    if frame.SetDrawBling then frame:SetDrawBling(false) end
    if frame.SetHideCountdownNumbers then frame:SetHideCountdownNumbers(true) end
    frame:SetScript("OnCooldownDone", function()
        if HandleCooldownWakeDone then
            HandleCooldownWakeDone(slot)
        end
    end)
    if frame.Show then frame:Show() end

    slot.wakeFrame = frame
    return frame
end

-- A completed wake (false) still needs its first clear. Only nil means already cleared or never bound.
local function ClearSlotWake(slot)
    slot.wakeArmed, slot.wakeEndTime = nil, nil
    local wakeFrame = slot.wakeFrame
    if wakeFrame and wakeFrame.Clear then wakeFrame:Clear() end
end

ClearCooldownWake = function()
    cooldownTimerGeneration = cooldownTimerGeneration + 1
    cooldownTimerEndTime = nil
    for index = 1, #slots do
        local slot = slots[index]
        if slot.wakeArmed ~= nil then ClearSlotWake(slot) end
    end
end

local ScheduleCooldownRefresh

--- The plain-cooldown wake (clients without a native completion frame). One
--- stable callback keyed in the Kernel scheduler: a reschedule replaces the
--- deadline, and a newer generation (a reschedule or ClearCooldownWake)
--- retires a wake that is already due.
local function OnCooldownTimer()
    if cooldownTimerArmedGeneration ~= cooldownTimerGeneration then return end
    cooldownTimerEndTime = nil
    local remaining, resolved, nextCooldown, nextCooldownResolved = RefreshAll(true)
    RefreshExternalReadyConsumers()
    if resolved then
        ScheduleCooldownRefresh(remaining, true, nextCooldown, nextCooldownResolved)
    end
    if activeConsumerCount > 0 then NotifyConsumers("readiness") end
end

ScheduleCooldownRefresh = function(remaining, remainingResolved, cooldown, cooldownResolved)
    if activeIndicatorFrameCount <= 0 and fillActiveFrameCount <= 0 and activeConsumerCount <= 0 then
        ClearCooldownWake()
        return false
    end

    if cooldownResolved ~= true then
        cooldown = InterruptCooldown()
        cooldownResolved = true
    end
    local armed = false
    for index = 1, slotCount do
        local slot = slots[index]
        local slotCooldown = (index == 1) and cooldown or SlotCooldown(slot)
        if slotCooldown then
            local slotRemaining = CooldownRemaining(slotCooldown)
            -- Keep wakes through the final 50 ms: visual readiness has a
            -- tolerance, but native completion fires only at actual zero.
            local slotRunning = slotRemaining == nil or slotRemaining > 0
            -- Only a native Duration object can arm the completion frame; the
            -- plain Classic view takes the timer below.
            local wakeFrame = slotRunning and slotCooldown ~= slot.plainCooldown and EnsureCooldownWakeFrame(slot) or nil
            if wakeFrame then
                if not armed then
                    cooldownTimerGeneration = cooldownTimerGeneration + 1
                    cooldownTimerEndTime = nil
                    armed = true
                end
                -- GetEndTime's default is real time, including mod-rate.
                -- Compare exact public deadlines, never object/event identity
                -- or a tolerance that could swallow a reset. Secrets rebind.
                local endTime
                if slotRemaining ~= nil and slotCooldown.GetEndTime then
                    endTime = PlainNumber(slotCooldown:GetEndTime())
                end
                if not slot.wakeArmed or endTime == nil or slot.wakeEndTime ~= endTime then
                    slot.wakeEndTime = endTime
                    slot.wakeArmed = true
                    wakeFrame:SetCooldownFromDurationObject(slotCooldown, true)
                end
            elseif not slotRunning and slot.wakeArmed ~= nil then
                ClearSlotWake(slot)
            end
        end
    end

    if armed then
        return true
    end

    if cooldownTimerEndTime then
        if remaining and remaining > 0.05 then
            local delay = math.min(remaining + 0.05, 90)
            local fireAt = Now() + delay
            local drift = fireAt - cooldownTimerEndTime
            if drift < 0 then
                drift = -drift
            end

            if drift <= 0.10 then
                return
            end
        end
        cooldownTimerGeneration = cooldownTimerGeneration + 1
    end

    cooldownTimerEndTime = nil

    if remaining == nil and not remainingResolved then
        remaining = CooldownRemaining(cooldown)
    end

    if not (remaining and remaining > 0.05 and TimerAPI and TimerAPI.After) then
        return false
    end

    cooldownTimerGeneration = cooldownTimerGeneration + 1
    cooldownTimerArmedGeneration = cooldownTimerGeneration
    local delay = math.min(remaining + 0.05, 90)
    cooldownTimerEndTime = Now() + delay

    Scheduler.ScheduleAfter(OnCooldownTimer, delay, OnCooldownTimer)
    return true
end

HandleCooldownWakeDone = function(slot)
    if not (slot and slot.wakeArmed) then
        return
    end
    slot.wakeArmed = false

    if activeIndicatorFrameCount <= 0 and fillActiveFrameCount <= 0 and activeConsumerCount <= 0 then
        return
    end

    InvalidateCooldownSnapshot()
    local ready, remaining, cooldown = CombinedStatus()
    RefreshActive(true, ready, remaining, cooldown, true)
    RefreshExternalReadyConsumers()
    if activeConsumerCount > 0 then NotifyConsumers("readiness") end
end

function KickReady.KickReady_Init()
    if not FeatureEnabled() then return nil end
    ResolveInterruptSpellID()
    return state.spellID
end

function KickReady.KickReady_IsReady()
    if not FeatureEnabled() then return nil end
    local ready = InterruptStatus()
    return ready
end

function KickReady.KickReady_GetSpellID()
    if not FeatureEnabled() then return nil end
    if not state.spellsResolved then ResolveInterruptSpellID() end
    return state.spellID
end

function KickReady.KickReady_GetReadyBoolForTint()
    if not FeatureEnabled() then return nil end
    if not state.spellsResolved then ResolveInterruptSpellID() end
    if not state.spellID and state.knowsInterrupt ~= true then return nil end
    return InterruptReadyBoolForTint()
end

function KickReady.KickReady_EvaluateRGBA(ready, rawNotInterruptible)
    local red, green, blue, alpha = EvaluateIndicatorRGBA(ready, rawNotInterruptible)
    return red, green, blue, alpha
end

function KickReady.KickReady_ApplyLayout(frame)
    local general = GeneralDB()
    local style = IndicatorStyle(general)
    if style == "fill" then
        HideIndicatorVisual(frame)
        return
    end

    if style == "box" and frame and ShouldShow(general, frame.unit) then
        ApplyBoxLayout(frame, general)
    end
end

function KickReady.KickReady_RefreshFrame(frame, castState)
    if frame and frame._msufKickReadyDisabledRevision == Config.revision
        and frame._msufKickReadyDisabledUnit == frame.unit and fillActiveFrameCount == 0 and activeConsumerCount == 0 then
        state.cooldownDisplayReady = nil
        return
    end
    local general = GeneralDB()
    -- A disabled frame with no owned visuals has nothing to clear. Keep the
    -- shared cooldown path while any fill or independent consumer needs it.
    if frame and fillActiveFrameCount == 0 and activeConsumerCount == 0
        and not ShouldShow(general, frame.unit) and not activeIndicatorFrames[frame]
        and not frame.kickReadyBox and not frame._kickReadyBorderTinted and not frame._msufKickTimeProjections then
        frame._msufKickReadyDisabledRevision = Config.revision
        frame._msufKickReadyDisabledUnit = frame.unit
        state.cooldownDisplayReady = nil
        return
    end
    -- A different unit or enabled revision can acquire visuals before rebinding.
    if frame then frame._msufKickReadyDisabledRevision = nil end
    local status = AcquireScratchStatus()
    RefreshFrame(frame, castState, status, general)
    ResolveFillStatus(status)
    -- One frame's paint cannot certify the readiness displayed by all frames.
    state.cooldownDisplayReady = nil
    if status.cooldownResolved == true then
        ScheduleCooldownRefresh(status.remaining, true, status.cooldown, true)
    end
end

-- The outline owner only needs a new paint after replacing its edges. Keep
-- this independent of shared scratch status and cooldown wake scheduling.
function KickReady.KickReady_RefreshOutline(frame)
    if not (frame and frame._kickReadyBorderTinted) then return end
    frame._msufKickReadyVisualKey = nil
    RefreshFrame(frame)
    state.cooldownDisplayReady = nil
end

-- The nameplate consumer shows readiness only while MSUF's own switch
-- (Castbars > Interrupt Ready Indicator > Show on enemy nameplates) is on;
-- registering alone starts nothing.
local function EngineEnabled()
    local general = GeneralDB()
    return independentConsumerCount > 0
        or (consumerCount > 0 and general.kickReadyShowNameplates == true) or FeatureEnabled(general)
end

local function RefreshEngine()
    local enabled = EngineEnabled()
    if enabled then ResolveInterruptSpellID() end
    if UpdateLifecycleEventRegistration then UpdateLifecycleEventRegistration(enabled) end
    if not enabled then
        ClearCooldownWake()
        InvalidateCooldownSnapshot()
        local remaining, resolved = RefreshAll(false)
        if UpdateCooldownEventRegistration then UpdateCooldownEventRegistration() end
        return remaining, resolved
    end
    local remaining, resolved, cooldown, cooldownResolved = RefreshAll(true)
    if resolved then
        ScheduleCooldownRefresh(remaining, true, cooldown, cooldownResolved)
    end
    if UpdateCooldownEventRegistration then
        UpdateCooldownEventRegistration()
    end
    return remaining, resolved
end

KickReady.RefreshEngine = RefreshEngine

-- MSUF's settings path (the castbar menu, the unit-frame spawn): every
-- consumer re-reads the look, and an active one repaints, which also keeps
-- the cooldown-event dedupe true for the readiness it shows.
function KickReady.KickReady_RefreshAll(current)
    if not current then Config.Invalidate() end
    local remaining, resolved = RefreshEngine()
    if consumerCount > 0 then NotifyConsumers("settings") end
    return remaining, resolved
end

-- MSUF's castbar appearance pass (MSUF_ApplyAllCastbarsAndSync: colors,
-- outline, texture, box size and placement) changes the look consumers draw
-- without touching the engine: they only redraw.
function KickReady.KickReady_NotifySettings(current)
    if not current then Config.Invalidate() end
    if consumerCount > 0 then NotifyConsumers("settings") end
end

-- MSUF.KickReady is the versioned HostAPI surface for foreign castbars and cooldown icons.
-- Registration, active/settings notifications and result fields: Castbars/README.md.
local function ConsumerSetActive(owner, active)
    active = active == true and consumers[owner] ~= nil
    if (activeConsumers[owner] == true) == active then return end
    activeConsumers[owner] = active or nil
    activeConsumerCount = activeConsumerCount + (active and 1 or -1)
    UpdateCooldownEventRegistration()
    if not active then return end
    -- The owner paints readiness itself, possibly after a stretch without the
    -- cooldown event: like a one-frame paint, that cannot certify the shared
    -- displayed readiness, so the next cooldown event must not dedupe on it.
    state.cooldownDisplayReady = nil
    -- A cast that starts while an interrupt recovers needs that recovery's wake.
    ScheduleCooldownRefresh(nil, false)
end

local function ConsumerRegister(owner, onChange, independent)
    if owner == nil or onChange == nil then return false end
    if consumers[owner] == nil then consumerCount = consumerCount + 1 end
    consumers[owner] = onChange
    independent = independent == true
    if (independentConsumers[owner] == true) ~= independent then
        independentConsumers[owner] = independent or nil
        independentConsumerCount = independentConsumerCount + (independent and 1 or -1)
    end
    RefreshEngine()
    return true
end

local function ConsumerUnregister(owner)
    if owner == nil or consumers[owner] == nil then return end
    ConsumerSetActive(owner, false)
    if independentConsumers[owner] then
        independentConsumers[owner] = nil
        independentConsumerCount = independentConsumerCount - 1
    end
    consumers[owner] = nil
    consumerCount = consumerCount - 1
    RefreshEngine()
end

function KickReady.HasNameplateConsumers()
    return consumerCount > independentConsumerCount
end

local function ConsumerSelectColor(readyColor, notReadyColor)
    return SelectReadyColor(InterruptStatus(), readyColor, notReadyColor)
end

local function ConsumerSlotCount()
    if not state.spellsResolved then ResolveInterruptSpellID() end
    return slotCount
end

local function ConsumerCooldown(index)
    if index < 1 or index > slotCount then return nil end
    return SlotCooldown(slots[index])
end

local function ConsumerSlotReady(index)
    local cooldown = ConsumerCooldown(index)
    return CooldownReadyValue(cooldown, CooldownRemaining(cooldown))
end

-- The adapter owns its public look and the v2 slot selectors; the engine
-- keeps its private spell resolution, cooldown snapshots and wake lifecycle.
local consumerAPI = KickReady.CreateConsumerAPI({
    timeProjectionSupported = KickReady.timeProjectionSupported,
    Host = MSUF, General = GeneralDB, Style = IndicatorStyle, ReadyRGBA = RGBAForReady,
    EvaluateRGBA = EvaluateIndicatorRGBA, Status = InterruptStatus, IsSecret = plainIsSecret,
    SelectNative = EvaluateColorFromBoolean, Color = CreateColor, Slots = slots, SlotReady = ConsumerSlotReady,
    Register = ConsumerRegister, Unregister = ConsumerUnregister, SetActive = ConsumerSetActive,
    HasConsumers = function() return consumerCount > 0 end,
    SelectColor = ConsumerSelectColor, SlotCount = ConsumerSlotCount, Cooldown = ConsumerCooldown,
})
MSUF.KickReady = consumerAPI

local function CooldownEventAlreadyDisplayed()
    -- GetSpellCooldownDuration returns a fresh Duration object. Reuse this
    -- event's object for both readable-remaining and secret IsZero paths.
    local ready, remaining, cooldown = InterruptStatus()
    if not HasKnownValue(ready) then
        return false, nil, nil, cooldown, true
    end

    -- Secret readiness cannot be compared or cached in Lua. It still travels
    -- directly to the C-side color selectors in RefreshActive.
    if plainIsSecret(ready) == true then
        return false, ready, remaining, cooldown, true
    end

    if state.cooldownDisplayReady ~= ready then
        -- Record the ready state we are about to display before running the
        -- refresh. RefreshActive/RefreshAll only resolve a status when some
        -- indicator actually paints; without this write the stored state goes
        -- stale whenever no cast is active.
        state.cooldownDisplayReady = ready
        return false, ready, remaining, cooldown, true
    end

    return true, ready, remaining, cooldown, true
end

Publish("MSUF_KickReady_Init", KickReady.KickReady_Init)
Publish("MSUF_KickReady_IsReady", KickReady.KickReady_IsReady)
Publish("MSUF_KickReady_GetSpellID", KickReady.KickReady_GetSpellID)
Publish("MSUF_KickReady_GetReadyBoolForTint", KickReady.KickReady_GetReadyBoolForTint)
Publish("MSUF_KickReady_EvaluateRGBA", KickReady.KickReady_EvaluateRGBA)
Publish("MSUF_KickReady_ApplyLayout", KickReady.KickReady_ApplyLayout)
Publish("MSUF_KickReady_RefreshFrame", KickReady.KickReady_RefreshFrame)
Publish("MSUF_KickReady_RefreshOutline", KickReady.KickReady_RefreshOutline)
Publish("MSUF_KickReady_RefreshAll", KickReady.KickReady_RefreshAll)
Publish("MSUF_KickReady_NotifySettings", KickReady.KickReady_NotifySettings)

UpdateCooldownEventRegistration = function()
    if not eventFrame then
        return
    end

    local shouldRegister = activeIndicatorFrameCount > 0 or fillActiveFrameCount > 0 or activeConsumerCount > 0
    if shouldRegister and not cooldownEventRegistered then
        eventFrame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
        cooldownEventRegistered = true
    elseif not shouldRegister and cooldownEventRegistered then
        eventFrame:UnregisterEvent("SPELL_UPDATE_COOLDOWN")
        cooldownEventRegistered = false
        -- A cooldown can change without delivery before another cast in this same frame.
        InvalidateCooldownSnapshot()
    end
    if not shouldRegister and ClearCooldownWake then
        ClearCooldownWake()
    end
end

eventFrame = PixelLayoutRegion(CreateFrame("Frame", "MSUF_InterruptReady_EventFrame"))
eventFrame:SetScript("OnEvent", function(_, event, spellID, baseSpellID)
    if event ~= "SPELL_UPDATE_COOLDOWN" then
        if (event == "UNIT_PET" or event == "PLAYER_SPECIALIZATION_CHANGED") and spellID ~= "player" then return end
        local previousGeneration = spellSetGeneration
        InvalidateCooldownSnapshot()
        ResolveInterruptSpellID()
        if previousGeneration == spellSetGeneration and event == "SPELLS_CHANGED" then
            return
        end
    else
        if not NeedsInterruptCooldownUpdate(spellID, baseSpellID) then
            return
        end

        -- Starts and resets (including the SAME spell) can share a frame.
        -- Invalidate first; only the resulting display state may be deduped.
        InvalidateCooldownSnapshot()

        local alreadyDisplayed, ready, remaining, cooldown, cooldownResolved = CooldownEventAlreadyDisplayed()
        if alreadyDisplayed then
            RefreshActiveProjections()
            ScheduleCooldownRefresh(remaining, true, cooldown, cooldownResolved)
            UpdateCooldownEventRegistration()
            if activeConsumerCount > 0 then NotifyConsumers("projection") end
            return
        end

        local resolved, nextCooldown, nextCooldownResolved
        remaining, resolved, nextCooldown, nextCooldownResolved = RefreshActive(
            true,
            ready,
            remaining,
            cooldown,
            cooldownResolved
        )
        RefreshExternalReadyConsumers()
        if resolved then
            ScheduleCooldownRefresh(remaining, true, nextCooldown, nextCooldownResolved)
        end
        UpdateCooldownEventRegistration()
        if activeConsumerCount > 0 then NotifyConsumers("readiness") end
        return
    end

    local remaining, resolved, cooldown, cooldownResolved = RefreshAll(true)
    RefreshExternalReadyConsumers()
    if resolved then
        ScheduleCooldownRefresh(remaining, true, cooldown, cooldownResolved)
    end
    UpdateCooldownEventRegistration()
    if activeConsumerCount > 0 then NotifyConsumers("readiness") end
end)

UpdateLifecycleEventRegistration = function(enabled)
    if eventFrame.UnregisterAllEvents then
        eventFrame:UnregisterAllEvents()
    else
        eventFrame:UnregisterEvent("PLAYER_LOGIN")
        eventFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
        eventFrame:UnregisterEvent("PLAYER_SPECIALIZATION_CHANGED")
        eventFrame:UnregisterEvent("SPELLS_CHANGED")
        eventFrame:UnregisterEvent("UNIT_PET")
        eventFrame:UnregisterEvent("UPDATE_SHAPESHIFT_FORM")
        eventFrame:UnregisterEvent("PLAYER_EQUIPMENT_CHANGED")
        eventFrame:UnregisterEvent("SPELL_UPDATE_COOLDOWN")
    end
    cooldownEventRegistered = false
    if enabled ~= true then
        if ClearCooldownWake then ClearCooldownWake() end
        return false
    end
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    eventFrame:RegisterEvent("SPELLS_CHANGED")
    if state.classToken == "WARLOCK" then eventFrame:RegisterEvent("UNIT_PET") end
    if SHARED_COOLDOWN_SPELLS and state.classToken == "WARRIOR" then
        eventFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    end
    if state.classToken == "DRUID" or (SHARED_COOLDOWN_SPELLS and state.classToken == "WARRIOR") then
        eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    end
    UpdateCooldownEventRegistration()
    return true
end
-- No registration at file load: the SavedVariables are not loaded yet, so it
-- read a throwaway profile (the indicator off, nothing to register). The unit
-- frame spawn at PLAYER_LOGIN (Factory.SpawnAll) runs MSUF_KickReady_RefreshAll
-- with the saved profile, and every settings change after it does too.
