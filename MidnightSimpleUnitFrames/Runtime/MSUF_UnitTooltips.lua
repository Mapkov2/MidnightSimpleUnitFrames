--- Runtime/MSUF_UnitTooltips.lua
--- Unit info tooltips: the MSUF player-info frame, GameTooltip anchoring and
--- ownership tracking, tooltip visibility modes (hover-inert combat fast path),
--- and the Edit Mode tooltip position preview/drag handle.
local addonName, MSUF = ...
local FILE = "Runtime/MSUF_UnitTooltips.lua"
local Require, Optional = MSUF.Require, MSUF.Optional
local PixelLayoutRegion = Require("MSUF_PixelLayoutRegion", FILE)
local SetFontChecked = Require("MSUF_SetFontChecked", FILE)
local ExportPublic = MSUF.ExportPublic
local function PublishCompat(name, value)
    return ExportPublic(name, value)
end

local Tr = MSUF.Translate
-- One combat-state source (Kernel/MSUF_Util.lua); see MSUF_RecomputeHoverInert.
local InCombat = MSUF.Util.InCombat

--- REQUIRED: State/MSUF_Defaults.lua is listed unconditionally in the TOC and
--- exports MSUF_EnsureDB at its top level, far ahead of this file. The tooltip
--- runtime reads MSUF_DB on every show, so a missing guard is a wiring bug and
--- has to say so.
local EnsureDB = Require("MSUF_EnsureDB", FILE)

local function MSUF_Chat_RunEnsureDB()
    EnsureDB()
    return true
end

-- The active profile's general table once the database is ensured, or nil.
local function MSUF_EnsuredGeneral()
    EnsureDB()
    local db = MSUF_DB
    return db and db.general
end

-- panelOwner identifies live content only, even when the panel doubles as the Edit Mode preview.
local MSUF_PlayerInfoFrame, panelStyler, panelOwner
local function StyleCustomPanel()
    if panelStyler and MSUF_PlayerInfoFrame then
        -- The frame and the styler are stored before: a raise leaves the panel unstyled only.
        panelStyler(MSUF_PlayerInfoFrame)
    end
end
local function MSUF_GetPlayerInfoFrame()
    if MSUF_PlayerInfoFrame then
         return MSUF_PlayerInfoFrame
    end
    local f = PixelLayoutRegion(CreateFrame("Frame", "MSUF_PlayerInfoFrame", UIParent, "BackdropTemplate"))
    f:SetSize(260, 90)
    f:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -16, 180)
    f:SetFrameStrata("TOOLTIP")
    f:SetClampedToScreen(true)
    f:EnableMouse(false)
    if f.SetBackdrop then
        PixelLayoutRegion(f, "SetBackdrop", {
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        f:SetBackdropColor(0, 0, 0, 0.9)
    end
    local nameFS = PixelLayoutRegion(f:CreateFontString(nil, "OVERLAY", "GameTooltipHeaderText"))
    nameFS:SetPoint("TOPLEFT", 8, -8)
    nameFS:SetJustifyH("LEFT")
    nameFS:SetText("")
    nameFS:SetTextColor(1, 1, 1) --- Wei wie normaler Tooltip-Text
    local line2FS = PixelLayoutRegion(f:CreateFontString(nil, "OVERLAY", "GameTooltipTextSmall"))
    line2FS:SetPoint("TOPLEFT", nameFS, "BOTTOMLEFT", 0, -2)
    line2FS:SetJustifyH("LEFT")
    local line3FS = PixelLayoutRegion(f:CreateFontString(nil, "OVERLAY", "GameTooltipTextSmall"))
    line3FS:SetPoint("TOPLEFT", line2FS, "BOTTOMLEFT", 0, -2)
    line3FS:SetJustifyH("LEFT")
    local line4FS = PixelLayoutRegion(f:CreateFontString(nil, "OVERLAY", "GameTooltipTextSmall"))
    line4FS:SetPoint("TOPLEFT", line3FS, "BOTTOMLEFT", 0, -2)
    line4FS:SetJustifyH("LEFT")
    local line5FS = PixelLayoutRegion(f:CreateFontString(nil, "OVERLAY", "GameTooltipTextSmall"))
    line5FS:SetPoint("TOPLEFT", line4FS, "BOTTOMLEFT", 0, -2)
    line5FS:SetJustifyH("LEFT")
    line5FS:SetTextColor(0.8, 0.8, 0.8) --- leicht ausgegraut wie Location-Zeile
    f.name  = nameFS
    f.line2 = line2FS
    f.line3 = line3FS
    f.line4 = line4FS
    f.line5 = line5FS
    f:Hide()
    MSUF_PlayerInfoFrame = f
    StyleCustomPanel()
     return f
end
MSUF.Tooltips = MSUF.Tooltips or {}
local Tooltips = MSUF.Tooltips
function Tooltips.SetPanelStyler(styler)
    if MSUF.Util.IsSecret(styler) or (styler ~= nil and type(styler) ~= "function") then return false end
    panelStyler = styler
    StyleCustomPanel()
    return true
end
local GetSpecialization = MSUF.Specialization.GetSpecialization
local GetSpecializationInfo = MSUF.Specialization.GetSpecializationInfo

local TOOLTIP_PROVIDER_GAME = "GAME"
local TOOLTIP_PROVIDER_MSUF = "MSUF"
local TOOLTIP_ANCHOR_EXTERNAL = "EXTERNAL"
local TOOLTIP_ANCHOR_FIXED = "FIXED"
local TOOLTIP_ANCHOR_CURSOR = "CURSOR"
local TOOLTIP_MODE_ALWAYS = "ALWAYS"
local TOOLTIP_MODE_OOC = "OOC"
local TOOLTIP_MODE_COMBAT_MODIFIER = "COMBAT_MODIFIER"
local TOOLTIP_MODE_MODIFIER = "MODIFIER"
local TOOLTIP_MODE_NEVER = "NEVER"
local TOOLTIP_MOD_ALT = "ALT"
local TOOLTIP_MOD_CTRL = "CTRL"
local TOOLTIP_MOD_SHIFT = "SHIFT"

local function MSUF_NormalizeTooltipModeValue(mode)
    if mode == TOOLTIP_MODE_OOC
        or mode == TOOLTIP_MODE_COMBAT_MODIFIER
        or mode == TOOLTIP_MODE_MODIFIER
        or mode == TOOLTIP_MODE_NEVER
    then
        return mode
    end
    if mode == "OFF" then
        return TOOLTIP_MODE_NEVER
    end
    return TOOLTIP_MODE_ALWAYS
end

local function MSUF_NormalizeTooltipModifierValue(modifier)
    if modifier == TOOLTIP_MOD_CTRL or modifier == TOOLTIP_MOD_SHIFT then
        return modifier
    end
    return TOOLTIP_MOD_ALT
end

local function MSUF_TooltipModeAllowed(mode, modifier)
    mode = MSUF_NormalizeTooltipModeValue(mode)
    if mode == TOOLTIP_MODE_NEVER then
        return false
    end
    if mode == TOOLTIP_MODE_OOC then
        return not InCombat()
    end
    if mode == TOOLTIP_MODE_MODIFIER or mode == TOOLTIP_MODE_COMBAT_MODIFIER and InCombat() then
        modifier = MSUF_NormalizeTooltipModifierValue(modifier)
        if modifier == TOOLTIP_MOD_CTRL then return IsControlKeyDown and IsControlKeyDown() end
        if modifier == TOOLTIP_MOD_SHIFT then return IsShiftKeyDown and IsShiftKeyDown() end
        return IsAltKeyDown and IsAltKeyDown()
    end
    return true
end

local function MSUF_GetTooltipGeneral()
    MSUF_Chat_RunEnsureDB()
    local db = MSUF_DB or {}
    db.general = db.general or {}
    return db.general
end

local function MSUF_NormalizeTooltipSettings(g)
    if type(g) ~= "table" then
        g = MSUF_GetTooltipGeneral()
    end

    local provider = g.unitTooltipProvider
    if provider ~= TOOLTIP_PROVIDER_GAME and provider ~= TOOLTIP_PROVIDER_MSUF then
        provider = (g.disableUnitInfoTooltips == false) and TOOLTIP_PROVIDER_MSUF or TOOLTIP_PROVIDER_GAME
        g.unitTooltipProvider = provider
    end

    local anchor = g.unitTooltipAnchor
    if anchor ~= TOOLTIP_ANCHOR_EXTERNAL and anchor ~= TOOLTIP_ANCHOR_FIXED and anchor ~= TOOLTIP_ANCHOR_CURSOR then
        local legacyStyle = (g.unitInfoTooltipStyle == "modern") and TOOLTIP_ANCHOR_CURSOR or TOOLTIP_ANCHOR_FIXED
        if provider == TOOLTIP_PROVIDER_MSUF then
            anchor = legacyStyle
        elseif type(g.tooltipPosX) == "number" and type(g.tooltipPosY) == "number" then
            anchor = TOOLTIP_ANCHOR_FIXED
        elseif g.unitInfoTooltipStyle == "modern" then
            anchor = TOOLTIP_ANCHOR_CURSOR
        elseif g.disableUnitInfoTooltips == true then
            anchor = TOOLTIP_ANCHOR_EXTERNAL
        else
            anchor = TOOLTIP_ANCHOR_EXTERNAL
        end
        g.unitTooltipAnchor = anchor
    end

    if provider == TOOLTIP_PROVIDER_MSUF and anchor == TOOLTIP_ANCHOR_EXTERNAL then
        anchor = TOOLTIP_ANCHOR_FIXED
        g.unitTooltipAnchor = anchor
    end

    g.disableUnitInfoTooltips = (provider ~= TOOLTIP_PROVIDER_MSUF)
    g.unitInfoTooltipStyle = (anchor == TOOLTIP_ANCHOR_CURSOR) and "modern" or "classic"

    local mode = MSUF_NormalizeTooltipModeValue(g.unitTooltipMode)
    if g.unitTooltipMode ~= mode then
        g.unitTooltipMode = mode
    end
    local modifier = MSUF_NormalizeTooltipModifierValue(g.unitTooltipModifier)
    if g.unitTooltipModifier ~= modifier then
        g.unitTooltipModifier = modifier
    end

    return provider, anchor, mode, modifier
end

local tooltipCache = {}
local tooltipModifierWatcher, hoveredTooltipOwner, hoveredTooltipUnit, hoveredTooltipAllowed
local hoverBuildPending
local function MSUF_TrackUnitTooltipHover(owner, unit, allowed)
    if not owner or not unit then return end
    hoveredTooltipOwner = owner
    hoveredTooltipUnit = unit
    hoveredTooltipAllowed, hoverBuildPending = allowed == true, nil
    if tooltipModifierWatcher then tooltipModifierWatcher:RegisterEvent("MODIFIER_STATE_CHANGED") end
end
local function MSUF_ClearUnitTooltipHover(owner)
    if owner ~= nil and hoveredTooltipOwner ~= owner then return end
    hoveredTooltipOwner = nil
    hoveredTooltipUnit = nil
    hoveredTooltipAllowed, hoverBuildPending = nil, nil
    if tooltipModifierWatcher then tooltipModifierWatcher:UnregisterEvent("MODIFIER_STATE_CHANGED") end
end
-- Combat fast-path flag. hoverInert is true exactly when a hover cannot show a
-- tooltip right now: mode NEVER (always) or mode OOC while in combat. The
-- per-frame OnEnter/OnLeave hooks read this single boolean and bail, so those
-- configs cost nothing per hover in combat. It is recomputed only on combat
-- transitions and setting changes (below), never per hover. Assigned near the
-- combat watcher further down; forward-declared here so the cache refresh can
-- call it.
local MSUF_RecomputeHoverInert
Tooltips.hoverInert = false

local function MSUF_GetTooltipCache()
    local g = MSUF_GetTooltipGeneral()
    if tooltipCache.general ~= g
        or tooltipCache.rawProvider ~= g.unitTooltipProvider
        or tooltipCache.rawAnchor ~= g.unitTooltipAnchor
        or tooltipCache.rawMode ~= g.unitTooltipMode
        or tooltipCache.rawModifier ~= g.unitTooltipModifier
        or tooltipCache.rawLegacyDisable ~= g.disableUnitInfoTooltips
        or tooltipCache.rawLegacyStyle ~= g.unitInfoTooltipStyle
    then
        local provider, anchor, mode, modifier = MSUF_NormalizeTooltipSettings(g)
        tooltipCache.general = g
        tooltipCache.rawProvider = g.unitTooltipProvider
        tooltipCache.rawAnchor = g.unitTooltipAnchor
        tooltipCache.rawMode = g.unitTooltipMode
        tooltipCache.rawModifier = g.unitTooltipModifier
        tooltipCache.rawLegacyDisable = g.disableUnitInfoTooltips
        tooltipCache.rawLegacyStyle = g.unitInfoTooltipStyle
        tooltipCache.provider = provider
        tooltipCache.anchor = anchor
        tooltipCache.mode = mode
        tooltipCache.modifier = modifier
    end
    return tooltipCache
end

local function MSUF_RefreshTooltipCache()
    tooltipCache.general = nil
    local cache = MSUF_GetTooltipCache()
    if MSUF_RecomputeHoverInert then MSUF_RecomputeHoverInert(nil, cache) end
    return cache
end

local function MSUF_ApplyTooltipFixedPoint(frame, g, defaultOffsetY)
    if not frame then return end
    frame:ClearAllPoints()
    local cx = g.tooltipPosX
    local cy = g.tooltipPosY
    if type(cx) == "number" and type(cy) == "number" then
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cx, cy)
    else
        frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -16, defaultOffsetY or 16)
    end
end

local MSUF_IsSecretValueAPI = issecretvalue
local function MSUF_UnitInfo_IsSecret(value)
    return MSUF_IsSecretValueAPI and MSUF_IsSecretValueAPI(value) == true
end

local useOwnedUnitTooltip = MSUF.Client.TaggedSecrets
local sharedGameTooltip = MSUF.Client.IsRetail and not useOwnedUnitTooltip
local nativeTooltipOwner
if sharedGameTooltip then
    function Tooltips.GetSharedUnitTooltipOwner() return nativeTooltipOwner end
end
local unitGameTooltip = GameTooltip
if useOwnedUnitTooltip then
    -- The shared tooltip is protected in combat. Use Blizzard's native unit data on a frame we own.
    unitGameTooltip = CreateFrame("GameTooltip", "MSUF_UnitGameTooltip", UIParent, "GameTooltipTemplate")
    Tooltips.NativeUnitTooltip = unitGameTooltip
    if type(GameTooltip_OnUpdate) == "function" then unitGameTooltip:SetScript("OnUpdate", GameTooltip_OnUpdate) end
end

local function MSUF_CanAccessUnitTooltip(gt)
    if not gt then return false end
    if gt.CanBeAccessedInContext then
        local accessible = gt:CanBeAccessedInContext()
        return not MSUF_UnitInfo_IsSecret(accessible) and accessible == true
    end
    local forbidden = gt:IsForbidden()
    return not MSUF_UnitInfo_IsSecret(forbidden) and forbidden == false
end

local function MSUF_AnchorGameTooltip(gt, owner, g, anchor)
    if anchor == TOOLTIP_ANCHOR_CURSOR then
        gt:SetOwner(owner or UIParent, "ANCHOR_CURSOR", 0, -100)
    elseif anchor == TOOLTIP_ANCHOR_FIXED then
        gt:SetOwner(owner or UIParent, "ANCHOR_NONE")
        MSUF_ApplyTooltipFixedPoint(gt, g, 16)
    else
        if type(GameTooltip_SetDefaultAnchor) == "function" then
            GameTooltip_SetDefaultAnchor(gt, owner or UIParent)
            if sharedGameTooltip then
                -- An external positioner may change the native owner before we supply the unit.
                local native = gt:GetOwner()
                if not MSUF_UnitInfo_IsSecret(native) then return native end
                return nil
            end
        elseif owner then
            gt:SetOwner(owner, "ANCHOR_RIGHT")
        else
            gt:SetOwner(UIParent, "ANCHOR_NONE")
        end
    end
    return owner or UIParent
end

local function MSUF_ReleaseTrackedUnitTooltip(gt)
    nativeTooltipOwner = nil
    if useOwnedUnitTooltip and gt._msufUnitTooltipOwner and tooltipModifierWatcher then
        tooltipModifierWatcher:UnregisterEvent("WORLD_CURSOR_TOOLTIP_UPDATE")
    end
    gt._msufUnitTooltipOwner = nil
    gt._msufUnitTooltipUnit = nil
    gt._msufUnitTooltipAnchor = nil
end

-- SetOwner can transfer a shared tooltip before its first Show, without firing OnHide.
local function MSUF_OwnsTrackedTooltip(gt)
    if not nativeTooltipOwner then return false end
    local owned = gt:IsOwned(nativeTooltipOwner)
    return not MSUF_UnitInfo_IsSecret(owned) and owned == true
end

local function MSUF_ClearTrackedGameTooltip(owner, force)
    local gt = unitGameTooltip
    if not MSUF_CanAccessUnitTooltip(gt) or gt._msufUnitTooltipOwner == nil then return end
    if not force and gt._msufUnitTooltipOwner ~= owner then return end
    local owned = not sharedGameTooltip or MSUF_OwnsTrackedTooltip(gt)
    MSUF_ReleaseTrackedUnitTooltip(gt)
    if not owned then return end
    local shown = gt:IsShown()
    if not MSUF_UnitInfo_IsSecret(shown) and shown then gt:Hide() end
end

if unitGameTooltip then unitGameTooltip:HookScript("OnHide", MSUF_ReleaseTrackedUnitTooltip) end

local function MSUF_PositionPlayerInfoFrame(frame)
    local g = MSUF_GetTooltipGeneral()
    local provider, anchor = MSUF_NormalizeTooltipSettings(g)

    if anchor == TOOLTIP_ANCHOR_CURSOR and GetCursorPosition and UIParent then
        frame:ClearAllPoints()
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale() or 1
        x, y = x / scale, y / scale
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x - 130, y - 150)
    else
        -- The Edit Mode sample of the game tooltip stands where MSUF_AnchorGameTooltip opens it.
        MSUF_ApplyTooltipFixedPoint(frame, g, provider == TOOLTIP_PROVIDER_GAME and 16 or 180)
    end
 end
--- Tooltip helpers (unified; keeps behavior, reduces copy/paste)
local function MSUF_UnitInfo_PlainString(value)
    if MSUF_UnitInfo_IsSecret(value) then return nil end
    if type(value) == "string" and value ~= "" then return value end
    return nil
end

local function MSUF_UnitInfo_PlainNumber(value)
    if MSUF_UnitInfo_IsSecret(value) then return nil end
    return tonumber(value)
end

local function MSUF_UnitInfo_PlainBoolean(value)
    if MSUF_UnitInfo_IsSecret(value) then return nil end
    return value == true or value == 1
end

local function MSUF_UnitInfo_DisplayName(unit, fallbackName)
    local name = UnitName(unit)
    if MSUF_UnitInfo_IsSecret(name) then return name end
    return MSUF_UnitInfo_PlainString(name) or MSUF_UnitInfo_PlainString(fallbackName) or ""
end

local function MSUF_UnitInfo_GetLocationText()
    local zoneValue, subzoneValue
    if GetZoneText then zoneValue = GetZoneText() end
    if GetSubZoneText then subzoneValue = GetSubZoneText() end
    local zone = MSUF_UnitInfo_PlainString(zoneValue)
    local subzone = MSUF_UnitInfo_PlainString(subzoneValue)
    if subzone and zone and subzone ~= zone then return subzone end
    return subzone or zone or ""
end
local function MSUF_UnitInfo_BuildNameLine(unit, fallbackName, isPlayer)
    local nameLine = MSUF_UnitInfo_DisplayName(unit, fallbackName)
    if MSUF_UnitInfo_IsSecret(nameLine) then return nameLine end
    if isPlayer then
        --- Secret-safe (12.0): UnitIsAFK/UnitIsDND may return secret booleans
        --- (chat messaging lockdown); direct boolean test in `if` would
        --- hard-error. Guard via issecretvalue. A hover is a cold path, so the
        --- flags are read directly (the cached away provider of 5.x is gone).
        if UnitIsAFK then
            local afk = UnitIsAFK(unit)
            if MSUF_UnitInfo_PlainBoolean(afk) == true then
                nameLine = string.format("%s <%s>", nameLine, Tr("AFK"))
            elseif UnitIsDND then
                local dnd = UnitIsDND(unit)
                if MSUF_UnitInfo_PlainBoolean(dnd) == true then
                    nameLine = string.format("%s <%s>", nameLine, Tr("DND"))
                end
            end
        end
    end
     return nameLine
end
local function MSUF_UnitInfo_BuildLine4(faction, isPVP)
    if (not faction or faction == "") and not isPVP then
         return ""
    end
    local text = faction or ""
    if isPVP then
        if text ~= "" then
            text = string.format("%s  %s", text, Tr("PvP"))
        else
            text = Tr("PvP")
        end
    end
     return text
end
-- UnitLevel answers -1 for a level the game does not reveal.
local function MSUF_UnitInfo_FormatLevel(text, level, ...)
    if level == -1 then
        text, level = text:gsub("%%d", "%%s"), "??"
    end
    return string.format(text, level, ...)
end
local function MSUF_UnitInfo_BuildLine2_Player(level, race, classLoc)
    local n = MSUF_UnitInfo_PlainNumber(level)
    if n and (n > 0 or n == -1) then
        if race and classLoc then
            return MSUF_UnitInfo_FormatLevel(Tr("Level %d %s %s"), n, race, classLoc)
        elseif classLoc then
            return MSUF_UnitInfo_FormatLevel(Tr("Level %d %s"), n, classLoc)
        else
            return MSUF_UnitInfo_FormatLevel(Tr("Level %d"), n)
        end
    end
    return classLoc or ""
end
local function MSUF_UnitInfo_ClassificationText(classification)
    classification = MSUF_UnitInfo_PlainString(classification)
    if classification == "elite" then
         return Tr("Elite")
    elseif classification == "rare" then
         return Tr("Rare")
    elseif classification == "rareelite" then
         return Tr("Rare Elite")
    elseif classification == "worldboss" then
         return Tr("Boss")
    end
     return nil
end
local function MSUF_UnitInfo_BuildLine2_NPC(level, classification)
    local n = MSUF_UnitInfo_PlainNumber(level)
    if not (n and (n > 0 or n == -1)) then
         return ""
    end
    local clsText = MSUF_UnitInfo_ClassificationText(classification)
    if clsText then
        return MSUF_UnitInfo_FormatLevel(Tr("Level %d (%s)"), n, clsText)
    end
     return MSUF_UnitInfo_FormatLevel(Tr("Level %d"), n)
end
local function MSUF_UnitInfo_SetText(fontString, value)
    if MSUF_UnitInfo_IsSecret(value) then
        fontString:SetText(value)
    else
        fontString:SetText(value or "")
    end
end
local function MSUF_UnitInfo_ShowFrame(f, nameLine, line2, line3, line4, loc)
    MSUF_UnitInfo_SetText(f.name, nameLine)
    MSUF_UnitInfo_SetText(f.line2, line2)
    MSUF_UnitInfo_SetText(f.line3, line3)
    MSUF_UnitInfo_SetText(f.line4, line4)
    MSUF_UnitInfo_SetText(f.line5, loc)
    MSUF_PositionPlayerInfoFrame(f)
    f:Show()
 end
local function ShowUnitInfoTooltip(unit, fallbackName, owner)
    local f = MSUF_GetPlayerInfoFrame()
    panelOwner = owner
    local exists = UnitExists(unit)
    if not MSUF_UnitInfo_IsSecret(exists) and not exists then
        panelOwner = nil
        f:Hide()
         return
    end

    if unit == "pet" then
        local name = MSUF_UnitInfo_DisplayName(unit, fallbackName or "Pet")
        local level = MSUF_UnitInfo_PlainNumber(UnitLevel(unit))
        local creatureType = MSUF_UnitInfo_PlainString(UnitCreatureType(unit))
        local line2 = ""
        if level and level > 0 then
            line2 = string.format(Tr("Level %d"), level)
        end
        MSUF_UnitInfo_ShowFrame(f, name, line2, creatureType or "", "", MSUF_UnitInfo_GetLocationText())
        return
    end

    local level = MSUF_UnitInfo_PlainNumber(UnitLevel(unit))
    local isPlayer = MSUF_UnitInfo_PlainBoolean(UnitIsPlayer(unit)) == true
    local race, classLoc, faction, isPVP
    if isPlayer then
        race = MSUF_UnitInfo_PlainString(UnitRace(unit))
        classLoc = MSUF_UnitInfo_PlainString(UnitClass(unit))
        local _, localizedFaction = UnitFactionGroup(unit)
        faction = MSUF_UnitInfo_PlainString(localizedFaction)
        isPVP = MSUF_UnitInfo_PlainBoolean(UnitIsPVP(unit)) == true
    end

    local nameLine = MSUF_UnitInfo_BuildNameLine(unit, fallbackName, isPlayer)
    local line2 = isPlayer and MSUF_UnitInfo_BuildLine2_Player(level, race, classLoc)
        or MSUF_UnitInfo_BuildLine2_NPC(level, UnitClassification(unit))
    local line3 = isPlayer and (classLoc or "") or (MSUF_UnitInfo_PlainString(UnitCreatureType(unit)) or "")
    local line4 = isPlayer and MSUF_UnitInfo_BuildLine4(faction, isPVP) or ""

    if unit == "player" then
        local specName
        if GetSpecialization and GetSpecializationInfo then
            local specIndex = MSUF_UnitInfo_PlainNumber(GetSpecialization())
            if specIndex then
                local sex = MSUF_UnitInfo_PlainNumber(UnitSex("player"))
                local _, sName = GetSpecializationInfo(specIndex, nil, nil, nil, sex)
                specName = MSUF_UnitInfo_PlainString(sName)
            end
        end
        -- WoW Forever has one specialization per class, named like the class.
        if specName and classLoc and specName ~= classLoc then
            line3 = string.format("%s %s", specName, classLoc)
        elseif specName then
            line3 = specName
        end
    end

    MSUF_UnitInfo_ShowFrame(f, nameLine, line2, line3, line4, MSUF_UnitInfo_GetLocationText())
 end
local function ShowPlayerInfoTooltip()
    ShowUnitInfoTooltip("player", "Player")
 end
local function ShowTargetInfoTooltip()
    ShowUnitInfoTooltip("target", "Target")
 end
local function ShowFocusInfoTooltip()
    ShowUnitInfoTooltip("focus", "Focus")
 end
local function ShowTargetTargetInfoTooltip()
    ShowUnitInfoTooltip("targettarget", "Target of Target")
 end
local function ShowFocusTargetInfoTooltip()
    ShowUnitInfoTooltip("focustarget", "Focus Target")
 end
local function ShowPetInfoTooltip()
    ShowUnitInfoTooltip("pet", "Pet")
 end
local function ShowPetTargetInfoTooltip()
    ShowUnitInfoTooltip("pettarget", "Pet Target")
 end
local function HidePlayerInfoTooltip()
    if MSUF_PlayerInfoFrame then
        --- If the Edit Mode tooltip preview is active, restore the preview
        --- instead of hiding the frame (OnLeave from unit frames must not
        --- kill the persistent drag-preview).
        if MSUF_PlayerInfoFrame._msufEditPreviewActive then
            Require("MSUF_Tooltip_ShowEditPreview", FILE)()
            return
        end
        panelOwner = nil
        if MSUF_PlayerInfoFrame.IsShown and not MSUF_PlayerInfoFrame:IsShown() then
            return
        end
        MSUF_PlayerInfoFrame:Hide()
    end
 end
PublishCompat("MSUF_ShowUnitInfoTooltip", function(unit, fallbackName) ShowUnitInfoTooltip(unit, fallbackName) end)
PublishCompat("MSUF_ShowPlayerInfoTooltip", ShowPlayerInfoTooltip)
PublishCompat("MSUF_ShowTargetInfoTooltip", ShowTargetInfoTooltip)
PublishCompat("MSUF_ShowFocusInfoTooltip", ShowFocusInfoTooltip)
PublishCompat("MSUF_ShowTargetTargetInfoTooltip", ShowTargetTargetInfoTooltip)
PublishCompat("MSUF_ShowFocusTargetInfoTooltip", ShowFocusTargetInfoTooltip)
PublishCompat("MSUF_ShowPetInfoTooltip", ShowPetInfoTooltip)
PublishCompat("MSUF_ShowPetTargetInfoTooltip", ShowPetTargetInfoTooltip)
PublishCompat("MSUF_HidePlayerInfoTooltip", HidePlayerInfoTooltip)
Tooltips.GetGeneral = Tooltips.GetGeneral or MSUF_GetTooltipGeneral
Tooltips.Normalize = Tooltips.Normalize or MSUF_NormalizeTooltipSettings
Tooltips.Refresh = Tooltips.Refresh or MSUF_RefreshTooltipCache
Tooltips.TrackUnitHover = Tooltips.TrackUnitHover or MSUF_TrackUnitTooltipHover
Tooltips.Allowed = function()
    local cache = MSUF_GetTooltipCache()
    return MSUF_TooltipModeAllowed(cache.mode, cache.modifier)
end

-- Raider.IO bridge. Raider.IO draws its profile from a Unit post-call that
-- finds the unit through the tooltip data's GUID. Blizzard's own frames build
-- the tooltip securely and keep that GUID readable; MSUF builds it as addon
-- code, so under restrictions (a running keystone, combat) the GUID arrives
-- secret and Raider.IO skips the tooltip. While GameTooltip shows an MSUF unit
-- and the GUID is secret, hand Raider.IO the plain unit token MSUF hovered,
-- behind Raider.IO's own unit-tooltip settings. A readable GUID stays
-- Raider.IO's own job, so the profile is never drawn twice. The post-call is
-- added on the first MSUF unit tooltip with Raider.IO loaded (every addon has
-- loaded by then), so other setups pay nothing.
local MSUF_PrepareRaiderIOTooltip
do
    local bridgedTooltip, checked

    local function RaiderIOSetting(key, default)
        local config = Optional("RaiderIO_Config")
        local value = config and config[key]
        if value == nil then return default end
        return value
    end

    local function RaiderIOUnitPostCall(tooltip)
        if tooltip ~= bridgedTooltip then return end
        local owner, unit = tooltip._msufUnitTooltipOwner, tooltip._msufUnitTooltipUnit
        if owner == nil or unit == nil then return end
        local data = tooltip:GetPrimaryTooltipData()
        if not MSUF_UnitInfo_IsSecret(data and data.guid) then return end
        -- A marker another UI left behind without hiding the tooltip must not
        -- draw this unit's profile on its tooltip: the frame is still hovered.
        local portrait = owner.MSUFPortraitClickTarget
        if not ((portrait and portrait._msufPortraitHovered) or (owner.IsMouseOver and owner:IsMouseOver())) then return end
        if sharedGameTooltip and not MSUF_OwnsTrackedTooltip(tooltip) then return end
        if MSUF_UnitInfo_PlainBoolean(UnitIsPlayer(unit)) ~= true then return end
        if not RaiderIOSetting("enableUnitTooltips", true) then return end
        if RaiderIOSetting("showScoreModifier", false) then
            if not IsModifierKeyDown() then return end
        elseif not RaiderIOSetting("showScoreInCombat", true) and InCombat() then
            return
        end
        local raiderIO = Optional("RaiderIO")
        local showProfile = raiderIO and raiderIO.ShowProfile
        if showProfile then showProfile(tooltip, unit) end
    end

    MSUF_PrepareRaiderIOTooltip = function(gt)
        if checked then return end
        checked = true
        local processor = TooltipDataProcessor
        local types = Enum and Enum.TooltipDataType
        local unitType = types and types.Unit
        if not (MSUF_IsSecretValueAPI and processor and processor.AddTooltipPostCall and unitType) then return end
        if not Optional("RaiderIO") then return end
        bridgedTooltip = gt
        processor.AddTooltipPostCall(unitType, RaiderIOUnitPostCall)
    end
end

local function MSUF_DeferUnitTooltipForRegen(owner, mode)
    if mode == TOOLTIP_MODE_COMBAT_MODIFIER and owner and owner == hoveredTooltipOwner then hoverBuildPending = true end
    return false
end

Tooltips.ShowUnit = function(owner, unit, opts)
    if not unit then return false end
    local exists = UnitExists(unit)
    if not MSUF_UnitInfo_IsSecret(exists) and not exists then return false end
    local cache = MSUF_GetTooltipCache()
    local g = cache.general
    local provider, anchor = cache.provider, cache.anchor
    -- Fast disabled path: when the mode is NEVER, never reach gt:SetUnit (the
    -- ~0.3ms Blizzard tooltip build billed to MSUF on every hover). Cheap
    -- string compare before any cache/anchor work.
    if cache.mode == TOOLTIP_MODE_NEVER and not (opts and opts.ignoreMode == true) then
        return false
    end
    local allowed = opts and opts.ignoreMode == true or MSUF_TooltipModeAllowed(cache.mode, cache.modifier)
    if cache.mode == TOOLTIP_MODE_MODIFIER or cache.mode == TOOLTIP_MODE_COMBAT_MODIFIER and InCombat() then
        MSUF_TrackUnitTooltipHover(owner, unit, allowed)
    end
    if not allowed then return false end
    if opts and opts.provider == TOOLTIP_PROVIDER_MSUF then
        provider = TOOLTIP_PROVIDER_MSUF
    end
    if opts and opts.anchor then
        anchor = opts.anchor
        if provider == TOOLTIP_PROVIDER_MSUF and anchor == TOOLTIP_ANCHOR_EXTERNAL then
            anchor = TOOLTIP_ANCHOR_FIXED
        end
    end

    if provider == TOOLTIP_PROVIDER_MSUF then
        MSUF_ClearTrackedGameTooltip(owner, true)
        ShowUnitInfoTooltip(unit, opts and opts.fallbackName, owner)
        return true
    end

    -- Dedupe: re-hovering the same frame/unit (mouse jitter, or OnEnter
    -- re-firing) must not rebuild or re-anchor the tooltip. It is still ours
    -- while it shows, carries this owner/unit/anchor stamp and belongs to the
    -- native owner established by the anchor. Never read the displayed unit back: GameTooltip:GetUnit
    -- resolves it through UnitTokenFromGUID, which is secret for an
    -- identity-restricted unit (an enemy player in an arena or battleground),
    -- and comparing that secret raises.
    local gt = unitGameTooltip
    if not MSUF_CanAccessUnitTooltip(gt) then return MSUF_DeferUnitTooltipForRegen(owner, cache.mode) end
    local tooltipOwner = owner
    if not sharedGameTooltip and (anchor == TOOLTIP_ANCHOR_CURSOR or anchor == TOOLTIP_ANCHOR_FIXED) then
        tooltipOwner = UIParent
    end
    if gt._msufUnitTooltipOwner == owner
        and gt._msufUnitTooltipUnit == unit
        and gt._msufUnitTooltipAnchor == anchor
        and gt.IsShown and gt.IsOwned and MSUF_OwnsTrackedTooltip(gt) then
        local visible = gt:IsShown()
        if MSUF_UnitInfo_IsSecret(visible) then return false end
        if visible then return true end
    end
    HidePlayerInfoTooltip()
    nativeTooltipOwner = MSUF_AnchorGameTooltip(gt, tooltipOwner, g, anchor)
    gt._msufUnitTooltipOwner = owner
    gt._msufUnitTooltipUnit = unit
    gt._msufUnitTooltipAnchor = anchor
    MSUF_PrepareRaiderIOTooltip(gt)
    local shown = gt:SetUnit(unit)
    if MSUF_UnitInfo_IsSecret(shown) or shown == false then
        MSUF_ClearTrackedGameTooltip(owner)
        return MSUF_DeferUnitTooltipForRegen(owner, cache.mode)
    end
    -- Legacy SetUnit builds the lines without a success result or calling Show.
    if not useOwnedUnitTooltip and shown == nil then gt:Show() end
    local visible = gt:IsShown()
    if MSUF_UnitInfo_IsSecret(visible) then return false end
    if useOwnedUnitTooltip and visible == true and tooltipModifierWatcher then
        tooltipModifierWatcher:RegisterEvent("WORLD_CURSOR_TOOLTIP_UPDATE")
    end
    return visible
end
--- The frame whose unit the open MSUF panel or Game tooltip describes, or nil. The Edit Mode sample describes none.
Tooltips.PanelOwner = function()
    local panel = MSUF_PlayerInfoFrame
    if panel and panel._msufEditPreviewActive ~= true and panel:IsShown() and panelOwner then return panelOwner end
    local owner = unitGameTooltip._msufUnitTooltipOwner
    if not owner or not sharedGameTooltip then return owner end
    if MSUF_CanAccessUnitTooltip(unitGameTooltip) and MSUF_OwnsTrackedTooltip(unitGameTooltip) then return owner end
    return nil
end
Tooltips.HideUnit = function(owner)
    MSUF_ClearUnitTooltipHover(owner)
    if MSUF_PlayerInfoFrame
        and (MSUF_PlayerInfoFrame._msufEditPreviewActive == true
            or not MSUF_PlayerInfoFrame.IsShown
            or MSUF_PlayerInfoFrame:IsShown()) then
        HidePlayerInfoTooltip()
    end
    MSUF_ClearTrackedGameTooltip(owner)
end
--- Another unit took the hovered frame's token: describe it in the tooltip that is open for the frame. Close that one
--- first, because ShowUnit keeps a Game tooltip that shows the same token.
Tooltips.RefreshUnit = function(owner, unit)
    if Tooltips.PanelOwner() ~= owner then return end
    Tooltips.HideUnit(owner)
    Tooltips.ShowUnit(owner, unit)
end

local function MSUF_HandleTooltipModifier(combatEnded, refreshed)
    local cache = refreshed or MSUF_GetTooltipCache()
    local owner = hoveredTooltipOwner
    -- A roster change can hand a party or raid button another unit while the mouse rests on it.
    local unit = owner and owner.MSUFUnitKey or hoveredTooltipUnit
    local portrait = owner and owner.MSUFPortraitClickTarget
    if not refreshed and cache.mode ~= TOOLTIP_MODE_MODIFIER and cache.mode ~= TOOLTIP_MODE_COMBAT_MODIFIER
        or not (owner and unit and ((portrait and portrait._msufPortraitHovered)
            or (owner.IsMouseOver and owner:IsMouseOver()))) then
        MSUF_ClearUnitTooltipHover(owner)
        return
    end
    -- Either side of a modifier may still be held when another key changes.
    local allowed = MSUF_TooltipModeAllowed(cache.mode, cache.modifier)
    if allowed == hoveredTooltipAllowed then
        -- A permitted build can fail in combat. Leave any replacement tooltip alone at regen.
        if not (combatEnded and hoverBuildPending and MSUF_CanAccessUnitTooltip(unitGameTooltip)) then return end
        local shown = unitGameTooltip:IsShown()
        if MSUF_UnitInfo_IsSecret(shown) or shown then return end
    end
    hoveredTooltipAllowed, hoverBuildPending = allowed, nil
    if allowed then
        Tooltips.ShowUnit(owner, unit)
    else
        -- A native owner can survive denied access while a live panel opens.
        if panelOwner == owner then HidePlayerInfoTooltip() end
        if nativeTooltipOwner then MSUF_ClearTrackedGameTooltip(owner) end
    end
end

-- A settings change can start or end modifier tracking without a new OnEnter.
MSUF_RecomputeHoverInert = function(event, cache)
    cache = cache or MSUF_GetTooltipCache()
    local mode = cache.mode
    local inert = mode == TOOLTIP_MODE_NEVER or mode == TOOLTIP_MODE_OOC and InCombat(event) == true
    -- PLAYER_REGEN_DISABLED can precede lockdown. Prime the shared combat state before checking the key.
    if not event or mode == TOOLTIP_MODE_COMBAT_MODIFIER then
        local watch = mode == TOOLTIP_MODE_MODIFIER or mode == TOOLTIP_MODE_COMBAT_MODIFIER and InCombat(event)
        if watch and not hoveredTooltipOwner and (nativeTooltipOwner or panelOwner) then
            -- A live unit can temporarily replace the text of a pinned preview.
            local owner = panelOwner and MSUF_PlayerInfoFrame:IsShown() and panelOwner or Tooltips.PanelOwner()
            if owner then MSUF_TrackUnitTooltipHover(owner, owner.MSUFUnitKey or unitGameTooltip._msufUnitTooltipUnit, true) end
        end
        if hoveredTooltipOwner then
            if not inert then MSUF_HandleTooltipModifier(event == "PLAYER_REGEN_ENABLED", cache) end
            if not watch and hoveredTooltipOwner then MSUF_ClearUnitTooltipHover() end
        end
    end
    if inert == Tooltips.hoverInert then return end
    Tooltips.hoverInert = inert
    if inert then
        MSUF_ClearTrackedGameTooltip(nil, true)
        HidePlayerInfoTooltip()
    end
end

local function MSUF_ReleaseTooltipForWorldCursor()
    if not MSUF_CanAccessUnitTooltip(WorldFrame) then return end
    local forbidden = WorldFrame:HasAnyForbiddenAspects(Enum.ForbiddenAspect.QueryFocus)
    if MSUF_UnitInfo_IsSecret(forbidden) or forbidden then return end
    local focused = WorldFrame:IsMouseMotionFocus()
    if not MSUF_UnitInfo_IsSecret(focused) and focused == true then MSUF_ClearTrackedGameTooltip(nil, true) end
end

do
    local watcher = CreateFrame and MSUF.Lifecycle.OwnSystemFrame("frames", CreateFrame("Frame"))
    if watcher then
        tooltipModifierWatcher = watcher
        watcher:RegisterEvent("PLAYER_REGEN_DISABLED")
        watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
        watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
        watcher:SetScript("OnEvent", function(_, event)
            if event == "WORLD_CURSOR_TOOLTIP_UPDATE" then
                MSUF_ReleaseTooltipForWorldCursor()
            elseif event == "MODIFIER_STATE_CHANGED" then
                MSUF_HandleTooltipModifier()
            else
                MSUF_RecomputeHoverInert(event)
            end
        end)
    end
    -- No recompute at file load: the SavedVariables are not loaded yet, so it
    -- built a throwaway profile through MSUF_EnsureDB on every login and read
    -- that profile's mode. PLAYER_ENTERING_WORLD settles the flag with the
    -- real one before the first hover can happen.
end

--- ==========================================================================
--- Edit Mode: Tooltip Position Drag Handle
--- Shows a preview of the MSUF tooltip and makes it draggable to set a custom
--- position. Persists to MSUF_DB.general.tooltipPosX / .tooltipPosY.
--- Only active while MSUF Edit Mode is on; zero OnUpdate cost outside of drag.
--- ==========================================================================
do
    local tooltipDragHandle          --- overlay frame (lazy-created)
    local tooltipSettingsHandle      --- click-through-to-settings frame for non-draggable states
    local tooltipMiniPopup
    local tooltipEditPreviewActive = false
    local W8 = "Interface/Buttons/WHITE8X8"

    --- Kernel/MSUF_OptionsLoader.lua forwards MSUF2_Open until the
    --- load-on-demand menu loads.
    local function MSUF_Tooltip_OpenMiscSettings()
        local menu = Optional("MSUF2")
        if menu and type(menu.Open) == "function" then
            menu.Open("opt_misc")
        else
            Require("MSUF2_Open", FILE)("opt_misc")
        end
    end

    local function MSUF_Tooltip_OpenTooltipSettings()
        local function OpenSection()
            local menu = Optional("MSUF2")
            local search = menu and menu.Search
            if search and type(search.OpenTarget) == "function" then
                search.OpenTarget("opt_misc", "Unitframe tooltips", "Unitframe tooltips", "Unitframe tooltips")
            else
                local openPage = MSUF.Optional("MSUF_OpenPage")
                if openPage then openPage("opt_misc") end
            end
        end

        if MSUF.OpenOptionsFromLauncher then
            MSUF.OpenOptionsFromLauncher("opt_misc", OpenSection)
            return
        end
        MSUF_Tooltip_OpenMiscSettings()
        C_Timer.After(0, OpenSection)
    end

    --- --- persistence ---
    local function MSUF_Tooltip_SavePosition(frame)
        if not frame then return end
        local g = MSUF_EnsuredGeneral()
        if not g then return end
        local left   = frame.GetLeft   and frame:GetLeft()
        local bottom = frame.GetBottom and frame:GetBottom()
        if type(left) == "number" and type(bottom) == "number" then
            g.tooltipPosX = math.floor(left + 0.5)
            g.tooltipPosY = math.floor(bottom + 0.5)
        end
    end

    local function MSUF_Tooltip_SetNudgeTarget(handle)
        if not handle then return end
        Require("MSUF_EM2_SetPreviewNudgeTarget", FILE)({
            frame = handle,
            IsActive = function()
                local p = handle:GetParent()
                return tooltipEditPreviewActive and handle:IsShown() and p and p.IsShown and p:IsShown()
            end,
            Nudge = function(_, dx, dy)
                local p = handle:GetParent()
                if not p then return end
                local g = MSUF_EnsuredGeneral()
                if not g then return end
                Require("MSUF_EM_UndoBeforeChange", FILE)("general", "tooltip", true)
                local left = tonumber(g.tooltipPosX)
                local bottom = tonumber(g.tooltipPosY)
                if left == nil then left = p:GetLeft() or 0 end
                if bottom == nil then bottom = p:GetBottom() or 0 end
                g.tooltipPosX = math.floor(left + (dx or 0) + 0.5)
                g.tooltipPosY = math.floor(bottom + (dy or 0) + 0.5)
                p:ClearAllPoints()
                p:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", g.tooltipPosX, g.tooltipPosY)
            end,
        })
    end

    --- --- reset helper (called from Options / slash) ---
    local function MSUF_Tooltip_ResetPosition()
        local g = MSUF_EnsuredGeneral()
        if not g then return end
        g.tooltipPosX = nil
        g.tooltipPosY = nil
    end
    PublishCompat("MSUF_Tooltip_ResetPosition", MSUF_Tooltip_ResetPosition)

    local function MSUF_Tooltip_HideMiniPopup()
        if tooltipMiniPopup then tooltipMiniPopup:Hide() end
    end

    local function MSUF_Tooltip_Menu2Style()
        return Optional("MSUF_EM2_Menu2Style"), MSUF.UI or Require("MSUF_UI", FILE)
    end

    local function MSUF_Tooltip_KeepMenu2Skin(widget)
        if widget then widget._msufNoSlashSkin = true end
        return widget
    end

    local function MSUF_Tooltip_Button(parent, text, x, y, w, onClick)
        local S, UI = MSUF_Tooltip_Menu2Style()
        local function WrappedClick()
            MSUF_Tooltip_HideMiniPopup()
            if onClick then onClick() end
        end
        local b
        if S and S.Button then
            b = S.Button(parent, Tr(text), w or 190, 30, WrappedClick)
            if S.SetButtonText then S.SetButtonText(b, text) end
        elseif UI and UI.Button then
            b = UI.Button(parent, Tr(text), w or 190, 30, {
                onClick = WrappedClick,
                align = "CENTER",
                skipHistory = true,
            })
        else
            b = PixelLayoutRegion(CreateFrame("Button", nil, parent, "BackdropTemplate"))
            b:SetSize(w or 190, 30)
            PixelLayoutRegion(b, "SetBackdrop", { bgFile = W8, edgeFile = W8, edgeSize = 1 })
            b:SetBackdropColor(0.050, 0.062, 0.105, 0.88)
            b:SetBackdropBorderColor(0.10, 0.20, 0.42, 0.72)
            local hl = PixelLayoutRegion(b:CreateTexture(nil, "HIGHLIGHT"))
            hl:SetAllPoints()
            hl:SetColorTexture(0.20, 0.40, 0.80, 0.10)
            local fs = PixelLayoutRegion(b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"))
            fs:SetPoint("CENTER")
            fs:SetText(Tr(text))
            fs:SetTextColor(0.86, 0.92, 1.00, 0.95)
            b._label = fs
            b:SetScript("OnClick", WrappedClick)
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 20, y)
        b:SetSize(w or 190, 30)
        if b.SetScript then b:SetScript("OnClick", WrappedClick) end
        return MSUF_Tooltip_KeepMenu2Skin(b)
    end

    local function MSUF_Tooltip_CloseButton(parent)
        local S, UI = MSUF_Tooltip_Menu2Style()
        local b
        if S and S.CloseButton then
            b = S.CloseButton(parent, MSUF_Tooltip_HideMiniPopup)
        elseif UI and UI.CloseButton then
            b = UI.CloseButton(parent, MSUF_Tooltip_HideMiniPopup)
        else
            b = PixelLayoutRegion(CreateFrame("Button", nil, parent))
            b:SetSize(24, 24)
            local x = PixelLayoutRegion(b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"))
            x:SetPoint("CENTER", 0, 0)
            x:SetText("x")
            x:SetTextColor(0.55, 0.62, 0.78, 0.85)
            b:SetScript("OnEnter", function() x:SetTextColor(1.00, 0.42, 0.42, 1) end)
            b:SetScript("OnLeave", function() x:SetTextColor(0.55, 0.62, 0.78, 0.85) end)
            b:SetScript("OnClick", MSUF_Tooltip_HideMiniPopup)
        end
        b:SetSize(24, 24)
        return MSUF_Tooltip_KeepMenu2Skin(b)
    end

    local function MSUF_Tooltip_ApplyPopupShell(frame)
        local S, UI = MSUF_Tooltip_Menu2Style()
        PixelLayoutRegion(frame, "SetBackdrop", {
            bgFile = W8,
            edgeFile = W8,
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        frame:SetBackdropColor(0.03, 0.05, 0.12, 0.96)
        frame:SetBackdropBorderColor(0.10, 0.20, 0.45, 0.95)
        if S and S.Shell then
            S.Shell(frame)
        elseif UI and UI.ApplyMaterial then
            UI.ApplyMaterial(frame, "popup")
        end
    end

    local function MSUF_Tooltip_PopupTitle(parent, text, size, color)
        local fs = PixelLayoutRegion(parent:CreateFontString(nil, "OVERLAY", size and "GameFontNormal" or "GameFontNormalSmall"))
        size = tonumber(size) or 12
        if size <= 0 then size = 12 end
        if size < 6 then size = 6 elseif size > 128 then size = 128 end
        SetFontChecked(fs, STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF", size, "")
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 0.9)
        fs:SetText(Tr(text))
        local c = color or { 0.86, 0.92, 1.00, 0.95 }
        fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
        return fs
    end

    local function MSUF_Tooltip_EnsureMiniPopup()
        if tooltipMiniPopup then return tooltipMiniPopup end

        local p = PixelLayoutRegion(CreateFrame("Frame", "MSUF_TooltipMiniSettingsPopup", UIParent, "BackdropTemplate"))
        p:SetSize(440, 176)
        p:SetFrameStrata("TOOLTIP")
        p:SetFrameLevel(940)
        p:SetClampedToScreen(true)
        p:EnableMouse(true)
        p:SetMovable(true)
        p:RegisterForDrag("LeftButton")
        p:SetScript("OnDragStart", function(s)
            -- Kernel/MSUF_Util.lua owns the configuration combat lock.
            if MSUF.Require("MSUF_BlockConfigCombatLocked", "Runtime/MSUF_UnitTooltips.lua")() then return end
            if InCombatLockdown and InCombatLockdown() then return end
            s:StartMoving()
        end)
        p:SetScript("OnDragStop", function(s)
            s:StopMovingOrSizing()
            s._msufTooltipPopupUserPlaced = true
        end)
        MSUF_Tooltip_ApplyPopupShell(p)

        local title = MSUF_Tooltip_PopupTitle(p, "Tooltip - Frame", 15, { 0.86, 0.92, 1.00, 0.95 })
        title:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -18)

        local subtitle = MSUF_Tooltip_PopupTitle(p, "Tooltip bounds", 12, { 0.55, 0.62, 0.78, 0.70 })
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)

        local close = MSUF_Tooltip_CloseButton(p)
        close:SetPoint("TOPRIGHT", p, "TOPRIGHT", -10, -10)

        MSUF_Tooltip_Button(p, "Tooltip settings", 20, -72, 190, MSUF_Tooltip_OpenTooltipSettings)
        MSUF_Tooltip_Button(p, "Miscellaneous", 224, -72, 190, MSUF_Tooltip_OpenMiscSettings)
        MSUF_Tooltip_Button(p, "Reset position", 20, -120, 394, function()
            Require("MSUF_EM_UndoBeginChange", FILE)("general", "tooltip", "Reset")
            MSUF_Tooltip_ResetPosition()
            Require("MSUF_EM_UndoCommitChange", FILE)()
            Require("MSUF_Tooltip_ShowEditPreview", FILE)()
        end)
        local em2 = Optional("MSUF_EM2")
        if em2 and em2.AttachPopupScaleGrip then em2.AttachPopupScaleGrip(p) end

        p:Hide()
        tooltipMiniPopup = p
        return p
    end

    local function MSUF_Tooltip_ShowMiniPopup(anchor)
        local p = MSUF_Tooltip_EnsureMiniPopup()
        if p:IsShown() then
            p:Hide()
            return
        end
        if p._msufTooltipPopupUserPlaced then
            p:Show()
            return
        end
        p:ClearAllPoints()
        if anchor and anchor.GetRight and anchor:GetRight() then
            local anchorRight = anchor:GetRight()
            local screenRight = UIParent and UIParent.GetRight and UIParent:GetRight()
            local popupW = p:GetWidth() or 440
            if anchorRight and screenRight and anchorRight + popupW + 12 > screenRight then
                p:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -6, 0)
            else
                p:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
            end
        else
            p:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end
        p:Show()
    end

    --- --- drag handle (lazy) ---
    local function MSUF_Tooltip_EnsureDragHandle(parent)
        if tooltipDragHandle then
            --- Re-parent in case tooltip was re-created (shouldn't happen, but safe).
            if tooltipDragHandle:GetParent() ~= parent then
                tooltipDragHandle:SetParent(parent)
            end
            tooltipDragHandle:SetAllPoints(parent)
            return tooltipDragHandle
        end

        local dh = PixelLayoutRegion(CreateFrame("Frame", "MSUF_TooltipDragHandle", parent))
        dh:SetAllPoints(parent)
        dh:EnableMouse(true)
        dh:RegisterForDrag("LeftButton")
        dh:SetFrameLevel((parent.GetFrameLevel and parent:GetFrameLevel() or 0) + 10)

        --- Subtle visual overlay so the user knows it's draggable
        local bg = PixelLayoutRegion(dh:CreateTexture(nil, "OVERLAY"))
        bg:SetAllPoints()
        bg:SetColorTexture(0.2, 0.6, 1.0, 0.12)
        dh._bg = bg

        local label = PixelLayoutRegion(dh:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"))
        label:SetPoint("BOTTOM", dh, "TOP", 0, 2)
        label:SetText(Tr("Drag or arrow keys to reposition"))
        label:SetTextColor(0.4, 0.8, 1.0, 0.9)
        dh._label = label

        dh:SetScript("OnDragStart", function(self)
            if InCombatLockdown and InCombatLockdown() then return end
            self._msufTooltipSuppressClick = true
            MSUF_Tooltip_HideMiniPopup()
            MSUF_Tooltip_SetNudgeTarget(self)
            local p = self:GetParent()
            if p then
                p:SetMovable(true)
                p:SetClampedToScreen(true)
                p:StartMoving()
                self._dragging = true
                Require("MSUF_EM_UndoBeginChange", FILE)("general", "tooltip", "Move")
                -- Written while it moves, like the other movers: combat then keeps the place, Cancel All takes it back.
                self:SetScript("OnUpdate", function() MSUF_Tooltip_SavePosition(p) end)
            end
        end)

        local function StopDrag(self)
            if not self._dragging then return end
            self._dragging = nil
            self:SetScript("OnUpdate", nil)
            local p = self:GetParent()
            p:StopMovingOrSizing()
            p:SetMovable(false)
            if self:IsVisible() then MSUF_Tooltip_SavePosition(p) end
            Require("MSUF_EM_UndoCommitChange", FILE)()
            C_Timer.After(0.05, function()
                if self then self._msufTooltipSuppressClick = nil end
            end)
        end
        dh:SetScript("OnDragStop", StopDrag)
        dh:SetScript("OnHide", StopDrag)

        dh:SetScript("OnMouseDown", function(self, button)
            if button == "LeftButton" then
                MSUF_Tooltip_SetNudgeTarget(self)
            end
        end)

        dh:SetScript("OnMouseUp", function(self, button)
            if button ~= "LeftButton" or self._msufTooltipSuppressClick then return end
            MSUF_Tooltip_ShowMiniPopup(self)
        end)

        dh:Hide()
        tooltipDragHandle = dh
        return dh
    end

    --- --- Edit Mode enter/exit ---
    --- Blizzard-controlled = GameTooltip provider + external anchor. The
    --- Blizzard HUD Tooltip element in MSUF Edit Mode is then the ONLY
    --- tooltip surface — the Blizzard adapter reads this to decide which of
    --- the two tooltip movers exists, never both.
    local function MSUF_Tooltip_IsBlizzardControlled()
        local g = MSUF_GetTooltipGeneral()
        local provider, anchor = MSUF_NormalizeTooltipSettings(g)
        return provider == TOOLTIP_PROVIDER_GAME and anchor == TOOLTIP_ANCHOR_EXTERNAL
    end
    ExportPublic("MSUF_Tooltip_IsBlizzardControlled", MSUF_Tooltip_IsBlizzardControlled)

    local function MSUF_Tooltip_HideEditPreview()
        MSUF_Tooltip_HideMiniPopup()
        if tooltipDragHandle then
            tooltipDragHandle:Hide()
        end
        if tooltipSettingsHandle then
            tooltipSettingsHandle:Hide()
        end
        tooltipEditPreviewActive = false
        --- Hide the tooltip preview (but not if a real tooltip is being shown outside edit mode).
        --- The preview uses placeholder text, so we can safely hide it.
        if MSUF_PlayerInfoFrame then
            panelOwner = nil
            MSUF_PlayerInfoFrame._msufEditPreviewActive = false
            MSUF_PlayerInfoFrame:SetMovable(false)
            MSUF_PlayerInfoFrame:Hide()
        end
    end

    local function MSUF_Tooltip_ShowEditPreview()
        local f = MSUF_GetPlayerInfoFrame()
        if not f then return end

        -- Only a fixed tooltip has a place to drag: the others follow the cursor or Blizzard's tooltip element.
        local _, anchor = MSUF_NormalizeTooltipSettings(MSUF_GetTooltipGeneral())
        if anchor ~= TOOLTIP_ANCHOR_FIXED then
            MSUF_Tooltip_HideEditPreview()
            return
        end

        if tooltipSettingsHandle then
            tooltipSettingsHandle:Hide()
        end

        --- Fill with placeholder content so the user sees size/layout
        panelOwner = nil
        if f.name  then f.name:SetText(Tr("Player Name")) end
        if f.line2 then f.line2:SetText(Tr("Level 80 Human Paladin")) end
        if f.line3 then f.line3:SetText(Tr("Protection Paladin")) end
        if f.line4 then f.line4:SetText(Tr("Alliance")) end
        if f.line5 then f.line5:SetText(Tr("Stormwind City")) end

        --- Position (uses saved pos if available, else style default)
        MSUF_PositionPlayerInfoFrame(f)
        f:Show()

        --- Mark frame as in edit-preview so MSUF_HidePlayerInfoTooltip
        --- restores the preview instead of hiding it.
        f._msufEditPreviewActive = true

        --- Enable drag
        local dh = MSUF_Tooltip_EnsureDragHandle(f)
        dh:Show()
        tooltipEditPreviewActive = true
    end

    --- Expose for CloseAllPositionPopups and external callers
    PublishCompat("MSUF_Tooltip_HideEditPreview", MSUF_Tooltip_HideEditPreview)
    PublishCompat("MSUF_Tooltip_ShowEditPreview", MSUF_Tooltip_ShowEditPreview)

    --- Register as AnyEditMode listener (fires on MSUF and/or Blizzard Edit Mode transitions).
    Require("MSUF_RegisterAnyEditModeListener", FILE)(function(active)
        if active then
            MSUF_Tooltip_ShowEditPreview()
        else
            MSUF_Tooltip_HideEditPreview()
        end
    end)
end
