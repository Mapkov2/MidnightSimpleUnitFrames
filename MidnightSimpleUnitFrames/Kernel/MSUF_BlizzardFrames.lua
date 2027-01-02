local _, MSUF = ...

MSUF = MSUF or _G.MSUF_NS or {}

MSUF.UF = MSUF.UF or {}
local UF = MSUF.UF

-- WoW Forever runs this Mainline file. The client fact is read once at load;
-- Initialize.lua has already placed this client.
local IS_FOREVER = MSUF.Client.IsForever == true
local IS_CLASSIC = MSUF.Client.IsClassic == true

-- Blizzard unitframe ownership bridge.
-- Hides or restores Blizzard unit/cast frames according to MSUF settings while respecting
-- combat lockdown. MSUF frame creation lives elsewhere; this file only manages Blizzard frame
-- visibility/parenting hooks and compatibility globals.
local type = type
local next = next
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local hooksecurefunc = hooksecurefunc
local UIParent = UIParent

local MAX_BOSS_FRAMES = _G.MAX_BOSS_FRAMES or 5
local hiddenParent
local hookedFrames = {}
local looseFrames = {}
local visibleFrames = {}
local pendingHide = {}
local watcher
local editModeCallbackOwner = {}
local editModeRegistered = false
local blizzardAuraHiddenParent
local buffAuraOriginalParent
local buffAuraSuppressedByMSUF = false
local buffAuraWasShown = true
local buffAuraShownHooked = false
local debuffAuraSuppressedByMSUF = false

local CASTBAR_KEYS = {
    player = "enablePlayerCastbar",
    target = "enableTargetCastbar",
    focus = "enableFocusCastbar",
    boss = "enableBossCastbar",
    arena = "enableArenaCastbar",
}

local UNIT_KEYS = {
    player = "player",
    pet = "pet",
    target = "target",
    targettarget = "targettarget",
    focus = "focus",
    focustarget = "focustarget",
    boss = "boss",
    arena = "arena",
}

local General = MSUF.PublicGlobals.MSUF_GetGeneralDB

local function UnitGroup(unit)
    if type(unit) == "string" and unit:match("^boss%d*$") then
        return "boss"
    end
    if type(unit) == "string" and unit:match("^arena%d*$") then
        return "arena"
    end
    if unit == "targetoftarget" or unit == "tot" then
        return "targettarget"
    end
    if unit == "focus_target" then
        return "focustarget"
    end
    return unit
end

--- Blizzard ownership is per unit: only an explicit useBlizzardFrame keeps the
--- native frame alive. Everything MSUF can own is suppressed by default.
local function ShouldHideBlizzardUnitFrame(unit)
    local key = UNIT_KEYS[UnitGroup(unit)]
    if not key then
        return true
    end
    local db = _G.MSUF_DB
    local conf = type(db) == "table" and type(db[key]) == "table" and db[key] or nil
    return not (conf and conf.useBlizzardFrame == true)
end

-- MSUF frame creation is intentionally independent from Blizzard ownership.
-- The actual MSUF enabled state is applied by the unitframe factory spec.
local function ShouldUseMSUFUnitFrame()
    return true
end

local function ShouldUseBlizzardUnitFrame(unit)
    return not ShouldHideBlizzardUnitFrame(unit)
end

local function CastbarUnit(unit)
    if type(unit) == "string" and unit:match("^boss%d*$") then
        return "boss"
    end
    if type(unit) == "string" and unit:match("^arena%d*$") then
        return "arena"
    end
    return unit
end

local function CastbarBackend(unit)
    unit = CastbarUnit(unit)
    local fn = MSUF.Castbars.Backend and MSUF.Castbars.Backend.Resolve
    if type(fn) == "function" then
        return fn(unit, nil, MSUF.Castbars.Config.playerFrameDisabled)
    end
    local g = General()
    if not g then
        return "MSUF"
    end
    local key = CASTBAR_KEYS[unit]
    if not key then
        return nil
    end
    return (g[key] == false) and ((unit == "player") and "BLIZZARD" or "HIDE") or "MSUF"
end

local function ShouldUseMSUFCastbar(unit)
    return CastbarBackend(unit) == "MSUF"
end

local function ShouldUseBlizzardCastbar(unit)
    if CastbarUnit(unit) ~= "player" then
        return false
    end
    return CastbarBackend(unit) == "BLIZZARD"
end

local function ShouldHideCastbar(unit)
    return CastbarBackend(unit) == "HIDE"
end

local function HiddenParent()
    if hiddenParent then
        return hiddenParent
    end
    hiddenParent = CreateFrame("Frame", nil, UIParent)
    hiddenParent:SetAllPoints()
    hiddenParent:Hide()
    return hiddenParent
end

-- A second unitframe addon can own the same Blizzard frame and lock it to its
-- own hidden parent. Re-asserting ours would bounce the frame between both
-- SetParent hooks until the stack overflows, so any already-hidden parent is
-- accepted: the frame stays invisible, which is all this hook has to guarantee.
-- UIParent is excluded because that is exactly the restore this hook defends
-- against. Mirrors IsHiddenFrameParent in MSUF_UF_Group_Blizzard.lua.
local function IsHiddenFrameParent(parent)
    return parent
        and parent ~= UIParent
        and parent.IsShown
        and not parent:IsShown()
end

local function FlushLooseFrames()
    -- Regen can arrive under a new lockdown. Keep the queues and watcher armed.
    if InCombatLockdown and InCombatLockdown() then return false end
    for frame in next, pendingHide do
        pendingHide[frame] = nil
        if frame and (frame.HideBase or frame.Hide) then
            local hide = frame.HideBase or frame.Hide
            hide(frame)
        end
    end
    local parent = HiddenParent()
    for frame in next, looseFrames do
        looseFrames[frame] = nil
        if frame and frame.SetParent
            and not (frame.GetParent and IsHiddenFrameParent(frame:GetParent())) then
            frame:SetParent(parent)
        end
    end
    for frame in next, visibleFrames do
        visibleFrames[frame] = nil
        if frame and frame.SetParent then
            frame:SetParent(UIParent)
        end
    end
    if watcher then
        watcher:UnregisterEvent("PLAYER_REGEN_ENABLED")
    end
    return true
end

local function EnsureWatcher()
    if watcher then
        return watcher
    end
    watcher = CreateFrame("Frame")
    watcher:SetScript("OnEvent", FlushLooseFrames)
    return watcher
end

local function FlushEditModeLooseFrames()
    if editModeRegistered then
        editModeRegistered = false
        if EventRegistry and EventRegistry.UnregisterCallback then
            EventRegistry:UnregisterCallback("EditMode.Exit", editModeCallbackOwner)
        end
    end
    if not FlushLooseFrames() then
        EnsureWatcher():RegisterEvent("PLAYER_REGEN_ENABLED")
    end
end

local function ResetParent(frame, parent)
    local hidden = HiddenParent()
    if parent == hidden or IsHiddenFrameParent(parent) then
        return
    end
    if frame.GetParent and IsHiddenFrameParent(frame:GetParent()) then
        return
    end
    -- Defer re-parking while Edit Mode is open: Edit Mode's layout pass calls
    -- SetParent on managed containers, and synchronous re-parenting inside its
    -- post-hook runs Blizzard layout handlers under addon taint.
    if EditModeManagerFrame and EditModeManagerFrame.IsShown and EditModeManagerFrame:IsShown() == true then
        looseFrames[frame] = true
        if EventRegistry and EventRegistry.RegisterCallback and not editModeRegistered then
            editModeRegistered = true
            EventRegistry:RegisterCallback("EditMode.Exit", FlushEditModeLooseFrames, editModeCallbackOwner)
        end
        return
    end
    -- Blizzard code may restore parents after our initial hide. Protected
    -- frames are re-hidden after combat; unprotected frames can be moved now.
    if InCombatLockdown and InCombatLockdown() == true and frame.IsProtected and frame:IsProtected() == true then
        looseFrames[frame] = true
        EnsureWatcher():RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        frame:SetParent(hidden)
    end
end

local function Unregister(frame)
    if frame and frame.UnregisterAllEvents then
        frame:UnregisterAllEvents()
    end
end

--- Hiding a protected Blizzard frame while combat is active throws and taints
--- the caller, and MSUF reaches this file from combat-deferred profile applies
--- (State/MSUF_Profiles.lua). Queue the hide and replay it on regen instead of
--- swallowing it. Mirrors DeferHide in MSUF_UF_Group_Blizzard.lua.
local function DeferHide(frame)
    pendingHide[frame] = true
    -- A queued hide and a queued hand-back to Blizzard contradict each other;
    -- the newer request wins.
    visibleFrames[frame] = nil
    EnsureWatcher():RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function Hide(frame)
    local hide = frame and (frame.HideBase or frame.Hide)
    if not hide then
        return
    end
    if InCombatLockdown and InCombatLockdown() == true and frame.IsProtected and frame:IsProtected() == true then
        DeferHide(frame)
        return
    end
    pendingHide[frame] = nil
    hide(frame)
end

local function KeepBlizzardCastbar(frame)
    if not (frame and frame.SetParent) then
        return
    end
    -- An earlier pass may have queued a hide for this castbar. Handing it back
    -- to Blizzard revokes that request.
    pendingHide[frame] = nil
    if InCombatLockdown and InCombatLockdown() and frame.IsProtected and frame:IsProtected() then
        -- Player castbar can be intentionally handed back to Blizzard. Delay
        -- the parent restore if the castbar is protected during combat.
        visibleFrames[frame] = true
        EnsureWatcher():RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    frame:SetParent(UIParent)
end

local function HideBlizzardCastbar(frame)
    if not frame then
        return
    end
    Hide(frame)
end

local function ResolveFrame(frame)
    if type(frame) == "string" then
        return _G[frame]
    end
    return frame
end

local function HandleFrame(frame, doNotReparent, unit)
    frame = ResolveFrame(frame)
    if not frame then
        return
    end

    Unregister(frame)
    Hide(frame)

    if not doNotReparent and frame.SetParent then
        local parent = HiddenParent()
        if InCombatLockdown and InCombatLockdown() and frame.IsProtected and frame:IsProtected() then
            looseFrames[frame] = true
            EnsureWatcher():RegisterEvent("PLAYER_REGEN_ENABLED")
        else
            frame:SetParent(parent)
        end
        if not hookedFrames[frame] then
            -- Hook SetParent once so later Blizzard layout refreshes cannot
            -- silently pull hidden frames back onto UIParent.
            hooksecurefunc(frame, "SetParent", ResetParent)
            hookedFrames[frame] = true
        end
    end

    local health = frame.healthBar or frame.healthbar or frame.HealthBar or (frame.HealthBarsContainer and frame.HealthBarsContainer.healthBar)
    local power = frame.manabar or frame.ManaBar or frame.PowerBar
    local castbar = frame.castBar or frame.spellbar or frame.CastingBarFrame
    local altPower = frame.powerBarAlt or frame.PowerBarAlt
    local auraFrame = frame.BuffFrame or frame.AurasFrame
    local petFrame = frame.petFrame or frame.PetFrame
    local totFrame = frame.totFrame or frame.TargetFrameToT
    local ccFrame = frame.CcRemoverFrame
    local debuffFrame = frame.DebuffFrame
    local pingFrame = frame.pingIconFrame or frame.PingIconFrame
    local keepCastbar = unit and ShouldUseBlizzardCastbar(unit)

    Unregister(health)
    Unregister(power)
    Unregister(altPower)
    Unregister(auraFrame)
    Unregister(petFrame)
    Unregister(totFrame)
    Unregister(ccFrame)
    Unregister(debuffFrame)
    Unregister(pingFrame)
    Hide(health)
    Hide(power)
    Hide(altPower)
    Hide(auraFrame)
    Hide(petFrame)
    Hide(totFrame)
    Hide(ccFrame)
    Hide(debuffFrame)
    Hide(pingFrame)

    if keepCastbar then
        KeepBlizzardCastbar(castbar)
    else
        Unregister(castbar)
        HideBlizzardCastbar(castbar)
    end
end

--- The minimap-adjacent player BuffFrame and DebuffFrame are ordinary,
--- unprotected Blizzard Edit Mode frames on 12.1. Suppression is passive:
--- BuffFrame is parented below one permanently hidden frame, while the normal
--- Debuff AuraContainer is hidden without changing its hierarchy. Blizzard can
--- keep updating its own state without any MSUF hook, event, timer, or OnUpdate.
--- DebuffFrame's normal icons live below
--- AuraContainer while PrivateAuraAnchors are direct siblings. The container
--- itself must retain DebuffFrame as its parent because Blizzard's
--- AuraContainerMixin:UpdateGridLayout calls self:GetParent():UpdateSize().
local function BlizzardAuraHideSettings()
    local db = _G.MSUF_DB
    local auras = type(db) == "table" and type(db.auras3) == "table" and db.auras3 or nil
    local shared = type(auras) == "table" and type(auras.shared) == "table" and auras.shared or nil
    if not shared then return false, false end
    local legacy = shared.hideBlizzardAuraFrames == true
    return legacy or shared.hideBlizzardBuffFrame == true,
        legacy or shared.hideBlizzardDebuffFrame == true
end

local function EnsureBlizzardAuraHiddenParent()
    if blizzardAuraHiddenParent then return blizzardAuraHiddenParent end
    blizzardAuraHiddenParent = CreateFrame("Frame", nil, UIParent)
    blizzardAuraHiddenParent:Hide()
    return blizzardAuraHiddenParent
end

local function CanMutateBlizzardAuraFrame(frame)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return false end
    -- These frames are unprotected in Blizzard_BuffFrame on 12.1. If that ever
    -- changes, fail closed instead of adding a combat event or touching a
    -- protected frame. This keeps the feature at zero recurring MSUF CPU.
    if frame.IsProtected and frame:IsProtected() then return false end
    return true
end

--- WoW Forever's Gamepad UI offers the buff frame while it reports shown
--- (Blizzard_BuffFrame/BuffFrame.lua BaseAuraFrameMixin:SetGamepadFocus, the
--- radial "Buffs" segment in Blizzard_Gamepad/UI/Radials/GamepadRadial.lua,
--- the face-top button in Blizzard_GamepadActionBars/TargetActionBars/
--- ShortcutsActionBar.lua). Under the hidden parent it still reports shown,
--- so the pad took focus into an invisible buff list. On Forever the
--- suppressed frame is therefore also hidden, after the reparent: it is no
--- longer visible then, so Hide fires no OnHide and no Edit Mode or
--- SmartNavigation hook runs in MSUF's taint. Blizzard shows it again through
--- AuraFrameEditModeMixin:UpdateShownState (SetShown on PLAYER_IN_COMBAT_CHANGED
--- and in Edit Mode); this secure post-hook hides it again while MSUF owns it
--- and it sits below the hidden parent. DebuffFrame keeps its container-only
--- suppression: hiding the frame itself would also hide its private aura
--- anchors and fire OnHide on a visible frame.
local function KeepSuppressedBuffFrameHidden(frame, shown)
    if shown and buffAuraSuppressedByMSUF and frame:GetParent() == blizzardAuraHiddenParent then
        frame:Hide()
    end
end

local function HidePadBuffFrame(frame, owned)
    if not IS_FOREVER then return end
    if not owned then buffAuraWasShown = frame:IsShown() == true end
    if not buffAuraShownHooked then
        hooksecurefunc(frame, "SetShown", KeepSuppressedBuffFrameHidden)
        buffAuraShownHooked = true
    end
    if frame:IsShown() then frame:Hide() end
end

--- Shown again below the hidden parent (no OnShow there) when Blizzard's own
--- visibility rule wants it; ShouldBeShown only reads (BuffFrame.lua
--- AuraFrameEditModeMixin:ShouldBeShown).
local function ReleasePadBuffFrame(frame)
    if not IS_FOREVER then return end
    local wanted = buffAuraWasShown
    if frame.ShouldBeShown then wanted = frame:ShouldBeShown() == true end
    if wanted and not frame:IsShown() then frame:Show() end
end

local function SetPassiveBlizzardBuffSuppression(frame, suppress, originalParent, owned)
    if not CanMutateBlizzardAuraFrame(frame) then
        return originalParent, owned, nil
    end
    if not suppress and not owned then
        return originalParent, owned, nil
    end
    local hidden = EnsureBlizzardAuraHiddenParent()
    if suppress then
        if not owned then
            originalParent = frame:GetParent()
        end
        if frame:GetParent() ~= hidden then frame:SetParent(hidden) end
        HidePadBuffFrame(frame, owned)
        return originalParent, true, "hidden"
    end

    if owned then
        if frame:GetParent() == hidden then
            ReleasePadBuffFrame(frame)
            frame:SetParent(originalParent or UIParent)
        end
        return nil, false, "restored"
    end
    return originalParent, owned, nil
end

local function SetPassiveBlizzardDebuffSuppression(container, suppress, owned)
    if not CanMutateBlizzardAuraFrame(container) then return owned end
    local shown = container.IsShown and container:IsShown() == true
    if suppress then
        if shown then
            container:Hide()
            return true
        end
        return owned
    end
    if owned then
        container:Show()
        return false
    end
    return owned
end

local function ApplyBlizzardAuraVisibility()
    local hideBuffs, hideDebuffs = BlizzardAuraHideSettings()
    local buffFrame = _G.BuffFrame
    local debuffFrame = _G.DebuffFrame

    buffAuraOriginalParent, buffAuraSuppressedByMSUF = SetPassiveBlizzardBuffSuppression(
        buffFrame, hideBuffs, buffAuraOriginalParent, buffAuraSuppressedByMSUF)

    local debuffContainer = debuffFrame and debuffFrame.AuraContainer
    debuffAuraSuppressedByMSUF = SetPassiveBlizzardDebuffSuppression(
        debuffContainer, hideDebuffs, debuffAuraSuppressedByMSUF)
    return buffAuraSuppressedByMSUF, debuffAuraSuppressedByMSUF
end

local PLAYER_CHILD_BARS = {
    "AlternatePowerBar",
    "MonkStaggerBar",
    "EvokerEbonMightBar",
    "DemonHunterSoulFragmentsBar",
    "RuneFrame",
    "DruidComboPointBarFrame",
    "EssencePlayerFrame",
    "MageArcaneChargesFrame",
    "MonkHarmonyBarFrame",
    "PaladinPowerBarFrame",
    "RogueComboPointBarFrame",
    "WarlockPowerFrame",
}

local function SilencePlayerChildBars()
    -- Standalone Midnight alt-power bars and PlayerFrame-owned class resource
    -- frames keep self-registered OnEvent handlers firing even while
    -- PlayerFrame is parked under HiddenParent. Unregister events only (never
    -- reparent) to stop background CPU and prevent 12.1 AttachBarToUnitUI ->
    -- PlayerFrame_ToPlayerArt -> BuffFrame taint cascades.
    -- PlayerPowerBarAlt belongs to EncounterBar and TotemFrame is owned by
    -- MSUF_Feature_TotemPreview, so both are intentionally left untouched.
    for i = 1, #PLAYER_CHILD_BARS do
        Unregister(ResolveFrame(PLAYER_CHILD_BARS[i]))
    end
end

local RETAIL_CASTBAR_LAYOUT = MSUF.Client.IsRetail and not IS_FOREVER
local function NativePlayerCastbar()
    if not RETAIL_CASTBAR_LAYOUT then return end
    local bar = ResolveFrame("PlayerCastingBarFrame")
    if not (bar and bar.GetParent) then return end
    -- Profiles reach suppression before the bridge commits the new frame setting.
    local db = _G.MSUF_DB
    local disabled = db and db.player and db.player.enabled == false
    if MSUF.Castbars.Backend.Resolve("player", db and db.general, disabled) == "BLIZZARD" then return bar end
end

local watchedCastbar, reloadNotified
local function ApplyBlizzardPlayerFrame(event)
    if MSUF.Lifecycle.SystemOff("unitframes") then return end
    local hidePlayer = ShouldHideBlizzardUnitFrame("player")
    if hidePlayer and RETAIL_CASTBAR_LAYOUT and MSUF.Util.InCombat() then
        MSUF.EventBus:Register("PLAYER_REGEN_ENABLED", "MSUF_CASTBAR_PlayerLayout", ApplyBlizzardPlayerFrame, nil, true)
        return
    end
    local player = ResolveFrame("PlayerFrame")
    local bar = hidePlayer and NativePlayerCastbar() or nil
    if watchedCastbar ~= bar then
        watchedCastbar = bar
        if bar then
            MSUF.EventBus:Register("EDIT_MODE_LAYOUTS_UPDATED", "MSUF_CASTBAR_PlayerLayout", ApplyBlizzardPlayerFrame)
        else
            MSUF.EventBus:Unregister("EDIT_MODE_LAYOUTS_UPDATED", "MSUF_CASTBAR_PlayerLayout")
        end
    end
    if bar and player and bar:GetParent() == player then
        if hookedFrames[player] and not reloadNotified then
            reloadNotified = true
            MSUF.Chat("warn", "The locked Blizzard castbar needs the Blizzard player frame. Type /reload or unlock the castbar in Blizzard Edit Mode.")
        end
        return
    end
    reloadNotified = false
    if not hidePlayer or (event and hookedFrames[player]) then return end
    -- Both native layout branches set attachedToPlayerFrame, including false on detach.
    if bar and ((bar.IsInitialized and not bar:IsInitialized())
        or (bar.ApplySystemAnchor and bar.attachedToPlayerFrame == nil)) then return end
    local pet = not ShouldHideBlizzardUnitFrame("pet") and ResolveFrame("PetFrame")
    if pet and pet.IsInDefaultPosition then
        -- The default pet needs PlayerFrame even before summon. Only a custom layout detaches it.
        if pet:IsInDefaultPosition() then return end
        -- Before the first layout IsInDefaultPosition also returns false.
        if not pet:IsInitialized() then
            if not bar then
                MSUF.EventBus:Register("EDIT_MODE_LAYOUTS_UPDATED", "MSUF_PetFrameLayout", ApplyBlizzardPlayerFrame, nil, true)
            end
            return
        end
    end
    HandleFrame(player, nil, "player")
    if not IS_CLASSIC then SilencePlayerChildBars() end
end

if RETAIL_CASTBAR_LAYOUT then
    MSUF.Lifecycle.OnSystemStop("unitframes", function()
        MSUF.EventBus:Unregister("EDIT_MODE_LAYOUTS_UPDATED", "MSUF_CASTBAR_PlayerLayout")
        MSUF.EventBus:Unregister("PLAYER_REGEN_ENABLED", "MSUF_CASTBAR_PlayerLayout")
    end)
end

local function DisableBlizzardFrames()
    -- Unit Frames off this session: Blizzard keeps every frame MSUF would replace.
    if MSUF.Lifecycle.SystemOff("unitframes") then return end
    -- Provider changes may reconcile the host only after the factory takes ownership.
    if RETAIL_CASTBAR_LAYOUT then UF.ApplyBlizzardPlayerFrame = ApplyBlizzardPlayerFrame end
    ApplyBlizzardPlayerFrame()
    if ShouldHideBlizzardUnitFrame("pet") then HandleFrame("PetFrame", nil, "pet") end

    -- Blizzard Target-of-Target and Focus-Target are children of their parent
    -- frames. Keeping either child therefore also keeps its Blizzard parent.
    -- A parent can still be kept while its child is suppressed independently.
    local hideTarget = ShouldHideBlizzardUnitFrame("target")
    local hideTargetTarget = ShouldHideBlizzardUnitFrame("targettarget")
    if hideTargetTarget then
        HandleFrame(_G.TargetFrameToT or (_G.TargetFrame and _G.TargetFrame.totFrame), nil, "targettarget")
    end
    if hideTarget and hideTargetTarget then
        HandleFrame(_G.TargetFrame, nil, "target")
        --- Classic and Forever use ComboFrame for target-owned combo points.
        --- It must follow the replaced target even when parented to UIParent.
        --- Since 1.60.1.70009 it is a TargetFrame child (earlier builds put it
        --- on UIParent, where it floated at the hidden target frame's spot), so
        --- hiding TargetFrame hides it too; handling it as well unregisters its
        --- events, so it stops updating a display nobody sees. It follows
        --- TargetFrame ownership with the same hidden parent and SetParent
        --- hook; HandleFrame defers Hide/SetParent to regen if the frame ever
        --- reports protected in combat. Restore is /reload-only, as for
        --- TargetFrame.
        if IS_FOREVER or IS_CLASSIC then
            HandleFrame(_G.ComboFrame, nil, "target")
        end
    end

    local hideFocus = ShouldHideBlizzardUnitFrame("focus")
    local hideFocusTarget = ShouldHideBlizzardUnitFrame("focustarget")
    if hideFocusTarget then
        HandleFrame(_G.FocusFrameToT or (_G.FocusFrame and _G.FocusFrame.totFrame), nil, "focustarget")
    end
    if hideFocus and hideFocusTarget then
        HandleFrame(_G.FocusFrame, nil, "focus")
    end

    if ShouldHideBlizzardUnitFrame("boss") then
        HandleFrame(_G.BossTargetFrameContainer, nil, "boss")
        for i = 1, MAX_BOSS_FRAMES do
            HandleFrame(_G["Boss" .. i .. "TargetFrame"], true, "boss")
        end
        --- Retail 12.2 shows the CompactUnitFrame BossFrameContainer unless the
        --- useLegacyBossFrames CVar selects the frames above
        --- (Blizzard_UnitFrame/Mainline/BossFrame/BossFrame.lua). Dropping its
        --- only events (INSTANCE_ENCOUNTER_ENGAGE_UNIT, PLAYER_ENTERING_WORLD)
        --- stops it building hidden per-boss frames, as for the legacy
        --- container above. Absent before 12.2.
        HandleFrame("BossFrameContainer", nil, "boss")
    end

    --- CompactArenaFrame is a secure CompactUnitFrame system parented to
    --- UIParent (never to CompactRaidFrameContainer), so the group adapter's
    --- container hide cannot reach it. Suppress it with the hidden-parent +
    --- SetParent-hook technique only: its RefreshMembers/UpdateShownState
    --- re-show loop uses SetShown, which cannot undo a hidden parent. Do NOT
    --- unregister events or touch its secure member unit buttons - the same
    --- taint policy the Compact party/raid adapter documents. Restore is
    --- /reload-only, matching every other Compact-frame ownership decision.
    if ShouldHideBlizzardUnitFrame("arena") then
        local arenaFrame = _G.CompactArenaFrame
        if arenaFrame and arenaFrame.SetParent then
            Hide(arenaFrame)
            if InCombatLockdown and InCombatLockdown() and arenaFrame.IsProtected and arenaFrame:IsProtected() then
                looseFrames[arenaFrame] = true
                EnsureWatcher():RegisterEvent("PLAYER_REGEN_ENABLED")
            else
                arenaFrame:SetParent(HiddenParent())
            end
            if not hookedFrames[arenaFrame] then
                hooksecurefunc(arenaFrame, "SetParent", ResetParent)
                hookedFrames[arenaFrame] = true
            end
        end

        -- Blizzard_Deprecated_ArenaUI shows this separate root only in battlegrounds.
        -- Its right-side layout attaches on OnShow. A hidden parent prevents that
        -- even when the flag changes hands, without touching the arenaN buttons.
        local carriers = MSUF.Client.IsRetail and not IS_FOREVER and _G.ArenaEnemyFramesContainer
        if carriers and carriers.SetParent then ResetParent(carriers) end
    end

    --- Flavor-owned suppression passes (for example the Classic legacy arena
    --- frames in Game/Classic/BlizzardFrames.lua). Each pass receives the
    --- shared HandleFrame and ShouldHideBlizzardUnitFrame helpers, so combat
    --- deferral and reparent hooks stay in this file. Mainline registers none.
    local passes = MSUF.BlizzardFrameSuppressionPasses
    if type(passes) == "table" then
        for i = 1, #passes do
            passes[i](HandleFrame, ShouldHideBlizzardUnitFrame)
        end
    end

    ApplyBlizzardAuraVisibility()
end

local function SafeDisableMouse(frame)
    if frame and frame.EnableMouse and not (frame.IsForbidden and frame:IsForbidden()) then
        frame:EnableMouse(false)
    end
end

local function ClaimBlizzardCastbarOwnership(tag, unit)
    unit = CastbarUnit(unit or "player")
    if tag == nil then
        tag = "MSUF_Unknown"
    end
    if not ShouldUseMSUFCastbar(unit) then
        UF.blizzardCastbarOwner = ShouldUseBlizzardCastbar(unit) and "Blizzard" or "Hidden"
        return false
    end
    local cur = UF.blizzardCastbarOwner
    if cur and cur ~= tag then
        return false
    end
    UF.blizzardCastbarOwner = tag
    return true
end

local function GetBlizzardCastbarOwner()
    return UF.blizzardCastbarOwner
end

UF.DisableBlizzardFrames = DisableBlizzardFrames
UF.ApplyBlizzardAuraVisibility = ApplyBlizzardAuraVisibility
UF.ShouldUseMSUFUnitFrame = ShouldUseMSUFUnitFrame
UF.ShouldHideBlizzardUnitFrame = ShouldHideBlizzardUnitFrame
UF.ShouldUseMSUFCastbar = ShouldUseMSUFCastbar
UF.ShouldUseBlizzardCastbar = ShouldUseBlizzardCastbar
UF.ShouldHideCastbar = ShouldHideCastbar
UF.ShouldUseBlizzardUnitFrame = ShouldUseBlizzardUnitFrame
UF.SafeDisableMouse = SafeDisableMouse
UF.ClaimBlizzardCastbarOwnership = ClaimBlizzardCastbarOwnership
UF.GetBlizzardCastbarOwner = GetBlizzardCastbarOwner

-- Blizzard_BuffFrame is a non-LoD Blizzard addon on 12.1, so its frames exist
-- before MSUF loads, but the saved choice does not: SavedVariables arrive after
-- every file has run. DisableBlizzardFrames applies it at the first spawn and on
-- every profile apply; toggle changes call ApplyBlizzardAuraVisibility directly.
-- There is deliberately no late-load watcher or polling.
