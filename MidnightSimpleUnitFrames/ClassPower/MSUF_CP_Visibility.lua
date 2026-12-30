-- Resource-only visibility. Geometry stays anchored to its configured source;
-- an opt-in parent change releases Player visibility without moving that source.
local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "ClassPower/MSUF_CP_Visibility.lua")
local V = {}
MSUF.ResourceVisibility = V
local entries, curves = {}, {}
local HealthAlpha = MSUF.Client.HealthAlpha or UnitHealthPercent
local PowerAlpha = MSUF.Client.PowerAlpha or UnitPowerPercent
local events, SyncEvents

local function Combat(event)
    if event == "PLAYER_REGEN_DISABLED" then return true end
    if event == "PLAYER_REGEN_ENABLED" then return false end
    return (InCombatLockdown and InCombatLockdown())
        or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
end

local function NotSecret(value)
    return not (issecretvalue and issecretvalue(value))
end

local function Curve(full, empty)
    local key = (full and 1 or 0) + (empty and 2 or 0)
    if curves[key] then return curves[key] end
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step) then return nil end
    local curve = C_CurveUtil.CreateCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    curve:AddPoint(0, empty and 0 or 1)
    if empty then curve:AddPoint(0.0000000000000001, 1) end
    curve:AddPoint(1, full and 0 or 1)
    curves[key] = curve
    return curve
end

-- The client moves a re-parented frame, children included, to its new parent's level + 1. Every frame here already stands
-- on its Layer and its layout skips a level it has set before, so the frame keeps its level. Textures have none.
local function Reparent(region, parent)
    if not region or region:GetParent() == parent then return end
    local level = region.GetFrameLevel and region:GetFrameLevel()
    region:SetParent(parent)
    if level then region:SetFrameLevel(level) end
end

local function Parent(entry, event)
    local region, owner = entry.region, entry.owner
    local independent = not entry.released and entry.independent
    if Combat(event) then entry.pending = true return end
    local parent = owner
    if independent then
        local uf = MSUF.UF
        parent = uf and uf.GetPetBattleFrameHider and uf.GetPetBattleFrameHider() or UIParent
    end
    local scale = entry.scale
    if independent and owner.GetEffectiveScale and parent.GetEffectiveScale then
        scale = scale * owner:GetEffectiveScale() / parent:GetEffectiveScale()
    end
    Reparent(region, parent)
    if region.SetScale and region:GetScale() ~= scale then region:SetScale(scale) end
    entry.pending = nil
end

local function PowerType(entry)
    if entry.kind == "mana" then return 0 end
    local frame = entry.frame
    if frame and frame._msufPowerEbonMight == true then return nil end
    local common = MSUF.UFBarTextCommon
    local resolve = common and common.ResolveDisplayedPowerIdentity
    local power = UnitPowerType("player")
    if resolve then power = resolve("player", power) end
    if NotSecret(power) and type(power) == "number" then return power end
end

local function IsProtectedRegion(region)
    local protected = region and region.IsProtected and region:IsProtected()
    if not NotSecret(protected) then return true end
    return protected == true
end

local function CanHideHost(entry)
    if entry.kind ~= "power" then return false end
    local region = entry.region
    if not (region and region.Show and region.Hide) then return false end
    return not IsProtectedRegion(region)
end

local function RestoreHost(entry)
    if not entry.hiddenByOOC then return false end
    local region = entry.region
    if InCombatLockdown and InCombatLockdown() and IsProtectedRegion(region) then
        entry.pendingShow = true
        return false
    end
    entry.hiddenByOOC = nil
    entry.pendingShow = nil
    region:Show()
    return true
end

local UpdateHiddenPower

local function Paint(entry, event)
    if entry.released then return end
    if entry.kind == "class" then return end -- Class Resource owns its value rules.
    local region = entry.region
    if MSUF_UnitEditModeActive == true then
        if RestoreHost(entry) and entry.frame then UpdateHiddenPower(entry, "UNIT_DISPLAYPOWER") end
        region:SetAlpha(1)
        return
    end
    if entry.hideOOC and not Combat(event) then
        if CanHideHost(entry) then
            if not entry.hiddenByOOC then
                entry.hiddenByOOC = true
                entry.pendingShow = nil
                region:Hide()
            end
            region:SetAlpha(1)
            return
        end
        if RestoreHost(entry) and entry.frame then UpdateHiddenPower(entry, "UNIT_DISPLAYPOWER") end
        region:SetAlpha(0)
        return
    end
    if RestoreHost(entry) and entry.frame then UpdateHiddenPower(entry, "UNIT_DISPLAYPOWER") end
    local full, empty = entry.hideFull, entry.hideEmpty
    if not (full or empty) or entry.kind == "extra" then region:SetAlpha(1) return end
    local power, current, maximum
    if entry.kind ~= "health" then
        power = PowerType(entry)
        if power == nil then region:SetAlpha(1) return end
    end
    local curve = Curve(full, empty)
    if curve and entry.kind == "health" and HealthAlpha then
        region:SetAlpha(HealthAlpha("player", false, curve))
        return
    elseif curve and entry.kind ~= "health" and PowerAlpha then
        region:SetAlpha(PowerAlpha("player", power, true, curve))
        return
    end
    if entry.kind == "health" then
        current, maximum = UnitHealth("player"), UnitHealthMax("player")
    else
        current, maximum = UnitPower("player", power), UnitPowerMax("player", power)
    end
    local hidden = false
    if NotSecret(current) and type(current) == "number" then
        hidden = empty and current <= 0
        if full and NotSecret(maximum) and type(maximum) == "number" then
            hidden = hidden or (maximum > 0 and current >= maximum)
        end
    end
    region:SetAlpha(hidden and 0 or 1)
end

-- The normal Core skips a hidden Player frame. Update only the detached power
-- and its text in that case, using the same runtime painters and value tuple.
UpdateHiddenPower = function(entry, event, token)
    if entry.hiddenByOOC then return end
    local frame = entry.frame
    if not frame or frame:IsVisible() or not entry.independent then return end
    local spec = frame.MSUFSpec
    if not (spec and spec.enabled ~= false and spec.power and spec.power.enabled and spec.power.detached) then return end
    local elements = MSUF.UF and MSUF.UF.elements
    if not (elements and elements.Power) then return end
    -- Power.Update compares the hint. A restricted token means an unfiltered update.
    if not NotSecret(token) then token = nil end
    local value, maximum, power, powerToken, changed, rejected = elements.Power.Update(frame, event, "player", token)
    if rejected or frame._msufPowerEbonMight == true then return end
    if elements.PowerText then
        elements.PowerText.Update(frame, event, "player", value, maximum, power, powerToken, changed)
    end
end

local function OnEvent(_, event, unit, token)
    if issecretvalue and issecretvalue(unit) then return end
    if unit and unit ~= "player" then return end
    -- Decide the event family once. Only combat transitions can release
    -- deferred parents. Detached power still owns its hidden-frame refresh.
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        for _, entry in pairs(entries) do
            if entry.kind == "health" then Paint(entry, event) end
        end
        return
    end
    if event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT"
        or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
        for _, entry in pairs(entries) do
            if entry.frame and not entry.released then UpdateHiddenPower(entry, event, token) end
            if entry.kind == "power" then
                Paint(entry, event)
            elseif entry.kind == "mana" then
                local skipMana = event == "UNIT_POWER_UPDATE" and unit == "player" and NotSecret(token)
                    and (token == "ENERGY" or token == "COMBO_POINTS" or token == "RAGE")
                if not skipMana then Paint(entry, event) end
            end
        end
        return
    end
    for _, entry in pairs(entries) do
        if event == "PLAYER_REGEN_ENABLED" then
            if entry.pendingShow then
                if RestoreHost(entry) and entry.frame and not entry.released then
                    UpdateHiddenPower(entry, "UNIT_DISPLAYPOWER")
                end
            end
            if entry.pending then
                Parent(entry, event)
            end
            if entry.released and not entry.pending and not entry.pendingShow then entries[entry.region] = nil end
        end
        Paint(entry, event)
    end
    if event == "PLAYER_REGEN_ENABLED" then SyncEvents() end
end

SyncEvents = function()
    local combat, power, health, frequent = false, false, false, false
    for _, entry in pairs(entries) do
        if entry.released then
            combat = combat or entry.pending or entry.pendingShow
        else
            combat = combat or entry.pending or entry.pendingShow or entry.hideOOC
            local values = entry.hideFull or entry.hideEmpty
            health = health or (entry.kind == "health" and values)
            local independent = entry.frame and entry.independent
            power = power or ((entry.kind == "power" or entry.kind == "mana") and (values or independent))
            frequent = frequent or (independent and entry.frame.MSUFSpec.power.frequent == true)
        end
    end
    if not events and not (combat or power or health) then return end
    if not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", OnEvent)
    end
    events:UnregisterAllEvents()
    if combat then
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    if power then
        events:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
        events:RegisterUnitEvent("UNIT_MAXPOWER", "player")
        events:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
        if frequent then events:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player") end
    end
    if health then
        events:RegisterUnitEvent("UNIT_HEALTH", "player")
        events:RegisterUnitEvent("UNIT_MAXHEALTH", "player")
    end
end

function V.Bind(region, owner, b, prefix, kind, frame)
    if not region then return end
    local entry = entries[region]
    local wanted = b[prefix .. "IndependentVisibility"] == true or b[prefix .. "HideOOC"] == true
        or b[prefix .. "HideWhenFull"] == true or b[prefix .. "HideWhenEmpty"] == true
    if kind == "class" then wanted = b.classPowerIndependentVisibility == true end
    if not wanted then V.Unbind(region) return end
    if not entry then
        entry = { region = region, scale = region.GetScale and region:GetScale() or 1 }
        entries[region] = entry
    end
    entry.owner, entry.b, entry.prefix, entry.kind, entry.frame = owner, b, prefix, kind, frame
    entry.released = nil
    entry.independent = b[prefix .. "IndependentVisibility"] == true
    entry.hideOOC = kind ~= "class" and b[prefix .. "HideOOC"] == true
    entry.hideFull = kind ~= "class" and b[prefix .. "HideWhenFull"] == true
    entry.hideEmpty = kind ~= "class" and b[prefix .. "HideWhenEmpty"] == true
    Parent(entry)
    Paint(entry)
    SyncEvents()
end

function V.Unbind(region)
    if not region or not entries[region] then return end
    local entry = entries[region]
    if entry.kind ~= "class" then
        RestoreHost(entry)
        region:SetAlpha(1)
    end
    entry.released = true
    Parent(entry)
    if not entry.pending and not entry.pendingShow then entries[region] = nil end
    SyncEvents()
end

function V.ConfigurePower(frame)
    if frame.MSUFUnitKey ~= "player" or Combat() then return end
    local b = MSUF_DB and MSUF_DB.bars or {}
    local power = frame.MSUFSpec and frame.MSUFSpec.power
    local detached = power and power.enabled == true and power.detached == true
    local wanted = detached and (b.playerPowerIndependentVisibility == true or b.playerPowerHideOOC == true
        or b.playerPowerHideWhenFull == true or b.playerPowerHideWhenEmpty == true)
    local host = frame._msufPowerVisibilityHost
    if not wanted and not host then return end
    local owner = frame._msufHealthVisualRoot or frame
    if not host then
        host = PixelLayoutRegion(CreateFrame("Frame", nil, owner))
        host:SetAllPoints(frame)
        host:EnableMouse(false)
        frame._msufPowerVisibilityHost = host
    end
    local parent = wanted and host or owner
    Reparent(frame.targetPowerBar, parent)
    Reparent(frame.powerBarBG, parent)
    Reparent(frame.targetPowerBar and frame.targetPowerBar.MSUFPowerBorderHost, parent)
    Reparent(frame.MSUFPowerTextLayer, parent)
    local trail = frame.powerLossTrail
    if trail and trail._msufLossTrailPool then
        for i = 1, #trail._msufLossTrailPool do Reparent(trail._msufLossTrailPool[i], parent) end
    else
        Reparent(trail, parent)
    end
    frame._msufPowerVisibilityParent = wanted and host or nil
    if wanted then V.Bind(host, owner, b, "playerPower", "power", frame) else V.Unbind(host) end
end

function V.BindExtra(region, owner, b)
    V.Bind(region, owner, b, "resourceExtra", "extra")
end

-- Frame Scale changes update every independent resource surface together. The
-- class resource also binds here, so one layout notification owns the scale
-- pass for class, power, mana, health and extra entries.
function V.RefreshScale()
    for _, entry in pairs(entries) do
        if entry.independent and not entry.released then Parent(entry) end
    end
    SyncEvents()
end

function V.ClearExtras()
    for region, entry in pairs(entries) do
        if entry.kind == "extra" then V.Unbind(region) end
    end
end

MSUF.Require("MSUF_RegisterAnyEditModeListener", "ClassPower/MSUF_CP_Visibility.lua")(function()
    for _, entry in pairs(entries) do Paint(entry) end
end)
