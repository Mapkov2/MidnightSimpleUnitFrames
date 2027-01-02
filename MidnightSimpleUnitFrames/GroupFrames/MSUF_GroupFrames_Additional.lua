--- GroupFrames/MSUF_GroupFrames_Additional.lua
--- Extra blocks of a group scope: the party members' targets, group pets,
--- allied boss units and healer mana bars. The first three are small secure
--- buttons outside the group headers; the mana bars are plain rows. With
--- "Attach to member frames", ApplyAttached creates each target as a child
--- of its party member button outside combat.
---
--- Protected writes (attributes, unit watches, state drivers, points and the
--- visibility of secure buttons and their holders) only happen out of combat; a
--- request in combat is kept and replayed at PLAYER_REGEN_ENABLED. The mana rows
--- are not protected and follow the roster in combat too.
---
--- Health is painted on two paths: the value path writes the bar values (and the
--- colour only where it follows the value, or when the bar empties or refills);
--- the identity path also writes the name, colours and background, for unit,
--- name, connection and target changes. Compound tokens such as party1target
--- raise no unit events, so their values come from a 0.2 s ticker: the block's
--- while it is shown, or the attached bars' own while one of them shows.
local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "GroupFrames")
local GF = MSUF.GF
local Appearance = MSUF.UF.Appearance
local A3 = MSUF.MSUF_Auras3
local classicAuras = MSUF.Client.IsClassic
local Client = MSUF.Client
local InCombat = MSUF.Util.InCombat
local floor, min, max = math.floor, math.min, math.max
local UnitHealth, UnitHealthMax, UnitPower, UnitPowerMax = UnitHealth, UnitHealthMax, UnitPower, UnitPowerMax
-- Names read like the engine frames' (UnitFrames/Engine/Elements/MSUF_UF_Text_Runtime.lua):
-- WoW Forever character names and nickname providers apply here too.
local ReadDisplayName = MSUF.UFText.ReadDisplayName
local NameTextColor = MSUF.UFText.NameTextColor
-- Retain each block's font size and color. The group spec supplies its face,
-- outline, rendering and shadow, through the same cached writer as member text.
local SetTextFont = MSUF.UFText.SetFont
local ResolveTextureKey = MSUF.UF.Shared.ResolveStatusbarTextureKey
local issecretvalue = issecretvalue or MSUF.Util.NoSecret
local Public = MSUF.Public
local holders, targetButtons, bossButtons, manaRows = {}, {}, {}, {}
local previewPools = setmetatable({}, {__mode = "k"})
local shapedBars = setmetatable({}, {__mode = "k"})
local screenPreviews, previewRequests = {}, {}
local pending, activeKind, refreshQueued = false, nil, false
local rosterRefreshQueued = false
local styleSerial = 1
local SystemOff = MSUF.Lifecycle.SystemOff
local events = MSUF.Lifecycle.OwnSystemFrame("groupframes", CreateFrame("Frame"))
local UNIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_CONNECTION" }
local BLOCKS = { "pets", "targets", "friendlyBoss", "healerMana" }
GF.ADDITIONAL_BLOCKS = BLOCKS
-- Each block starts at its own spot (centre offset from the screen centre), so
-- two enabled blocks never begin stacked on each other.
local DEFAULT_X = { targets = -250, pets = -250, friendlyBoss = 250, healerMana = 250 }
local DEFAULT_Y = { targets = 150, pets = -150, friendlyBoss = 150, healerMana = -150 }
GF.ADDITIONAL_DEFAULT_X, GF.ADDITIONAL_DEFAULT_Y = DEFAULT_X, DEFAULT_Y
local TARGET_TICK = 0.2
-- Allied boss frames need boss unit tokens, which Classic Era and TBC lack.
local BOSS_UNITS = Client.SupportsUnit("boss1") == true
GF.ADDITIONAL_HAS_BOSS_UNITS = BOSS_UNITS
local PARTY_UNITS, PARTY_TARGETS, BOSS_TOKENS, BOSS_DRIVERS = {}, {}, {}, {}
for i = 1, 4 do PARTY_UNITS[i], PARTY_TARGETS[i] = "party" .. i, "party" .. i .. "target" end
for i = 1, 5 do
    BOSS_TOKENS[i] = "boss" .. i
    BOSS_DRIVERS[i] = "[@boss" .. i .. ",help,exists] show; hide"
end

local function Number(conf, key, fallback, low, high)
    return max(low, min(high, tonumber(conf[key]) or fallback))
end
local function CacheColorUnit(button)
    local unit = button.unit
    local colorUnit = unit
    if button._msufAdditionalPrefix == "pets" and type(unit) == "string" and not issecretvalue(unit) then
        if unit == "pet" then colorUnit = "player"
        else colorUnit = unit:gsub("^raidpet(%d+)$", "raid%1"):gsub("^partypet(%d+)$", "party%1") end
    end
    button._msufAdditionalColorUnit = colorUnit
end

local EMPTY_TABLE = {}

-- An allied boss sample has no unit to ask, so it reads the options NameTextColor follows for a friendly NPC.
local function BossSampleNameColor(kind, class, text, common)
    local custom = text.nameColor or text.nameNpcTint
    if custom then return custom.r, custom.g, custom.b end
    if class and text.nameNpcClassColor then return common.ClassColorForToken(class) end
    if text.nameNpcColor then return common.NPCColor("friendly") end
    return GF.ResolveFontColor(kind)
end

-- Status only: the class comes from the owner, so the pet's own identity is not read.
local PET_STATUS = { health = { mode = "unified" } }

-- A pet wears its owner's class, but only its own life and connection gray it. False: it is gone, paint its status.
local function PaintOwnerClass(button, common, unit, owner, hp, event)
    local state = common.RefreshUnitState(button, unit, PET_STATUS, event, hp)
    if not state.exists or not state.connected or state.dead then return false end
    local bar = button.Health
    local r, g, b, native = common.DispatchClassColor(button, owner, true)
    if native then
        -- A hidden class: only the client may read its colour, so nothing is compared or cached.
        local color = C_ClassColor and C_ClassColor.GetClassColor(r)
        if color then
            common.SetFillColor(bar, color:GetRGB())
            bar._msufStatusR = nil
            return true
        end
        r, g, b = common.ClassColor(nil)
    end
    common.ApplyStatusColor(bar, r, g, b)
    return true
end

local function PaintColors(button, kind, prefix, class, pct, unit, hp, maxHP, event, skipNameColor)
    local spec = GF.GetCompiledSpec and GF.GetCompiledSpec(kind)
    local common = MSUF.UFBarTextCommon
    if button.MSUFSpec ~= spec then button._msufHealthGradientCurve, button._msufHealthGradientChannels = nil, nil end
    button.MSUFSpec = spec
    local health = spec and spec.health or EMPTY_TABLE
    local colorUnit = button._msufAdditionalColorUnit or unit
    local r, g, b = .18, .65, .38
    local custom = button._msufCustomR ~= nil
    if prefix == "healerMana" then r, g, b = .15, .35, .8
    elseif custom then r, g, b = button._msufCustomR, button._msufCustomG, button._msufCustomB
    elseif unit and common and common.ApplyHealthStatusColor then
        if prefix ~= "pets" or health.mode ~= "class" or not PaintOwnerClass(button, common, unit, colorUnit, hp, event) then
            common.ApplyHealthStatusColor(button.Health, button, unit, hp, maxHP, nil, event)
        end
        r, g, b = button.Health:GetStatusBarColor()
        if MSUF.Client.CanUseColor and not MSUF.Client.CanUseColor(r, g, b) then
            if health.mode == "gradient" and common.GradientColor then
                r, g, b = common.GradientColor(unit, nil, button, hp, maxHP, event)
            else
                r, g, b = .18, .65, .38
            end
        end
    elseif health.mode == "gradient" and common and common.PreviewHealthGradientColor then
        local sampleClass = prefix == "targets" and class or nil
        r, g, b = common.PreviewHealthGradientColor(health, pct or .7, health.gradientPreset, sampleClass)
    elseif health.mode == "unified" or health.mode == "custom" or health.mode == "dark" then
        r, g, b = health.r, health.g, health.b
    elseif prefix ~= "friendlyBoss" and class and common and common.ClassColorForToken then r, g, b = common.ClassColorForToken(class)
    elseif common and common.NPCColor then r, g, b = common.NPCColor("friendly") end
    if not unit or prefix == "healerMana" or custom then
        button.Health:SetStatusBarColor(r, g, b)
        -- This write bypasses ApplyStatusColor: its cached colour is gone from the bar.
        button.Health._msufStatusR = nil
    end
    if not rawget(button, "bg") then
        button.bg = PixelLayoutRegion(button.Health:CreateTexture(nil, "BACKGROUND"))
        button.bg:SetAllPoints()
    end
    local bg = health.background or EMPTY_TABLE
    local br, bgc, bb = bg.r or .04, bg.g or .04, bg.b or .04
    if health.backgroundColorMode == "match_health" or health.backgroundMatchHealth then br, bgc, bb = r, g, b
    elseif health.backgroundColorMode == "health_gradient" and common then
        if unit and common.GradientColor then br, bgc, bb = common.GradientColor(unit, nil, button, hp, maxHP, event)
        elseif common.PreviewHealthGradientColor then br, bgc, bb = common.PreviewHealthGradientColor(health, pct or .7) end
    elseif health.backgroundClassColor and common then
        if unit and common.ClassColor then br, bgc, bb = common.ClassColor(colorUnit)
        elseif common.ClassColorForToken then br, bgc, bb = common.ClassColorForToken(class) end
    end
    local texture = spec and spec.backgroundTexture
    if texture then
        if button.bg._msufBgTexture ~= texture then
            button.bg:SetTexture(texture)
            button.bg._msufBgTexture = texture
        end
        button.bg:SetVertexColor(br, bgc, bb, bg.a or .95)
    else button.bg:SetColorTexture(br, bgc, bb, bg.a or .95) end
    if not skipNameColor and prefix ~= "healerMana" then
        if unit and prefix ~= "pets" then
            -- The engine frames' rule: the class colour is for players, an NPC has its own name colour. A class only the
            -- client may read (native) keeps the font colour.
            local nr, ng, nb, _, native = NameTextColor(button, unit)
            if native then nr, ng, nb = GF.ResolveFontColor(kind) end
            button.Name:SetTextColor(nr, ng, nb)
        elseif prefix == "friendlyBoss" then
            button.Name:SetTextColor(BossSampleNameColor(kind, class, spec and spec.text or EMPTY_TABLE, common))
        else
            if unit then
                -- A pet takes its owner's class.
                local _, token = UnitClass(colorUnit)
                if type(token) == "string" and not issecretvalue(token) then class = token end
            end
            button.Name:SetTextColor(GF.ResolveNameColor(kind, class))
        end
    end
    -- Bar and background colours that follow the health value need the value path.
    button._msufValueColors = health.mode == "gradient" or health.backgroundColorMode == "health_gradient"
    -- The death just painted stands in for an empty bar while the addon cannot read the health.
    if prefix == "pets" and issecretvalue(hp) then button._msufEmpty = button._msufUnitState.dead end
end

-- Value path: bar values, then the colour where it follows the value, or when
-- the bar empties or refills (the status colour of a dead or revived unit).
-- revived: the caller just read that the unit painted dead lives again.
local function PaintValue(button, event, revived)
    local unit = button.unit
    if not unit then return end
    local hp, maxHP = UnitHealth(unit), button._msufMaxHP
    local hpSecret = issecretvalue(hp) == true
    local maxChanged = false
    -- BindHealth seeds the maximum before unit events can run. Never inspect
    -- the cached value: UnitHealthMax can return a secret number.
    if event ~= "UNIT_HEALTH" then
        maxHP = UnitHealthMax(unit)
        local maxSecret = issecretvalue(maxHP) == true
        if maxSecret or button._msufMaxHPPlain ~= true or button._msufMaxHP ~= maxHP then
            button._msufMaxHP = maxHP
            button._msufMaxHPPlain = not maxSecret
            button.Health:SetMinMaxValues(0, maxHP)
            if button._msufPetHealActive then button._msufPetHeal:SetMinMaxValues(0, maxHP) end
            maxChanged = true
        end
    end
    local hpChanged = hpSecret or button._msufHPPlain ~= true or button._msufHP ~= hp
    if hpChanged then
        button._msufHP = hp
        button._msufHPPlain = not hpSecret
        button.Health:SetValue(hp)
    end
    if not hpChanged and not maxChanged and not revived then return end
    local empty = not hpSecret and hp == 0
    -- Health the addon cannot read never equals 0: ask a pet's death state, unless its colour repaints on every event anyway.
    if hpSecret and not button._msufValueColors and button._msufAdditionalPrefix == "pets" then
        local dead = UnitIsDeadOrGhost(unit)
        empty = issecretvalue(dead) ~= true and dead == true
    end
    local flipped = empty ~= (button._msufEmpty == true)
    if button._msufValueColors or flipped or revived then
        button._msufEmpty = empty
        -- UNIT_MAXHEALTH paints from the cached death state; UNIT_FLAGS reads it again.
        if flipped and not revived and event == "UNIT_MAXHEALTH" then event = "UNIT_FLAGS" end
        PaintColors(button, button._msufAdditionalKind or "party", button._msufAdditionalPrefix or "pets", nil, nil, unit, hp, maxHP, event, true)
    end
end
-- The health texture moves the origin. Clip the full-scale incoming bar at
-- the pet's right edge without doing arithmetic on health or healing values.
local function PaintPetHeal(button)
    local bar = button._msufPetHeal
    local incoming = UnitGetIncomingHeals(button.unit)
    if issecretvalue(incoming) ~= true and incoming == nil then incoming = 0 end
    bar:SetValue(incoming)
end

local function PetHealBar(button, maximum, width)
    local bar = button._msufPetHeal
    if not bar then
        local clip = CreateFrame("Frame", nil, button.Health)
        clip:SetAllPoints()
        clip:SetClipsChildren(true)
        bar = CreateFrame("StatusBar", nil, clip)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        bar:SetStatusBarColor(.22, 1, .52, .55)
        button._msufPetHeal = bar
    end
    local fill = button.Health:GetStatusBarTexture()
    bar:SetPoint("TOPLEFT", fill, "TOPRIGHT")
    bar:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT")
    bar:SetWidth(width)
    bar:SetMinMaxValues(0, maximum)
    return bar
end

-- Identity path: everything, for a new unit, name, connection or target.
local function PaintIdentity(button, event, binding)
    local unit = button.unit
    if not unit then return end
    local hp, maxHP = UnitHealth(unit), UnitHealthMax(unit)
    local hpSecret, maxSecret = issecretvalue(hp) == true, issecretvalue(maxHP) == true
    button._msufMaxHP, button._msufMaxHPPlain = maxHP, not maxSecret
    button._msufHP, button._msufHPPlain = hp, not hpSecret
    button.Health:SetMinMaxValues(0, maxHP)
    button.Health:SetValue(hp)
    button._msufEmpty = not hpSecret and hp == 0
    if button._msufPetHealActive and not binding then
        button._msufPetHeal:SetMinMaxValues(0, maxHP)
        PaintPetHeal(button)
    end
    button.Name:SetText(ReadDisplayName(unit))
    PaintColors(button, button._msufAdditionalKind or "party", button._msufAdditionalPrefix or "pets", nil, nil, unit, hp, maxHP, event or "UNIT_NAME_UPDATE")
end
local function RefreshPetHoTs(button, identityChanged)
    local header = button:GetParent()
    local size = header._msufPetHoTSize
    local unit = button.unit
    if not size or not unit then
        if button._msufPetHoTConfig then A3.ConfigureGroupPetHoTs(button) end
        return
    end
    if button:IsVisible() then
        A3.ConfigureGroupPetHoTs(button, unit, header._msufPetHoTOnlyMine, size, header._msufPetHoTLimit, identityChanged)
    end
end

local function BindPetHoTEvents(button)
    button:UnregisterEvent("UNIT_PET")
    if classicAuras then button:UnregisterEvent("UNIT_AURA") end
    local unit = button.unit
    local owner = button._msufAdditionalColorUnit
    local header = button:GetParent()
    if button._msufPetHealActive then
        button:UnregisterEvent("UNIT_HEAL_PREDICTION")
        button._msufPetHealActive = nil
        button._msufPetHeal:Hide()
    end
    if not (unit and (header._msufPetHealWidth or header._msufPetHoTSize) and button:IsVisible()) then return end
    if header._msufPetHealWidth then
        local bar = PetHealBar(button, button._msufMaxHP, header._msufPetHealWidth)
        button._msufPetHealActive = true
        button:RegisterUnitEvent("UNIT_HEAL_PREDICTION", unit)
        PaintPetHeal(button)
        bar:Show()
    end
    if owner then button:RegisterUnitEvent("UNIT_PET", owner) end
    if not header._msufPetHoTSize then return end
    if classicAuras then button:RegisterUnitEvent("UNIT_AURA", unit) end
end

local function OnUnitEvent(button, event, unit, updateInfo)
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        PaintValue(button, event)
    elseif event == "UNIT_HEAL_PREDICTION" then
        if button._msufPetHealActive then PaintPetHeal(button) end
    elseif event == "UNIT_AURA" then
        A3.HandleUnitAura(button, event, unit, updateInfo)
    elseif event == "UNIT_PET" then
        if button._msufPetHealActive then PaintIdentity(button, event) end
        RefreshPetHoTs(button, true)
    else
        PaintIdentity(button, event)
    end
end
-- A compound token (party1target) raises no unit events; the ticker owns it.
local function IsCompound(unit)
    return unit ~= "target" and unit:find("target$") ~= nil
end
local function BindHealth(button, unit)
    button.unit = unit
    button._msufMaxHP = nil
    CacheColorUnit(button)
    local listen = unit ~= nil and not IsCompound(unit) and (not button._msufListenShown or button:IsVisible())
    for i = 1, #UNIT_EVENTS do
        button:UnregisterEvent(UNIT_EVENTS[i])
        if listen then button:RegisterUnitEvent(UNIT_EVENTS[i], unit) end
    end
    if unit then PaintIdentity(button, "UNIT_NAME_UPDATE", true) else button.Name:SetText("") end
    if button._msufAdditionalPrefix == "pets" then
        BindPetHoTEvents(button)
        RefreshPetHoTs(button)
    end
end
local function HealthAttribute(button, name, unit)
    if name == "unit" then BindHealth(button, unit) end
end
local function HealthShown(button)
    if button._msufAdditionalPrefix == "pets" and button.unit and not IsCompound(button.unit) then
        for i = 1, #UNIT_EVENTS do button:RegisterUnitEvent(UNIT_EVENTS[i], button.unit) end
    end
    PaintIdentity(button, "UNIT_NAME_UPDATE", true)
    if button._msufAdditionalPrefix == "pets" then
        BindPetHoTEvents(button)
        RefreshPetHoTs(button, true)
    end
end

local function PetHidden(button)
    for i = 1, #UNIT_EVENTS do button:UnregisterEvent(UNIT_EVENTS[i]) end
    if button._msufPetHealActive then
        button:UnregisterEvent("UNIT_HEAL_PREDICTION")
        button._msufPetHealActive = nil
        button._msufPetHeal:Hide()
    end
    button:UnregisterEvent("UNIT_PET")
    if classicAuras then button:UnregisterEvent("UNIT_AURA") end
end

local function BossShown(button)
    local unit = button.unit
    if unit then
        for i = 1, #UNIT_EVENTS do button:RegisterUnitEvent(UNIT_EVENTS[i], unit) end
    end
end

local function BossHidden(button)
    for i = 1, #UNIT_EVENTS do button:UnregisterEvent(UNIT_EVENTS[i]) end
end

local function ReservePetHoTSpace(button, width)
    if button._msufPetHoTReservedWidth == width then return end
    button._msufPetHoTReservedWidth = width
    button.Name:SetPoint("RIGHT", button.Health, "RIGHT", -3 - width, 0)
end
local function StyleHealth(button, kind, conf, prefix)
    PixelLayoutRegion(button)
    button._msufAdditionalKind, button._msufAdditionalPrefix = kind, prefix
    Appearance.Configure(button, conf)
    CacheColorUnit(button)
    local texture, targets = GF.ResolveBarTexture(kind), prefix == "targets"
    -- Member targets: an own texture ("" follows the party's, the group power bar texture rule) and a fixed CUSTOM colour.
    if targets then texture = ResolveTextureKey(conf.targetsBarTexture, texture) end
    if targets and conf.targetsColorMode == "CUSTOM" then
        button._msufCustomR, button._msufCustomG = Number(conf, "targetsColorR", .18, 0, 1), Number(conf, "targetsColorG", .65, 0, 1)
        button._msufCustomB = Number(conf, "targetsColorB", .38, 0, 1)
    else
        button._msufCustomR, button._msufCustomG, button._msufCustomB = nil, nil, nil
    end
    button.Health:SetStatusBarTexture(texture)
    SetTextFont(button.Name, GF.GetCompiledSpec(kind), Number(conf, prefix .. "TextSize", 11, 7, 32), nil, true)
    -- A colour change recompiles the spec in place, so PaintColors sees the same table: the curve with the old stops goes here.
    button._msufHealthGradientCurve, button._msufHealthGradientChannels = nil, nil
    PaintColors(button, kind, prefix, nil, .7, button.unit, button.unit and UnitHealth(button.unit), button.unit and UnitHealthMax(button.unit),
        "GROUP_ROSTER_UPDATE")
    -- The scope's frame shape (MSUF_UF_RoundedFrames.lua, while its module runs); healer mana stays plain like its live rows.
    if prefix ~= "healerMana" then
        shapedBars[button] = kind
        local shape = Public.RoundedUF_OnAdditionalBar
        if shape then shape(button, kind) end
    end
end
-- Every bar StyleHealth shapes, for the rounded module to re-apply on a switch, profile or shape change.
function GF.ForEachAdditionalBar(fn)
    for bar, kind in pairs(shapedBars) do fn(bar, kind) end
end
-- One shared ticker paints the shown compound-token target buttons every 0.2 s,
-- and cancels completely when zero target buttons are visible (0.0 idle CPU).
local attachedButtons = {}
local targetTicker, targetFallbackFrame
local function HasVisibleTarget(list)
    for i = 1, #list do
        local button = list[i]
        local unit = button.unit
        if unit and IsCompound(unit) and button:IsVisible() then return true end
    end
    return false
end
local function StopTargetTicker()
    if targetTicker then
        targetTicker:Cancel()
        targetTicker = nil
    end
    if targetFallbackFrame then targetFallbackFrame:Hide() end
end
-- A compound token raises no UNIT_FLAGS and its health can be secret, so while a bar is painted dead the ticker reads
-- the death state itself. The own colour shows no death.
local function Revived(button, unit, state)
    if state.unit ~= unit or button._msufCustomR ~= nil then return false end
    state = MSUF.UFBarTextCommon.RefreshUnitState(button, unit, button.MSUFSpec, "UNIT_FLAGS")
    return state.deadKnown == true and state.dead == false
end
local function TickTargetLists()
    local any = false
    for listIdx = 1, 2 do
        local list = listIdx == 1 and attachedButtons or targetButtons
        for i = 1, #list do
            local button = list[i]
            local unit = button.unit
            if unit and IsCompound(unit) and button:IsVisible() then
                any = true
                local state = button._msufUnitState
                PaintValue(button, "UNIT_MAXHEALTH", state and state.dead == true and Revived(button, unit, state))
            end
        end
    end
    if not any then StopTargetTicker() end
end
local function FallbackTickTargets(frame, elapsed)
    local wait = (frame._msufTickWait or 0) - elapsed
    if wait > 0 then
        frame._msufTickWait = wait
        return
    end
    frame._msufTickWait = TARGET_TICK
    TickTargetLists()
end
local function SyncTargetTicker()
    if HasVisibleTarget(attachedButtons) or HasVisibleTarget(targetButtons) then
        if C_Timer and C_Timer.NewTicker then
            if not targetTicker then targetTicker = C_Timer.NewTicker(TARGET_TICK, TickTargetLists) end
        else
            if not targetFallbackFrame then
                targetFallbackFrame = CreateFrame("Frame")
                targetFallbackFrame:SetScript("OnUpdate", FallbackTickTargets)
            end
            targetFallbackFrame:Show()
        end
    else
        StopTargetTicker()
    end
end
local AttachedShown = SyncTargetTicker
local AttachedHidden = SyncTargetTicker
-- The XML template's OnLoad; ApplyAttached calls it for member target bars. Its regions sit
-- on the health bar under parentKeys; the painters use them from the button.
function GF.AdditionalUnitOnLoad(button)
    local health = button.Health
    button.Name = health and health.Name or button.Name
    if health and health.Background and not rawget(button, "bg") then button.bg = health.Background end
    button:SetScript("OnEvent", OnUnitEvent)
    button:HookScript("OnAttributeChanged", HealthAttribute)
    button:HookScript("OnShow", HealthShown)
    if button._msufMemberTarget then
        -- A party member button's own target bar: ApplyAttached styles, places and watches it once the targets attach.
        attachedButtons[#attachedButtons + 1] = button
        button:HookScript("OnShow", AttachedShown)
        button:HookScript("OnHide", AttachedHidden)
    else
        local header = button:GetParent()
        local kind = header._msufAdditionalKind or activeKind or "party"
        StyleHealth(button, kind, GF.GetConf(kind), header._msufAdditionalPrefix or "pets")
        if button._msufAdditionalPrefix == "pets" then
            button._msufListenShown = true
            button:HookScript("OnHide", PetHidden)
            ReservePetHoTSpace(button, header._msufPetHoTReservedWidth or 0)
        end
        button._msufStyleSerial = styleSerial
    end
    -- Click-cast addons (ClickCastFrames) bind the same way as on the group frames.
    if GF.RegisterClickCastFrame then GF.RegisterClickCastFrame(button) end
end
MSUF.ExportPublic("MSUF_GroupAdditionalUnitOnLoad", GF.AdditionalUnitOnLoad)

local function AdditionalFrameParent()
    local currentUF = MSUF.UF
    local getPetBattleHider = currentUF and currentUF.GetPetBattleFrameHider
    return getPetBattleHider and getPetBattleHider() or UIParent
end
local function SyncAdditionalFrameParent(frame, parent)
    if frame and parent and frame:GetParent() ~= parent and not InCombat() then frame:SetParent(parent) end
end
local function Holder(key)
    local parent = AdditionalFrameParent()
    local frame = holders[key]
    if not frame then
        frame = MSUF.ExportPublic("MSUF_GroupAdditional_" .. key, PixelLayoutRegion(CreateFrame("Frame", nil, parent)))
        holders[key] = frame
    else
        SyncAdditionalFrameParent(frame, parent)
    end
    return frame
end
local function Place(holder, conf, prefix, width, height)
    if prefix ~= "healerMana" then MSUF.UF.Layers.ApplyHUDLayer(holder, conf[prefix .. "Layer"]) end
    holder:ClearAllPoints()
    holder:SetPoint("CENTER", UIParent, "CENTER", Number(conf, prefix .. "X", DEFAULT_X[prefix] or 0, -2000, 2000),
        Number(conf, prefix .. "Y", DEFAULT_Y[prefix] or 0, -2000, 2000))
    holder:SetSize(width, height)
end
local function PetLimit(kind, conf, columns)
    local maximum = kind == "party" and 5 or 40
    local cap = floor(Number(conf, "petsMaxCount", 40, 1, maximum))
    if not columns then return cap end
    local full = floor(cap / columns) * columns
    local remainder = cap - full
    return cap, cap < maximum and full > 0 and remainder > 0, full, remainder
end
-- The last value is the gap between frames: the member targets have their own, the other blocks keep 2 px.
local function Geometry(conf, prefix, count)
    local width = Number(conf, prefix .. "Width", 100, 20, 500)
    local height = Number(conf, prefix .. "Height", 24, 10, 200)
    local columns = floor(Number(conf, prefix .. "Columns", 1, 1, 8))
    local gap = prefix == "targets" and Number(conf, "targetsSpacing", 2, 0, 40) or 2
    return width, height, columns, min(columns, count) * (width + gap) - gap, math.ceil(count / columns) * (height + gap) - gap, gap
end
-- An attached target bar: two points on its member's facing edge, pushed out by the gap; the other size is the bar's own.
local ATTACH = {
    RIGHT = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", 1, 0 },
    LEFT = { "TOPRIGHT", "TOPLEFT", "BOTTOMRIGHT", "BOTTOMLEFT", -1, 0 },
    TOP = { "BOTTOMLEFT", "TOPLEFT", "BOTTOMRIGHT", "TOPRIGHT", 0, 1 },
    BOTTOM = { "TOPLEFT", "BOTTOMLEFT", "TOPRIGHT", "BOTTOMRIGHT", 0, -1 },
}
local function AttachSide(conf)
    return ATTACH[conf.targetsAttachPoint] and conf.targetsAttachPoint or "RIGHT"
end
local function PlaceAttached(button, member, side, gap, width, height)
    if button._msufSide == side and button._msufGap == gap and button._msufW == width and button._msufH == height then return end
    local points = ATTACH[side]
    local x, y = points[5] * gap, points[6] * gap
    button:ClearAllPoints()
    button:SetPoint(points[1], member, points[2], x, y)
    button:SetPoint(points[3], member, points[4], x, y)
    if points[5] ~= 0 then button:SetWidth(width) else button:SetHeight(height) end
    button._msufSide, button._msufGap, button._msufW, button._msufH = side, gap, width, height
end
-- Visual-only samples never join a secure header or subscribe to unit events.
function GF.GetAdditionalPreviewSpec(kind, prefix, count, options)
    if prefix ~= "pets" and prefix ~= "targets" and prefix ~= "friendlyBoss" and prefix ~= "healerMana" then return nil end
    if prefix == "friendlyBoss" and not BOSS_UNITS then return nil end
    local conf = GF.GetConf(kind)
    if not conf then return nil end
    if prefix == "targets" then count = conf.targetsIncludePlayer == true and 5 or 4
    elseif prefix == "friendlyBoss" then count = MAX_BOSS_FRAMES or 5
    elseif prefix == "healerMana" then count = kind == "party" and 2 or 3
    else count = kind == "party" and 5 or floor(max(1, min(40, tonumber(count) or 20))) end
    local layoutCount = count
    if prefix == "pets" then
        -- Match the live block's fixed top left even when the roster has fewer samples.
        layoutCount = PetLimit(kind, conf)
        count = min(count, layoutCount)
    end
    local sampleCount = options and tonumber(options.sampleCount)
    if sampleCount then
        count = min(count, max(1, floor(sampleCount)))
        layoutCount = count
    end
    local width, height, columns, totalW, totalH, gap = Geometry(conf, prefix, layoutCount)
    if prefix == "healerMana" then columns, totalW, totalH = 1, width, count * (height + 2) - 2 end
    local on = conf.enabled == true and conf[prefix .. "Enabled"] == true and (prefix ~= "targets" or kind == "party")
    -- Attached member targets ride the member frames: no block of their own (GF.RenderAttachedTargetSample draws them).
    local attach = on and prefix == "targets" and conf.targetsAttach == true and AttachSide(conf) or nil
    return {
        enabled = on and not attach, attach = attach,
        kind = kind, prefix = prefix, count = count, width = width, height = height, columns = columns,
        totalWidth = totalW, totalHeight = totalH, spacing = gap,
        point = "CENTER", relativePoint = "CENTER",
        x = Number(conf, prefix .. "X", DEFAULT_X[prefix], -2000, 2000), y = Number(conf, prefix .. "Y", DEFAULT_Y[prefix], -2000, 2000),
        textSize = Number(conf, prefix .. "TextSize", 11, 7, 32),
    }
end
function GF.HideAdditionalPreview(parent, prefix)
    local pools = previewPools[parent]
    if not pools then return end
    for key, holder in pairs(pools) do
        if not prefix or key == prefix then holder:Hide() end
    end
end
-- A sample bar: the regions the painters use, without a secure template or unit events.
local function SampleButton(parent, prefix)
    local button = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    button._msufIsPreview = true
    button.Health = PixelLayoutRegion(CreateFrame("StatusBar", nil, button))
    button.Health:SetAllPoints()
    local bg = PixelLayoutRegion(button.Health:CreateTexture(nil, "BACKGROUND"))
    button.bg = bg
    bg:SetAllPoints()
    bg:SetColorTexture(.04, .04, .04, .95)
    button.Name = PixelLayoutRegion(button.Health:CreateFontString(nil, "OVERLAY"))
    button.Name:SetPoint("LEFT", 3, 0)
    if prefix ~= "pets" then button.Name:SetPoint("RIGHT", -3, 0) end
    return button
end
-- One sample target bar riding a member-sized frame (an Edit Mode party sample, the menu's mock frame) by the live attach
-- rule; `scale` sizes it to a mock drawn at a zoom. It hides while the member targets are not attached.
-- Keep the reusable child on its owner. Only visible samples need combat cleanup.
local shownTargetSamples = setmetatable({}, {__mode = "k"})
function GF.HideAttachedTargetSample(frame)
    local bar = shownTargetSamples[frame]
    if bar then
        shownTargetSamples[frame] = nil
        bar:Hide()
    end
end
function GF.RenderAttachedTargetSample(frame, kind, scale)
    -- The switch first: no spec table per preview refresh while the targets are not attached.
    local spec = not InCombat() and GF.GetConf(kind).targetsAttach == true and GF.GetAdditionalPreviewSpec(kind, "targets")
    if not (spec and spec.attach) then
        GF.HideAttachedTargetSample(frame)
        return nil
    end
    local bar = frame._msufAttachedTargetSample
    if not bar then
        bar = SampleButton(frame)
        frame._msufAttachedTargetSample = bar
    end
    StyleHealth(bar, kind, GF.GetConf(kind), "targets")
    bar:SetScale(scale or 1)
    PlaceAttached(bar, frame, spec.attach, spec.spacing, spec.width, spec.height)
    bar.Health:SetMinMaxValues(0, 100)
    bar.Health:SetValue(70)
    PaintColors(bar, kind, "targets", "HUNTER", .7)
    bar.Name:SetText(TARGET or "Target")
    if not shownTargetSamples[frame] then
        shownTargetSamples[frame] = bar
        bar:Show()
    end
    return bar
end
function GF.RenderAdditionalPreview(parent, kind, prefix, count, options)
    if not parent then return nil end
    local spec = GF.GetAdditionalPreviewSpec(kind, prefix, count, options)
    if not spec then return nil end
    if InCombat() or not spec.enabled and not (options and options.showDisabled) then
        GF.HideAdditionalPreview(parent, prefix)
        return nil, spec
    end
    local pools = previewPools[parent]
    if not pools then
        pools = {}
        previewPools[parent] = pools
    end
    local holder = pools[prefix]
    if not holder then
        holder = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
        holder.buttons = {}
        pools[prefix] = holder
    end
    holder:SetSize(spec.totalWidth, spec.totalHeight)
    if not options or options.position ~= false then
        holder:ClearAllPoints()
        holder:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    end
    local conf = GF.GetConf(kind)
    local petReserve
    if prefix == "pets" then
        petReserve = conf.petsHoTsEnabled == true and select(3, A3.GetGroupPetHoTGeometry(spec.width, spec.height)) or 0
    end
    for i = 1, spec.count do
        local button = holder.buttons[i]
        if not button then
            button = SampleButton(holder, prefix)
            holder.buttons[i] = button
        end
        StyleHealth(button, kind, conf, prefix)
        if petReserve then ReservePetHoTSpace(button, petReserve) end
        button:SetSize(spec.width, spec.height)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", holder, "TOPLEFT", ((i - 1) % spec.columns) * (spec.width + spec.spacing),
            -floor((i - 1) / spec.columns) * (spec.height + spec.spacing))
        button.Health:SetMinMaxValues(0, 100)
        button.Health:SetValue(80 - (i % 4) * 10)
        if prefix == "pets" and GF.GetConf(kind).petsHealPrediction then
            local bar = PetHealBar(button, 100, button:GetWidth())
            bar:SetValue(18)
            bar:Show()
        elseif button._msufPetHeal then button._msufPetHeal:Hide() end
        PaintColors(button, kind, prefix, "HUNTER", (80 - (i % 4) * 10) / 100)
        if prefix == "healerMana" then
            if not button.Value then
                button.Value = PixelLayoutRegion(button.Health:CreateFontString(nil, "OVERLAY"))
                button.Value:SetPoint("RIGHT", -3, 0)
            end
            local r, g, b = Number(conf, "healerManaTextR", 1, 0, 1), Number(conf, "healerManaTextG", 1, 0, 1), Number(conf, "healerManaTextB", 1, 0, 1)
            button.Name:ClearAllPoints()
            button.Name:SetPoint("LEFT", 3, 0)
            button.Name:SetJustifyH("LEFT")
            button.Name:SetWidth(spec.width * .62)
            button.Name:SetTextColor(r, g, b)
            SetTextFont(button.Value, button.MSUFSpec, spec.textSize, nil, true)
            button.Value:SetTextColor(r, g, b)
            button.Value:SetText(8000 - i * 1000)
            button.Value:SetShown(conf.healerManaShowValue ~= false)
            button.Name:SetText((HEALER or "Healer") .. " " .. i)
        else
            button.Name:SetText((prefix == "pets" and (PET or "Pet") or prefix == "friendlyBoss" and (BOSS or "Boss") or (TARGET
                or "Target")) .. " " .. i)
        end
        button:Show()
    end
    for i = spec.count + 1, #holder.buttons do holder.buttons[i]:Hide() end
    holder:Show()
    return holder, spec
end
-- The single Bars sample represents any member. Full scenes identify the player by sample index.
local function ShowTargetSamples(kind, on)
    local frames = kind == "party" and GF._previewFrames and GF._previewFrames.party
    for i = 1, frames and #frames or 0 do
        local frame = frames[i]
        local scene = frame._msufGFPreviewScene
        local exclude = on and frame._msufGFPreviewIndex == 1 and not scene.hidePlayer and not scene.singleSample
            and GF.GetConf(kind).targetsIncludePlayer ~= true
        if on and not exclude then GF.RenderAttachedTargetSample(frame, kind)
        else GF.HideAttachedTargetSample(frame) end
    end
end
local function RefreshScreenBlock(parent, kind, prefix, count)
    local holder, spec = GF.RenderAdditionalPreview(parent, kind, prefix, count, {position = false})
    if holder then Place(holder, GF.GetConf(kind), prefix, spec.totalWidth, spec.totalHeight) end
end
local function RefreshScreenPreview(kind, count)
    local parent = screenPreviews[kind]
    if not parent then
        parent = PixelLayoutRegion(CreateFrame("Frame", nil, UIParent))
        screenPreviews[kind] = parent
    end
    parent:SetFrameStrata("MEDIUM")
    local liveLevel = max(holders.Pets and holders.Pets:GetFrameLevel() or 0, holders.Targets and holders.Targets:GetFrameLevel() or 0)
    parent:SetFrameLevel(liveLevel + 10)
    parent:Show()
    for b = 1, #BLOCKS do
        RefreshScreenBlock(parent, kind, BLOCKS[b], count)
    end
    ShowTargetSamples(kind, true)
end
local function RefreshScreenPreviews()
    for kind, count in pairs(previewRequests) do RefreshScreenPreview(kind, count) end
end
function GF.GetAdditionalEditPreviewFrame(kind, prefix)
    local parent = screenPreviews[kind]
    local pools = parent and previewPools[parent]
    local holder = pools and pools[prefix]
    return holder and holder:IsShown() and holder or nil
end
-- Samples only: showing or hiding them never touches the secure live blocks.
function GF.ShowAdditionalGroupPreview(kind, count, keepCurrent)
    if kind ~= "party" and kind ~= "raid" and kind ~= "mythicraid" then return false end
    if InCombat() or SystemOff("groupframes") then return false end
    count = count or (kind == "party" and 5 or 20)
    if keepCurrent and previewRequests[kind] and screenPreviews[kind] and screenPreviews[kind]:IsShown() then
        -- Attached targets belong to the newly built member frames, even if
        -- the independent blocks still use exactly the same number of slots.
        if kind == "party" then
            ShowTargetSamples(kind, true)
        elseif previewRequests[kind] ~= count then
            -- Keep the requested roster size for a later settings refresh.
            -- Only repaint when the number of visible pets changes.
            local cap = PetLimit(kind, GF.GetConf(kind))
            if min(previewRequests[kind], cap) ~= min(count, cap) then
                RefreshScreenBlock(screenPreviews[kind], kind, "pets", count)
            end
        end
        previewRequests[kind] = count
        return true
    end
    previewRequests[kind] = count
    RefreshScreenPreview(kind, count)
    return true
end
function GF.HideAdditionalGroupPreview(kind)
    if previewRequests[kind] == nil then return end
    previewRequests[kind] = nil
    ShowTargetSamples(kind, false)
    if screenPreviews[kind] then
        GF.HideAdditionalPreview(screenPreviews[kind])
        screenPreviews[kind]:Hide()
    end
end

local function StaticUnit(list, holder, index, unit, bind)
    local button = list[index]
    if not button then
        button = PixelLayoutRegion(CreateFrame("Button", nil, holder, "MSUF_GroupAdditionalUnitTemplate"))
        button:RegisterForClicks("AnyUp")
        button:SetAttribute("type1", "target")
        if list == targetButtons then
            button:HookScript("OnShow", SyncTargetTicker)
            button:HookScript("OnHide", SyncTargetTicker)
        elseif list == bossButtons then
            button._msufListenShown = true
            button:HookScript("OnShow", BossShown)
            button:HookScript("OnHide", BossHidden)
        end
        list[index] = button
    end
    -- The attribute hook binds a changed unit; an unchanged one is bound here.
    if button:GetAttribute("unit") ~= unit then button:SetAttribute("unit", unit)
    elseif bind and button.unit ~= unit then BindHealth(button, unit) end
    return button
end
local function PlaceButton(button, holder, index, width, height, columns, gap)
    local x, y = ((index - 1) % columns) * (width + gap), -floor((index - 1) / columns) * (height + gap)
    if button._msufX == x and button._msufY == y and button._msufW == width and button._msufH == height then return end
    button:SetSize(width, height)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", holder, "TOPLEFT", x, y)
    button._msufX, button._msufY, button._msufW, button._msufH = x, y, width, height
end
local function Restyle(button, kind, conf, prefix)
    if button._msufStyleSerial == styleSerial and button._msufAdditionalKind == kind then return end
    StyleHealth(button, kind, conf, prefix)
    button._msufStyleSerial = styleSerial
    return true
end
local function Watch(button, on)
    if (button._msufWatched == true) == on then return end
    if on then RegisterUnitWatch(button) else UnregisterUnitWatch(button) end
    button._msufWatched = on
end
local function SuspendButtons(list)
    for i = 1, #list do
        local button = list[i]
        Watch(button, false)
        if button._msufDriver then
            UnregisterStateDriver(button, "visibility")
            button._msufDriver = nil
        end
        button:UnregisterAllEvents()
        button._msufIdentityEvent, button._msufIdentityUnit = nil, nil
        button:Hide()
        button.unit = nil
    end
end
local CHILD_KEYS = {}
for i = 1, 40 do CHILD_KEYS[i] = "child" .. i end
local attachOn, attachPlayer, attachOwn = false, false, "player"
-- The secure side already shows the member's unit plus "target" (useparent-unit); the painters and the identity event
-- follow the same member. The own row waits for "Include your own target"; its unit watch cannot change in combat, so
-- a row that became yours there keeps showing (and painting) your target until combat ends.
local function BindAttached(button)
    local member = button:GetParent():GetAttribute("unit")
    local excluded = (member == "player" or member == attachOwn) and not attachPlayer
    if excluded and (not InCombat() or not button._msufWatched) then member = nil end
    if button._msufIdentityUnit ~= member then
        button._msufIdentityUnit = member
        button:UnregisterEvent("UNIT_TARGET")
        button:UnregisterEvent("PLAYER_TARGET_CHANGED")
        if member == "player" then button:RegisterEvent("PLAYER_TARGET_CHANGED")
        elseif member then button:RegisterUnitEvent("UNIT_TARGET", member) end
    end
    local unit = member and member .. "target"
    local unitChanged = button.unit ~= unit
    if unitChanged then BindHealth(button, unit) end
    if not InCombat() then
        Watch(button, not excluded)
        if excluded and button:IsShown() then button:Hide() end
    end
    if unitChanged then SyncTargetTicker() end
end
-- The member-unit hook: the party header rewrites a member button's unit on roster and sort changes, in combat too.
local function MemberUnitChanged(member, name)
    if name == "unit" and attachOn then BindAttached(member.MSUFTarget) end
end
-- Out of combat only (RefreshAdditionalGroups). Off: no watch, no events, hidden.
local function ApplyAttached(kind, conf, on)
    if not on then
        if attachOn then
            attachOn = false
            SuspendButtons(attachedButtons)
            SyncTargetTicker()
        end
        return
    end
    attachOn, attachPlayer = true, conf.targetsIncludePlayer == true
    -- An arena team shown by "Use Party layout for raids up to 5 players" has raid units, your own frame too.
    attachOwn = IsInRaid() and "raid" .. (UnitInRaid("player") or 0) or "player"
    -- A secure roster update can create a member during lockdown. Its optional
    -- target and all three click attributes belong to this out-of-combat pass.
    local header = GF.headers and GF.headers.party
    for i = 1, 40 do
        local member = header and header:GetAttribute(CHILD_KEYS[i])
        if not member then break end
        if not member.MSUFTarget then
            local bar = PixelLayoutRegion(CreateFrame("Button", nil, member, "MSUF_GroupMemberTargetTemplate"))
            bar:Hide()
            bar._msufMemberTarget = true
            bar:SetAttribute("useparent-unit", true)
            bar:SetAttribute("unitsuffix", "target")
            bar:SetAttribute("type1", "target")
            member.MSUFTarget = bar
            GF.AdditionalUnitOnLoad(bar)
        end
    end
    local width, height, _, _, _, gap = Geometry(conf, "targets", 1)
    local side = AttachSide(conf)
    for i = 1, #attachedButtons do
        local button = attachedButtons[i]
        local member = button:GetParent()
        Restyle(button, kind, conf, "targets")
        MSUF.UF.Layers.ApplyOwnedSurface(button, MSUF.UF.Layers.HUDRank(conf.targetsLayer))
        PlaceAttached(button, member, side, gap, width, height)
        if not button._msufMemberHooked then
            member:HookScript("OnAttributeChanged", MemberUnitChanged)
            button._msufMemberHooked = true
        end
        BindAttached(button)
    end
end
local function ApplyTargets(kind, conf, enabled)
    local holder = Holder("Targets")
    holder._msufAdditionalKind, holder._msufAdditionalPrefix = kind, "targets"
    -- An arena team is the party here too, although the client reports a raid: party1-4 cover it. In a small raid shown with
    -- the Party layout they cover only the own subgroup.
    local on = enabled and conf.targetsEnabled == true and kind == "party" and (not IsInRaid() or GF.IsArenaPartyContext())
    ApplyAttached(kind, conf, on and conf.targetsAttach == true)
    if not on or conf.targetsAttach == true then
        SuspendButtons(targetButtons)
        holder:Hide()
        SyncTargetTicker()
        return
    end
    local includePlayer = conf.targetsIncludePlayer == true
    local count = includePlayer and 5 or 4
    local width, height, columns, totalW, totalH, gap = Geometry(conf, "targets", count)
    Place(holder, conf, "targets", totalW, totalH)
    for i = 1, 5 do
        local button = StaticUnit(targetButtons, holder, i, i == 5 and "target" or PARTY_TARGETS[i], i < 5 or includePlayer)
        Restyle(button, kind, conf, "targets")
        PlaceButton(button, holder, i, width, height, columns, gap)
        if i < 5 then
            if button._msufIdentityEvent ~= "UNIT_TARGET" then
                button:RegisterUnitEvent("UNIT_TARGET", PARTY_UNITS[i])
                button._msufIdentityEvent = "UNIT_TARGET"
            end
            Watch(button, true)
        elseif includePlayer then
            if button._msufIdentityEvent ~= "PLAYER_TARGET_CHANGED" then
                button:RegisterEvent("PLAYER_TARGET_CHANGED")
                button._msufIdentityEvent = "PLAYER_TARGET_CHANGED"
            end
            Watch(button, true)
        else
            -- An excluded own-target slot listens to nothing at all.
            Watch(button, false)
            button:UnregisterEvent("PLAYER_TARGET_CHANGED")
            button._msufIdentityEvent = nil
            if button:IsShown() then button:Hide() end
            if button.unit then BindHealth(button, nil) end
        end
    end
    holder:Show()
    -- Bars whose targets all exist when they are built are shown from the start: no OnShow starts the ticker.
    SyncTargetTicker()
end
local function PetHeader(key, name)
    local parent = AdditionalFrameParent()
    local header = holders[key]
    if not header then
        header = PixelLayoutRegion(CreateFrame("Frame", name, parent, "SecureGroupPetHeaderTemplate"))
        holders[key] = header
    else
        SyncAdditionalFrameParent(header, parent)
    end
    return header
end
local function ClearPetHeader(header)
    if not header then return end
    header:Hide()
    for i = 1, 40 do
        local child = header:GetAttribute(CHILD_KEYS[i])
        if child then
            child:UnregisterAllEvents()
            child.unit = nil
            child._msufAdditionalColorUnit = nil
            if child._msufPetHoTConfig then A3.ConfigureGroupPetHoTs(child) end
        end
    end
end
local wanted = {}
local function ConfigurePetHeader(header, kind, conf, width, height, units, rows, start, refreshIdentity)
    header._msufAdditionalKind, header._msufAdditionalPrefix = kind, "pets"
    local size, limit, reservedWidth
    if conf.petsHoTsEnabled == true then size, limit, reservedWidth = A3.GetGroupPetHoTGeometry(width, height) end
    local healWidth = conf.petsHealPrediction and UnitGetIncomingHeals and width or nil
    local previousWidth = header._msufPetHealWidth
    local eventsChanged = (previousWidth == nil) ~= (healWidth == nil) or (header._msufPetHoTSize == nil) ~= (size == nil)
    header._msufPetHealWidth = healWidth
    header._msufPetHoTSize, header._msufPetHoTLimit = size, limit
    header._msufPetHoTReservedWidth = reservedWidth
    header._msufPetHoTOnlyMine = conf.petsHoTsOnlyMine == true
    wanted.template, wanted.templateType = "MSUF_GroupAdditionalUnitTemplate", "Button"
    wanted.showRaid, wanted.showParty, wanted.showPlayer = IsInRaid(), kind == "party", true
    wanted.showSolo, wanted.sortMethod, wanted.startingIndex = conf.showSolo == true, "INDEX", start
    wanted.point, wanted.xOffset, wanted.yOffset = "LEFT", 2, 0
    wanted.columnAnchorPoint, wanted.columnSpacing = "TOP", 2
    wanted.unitsPerColumn, wanted.maxColumns = units, rows
    wanted.initialConfigFunction = ("self:SetWidth(%d); self:SetHeight(%d); self:SetAttribute('type1','target')"):format(width, height)
    GF.HeaderController(header, GF.HeaderRecipes.pets, wanted)
    for i = 1, 40 do
        local child = header:GetAttribute(CHILD_KEYS[i])
        if not child then break end
        if child._msufW ~= width or child._msufH ~= height then
            child:SetSize(width, height)
            child._msufW, child._msufH = width, height
        end
        local restyled = Restyle(child, kind, conf, "pets")
        ReservePetHoTSpace(child, reservedWidth or 0)
        local unit = child:GetAttribute("unit")
        if child.unit ~= unit then
            BindHealth(child, unit)
        else
            -- OnShow and the secure unit attribute already reseed identity changes.
            if eventsChanged then
                BindPetHoTEvents(child)
            elseif child._msufPetHealActive then
                if restyled then
                    PetHealBar(child, child._msufMaxHP, width)
                elseif previousWidth ~= healWidth then
                    child._msufPetHeal:SetWidth(width)
                end
            end
            RefreshPetHoTs(child, refreshIdentity)
        end
    end
    if not header:IsShown() then header:Show() end
end
local function ApplyPets(kind, conf, enabled, refreshIdentity)
    if not enabled or conf.petsEnabled ~= true then
        ClearPetHeader(holders.Pets)
        ClearPetHeader(holders.PetsRest)
        if holders.PetsBlock then holders.PetsBlock:Hide() end
        return
    end
    local width, height, columns = Geometry(conf, "pets", 1)
    local cap, split, full, remainder = PetLimit(kind, conf, columns)
    -- One fixed block sized for the whole cap; the header grows from its top
    -- left corner, so a pet summoned or lost never re-centres the column.
    local block = Holder("PetsBlock")
    local _, _, _, totalW, totalH = Geometry(conf, "pets", cap)
    Place(block, conf, "pets", totalW, totalH)
    block:Show()
    -- The headers anchor to PetsBlock but are siblings, not its children.
    local header = PetHeader("Pets", "MSUF_GroupAdditional_Pets")
    MSUF.UF.Layers.ApplyHUDLayer(header, conf.petsLayer)
    if header._msufAnchor ~= block then
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", block, "TOPLEFT", 0, 0)
        header._msufAnchor = block
    end
    if split then
        ConfigurePetHeader(header, kind, conf, width, height, columns, full / columns, 1, refreshIdentity)
        local rest = PetHeader("PetsRest", "MSUF_GroupAdditional_PetsRest")
        MSUF.UF.Layers.ApplyHUDLayer(rest, conf.petsLayer)
        if rest._msufAnchor ~= header then
            rest:ClearAllPoints()
            rest:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
            rest._msufAnchor = header
        end
        ConfigurePetHeader(rest, kind, conf, width, height, remainder, 1, full + 1, refreshIdentity)
    else
        ClearPetHeader(holders.PetsRest)
        local units = min(columns, cap)
        ConfigurePetHeader(header, kind, conf, width, height, units, math.ceil(cap / units), 1, refreshIdentity)
    end
end
-- A boss token can pass to another friendly NPC while its button stays shown:
-- no OnShow and no name event repaint it then. Blizzard's boss frames run a
-- full Update for both cases (TargetFrame.lua OnEvent: INSTANCE_ENCOUNTER_
-- ENGAGE_UNIT for every boss frame, UNIT_TARGETABLE_CHANGED for its own unit),
-- so the holder listens while the block is on and repaints the identity of
-- each shown button. Unit tokens are compared only when readable.
local BOSS_IDENTITY_EVENTS = { "INSTANCE_ENCOUNTER_ENGAGE_UNIT", "UNIT_TARGETABLE_CHANGED" }
local function RepaintBosses(_, event, unit)
    local targetable = event == "UNIT_TARGETABLE_CHANGED"
    if targetable and issecretvalue(unit) then return end
    for i = 1, #bossButtons do
        local button = bossButtons[i]
        if button.unit and button:IsShown() and (not targetable or button.unit == unit) then PaintIdentity(button, event) end
    end
end
local function ListenBossIdentity(holder, on)
    if (holder._msufIdentityEvents == true) == on then return end
    holder._msufIdentityEvents = on
    if not on then
        holder:UnregisterAllEvents()
        return
    end
    holder:SetScript("OnEvent", RepaintBosses)
    -- The client bootstrap supplies the supported-event capability on every client.
    local supports = Client.SupportsEvent
    for i = 1, #BOSS_IDENTITY_EVENTS do
        local event = BOSS_IDENTITY_EVENTS[i]
        if not supports or supports(event) then holder:RegisterEvent(event) end
    end
end
local function ApplyBosses(kind, conf, enabled)
    local holder = Holder("FriendlyBosses")
    holder._msufAdditionalKind, holder._msufAdditionalPrefix = kind, "friendlyBoss"
    local healer = GF.GetUnitGroupRole("player") == "HEALER"
    if not BOSS_UNITS or not enabled or conf.friendlyBossEnabled ~= true or (conf.friendlyBossHealerOnly ~= false and not healer) then
        SuspendButtons(bossButtons)
        ListenBossIdentity(holder, false)
        holder:Hide()
        return
    end
    ListenBossIdentity(holder, true)
    local count = min(5, MAX_BOSS_FRAMES or 5)
    local width, height, columns, totalW, totalH, gap = Geometry(conf, "friendlyBoss", count)
    Place(holder, conf, "friendlyBoss", totalW, totalH)
    for i = 1, count do
        local button = StaticUnit(bossButtons, holder, i, BOSS_TOKENS[i], true)
        Restyle(button, kind, conf, "friendlyBoss")
        PlaceButton(button, holder, i, width, height, columns, gap)
        if button._msufDriver ~= BOSS_DRIVERS[i] then
            RegisterStateDriver(button, "visibility", BOSS_DRIVERS[i])
            button._msufDriver = BOSS_DRIVERS[i]
        end
    end
    holder:Show()
end
-- Rebinding refreshes identity and maximum. Power events only need the current value.
local function UpdateMana(row, event, _, powerType)
    local unit = row.unit
    if not unit then return end
    if event == "UNIT_NAME_UPDATE" then
        row.name:SetText(ReadDisplayName(unit))
        return
    end
    if powerType and powerType ~= "MANA" then return end
    if event == "UNIT_MAXPOWER" then row.bar:SetMinMaxValues(0, UnitPowerMax(unit, 0)) end
    local mana = UnitPower(unit, 0)
    row.bar:SetValue(mana)
    local text = row.manaText
    if text then text:SetText(mana) end
end
local function ManaRow(holder, index)
    local row = manaRows[index]
    if row then return row end
    row = PixelLayoutRegion(CreateFrame("Frame", nil, holder))
    row.bar = PixelLayoutRegion(CreateFrame("StatusBar", nil, row))
    row.bar:SetAllPoints()
    row.bar:SetStatusBarColor(.15, .35, .8)
    row.name = PixelLayoutRegion(row.bar:CreateFontString(nil, "OVERLAY"))
    row.name:SetPoint("LEFT", 3, 0)
    row.name:SetJustifyH("LEFT")
    row.value = PixelLayoutRegion(row.bar:CreateFontString(nil, "OVERLAY"))
    row.value:SetPoint("RIGHT", -3, 0)
    row:SetScript("OnEvent", UpdateMana)
    manaRows[index] = row
    return row
end
-- Plain frames: this also runs in combat, so a roster change reshuffling raidN
-- tokens never leaves a row showing someone else's mana.
local RAID_UNITS = {}
for i = 1, 40 do RAID_UNITS[i] = "raid" .. i end
-- A row listens to its own unit; rebinding happens only when the unit changes.
local function PaintManaIdentity(row)
    row.name:SetText(ReadDisplayName(row.unit))
    UpdateMana(row, "UNIT_MAXPOWER")
end
local function BindManaRow(row, unit)
    if row.unit == unit then return false end
    row:UnregisterAllEvents()
    row.unit = unit
    if unit then
        row:RegisterUnitEvent("UNIT_POWER_UPDATE", unit)
        row:RegisterUnitEvent("UNIT_MAXPOWER", unit)
        row:RegisterUnitEvent("UNIT_NAME_UPDATE", unit)
        PaintManaIdentity(row)
    end
    return true
end
local manaRolesActive = false
local function ApplyMana(kind, conf, enabled, refreshIdentity, combat)
    local holder = Holder("HealerMana")
    local rows = 0
    -- Keep listening with zero healers so the first new healer can appear.
    local wantMana = enabled and conf.healerManaEnabled == true
    if wantMana ~= manaRolesActive then
        if wantMana then events:RegisterEvent("ROLE_CHANGED_INFORM") else events:UnregisterEvent("ROLE_CHANGED_INFORM") end
        manaRolesActive = wantMana
    end
    if wantMana then
        -- Prepare the hidden holder too. The first healer may join in combat.
        if not combat then MSUF.UF.Layers.ApplyHUDLayer(holder, conf.healerManaLayer) end
        local raid, count = IsInRaid(), GetNumGroupMembers()
        if count == 0 then count = 1 end
        local width, height = Geometry(conf, "healerMana", 1)
        for i = 1, count do
            local unit = raid and RAID_UNITS[i] or (i == count and "player" or PARTY_UNITS[i])
            if unit and GF.GetUnitGroupRole(unit) == "HEALER" then
                rows = rows + 1
                local row = ManaRow(holder, rows)
                local resumeText
                -- Style before binding: binding writes the name and value, and a
                -- new row's font strings have no font until this sets one.
                if row._msufStyleSerial ~= styleSerial or row._msufKind ~= kind then
                    local spec, size = GF.GetCompiledSpec(kind), Number(conf, "healerManaTextSize", 11, 7, 32)
                    local r, g, b = Number(conf, "healerManaTextR", 1, 0, 1), Number(conf, "healerManaTextG", 1, 0, 1), Number(conf, "healerManaTextB", 1, 0, 1)
                    row.bar:SetStatusBarTexture(GF.ResolveBarTexture(kind))
                    SetTextFont(row.name, spec, size, nil, true)
                    SetTextFont(row.value, spec, size, nil, true)
                    row.name:SetTextColor(r, g, b)
                    row.value:SetTextColor(r, g, b)
                    local showValue = conf.healerManaShowValue ~= false
                    resumeText = showValue and not row.manaText
                    row.manaText = showValue and row.value or nil
                    row.value:SetShown(showValue)
                    row._msufStyleSerial, row._msufKind = styleSerial, kind
                end
                local rebound = BindManaRow(row, unit)
                if not rebound then
                    if refreshIdentity then
                        PaintManaIdentity(row)
                    elseif resumeText then
                        row.value:SetText(UnitPower(unit, 0))
                    end
                end
                local y = -(rows - 1) * (height + 2)
                if row._msufW ~= width or row._msufH ~= height or row._msufY ~= y then
                    row:SetSize(width, height)
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, y)
                    row.name:SetWidth(width * .62)
                    row._msufW, row._msufH, row._msufY = width, height, y
                end
                if not row:IsShown() then row:Show() end
            end
        end
        if rows > 0 then Place(holder, conf, "healerMana", width, max(1, rows * (height + 2) - 2)) end
    end
    for i = rows + 1, #manaRows do
        local row = manaRows[i]
        BindManaRow(row, nil)
        if row:IsShown() then row:Hide() end
    end
    holder:SetShown(rows > 0)
end
-- A name refresh (WoW Forever character names, the nickname providers) repaints
-- the group frames through GF.RefreshGroupNames, so the extra blocks repaint
-- their names with it. Names only, out of combat: both callers refuse combat.
local function RefreshButtonNames(list)
    for i = 1, #list do
        local button = list[i]
        if button.unit then button.Name:SetText(ReadDisplayName(button.unit)) end
    end
end
local function RefreshPetNames(header)
    if not header then return end
    for i = 1, 40 do
        local child = header:GetAttribute(CHILD_KEYS[i])
        if not child then break end
        if child.unit then child.Name:SetText(ReadDisplayName(child.unit)) end
    end
end
local RefreshEngineGroupNames = GF.RefreshGroupNames
function GF.RefreshGroupNames(unit)
    RefreshButtonNames(targetButtons)
    RefreshButtonNames(attachedButtons)
    RefreshButtonNames(bossButtons)
    RefreshPetNames(holders.Pets)
    RefreshPetNames(holders.PetsRest)
    for i = 1, #manaRows do
        local row = manaRows[i]
        if row.unit then row.name:SetText(ReadDisplayName(row.unit)) end
    end
    return RefreshEngineGroupNames(unit)
end
local function RefreshPetHeaderHoTs(header)
    if not (header and header._msufPetHoTSize) then return end
    for i = 1, 40 do
        local child = header:GetAttribute(CHILD_KEYS[i])
        if not child then break end
        if child:IsVisible() then RefreshPetHoTs(child, true) end
    end
end

local function RefreshTargetIdentities()
    for listIndex = 1, 2 do
        local list = listIndex == 1 and attachedButtons or targetButtons
        for i = 1, #list do
            local button = list[i]
            if button.unit and button:IsVisible() then PaintIdentity(button, "GROUP_ROSTER_UPDATE") end
        end
    end
end

function GF.RefreshAdditionalGroups(refreshIdentity, manaOnly)
    if SystemOff("groupframes") then return end
    -- A direct refresh (notably regen) also consumes a pending role-only pass.
    if refreshQueued == "mana" then refreshQueued = false end
    local combat = InCombat()
    if not combat then GF.EnsureDB() end
    local kind = GF.GetLiveGroupKind()
    local conf, enabled
    if kind then
        conf = GF.GetConf(kind)
        enabled = conf.enabled == true and (IsInGroup() or conf.showSolo == true)
            and not GF.HiddenByEnvironment(kind)
    else
        kind, conf, enabled = GF.GetSoloAdditionalGroups()
    end
    ApplyMana(kind, conf, enabled, refreshIdentity, combat)
    if manaOnly then return end
    if combat then
        if refreshIdentity then
            RefreshPetHeaderHoTs(holders.Pets)
            RefreshPetHeaderHoTs(holders.PetsRest)
            RefreshTargetIdentities()
        end
        pending = true
        return
    end
    pending = false
    activeKind = kind
    -- Keep protected live holders and unit watches ready for combat. Visual-only
    -- samples overlay them OOC and can disappear safely at combat entry.
    ApplyTargets(kind, conf, enabled)
    if refreshIdentity then RefreshTargetIdentities() end
    ApplyPets(kind, conf, enabled, refreshIdentity)
    RefreshScreenPreviews()
    ApplyBosses(kind, conf, enabled)
end
-- Roster storms and settings changes fold into one pass on the next frame.
local function RunQueuedRefresh()
    if not refreshQueued then return end
    local manaOnly = refreshQueued == "mana"
    refreshQueued = false
    local refreshIdentity = rosterRefreshQueued
    rosterRefreshQueued = false
    GF.RefreshAdditionalGroups(refreshIdentity, manaOnly)
end
local function RequestRefresh(refreshIdentity, manaOnly)
    if SystemOff("groupframes") then return end
    if refreshIdentity then rosterRefreshQueued = true end
    -- Broader requests win in either order, without scheduling a second pass.
    if refreshQueued then
        if not manaOnly then refreshQueued = "all" end
        return
    end
    refreshQueued = manaOnly and "mana" or "all"
    local timer = C_Timer
    if timer and timer.After then timer.After(0, RunQueuedRefresh) else RunQueuedRefresh() end
end
GF.RequestAdditionalGroupsRefresh = RequestRefresh
function GF.RequestAttachedTargetsRefresh()
    if attachOn then RequestRefresh() end
end
function GF.RequestAdditionalGroupsKind(kind)
    if (kind or GF.GetSoloAdditionalGroups()) ~= activeKind then RequestRefresh() end
end
local function OnEvent(_, event)
    InCombat(event)
    if event == "PLAYER_REGEN_DISABLED" then
        for parent in pairs(previewPools) do GF.HideAdditionalPreview(parent) end
        for frame in pairs(shownTargetSamples) do GF.HideAttachedTargetSample(frame) end
        pending = true
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        if pending then GF.RefreshAdditionalGroups() end
        return
    end
    RequestRefresh(event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD", event == "ROLE_CHANGED_INFORM")
end
events:SetScript("OnEvent", OnEvent)
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_ROLES_ASSIGNED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
-- Settings and rebuilds restyle every button once on the next pass.
GF.RegisterRuntimeObserver("additional-groups", function()
    styleSerial = styleSerial + 1
    RequestRefresh()
end)
-- Group Frames turned off while running, out of combat only: every block that was built retires for the session, and
-- a refresh still queued finds the system off.
MSUF.Lifecycle.OnSystemStop("groupframes", function()
    events:UnregisterAllEvents()
    GF.UnregisterRuntimeObserver("additional-groups")
    for kind in pairs(previewRequests) do GF.HideAdditionalGroupPreview(kind) end
    ApplyAttached(nil, nil, false)
    SuspendButtons(targetButtons)
    SyncTargetTicker()
    ApplyPets(nil, nil, false)
    SuspendButtons(bossButtons)
    for i = 1, #manaRows do BindManaRow(manaRows[i], nil) end
    -- The pet headers' own template listens to the roster and to pets, hidden or not.
    for _, holder in pairs(holders) do
        holder:UnregisterAllEvents()
        holder:Hide()
    end
end)
