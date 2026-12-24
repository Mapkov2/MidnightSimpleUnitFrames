-- Optional spell-aware player channel markers; cast/channel state stays in Runtime.
local _, MSUF = ...
local Castbars = MSUF.Require("MSUF", "Castbars/MSUF_CastbarChannelTicks.lua").Castbars
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Castbars/MSUF_CastbarChannelTicks.lua")
local Config = Castbars.Config
local ChannelTicks = Castbars.ChannelTicks
local Frames = Castbars.Frames
local PublicAPI = Castbars.PublicAPI
local Utils = Castbars.Utils
local CountsDown = MSUF.Require("GetCastbarCountsDown", "Castbars/MSUF_CastbarChannelTicks.lua", Utils)
assert(type(CountsDown) == "function", "Castbars/MSUF_CastbarChannelTicks.lua requires Utils.GetCastbarCountsDown")
local Publish = PublicAPI.Publish
-- WoW Forever and Classic Era run Classic Era spell data: one spell ID per rank
-- and Era tick counts. TBC and Mists keep the Retail table below until their
-- spell data has been verified.
local IS_FOREVER = MSUF.Client.IsForever == true
local HAS_ERA_SPELL_DATA = IS_FOREVER or MSUF.Client.IsVanilla == true

-- Penance requests the cast spell. The heal/damage channel uses its own ID.
-- Preserve the individual ranks when matching cast requests to effects.
local PENANCE_REQUEST_ID = IS_FOREVER and {
    [402261] = 402174, [402277] = 402174,
    [1240734] = 1240720, [1240732] = 1240720,
    [1240736] = 1240721, [1240733] = 1240721,
    [1316994] = 1316995, [1316992] = 1316995,
} or ((MSUF.Client.IsRetail or MSUF.Client.IsMists) and {
    [47757] = 47540, [47758] = 47540,
}) or {}

function ChannelTicks.GetPenanceRequestSpellID(channelSpellID)
    return PENANCE_REQUEST_ID[channelSpellID]
end

local DEFAULT_MARKER_COUNT = 5
local MAX_CUSTOM_MARKER_COUNT = 10
-- Hellfire, the longest Classic Era channel below, ticks 15 times.
local MAX_AUTO_TICK_COUNT = HAS_ERA_SPELL_DATA and 15 or 12

-- Fixed tick counts keep their number of ticks under haste; interval entries
-- gain ticks when the channel duration grows. Unknown channels deliberately
-- retain the legacy five-line layout instead of losing their markers.
local CHANNEL_TICK_DATA
if not HAS_ERA_SPELL_DATA then
    local three = { ticks = 3 }
    local four = { ticks = 4 }
    local five = { ticks = 5 }
    local six = { ticks = 6 }
    local penance = { ticks = 3, modSpell = 193134, modTicks = 4 }
    local beam = { tickInterval = 0.2 }
    CHANNEL_TICK_DATA = {
        -- Evoker
        [356995] = { ticks = 4, modSpell = 1219723, modTicks = 5 }, -- Disintegrate / Azure Celerity
        -- Priest
        [15407] = six, -- Mind Flay
        [48045] = six, -- Mind Sear
        [64843] = four, -- Divine Hymn
        [47757] = penance, -- Penance (Heal) / Castigation
        [47758] = penance, -- Penance (Damage) / Castigation
        [373129] = three, -- Dark Reprimand (Damage)
        [400171] = three, -- Dark Reprimand (Heal)
        -- Mage
        [5143] = five, -- Arcane Missiles
        [12051] = six, -- Evocation
        [205021] = five, -- Ray of Frost
        -- Druid
        [740] = four, -- Tranquility
        -- Demon Hunter
        [198013] = beam, -- Eye Beam
        [473728] = beam, -- Void Ray
        [212084] = { ticks = 10 }, -- Fel Devastation
        -- Warlock
        [198590] = five, -- Drain Soul
        [755] = five, -- Health Funnel
        [234153] = five, -- Drain Life
        -- Death Knight
        [206931] = three, -- Blooddrinker
        -- Monk
        [113656] = four, -- Fists of Fury
        [115175] = { ticks = 12 }, -- Soothing Mist
        [443028] = four, -- Celestial Conduit
        -- Racial
        [291944] = six, -- Regeneratin'
    }
else
    -- Classic Era spell data has one spell ID per rank. Only five IDs above exist
    -- there, and all five tick differently (Mind Flay 3 times, Health Funnel 10),
    -- so WoW Forever and Classic Era use their own table keyed by every rank. Counts
    -- are SpellDuration / EffectAuraPeriod of the channel's periodic effect in the
    -- client DB of WoW Forever build 1.60.1.69876, identical to Era where the ID
    -- exists; an ID that only one of the two clients knows is never the active
    -- spell on the other. Evocation (a regeneration buff) and Tame Beast (a single
    -- pulse) keep the default layout.
    CHANNEL_TICK_DATA = {}
    local ERA_CHANNEL_TICKS = {
        [3] = {
            5143,                                        -- Arcane Missiles (rank 1)
            15407, 17311, 17312, 17313, 17314, 18807,    -- Mind Flay
            401417, 412510,                              -- Regeneration, Mass Regeneration
        },
        [4] = {
            5144,                                        -- Arcane Missiles (rank 2)
            5740, 6219, 11677, 11678,                    -- Rain of Fire
        },
        [5] = {
            5145, 8416, 8417, 10211, 10212, 25345,       -- Arcane Missiles (ranks 3-8)
            689, 699, 709, 7651, 11699, 11700,           -- Drain Life
            5138, 6226, 11703, 11704,                    -- Drain Mana
            1120, 8288, 8289, 11675,                     -- Drain Soul
            136, 3111, 3661, 3662, 13542, 13543, 13544,  -- Mend Pet
            740, 8918, 9862, 9863,                       -- Tranquility
            1260270,                                     -- Rapid Regeneration
        },
        [6] = {
            10797, 19296, 19299, 19302, 19303, 19304, 19305, -- Starshards
            1510, 14294, 14295,                          -- Volley
            413259,                                      -- Mind Sear
            1316697,                                     -- Wrack
        },
        [8] = {
            10, 6141, 8427, 10185, 10186, 10187,         -- Blizzard
        },
        [10] = {
            755, 3698, 3699, 3700, 11693, 11694, 11695,  -- Health Funnel
            16914, 17401, 17402,                         -- Hurricane
        },
        [15] = {
            1949, 11683, 11684,                          -- Hellfire
        },
    }
    if IS_FOREVER then
        -- Three bolts including the one at channel start, so two periods.
        local penanceTicks = { ticks = 2, initialBolt = true }
        for channelID, requestID in pairs(PENANCE_REQUEST_ID) do
            CHANNEL_TICK_DATA[channelID] = penanceTicks
            CHANNEL_TICK_DATA[requestID] = penanceTicks
        end
    end
    for ticks, spellIDs in pairs(ERA_CHANNEL_TICKS) do
        local tickData = { ticks = ticks }
        for index = 1, #spellIDs do
            CHANNEL_TICK_DATA[spellIDs[index]] = tickData
        end
    end
end

local issecretvalue = issecretvalue
local IsPlayerSpell = IsPlayerSpell

local function PlainNumber(value)
    if issecretvalue(value) == true or type(value) ~= "number" then return nil end
    if value ~= value or value == math.huge or value == -math.huge then return nil end
    return value
end

local function ActiveSpellID(frame)
    if not frame then return nil end
    local spellID = PlainNumber(frame._msufActiveSpellID)
    if spellID then return spellID end
    local state = frame._msufPlayerState
    return PlainNumber(state and state.spellId)
end

local function ChannelDurationSeconds(frame)
    local state = frame and frame._msufPlayerState
    local startTimeMS = PlainNumber(state and state.startTimeMS)
    local endTimeMS = PlainNumber(state and state.endTimeMS)
    if startTimeMS and endTimeMS and endTimeMS > startTimeMS then
        return (endTimeMS - startTimeMS) / 1000
    end

    local total = PlainNumber(frame and frame._msufPlainTotal)
    if total and total > 0 then return total end
    return nil
end

local function PlayerKnowsSpell(spellID)
    local spellBook = C_SpellBook
    local knows = spellBook and spellBook.IsSpellKnownOrInSpellBook or IsPlayerSpell
    if type(knows) ~= "function" then return false end
    local known = knows(spellID)
    return issecretvalue(known) ~= true and known == true
end

local function FixedTickCount(data, knows)
    if data.modSpell and knows(data.modSpell) then return data.modTicks end
    return data.ticks
end

local function CreateAutomaticMarkerLayout(PlayerKnowsSpell)
return function(frame)
    local tickData = CHANNEL_TICK_DATA[ActiveSpellID(frame)]
    if not tickData then
        return DEFAULT_MARKER_COUNT, DEFAULT_MARKER_COUNT + 1
    end

    local tickCount
    if tickData.tickInterval then
        local duration = ChannelDurationSeconds(frame)
        if duration then
            tickCount = math.floor((duration / tickData.tickInterval) + 0.0001)
        end
    else
        tickCount = FixedTickCount(tickData, PlayerKnowsSpell)
    end

    tickCount = PlainNumber(tickCount)
    if not tickCount then
        return DEFAULT_MARKER_COUNT, DEFAULT_MARKER_COUNT + 1
    end

    tickCount = math.floor(tickCount + 0.5)
    if tickCount < 1 then tickCount = 1 end
    if tickCount > MAX_AUTO_TICK_COUNT then tickCount = MAX_AUTO_TICK_COUNT end
    return math.max(0, tickCount - 1), tickCount
end
end
local AutomaticMarkerLayout = CreateAutomaticMarkerLayout(PlayerKnowsSpell)

-- Only real, recognized player channels have an audible cadence. Never
-- sonify the visual fallback or user-positioned decorative separators.
local function TickSoundEnabled()
    local db = Config.Read()
    return db and db.general and db.general.castbarChannelTickSound == true
end

function ChannelTicks.StopSound(frame)
    local timer = frame._msufTickTimer
    if timer then
        timer:Cancel()
        frame._msufTickTimer = nil
    end
end

local function SoundTick(frame)
    frame._msufTickTimer = nil
    if not frame.MSUF_isChanneled or not frame:IsVisible() or not TickSoundEnabled() then return end
    local now, finish = GetTime(), frame._msufTickFinish
    if now > finish + .1 then return end
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON, "SFX")
    -- Anchor to the channel clock, skipping missed beats after a stall.
    local step = frame._msufTickStep
    local start = frame._msufTickStart
    local nextBeat = math.max(frame._msufTickNext + 1, math.floor((now - start) / step + .0001) + 1)
    frame._msufTickNext = nextBeat
    local due = start + nextBeat * step
    if due <= finish then
        frame._msufTickTimer = C_Timer.NewTimer(due - now, frame._msufTickCallback)
    end
end

function ChannelTicks.StartSound(frame, startMS, endMS, sequenceID)
    if not TickSoundEnabled() then
        if frame._msufTickTimer then ChannelTicks.StopSound(frame) end
        return
    end
    local data = not frame.isEmpower and CHANNEL_TICK_DATA[ActiveSpellID(frame)]
    local start, finish = PlainNumber(startMS), PlainNumber(endMS)
    if not data or not start or not finish or finish <= start then
        if frame._msufTickTimer then ChannelTicks.StopSound(frame) end
        return
    end
    -- Visual markers are capped. Audio follows the spell's actual periods,
    -- leaving any partial interval at the end of the cast silent.
    local duration = (finish - start) / 1000
    local step = data.tickInterval or duration / FixedTickCount(data, PlayerKnowsSpell)
    local count = math.floor(duration / step + .0001)
    start = start / 1000
    finish = start + count * step
    -- Timing can be corrected mid-channel. Only the cast identity owns the first bolt.
    local sequence = PlainNumber(sequenceID)
    local same = frame._msufTickData == data and frame._msufTickSequence == sequence
        and (sequence ~= nil or frame._msufTickStart == start)
    if frame._msufTickTimer then
        if same and frame._msufTickFinish == finish and frame._msufTickStep == step then return end
        ChannelTicks.StopSound(frame)
    end
    local now = GetTime()
    if finish <= now or step < .05 then return end
    local nextBeat = math.max(same and frame._msufTickNext or 1, math.floor((now - start) / step + .0001) + 1)
    if nextBeat > count then return end
    frame._msufTickStart, frame._msufTickData, frame._msufTickSequence = start, data, sequence
    frame._msufTickStep, frame._msufTickFinish, frame._msufTickNext = step, finish, nextBeat
    if data.initialBolt and not same and nextBeat == 1 and frame:IsVisible() then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON, "SFX")
    end
    if not frame._msufTickCallback then frame._msufTickCallback = function() SoundTick(frame) end end
    frame._msufTickTimer = C_Timer.NewTimer(start + nextBeat * step - now, frame._msufTickCallback)
end

local function CreateTickConfig(AutomaticMarkerLayout)
return function(frame)
    local db = Config.Read()
    local general = db and db.general or nil
    local playerCastbar = db and db.player and db.player.castbar or nil

    -- The visible global switch is the authoritative on/off gate. Custom
    -- state only selects count/positions and must never override an Off write.
    if not (general and general.castbarShowChannelTicks == true) then
        return false, 0, nil, false
    end

    local useCustom = playerCastbar and playerCastbar.channelTickUseCustom == true
    if not useCustom then
        local markerCount, divisor = AutomaticMarkerLayout(frame)
        return markerCount > 0, markerCount, nil, false, divisor
    end

    local tickCount = tonumber(playerCastbar.channelTickCount) or DEFAULT_MARKER_COUNT

    if tickCount ~= tickCount or tickCount == math.huge or tickCount == -math.huge then
        tickCount = DEFAULT_MARKER_COUNT
    end
    tickCount = math.floor(tickCount + 0.5)

    if tickCount < 0 then
        tickCount = 0
    elseif tickCount > MAX_CUSTOM_MARKER_COUNT then
        tickCount = MAX_CUSTOM_MARKER_COUNT
    end

    return tickCount > 0, tickCount, playerCastbar.channelTickPosPct, true, tickCount + 1
end
end
local TickConfig = CreateTickConfig(AutomaticMarkerLayout)

local UpdatePlayerChannelHasteMarkers

local function EnsurePlayerChannelTickMarkers(frame, tickCount)
    if not (frame and frame.unit == "player") then
        return
    end

    local statusBar = frame.statusBar
    if not (statusBar and statusBar.CreateTexture) then
        return
    end

    local markers = frame._msufPlayerChannelHasteMarkers
    if not markers then
        markers = {}
        frame._msufPlayerChannelHasteMarkers = markers
    end

    tickCount = tickCount or DEFAULT_MARKER_COUNT
    for index = 1, tickCount do
        if not markers[index] then
            local marker = PixelLayoutRegion(statusBar:CreateTexture(nil, "OVERLAY", nil, 7))
            marker:SetColorTexture(1, 1, 1, 1)

            if marker.SetAlpha then
                marker:SetAlpha(1)
            end

            marker:SetWidth(2)
            marker:SetPoint("TOP", statusBar, "TOP", 0, 0)
            marker:SetPoint("BOTTOM", statusBar, "BOTTOM", 0, 0)
            marker:Hide()
            markers[index] = marker
        end
    end

    if not frame._msufPlayerChannelHasteMarkersHooked and statusBar.HookScript then
        frame._msufPlayerChannelHasteMarkersHooked = true
        statusBar:HookScript("OnSizeChanged", function()
            if frame and frame._msufPlayerChannelTickRuntimeActive == true and UpdatePlayerChannelHasteMarkers then
                UpdatePlayerChannelHasteMarkers(frame, true)
            end
        end)
    end
end

local function HideExtraMarkers(frame, firstHiddenIndex)
    local markers = frame and frame._msufPlayerChannelHasteMarkers
    if not markers then
        return
    end

    for index = firstHiddenIndex, #markers do
        local marker = markers[index]
        if marker and marker.Hide then
            marker:Hide()
        end
    end
end

local function HidePlayerChannelTickMarkers(frame)
    local markers = frame and frame._msufPlayerChannelHasteMarkers
    if not markers then
        return
    end

    for index = 1, #markers do
        local marker = markers[index]
        if marker and marker.Hide then
            marker:Hide()
        end
    end

    if frame then
        frame._msufPlayerChannelHasteMarkersLastW = nil
        frame._msufPlayerChannelHasteMarkersLastF = nil
        frame._msufPlayerChannelTickRuntimeActive = nil
    end
end

local function CreateMarkerPainter(TickConfig)
return function(frame, force)
    if not (frame and frame.unit == "player") then
        return
    end

    if not (frame.MSUF_isChanneled and not frame.isEmpower) then
        HidePlayerChannelTickMarkers(frame)
        return
    end

    local enabled, tickCount, customPositions, useCustom, divisor = TickConfig(frame)
    frame._msufPlayerChannelTickRuntimeActive = enabled and true or nil
    if not enabled then
        HidePlayerChannelTickMarkers(frame)
        return
    end

    local statusBar = frame.statusBar
    if not (statusBar and statusBar.GetWidth) then
        return
    end

    EnsurePlayerChannelTickMarkers(frame, tickCount)

    local markers = frame._msufPlayerChannelHasteMarkers
    if not markers then
        return
    end

    local width = statusBar:GetWidth() or 0
    if width <= 1 then
        width = frame._msufPlayerChannelHasteMarkersLastW or 200
    end

    local lastWidth = frame._msufPlayerChannelHasteMarkersLastW
    if force or lastWidth ~= width then
        frame._msufPlayerChannelHasteMarkersLastW = width
        frame._msufPlayerChannelHasteMarkersLastF = nil

        local reverseFill = frame._msufStripeReverseFill == true
        divisor = divisor or (tickCount + 1)

        for index = 1, tickCount do
            local marker = markers[index]
            if marker and marker.SetPoint then
                if marker.SetAlpha then
                    marker:SetAlpha(1)
                end

                local offset
                if useCustom and type(customPositions) == "table" and type(customPositions[index]) == "number" then
                    local percent = customPositions[index]
                    if percent < 0 then
                        percent = 0
                    elseif percent > 100 then
                        percent = 100
                    end

                    offset = width * (percent / 100)
                else
                    local fraction = index / divisor
                    if fraction < 0.02 then
                        fraction = 0.02
                    elseif fraction > 0.98 then
                        fraction = 0.98
                    end

                    offset = width * fraction
                end

                marker:ClearAllPoints()
                if reverseFill then
                    marker:SetPoint("TOP", statusBar, "TOPRIGHT", -offset, 0)
                    marker:SetPoint("BOTTOM", statusBar, "BOTTOMRIGHT", -offset, 0)
                else
                    marker:SetPoint("TOP", statusBar, "TOPLEFT", offset, 0)
                    marker:SetPoint("BOTTOM", statusBar, "BOTTOMLEFT", offset, 0)
                end
            end
        end

        HideExtraMarkers(frame, tickCount + 1)
    end

    -- The accent marks the tick the moving fill edge reaches last. Positions
    -- run from the fill anchor: a filling bar reaches the farthest marker last,
    -- a draining channel (the default, non-unified direction) the nearest one.
    -- The runtime records the direction the running bar was bound with; a
    -- frame without one (a preview) asks the same cast-type rule.
    local countsDown = frame._msufCountsDown
    if type(countsDown) ~= "boolean" then
        countsDown = CountsDown(frame, true) == true
    end
    local lastIndex, lastPosition = countsDown and 1 or tickCount, nil
    if useCustom and type(customPositions) == "table" then
        for index = 1, tickCount do
            local position = customPositions[index]
            if type(position) ~= "number" then position = index / (divisor or tickCount + 1) * 100 end
            position = math.max(0, math.min(100, position))
            if lastPosition == nil or (countsDown and position < lastPosition)
                or (not countsDown and position >= lastPosition) then
                lastIndex, lastPosition = index, position
            end
        end
    end
    local general = Config.Read().general
    local accentLast = general and general.castbarAccentLastTick == true
    -- The Colors page saves { r, g, b } (older profiles keyed "1".."3"); none saved keeps the orange accent.
    local color, ar, ag, ab = accentLast and general.castbarLastTickColor, 1, .72, .2
    if type(color) == "table" then
        ar = tonumber(color[1] or color["1"]) or ar
        ag = tonumber(color[2] or color["2"]) or ag
        ab = tonumber(color[3] or color["3"]) or ab
    end
    for index = 1, tickCount do
        local marker = markers[index]
        if marker then
            local accent = accentLast and index == lastIndex
            marker:SetWidth(accent and 3 or 2)
            if accent then marker:SetColorTexture(ar, ag, ab, 1) else marker:SetColorTexture(1, 1, 1, 1) end
            if marker.SetAlpha then
                marker:SetAlpha(1)
            end

            if marker.Show then
                marker:Show()
            end
        end
    end
end
end
UpdatePlayerChannelHasteMarkers = CreateMarkerPainter(TickConfig)
function ChannelTicks.CreateSamplePainter(PlayerKnowsSpell)
    return CreateMarkerPainter(CreateTickConfig(CreateAutomaticMarkerLayout(PlayerKnowsSpell)))
end

local function UpdateCastbarChannelTicks()
    UpdatePlayerChannelHasteMarkers(Frames.player, true)
    UpdatePlayerChannelHasteMarkers(Frames.playerPreview, true)
end

ChannelTicks.PlayerChannelHasteMarkers_Update = UpdatePlayerChannelHasteMarkers
ChannelTicks.PlayerChannelHasteMarkers_Hide = HidePlayerChannelTickMarkers
ChannelTicks.ApplyPlayerChannelTickMarkers = UpdateCastbarChannelTicks
Publish("MSUF_ApplyPlayerChannelTickMarkers", ChannelTicks.ApplyPlayerChannelTickMarkers)
