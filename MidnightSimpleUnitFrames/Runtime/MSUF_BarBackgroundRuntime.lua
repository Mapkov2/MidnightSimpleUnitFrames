--- Runtime/MSUF_BarBackgroundRuntime.lua
--- Runtime bar background tint/texture handling.
--- Shared bar-background runtime helpers with stable exported globals.
---
--- This file applies background color/texture policy to existing health, power,
--- and detached bars. Texture/key resolution is shared with TextureRuntime and
--- callers should use the exported helpers instead of repainting backgrounds
--- directly.

local addonName, MSUF = ...
local FILE = "Runtime/MSUF_BarBackgroundRuntime.lua"
local Require = MSUF.Require
local PixelLayoutRegion = Require("MSUF_PixelLayoutRegion", FILE)
MSUF.Bars = MSUF.Bars or {}
local ExportPublic = MSUF.ExportPublic

local type, tonumber = type, tonumber
local UnitClass = UnitClass
local UnitHealthPercent = UnitHealthPercent
local issecretvalue = issecretvalue
local hasanysecretvalues = hasanysecretvalues
local UF = MSUF.UF or {}
local ReadUnitExistsCached = UF.ReadUnitExistsCached
local ReadUnitIsPlayerCached = UF.ReadUnitIsPlayerCached
local ReadUnitClassCached = UF.ReadUnitClassCached
-- Both load before this file; read once, they serve the per-frame lookups.
local GetClassBarColorFast = Require("MSUF_UFCore_GetClassBarColorFast", FILE)
local GetSettingsCache = Require("MSUF_UFCore_GetSettingsCache", FILE)

do
    --- Legacy compatibility anchor for profiles that referenced an older
    --- cooldown-viewer frame as an external anchor target.
    local LEGACY_CDM_ANCHOR = "EssentialCooldownViewer_MSA_Container"

    local function _CompatCharKey()
        local key = Require("MSUF_GetCharKey", FILE)()
        if type(key) == "string" and key ~= "" then return key end
        local name = UnitName and UnitName("player")
        local realm = GetRealmName and GetRealmName()
        if type(name) == "string" and name ~= "" and type(realm) == "string" and realm ~= "" then
            return name .. "-" .. realm
        end
        return "global"
    end

    local function _CompatProfileKey()
        local active = MSUF_ActiveProfile
        if type(active) == "string" and active ~= "" then return active end
        local gdb = MSUF_GlobalDB
        local charKey = _CompatCharKey()
        local char = gdb and type(gdb.char) == "table" and gdb.char[charKey]
        active = char and char.activeProfile
        if type(active) == "string" and active ~= "" then return active end
        return "Default"
    end

    local function _CompatCache(rootKey)
        local gdb = MSUF_GlobalDB
        local root = gdb and gdb[rootKey]
        if type(root) ~= "table" then return nil end
        local byChar = root[_CompatCharKey()] or root.global
        if type(byChar) ~= "table" then return nil end
        return byChar[_CompatProfileKey()]
    end

    local function _ApplyCompatAnchorCache(anchor)
        if not (anchor and UIParent) then return false end
        local bucket = _CompatCache("externalAnchorCache")
        local cached = type(bucket) == "table"
            and (bucket[LEGACY_CDM_ANCHOR] or bucket.EssentialCooldownViewer)
            or nil
        if type(cached) ~= "table" then return false end
        local x, y = tonumber(cached.x), tonumber(cached.y)
        if not (x and y) then return false end
        local w = tonumber(cached.w) or 1
        local h = tonumber(cached.h) or 1
        if w < 1 then w = 1 end
        if h < 1 then h = 1 end
        anchor:ClearAllPoints()
        anchor:SetSize(w, h)
        anchor:SetPoint("CENTER", UIParent, "CENTER", math.floor(x + 0.5), math.floor(y + 0.5))
        return true
    end

    local function EnsureLegacyCooldownViewerAnchor()
        local anchor = _G[LEGACY_CDM_ANCHOR]
        if not anchor then
            anchor = PixelLayoutRegion(CreateFrame("Frame", LEGACY_CDM_ANCHOR, UIParent))
            _G[LEGACY_CDM_ANCHOR] = anchor
        end
        anchor._msufLegacyCooldownAnchor = true
        if anchor.EnableMouse then anchor:EnableMouse(false) end
        if anchor.SetAlpha then anchor:SetAlpha(0) end
        if not _ApplyCompatAnchorCache(anchor) then
            anchor:ClearAllPoints()
            anchor:SetSize(1, 1)
            anchor:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end
        if anchor.Show then anchor:Show() end
        return anchor
    end
    ExportPublic("MSUF_EnsureLegacyCooldownViewerAnchor", EnsureLegacyCooldownViewerAnchor)

    local function PositionLegacyCooldownViewerAnchor()
        local anchor = EnsureLegacyCooldownViewerAnchor()
        return _ApplyCompatAnchorCache(anchor)
    end
    ExportPublic("MSUF_PositionLegacyCooldownViewerAnchor", PositionLegacyCooldownViewerAnchor)

    EnsureLegacyCooldownViewerAnchor()
end

local EnsureDBSafe = MSUF.Util.EnsureDBSafe

local function MSUF_Clamp01(v)
    if type(v) ~= "number" then v = tonumber(v) end
    if not v then return 0 end
    if v < 0 then return 0 end
    if v > 1 then return 1 end
    return v
end

local MSUF_IsSecretValue = issecretvalue

local function MSUF_HasAnySecretColor(r, g, b)
    if type(hasanysecretvalues) == "function" then
        return hasanysecretvalues(r, g, b) == true
    end
    return MSUF_IsSecretValue(r) or MSUF_IsSecretValue(g) or MSUF_IsSecretValue(b)
end
-- Resolve this capability once. Retail's native predicate already returns an
-- ordinary boolean, so its hot path needs no intermediate Lua call/type gate.
if type(hasanysecretvalues) == "function" then
    MSUF_HasAnySecretColor = hasanysecretvalues
end

MSUF.Bars._DarkTint = function(g, r, gg, b)
    if g and g.darkMode and not g.darkBgCustomColor then
        local br = MSUF_Clamp01(g.darkBgBrightness)
        return r * br, gg * br, b * br
    end
    return r, gg, b
end

-- `general`: the settings of a profile that is not applied (previews); nil reads the active one.
local function MSUF_GetBarBackgroundTintRGBA(general)
    local g = general
    if not g then
        EnsureDBSafe()
        local db = MSUF_DB
        g = db and db.general or {}
    end
    local r, gg, b = MSUF.Bars._DarkTint(g, MSUF_Clamp01(g.classBarBgR), MSUF_Clamp01(g.classBarBgG), MSUF_Clamp01(g.classBarBgB))
    return r, gg, b, MSUF_Clamp01(type(g.classBarBgA) == "number" and g.classBarBgA or 1)
end
ExportPublic("MSUF_GetBarBackgroundTintRGBA", MSUF_GetBarBackgroundTintRGBA)

local function MSUF_GetPowerBarBackgroundTintRGBA(general)
    local g = general
    if not g then
        EnsureDBSafe()
        local db = MSUF_DB
        g = db and db.general or {}
    end
    local ar, ag, ab = g.powerBarBgColorR, g.powerBarBgColorG, g.powerBarBgColorB
    if type(ar) ~= "number" or type(ag) ~= "number" or type(ab) ~= "number" then
        return MSUF_GetBarBackgroundTintRGBA(g)
    end
    local r, gg, b = MSUF.Bars._DarkTint(g, MSUF_Clamp01(ar), MSUF_Clamp01(ag), MSUF_Clamp01(ab))
    return r, gg, b, MSUF_Clamp01(type(g.powerBarBgColorA) == "number" and g.powerBarBgColorA or 1)
end
ExportPublic("MSUF_GetPowerBarBackgroundTintRGBA", MSUF_GetPowerBarBackgroundTintRGBA)

local BLIZZARD_COOLDOWN_VIEWER_FRAMES = {
    EssentialCooldownViewer = true,
    UtilityCooldownViewer = true,
    BuffIconCooldownViewer = true,
}

local function MSUF_IsBlizzardCooldownViewerFrameName(frameName)
    return BLIZZARD_COOLDOWN_VIEWER_FRAMES[frameName] == true
end
ExportPublic("MSUF_IsBlizzardCooldownViewerFrameName", MSUF_IsBlizzardCooldownViewerFrameName)

local function MSUF_GetEffectiveCooldownFrame(frameName)
    if not MSUF_IsBlizzardCooldownViewerFrameName(frameName) then
        return frameName and _G[frameName] or nil
    end
    -- First-party: the MSUF Suite's bar of that name wins over every provider.
    -- Utility and Tracked Buffs have no other provider: without the Suite's
    -- bar, callers fall back to Blizzard's viewer. The providers are read by
    -- global name on each call: the Suite and the anchor integrations publish
    -- them after this file loads, and a bare read costs no function call.
    local getSuiteAnchor = MSUF_GetSuiteCooldownAnchor
    local suiteAnchor = type(getSuiteAnchor) == "function" and getSuiteAnchor(frameName) or nil
    if suiteAnchor then return suiteAnchor end
    if frameName == "EssentialCooldownViewer" then
        -- Tried in order; the Suite bar above wins over all of them.
        local getAnchor = MSUF_GetArcUICooldownAnchor
        local anchor = type(getAnchor) == "function" and getAnchor() or nil
        if anchor then return anchor end
        getAnchor = MSUF_GetSkironCooldownAnchorProxy
        anchor = type(getAnchor) == "function" and getAnchor() or nil
        if anchor then return anchor end
        getAnchor = MSUF_GetCoolinatorCooldownAnchor
        anchor = type(getAnchor) == "function" and getAnchor() or nil
        if anchor then return anchor end
        getAnchor = MSUF_GetEllesmereCooldownAnchor
        anchor = type(getAnchor) == "function" and getAnchor() or nil
        if anchor then return anchor end
    end
    return nil
end
ExportPublic("MSUF_GetEffectiveCooldownFrame", MSUF_GetEffectiveCooldownFrame)

local _MSUF_BgKeyCache = {}
local function _MSUF_GetBgKeys(prefix)
    local k = _MSUF_BgKeyCache[prefix]
    if k then return k end
    k = {
        r   = "_msuf" .. prefix .. "BgR",
        g   = "_msuf" .. prefix .. "BgG",
        b   = "_msuf" .. prefix .. "BgB",
        a   = "_msuf" .. prefix .. "BgA",
    }
    _MSUF_BgKeyCache[prefix] = k
    return k
end

--- Pre-warm the known prefixes so the runtime path does not allocate keys.
local HP_BG_KEYS = _MSUF_GetBgKeys("HP")
local POWER_BG_KEYS = _MSUF_GetBgKeys("Power")
local FRAME_BG_KEYS = _MSUF_GetBgKeys("Frame")

local function _MSUF_ApplyBgColor(frame, t, prefix, cr, cg, cb, ca, colorSecret, force, keys)
    if not t then return end
    local k = keys or _MSUF_GetBgKeys(prefix)
    if colorSecret == true then
        -- Blizzard permits secret VertexColor arguments on SetVertexColor.
        -- Forward opaque values without Lua comparisons and keep them out of
        -- the plain-value cache so a later repaint cannot compare against one.
        t:SetVertexColor(cr, cg, cb, ca)
        frame[k.r], frame[k.g], frame[k.b], frame[k.a] = nil, nil, nil, nil
        return
    end
    if force == true or frame[k.r] ~= cr or frame[k.g] ~= cg or frame[k.b] ~= cb or frame[k.a] ~= ca then
        t:SetVertexColor(cr, cg, cb, ca)
        frame[k.r], frame[k.g], frame[k.b], frame[k.a] = cr, cg, cb, ca
    end
end

local FLAT_HEALTH_BACKGROUND = "interface\\buttons\\white8x8"

local function BindBackgroundTexture(region, texture)
    local path = region._msufHealthBackground and type(texture) == "string" and texture:lower():gsub("/", "\\")
    if path == FLAT_HEALTH_BACKGROUND or path == FLAT_HEALTH_BACKGROUND .. ".blp" then
        -- The opaque 8x8 art can sample transparent padding on stretched bars.
        region:SetTexture(texture, "CLAMP", "CLAMP", "NEAREST")
    else
        region:SetTexture(texture)
    end
    region._msufBgTexture, region._msufBgColorTexture = texture, nil
end
MSUF.Bars.BindBackgroundTexture = BindBackgroundTexture

local function _MSUF_ApplyBgToTexture(frame, tex, t, prefix, cr, cg, cb, ca, colorSecret, force)
    if not t or not tex then return end
    if t._msufBgTexture ~= tex or t._msufBgColorTexture == true then
        BindBackgroundTexture(t, tex)
        force = true
    end
    _MSUF_ApplyBgColor(frame, t, prefix, cr, cg, cb, ca, colorSecret, force)
end

MSUF.Bars._MatchHPColor = function(frame, gen, cache, defR, defG, defB)
    local fr, fg, fb = frame.hpBar:GetStatusBarColor()
    local colorSecret = MSUF_HasAnySecretColor(fr, fg, fb)
    if colorSecret then
        if MSUF.Client.CanUseColor and not MSUF.Client.CanUseColor(fr, fg, fb) then return defR, defG, defB, false end
        -- GetStatusBarColor may return secret VertexColor values in Midnight.
        -- They can be forwarded to SetVertexColor, but Lua must not compare,
        -- clamp, cache, or multiply them. A dark tint needs multiplication, so
        -- retain the already-compiled dark background in that one case.
        if gen and gen.darkMode and not gen.darkBgCustomColor then
            return defR, defG, defB, false
        end
        return fr, fg, fb, true
    end
    if type(fr) ~= "number" or type(fg) ~= "number" or type(fb) ~= "number" then return defR, defG, defB end
    if gen and gen.darkMode and not gen.darkBgCustomColor then
        local br = (cache and cache.darkBgBrightness) or gen.darkBgBrightness
        if type(br) == "number" then
            if br < 0 then br = 0 elseif br > 1 then br = 1 end
            fr, fg, fb = fr * br, fg * br, fb * br
        end
    end
    return MSUF_Clamp01(fr), MSUF_Clamp01(fg), MSUF_Clamp01(fb), false
end

local _MSUF_PlayerClassToken
local function _MSUF_GetPlayerClassToken()
    if _MSUF_PlayerClassToken then return _MSUF_PlayerClassToken end
    if not UnitClass then return nil end
    local _, classToken = UnitClass("player")
    if MSUF_IsSecretValue(classToken) or type(classToken) ~= "string" or classToken == "" then
        return nil
    end
    _MSUF_PlayerClassToken = classToken
    return classToken
end

MSUF.Bars._ClassBackgroundColor = function(frame, defR, defG, defB)
    if not frame then return defR, defG, defB end
    local unit = frame.MSUFUnitKey or frame.unit
    local classToken

    --- Midnight/Beta: UnitGUID can be a secret string. Do not cache or compare it
    --- in Lua; resolve the class directly instead.
    frame._msufBarBgClassGuid = nil

    -- A player unit owns a meaningful class color. NPC, pet, boss, missing, and
    -- secret units deliberately fall back to the local player's class so the
    -- option remains visibly useful for every unit-frame type.
    local boundUnitUsable = unit ~= nil
    if boundUnitUsable then
        local exists, known = ReadUnitExistsCached(frame, unit)
        boundUnitUsable = known == true and exists == true
    end
    if boundUnitUsable then
        local isPlayer, known = ReadUnitIsPlayerCached(frame, unit)
        if known == true and isPlayer == true then
            local _
            _, classToken = ReadUnitClassCached(frame, unit)
        end
    end

    if MSUF_IsSecretValue(classToken) then classToken = nil end
    if not classToken then classToken = _MSUF_GetPlayerClassToken() end
    frame._msufBarBgClassToken = classToken
    if not classToken then return defR, defG, defB end

    local r, g, b = GetClassBarColorFast(classToken)
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then
        return MSUF_Clamp01(r), MSUF_Clamp01(g), MSUF_Clamp01(b)
    end

    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken]
    if color then
        return MSUF_Clamp01(color.r), MSUF_Clamp01(color.g), MSUF_Clamp01(color.b)
    end
    return defR, defG, defB
end

local function _MSUF_ResolveGlobalBackgroundAlpha(cache, bars)
    local alpha = cache and cache.barBackgroundAlpha
    if type(alpha) == "number" then return MSUF_Clamp01(alpha) end
    local percent = bars and bars.barBackgroundAlpha
    if type(percent) == "number" then return MSUF_Clamp01(percent / 100) end
    return 0.9
end

local HEALTH_BACKGROUND_COLOR_MODES = {
    custom = true,
    match_health = true,
    class = true,
    health_gradient = true,
}

local function _MSUF_ResolveHealthBackgroundColorMode(frame, cache, gen)
    local health = frame and frame.MSUFSpec and frame.MSUFSpec.health
    local mode = health and health.backgroundColorMode
    if HEALTH_BACKGROUND_COLOR_MODES[mode] == true then return mode end
    if health and health.backgroundClassColor == true then return "class" end
    if health and health.backgroundMatchHealth == true then return "match_health" end
    if (cache and cache.barBgClassColor) or (gen and gen.barBgClassColor) then return "class" end
    if (cache and cache.barBgMatchHPColor) or (gen and gen.barBgMatchHPColor) then return "match_health" end
    return "custom"
end

local function _MSUF_ResolveHealthBackgroundRGBA(frame, cache, gen, bars)
    local r, gg, b, a, colorSecret
    if cache then
        r, gg, b, a = cache.barBgTintR, cache.barBgTintG, cache.barBgTintB, cache.barBgTintA
    else
        r, gg, b, a = MSUF_GetBarBackgroundTintRGBA()
    end

    local colorMode = _MSUF_ResolveHealthBackgroundColorMode(frame, cache, gen)
    if colorMode == "class" then
        r, gg, b = MSUF.Bars._ClassBackgroundColor(frame, r, gg, b)
    elseif colorMode == "match_health" and frame and frame.hpBar and frame.hpBar.GetStatusBarColor then
        r, gg, b, colorSecret = MSUF.Bars._MatchHPColor(frame, gen, cache, r, gg, b)
    end

    -- Compiled specs own the final per-unit opacity. The cache alpha is already
    -- resolved too, so neither value may be multiplied again during a repaint.
    local healthBg = frame and frame.MSUFSpec and frame.MSUFSpec.health
        and frame.MSUFSpec.health.background
    -- Explicit scoped colors survive texture and palette refreshes.
    if colorMode == "custom" and healthBg and healthBg.override then
        r, gg, b = healthBg.r, healthBg.g, healthBg.b
    end
    if healthBg and type(healthBg.a) == "number" then
        a = healthBg.a
    elseif not cache then
        a = MSUF_Clamp01(type(a) == "number" and a or 1) * _MSUF_ResolveGlobalBackgroundAlpha(nil, bars)
    end
    return r, gg, b, a, colorSecret
end

local function MSUF_GetEffectiveHealthBarBackgroundTintRGBA(frame)
    EnsureDBSafe()
    local cache = GetSettingsCache()
    local gen = (cache and cache.generalRef) or (MSUF_DB and MSUF_DB.general)
    local bars = (cache and cache.barsRef) or (MSUF_DB and MSUF_DB.bars)
    return _MSUF_ResolveHealthBackgroundRGBA(frame, cache, gen, bars)
end
ExportPublic("MSUF_GetEffectiveHealthBarBackgroundTintRGBA", MSUF_GetEffectiveHealthBarBackgroundTintRGBA)

-- Refresh only a dynamic health-background color. Geometry remains owned by
-- the Health element, while this runtime owns texture tint caches and the
-- secret-safe VertexColor pass-through used by both dynamic color modes.
local MSUF_RefreshHealthBarBackgroundColor
local RefreshHealthGradientBackgroundCompiled
local RefreshHealthGradientBackgroundValue
local hasCaps, caps = MSUF.Client.HasSecretCaps, MSUF.Client.SecretCaps

-- Configuration/texture owners call this after applying a spec. Reuse one
-- frame-owned plan; no tables or closures are created by a health value tick.
local function CompileHealthBackgroundPlan(frame, alphaOverride)
    if not frame then return end
    local health = frame.MSUFSpec and frame.MSUFSpec.health
    if not (health and health.backgroundColorMode == "health_gradient" and frame.hpBarBG) then
        frame._msufHealthBackgroundRefresh = MSUF_RefreshHealthBarBackgroundColor
        frame._msufHealthBackgroundRefreshValue = MSUF_RefreshHealthBarBackgroundColor
        return
    end
    local common = MSUF.UFBarTextCommon
    if common and common.PrepareHealthGradientCurve then
        local curve, channels = common.PrepareHealthGradientCurve(health)
        frame._msufHealthGradientCurve, frame._msufHealthGradientChannels = curve, channels
        frame._msufHealthGradientReadPercent = channels and channels.ReadHealthPercent
        frame._msufHealthGradientReadOpaque = channels and channels.ReadUnit
    end
    local readPercent, readOpaque = frame._msufHealthGradientReadPercent, frame._msufHealthGradientReadOpaque
    if not (readPercent and readOpaque) then
        frame._msufHealthBackgroundRefresh = MSUF_RefreshHealthBarBackgroundColor
        frame._msufHealthBackgroundRefreshValue = MSUF_RefreshHealthBarBackgroundColor
        return
    end
    local background = health.background
    local alpha = type(alphaOverride) == "number" and alphaOverride or (background and background.a)
    if type(alpha) ~= "number" then alpha = frame.MSUFSpec.backgroundAlpha or 0.9 end
    local clampedAlpha = MSUF_Clamp01(alpha)
    if clampedAlpha <= 0 then
        frame._msufHealthBackgroundRefresh = MSUF_RefreshHealthBarBackgroundColor
        frame._msufHealthBackgroundRefreshValue = MSUF_RefreshHealthBarBackgroundColor
        return
    end
    local plan = frame._msufHealthBackgroundPlan
    if not plan then
        plan = {}
        frame._msufHealthBackgroundPlan = plan
    end
    plan.texture, plan.alpha = frame.hpBarBG, clampedAlpha
    plan.readPercent, plan.readOpaque = readPercent, readOpaque
    local ch = frame._msufHealthGradientChannels
    plan.percentCurve = ch and ch.percentCurve
    plan.linearPercent = ch and ch.linear == true
    if ch and ch.rCurve and ch.gCurve and not ch.bCurve and not ch.gFromR and not ch.bFromR and not ch.bFromG then
        plan.rc, plan.gc, plan.constB = ch.rCurve, ch.gCurve, ch.b
    else
        plan.rc, plan.gc, plan.constB = nil, nil, nil
    end
    plan.readGradient = common and common.GradientColor
    plan.foregroundGradient = health.mode == "gradient"
    frame._msufHealthBackgroundRefresh = RefreshHealthGradientBackgroundCompiled
    -- Only Health's percent-value lane has a fresh sample and no calculator.
    -- Other callers keep the full provenance/stash contract above.
    frame._msufHealthBackgroundRefreshValue = plan.foregroundGradient
        and RefreshHealthGradientBackgroundCompiled or RefreshHealthGradientBackgroundValue
end
MSUF.Bars.CompileHealthBackgroundPlan = CompileHealthBackgroundPlan

local function MSUF_RefreshHealthGradientBackground(frame, event, unit, hp, maxHP, calc, force, percentReady, percentSecret)
    if not frame then return false end
    local health = frame.MSUFSpec and frame.MSUFSpec.health
    -- Health.Apply selects this lane. Keep the live mode check: callers may
    -- edit a spec in place before the next Apply, including disabling it.
    if not health or health.backgroundColorMode ~= "health_gradient" then
        return MSUF_RefreshHealthBarBackgroundColor(frame, event, unit, hp, maxHP, calc, force)
    end
    local background = frame.hpBarBG or frame.healthBg or frame.bg
    if not background then return false end
    local r, gg, b, a, colorSecret
    if health.mode == "gradient" and frame._msufGradStashAt ~= nil then
        -- Foreground and background share one native curve evaluation. Only
        -- the plain freshness sentinel may be inspected, never the RGB.
        r, gg, b = frame._msufGradStashR, frame._msufGradStashG, frame._msufGradStashB
    elseif percentSecret ~= nil and percentReady == true and not calc
        and frame._msufHealthGradientReadPercent then
        -- Only Health's direct background lane supplies percentSecret: it has
        -- already validated this fresh native sample and its unit. Other
        -- callers retain GradientColor's complete public contract below.
        local reader = percentSecret and frame._msufHealthGradientReadOpaque or frame._msufHealthGradientReadPercent
        r, gg, b = reader(unit, hp)
    else
        local common = MSUF.UFBarTextCommon
        local gradientColor = common and common.GradientColor
        if type(gradientColor) ~= "function" then return false end
        r, gg, b = gradientColor(unit or frame.MSUFUnitKey or frame.unit, calc, frame, hp, maxHP, event, percentReady)
    end
    colorSecret = MSUF_HasAnySecretColor(r, gg, b)
    if colorSecret ~= true
        and (type(r) ~= "number" or type(gg) ~= "number" or type(b) ~= "number") then
        return false
    end
    local healthBg = health.background
    a = healthBg and healthBg.a
    if type(a) ~= "number" then
        a = frame.MSUFSpec and frame.MSUFSpec.backgroundAlpha or 0.9
    end
    -- Read the ordinary input each time so in-place alpha edits and spec
    -- replacement remain immediate. Only the clamped result is cached.
    if frame._msufHealthBgAlphaInput ~= a then
        frame._msufHealthBgAlphaInput = a
        frame._msufHealthBgAlpha = MSUF_Clamp01(a)
    end
    a = frame._msufHealthBgAlpha

    if frame.hpBarBG then
        -- Health owns a fixed set of tint fields. The common tick needs no
        -- prefix/key lookup or general painter call; legacy regions below do.
        if colorSecret == true then
            background:SetVertexColor(r, gg, b, a)
            frame._msufHPBgR, frame._msufHPBgG, frame._msufHPBgB, frame._msufHPBgA = nil, nil, nil, nil
        elseif force == true or frame._msufHPBgR ~= r or frame._msufHPBgG ~= gg
            or frame._msufHPBgB ~= b or frame._msufHPBgA ~= a then
            background:SetVertexColor(r, gg, b, a)
            frame._msufHPBgR, frame._msufHPBgG, frame._msufHPBgB, frame._msufHPBgA = r, gg, b, a
        end
    else
        _MSUF_ApplyBgColor(frame, background, "Frame", r, gg, b, a, colorSecret, force, FRAME_BG_KEYS)
    end
    return true
end
MSUF.Bars.RefreshHealthGradientBackground = MSUF_RefreshHealthGradientBackground

-- hot path: kept whole (perf rule)
RefreshHealthGradientBackgroundCompiled = function(frame, event, unit, hp, maxHP, calc, force, percentReady, percentSecret)
    local plan = frame._msufHealthBackgroundPlan
    local r, gg, b
    if plan.foregroundGradient and frame._msufGradStashAt ~= nil then
        r, gg, b = frame._msufGradStashR, frame._msufGradStashG, frame._msufGradStashB
    elseif percentReady == true and percentSecret ~= nil and not calc then
        local read = percentSecret and plan.readOpaque or plan.readPercent
        r, gg, b = read(unit, hp)
    else
        -- Identity/calculator updates still resolve current health through
        -- the existing reader, while tint and texture use the prepared plan.
        local read = plan.readGradient
        if type(read) ~= "function" then return false end
        r, gg, b = read(unit or frame.MSUFUnitKey or frame.unit, calc, frame, hp, maxHP, event, percentReady)
    end
    -- Keep the native sink inline in the selected value route. Sharing the
    -- public painter here would reintroduce a Lua call for every health tick.
    local secret = MSUF_HasAnySecretColor(r, gg, b)
    if secret ~= true and (type(r) ~= "number" or type(gg) ~= "number" or type(b) ~= "number") then return false end
    local a = plan.alpha
    if secret == true then
        plan.texture:SetVertexColor(r, gg, b, a)
        frame._msufHPBgR, frame._msufHPBgG, frame._msufHPBgB, frame._msufHPBgA = nil, nil, nil, nil
    elseif force == true or frame._msufHPBgR ~= r or frame._msufHPBgG ~= gg
        or frame._msufHPBgB ~= b or frame._msufHPBgA ~= a then
        plan.texture:SetVertexColor(r, gg, b, a)
        frame._msufHPBgR, frame._msufHPBgG, frame._msufHPBgB, frame._msufHPBgA = r, gg, b, a
    end
    return true
end

-- Bound by the same cold owner as the general painter. Health calls this only
-- with its fresh percent sample; source selection is already settled. Keep the
-- small native sink inline so the hot lane does not add another painter call.
-- hot path: kept whole (perf rule)
RefreshHealthGradientBackgroundValue = function(frame, event, unit, hp, maxHP, calc, force, percentReady, percentSecret)
    local plan = frame._msufHealthBackgroundPlan
    local r, gg, b
    if percentSecret then
        local rc = plan.rc
        if rc and UnitHealthPercent then
            r = UnitHealthPercent(unit, true, rc)
            gg = UnitHealthPercent(unit, true, plan.gc)
            b = plan.constB
            if issecretvalue(r) == true or issecretvalue(gg) == true then
                plan.texture:SetVertexColor(r, gg, b, plan.alpha)
                frame._msufHPBgR, frame._msufHPBgG, frame._msufHPBgB, frame._msufHPBgA = nil, nil, nil, nil
                return true
            end
            if type(r) ~= "number" or type(gg) ~= "number" then return false end
        else
            local curve = plan.percentCurve
            -- Only this lane receives Health's fresh 0..100 sample. Keep
            -- qualified results opaque all the way to the native color sink.
            local scalar = curve and hasCaps(hp, caps.Scalar)
            if scalar then
                local color = curve:Evaluate(hp)
                r, gg, b = color.r, color.g, color.b
            else
                r, gg, b = plan.readOpaque(unit, hp)
            end
            if scalar or MSUF_HasAnySecretColor(r, gg, b) == true then
                plan.texture:SetVertexColor(r, gg, b, plan.alpha)
                frame._msufHPBgR, frame._msufHPBgG, frame._msufHPBgB, frame._msufHPBgA = nil, nil, nil, nil
                return true
            end
            if type(r) ~= "number" or type(gg) ~= "number" or type(b) ~= "number" then return false end
        end
    else
        r, gg, b = plan.readPercent(unit, hp)
        if plan.linearPercent then
            if r == nil then return false end
        else
            if MSUF_HasAnySecretColor(r, gg, b) == true then
                plan.texture:SetVertexColor(r, gg, b, plan.alpha)
                frame._msufHPBgR, frame._msufHPBgG, frame._msufHPBgB, frame._msufHPBgA = nil, nil, nil, nil
                return true
            end
            if type(r) ~= "number" or type(gg) ~= "number" or type(b) ~= "number" then return false end
        end
    end
    local a = plan.alpha
    if force == true or frame._msufHPBgR ~= r or frame._msufHPBgG ~= gg
        or frame._msufHPBgB ~= b or frame._msufHPBgA ~= a then
        plan.texture:SetVertexColor(r, gg, b, a)
        frame._msufHPBgR, frame._msufHPBgG, frame._msufHPBgB, frame._msufHPBgA = r, gg, b, a
    end
    return true
end

MSUF_RefreshHealthBarBackgroundColor = function(frame, event, unit, hp, maxHP, calc, force, percentReady)
    if not frame then return false end
    local health = frame.MSUFSpec and frame.MSUFSpec.health
    if health and health.backgroundColorMode == "health_gradient" then
        return MSUF_RefreshHealthGradientBackground(frame, event, unit, hp, maxHP, calc, force, percentReady)
    end
    local colorMode = health and health.backgroundColorMode
    if colorMode ~= "match_health" then colorMode = _MSUF_ResolveHealthBackgroundColorMode(frame) end
    if colorMode ~= "match_health" then return false end
    local background = frame.hpBarBG or frame.healthBg or frame.bg
    if not background or not (frame.hpBar and frame.hpBar.GetStatusBarColor) then return false end

    local cache = GetSettingsCache()
    local gen = (cache and cache.generalRef) or (MSUF_DB and MSUF_DB.general)
    local bars = (cache and cache.barsRef) or (MSUF_DB and MSUF_DB.bars)
    local r, gg, b, a, colorSecret = _MSUF_ResolveHealthBackgroundRGBA(frame, cache, gen, bars)
    local keys = frame.hpBarBG and HP_BG_KEYS or FRAME_BG_KEYS
    if colorSecret == true then
        background:SetVertexColor(r, gg, b, a)
        frame[keys.r], frame[keys.g], frame[keys.b], frame[keys.a] = nil, nil, nil, nil
    else
        _MSUF_ApplyBgColor(frame, background, frame.hpBarBG and "HP" or "Frame",
            r, gg, b, a, false, force, keys)
    end
    return true
end
ExportPublic("MSUF_RefreshHealthBarBackgroundColor", MSUF_RefreshHealthBarBackgroundColor)
MSUF.Bars.RefreshHealthBarBackgroundColor = MSUF_RefreshHealthBarBackgroundColor

local function ResolvePowerBarBackgroundRGBA(frame, spec, cache, gen, bars)
    local pr, pg, pb, pa
    if cache then
        pr, pg, pb, pa = cache.powerBgTintR, cache.powerBgTintG, cache.powerBgTintB, cache.powerBgTintA
    else
        pr, pg, pb, pa = MSUF_GetPowerBarBackgroundTintRGBA()
    end
    local powerBg = spec and spec.power and spec.power.background
    if powerBg and type(powerBg.a) == "number" then
        pa = powerBg.a
    elseif not cache then
        pa = MSUF_Clamp01(type(pa) == "number" and pa or 1) * _MSUF_ResolveGlobalBackgroundAlpha(nil, bars)
    end

    local powerColorSecret
    if (cache and cache.powerBarBgMatchHPColor
        or (gen and (gen.powerBarBgMatchHPColor or gen.powerBarBgMatchBarColor))
        or (bars and bars.powerBarBgMatchBarColor))
        and frame.hpBar and frame.hpBar.GetStatusBarColor then
        pr, pg, pb, powerColorSecret = MSUF.Bars._MatchHPColor(frame, gen, cache, pr, pg, pb)
    end
    return pr, pg, pb, pa, powerColorSecret
end

local function MSUF_RefreshPowerBarBackgroundColor(frame, force)
    if not (frame and frame.powerBarBG) then return false end
    local cache = GetSettingsCache()
    local gen = (cache and cache.generalRef) or (MSUF_DB and MSUF_DB.general)
    local bars = (cache and cache.barsRef) or (MSUF_DB and MSUF_DB.bars)
    local pr, pg, pb, pa, powerColorSecret = ResolvePowerBarBackgroundRGBA(frame, frame.MSUFSpec, cache, gen, bars)
    _MSUF_ApplyBgColor(frame, frame.powerBarBG, "Power", pr, pg, pb, pa, powerColorSecret, force, POWER_BG_KEYS)
    return true
end
MSUF.Bars.RefreshPowerBarBackgroundColor = MSUF_RefreshPowerBarBackgroundColor

local function SyncHealthBackgroundAlphaZero(frame, spec, a)
    if (issecretvalue and issecretvalue(a)) or type(a) ~= "number" then return end
    if a <= 0 then
        frame._msufHealthBackgroundAlphaZero = true
        frame._msufHealthBackgroundNeedsValue = false
        frame._msufHealthBackgroundGradient = false
        frame._msufHealthBackgroundColorDynamic = false
        frame._msufHealthBgDynamic = false
        frame._msufHealthRuntimeColorUpdateEnabled = frame._msufHealthRuntimeColorEnabled == true
        frame._msufHealthHasGradient = frame._msufHealthRuntimeGradient == true
        frame._msufHealthBackgroundRefresh = MSUF_RefreshHealthBarBackgroundColor
        frame._msufHealthBackgroundRefreshValue = MSUF_RefreshHealthBarBackgroundColor
        local hbg = frame.healthBackgroundBar
        if hbg then
            if hbg.SetMinMaxValues then hbg:SetMinMaxValues(0, 100) end
            if hbg.SetValue then hbg:SetValue(100) end
            hbg._msufHealthMissingMinMax = 100
            hbg._msufHealthMissingValue = nil
            hbg._msufHealthMissingUnit = nil
            if frame._msufGFDeadBgState ~= true and hbg.Hide then hbg:Hide() end
        end
        return
    end
    if not frame._msufHealthBackgroundAlphaZero then return end
    frame._msufHealthBackgroundAlphaZero = nil
    local bgColorMode = frame._msufHealthBackgroundColorMode
        or (spec and spec.health and spec.health.backgroundColorMode)
    local bgGrad = bgColorMode == "health_gradient"
    local bgDyn = bgGrad or bgColorMode == "match_health"
    frame._msufHealthBackgroundGradient = bgGrad
    frame._msufHealthBackgroundColorDynamic = bgDyn
    frame._msufHealthBgDynamic = bgDyn
    frame._msufHealthRuntimeColorUpdateEnabled = frame._msufHealthRuntimeColorEnabled == true or bgDyn
    frame._msufHealthHasGradient = frame._msufHealthRuntimeGradient == true or bgGrad
    CompileHealthBackgroundPlan(frame, a)
    if frame.healthBackgroundBar and frame.healthBackgroundBar.Show then
        frame.healthBackgroundBar:Show()
    end
    if frame._msufHealthBackgroundFillMissing == true then
        frame._msufHealthBackgroundNeedsValue = true
        local healthEl = MSUF.UF and MSUF.UF.elements and MSUF.UF.elements.Health
        local unit = frame.MSUFUnitKey or frame.unit
        if healthEl and healthEl.Update and unit then
            healthEl.Update(frame, "MSUF_BACKGROUND_VISUAL", unit)
        end
    end
end

local function SyncPowerBackgroundAlphaZero(frame, spec, pa)
    if (issecretvalue and issecretvalue(pa)) or type(pa) ~= "number" then return end
    local pHidden = pa <= 0
    local wasHidden = frame._msufPowerBgAlphaZero == true
    frame._msufPowerBgAlphaZero = pHidden or nil
    if pHidden then
        frame._msufPowerBgDynamic = nil
        if frame.powerBarBG then frame.powerBarBG:Hide() end
        return
    end
    if wasHidden then
        local power = spec and spec.power
        frame._msufPowerBgDynamic = (spec and spec.scope ~= "group" and power and power.enabled == true
            and power.backgroundMatchHealth == true) and true or nil
    end
    if frame.powerBarBG and frame.targetPowerBar and frame.targetPowerBar._msufShown ~= false
        and frame._msufClassPowerOocHidden ~= true then
        frame.powerBarBG:Show()
    end
end

local function MSUF_ApplyBarBackgroundVisual(frame)
    if not frame then return end
    local spec = frame.MSUFSpec
    local hpTex = (spec and spec.health and spec.health.backgroundTexture) or (spec and spec.backgroundTexture)
    local powerTex = (spec and spec.power and spec.power.backgroundTexture) or (spec and spec.backgroundTexture) or hpTex
    if not hpTex or not powerTex then
        local tex = Require("MSUF_GetBarBackgroundTexture", FILE)()
        hpTex = hpTex or tex
        powerTex = powerTex or tex
    end
    if not hpTex then return end
    powerTex = powerTex or hpTex

    local cache = GetSettingsCache()

    local gen = (cache and cache.generalRef) or (MSUF_DB and MSUF_DB.general)
    local bars = (cache and cache.barsRef) or (MSUF_DB and MSUF_DB.bars)

    local r, gg, b, a, healthColorSecret = _MSUF_ResolveHealthBackgroundRGBA(frame, cache, gen, bars)
    CompileHealthBackgroundPlan(frame, a)
    SyncHealthBackgroundAlphaZero(frame, spec, a)

    local deadBgActive = frame._msufGFDeadBgState == true
    if not deadBgActive then
        _MSUF_ApplyBgToTexture(frame, hpTex, frame.hpBarBG, "HP", r, gg, b, a, healthColorSecret)
    end

    local pr, pg, pb, pa, powerColorSecret = ResolvePowerBarBackgroundRGBA(frame, spec, cache, gen, bars)
    SyncPowerBackgroundAlphaZero(frame, spec, pa)

    local shapedPower = frame.targetPowerBar and frame.targetPowerBar._msufPowerShapeActive == true
    if shapedPower then
        -- Shape backgrounds are fixed media owned by the Power element. Refresh
        -- only their tint; replacing the texture turns the shape back into a bar.
        _MSUF_ApplyBgColor(frame, frame.powerBarBG, "Power", pr, pg, pb, pa, powerColorSecret, nil, POWER_BG_KEYS)
    else
        -- The compiled spec already resolves the full power-background
        -- precedence for detached bars too, so no per-frame override remains.
        _MSUF_ApplyBgToTexture(frame, powerTex, frame.powerBarBG, "Power", pr, pg, pb, pa, powerColorSecret)
    end

    if not deadBgActive and (not frame.hpBarBG) and (not frame.powerBarBG) and frame.bg then
        _MSUF_ApplyBgToTexture(frame, hpTex, frame.bg, "Frame", r, gg, b, a)
    end
    if not deadBgActive then
        MSUF_RefreshHealthBarBackgroundColor(
            frame, "MSUF_BACKGROUND_VISUAL", frame.MSUFUnitKey or frame.unit, nil, nil, nil, true)
    end
end

ExportPublic("MSUF_ApplyBarBackgroundVisual", MSUF_ApplyBarBackgroundVisual)
MSUF.Bars.ApplyBarBackgroundVisual = MSUF_ApplyBarBackgroundVisual
