--- Features/Gameplay/MSUF_Feature_ArenaMatch.lua
--- Arena match helpers for the dedicated arena1..N unit frames
--- (N = MSUF.Client.MaxArenaOpponents: 3 on Mainline, 5 on TBC/Mists):
---   1. Prep-room opponent display: before the gates open the arena units do
---      not exist, so RegisterUnitWatch keeps the frames hidden. During the
---      preparation phase this module force-shows the frames (out of combat,
---      so Show() on the protected buttons is legal). The PTR display delegate
---      paints secret specs; older clients retain the plain spec path.
---   2. Stealthed-opponent placeholder: ARENA_OPPONENT_UPDATE "unseen" clears
---      the unit, which securely hides the real frame. A separate INSECURE
---      overlay (Blizzard's StealthedArenaUnitFrame pattern) marks the slot
---      while the match is engaged.
--- All work is event-driven; no OnUpdate, no polling.

local _, MSUF = ...
local FILE = "Features/Gameplay/MSUF_Feature_ArenaMatch.lua"
local Require = MSUF.Require
local PixelLayoutRegion = Require("MSUF_PixelLayoutRegion", FILE)
local ExportPublic = MSUF.ExportPublic

-- arena1..N (N = MSUF.Client.MaxArenaOpponents: 3 on Mainline, 5 on TBC/Mists).
-- Game/Shared/Initialize.lua publishes it as MSUF_MAX_ARENA_FRAMES; clamp it to
-- 0..5 and fall back to 3 when the client initializer did not run.
local MAX_ARENA = math.max(0, math.min(5, math.floor(tonumber(
    MSUF.Require("MSUF", "Features/Gameplay/MSUF_Feature_ArenaMatch.lua").Client.MaxArenaOpponents) or 3)))
local HAS_PVP_MATCH_STATE_CHANGED = C_EventUtils
    and type(C_EventUtils.IsEventValid) == "function"
    and C_EventUtils.IsEventValid("PVP_MATCH_STATE_CHANGED") == true
local classicMatchEngaged = false

-- Event-derived combat state (Kernel/MSUF_Util.lua), not the latched MSUF_InCombat
-- mirror: only the group runtime's own PLAYER_REGEN_ENABLED handler clears that.
local function InCombat(event)
    return MSUF.Util.InCombat(event) == true
end

local function ArenaConf()
    local db = MSUF_DB
    return db and db.arena or nil
end

local function ArenaEnabled()
    if MSUF.Lifecycle and MSUF.Lifecycle.SystemOff("unitframes") then return false end
    local conf = ArenaConf()
    return not conf or conf.enabled ~= false
end

-- UF.GetFrame is a plain UF.frames lookup, so the registry is read directly.
local function ArenaFrame(index)
    local frames = MSUF.UF.frames
    return (frames and frames["arena" .. index]) or _G["MSUF_arena" .. index]
end

local function MatchState()
    local getState = C_PvP and C_PvP.GetActiveMatchState
    if type(getState) ~= "function" then return nil end
    return getState()
end

local function MatchEngaged()
    local states = Enum and Enum.PvPMatchState
    local engaged = states and states.Engaged
    if engaged ~= nil and MatchState() == engaged then return true end
    return HAS_PVP_MATCH_STATE_CHANGED ~= true and classicMatchEngaged == true
end

local function MatchPreparing()
    local considered = C_PvP and C_PvP.IsMatchConsideredArena
    if type(considered) == "function" then
        if considered() ~= true then return false end

        -- Retail 12.1 reports the room/countdown as Waiting or StartUp. Neither
        -- state satisfies IsMatchActive/IsMatchEngaged, so using the live-match
        -- gate here suppresses every unitless preparation frame.
        local state = MatchState()
        local states = Enum and Enum.PvPMatchState
        local waiting = states and states.Waiting or 1
        local startUp = states and states.StartUp or 2
        return state == waiting or state == startUp
    end

    -- Classic has the arena/prep events and opponent-spec APIs, but no
    -- PVP_MATCH_STATE_CHANGED or C_PvP match-state API. The prep event arms
    -- this path; the first opponent update performs the engaged hand-off.
    local activeArena = IsActiveBattlefieldArena
    return HAS_PVP_MATCH_STATE_CHANGED ~= true
        and type(activeArena) == "function" and activeArena() == true
        and classicMatchEngaged ~= true
end

local function InArenaMatch()
    local considered = C_PvP and C_PvP.IsMatchConsideredArena
    if type(considered) == "function" then
        if considered() ~= true then return false end
        local active = C_PvP and C_PvP.IsMatchActive
        local complete = C_PvP and C_PvP.IsMatchComplete
        return (type(active) == "function" and active() == true)
            or (type(complete) == "function" and complete() == true)
            or MatchEngaged()
    end
    local activeArena = IsActiveBattlefieldArena
    return HAS_PVP_MATCH_STATE_CHANGED ~= true
        and type(activeArena) == "function" and activeArena() == true
end

------------------------------------------------------------------------
-- 1) Prep-room opponent display
------------------------------------------------------------------------

local prepActive = false

local function SyncPrepVisibility(opponentCount)
    opponentCount = math.floor(tonumber(opponentCount) or 0)
    if opponentCount < 0 then opponentCount = 0 end
    if opponentCount > MAX_ARENA then opponentCount = MAX_ARENA end
    local active = opponentCount > 0
    local PublicGlobals = MSUF.PublicGlobals
    local previousCount = tonumber(PublicGlobals.MSUF_ArenaPrepVisibilityCount) or 0
    if (PublicGlobals.MSUF_ArenaPrepVisibilityActive == true) == active
        and previousCount == opponentCount then
        return false
    end

    -- arena1..N (N = MSUF.Client.MaxArenaOpponents: 3 on Mainline, 5 on
    -- TBC/Mists) do not exist during preparation. Their ordinary
    -- RegisterUnitWatch owner therefore keeps the protected buttons hidden and
    -- wins over a direct frame:Show(). Hand visibility to LoadConditions for
    -- this out-of-combat phase; it installs the existing secure
    -- "[nocombat] show" driver and restores RegisterUnitWatch when prep ends.
    ExportPublic("MSUF_ArenaPrepVisibilityActive", active and true or nil)
    ExportPublic("MSUF_ArenaPrepVisibilityCount", active and opponentCount or nil)
    local uf = MSUF.UF
    if uf and type(uf.RefreshVisibilityDrivers) == "function" then
        uf.RefreshVisibilityDrivers("arena")
    end
    return true
end

local function OpponentSpecInfo(index)
    local getSpec = GetArenaOpponentSpec
    if type(getSpec) ~= "function" then return nil end
    local specID, gender = getSpec(index)
    local issecret = issecretvalue
    if issecret and (issecret(specID) == true or issecret(gender) == true) then return nil end
    if not specID or specID <= 0 then return nil end
    local getInfo = GetSpecializationInfoByID
    if type(getInfo) ~= "function" then return nil end
    local _, specName, _, icon, role, classToken, className = getInfo(specID, gender)
    return specName, icon, role, classToken, className
end

local function ClassColor(classToken)
    local getColor = C_ClassColor and C_ClassColor.GetClassColor
    if type(getColor) == "function" and classToken then
        local color = getColor(classToken)
        if color and color.r then return color.r, color.g, color.b end
    end
    return 0.85, 0.10, 0.10
end

local function SetPrepBar(bar, r, g, b)
    if not bar then return end
    if bar.SetMinMaxValues then bar:SetMinMaxValues(0, 1) end
    if bar.SetValue then bar:SetValue(1) end
    if bar.SetStatusBarColor then
        bar:SetStatusBarColor(r, g, b, 1)
        bar._msufR, bar._msufG, bar._msufB, bar._msufA = nil, nil, nil, nil
        bar._msufStatusR, bar._msufStatusG, bar._msufStatusB, bar._msufStatusA = nil, nil, nil, nil
    end
    if bar.Show then bar:Show() end
    local fill = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    if fill and fill.SetAlpha then
        fill:SetAlpha(1)
        fill._msufAlphaHealth = nil
        fill._msufAlphaStatusTexture = nil
    end
end

local function SetPrepNameClassColor(frame, r, g, b)
    local spec = frame and frame.MSUFSpec
    local textSpec = spec and spec.text
    if not (textSpec and textSpec.nameClassColor == true) then return end

    -- A prep opponent has no live unit identity, so the normal name-color
    -- resolver cannot read UnitClass and falls back to its blue unknown color.
    -- We already own a plain class token from GetArenaOpponentSpec; feed its
    -- resolved RGB through the same cached text setter used by live frames.
    local fallback = spec and spec.textColor
    local alpha = fallback and fallback.a or 1
    local text = MSUF.UFText
    if text and type(text.SetNameTextColor) == "function" then
        text.SetNameTextColor(frame, r, g, b, alpha)
        return
    end
    if frame.nameText and frame.nameText.SetTextColor then
        frame.nameText:SetTextColor(r, g, b, alpha)
    end
    if frame._msufNameDotsFS and frame._msufNameDotsFS.SetTextColor then
        frame._msufNameDotsFS:SetTextColor(r, g, b, alpha)
    end
    frame._msufNameTextR, frame._msufNameTextG = r, g
    frame._msufNameTextB, frame._msufNameTextA = b, alpha
end

local function SeedPrepFrameState(frame, classToken, className)
    frame._msufArenaPrepForced = true
    local state = frame._msufUnitState
    if type(state) ~= "table" then return end
    state.exists = true
    state.existsKnown = true
    state.dead = false
    state.connected = true
    state.connectedKnown = true
    state.identityIsPlayerRead = true
    state.isPlayer = true
    state.isPlayerKnown = true
    state.identityClassRead = classToken ~= nil
    state.className = className or classToken
    state.classToken = classToken
end

local function ApplyPrepFrame(frame, index)
    local util = UnitFrameUtil
    local updateDisplay = util and util.UpdateArenaOpponentSpecDisplay
    if type(updateDisplay) == "function" then
        -- The delegate owns all secret spec/class decisions. Its hasSpec
        -- return can be secret, so only the plain roster count controls
        -- visibility and no class identity is cached on the frame.
        SeedPrepFrameState(frame)
        frame:Show()
        if frame.SetAlpha then frame:SetAlpha(1) end
        local bar = frame.hpBar or frame.Health
        SetPrepBar(bar, 1, 1, 1)
        local elements = frame._msufArenaPrepElements
        if not elements then
            elements = {}
            frame._msufArenaPrepElements = elements
        end
        elements.specNameText = frame.nameText
        elements.barTexture = bar and bar.GetStatusBarTexture and bar:GetStatusBarTexture() or nil
        updateDisplay(elements, index)
        if frame.nameText then
            local updateName = util.UpdateArenaOpponentSpecDisplayName
            if type(updateName) == "function" then
                updateName(frame.nameText, index)
            end
            frame.nameText:Show()
        end
        local fallback = frame.MSUFSpec and frame.MSUFSpec.textColor
        SetPrepNameClassColor(frame, fallback and fallback.r or 1,
            fallback and fallback.g or 1, fallback and fallback.b or 1)
        return true
    end

    local specName, _, _, classToken, className = OpponentSpecInfo(index)
    if not specName then return false end
    SeedPrepFrameState(frame, classToken, className)
    frame:Show()
    if frame.SetAlpha then frame:SetAlpha(1) end
    if frame.nameText then
        frame.nameText:SetText(specName .. (className and (" - " .. className) or ""))
        frame.nameText:Show()
    end
    local r, g, b = ClassColor(classToken)
    SetPrepNameClassColor(frame, r, g, b)
    SetPrepBar(frame.hpBar or frame.Health, r, g, b)
    return true
end

-- Prep shows the spec even in a switched-off name, and the disabled name element
-- never hides it again. The font string is not protected, so this may run in combat.
local function HideDisabledPrepName(frame)
    local name, spec = frame.nameText, frame.MSUFSpec
    if name and spec and spec.showName == false then
        name:Hide()
        name._msufShown = false
    end
end

local function ClearPrepFrame(frame)
    if not frame or frame._msufArenaPrepForced ~= true then return false end
    frame._msufArenaPrepForced = nil
    frame._msufUnitState = nil
    -- Prep painted past the name and health write caches: drop them so a
    -- rematch against the same opponent repaints.
    frame._msufNameTextUnit = nil
    frame._msufLastNameRaw, frame._msufLastNameText, frame._msufLastNameShortenStamp = nil, nil, nil
    local name = frame.nameText
    if name then name._aText, name._aTextPlain = nil, nil end
    HideDisabledPrepName(frame)
    local bar = frame.hpBar or frame.Health
    if bar then
        bar._msufMinMax, bar._msufHealthMaxReady = nil, nil
        bar._msufHealthMax, bar._msufHealthMaxUnit = nil, nil
        bar._msufHealthValue, bar._msufHealthValueUnit = nil, nil
        bar._msufHealthPercentValue, bar._msufHealthPercentUnit = nil, nil
    end
    frame._msufAlphaLastFrame = nil
    frame._msufAlphaLastHP = nil
    frame._msufAlphaLastFG = nil
    return true
end

local function LiveUnitExists(unit)
    local secrets = MSUF.Secrets
    if secrets and type(secrets.UnitExistsPlain) == "function" then
        return secrets.UnitExistsPlain(unit) == true
    end
    local exists = UnitExists and UnitExists(unit)
    if issecretvalue and issecretvalue(exists) == true then return true end
    return exists == true
end

local function AnyLiveArenaUnit()
    for index = 1, MAX_ARENA do
        if LiveUnitExists("arena" .. index) then return true end
    end
    return false
end

local function SyncPrepDisplay(event)
    local numSpecs = tonumber(GetNumArenaOpponentSpecs and GetNumArenaOpponentSpecs()) or 0
    numSpecs = math.max(0, math.min(MAX_ARENA, math.floor(numSpecs)))
    local wantPrep = ArenaEnabled()
        and MatchPreparing()
        and numSpecs > 0
    local prepCount = wantPrep and numSpecs or 0

    -- The prep room is out of combat by definition; never touch protected
    -- frame visibility once combat lockdown is up. A match that starts in
    -- combat still takes the spec out of a switched-off name at once.
    if InCombat(event) then
        for index = 1, MAX_ARENA do
            local frame = ArenaFrame(index)
            if frame and frame._msufArenaPrepForced == true
                and (index > prepCount or LiveUnitExists("arena" .. index)) then
                HideDisabledPrepName(frame)
            end
        end
        return
    end

    -- Swap visibility ownership before writing the synthetic opponent data.
    -- Otherwise RegisterUnitWatch can immediately hide these unitless frames.
    local changed = SyncPrepVisibility(prepCount)
    for index = 1, MAX_ARENA do
        local frame = ArenaFrame(index)
        if frame then
            if index <= prepCount and not LiveUnitExists("arena" .. index) then
                changed = ApplyPrepFrame(frame, index) or changed
            else
                if ClearPrepFrame(frame) then
                    changed = true
                    -- Hand visibility back to the secure unit watch: without a
                    -- live unit the watch hides the frame on its own; with one
                    -- it repaints from real data via the identity lane.
                    if not LiveUnitExists("arena" .. index) and frame.Hide then
                        frame:Hide()
                    elseif frame.ForceUpdate then
                        frame:ForceUpdate("MSUF_ARENA_PREP_END")
                    end
                end
            end
        end
    end
    prepActive = wantPrep
    return changed
end

------------------------------------------------------------------------
-- 2) Stealthed-opponent placeholders (insecure overlays)
------------------------------------------------------------------------

local stealthOverlays = {}
local unseenSlots = {}

local function EnsureStealthOverlay(index)
    local overlay = stealthOverlays[index]
    if overlay then return overlay end
    local frame = ArenaFrame(index)
    if not frame then return nil end

    overlay = ExportPublic("MSUF_ArenaStealthOverlay" .. index, PixelLayoutRegion(CreateFrame("Frame", nil, UIParent)))
    overlay:SetFrameStrata("MEDIUM")
    overlay:Hide()

    overlay.bg = PixelLayoutRegion(overlay:CreateTexture(nil, "BACKGROUND"))
    overlay.bg:SetAllPoints(overlay)
    overlay.bg:SetColorTexture(0, 0, 0, 0.55)

    overlay.icon = PixelLayoutRegion(overlay:CreateTexture(nil, "ARTWORK"))
    overlay.icon:SetSize(18, 18)
    overlay.icon:SetPoint("LEFT", overlay, "LEFT", 4, 0)
    overlay.icon:SetTexture("Interface\\ICONS\\Ability_Stealth")

    overlay.text = PixelLayoutRegion(overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
    overlay.text:SetPoint("LEFT", overlay.icon, "RIGHT", 6, 0)
    overlay.text:SetText(ARENA_UNIT_STEALTHED or "Stealthed")

    stealthOverlays[index] = overlay
    return overlay
end

local function PositionStealthOverlay(overlay, index)
    local frame = ArenaFrame(index)
    if not frame then return false end
    overlay:ClearAllPoints()
    -- Anchoring an insecure overlay to a secure frame is safe; only the
    -- overlay is manipulated from Lua and it never intercepts mouse input.
    overlay:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    overlay:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    return true
end

local function SyncStealthOverlays()
    local engaged = MatchEngaged()
    for index = 1, MAX_ARENA do
        local overlay = stealthOverlays[index]
        local wanted = ArenaEnabled()
            and engaged
            and unseenSlots[index] == true
            and not LiveUnitExists("arena" .. index)
        if wanted then
            overlay = EnsureStealthOverlay(index)
            if overlay and PositionStealthOverlay(overlay, index) then
                overlay:Show()
            end
        elseif overlay then
            overlay:Hide()
        end
    end
end

------------------------------------------------------------------------
-- Event wiring (EventBus)
------------------------------------------------------------------------

local function HandleArenaMatchEvent(event, arg1, arg2)
    if event == "ARENA_PREP_OPPONENT_SPECIALIZATIONS" then
        if HAS_PVP_MATCH_STATE_CHANGED ~= true then classicMatchEngaged = false end
        SyncPrepDisplay()
        return
    end
    if event == "PVP_MATCH_STATE_CHANGED" then
        SyncPrepDisplay()
        SyncStealthOverlays()
        return
    end
    if event == "ARENA_OPPONENT_UPDATE" then
        local unit, reason = arg1, arg2
        local issecret = issecretvalue
        if type(unit) == "string" and (not issecret or issecret(unit) ~= true) then
            local index = tonumber(unit:match("^arena(%d+)$"))
            if index then
                local plainReason = (not issecret or issecret(reason) ~= true) and reason or nil
                unseenSlots[index] = (plainReason == "unseen") or nil
                if HAS_PVP_MATCH_STATE_CHANGED ~= true then
                    if plainReason == "seen" or plainReason == "unseen" or plainReason == "destroyed" then
                        classicMatchEngaged = true
                    elseif plainReason == "cleared" then
                        local activeArena = IsActiveBattlefieldArena
                        if type(activeArena) ~= "function" or activeArena() ~= true then
                            classicMatchEngaged = false
                        end
                    end
                end
            end
        end
        if prepActive then SyncPrepDisplay() end
        SyncStealthOverlays()
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        if HAS_PVP_MATCH_STATE_CHANGED ~= true then
            classicMatchEngaged = AnyLiveArenaUnit()
        end
        for index = 1, MAX_ARENA do
            unseenSlots[index] = nil
        end
        SyncPrepDisplay()
        SyncStealthOverlays()
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        -- Combat blocked a pending prep hand-off (round transition edge).
        SyncPrepDisplay(event)
        return
    end
end

local function WireEvents()
    local register = Require("MSUF_EventBus_Register", FILE)
    register("ARENA_PREP_OPPONENT_SPECIALIZATIONS", "MSUF_ARENA_MATCH_PREP", HandleArenaMatchEvent)
    if HAS_PVP_MATCH_STATE_CHANGED then
        register("PVP_MATCH_STATE_CHANGED", "MSUF_ARENA_MATCH_STATE", HandleArenaMatchEvent)
    end
    register("ARENA_OPPONENT_UPDATE", "MSUF_ARENA_MATCH_OPPONENT", HandleArenaMatchEvent)
    register("PLAYER_ENTERING_WORLD", "MSUF_ARENA_MATCH_WORLD", HandleArenaMatchEvent)
    register("PLAYER_REGEN_ENABLED", "MSUF_ARENA_MATCH_REGEN", HandleArenaMatchEvent)
end

local function StopArenaMatch()
    if MSUF.EventBus and MSUF.EventBus.UnregisterAll then
        MSUF.EventBus:UnregisterAll("MSUF_ARENA_MATCH_")
    end
    prepActive = false
    classicMatchEngaged = false
    SyncPrepVisibility(0)
    local inCombat = InCombat()
    for index = 1, MAX_ARENA do
        unseenSlots[index] = nil
        local frame = ArenaFrame(index)
        if frame then
            ClearPrepFrame(frame)
            if not inCombat and frame.Hide then frame:Hide() end
        end
        local overlay = stealthOverlays[index]
        if overlay and overlay.Hide then overlay:Hide() end
    end
end

-- Defensive: Client.UnsupportedUnits marks arena absent on Classic Era, whose
-- TOC still loads this module. The helpers stay exported, but no arena event
-- is subscribed there.
local client = MSUF.Client
if client.SupportsUnit("arena1") ~= false then
    WireEvents()
    if MSUF.Lifecycle and MSUF.Lifecycle.OnSystemStop then
        MSUF.Lifecycle.OnSystemStop("unitframes", StopArenaMatch)
    end
end

ExportPublic("MSUF_ArenaMatch_SyncPrepDisplay", SyncPrepDisplay)
ExportPublic("MSUF_ArenaMatch_SyncStealthOverlays", SyncStealthOverlays)
