--- Player castbar runtime.
---
--- Player is special because it supports vehicle casts, latency display,
--- empower stages, interrupt feedback, channel haste markers, and optional
--- Blizzard backend ownership. Keep shared visual/runtime behavior in the
--- neighboring Castbar modules; this file owns player event interpretation.

local _, MSUF = ...
local Castbars = MSUF.Require("MSUF", "Castbars/MSUF_PlayerCastbarRuntime.lua").Castbars
local GCD = Castbars.GCD
local Config = Castbars.Config
local Fade = Castbars.Style.Fade
local Bridge = Castbars.Bridge
local ChannelTicks = Castbars.ChannelTicks
local Driver = Castbars.Driver
local Empower = Castbars.Empower
local Engine = Castbars.Engine
local Manager = Castbars.Manager
local Player = Castbars.Player
local PublicAPI = Castbars.PublicAPI
local Runtime = Castbars.Runtime
local Utils = Castbars.Utils

local Publish = PublicAPI.Publish

-- Kernel (Scheduler, Util) and Runtime/MSUF_Colors.lua load before every
-- castbar file; their per-cast helpers resolve once here.
local FILE = "Castbars/MSUF_PlayerCastbarRuntime.lua"
-- Utils precedes the player runtime on every client; validate the shared contract once.
local ResolvePushbackMS = Utils.Castbar_ResolvePushbackMS
assert(type(ResolvePushbackMS) == "function", FILE .. " requires Utils.Castbar_ResolvePushbackMS")
local GetReverseFillSafe = MSUF.Require("GetReverseFillSafe", FILE, Utils)
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local SetTextIfChanged = MSUF.Require("MSUF_SetTextIfChanged", FILE)
local GetClassBarColor = MSUF.Require("MSUF_GetClassBarColor", FILE)
local GetColorFromKey = MSUF.Require("MSUF_GetColorFromKey", FILE)
local RunNextFrame = MSUF.Require("MSUF_RunNextFrame", FILE)
local ScheduleAfter = MSUF.Require("MSUF_ScheduleAfter", FILE)
local CancelScheduled = MSUF.Require("MSUF_CancelScheduled", FILE)

local type = type
local tonumber = tonumber
local tostring = tostring
local select = select
local math_max = math.max
local issecretvalue = issecretvalue
-- Per-event/per-cast API aliases; RAID_CLASS_COLORS stays late-bound.
local GetTime = GetTime
local GetCVar = GetCVar
local GetNetStats = GetNetStats
local UnitClass = UnitClass
local UnitExists = UnitExists
local UnitHasVehicleUI = UnitHasVehicleUI
local C_NamePlate = C_NamePlate
local issecure = issecure
local INTERRUPTED = INTERRUPTED
local castbarEngine
local castDebug = false

local CapturePickupTarget, ResolvePickupTexture
do
    -- Opening and Herb Gathering spells with an Open Lock effect targeting a game object.
    local pickupSpells = {
        [3365] = true, [3366] = true, [6247] = true, [6249] = true,
        [6477] = true, [6478] = true, [21651] = true, [22810] = true, [26868] = true,
        [1221363] = true, [1269930] = true, [1308379] = true,
        [2366] = true, [2368] = true, [2369] = true, [2371] = true, [3570] = true,
        [11993] = true, [28695] = true, [50300] = true, [74519] = true, [110413] = true,
        -- Khaz Algar and Midnight Mining: unlike the other gather casts they have a name of their own.
        [423341] = true, [471013] = true,
    }
    -- Object 645233 / item 271431 (Forever) and object 171938 / item 11583.
    -- Both items use INV_Misc_Food_19. These are localized object names.
    local modernCactusQuest = MSUF.Client.IsMists or (MSUF.Client.IsRetail and not MSUF.Client.IsForever)
    local cactusAppleQuest = modernCactusQuest and 25136 or 4402
    local freshAppleQuest = MSUF.Client.IsForever and 95561
    local appleTexture = 133975
    -- Foreman's Plight uses item 271620 from object 645449 in Forever.
    local foremansQuest = MSUF.Client.IsForever and 95943
    local foremansItem, foremansTexture = 271620, 132594
    -- Some clients report an untranslated Fresh Apple label.
    local names = ({
        enUS = { "Fresh Apple", "Cactus Apple" },
        deDE = { "Frischer Apfel", "Kaktusapfel" },
        esES = { "Manzana fresca", "Manzana de cactus" },
        esMX = { "Fresh Apple", "Manzana de cactus" },
        frFR = { "Pomme fraîche", "Pomme de cactus" },
        itIT = { "Fresh Apple", MSUF.Client.IsRetail and not freshAppleQuest and "Cactus" or "Cactus Apple" },
        koKR = { "신선한 사과", "선인장 사과" },
        ptBR = { "Maçã Fresca", "Sabra" },
        ruRU = { "Свежее яблоко", "Плод кактуса" },
        zhCN = { "新鲜的苹果", "仙人掌果" },
        zhTW = { "新鮮的蘋果", "仙人掌果" },
    })[GetLocale()]
    local questLog = C_QuestLog
    local IsOnQuest = questLog and questLog.IsOnQuest
    local item = C_Item
    local GetItemInfo = item and item.GetItemInfo
    local GetItemInfoInstant = item and item.GetItemInfoInstant
    local GetItemNameByID = item and item.GetItemNameByID
    local RequestLoadItemDataByID = item and item.RequestLoadItemDataByID
    local canResolveInstant = GetItemInfoInstant and GetItemNameByID
    local canResolveItems = GetItemInfo ~= nil or canResolveInstant ~= nil
    local spell = C_Spell
    local GetSpellName = spell and spell.GetSpellName
    local map = C_Map
    local GetBestMapForUnit = map and map.GetBestMapForUnit
    local referenceSpells = { 3365, 22810, 2366, 2575 }
    local pickupSpellNames = {}
    local spellNamesReady = false

    local function RefreshPickupSpellNames()
        if spellNamesReady or not GetSpellName then return end
        local missingName = false
        for index = 1, #referenceSpells do
            local name = GetSpellName(referenceSpells[index])
            if not issecretvalue(name) and type(name) == "string" and name ~= "" then
                pickupSpellNames[name] = true
            else
                missingName = true
            end
        end
        spellNamesReady = not missingName
    end

    local function QuestIsActive(questID, changedQuest, accepted)
        -- The event can arrive before the quest log reflects this change.
        if questID == changedQuest then return accepted end
        local active = IsOnQuest(questID)
        return not issecretvalue(active) and active == true
    end

    function Player.SyncSentEvent(frame, enabled, changedQuest, accepted)
        if changedQuest and changedQuest ~= freshAppleQuest and changedQuest ~= cactusAppleQuest and changedQuest ~= foremansQuest then
            return
        end
        local freshActive, cactusActive, foremansActive = false, false, false
        if enabled and IsOnQuest then
            freshActive = freshAppleQuest and QuestIsActive(freshAppleQuest, changedQuest, accepted) or false
            cactusActive = QuestIsActive(cactusAppleQuest, changedQuest, accepted)
            foremansActive = foremansQuest and QuestIsActive(foremansQuest, changedQuest, accepted) or false
        end
        if foremansActive and not frame._msufForemansCrateActive and RequestLoadItemDataByID then
            RequestLoadItemDataByID(foremansItem)
        end
        if frame._msufFreshAppleActive ~= freshActive or frame._msufCactusAppleActive ~= cactusActive
            or frame._msufForemansCrateActive ~= foremansActive then
            frame._msufPickupPendingGUID, frame._msufPickupActiveGUID = false, false
        end
        frame._msufFreshAppleActive, frame._msufCactusAppleActive = freshActive, cactusActive
        frame._msufForemansCrateActive = foremansActive
        frame._msufPickupEnabled = enabled and (canResolveItems or freshActive or cactusActive or foremansActive)
        if frame._msufPickupEnabled then
            RefreshPickupSpellNames()
        else
            frame._msufPickupPendingGUID, frame._msufPickupActiveGUID = false, false
        end

        local sent = enabled and Config.Read("player").showTargetName == true and "player-and-vehicle"
            or frame._msufPickupEnabled and "player" or false
        if frame._msufPlayerSentRegistered == sent then return end
        frame._msufPlayerSentRegistered = sent
        if sent == "player-and-vehicle" then
            frame:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player", "vehicle")
        elseif sent == "player" then
            frame:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
        else
            frame:UnregisterEvent("UNIT_SPELLCAST_SENT")
        end
    end

    local function PickupLabel(label)
        if not issecretvalue(label) and type(label) == "string" and label ~= "" and not pickupSpellNames[label] then
            return label
        end
    end

    local function TextureForPickupLabel(frame, label)
        if not label then return nil end
        if names and ((frame._msufFreshAppleActive and label == names[1])
            or (frame._msufCactusAppleActive and label == names[2])) then
            return appleTexture
        end
        if frame._msufForemansCrateActive then
            if label == "Foreman's Crate" then return foremansTexture end
            local itemName = GetItemNameByID and GetItemNameByID(foremansItem)
            if not issecretvalue(itemName) and itemName == label then return foremansTexture end
        end
        if GetItemInfo then
            local itemName, _, _, _, _, _, _, _, _, texture = GetItemInfo(label)
            if not issecretvalue(itemName) and itemName == label
                and not issecretvalue(texture) and type(texture) == "number" and texture > 0 then
                return texture
            end
        end
        if canResolveInstant then
            local itemID, _, _, _, texture = GetItemInfoInstant(label)
            if not issecretvalue(itemID) and type(itemID) == "number" and itemID > 0
                and not issecretvalue(texture) and type(texture) == "number" and texture > 0 then
                local itemName = GetItemNameByID(itemID)
                if not issecretvalue(itemName) and itemName == label then return texture end
            end
        end
    end

    local function IsRiverglades()
        local mapID = GetBestMapForUnit and GetBestMapForUnit("player")
        return not issecretvalue(mapID) and mapID == 2548
    end

    function CapturePickupTarget(frame, unit, target, guid, spellID)
        if unit ~= "player" or issecretvalue(spellID) or issecretvalue(guid) or type(guid) ~= "string" or guid == "" then return end
        local label = PickupLabel(target)
        if label then
            frame._msufPickupPendingGUID, frame._msufPickupPendingLabel = guid, label
        end
    end

    function ResolvePickupTexture(frame, state)
        if state.unit ~= "player" or state.castType ~= "CAST" then return nil end
        local spellID, spellName = state.spellId, state.spellName
        if issecretvalue(spellID) then return nil end
        if not pickupSpells[spellID] and (issecretvalue(spellName) or not pickupSpellNames[spellName]) then return nil end

        local guid = state.castID
        local publicGUID = not issecretvalue(guid) and type(guid) == "string" and guid ~= ""
        if publicGUID and frame._msufPickupActiveGUID == guid then return frame._msufPickupActiveTexture or nil end

        local target
        if publicGUID and frame._msufPickupPendingGUID == guid then
            target = frame._msufPickupPendingLabel
            frame._msufPickupPendingGUID, frame._msufPickupPendingLabel = false, false
        end
        local display = PickupLabel(state.text)
        local texture
        -- The engine uses the spell name as display text when the native label is absent.
        -- This Forever interaction exposes the spell ID even when its target is secret.
        if not target and spellID == 1308379 and frame._msufFreshAppleActive
            and (not display or (not issecretvalue(spellName) and display == spellName)) and IsRiverglades() then
            texture = appleTexture
        else
            texture = TextureForPickupLabel(frame, target)
            if not texture and display ~= target then texture = TextureForPickupLabel(frame, display) end
        end
        if publicGUID then
            frame._msufPickupActiveGUID, frame._msufPickupActiveTexture = guid, texture or false
        end
        return texture
    end
end

local function ScheduleDelayed(callback, delay)
    return ScheduleAfter(callback, delay, callback)
end

local function CastbarEngine()
    if castbarEngine then return castbarEngine end
    castbarEngine = MSUF.Castbars and MSUF.Castbars.Engine
    if not castbarEngine then
        local getter = Engine.GetCastbarEngine
        castbarEngine = type(getter) == "function" and getter() or nil
    end
    return castbarEngine
end

local ACTIVE_DURATION_OPTIONS = {
    skipColor = true,
    skipRegister = true,
    skipTimeText = true,
    skipShow = true,
}
-- Player channels always take their bound time from the manager immediately
-- after registration. CaptureCastTimes discards the earlier scalar snapshot.
local CHANNEL_DURATION_OPTIONS = {
    skipColor = true,
    skipRegister = true,
    skipTimeText = true,
    skipShow = true,
    skipSnapshot = true,
}
local INTERRUPT_IDENTITY_GRACE = 0.25

-- MSUF_CastbarUtils.lua loads first and owns the shared OnUpdate teardown and
-- lazy DB bootstrap; harnesses that load this file standalone load Utils first.
local DisableFrameOnUpdate = Utils.Castbar_DisableFrameOnUpdate
local EnsureDBLazy = Utils.EnsureDBLazy

local function ClearFrameOnUpdateScript(frame)
    if frame and frame.SetScript then
        frame:SetScript("OnUpdate", nil)
    end
end

local CastbarRuntime = Castbars.Runtime
local function RequireInterruptFunction(name, owner)
    local provider = MSUF.Require(name, FILE, owner)
    assert(type(provider) == "function", FILE .. " requires " .. name)
    return provider
end
local ApplyInterruptValues = RequireInterruptFunction("ApplyInterruptValues", CastbarRuntime)
local GetInterruptFeedbackDuration = RequireInterruptFunction("GetInterruptFeedbackDuration", Utils)

local function ReleaseRuntimeActive(frame)
    if CastbarRuntime and CastbarRuntime.ReleaseActive then
        CastbarRuntime:ReleaseActive(frame)
    end
end

-- MSUF_CastbarUtils.lua loads first and owns the shared scalar unwrapper;
-- harnesses that load this file standalone load Utils first.
local PlainNumber = Utils.Castbar_PlainNumber

local function ClearEmpower(frame, hideFrame)
    local fn = Empower.PlayerCastbar_ClearEmpower
    if fn then fn(frame, hideFrame) end
    if frame then frame._msufActiveCastBarID = nil end
end

local function UpdateChannelHasteMarkers(frame, force)
    local fn = ChannelTicks.PlayerChannelHasteMarkers_Update
    if fn then fn(frame, force) end
end

local function HideChannelHasteMarkers(frame)
    if frame._msufTickTimer then ChannelTicks.StopSound(frame) end
    local fn = ChannelTicks.PlayerChannelHasteMarkers_Hide
    if fn then fn(frame) end
end

local function ApplyLatencyBar(frame, pct, isChanneled)
    if not frame or not frame.latencyBar or not frame.statusBar then return end

    local width = frame.statusBar:GetWidth() or 0
    width = width * (pct or 0)
    local reverseFill = Utils.GetReverseFillSafe(frame, isChanneled and true or false)
    reverseFill = reverseFill and true or false

    -- The zone marks the final latency window: filling bars finish opposite
    -- their anchor; a draining (non-unified) channel finishes on its anchor side.
    if isChanneled then
        local general = Config.Read().general
        if not (general and general.castbarUnifiedDirection == true) then
            reverseFill = not reverseFill
        end
    end

    frame.latencyBar:ClearAllPoints()
    if reverseFill then
        frame.latencyBar:SetPoint("TOPLEFT", frame.statusBar, "TOPLEFT", 0, 0)
        frame.latencyBar:SetPoint("BOTTOMLEFT", frame.statusBar, "BOTTOMLEFT", 0, 0)
    else
        frame.latencyBar:SetPoint("TOPRIGHT", frame.statusBar, "TOPRIGHT", 0, 0)
        frame.latencyBar:SetPoint("BOTTOMRIGHT", frame.statusBar, "BOTTOMRIGHT", 0, 0)
    end

    frame.latencyBar:SetWidth(width)
    if width and width > 0 then
        frame.latencyBar:Show()
    else
        frame.latencyBar:Hide()
    end
end

local function FlushLatencyPending(frame, generation)
    if not frame then return end

    local pending = frame._msufLatencyPending
    if not pending then return end
    if generation and pending.generation ~= generation then return end

    ApplyLatencyBar(frame, pending.pct or 0, pending.isChanneled and true or false)
end

local latencyQueue = {}

local function FlushLatencyQueue()
    local queue = latencyQueue
    local count = #queue
    if count <= 0 then return end

    local index = 1
    while index <= count do
        local frame = queue[index]
        local generation = queue[index + 1]
        FlushLatencyPending(frame, generation)
        queue[index] = nil
        queue[index + 1] = nil
        index = index + 2
    end
end

local function UpdateLatencyZone(frame, isChanneled, durationSeconds)
    if not frame or not frame.latencyBar or not frame.statusBar then return end

    durationSeconds = PlainNumber(durationSeconds)
    frame.MSUF_latencyLastDurSec = durationSeconds
    local general = (Config.Read().general) or {}
    if frame.latencyText then frame.latencyText:Hide() end
    if general.castbarShowLatency == false and not general.castbarShowLatencyText then
        frame.latencyBar:Hide()
        return
    end
    if (frame.MSUF_testMode or frame._msufIsPreview) and not MSUF_UnitEditModeActive then
        frame.latencyBar:Hide()
        return
    end
    if not durationSeconds or type(durationSeconds) ~= "number" or durationSeconds <= 0 then
        frame.latencyBar:Hide()
        return
    end

    local _, _, homeMS, worldMS = GetNetStats()
    local networkMS = math_max(homeMS or 0, worldMS or 0)
    if general.castbarShowLatencyText then
        local text = frame.latencyText
        if not text then
            text = PixelLayoutRegion(frame.statusBar:CreateFontString(nil, "OVERLAY"))
            frame.latencyText = text
            text:SetPoint("TOPRIGHT", frame.statusBar, "BOTTOMRIGHT", 0, -2)
        end
        local font, size, flags = frame.timeText:GetFont()
        text:SetFont(font, size, flags)
        text:SetTextColor(1, 1, 1)
        text:SetFormattedText("%d ms", math.floor(networkMS + .5))
        text:Show()
    end
    if general.castbarShowLatency == false then
        frame.latencyBar:Hide()
        return
    end
    local queueWindowMS = tonumber(GetCVar("SpellQueueWindow") or "0") or 0
    local latencyMS = math_max(networkMS, queueWindowMS)
    local durationMS = durationSeconds * 1000
    local pct = durationMS > 0 and (latencyMS / durationMS) or 0
    if pct > 1 then pct = 1 end
    if pct < 0 then pct = 0 end

    frame.MSUF_latencyLastPct = pct
    frame.MSUF_latencyLastIsChanneled = isChanneled and true or false

    local statusWidth = frame.statusBar:GetWidth() or 0
    local pending = frame._msufLatencyPending
    if not pending then
        pending = {}
        frame._msufLatencyPending = pending
    end
    pending.pct = pct
    pending.isChanneled = isChanneled and true or false
    pending.generation = (pending.generation or 0) + 1

    local generation = pending.generation
    if not statusWidth or statusWidth <= 1 then
        latencyQueue[#latencyQueue + 1] = frame
        latencyQueue[#latencyQueue + 1] = generation
        RunNextFrame(FlushLatencyQueue)
        return
    end

    FlushLatencyPending(frame, generation)
end

-- Player-only tint: honours the player color override and nameplate-derived
-- interruptibility. The target/focus/boss frame method of the same name in
-- MSUF_CastbarDriver.lua does neither; the two are intentionally separate.
local spellColors
function Player.CreateColorPainter(UnitClass, C_NamePlate)
local function UpdateColorForInterruptible(frame)
    if not frame or not frame.statusBar then return end

    if spellColors and not (frame.interruptFeedbackEndTime and GetTime() < frame.interruptFeedbackEndTime) then
        local spellID = PlainNumber(frame._msufActiveSpellID)
        local color = spellID and spellColors[spellID]
        if color then
            Utils.SetStatusBarColorIfChanged(frame.statusBar, color[1], color[2], color[3], 1)
            return
        end
    end
    local general = Config.Read().general or {}

    if general.playerCastbarOverrideEnabled then
        if not (frame.interruptFeedbackEndTime and GetTime() < frame.interruptFeedbackEndTime) then
            local mode = general.playerCastbarOverrideMode
            local red, green, blue

            if mode == "CUSTOM" then
                red = tonumber(general.playerCastbarOverrideR)
                green = tonumber(general.playerCastbarOverrideG)
                blue = tonumber(general.playerCastbarOverrideB)
            else
                local _, classToken = UnitClass("player")
                -- A secret class token is never a table key (the client
                -- raises): the override then keeps the cast colours below.
                if not issecretvalue(classToken) and classToken then
                    -- Runtime/MSUF_FontRegistry.lua (loads before the castbars)
                    -- owns it: MSUF's custom class colour (db.classColors, the
                    -- one the unit frames use), else RAID_CLASS_COLORS.
                    red, green, blue = GetClassBarColor(classToken)
                end
            end

            if red and green and blue then
                Utils.SetStatusBarColorIfChanged(frame.statusBar, red, green, blue, 1)
                return
            end
        end
    end

    local forceNotInterruptible = false
    local unit = frame.unit or "player"
    local nameplateAPI = C_NamePlate
    local nameplate = nameplateAPI
        and nameplateAPI.GetNamePlateForUnit
        and nameplateAPI.GetNamePlateForUnit(unit, issecure())
    if nameplate then
        local nativeCastbar = (nameplate.UnitFrame and nameplate.UnitFrame.castBar) or nameplate.castBar or nameplate.CastBar
        local barType = nativeCastbar and nativeCastbar.barType
        if issecretvalue(barType) ~= true
            and (barType == "uninterruptable"
                or barType == "uninterruptible"
                or barType == "uninterruptibleSpell"
                or barType == "shield") then
            forceNotInterruptible = true
        end
    end
    if frame.isNotInterruptible then
        forceNotInterruptible = true
    end

    local red, green, blue, alpha
    if forceNotInterruptible then
        if Utils.GetNonInterruptibleCastColor then
            red, green, blue = Utils.GetNonInterruptibleCastColor()
            alpha = 1
        end
        if not red or not green or not blue then
            local key = general.castbarNonInterruptibleColor or "red"
            local color = GetColorFromKey(key)
            if color then red, green, blue, alpha = color:GetRGBA() end
        end
        if not red or not green or not blue then
            red, green, blue, alpha = 0.4, 0.01, 0.01, 1
        end
    else
        if Utils.GetInterruptibleCastColor then
            red, green, blue = Utils.GetInterruptibleCastColor()
            alpha = 1
        end
        if not red or not green or not blue then
            local key = general.castbarInterruptibleColor or "turquoise"
            local color = GetColorFromKey(key)
            if color then red, green, blue, alpha = color:GetRGBA() end
        end
        if not red or not green or not blue then
            red, green, blue, alpha = 0, 1, 0.9, 1
        end
    end

    -- Castbars/MSUF_CastbarUtils.lua (loads first) owns the colour write.
    Utils.SetStatusBarColorIfChanged(frame.statusBar, red, green, blue, alpha or 1)
end
return UpdateColorForInterruptible
end
local UpdateColorForInterruptible = Player.CreateColorPainter(UnitClass, C_NamePlate)

function Player.SetSpellColors(text)
    if issecretvalue(text) or type(text) ~= "string" or #text > 1800 then return false end
    local parsed = {}
    for token in text:gmatch("[^,%s]+") do
        local id, hex = token:match("^(%d+):(%x%x%x%x%x%x)$")
        local spell = id and tonumber(id)
        if spell and spell > 0 and spell < 2147483648 then
            parsed[spell] = { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255,
                tonumber(hex:sub(5, 6), 16) / 255 }
        end
    end
    spellColors = next(parsed) and parsed or nil
    local frame = Castbars.Frames and Castbars.Frames.player
    if frame and frame.MSUF_castActive == true then UpdateColorForInterruptible(frame) end
    return true
end

local function InvalidateCastState(unit)
    if not unit then return end
    local engine = CastbarEngine()
    if engine and type(engine.Invalidate) == "function" then
        engine:Invalidate(unit)
    end
end

local function BuildCastState(unit, frame)
    local engine = CastbarEngine()
    if engine and type(engine.BuildState) == "function" then
        return engine:BuildState(unit, frame and frame._msufPlayerState or frame)
    end
    return nil
end

local function GetEffectiveUnit(frame)
    local unit = (frame and frame.unit) or "player"
    if unit == "player"
        and type(UnitHasVehicleUI) == "function"
        and UnitHasVehicleUI("player")
        and type(UnitExists) == "function"
        and UnitExists("vehicle") then
        local vehicleState = BuildCastState("vehicle", frame)
        if vehicleState and (vehicleState.active == true or vehicleState.longCastFiltered) then
            return "vehicle", vehicleState
        end
    end
    return unit, BuildCastState(unit, frame)
end

local function ClearActiveCastIdentity(frame)
    if not frame then return end
    if frame._msufPickupActiveGUID then frame._msufPickupActiveGUID = false end
    frame._msufActiveCastGUID = nil
    frame._msufActiveSpellID = nil
    frame._msufActiveCastBarID = nil
    frame._msufCastSucceeded = nil
    frame._msufChannelRankSpellID, frame._msufChannelSequenceID = nil, nil
end

local function StoreActiveCastIdentity(frame, castGUID, spellID, castBarID)
    if not frame then return end
    frame._msufActiveCastGUID = castGUID
    frame._msufActiveSpellID = spellID
    frame._msufActiveCastBarID = castBarID
end

local function ActiveUnitMatches(frame, unit)
    if not frame then return false end
    if not unit then return true end
    if not frame._msufActiveCastUnit then return true end
    return unit == frame._msufActiveCastUnit
end

local function HasActivePlayerCast(frame)
    if not frame then return false end
    if frame.MSUF_castActive == true or frame._msufActiveCastUnit ~= nil then
        return true
    end
    local state = frame._msufPlayerState
    return state and state.active == true or false
end

local function MarkPlayerStateInactive(frame)
    frame._msufPlayerTargetCaptured = false
    local state = frame and frame._msufPlayerState
    if state then state.active = false end
end

local function ClearPendingPlayerInterrupt(frame)
    if not frame then return end
    frame._msufPlayerInterruptCastUnit = nil
    frame._msufPlayerInterruptCastGUID = nil
    frame._msufPlayerInterruptCastBarID = nil
    frame._msufPlayerInterruptCastDeadline = nil
end

local function ActiveCastBarIDMatches(frame, castBarID)
    if not frame then return false end
    if not castBarID then return true end
    if not frame._msufActiveCastBarID then return true end
    return castBarID == frame._msufActiveCastBarID
end

-- Normal STOP belongs to one cast, as in Blizzard's HandleCastStop. Both
-- castBarIDs are optional; only a readable GUID can settle their absence.
-- nil means unknown and asks the existing resync to confirm the current API.
local function ActiveStopIdentityMatches(frame, castGUID, castBarID)
    local activeBarID = frame._msufActiveCastBarID
    if castBarID ~= nil and activeBarID ~= nil then return castBarID == activeBarID end
    local activeGUID = frame._msufActiveCastGUID
    if issecretvalue(castGUID) or issecretvalue(activeGUID) then return nil end
    if castGUID ~= nil and activeGUID ~= nil then return castGUID == activeGUID end
    return nil
end

--- castGUID and spellID are SecretWhenUnitSpellCastRestricted in the payload
--- and in the stored identity (castBarID is NeverSecret). Two values differ
--- only when both are known and plain; a secret on either side is no
--- information, like a missing one.
local function KnownDifferent(left, right)
    if issecretvalue(left) or issecretvalue(right) then return false end
    return left ~= nil and right ~= nil and left ~= right
end

local function IsDifferentActiveCast(frame, castGUID, spellID, castBarID)
    if not frame then return false end
    if castBarID and frame._msufActiveCastBarID and castBarID ~= frame._msufActiveCastBarID then return true end
    if KnownDifferent(castGUID, frame._msufActiveCastGUID) then return true end
    if KnownDifferent(spellID, frame._msufActiveSpellID) then return true end
    return false
end

-- _msufPushbackCastID/_msufPushbackStartMS are deliberately not cleared here:
-- the legacy pushback delay is the start shift since the first sighting of the
-- same cast, and CaptureCastTimes runs this reset on every re-read.
local ResetTimingFields = Utils.ResetTimingScalars

local function CaptureCastTimes(frame, startMS, endMS)
    if not frame then return end

    ResetTimingFields(frame)
    frame._msufLastDurationObj = nil
    startMS = PlainNumber(startMS)
    endMS = PlainNumber(endMS)

    local now = GetTime()
    if type(endMS) == "number" then
        local endSeconds = endMS / 1000
        local remaining = endSeconds - now
        frame.endTime = endSeconds
        if type(remaining) == "number" and remaining > 0 then
            frame._msufPlainEndTime = endSeconds
            frame._msufRemaining = remaining
        end
    end

    if type(startMS) == "number" and type(endMS) == "number" then
        local total = (endMS - startMS) / 1000
        if type(total) == "number" and total > 0 then
            frame._msufPlainTotal = total
        end
    end
end

local function SetStatusBarRemaining(frame, totalSeconds, remainingSeconds, countsDown)
    if not (frame and frame.statusBar and frame.statusBar.SetMinMaxValues and frame.statusBar.SetValue) then return end

    totalSeconds = PlainNumber(totalSeconds) or 0
    remainingSeconds = PlainNumber(remainingSeconds) or totalSeconds
    if totalSeconds < 0 then totalSeconds = 0 end
    if remainingSeconds < 0 then remainingSeconds = 0 end
    if remainingSeconds > totalSeconds then remainingSeconds = totalSeconds end
    if totalSeconds <= 0 then totalSeconds = 0.001 end

    frame.statusBar:SetMinMaxValues(0, totalSeconds)
    -- Draining is a channel property, not an anchor property: the fill keeps the
    -- cast's anchor and only the value runs the other way.
    local value = countsDown and remainingSeconds or (totalSeconds - remainingSeconds)
    frame.statusBar:SetValue(value)
    return value
end

local function PlainBoolean(value)
    if issecretvalue(value) == true then return false end
    return value == true
end

local function InvalidatePlayerInterruptHide(frame)
    if not frame or frame._msufPlayerInterruptHideToken == nil then return end
    frame._msufHideToken = (frame._msufHideToken or 0) + 1
    frame._msufPlayerInterruptHideToken = nil
    frame._msufPlayerInterruptHideDeadline = nil
    -- Cancellation removes the callback that would otherwise clear this flag.
    -- A following cast/interrupt must be able to schedule its own hide.
    frame._msufPlayerInterruptHidePending = nil
    if frame._msufPlayerInterruptHideCB then
        CancelScheduled(frame._msufPlayerInterruptHideCB)
    end
end

local function ClearPendingTarget(frame)
    frame._msufSentTarget, frame._msufSentGUID, frame._msufSentSpellID = nil, nil, nil
    frame._msufSentUnit, frame._msufSentUntil = nil, nil
end
local function HasSentTarget(target)
    if issecretvalue(target) then return true end
    return type(target) == "string" and target ~= ""
end

local function CaptureSentTarget(frame, unit, target, guid, spellID)
    if frame._msufPickupEnabled then CapturePickupTarget(frame, unit, target, guid, spellID) end
    if not Config.playerTargetName then return end
    ClearPendingTarget(frame)
    if not HasSentTarget(target) then return end
    frame._msufSentTarget, frame._msufSentUnit = target, unit
    frame._msufSentGUID = nil
    if not issecretvalue(guid) then frame._msufSentGUID = guid end
    frame._msufSentSpellID = PlainNumber(spellID)
    frame._msufSentUntil = GetTime() + 2
end
local function ClearBoundTarget(frame)
    frame._msufBoundTarget, frame._msufBoundTargetGUID, frame._msufBoundTargetUnit = nil, nil, nil
end

local function MatchSentTarget(frame, unit, guid, spellID, isChannel)
    if issecretvalue(guid) or (isChannel and guid == "") then guid = nil end
    -- A cast can become a channel without a second SENT, even after STOP.
    if isChannel and guid ~= nil and guid == frame._msufBoundTargetGUID and unit == frame._msufBoundTargetUnit then
        return frame._msufBoundTarget, true
    end
    if frame._msufBoundTargetGUID then ClearBoundTarget(frame) end
    local target, captured
    if frame._msufSentUntil ~= nil and GetTime() <= frame._msufSentUntil and frame._msufSentUnit == unit then
        local sentGUID = frame._msufSentGUID
        local valid
        if guid ~= nil and sentGUID ~= nil and (not isChannel or sentGUID ~= "") then
            valid = guid == sentGUID
            if valid and guid ~= "" then
                frame._msufBoundTarget, frame._msufBoundTargetGUID, frame._msufBoundTargetUnit = frame._msufSentTarget, guid, unit
            end
        else
            local id = PlainNumber(spellID)
            valid = id ~= nil and id == frame._msufSentSpellID
            if not valid and isChannel and unit == "player" and id ~= nil and frame._msufSentSpellID ~= nil then
                valid = ChannelTicks.GetPenanceRequestSpellID(id) == frame._msufSentSpellID
            end
        end
        if valid then
            target, captured = frame._msufSentTarget, true
        end
    end
    -- A distinct channel identity can still be confirmed by SUCCEEDED.
    if captured or not isChannel then ClearPendingTarget(frame) end
    return target, captured == true
end

local function ClearConfirmedTarget(frame)
    frame._msufConfirmedTarget, frame._msufConfirmedTargetUnit = nil, nil
    frame._msufConfirmedTargetBarID, frame._msufConfirmedTargetGUID, frame._msufConfirmedTargetUntil = nil, nil, nil
end

local function MatchChannelTarget(frame, unit, guid, spellID, castBarID)
    if castBarID ~= nil and frame._msufConfirmedTargetBarID == castBarID
        and frame._msufConfirmedTargetUnit == unit then
        local target, deadline = frame._msufConfirmedTarget, frame._msufConfirmedTargetUntil
        if frame._msufSentGUID == frame._msufConfirmedTargetGUID then ClearPendingTarget(frame) end
        ClearConfirmedTarget(frame)
        if GetTime() <= deadline then return target, true end
    end
    return MatchSentTarget(frame, unit, guid, spellID, true)
end

local function ConfirmSentTarget(frame, sentGUID, unit, guid, castBarID)
    if sentGUID == "" or frame._msufSentUnit ~= unit or castBarID == nil
        or issecretvalue(guid) or guid ~= sentGUID then
        return
    end
    local target, deadline = frame._msufSentTarget, frame._msufSentUntil
    if GetTime() > deadline then
        ClearPendingTarget(frame)
        return
    end

    if frame._msufChannelStartBarID == castBarID and frame._msufChannelStartUnit == unit then
        ClearPendingTarget(frame)
        if not frame._msufChannelStartHasTarget then
            frame._msufChannelStartTarget, frame._msufChannelStartHasTarget = target, true
        end
    elseif frame.MSUF_castActive == true and frame.MSUF_isChanneled == true
        and frame._msufActiveCastBarID == castBarID and frame._msufActiveCastUnit == unit then
        ClearPendingTarget(frame)
        if not frame._msufPlayerTargetCaptured then
            frame._msufPlayerCastTarget, frame._msufPlayerTargetCaptured = target, true
            Player.UpdateTargetText(frame)
        end
    else
        frame._msufConfirmedTarget, frame._msufConfirmedTargetUnit = target, unit
        -- Success can report a parent bar ID. Keep the request for direct
        -- matching until we see the channel's own ID.
        frame._msufConfirmedTargetBarID = castBarID
        frame._msufConfirmedTargetGUID, frame._msufConfirmedTargetUntil = sentGUID, deadline
    end
end

local function ClearPendingChannelStart(frame)
    frame._msufChannelStartUnit, frame._msufChannelStartBarID = nil, nil
    frame._msufChannelStartTarget, frame._msufChannelStartHasTarget, frame._msufChannelStartSpellID = nil, nil, nil
end

-- GetRemainingRecasts excludes the craft already in flight. Only the player
-- text uses the queue estimate. The fill, latency and stop timer stay per cast.
local function ResetCraftBatch(frame)
    if frame._msufCraftBatch then
        frame:UnregisterEvent("UPDATE_TRADESKILL_CAST_STOPPED")
        frame._msufCraftBatch, frame._msufActiveCraft = nil, nil
    end
end

local function CaptureCraft(frame, source)
    local trades = C_TradeSkillUI
    if source.unit ~= "player" or source.castType ~= "CAST" or not source.isTradeskill
        or not trades or not trades.GetRemainingRecasts then
        return ResetCraftBatch(frame)
    end
    local spell = PlainNumber(source.spellId)
    local start, finish = PlainNumber(source.startTimeMS), PlainNumber(source.endTimeMS)
    local name, id = source.text, source.castBarID
    if id == nil and not issecretvalue(source.castID) then id = source.castID end
    if not spell or not start or not finish or finish <= start or id == nil
        or issecretvalue(name) or type(name) ~= "string" or name == "" then
        return ResetCraftBatch(frame)
    end

    local batch = frame._msufCraftBatch
    local same = batch and batch.spell == spell and batch.id == id
    local left = same and batch.left or PlainNumber(trades.GetRemainingRecasts())
    if not left or left < 0 or left % 1 ~= 0 then return ResetCraftBatch(frame) end
    if not same then
        if not batch or batch.spell ~= spell or batch.left ~= left + 1 then
            if left == 0 then return ResetCraftBatch(frame) end
            if not batch then
                batch = {}
                frame._msufCraftBatch = batch
                frame:RegisterEvent("UPDATE_TRADESKILL_CAST_STOPPED")
            end
            batch.total, batch.spell, batch.first = left + 1, spell, start
        end
        batch.id, batch.left = id, left
        batch.prefix = string.format("%d/%d  ", batch.total - left, batch.total)
    end

    -- Queue continuity survives the gap between casts. Only a live craft
    -- owns the title and time text, never an intervening GCD.
    batch.extra = left * (finish - start) * 0.001
    batch.ends = finish * 0.001 + batch.extra
    frame._msufActiveCraft = batch
end

local function ApplyActiveCast(frame, source, castType, icon)
    local unit = source.unit or frame.unit or "player"
    local spellName, text, spellID = source.spellName, source.text, source.spellId
    if source.isTradeskill or frame._msufCraftBatch then CaptureCraft(frame, source) end
    local startMS, endMS = source.startTimeMS, source.endTimeMS
    local castGUID, castBarID = source.castID, source.castBarID
    local spellSequenceID, durationObj = source.spellSequenceID, source.durationObj
    local apiNotInterruptibleRaw = source.apiNotInterruptibleRaw
    local isChannel = castType == "CHANNEL"
    if frame._msufFadeDriver then Fade.Begin(frame) end

    if Config.playerSpellRank then
        Utils.CapturePlayerSpellRank(frame, spellID, nil, unit, frame._msufChannelRankSpellID)
    elseif frame._msufPlayerCastRank then
        frame._msufPlayerCastRank, frame._msufBaseCastText = nil, nil
    end
    InvalidatePlayerInterruptHide(frame)
    frame.interruptFeedbackEndTime = nil
    frame.interrupted = nil
    frame.MSUF_castActive = true
    if frame._msufCastSucceeded and (isChannel or frame._msufActiveCastUnit ~= unit
        or not ActiveStopIdentityMatches(frame, castGUID, castBarID)) then
        frame._msufCastSucceeded = nil
    end
    frame._msufActiveCastUnit = unit
    frame._msufChanNilSince = nil
    frame._msufCastNilSince = nil
    frame._msufHardStopNilSince = nil
    ClearPendingPlayerInterrupt(frame)
    local selectedValue2
    if not (isChannel) then selectedValue2 = castGUID end
    StoreActiveCastIdentity(frame, selectedValue2, spellID, castBarID)
    local selectedValue1
    if not (isChannel) then selectedValue1 = durationObj end
    frame.MSUF_castDuration = selectedValue1
    frame.MSUF_channelDuration = isChannel and durationObj or nil
    frame.MSUF_channelTotal = nil

    local reverseFill = Utils.GetReverseFillSafe(frame, isChannel)
    local countsDown
    local timerDriven = false

    if durationObj then
        local state = frame._msufPlayerState or {}
        frame._msufPlayerState = state
        state.active = true
        state.unit = unit
        state.castType = castType
        state.spellName = spellName
        if not issecretvalue(text) and not text then text = spellName end
        state.text = text
        state.icon = icon
        state.spellId = spellID
        state.startTimeMS = startMS
        state.endTimeMS = endMS
        state.durationObj = durationObj
        state.castID, state.delayTimeMS = castGUID, source.delayTimeMS
        state.castBarID = castBarID
        state.spellSequenceID = spellSequenceID or castBarID
        state.reverseFill = reverseFill
        Runtime.Castbar_ApplyActiveDuration(frame, state, isChannel and CHANNEL_DURATION_OPTIONS or ACTIVE_DURATION_OPTIONS)
        timerDriven = frame.MSUF_timerDriven == true
        countsDown = frame._msufCountsDown
    else
        countsDown = Utils.GetCastbarCountsDown(frame, isChannel) == true
        frame.MSUF_durationObj = nil
        frame.MSUF_isChanneled = isChannel
        frame.MSUF_timerDriven = nil
        frame._msufPushbackMS = ResolvePushbackMS(frame, source)
        if frame.icon then frame.icon:SetTexture(icon) end
        if frame.castText then
            if not issecretvalue(spellName) and not spellName then spellName = "" end
            Utils.CB_ApplyTexts(frame, nil, spellName, nil)
        end
    end

    frame._msufStripeReverseFill = reverseFill
    if isChannel then
        frame.MSUF_channelDirect = nil
    else
        HideChannelHasteMarkers(frame)
    end

    local notInterruptible = frame.isNotInterruptible == true
    if PlainBoolean(apiNotInterruptibleRaw) then
        notInterruptible = true
    end
    frame.isNotInterruptible = notInterruptible

    -- Keep the delay used by the first spell-name paint across the timing reset.
    local pushback = frame._msufPushbackMS
    CaptureCastTimes(frame, startMS, endMS)
    frame._msufPushbackMS, frame._msufCountsDown = pushback, countsDown
    local initialValue
    if not timerDriven and frame._msufPlainTotal and frame._msufRemaining then
        initialValue = SetStatusBarRemaining(frame, frame._msufPlainTotal, frame._msufRemaining, countsDown)
    end

    UpdateColorForInterruptible(frame)

    local totalDuration
    if durationObj and durationObj.GetTotalDuration then
        totalDuration = PlainNumber(durationObj:GetTotalDuration())
    end
    if not isChannel and totalDuration == nil and durationObj and durationObj.GetRemainingDuration then
        totalDuration = PlainNumber(durationObj:GetRemainingDuration())
    end
    if totalDuration == nil then
        totalDuration = frame._msufPlainTotal
    end
    if isChannel then
        frame.MSUF_channelTotal = totalDuration
    end

    UpdateLatencyZone(frame, isChannel, totalDuration)
    ClearFrameOnUpdateScript(frame)
    frame.MSUF_durationObj = frame.MSUF_durationObj or durationObj
    frame.MSUF_timerDriven = timerDriven and true or nil

    if frame._msufPlayerTargetCaptured or frame._msufPlayerTargetPainted then Player.UpdateTargetText(frame) end
    if Config.fadeEnabled or frame._msufFadeDriver then Fade.Show(frame) else frame:Show() end
    if Manager.RegisterCastbar then Manager.RegisterCastbar(frame) end
    if Manager.UpdateCastbarFrame then
        -- Registration clears the previous cast's stamp. The legacy fill
        -- already painted this cast before Show. A later time still advances it.
        if frame._msufLuaFill then frame._msufLuaFillValue = initialValue end
        Manager.UpdateCastbarFrame(frame, 0, GetTime())
    end

    if isChannel then
        UpdateChannelHasteMarkers(frame, true)
        ChannelTicks.StartSound(frame, startMS, endMS, spellSequenceID)
    end
end

local function ApplyChannelDetails(frame, state)
    local sequenceID = state.spellSequenceID
    local pendingUnit, pendingBarID = frame._msufChannelStartUnit, frame._msufChannelStartBarID
    if pendingUnit == state.unit and (pendingBarID == nil or pendingBarID == state.castBarID) then
        if frame._msufFadeDriver then Fade.Begin(frame) end
        frame._msufPlayerCastTarget = frame._msufChannelStartTarget
        frame._msufPlayerTargetCaptured = frame._msufChannelStartHasTarget == true
        frame._msufChannelRankSpellID = frame._msufChannelStartSpellID
        ClearPendingChannelStart(frame)
    elseif frame._msufChannelSequenceID ~= sequenceID or frame._msufActiveCastUnit ~= state.unit
        or frame._msufActiveCastBarID ~= state.castBarID then
        frame._msufPlayerCastTarget, frame._msufPlayerTargetCaptured = nil, false
        frame._msufChannelRankSpellID = nil
    end
    frame._msufChannelSequenceID = sequenceID
end

local function ApplyCastState(frame, state)
    if not (frame and state and state.active == true) then return false end
    local castType = state.castType == "CHANNEL" and "CHANNEL" or "CAST"
    if castType == "CHANNEL" then
        if frame._msufChannelStartUnit or frame._msufChannelSequenceID or frame._msufPlayerTargetCaptured then
            ApplyChannelDetails(frame, state)
        end
    elseif frame._msufChannelSequenceID then
        frame._msufChannelRankSpellID, frame._msufChannelSequenceID = nil, nil
    end
    local icon = state.icon
    local pickupIcon = frame._msufPickupEnabled and ResolvePickupTexture(frame, state)
    if pickupIcon then
        frame._msufPickupIconShown = true
        icon = pickupIcon
    elseif frame._msufPickupIconShown then
        frame._msufPickupIconShown = false
        -- The duration painter preserves the previous texture if the next cast has none.
        if state.durationObj and frame.icon and not issecretvalue(icon) and not icon then
            frame.icon:SetTexture(nil)
        end
    end
    ApplyActiveCast(frame, state, castType, icon)
    return true
end

local CAST_START_EVENTS = {
    UNIT_SPELLCAST_START = true,
    UNIT_SPELLCAST_INTERRUPTIBLE = true,
    UNIT_SPELLCAST_NOT_INTERRUPTIBLE = true,
}

local CAST_STOP_EVENTS = {
    UNIT_SPELLCAST_STOP = true,
    UNIT_SPELLCAST_CHANNEL_STOP = true,
}

local CHANNEL_START_EVENTS = {
    UNIT_SPELLCAST_CHANNEL_START = true,
}

local function StopPlayerCastbar(frame, hardHide)
    local batch = frame._msufCraftBatch
    if batch then
        frame._msufActiveCraft = nil
        if hardHide or batch.left == 0 then ResetCraftBatch(frame) end
    end
    -- Some player terminal sequences deliver STOP before INTERRUPTED. Preserve
    -- the real displayed cast's identity for that short event burst before the
    -- normal stop cleanup clears it. Instant/GCD casts and channels never
    -- store a castGUID, so they never populate this. castGUID is
    -- SecretWhenUnitSpellCastRestricted: only a plain one is kept; the
    -- NeverSecret castBarID is kept beside it and matched first.
    local interruptUnit = frame._msufActiveCastUnit
    local interruptCastGUID = frame._msufActiveCastGUID
    local guidSecret = issecretvalue(interruptCastGUID)
    if not frame._msufCastSucceeded and interruptUnit ~= nil and (guidSecret or interruptCastGUID ~= nil) then
        local castBarID = frame._msufActiveCastBarID
        if issecretvalue(castBarID) or type(castBarID) ~= "number" then castBarID = nil end
        local plainGUID = (not guidSecret) and interruptCastGUID or nil
        if castBarID ~= nil or plainGUID ~= nil then
            frame._msufPlayerInterruptCastUnit = interruptUnit
            frame._msufPlayerInterruptCastGUID = plainGUID
            frame._msufPlayerInterruptCastBarID = castBarID
            frame._msufPlayerInterruptCastDeadline = GetTime() + INTERRUPT_IDENTITY_GRACE
        end
    end
    MarkPlayerStateInactive(frame)

    frame._msufSoftResyncToken = (frame._msufSoftResyncToken or 0) + 1
    frame._msufSoftResyncScheduledToken = nil
    frame._msufChanNilSince = nil
    frame._msufCastNilSince = nil
    frame._msufHardStopNilSince = nil
    frame.MSUF_channelDuration = nil
    frame.MSUF_castDuration = nil
    frame.MSUF_channelTotal = nil
    ResetTimingFields(frame)
    frame._msufLastDurationObj = nil
    ClearActiveCastIdentity(frame)
    frame._msufActiveCastUnit = nil
    if frame._msufTickTimer then ChannelTicks.StopSound(frame) end
    if not Config.fadeEnabled then HideChannelHasteMarkers(frame) end

    if Runtime.CB_ResetStateOnStop then
        Runtime.CB_ResetStateOnStop(frame, hardHide and "HARDHIDE" or "STOPPED")
    else
        DisableFrameOnUpdate(frame)
        if Manager.UnregisterCastbar then Manager.UnregisterCastbar(frame) end
        if frame.latencyBar then frame.latencyBar:Hide() end
        if frame.latencyText then frame.latencyText:Hide() end
        if frame.timeText then SetTextIfChanged(frame.timeText, "") end
        frame:Hide()
    end
    if frame.statusBar and frame.statusBar.SetValue and not Fade.IsFadingOut(frame) then
        frame.statusBar:SetValue(0)
    end
end

local function UnhaltedUpdate(frame, event, eventUnit, guid, eventSpellID, castBarID)
    if not frame or not frame.unit or not frame.statusBar then return end
    if frame.isEmpower then return end

    local unit, state = GetEffectiveUnit(frame)
    if event == "UNIT_SPELLCAST_INTERRUPTIBLE" then
        frame.isNotInterruptible = false
    elseif event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then
        frame.isNotInterruptible = true
    elseif event == "UNIT_SPELLCAST_START"
        or event == "UNIT_SPELLCAST_CHANNEL_START" then
        frame.isNotInterruptible = false
    end

    if state and state.longCastFiltered and (CAST_START_EVENTS[event] or CHANNEL_START_EVENTS[event]) then
        if frame.MSUF_castActive or frame:IsShown() then StopPlayerCastbar(frame, true) end
        return
    end

    if CAST_START_EVENTS[event] then
        if not state or state.unit ~= unit then
            state = BuildCastState(unit, frame)
        end
        if ApplyCastState(frame, state) then
            return
        end
        return UnhaltedUpdate(frame, "UNIT_SPELLCAST_STOP")
    end

    if CHANNEL_START_EVENTS[event] then
        if not state or state.unit ~= unit then
            state = BuildCastState(unit, frame)
        end
        local showTarget = Config.playerTargetName or frame._msufPlayerTargetPainted
        local showRank = Config.playerSpellRank and Utils.PlayerSpellRanksSupported and eventUnit == "player"
        if (showTarget or showRank) and (castBarID ~= nil or (state and state.castType == "CHANNEL" and state.unit == eventUnit)) then
            -- Preserve the details through a cast-first read of the outgoing cast.
            local target, captured
            if showTarget then target, captured = MatchChannelTarget(frame, eventUnit, guid, eventSpellID, castBarID) end
            frame._msufChannelStartUnit, frame._msufChannelStartBarID = eventUnit, castBarID
            frame._msufChannelStartTarget, frame._msufChannelStartHasTarget = target, captured
            frame._msufChannelStartSpellID = showRank and PlainNumber(eventSpellID) or nil
        end
        if ApplyCastState(frame, state) then
            return
        end
        return UnhaltedUpdate(frame, "UNIT_SPELLCAST_STOP")
    end

    if CAST_STOP_EVENTS[event] then
        StopPlayerCastbar(frame)
    end
end

local function CastPlayerCastbar(frame)
    if not frame or not frame.unit or not frame.statusBar then return end
    if frame.isEmpower then return end
    if frame.MSUF_testMode then return end

    InvalidateCastState("player")
    InvalidateCastState("vehicle")
    local unit, state = GetEffectiveUnit(frame)
    if not state or state.unit ~= unit then
        state = BuildCastState(unit, frame)
    end
    if ApplyCastState(frame, state) then
        return
    end
    if state and state.longCastFiltered then
        if frame.MSUF_castActive or frame:IsShown() then StopPlayerCastbar(frame, true) end
    else
        UnhaltedUpdate(frame, "UNIT_SPELLCAST_STOP")
    end
end

local function ScheduleSoftResync(frame)
    if not frame then return end

    local token = (frame._msufSoftResyncToken or 0) + 1
    frame._msufSoftResyncToken = token
    frame._msufSoftResyncScheduledToken = token
    if not frame._msufSoftResyncCB then
        frame._msufSoftResyncCB = function()
            frame._msufSoftResyncPending = nil
            local scheduledToken = frame._msufSoftResyncScheduledToken
            frame._msufSoftResyncScheduledToken = nil
            if frame._msufSoftResyncToken ~= scheduledToken then return end
            if frame.isEmpower or frame.MSUF_testMode then return end
            CastPlayerCastbar(frame)
        end
    end
    if not frame._msufSoftResyncPending then
        frame._msufSoftResyncPending = true
        RunNextFrame(frame._msufSoftResyncCB)
    end
end

local function HidePlayerFrameIfNoLongerCasting(frame)
    if not frame or not frame.unit then return end
    if frame.MSUF_testMode then return end

    local unit, state = GetEffectiveUnit(frame)
    if not state or state.unit ~= unit then
        state = BuildCastState(unit, frame)
    end
    if state and state.active == true then
        if Player.PlayerCastbar_Cast then
            Player.PlayerCastbar_Cast(frame)
        else
            ApplyCastState(frame, state)
        end
        return
    end

    DisableFrameOnUpdate(frame)
    ReleaseRuntimeActive(frame)
    if frame.timeText then SetTextIfChanged(frame.timeText, "") end
    if Manager.UnregisterCastbar then Manager.UnregisterCastbar(frame) end
    frame._msufActiveCastGUID = nil
    frame._msufActiveSpellID = nil
    frame._msufActiveCastBarID = nil
    frame._msufActiveCastUnit = nil
    if not Fade.Hide(frame) then frame:Hide() end
end

local function EnsureInterruptHideCallback(frame)
    if frame._msufPlayerInterruptHideCB then return end
    frame._msufPlayerInterruptHideCB = function()
        local token = frame._msufPlayerInterruptHideToken
        local deadline = frame._msufPlayerInterruptHideDeadline
        if frame._msufHideToken ~= token then
            frame._msufPlayerInterruptHidePending = nil
            frame._msufPlayerInterruptHideToken = nil
            frame._msufPlayerInterruptHideDeadline = nil
            return
        end

        local now = GetTime()
        if deadline and deadline > now then
            ScheduleDelayed(frame._msufPlayerInterruptHideCB, deadline - now)
            return
        end

        frame._msufPlayerInterruptHidePending = nil
        frame._msufPlayerInterruptHideToken = nil
        frame._msufPlayerInterruptHideDeadline = nil
        -- Cleared by the empowered cast or GCD bar that took the bar over.
        if frame.interruptFeedbackEndTime then HidePlayerFrameIfNoLongerCasting(frame) end
    end
end

local function ShowInterruptFeedback(frame, label)
    if not frame or not frame.statusBar then return end

    MarkPlayerStateInactive(frame)
    frame.MSUF_isChanneled = nil
    HideChannelHasteMarkers(frame)
    frame._msufSoftResyncToken = (frame._msufSoftResyncToken or 0) + 1
    frame._msufSoftResyncScheduledToken = nil
    ClearPendingPlayerInterrupt(frame)
    frame._msufActiveCastUnit = nil
    local playerDB = (Config.Read().player) or {}
    if playerDB.showInterrupt == false then
        InvalidatePlayerInterruptHide(frame)
        DisableFrameOnUpdate(frame)
        ReleaseRuntimeActive(frame)
        frame.interruptFeedbackEndTime = nil
        if frame.timeText then SetTextIfChanged(frame.timeText, "") end
        if frame.statusBar and frame.statusBar.SetValue then frame.statusBar:SetValue(0) end
        frame:Hide()
        -- A child of a hidden UIParent gets no second OnHide to release its manager slot.
        if frame._msufManagerBucket then Manager.UnregisterCastbar(frame) end
        return
    end

    if frame.hideTimer then
        frame._msufHideToken = (frame._msufHideToken or 0) + 1
        frame.hideTimer = nil
    end

    DisableFrameOnUpdate(frame)
    if Manager.UnregisterCastbar then Manager.UnregisterCastbar(frame) end
    frame.MSUF_durationObj = nil
    frame.MSUF_channelDirect = nil
    frame.MSUF_timerDriven = nil
    frame.MSUF_timerRangeSet = nil
    if Runtime.ClearCastbarTimerDuration and frame.statusBar then
        Runtime.ClearCastbarTimerDuration(frame.statusBar)
    end
    frame._msufActiveCastGUID = nil
    frame._msufActiveSpellID = nil
    frame._msufActiveCastBarID = nil
    frame._msufChanNilSince = nil
    -- The feedback fills the bar without a cast: its latency zone and text go, also for a later resize.
    if frame.MSUF_latencyLastDurSec then UpdateLatencyZone(frame) end
    local duration = GetInterruptFeedbackDuration()
    frame.interruptFeedbackEndTime = GetTime() + duration

    local reverseFill = GetReverseFillSafe(frame, false)
    local interruptLabel = label or INTERRUPTED
    ApplyInterruptValues(CastbarRuntime, frame, 1, reverseFill, interruptLabel)

    frame._msufHideToken = (frame._msufHideToken or 0) + 1
    frame._msufPlayerInterruptHideToken = frame._msufHideToken
    frame._msufPlayerInterruptHideDeadline = GetTime() + duration
    EnsureInterruptHideCallback(frame)
    if not frame._msufPlayerInterruptHidePending then
        frame._msufPlayerInterruptHidePending = true
        ScheduleDelayed(frame._msufPlayerInterruptHideCB, duration)
    end
end

local function DisablePlayerCastbar(frame)
    ResetCraftBatch(frame)
    frame._msufSoftResyncToken = (frame._msufSoftResyncToken or 0) + 1
    frame._msufSoftResyncScheduledToken = nil
    InvalidatePlayerInterruptHide(frame)
    if frame.hideTimer and frame.hideTimer.Cancel then frame.hideTimer:Cancel() end
    frame.hideTimer = nil
    if frame.isEmpower then ClearEmpower(frame, false) end
    frame.MSUF_castActive = false
    frame.MSUF_wantsEmpower = nil
    HideChannelHasteMarkers(frame)
    DisableFrameOnUpdate(frame)
    ReleaseRuntimeActive(frame)
    if Manager.UnregisterCastbar then Manager.UnregisterCastbar(frame) end
    frame.interruptFeedbackEndTime = nil
    MarkPlayerStateInactive(frame)
    ClearActiveCastIdentity(frame)
    ClearEmpower(frame, false)
    ClearPendingChannelStart(frame)
    ClearPendingTarget(frame)
    ClearConfirmedTarget(frame)
    ClearBoundTarget(frame)
    frame._msufActiveCastUnit = nil
    ClearPendingPlayerInterrupt(frame)
    if frame.timeText then SetTextIfChanged(frame.timeText, "") end
    if frame.latencyBar then frame.latencyBar:Hide() end
    if frame.latencyText then frame.latencyText:Hide() end
    frame:Hide()
end

local function ShowPlayerInterruptFeedback(frame, interruptedBy)
    ShowInterruptFeedback(frame, Driver.Castbar_ResolveInterruptLabel(interruptedBy, "player", INTERRUPTED))
end

local function HandleEmpowerEvent(frame, event, ...)
    if event == "UNIT_SPELLCAST_EMPOWER_START" or event == "UNIT_SPELLCAST_EMPOWER_UPDATE" then
        local start = Empower.PlayerCastbar_EmpowerStart
        local castState = start and Engine.BuildCastState("player")
        local isUpdate = event == "UNIT_SPELLCAST_EMPOWER_UPDATE"
        if isUpdate and frame.isEmpower ~= true and castState then
            local liveID, activeID = castState.castBarID, frame._msufActiveCastBarID
            -- START can omit the ID. Bind it before a delayed empower STOP can match this cast.
            if liveID ~= nil and select(4, ...) ~= liveID
                and (activeID == liveID or (activeID == nil and castState.isEmpowered == false))
                and HasActivePlayerCast(frame) then
                if activeID == nil then frame._msufActiveCastBarID = liveID end
                return true
            end
        end
        -- A late UPDATE has no empowered cast to show, and no STOP would end the bar it opens. isEmpowered is NeverSecret.
        if isUpdate and not (castState and castState.isEmpowered == true) then return true end
        -- A preceding channel's deferred stop yields to Empower. Release its
        -- visuals and sound independently, including recovery through an update.
        if frame._msufPlayerChannelTickRuntimeActive == true or frame._msufTickTimer then
            HideChannelHasteMarkers(frame)
        end
        if not isUpdate then ClearPendingPlayerInterrupt(frame) end
        -- Recovery through an update starts the Empower too: it takes the
        -- identity START would have, its STOP must not match a stale one.
        if not isUpdate or frame.isEmpower ~= true then
            ResetCraftBatch(frame)
            -- That deferred stop never runs, so the clipped cast gives up the bar here.
            -- The target stays: it already belongs to the Empower.
            ClearActiveCastIdentity(frame)
            frame.MSUF_castActive, frame.MSUF_isChanneled, frame._msufActiveCastUnit = false, nil, nil
            local state = frame._msufPlayerState
            if state then state.active = false end
            frame._msufActiveCastBarID = select(4, ...)
        end
        if start then start(frame, castState, isUpdate) end
        return true
    elseif event == "UNIT_SPELLCAST_EMPOWER_STOP" then
        if not frame.isEmpower then return true end
        if not ActiveCastBarIDMatches(frame, select(6, ...)) then return true end
        -- Keep the feedback deadline when INTERRUPTED arrives first.
        if frame.interruptFeedbackEndTime and GetTime() < frame.interruptFeedbackEndTime then
            ClearEmpower(frame, false)
            return true
        end
        local complete = select(4, ...)
        local interruptedBy = select(5, ...)
        -- CastingBarMixin:HandleCastStop treats an incomplete empower as an
        -- interrupt. Match Driver's CHANNEL_STOP rule when completion is secret.
        if issecretvalue(complete) then
            complete = not (issecretvalue(interruptedBy) or interruptedBy ~= nil)
        end
        if complete == false then
            ClearEmpower(frame, false)
            ShowPlayerInterruptFeedback(frame, interruptedBy)
        else
            ClearEmpower(frame, true)
        end
        return true
    end
    return false
end

local function HandleActiveEmpowerEvent(frame, event, ...)
    if not frame.isEmpower then return false end
    if select(1, ...) ~= "player" then return true end

    if event == "UNIT_SPELLCAST_INTERRUPTED" then
        if not ActiveCastBarIDMatches(frame, select(5, ...)) then return true end
        ClearEmpower(frame, false)
        ShowPlayerInterruptFeedback(frame, select(4, ...))
        return true
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if not ActiveCastBarIDMatches(frame, select(5, ...)) then return true end
        local interruptedBy = select(4, ...)
        -- Native HandleCastStop accepts CHANNEL_STOP for reverseChanneling.
        -- Do not require a separate INTERRUPTED or EMPOWER_STOP for this kick.
        if issecretvalue(interruptedBy) or interruptedBy ~= nil then
            ClearEmpower(frame, false)
            ShowPlayerInterruptFeedback(frame, interruptedBy)
        else
            ClearEmpower(frame, true)
        end
        return true
    elseif event == "UNIT_SPELLCAST_STOP"
        or event == "UNIT_SPELLCAST_FAILED" then
        -- Blizzard only stops reverseChanneling on EMPOWER_STOP/CHANNEL_STOP.
        -- Keep the displayed empower until that authoritative terminal event,
        -- so a following INTERRUPTED cannot be rejected as idle spell spam.
        return true
    end

    return false
end

--- The identity StopPlayerCastbar kept for an INTERRUPTED that follows its
--- STOP (always plain, see there), inside its grace window and for its unit.
--- The NeverSecret castBarID decides when both sides have one; otherwise a
--- plain payload castGUID has to equal the kept one (a restricted payload's
--- castGUID is secret).
local function MatchesPendingInterrupt(frame, eventUnit, castGUID, castBarID)
    local deadline = frame._msufPlayerInterruptCastDeadline
    if deadline == nil or GetTime() > deadline then return false end
    if eventUnit ~= frame._msufPlayerInterruptCastUnit then return false end
    local pendingBarID = frame._msufPlayerInterruptCastBarID
    if pendingBarID ~= nil and type(castBarID) == "number" and not issecretvalue(castBarID) then
        return castBarID == pendingBarID
    end
    local pendingGUID = frame._msufPlayerInterruptCastGUID
    if pendingGUID == nil or issecretvalue(castGUID) or castGUID == nil then return false end
    return castGUID == pendingGUID
end

local playerTargetPainter
local function ResolvePlayerTarget(frame)
    return frame._msufPlayerCastTarget, nil, frame._msufPlayerTargetCaptured == true
end
local function PlayerTargetActive(frame)
    return frame and (frame.MSUF_castActive == true or frame.isEmpower == true) and frame._msufPlayerTargetCaptured == true
end
function Player.UpdateTargetText(frame)
    if not playerTargetPainter then
        playerTargetPainter = Driver.CreateTargetPainter(ResolvePlayerTarget, PlayerTargetActive)
    end
    playerTargetPainter(frame, frame)
    frame._msufPlayerTargetPainted = PlayerTargetActive(frame)
end
local function HandlePickupQuestEvent(frame, event, questID, classicQuestID)
    local accepted = event == "QUEST_ACCEPTED"
    if accepted and MSUF.Client.IsClassic then questID = classicQuestID end
    if not issecretvalue(questID) and type(questID) == "number" then
        Player.SyncSentEvent(frame, true, questID, accepted)
    end
end

-- A late movement interrupt can race the server's successful finish. Only
-- reconcile an identified normal cast. Channels succeed when they begin.
local function ConfirmPlayerFinish(frame, unit, guid, castBarID)
    if frame.isEmpower or frame.MSUF_isChanneled then return end
    if frame._msufActiveCastUnit == unit and unit ~= nil then
        if not ActiveStopIdentityMatches(frame, guid, castBarID) then return end
        frame._msufCastSucceeded = true
    elseif MatchesPendingInterrupt(frame, unit, guid, castBarID) then
        ClearPendingPlayerInterrupt(frame)
        if frame.interruptFeedbackEndTime then
            InvalidatePlayerInterruptHide(frame)
            frame.interruptFeedbackEndTime, frame.interrupted = nil, nil
            StopPlayerCastbar(frame, true)
        end
    end
end

local function HandlePlayerInterrupt(frame, unit, castGUID, spellID, interruptedBy, castBarID)
    if not ActiveUnitMatches(frame, unit) or IsDifferentActiveCast(frame, castGUID, spellID, castBarID) then return end
    if frame._msufCastSucceeded then
        StopPlayerCastbar(frame, true)
        return
    end
    ResetCraftBatch(frame)
    local normal = not frame.MSUF_isChanneled
    local barID = castBarID or frame._msufActiveCastBarID or frame._msufPlayerInterruptCastBarID
    local guid = not issecretvalue(castGUID) and castGUID or nil
    ClearActiveCastIdentity(frame)
    ShowPlayerInterruptFeedback(frame, interruptedBy)
    if normal and frame.interruptFeedbackEndTime and (barID or guid) then
        frame._msufPlayerInterruptCastUnit = unit
        frame._msufPlayerInterruptCastGUID = guid
        frame._msufPlayerInterruptCastBarID = barID
        frame._msufPlayerInterruptCastDeadline = frame.interruptFeedbackEndTime
    end
end

local function PlayerCastbarOnEventImpl(frame, event, ...)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if frame.MSUF_testMode then return end
        local unit, guid, _, castBarID = ...
        local sentGUID = frame._msufSentGUID
        if sentGUID then ConfirmSentTarget(frame, sentGUID, unit, guid, castBarID) end
        ConfirmPlayerFinish(frame, unit, guid, castBarID)
        return
    end
    if not Bridge.IsCastbarEnabledForUnit("player") then
        DisablePlayerCastbar(frame)
        return
    end
    if event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
        return HandlePickupQuestEvent(frame, event, ...)
    end
    if event == "PLAYER_ENTERING_WORLD" then Player.SyncSentEvent(frame, true) end
    if frame.MSUF_testMode then return end

    local eventUnit = ...
    if event == "UNIT_SPELLCAST_SENT" then
        CaptureSentTarget(frame, eventUnit, select(2, ...))
        return
    end
    if event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        if frame._msufSentGUID or frame._msufConfirmedTargetGUID then
            local guid = select(2, ...)
            if not issecretvalue(guid) and guid ~= nil and guid ~= "" then
                if guid == frame._msufSentGUID and eventUnit == frame._msufSentUnit then ClearPendingTarget(frame) end
                if guid == frame._msufConfirmedTargetGUID and eventUnit == frame._msufConfirmedTargetUnit then ClearConfirmedTarget(frame) end
            end
        end
    end
    -- Failed/interrupted spell spam and duplicate channel-stop events are common
    -- while no castbar exists. They cannot change visible state, so reject them
    -- before invalidating both player/vehicle engine caches or arming a next-frame
    -- rebuild. Active and empower casts retain the authoritative resync path.
    if frame.isEmpower ~= true
        and (event == "UNIT_SPELLCAST_FAILED"
            or event == "UNIT_SPELLCAST_INTERRUPTED"
            or event == "UNIT_SPELLCAST_CHANNEL_STOP")
        and not HasActivePlayerCast(frame)
        and not (event == "UNIT_SPELLCAST_INTERRUPTED"
            and not frame.interruptFeedbackEndTime
            and MatchesPendingInterrupt(frame, eventUnit, (select(2, ...)), (select(5, ...)))) then
        return
    end
    if event == "UNIT_SPELLCAST_START"
        or event == "UNIT_SPELLCAST_CHANNEL_START"
        or event == "UNIT_SPELLCAST_EMPOWER_START" then
        if GCD.invalidateInstantSpellActive then
            local _, _, spellID = ...
            GCD.InvalidateInstantSpell(spellID)
        end
        frame._msufCastSucceeded = nil
        if frame._msufFadeDriver then Fade.Begin(frame) end
        if event ~= "UNIT_SPELLCAST_CHANNEL_START" then
            if frame._msufChannelStartUnit == eventUnit then ClearPendingChannelStart(frame) end
            if Config.playerTargetName or frame._msufPlayerTargetPainted then
                frame._msufPlayerCastTarget, frame._msufPlayerTargetCaptured =
                    MatchSentTarget(frame, eventUnit, (select(2, ...)), (select(3, ...)))
            elseif frame._msufBoundTargetGUID then
                ClearBoundTarget(frame)
            end
        end
        local engine = CastbarEngine()
        if engine and type(engine.AdvanceGeneration) == "function" then
            engine:AdvanceGeneration(eventUnit)
        end
    end
    InvalidateCastState(eventUnit)
    if eventUnit == "player" then
        InvalidateCastState("vehicle")
    elseif eventUnit == "vehicle" then
        InvalidateCastState("player")
    end

    if HandleEmpowerEvent(frame, event, ...) then return end
    if HandleActiveEmpowerEvent(frame, event, ...) then return end

    if event == "UNIT_SPELLCAST_INTERRUPTED" then
        return HandlePlayerInterrupt(frame, ...)
    end

    if not frame.isEmpower then
        if event == "UNIT_SPELLCAST_START"
            or event == "UNIT_SPELLCAST_CHANNEL_START"
            or event == "UNIT_SPELLCAST_INTERRUPTIBLE"
            or event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then
            UnhaltedUpdate(frame, event, ...)
            return
        elseif event == "UNIT_SPELLCAST_CHANNEL_UPDATE" or event == "UNIT_SPELLCAST_DELAYED" then
            if not ActiveUnitMatches(frame, eventUnit) then return end
            local castBarID = select(4, ...)
            if not ActiveCastBarIDMatches(frame, castBarID) and not (event == "UNIT_SPELLCAST_CHANNEL_UPDATE"
                and frame._msufChannelStartUnit == eventUnit and frame._msufChannelStartBarID == castBarID) then
                return
            end
            CastPlayerCastbar(frame)
            return
        elseif event == "UNIT_SPELLCAST_STOP" then
            if frame.interruptFeedbackEndTime
                and GetTime() < frame.interruptFeedbackEndTime then
                return
            end
            if frame.MSUF_isChanneled == true or not ActiveUnitMatches(frame, eventUnit) then return end
            local matches = ActiveStopIdentityMatches(frame, select(2, ...), select(4, ...))
            if matches == false then return end
            if matches == nil then
                if HasActivePlayerCast(frame) then ScheduleSoftResync(frame) end
                return
            end
            UnhaltedUpdate(frame, event)
            return
        elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
            if not ActiveUnitMatches(frame, eventUnit) then return end
            local castBarID = select(5, ...)
            if not ActiveCastBarIDMatches(frame, castBarID) then return end
            local interruptedBy = select(4, ...)
            if issecretvalue(interruptedBy) or interruptedBy ~= nil then
                ClearActiveCastIdentity(frame)
                ShowPlayerInterruptFeedback(frame, interruptedBy)
                return
            end
            ScheduleSoftResync(frame)
            return
        elseif event == "UNIT_SPELLCAST_FAILED" then
            if not ActiveUnitMatches(frame, eventUnit) then return end

            local castGUID = select(2, ...)
            local spellID = select(3, ...)
            local castBarID = select(4, ...)
            if IsDifferentActiveCast(frame, castGUID, spellID, castBarID) then return end
            ResetCraftBatch(frame)
            ScheduleSoftResync(frame)
            return
        end
    end

    if event == "UNIT_SPELLCAST_INTERRUPTIBLE" then
        frame.isNotInterruptible = false
        UpdateColorForInterruptible(frame)
    elseif event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then
        frame.isNotInterruptible = true
        UpdateColorForInterruptible(frame)
    end
end

local function CastDebugValue(value)
    if issecretvalue(value) then return "<secret>" end
    return tostring(value)
end

local function TracePlayerCastEvent(frame, event, unit, castGUID, spellID, arg4, arg5, arg6)
    if event == "UNIT_SPELLCAST_SENT" then
        -- SENT includes its target before the GUID and spell ID.
        local target = issecretvalue(castGUID) and "<secret>" or (HasSentTarget(castGUID) and "<present>" or "<empty>")
        print("MSUF castdebug", CastDebugValue(GetTime()), event, "unit=" .. CastDebugValue(unit),
            "castGUID=" .. CastDebugValue(spellID), "spellID=" .. CastDebugValue(arg4), "target=" .. target)
        return
    end
    local complete, interruptedBy, castBarID
    if event == "UNIT_SPELLCAST_EMPOWER_STOP" then
        complete, interruptedBy, castBarID = arg4, arg5, arg6
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        interruptedBy, castBarID = arg4, arg5
    else
        castBarID = arg4
    end
    print("MSUF castdebug", CastDebugValue(GetTime()), event,
        "unit=" .. CastDebugValue(unit), "castGUID=" .. CastDebugValue(castGUID), "spellID=" .. CastDebugValue(spellID),
        "complete=" .. CastDebugValue(complete), "interruptedBy=" .. CastDebugValue(interruptedBy),
        "castBarID=" .. CastDebugValue(castBarID), "activeBarID=" .. CastDebugValue(frame._msufActiveCastBarID),
        "empower=" .. CastDebugValue(frame.isEmpower))
end

local function TracedPlayerCastbarOnEvent(frame, event, ...)
    if event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then return PlayerCastbarOnEventImpl(frame, event, ...) end
    TracePlayerCastEvent(frame, event, ...)
    PlayerCastbarOnEventImpl(frame, event, ...)
    local feedback = frame.interruptFeedbackEndTime and GetTime() < frame.interruptFeedbackEndTime
    local decision = feedback and "feedback" or (frame:IsShown() and "active" or "hidden")
    print("MSUF castdebug", "decision=" .. decision, "event=" .. event,
        "deadline=" .. CastDebugValue(frame.interruptFeedbackEndTime),
        "showInterrupt=" .. CastDebugValue(Config.Read("player").unit.showInterrupt))
end

-- The disabled path keeps the original single tail call: no trace flag check,
-- argument formatting, diagnostic API calls or allocations on received events.
local playerEventHandler = PlayerCastbarOnEventImpl
local function PlayerCastbarOnEvent(frame, event, ...)
    if event == "UPDATE_TRADESKILL_CAST_STOPPED" then
        local scrapping = ...
        if not scrapping then
            local active = frame._msufActiveCraft
            ResetCraftBatch(frame)
            -- The queue can be cancelled while the current item is still casting.
            if active and active.left > 0 and frame.MSUF_castActive then CastPlayerCastbar(frame) end
        end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then ResetCraftBatch(frame) end
    return playerEventHandler(frame, event, ...)
end

function Player.SyncSuccessEvent(frame, enabled)
    local hasTargetOption = frame._msufPlayerSentRegistered == "player-and-vehicle"
    if not hasTargetOption then
        ClearPendingTarget(frame)
        ClearConfirmedTarget(frame)
        ClearBoundTarget(frame)
    end
    local wantSuccess = enabled and (hasTargetOption or castDebug or Config.Read("player").unit.showInterrupt ~= false) or false
    if frame._msufPlayerSuccessRegistered == wantSuccess then return end
    frame._msufPlayerSuccessRegistered = wantSuccess
    if wantSuccess then frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "vehicle")
    else frame:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED") end
end

function Player.ToggleCastDebug()
    castDebug = not castDebug
    playerEventHandler = castDebug and TracedPlayerCastbarOnEvent or PlayerCastbarOnEventImpl
    local frame = Castbars.Frames.Get("player")
    if frame then Player.SyncSuccessEvent(frame, frame._msufPlayerEventsRegistered == true) end
    return castDebug
end

Player.ApplyLatencySample = ApplyLatencyBar
Player.PlayerCastbar_UpdateLatencyZone = UpdateLatencyZone
Publish("MSUF_PlayerCastbar_UpdateLatencyZone", Player.PlayerCastbar_UpdateLatencyZone)
Player.PlayerCastbar_UpdateColorForInterruptible = UpdateColorForInterruptible
Player.PlayerCastbar_Cast = CastPlayerCastbar
Player.PlayerCastbar_Disable = DisablePlayerCastbar
Player.PlayerCastbar_OnEvent = PlayerCastbarOnEvent
