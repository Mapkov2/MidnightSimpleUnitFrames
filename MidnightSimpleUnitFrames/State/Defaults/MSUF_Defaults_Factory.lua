-- Fresh-install factory construction and factory baseline repairs.
local _, MSUF = ...
local Parts = MSUF.DefaultsParts
local IS_CLASSIC_FAMILY = Parts.IS_CLASSIC_FAMILY
local MSUF_DEFAULTS_GROUP_AURA_SCOPES = Parts.MSUF_DEFAULTS_GROUP_AURA_SCOPES
local MSUF_DEFAULTS_GROUP_SCOPE_KEYS = Parts.MSUF_DEFAULTS_GROUP_SCOPE_KEYS
local MSUF_DEFAULTS_TEXT_SCOPE_KEYS = Parts.MSUF_DEFAULTS_TEXT_SCOPE_KEYS
local MSUF_DEFAULT_BOSS_OFFSET_X = Parts.MSUF_DEFAULT_BOSS_OFFSET_X
local MSUF_DEFAULT_BOSS_OFFSET_Y = Parts.MSUF_DEFAULT_BOSS_OFFSET_Y
local MSUF_Defaults_ApplyPredictionBarBaseline = Parts.MSUF_Defaults_ApplyPredictionBarBaseline
local MSUF_Defaults_CreateCanonicalGroupAuraState = Parts.MSUF_Defaults_CreateCanonicalGroupAuraState
local MSUF_Defaults_CreateFactoryUnitAuras = Parts.MSUF_Defaults_CreateFactoryUnitAuras
local MSUF_Defaults_DeepCopy = Parts.MSUF_Defaults_DeepCopy
local MSUF_Defaults_GetGlobalFontDefault = Parts.MSUF_Defaults_GetGlobalFontDefault
local MSUF_Defaults_GetMenuFontDefault = Parts.MSUF_Defaults_GetMenuFontDefault
local MSUF_Defaults_GetProfilePayload = Parts.MSUF_Defaults_GetProfilePayload
local MSUF_Defaults_NormalizePortraitRenderDB = Parts.MSUF_Defaults_NormalizePortraitRenderDB
local MSUF_Defaults_NormalizeProfileTo60Defaults = Parts.MSUF_Defaults_NormalizeProfileTo60Defaults
local MSUF_FACTORY_DEFAULT_PLAYER_DEFENSIVES_ENABLED = Parts.MSUF_FACTORY_DEFAULT_PLAYER_DEFENSIVES_ENABLED
local MSUF_FACTORY_DEFAULT_PROFILE_COMPACT = Parts.MSUF_FACTORY_DEFAULT_PROFILE_COMPACT
local fresh = Parts.fresh
function fresh.EnsureUnitAlphaDefaults(conf)
    if not conf then  return end
    MSUF.DefaultsSchema.Fill(conf, MSUF.DefaultsSchema.Values.CoreHpBarAlpha001)
    if conf.powerBarBgAlpha == nil then conf.powerBarBgAlpha = conf.hpBgAlpha or 0.85 end
    MSUF.DefaultsSchema.Fill(conf, MSUF.DefaultsSchema.Values.CoreAlphaExcludeTextPortrait002)
end
function fresh.EnsureFreshUnitframeScreenPosition(conf, x, y)
    if type(conf) ~= "table" then return end
    if conf.anchorFrameName == nil and conf.anchorToUnitframe == nil then
        MSUF.DefaultsSchema.Fill(conf, MSUF.DefaultsSchema.Values.FactoryConfAnchorToUnitframe, true)
    end
    if conf.offsetX == nil then conf.offsetX = x end
    if conf.offsetY == nil then conf.offsetY = y end
end
function fresh.EnsureFreshGroupAuraNativeRenderer(conf)
    if type(conf) ~= "table" or type(conf.auras) ~= "table" then return end
    local auras = conf.auras
    MSUF.DefaultsSchema.Fill(auras, MSUF.DefaultsSchema.Values.FreshRenderer)
    if type(auras.blizzardTypes) ~= "table" then auras.blizzardTypes = {} end
    local types = auras.blizzardTypes
    MSUF.DefaultsSchema.Fill(types, MSUF.DefaultsSchema.Values.FreshBuffs)
    MSUF.DefaultsSchema.Fill(auras, MSUF.DefaultsSchema.Values.FreshBlizzardIconSize)
    for _, key in ipairs({ "buff", "debuff", "externals" }) do
        if type(auras[key]) ~= "table" then auras[key] = {} end
        MSUF.DefaultsSchema.Fill(auras[key], MSUF.DefaultsSchema.Values.FreshStrata)
        if key == "buff" then MSUF.DefaultsSchema.Fill(auras[key], MSUF.DefaultsSchema.Values.FreshTrackedStrata) end
        MSUF.DefaultsSchema.Fill(auras[key], MSUF.DefaultsSchema.Values.FreshCooldownSwipeReverse)
        if type(auras[key].blacklist) ~= "table" then auras[key].blacklist = {} end
        if type(auras[key].blacklist.spells) ~= "table" then auras[key].blacklist.spells = {} end
        MSUF.DefaultsSchema.Fill(auras[key].blacklist, MSUF.DefaultsSchema.Values.FreshHidePermanent)
    end
end

function fresh.Bars(db)
    db.bars = db.bars or {}
    MSUF.DefaultsSchema.Fill(db.bars, MSUF.DefaultsSchema.Values.FreshShowAltMana)
    -- Performance baseline: native interpolation is an
    -- explicit visual option, never an implicit cost on a fresh profile.
    MSUF.DefaultsSchema.Fill(db.bars, MSUF.DefaultsSchema.Values.FactoryDbbarsSmoothPowerBar, true)
    --- Not adopted on Classic: its fresh profiles have never carried this key,
    --- and the shared bars stage seeds it to false anyway when it is missing.
    if not IS_CLASSIC_FAMILY then
        MSUF.DefaultsSchema.Fill(db.bars, MSUF.DefaultsSchema.Values.FactoryDbbarsChunkedPowerBar, true)
    end
    MSUF.DefaultsSchema.Fill(db.bars, MSUF.DefaultsSchema.Values.FactoryDbbarsClassPowerSmoothFill, true)
    for _, key in ipairs({ "player", "target", "targettarget", "focustarget", "focus", "pet", "pettarget", "boss", "arena" }) do
        if type(db[key]) == "table" then
            MSUF.DefaultsSchema.Fill(db[key], MSUF.DefaultsSchema.Values.FactoryDbkeySmoothFill, true)
        end
    end
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        if type(db[key]) == "table" then
            MSUF.DefaultsSchema.Fill(db[key], MSUF.DefaultsSchema.Values.FactoryDbkeySmoothFill, true)
            -- Secure headers enforce this cap after a page reset too.
            if key == "gf_raid" then db[key].maxColumns = 8 end
        end
    end
    if type(db.gf_party) ~= "table" then db.gf_party = {} end
    MSUF.DefaultsSchema.Fill(db.gf_party, MSUF.DefaultsSchema.Values.FactoryDbgfpartyEnabled, true)
    if type(db.focustarget) ~= "table" then db.focustarget = {} end
    MSUF.DefaultsSchema.Fill(db.focustarget, MSUF.DefaultsSchema.Values.FactoryDbfocustargetEnabled, true)
    MSUF.DefaultsSchema.Fill(db.bars, MSUF.DefaultsSchema.Values.FreshRoundedFramesEnabled)
end

function fresh.Shell(db)
    -- Factory groups have no local absorb choice, including the compact Forever preset.
    for _, key in ipairs(MSUF_DEFAULTS_GROUP_SCOPE_KEYS) do
        local conf = db[key]
        if type(conf) == "table" then
            conf.healAbsorbEnabled, conf.enableAbsorbBar, conf.absorbTextMode = nil, nil, nil
        end
    end
    --- Fresh-install defaults: status indicators (AFK/DND) off by default
    local g = db.general
    if type(g) == 'table' then
        if type(g.statusIndicators) ~= "table" then g.statusIndicators = {} end
        local si = g.statusIndicators
        MSUF.DefaultsSchema.Fill(si, MSUF.DefaultsSchema.Values.FreshShowAFK)

        --- Fresh-install scaling defaults:
        --- Match Unhalted-style global UI scale: disabled until the user enables it.
        MSUF.DefaultsSchema.Fill(g, MSUF.DefaultsSchema.Values.FreshAnchorToCooldown)
        if type(g.UIScale) ~= "table" then
            g.UIScale = { Enabled = false, Scale = 1.0 }
        else
            MSUF.DefaultsSchema.Fill(g.UIScale, MSUF.DefaultsSchema.Values.FreshEnabled)
        end
        MSUF.DefaultsSchema.Fill(g, MSUF.DefaultsSchema.Values.FactoryGSlashMenuScale, true)
        MSUF.DefaultsSchema.Fill(g, MSUF.DefaultsSchema.Values.FreshMsufUiScale)
        --- English/German use MSUF's highly readable UI face. Other locales
        --- retain Blizzard's locale-specific glyph coverage.
        g.fontKey = MSUF_Defaults_GetGlobalFontDefault()
        MSUF.DefaultsSchema.Fill(g, MSUF.DefaultsSchema.Values.FactoryGBarTexture)
        MSUF.DefaultsSchema.Fill(g, MSUF.DefaultsSchema.Values.FreshUnitTooltipProvider)
        MSUF.DefaultsSchema.Fill(g, MSUF.DefaultsSchema.Values.FactoryG_msufPreviewDragHintExperienced, true)
        -- Start previews clean; the Guides layer is an explicit user choice.
        MSUF.DefaultsSchema.Fill(g, MSUF.DefaultsSchema.Values.FactoryGUnitPreviewGuidesEnabled, true)
        --- Factory Edit Mode baseline: grid on at 36px with snap, backdrop
        --- dimmed to 55%. The compact snapshot predates these tuned values,
        --- so they are set unconditionally over its stale ones.
        MSUF.DefaultsSchema.Fill(g, MSUF.DefaultsSchema.Values.FactoryGEditModeGridEnabled, true)
        --- Factory castbars fill left to right. The snapshot carries the
        --- exporter's own choice, and the nil-key default stays RTL so
        --- existing profiles keep their direction.
        MSUF.DefaultsSchema.Fill(g, MSUF.DefaultsSchema.Values.FactoryGCastbarFillDirection, true)
        --- Factory cleanse border lights up for what the group can dispel,
        --- not for every debuff that carries a dispel type.
        MSUF.DefaultsSchema.Fill(g, MSUF.DefaultsSchema.Values.FactoryGDispelBorderTrigger, true)
        g.menuFontKey = MSUF_Defaults_GetMenuFontDefault()
        MSUF.DefaultsSchema.Fill(g, MSUF.DefaultsSchema.Values.FactoryG_msufFactoryNameShorteningFixed_v1, true)
    end
    MSUF_Defaults_NormalizePortraitRenderDB(db)
end

local function MSUF_Defaults_ApplyFreshInstallOverrides(db)
    if not db then  return end


    MSUF_Defaults_ApplyPredictionBarBaseline(db)

    --- Unified alpha defaults: HP fill opacity, power fill opacity, background
    --- texture opacity, plus opt-in exclusions for informational frame elements.
    --- Group frames still use the HP/background subset plus prediction exclusion.

    fresh.EnsureUnitAlphaDefaults(db.player)
    --- Fresh-install default: player name hidden
    if type(db.player) == "table" then
        MSUF.DefaultsSchema.Fill(db.player, MSUF.DefaultsSchema.Values.FreshShowName)
    end
    fresh.EnsureUnitAlphaDefaults(db.target)
    fresh.EnsureUnitAlphaDefaults(db.focus)
    fresh.EnsureUnitAlphaDefaults(db.focustarget)
    fresh.EnsureUnitAlphaDefaults(db.pettarget)
    fresh.EnsureUnitAlphaDefaults(db.pet)
    fresh.EnsureUnitAlphaDefaults(db.boss)
    fresh.EnsureUnitAlphaDefaults(db.targettarget)
    fresh.EnsureUnitAlphaDefaults(db.tot)
    for _, key in ipairs(MSUF_DEFAULTS_GROUP_SCOPE_KEYS) do
        MSUF.DefaultsSchema.Fill(db[key], MSUF.DefaultsSchema.Values.FreshAlphaExcludePredictionBars)
        --- Raid/Mythic-only sorting toggle, seeded on every group scope like the
        --- GroupFrames PARTY_DEFAULTS so the factory snapshot carries it explicitly.
        MSUF.DefaultsSchema.Fill(db[key], MSUF.DefaultsSchema.Values.FreshSortRolesAcrossRaid)
    end
    --- Older exports may omit screen positions; in that case provide stable
    --- center anchors without touching positions included by the compact export.
    fresh.EnsureFreshUnitframeScreenPosition(db.player, -260, 80)
    fresh.EnsureFreshUnitframeScreenPosition(db.target, 260, 80)
    fresh.EnsureFreshUnitframeScreenPosition(db.focus, 260, 135)
    fresh.EnsureFreshUnitframeScreenPosition(db.focustarget, 260, 180)
    fresh.EnsureFreshUnitframeScreenPosition(db.pettarget, -275, -290)
    fresh.EnsureFreshUnitframeScreenPosition(db.pet, -260, 135)
    fresh.EnsureFreshUnitframeScreenPosition(db.targettarget or db.tot, 260, 225)
    fresh.EnsureFreshUnitframeScreenPosition(db.boss, MSUF_DEFAULT_BOSS_OFFSET_X, MSUF_DEFAULT_BOSS_OFFSET_Y)
    fresh.EnsureFreshGroupAuraNativeRenderer(db.gf_party)
    fresh.EnsureFreshGroupAuraNativeRenderer(db.gf_raid)
    fresh.EnsureFreshGroupAuraNativeRenderer(db.gf_mythicraid)
    --- Factory-only dispel-symbol policy. "Symbol detects" is owned by the
    --- Unit/Group frame roots, not by the Aura lane filter tables. Override
    --- every scope carried by the factory snapshot so a stale local value
    --- cannot mask the shared "Removable by me" baseline.
    if type(db.general) == "table" then
        MSUF.DefaultsSchema.Fill(db.general, MSUF.DefaultsSchema.Values.FactoryDbgeneralUnitDispelSymbolTrigger, true)
    end
    for _, key in ipairs(MSUF_DEFAULTS_TEXT_SCOPE_KEYS) do
        if type(db[key]) == "table" then
            MSUF.DefaultsSchema.Fill(db[key], MSUF.DefaultsSchema.Values.FactoryDbkeyUnitDispelSymbolTrigger, true)
        end
    end
    for _, key in ipairs(MSUF_DEFAULTS_GROUP_SCOPE_KEYS) do
        if type(db[key]) == "table" then
            MSUF.DefaultsSchema.Fill(db[key], MSUF.DefaultsSchema.Values.FactoryDbkeyDispelSymbolTrigger, true)
        end
    end
    fresh.Bars(db)
    fresh.Shell(db)
end

--- Canonical Unit Aura baseline for the one-time 6.0 Aura reset and for the
--- no-payload fallback. Factory profiles apply a separate explicit overlay
--- below so product positioning can evolve without changing hard-cut geometry.
--- Classic stayed on model revision 1: every profile its builds ever saved
--- carries that number, and the sparse-owner repair below only recognises a
--- profile at the revision it is stamped with. Bumping it on Classic would
--- re-run the legacy aura migrations over settled profiles.
local MSUF_FOREVER_HEALTH_UNITS = {
    "player", "target", "targettarget", "focustarget", "focus", "pet", "pettarget", "boss", "arena",
    "gf_party", "gf_raid", "gf_mythicraid",
}

local function MSUF_Defaults_MuteForeverHealth(profileDB, freshFactory)
    if not (MSUF.Client.IsForever) then return end
    local g = profileDB.general
    if type(g) ~= "table" or g._msufForeverMutedHealth_v1 then return end
    -- Unhalted's health fill starts at 80% opacity. Apply that to the Forever
    -- factory; on stored factory profiles only replace the old 90% baseline.
    for i = 1, #MSUF_FOREVER_HEALTH_UNITS do
        local conf = profileDB[MSUF_FOREVER_HEALTH_UNITS[i]]
        if type(conf) == "table" then
            local alpha = tonumber(conf.hpBarAlpha)
            if freshFactory or (g._msufFactoryProfileApplied == true
                and alpha and math.abs(alpha - 0.9) < 0.001) then
                conf.hpBarAlpha = 0.8
            end
        end
    end
    g._msufForeverMutedHealth_v1 = true
end

-- Keep the dark preset available in Options. Only new and reset profiles receive the class palette.
local function ApplyModernFactoryStyle(db)
    local g = db.general
    MSUF.DefaultsSchema.SeedGeneral(g, "base_01")
    g.barMode, g.useClassColors, g.darkMode = "class", true, false
    MSUF.ApplyMutedClassColors(db)
    -- Class-coloured names on the same health fill have no contrast.
    g.nameClassColor, g.nameColorMode = false, "DEFAULT"
    for _, key in ipairs(MSUF_DEFAULTS_TEXT_SCOPE_KEYS) do
        local conf = db[key]
        if type(conf) == "table" then
            conf.healthColorMode = nil
            if conf.nameColorMode == "CLASS" then conf.nameColorMode, conf.nameClassColor = "DEFAULT", false end
        end
    end
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid", "gf_priority" }) do
        local conf = db[key]
        if type(conf) == "table" then
            conf.gfBarMode, conf.healthColorMode = nil, nil
            conf.nameColorMode, conf.nameClassColor = "DEFAULT", false
        end
    end
end

-- Keep the bound tables when Suite supplies the surrounding panels. Its
-- fitter returns a private copy of just the regions it lays out.
function MSUF.DefaultsSchema.FitNewProfile(profile)
    local fit = MSUF.SuiteLink.FitNewProfile
    if fit and profile and profile.general and profile.general._msufFactoryProfileApplied then
        MSUF_Defaults_DeepCopy(profile, fit(profile))
    end
end

-- The screen height the factory places depend on, nil while it is unknown.
local function FactoryScreenHeight()
    local height = UIParent and UIParent.GetHeight and UIParent:GetHeight()
    if not MSUF.Util.IsSecret(height) and type(height) == "number" and height > 0 then return height end
end

-- Match the Modern Raid UI drop at any UI scale (106 pixels on a 1440p display).
-- Only the free anchors move. Attached bars, auras and units follow their owners.
local function PlaceFactoryHUD(db)
    local height = FactoryScreenHeight()
    if not height then return end
    -- Leave 130 units below the detached castbar for the bottom action bars.
    local castBottom = db.general.castbarPlayerOffsetY - db.general.castbarPlayerBarHeight / 2
    local room = math.max(0, math.floor(height / 2 + castBottom) - 130)
    local drop = math.min(math.floor(height * 106 / 1440 + .5), room)
    db.player.offsetY = db.player.offsetY - drop
    db.target.offsetY = db.target.offsetY - drop
    db.arena.offsetY = db.arena.offsetY - drop
    db.general.castbarPlayerOffsetY = db.general.castbarPlayerOffsetY - drop
    return height
end

-- The factory boss and arena bars both use manual widths, no embedded power
-- and the same outside border. The pool snaps height and Y separately.
local Snap = MSUF.Require("MSUF_Snap", "State/Defaults/MSUF_Defaults_Factory.lua")
local function FactoryCastbarDepth(height, offsetY, borderPixels, pixel)
    local heightPixels = math.floor(height / pixel + 0.5)
    local offsetPixels = math.floor(offsetY / pixel + 0.5)
    return (heightPixels - offsetPixels + borderPixels + 3) * pixel
end

-- Lift the whole fresh column only if it fits without moving its neighbours.
-- The factory aura lanes are final here, including Classic's second target row.
local function FitFactoryArenaStack(db, height)
    local slots = MSUF.Client.MaxArenaOpponents
    if slots == 0 or not height then return end
    local _, physicalHeight = GetPhysicalScreenSize()
    if type(physicalHeight) ~= "number" or physicalHeight <= 0 then return end
    local arena, g = db.arena, db.general
    local pixel = height / physicalHeight
    local gap = 4 * pixel
    local thickness = db.bars.barOutlineThickness
    local borderPixels = db.bars.showBarBorder ~= false and thickness > 0
        and math.max(1, math.floor(thickness / pixel + 0.5)) or 0
    local depth = FactoryCastbarDepth(g.arenaCastbarHeight, g.arenaCastbarOffsetY, borderPixels, pixel)
    local clearance = depth + pixel -- allow one pixel for the frame and HP edge rounding
    local span = (1 - slots) * arena.spacing
    local origin = (height - arena.height) / 2
    local bottom = origin + arena.offsetY - span
    if bottom >= clearance then return end
    local width = UIParent:GetWidth()
    if MSUF.Util.IsSecret(width) or type(width) ~= "number" or width <= 0 then return end

    local raid, target, units = db.gf_raid, db.target, db.auras3.perUnit
    local lane = units.arena1.layout
    local left = math.min(width - arena.width, (width - arena.width) / 2 + arena.offsetX)
    local buffLeft = left + lane.buffGroupOffsetX
    local buffTop = lane.buffGroupOffsetY + lane.buffGroupIconSize
    local high = math.max(arena.height, buffTop)
    local minimum, split = clearance, false
    local hpLeft = Snap(UIParent, left, pixel)
    local inset = borderPixels * pixel
    local arenaLeft = math.min(buffLeft, hpLeft - inset)
    local targetRight = (width + target.width) / 2 + Snap(UIParent, target.offsetX, pixel)
    local outline = borderPixels > 0 and thickness or 0
    local targetEdge = targetRight + outline
    if arenaLeft < targetEdge then
        local targetTop = (height + target.height) / 2 + Snap(UIParent, target.offsetY, pixel)
        local targetLow = targetTop - target.height - outline
        -- Where just the target outline reaches the column, only the parts
        -- crossing that edge constrain the gap between consecutive rows.
        if arenaLeft >= targetRight and hpLeft + Snap(UIParent, g.arenaCastbarOffsetX, pixel) >= targetEdge then
            local hpOrigin = Snap(UIParent, origin, pixel)
            local minOffset = targetTop + outline - (hpLeft - inset < targetEdge
                and hpOrigin - inset or origin + lane.buffGroupOffsetY)
            local maxOffset = targetLow - (buffLeft < targetEdge
                and origin + buffTop or hpOrigin + Snap(UIParent, arena.height, pixel) + inset)
                - Snap(UIParent, arena.spacing, pixel)
            local offset = Snap(UIParent, (minOffset + maxOffset) / 2, pixel)
            local rowsBelow = math.min(slots - 1, math.floor((origin + offset - clearance) / -arena.spacing))
            if offset >= minOffset and offset <= maxOffset and rowsBelow > 0 then
                minimum = origin + offset + rowsBelow * arena.spacing
                split = true
            end
        end
        if not split and minimum + span + high > targetTop + g.castbarTargetOffsetY - gap then
            local layout, shared = units.target.layout, units.target.layoutShared
            local rows = math.ceil(shared.maxDebuffs / shared.debuffPerRow)
            minimum = targetTop - target.height + layout.debuffGroupOffsetY
                + rows * layout.debuffGroupIconSize + (rows - 1) * layout.debuffSpacing + clearance
        end
    end
    local y = minimum + span - origin
    local first = origin + Snap(UIParent, y, pixel)
    if first + high > height then return end
    local raidRight = raid.offsetX + raid.maxColumns * (raid.width + raid.spacing) - raid.spacing
    local raidBottom = height + raid.offsetY - raid.unitsPerColumn * (raid.height + raid.spacing) + raid.spacing
    if buffLeft < raidRight + gap and first + high > raidBottom - gap then return end
    if MSUF.Client.SupportsUnit("boss") then
        local boss = db.boss
        local bossLeft = width + boss.offsetX - boss.width - pixel
        local bossBottom = height + Snap(UIParent, boss.offsetY + 4 * boss.spacing, pixel) - boss.height
        local below = Snap(UIParent, bossBottom, pixel)
            - FactoryCastbarDepth(g.bossCastbarHeight, g.bossCastbarOffsetY, borderPixels, pixel)
        local right = left + arena.width
        if right > bossLeft then
            -- A tight gap can consume the rounding allowance. Bound the snapped
            -- top outline, then verify the last HP edge still clears the floor.
            local cap = below - Snap(UIParent, arena.height, pixel) - inset - Snap(UIParent, origin, pixel)
            if y > cap then
                if split then return end -- lowering the column would invalidate the gap
                local last = origin + Snap(UIParent, cap - span, pixel)
                if cap <= arena.offsetY or Snap(UIParent, last, pixel) < minimum - pixel then return end
                y, first = cap, origin + Snap(UIParent, cap, pixel)
            end
        end
        if buffLeft + units.arena1.layoutShared.maxBuffs * lane.buffGroupIconSize > bossLeft
            and first + buffTop > below then return end
        if right + lane.debuffGroupOffsetX > bossLeft
            and first + lane.debuffGroupOffsetY + lane.debuffGroupIconSize > below then return end
    end
    arena.offsetY = y
end

local function MSUF_Defaults_CreateFactoryProfile()
    local tbl = MSUF.DecodeShippedCompactString(MSUF_FACTORY_DEFAULT_PROFILE_COMPACT)
    local payload = MSUF_Defaults_GetProfilePayload(tbl)
    if not payload then return nil end
    local out = {}
    MSUF_Defaults_DeepCopy(out, payload)
    out.general = out.general or {}
    out.bars = out.bars or {}
    out.general._msufFactoryProfileApplied = true
    ApplyModernFactoryStyle(out)
    local height = PlaceFactoryHUD(out)
    if MSUF.Client.IsForever then
        fresh.Shell(out)
        out.bars.manaRegenPause, out.bars.manaGainPulse = true, true
        -- Lift the bottom-left threat plate above the compact Focus name line.
        out.focus.threatIndicatorOffsetY = out.focus.height + 3
        return MSUF.ProfileMigrations.Apply(out)
    end
    -- The shipped profile also seeds Forever's Classic Glass. Other clients
    -- start with Modern, even when a Suite menu skin is available.
    out.general.menuAppearancePreset = "modernMSUF"
    out.general.mapkoSkinMenus = false
    out.general._msufForeverMutedHealth_v1 = nil
    out._msufForeverManaTickDefault_v1, out._msufForeverFiveSecondDefault_v1 = nil, nil
    out.bars.manaRegenPause, out.bars.manaGainPulse = false, false
    MSUF_Defaults_ApplyFreshInstallOverrides(out)
    -- Use the client-specific native Aura model for new profiles.
    out.auras = nil
    out.auras2 = nil
    out.auras3 = MSUF_Defaults_CreateFactoryUnitAuras()
    local groupAuraState = MSUF_Defaults_CreateCanonicalGroupAuraState()
    if type(groupAuraState) == "table" then
        for i = 1, #MSUF_DEFAULTS_GROUP_AURA_SCOPES do
            local scope = MSUF_DEFAULTS_GROUP_AURA_SCOPES[i]
            local state = groupAuraState[scope]
            local conf = type(out[scope]) == "table" and out[scope] or {}
            out[scope] = conf
            if type(state) == "table" then
                conf.auras = state.auras
                -- Reserve the upper line for names and health without changing historical repair defaults.
                if not IS_CLASSIC_FAMILY and (scope == "gf_raid" or scope == "gf_mythicraid") then
                    local buff = conf.auras.buff
                    buff.anchor, buff.x, buff.y = "BOTTOMLEFT", 42, 2
                end
                conf.privateAuras = state.privateAuras
                conf.spellIndicators = state.spellIndicators
            end
        end
    end
    MSUF_Defaults_NormalizeProfileTo60Defaults(out)
    --- The compact snapshot predates the shared Appearance products, and its
    --- Player Defensive container replaces the portrait (portraitIcon = true).
    --- Factory baselines therefore follow the frame portrait shape instead of
    --- inheriting the rectangular legacy fallback.
    if type(out.auras3) == "table" then
        local auraShared = type(out.auras3.shared) == "table" and out.auras3.shared or {}
        out.auras3.shared = auraShared
        local shapes = type(auraShared.appearanceIconShapes) == "table" and auraShared.appearanceIconShapes or {}
        auraShared.appearanceIconShapes = shapes
        MSUF.DefaultsSchema.Fill(shapes, MSUF.DefaultsSchema.Values.CorePlayerDefensives003)
    end
    -- Classic retains its resource, threat and aura rules with the shared HUD geometry.
    if IS_CLASSIC_FAMILY then
        out.bars.powerBarHeight = 7
        out.bars.showAltMana = true
        out.bars.altManaHeight = 6
        -- Leave room for secondary mana with form resources shown.
        out.bars.altManaOffsetY = -14
        for _, key in ipairs({ "player", "target", "focus", "pet", "boss", "arena" }) do
            local conf = out[key]
            if type(conf) == "table" then
                conf.powerBarHeight = (key == "player" or key == "target") and 7 or 6
            end
        end

        for _, key in ipairs({ "gf_party", "gf_raid" }) do
            local conf = out[key]
            local isRaid = key == "gf_raid"
            conf.hpFontSize, conf.threatTextSize = 11, 11
            conf.powerBarEnabled = true
            conf.powerShowTank, conf.powerShowHealer, conf.powerShowDamager = true, true, true
            conf.powerHeight = 6
            -- Reserve the upper line for names/health, the lower line for
            -- auras, and the top edge of party frames for threat percentage.
            conf.nameAnchor, conf.nameOffsetX = "LEFT", 12
            conf.nameOffsetY = isRaid and 8 or 7
            conf.textLeft, conf.textCenter, conf.textRight = "NONE", "NONE", "PERCENT"
            conf.hpOffsetX, conf.hpOffsetY = -12, isRaid and 8 or 7
            local auras = conf.auras
            local debuff = auras.debuff
            debuff.max, debuff.perRow, debuff.spacing = 3, 3, 2
            debuff.dispelBorderMode = "SYMBOL"
            debuff.y = 8
            auras.externals.y = 8
            -- Keep the existing buff highlight beside, rather than over,
            -- the expanded debuff row. All rows clear the six-pixel mana bar.
            auras.buff.anchor, auras.buff.growth = "BOTTOMRIGHT", "LEFTUP"
            auras.buff.x, auras.buff.y = -2, 8
        end

        for _, unit in ipairs({ "player", "target" }) do
            local owner = out.auras3.perUnit[unit]
            local layout, shared = owner.layout, owner.layoutShared
            layout.buffGroupOffsetX, layout.buffGroupOffsetY = 0, 44
            layout.debuffGroupOffsetX, layout.debuffGroupOffsetY = 0, 44
            layout.buffGroupIconSize, layout.debuffGroupIconSize = 26, 26
            layout.buffSpacing, layout.debuffSpacing = 2, 2
            shared.maxDebuffs = unit == "target" and 8 or 6
            shared.debuffPerRow = unit == "target" and 4 or 3
            shared.debuffGrowthX, shared.debuffGrowthY = "LEFT", "UP"
            shared.debuffTypeBorderMode = "SYMBOL"
            shared.useDebuffTypeBorders = true
            -- DEFAULT already sorts own auras first on Classic. Keep all
            -- casters eligible so another player's crowd control can appear.
            shared.debuffSortMethod = "DEFAULT"
        end
    end
    -- Mythic raids start on the Raid layout (owner, 2026-12-29). The snapshot left them to Blizzard's frames, which share
    -- one container with the Raid frames MSUF replaces.
    if MSUF.Client.SupportsGroupKind("mythicraid") then
        out.gf_mythicraid = {}
        MSUF_Defaults_DeepCopy(out.gf_mythicraid, out.gf_raid)
    end
    FitFactoryArenaStack(out, height)
    out._msufFactoryPlayerDefensivesEnabled_v1 = MSUF_FACTORY_DEFAULT_PLAYER_DEFENSIVES_ENABLED
    return MSUF.ProfileMigrations.Apply(out)
end
local function MSUF_Defaults_RepairFactoryNameShortening(db)
    if type(db) ~= "table" then return false end
    local g = type(db.general) == "table" and db.general or nil
    if not (g and g._msufFactoryProfileApplied == true) then return false end

    --- Modern factory snapshots already contain their intended name settings.
    --- A factory marker is provenance for the original seed, not proof that
    --- every value is still factory-owned: users may have customized any of
    --- these fields before this migration marker existed. Complete the
    --- migration without rewriting divergent SavedVariables.
    if g._msufModernFactoryProfile_v1 == true then
        if g._msufModernFactoryNameShortening_v2 == true then return false end
        g._msufModernFactoryNameShortening_v2 = true
        return false
    end

    local looksLikeFactoryShortening = db.shortenNames == true
        and tonumber(g.shortenNameMaxChars) == 8
        and tostring(g.shortenNameClipSide or ""):upper() == "RIGHT"
        and g.shortenNameShowDots == false
    if g._msufFactoryNameShorteningFixed_v1 == true
        and g._msufFactoryScopedNameShorteningFixed_v1 == true then
        return false
    end
    local changed = false
    if g._msufFactoryNameShorteningFixed_v1 ~= true or looksLikeFactoryShortening then
        if looksLikeFactoryShortening then
            db.shortenNames = false
            changed = true
        end
        g._msufFactoryNameShorteningFixed_v1 = true
    end
    if g._msufFactoryScopedNameShorteningFixed_v1 ~= true then
        --- Scoped values have no complete old-factory signature. Preserve them
        --- instead of treating any enabled scope as proof of factory ownership.
        g._msufFactoryScopedNameShorteningFixed_v1 = true
    end
    return changed
end

local function MSUF_Defaults_RepairModernFactoryPlayerStack(db)
    if type(db) ~= "table" then return false end
    local g = type(db.general) == "table" and db.general or nil
    if not (g and g._msufModernFactoryProfile_v1 == true)
        or g._msufModernFactoryPlayerStack_v1 == true then
        return false
    end

    local changed = false
    local player = type(db.player) == "table" and db.player or nil
    --- v23 placed the 16 px Player castbar over the detached 8 px powerbar:
    --- frame bottom -> power Y -6..-14, castbar top -> Y -4. Only repair that
    --- exact factory geometry so a manually moved castbar stays untouched.
    if player
        and player.powerBarDetached == true
        and tonumber(player.detachedPowerBarHeight) == 8
        and tonumber(player.detachedPowerBarOffsetY) == -6
        and tonumber(g.castbarPlayerBarHeight) == 16
        and tonumber(g.castbarPlayerOffsetY) == -48 then
        g.castbarPlayerOffsetY = -64
        changed = true
    end
    g._msufModernFactoryPlayerStack_v1 = true
    return changed
end

local function MSUF_Defaults_RepairModernFactoryNamePresentation(db)
    if type(db) ~= "table" then return false end
    local g = type(db.general) == "table" and db.general or nil
    if not (g and g._msufModernFactoryProfile_v1 == true)
        or g._msufModernFactoryNamePresentation_v1 == true then
        return false
    end

    --- The refreshed embedded factory profile already has these values. Older
    --- profiles may have diverged legitimately, so this one-shot marker must
    --- never act as a broad overwrite transaction.
    g._msufModernFactoryNamePresentation_v1 = true
    return false
end


Parts.FactoryScreenHeight = FactoryScreenHeight
Parts.MSUF_Defaults_CreateFactoryProfile = MSUF_Defaults_CreateFactoryProfile
Parts.MSUF_Defaults_MuteForeverHealth = MSUF_Defaults_MuteForeverHealth
Parts.MSUF_Defaults_RepairFactoryNameShortening = MSUF_Defaults_RepairFactoryNameShortening
Parts.MSUF_Defaults_RepairModernFactoryNamePresentation = MSUF_Defaults_RepairModernFactoryNamePresentation
Parts.MSUF_Defaults_RepairModernFactoryPlayerStack = MSUF_Defaults_RepairModernFactoryPlayerStack
