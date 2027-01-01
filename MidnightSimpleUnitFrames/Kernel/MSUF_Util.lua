--- Kernel/MSUF_Util.lua
--- Shared pure helpers and compatibility globals used across MSUF.
---
--- Keep hotpath-safe helpers here when they are stateless and shared by several
--- modules. Feature-specific behavior should stay with the owning module.

local addonName, MSUF = ...
MSUF = MSUF or _G.MSUF_NS or _G.MSUF or {}
_G.MSUF = _G.MSUF or MSUF
local ExportPublic = MSUF.ExportPublic

-- Native specialization APIs are shared by Mainline, Forever and Mists.
-- Era/TBC retain the absent capability; no invented specialization fallback.
local nativeSpecs = _G.C_SpecializationInfo
MSUF.Specialization = {
    GetSpecialization = nativeSpecs and nativeSpecs.GetSpecialization or _G.GetSpecialization,
    GetSpecializationInfo = nativeSpecs and nativeSpecs.GetSpecializationInfo or _G.GetSpecializationInfo,
    GetNumSpecializations = nativeSpecs and nativeSpecs.GetNumSpecializations or _G.GetNumSpecializations,
    GetActiveSpecGroup = nativeSpecs and nativeSpecs.GetActiveSpecGroup,
}

--- PERF LOCALS (core runtime)
--- - Reduce global table lookups in high-frequency event/render paths.
--- - Secret-safe: localizing function references only (no value comparisons).
local type, tostring, tonumber = type, tostring, tonumber
local pairs = pairs
local string_sub, string_gsub, string_lower = string.sub, string.gsub, string.lower
local math_abs = math.abs
local InCombatLockdown = InCombatLockdown
local GetTime = GetTime
--- The change-gated setters below read `_G.issecretvalue` per call on purpose:
--- the API is absent on older clients and test harnesses install it after this
--- file loads, so the field stays late-bound. Only the table lookup itself is
--- hoisted here.
local _G = _G

--- Boss unit token helpers (perf)
--- Avoid pattern matching (string:match) in hot paths. Pattern matching is
--- noticeably heavier than simple substring/tonumber checks.
--- Returns bossIndex (number) if u is "bossN" (N>=1), otherwise nil.
--- NOTE: Keep global names stable so call-sites across files can use them.
local function GetBossIndexFromToken(u)
    if type(u) ~= "string" then
        return nil
    end
    --- Fast prefix check
    if string_sub(u, 1, 4) ~= "boss" then
        return nil
    end
    local n = tonumber(string_sub(u, 5))
    if n and n >= 1 then
        return n
    end
    return nil
end
ExportPublic("MSUF_GetBossIndexFromToken", GetBossIndexFromToken)

local function IsBossUnitToken(u)
    return GetBossIndexFromToken(u) ~= nil
end
ExportPublic("MSUF_IsBossUnitToken", IsBossUnitToken)

local function GetArenaIndexFromToken(u)
    if type(u) ~= "string" then
        return nil
    end
    --- Fast prefix check; rejects "arenapet1" via the strict numeric tail.
    if string_sub(u, 1, 5) ~= "arena" then
        return nil
    end
    local n = tonumber(string_sub(u, 6))
    if n and n >= 1 then
        return n
    end
    return nil
end
ExportPublic("MSUF_GetArenaIndexFromToken", GetArenaIndexFromToken)

local function IsArenaUnitToken(u)
    return GetArenaIndexFromToken(u) ~= nil
end
ExportPublic("MSUF_IsArenaUnitToken", IsArenaUnitToken)

local MSUF_POWER_BAR_SHOW_KEYS = {
    player = "showPlayerPowerBar",
    target = "showTargetPowerBar",
    focus  = "showFocusPowerBar",
    boss   = "showBossPowerBar",
    arena  = "showArenaPowerBar",
}
local MSUF_POWER_BAR_DEFAULTS = {
    player = true,
    target = true,
    focus = true,
    targettarget = false,
    focustarget = false,
    pet = true,
    pettarget = false,
    boss = true,
    arena = true,
}
local MSUF_POWER_BAR_UNIT_KEYS = {
    player = true,
    target = true,
    focus = true,
    targettarget = true,
    focustarget = true,
    pet = true,
    pettarget = true,
    boss = true,
    arena = true,
}

local function CanonPowerBarUnitKey(unitKey)
    if type(unitKey) ~= "string" then return nil end
    unitKey = unitKey:lower()
    if unitKey == "tot" or unitKey == "targetoftarget" or unitKey == "target_of_target" then
        unitKey = "targettarget"
    elseif unitKey == "focus_target" or unitKey == "focustargettarget" then
        unitKey = "focustarget"
    elseif GetBossIndexFromToken(unitKey) then
        unitKey = "boss"
    elseif GetArenaIndexFromToken(unitKey) then
        unitKey = "arena"
    end
    if MSUF_POWER_BAR_UNIT_KEYS[unitKey] then return unitKey end
    return nil
end
ExportPublic("MSUF_CanonPowerBarUnitKey", CanonPowerBarUnitKey)

--- One capability contract for runtime, Edit Mode, and Options previews.  The
--- shared Power element detaches every managed single-unit frame; Player-only
--- shape/Class Resource options are separate capabilities.
local function CanDetachUnitPowerBar(unitKey)
    return CanonPowerBarUnitKey(unitKey) ~= nil
end
ExportPublic("MSUF_CanDetachUnitPowerBar", CanDetachUnitPowerBar)

local function ReadUnitPowerBarEnabled(unitKey, db)
    db = db or _G.MSUF_DB
    local k = CanonPowerBarUnitKey(unitKey)
    if not k then return true end
    local u = db and db[k]
    if u and u.showPowerBar ~= nil then
        return u.showPowerBar ~= false
    end
    local legacyKey = MSUF_POWER_BAR_SHOW_KEYS[k]
    local bars = db and db.bars
    if legacyKey and bars and bars[legacyKey] ~= nil then
        return bars[legacyKey] ~= false
    end
    return MSUF_POWER_BAR_DEFAULTS[k] ~= false
end
ExportPublic("MSUF_ReadUnitPowerBarEnabled", ReadUnitPowerBarEnabled)

local function MSUF_ReadUnitPowerBarNumber(unitKey, field, legacyField, defaultVal, minVal, maxVal, db)
    db = db or _G.MSUF_DB
    local k = CanonPowerBarUnitKey(unitKey)
    local u = k and db and db[k]
    local v = u and u[field]
    if type(v) ~= "number" then
        local bars = db and db.bars
        v = bars and bars[legacyField]
    end
    v = tonumber(v) or defaultVal
    if minVal and v < minVal then v = minVal end
    if maxVal and v > maxVal then v = maxVal end
    return v
end

local function MSUF_ReadUnitPowerBarBool(unitKey, field, legacyField, defaultVal, db)
    db = db or _G.MSUF_DB
    local k = CanonPowerBarUnitKey(unitKey)
    local u = k and db and db[k]
    local v = u and u[field]
    if v == nil then
        local bars = db and db.bars
        v = bars and bars[legacyField]
    end
    if v == nil then return defaultVal and true or false end
    return v == true
end

local function ReadUnitPowerBarHeight(unitKey, db)
    return MSUF_ReadUnitPowerBarNumber(unitKey, "powerBarHeight", "powerBarHeight", 3, 1, 80, db)
end
ExportPublic("MSUF_ReadUnitPowerBarHeight", ReadUnitPowerBarHeight)

local function ReadUnitPowerBarEmbed(unitKey, db)
    return MSUF_ReadUnitPowerBarBool(unitKey, "embedPowerBarIntoHealth", "embedPowerBarIntoHealth", true, db)
end
ExportPublic("MSUF_ReadUnitPowerBarEmbed", ReadUnitPowerBarEmbed)

local function ReadUnitPowerBarBorderEnabled(unitKey, db)
    db = db or _G.MSUF_DB
    local k = CanonPowerBarUnitKey(unitKey)
    local u = k and db and db[k]
    if k == "player" and u and u.powerBarDetached == true then
        local outline = tonumber(db and db.bars and db.bars.detachedPowerBarOutline)
        if outline ~= nil then return outline > 0 end
    end
    return MSUF_ReadUnitPowerBarBool(unitKey, "powerBarBorderEnabled", "powerBarBorderEnabled", false, db)
end
ExportPublic("MSUF_ReadUnitPowerBarBorderEnabled", ReadUnitPowerBarBorderEnabled)

local function ReadUnitPowerBarBorderThickness(unitKey, db)
    db = db or _G.MSUF_DB
    local k = CanonPowerBarUnitKey(unitKey)
    local u = k and db and db[k]
    local v
    if k == "player" and u and u.powerBarDetached == true then
        v = tonumber(db and db.bars and db.bars.detachedPowerBarOutline)
    end
    if type(v) ~= "number" then v = u and u.powerBarBorderThickness end
    if type(v) ~= "number" then
        local bars = db and db.bars
        v = bars and (bars.powerBarBorderThickness or bars.powerBarBorderSize)
    end
    v = tonumber(v) or 1
    if v < 0 then v = 0 elseif v > 10 then v = 10 end
    return v
end
ExportPublic("MSUF_ReadUnitPowerBarBorderThickness", ReadUnitPowerBarBorderThickness)

--- MSUF_Util.lua
--- Stateless helpers / pure functions extracted from MidnightSimpleUnitFrames.lua
--- Keep names stable (globals) to avoid touching call-sites.

MSUF.MSUF_Util = MSUF.MSUF_Util or {}
local U = MSUF.MSUF_Util
ExportPublic("MSUF_Util", U)

--- Shared frame layering for visual effects (highlight borders, overlays, stripes).
--- Keep this in Foundation so UnitFrames and GroupFrames use identical strata/level
--- behavior without duplicating hot-path helpers.
local FRAME_STRATA_RANK = ExportPublic("MSUF_FRAME_STRATA_RANK", {
    BACKGROUND = 1,
    LOW = 2,
    MEDIUM = 3,
    HIGH = 4,
    DIALOG = 5,
    FULLSCREEN = 6,
    FULLSCREEN_DIALOG = 7,
    TOOLTIP = 8,
})
ExportPublic("MSUF_EFFECT_FRAME_STRATA", "HIGH")

local function IsSecretValue(value)
    local issecretvalue = _G.issecretvalue
    return type(issecretvalue) == "function" and issecretvalue(value) == true
end
local function NormalizeFrameStrata(value, fallback)
    fallback = fallback or "AUTO"
    if IsSecretValue(value) then return fallback end
    if value == nil or value == "" then return fallback end
    value = tostring(value):upper()
    if value == "AUTO" then return "AUTO" end
    return FRAME_STRATA_RANK[value] and value or fallback
end
ExportPublic("MSUF_NormalizeFrameStrata", NormalizeFrameStrata)

local function ClampFrameLevel(level)
    level = tonumber(level) or 0
    if level < 0 then return 0 end
    if level > 10000 then return 10000 end
    return level
end
ExportPublic("MSUF_ClampFrameLevel", ClampFrameLevel)

local function MaxFrameStrata(a, b)
    if IsSecretValue(a) then a = nil end
    if IsSecretValue(b) then b = nil end
    if not a or a == "" then return b end
    if not b or b == "" then return a end
    local rank = MSUF.PublicGlobals.MSUF_FRAME_STRATA_RANK
    return ((rank[a] or 0) >= (rank[b] or 0)) and a or b
end
ExportPublic("MSUF_MaxFrameStrata", MaxFrameStrata)

local function SyncFrameLayerAbove(child, parent, offset, strata)
    if not (child and parent) then return nil end

    local parentStrata
    if parent.GetFrameStrata then parentStrata = parent:GetFrameStrata() end
    if IsSecretValue(parentStrata) then parentStrata = nil end
    if IsSecretValue(strata) then strata = nil end
    if strata == nil or strata == "" then strata = MSUF.PublicGlobals.MSUF_EFFECT_FRAME_STRATA end
    local wantStrata = MaxFrameStrata(parentStrata, strata)
    if wantStrata and child.SetFrameStrata then
        local currentStrata
        if child.GetFrameStrata then currentStrata = child:GetFrameStrata() end
        if IsSecretValue(currentStrata) or currentStrata ~= wantStrata then
            child:SetFrameStrata(wantStrata)
        end
    end

    if child.SetFrameLevel and parent.GetFrameLevel then
        local level = ClampFrameLevel((parent:GetFrameLevel() or 0) + (tonumber(offset) or 1))
        if not child.GetFrameLevel or child:GetFrameLevel() ~= level then
            child:SetFrameLevel(level)
        end
        return level
    end

    return nil
end
ExportPublic("MSUF_SyncFrameLayerAbove", SyncFrameLayerAbove)

--- Atlas helper used by status/state indicator icons.
--- Some call-sites use a global helper name; provide it here as a safe fallback
--- so indicator modules can remain self-contained without load-order fragility.
--- Returns true if something was applied.
if type(MSUF.PublicGlobals._MSUF_SetAtlasOrFallback) ~= "function" then
    function MSUF.PublicGlobals._MSUF_SetAtlasOrFallback(tex, atlasName, fallbackTexture)
        if not tex then
            return false
        end

        if atlasName and tex.SetAtlas then
            tex:SetAtlas(atlasName, true)
            return true
        end

        if fallbackTexture and tex.SetTexture then
            tex:SetTexture(fallbackTexture)
            return true
        end

        return false
    end
end

ExportPublic("_MSUF_SetAtlasOrFallback", MSUF.PublicGlobals._MSUF_SetAtlasOrFallback)

--- External icon-pack support:
--- In Midnight, spell/aura APIs commonly return FileDataIDs. Passing those IDs
--- directly to SetTexture bypasses loose files in Interface\Icons. For accessible
--- icon IDs, resolve the original filename and set the extensionless path instead
--- so files like Interface\Icons\inv_belt_39a.tga can override the default icon.
do
    local _fileDataIconPathCache = {}
    local _GetFilenameFromFileDataID

    local function MSUF_CanReadTextureValue(value)
        local canaccessvalue = _G.canaccessvalue
        if type(canaccessvalue) == "function" then
            return canaccessvalue(value) == true
        end
        local issecretvalue = _G.issecretvalue
        if type(issecretvalue) == "function" and issecretvalue(value) == true then
            return false
        end
        return true
    end

    local function MSUF_GetFilenameResolver()
        if _GetFilenameFromFileDataID then return _GetFilenameFromFileDataID end
        local C_Texture = _G.C_Texture
        _GetFilenameFromFileDataID = C_Texture and C_Texture.GetFilenameFromFileDataID
        return _GetFilenameFromFileDataID
    end

    local function MSUF_NormalizeInterfaceIconPath(path)
        if type(path) ~= "string" or path == "" then return nil end
        path = string_gsub(path, "/", "\\")
        local lower = string_lower(path)
        if string_sub(lower, 1, 16) ~= "interface\\icons\\" then
            return nil
        end
        path = string_gsub(path, "%.[Bb][Ll][Pp]$", "")
        path = string_gsub(path, "%.[Tt][Gg][Aa]$", "")
        path = string_gsub(path, "%.[Pp][Nn][Gg]$", "")
        return path
    end

    local function ResolveIconTexturePath(texture)
        if not MSUF_CanReadTextureValue(texture) then
            return texture
        end

        local vt = type(texture)
        if vt == "string" then
            return MSUF_NormalizeInterfaceIconPath(texture) or texture
        end
        if vt ~= "number" or texture <= 0 then
            return texture
        end

        local cached = _fileDataIconPathCache[texture]
        if cached ~= nil then
            return cached or texture
        end

        local resolver = MSUF_GetFilenameResolver()
        if type(resolver) == "function" then
            local path = MSUF_NormalizeInterfaceIconPath(resolver(texture))
            if path then
                _fileDataIconPathCache[texture] = path
                return path
            end
        end

        _fileDataIconPathCache[texture] = false
        return texture
    end

    local function SetIconTexture(textureRegion, texture, fallback)
        if not (textureRegion and textureRegion.SetTexture) then return end
        local resolver = ResolveIconTexturePath
        local value = (type(resolver) == "function") and resolver(texture) or texture
        if MSUF_CanReadTextureValue(value) and (value == nil or value == "") then
            value = fallback or ""
        end
        textureRegion:SetTexture(value)
    end

    U.ResolveIconTexturePath = ResolveIconTexturePath
    U.SetIconTexture = SetIconTexture
    ExportPublic("MSUF_ResolveIconTexturePath", ResolveIconTexturePath)
    ExportPublic("MSUF_SetIconTexture", SetIconTexture)
end

local function MSUF_DeepCopy(value, seen)
    if type(value) ~= "table" then
        return value
    end
    seen = seen or {}
    if seen[value] then
        return seen[value]
    end
    local copy = {}
    seen[value] = copy
    for k, v in pairs(value) do
        copy[MSUF_DeepCopy(k, seen)] = MSUF_DeepCopy(v, seen)
    end
    return copy
end

local function MSUF_CaptureKeys(src, keys)
    local out = {}
    if type(src) ~= "table" or type(keys) ~= "table" then
        return out
    end
    for i = 1, #keys do
        local k = keys[i]
        out[k] = src[k]
    end
    return out
end

local function MSUF_RestoreKeys(dst, snap)
    if type(dst) ~= "table" or type(snap) ~= "table" then return end
    for k, v in pairs(snap) do
        dst[k] = v --- assigning nil removes the key (restores defaults)
    end
end

local function MSUF_GetNumber(v, default, minValue, maxValue)
    local n = tonumber(v) or default
    if minValue and n < minValue then
        n = minValue
    end
    if maxValue and n > maxValue then
        n = maxValue
    end
    return n
end

local function MSUF_Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function MSUF_SetTextIfChanged(fs, text)
    if not fs then return end
    --- Secret-safe diff gate: only compare/cache plain Lua values.
    --- Secret values must pass straight through to C-side SetText().
    local sv = _G.issecretvalue
    if sv and sv(text) == true then
        fs._msufLastText = nil
        fs:SetText(text)
        return
    end

    local v = text
    if v == nil then v = "" end

    local tv = type(v)
    if tv == "string" or tv == "number" or tv == "boolean" then
        if fs._msufLastText == v then return end
        fs._msufLastText = v
        fs:SetText(v)
        return
    end

    fs._msufLastText = nil
    fs:SetText(v)
end

local MSUF_CASTBAR_TIME_FORMAT_CURRENT = "CURRENT"
local CASTBAR_REMAINING_TIME_LIMIT = 300
local CASTBAR_LONG_REMAINING_TEXT = ">" .. CASTBAR_REMAINING_TIME_LIMIT
local MSUF_CASTBAR_TIME_FORMATS = {
    CURRENT = true,
    ELAPSED = true,
    CURRENT_MAX = true,
    MAX_CURRENT = true,
    ELAPSED_MAX = true,
    MAX_ELAPSED = true,
}

local function MSUF_NormalizeCastbarTimeFormat(value)
    if type(value) ~= "string" then return MSUF_CASTBAR_TIME_FORMAT_CURRENT end
    value = value:upper()
    value = value:gsub("%s+", "")
    value = value:gsub("/", "_")
    value = value:gsub("-", "_")
    if value == "CURRENTONLY" or value == "CURRENT_ONLY" or value == "REMAINING" or value == "REMAINING_ONLY" then
        return "CURRENT"
    end
    if value == "ELAPSEDONLY" or value == "ELAPSED_ONLY" then
        return "ELAPSED"
    end
    if value == "REMAINING_MAX" then return "CURRENT_MAX" end
    if value == "MAX_REMAINING" then return "MAX_CURRENT" end
    if MSUF_CASTBAR_TIME_FORMATS[value] then return value end
    return MSUF_CASTBAR_TIME_FORMAT_CURRENT
end

local function MSUF_GetCastbarTimeFormatDBKey(unit)
    unit = tostring(unit or ""):lower()
    if unit == "player" then return "castbarPlayerTimeFormat" end
    if unit == "target" then return "castbarTargetTimeFormat" end
    if unit == "focus" then return "castbarFocusTimeFormat" end
    if unit == "boss" or unit:match("^boss%d+$") then return "bossCastTimeFormat" end
    if unit == "arena" or unit:match("^arena%d+$") then return "arenaCastTimeFormat" end
    return nil
end

local function MSUF_GetCastbarTimeFormat(unit, g)
    local key = MSUF_GetCastbarTimeFormatDBKey(unit)
    if not key then return MSUF_CASTBAR_TIME_FORMAT_CURRENT end
    if not g then
        local db = _G.MSUF_DB
        g = db and db.general
    end
    return MSUF_NormalizeCastbarTimeFormat(g and g[key])
end

local function MSUF_FormatCastbarTimeText(mode, current, total)
    if IsSecretValue(current) then return nil end
    local cur = tonumber(current)
    if type(cur) ~= "number" then return nil end
    if cur < 0 then cur = 0 end

    mode = MSUF_NormalizeCastbarTimeFormat(mode)
    local maxTime = not IsSecretValue(total) and tonumber(total)
    if not maxTime or maxTime <= 0 then
        return cur > CASTBAR_REMAINING_TIME_LIMIT and CASTBAR_LONG_REMAINING_TEXT or string.format("%.1f", cur)
    end
    if cur > maxTime then cur = maxTime end

    if cur > CASTBAR_REMAINING_TIME_LIMIT then
        if mode == "CURRENT" then return CASTBAR_LONG_REMAINING_TEXT end
        if mode == "CURRENT_MAX" then return string.format("%s / %.1f", CASTBAR_LONG_REMAINING_TEXT, maxTime) end
        if mode == "MAX_CURRENT" then return string.format("%.1f / %s", maxTime, CASTBAR_LONG_REMAINING_TEXT) end
    end

    if mode == "CURRENT_MAX" then
        return string.format("%.1f / %.1f", cur, maxTime)
    elseif mode == "ELAPSED" then
        local elapsed = maxTime - cur
        if elapsed < 0 then elapsed = 0 end
        return string.format("%.1f", elapsed)
    elseif mode == "MAX_CURRENT" then
        return string.format("%.1f / %.1f", maxTime, cur)
    elseif mode == "ELAPSED_MAX" then
        local elapsed = maxTime - cur
        if elapsed < 0 then elapsed = 0 end
        return string.format("%.1f / %.1f", elapsed, maxTime)
    elseif mode == "MAX_ELAPSED" then
        local elapsed = maxTime - cur
        if elapsed < 0 then elapsed = 0 end
        return string.format("%.1f / %.1f", maxTime, elapsed)
    end

    return string.format("%.1f", cur)
end

local function MSUF_SetCastTimeText(frame, seconds, totalSeconds)
    local fs = frame and frame.timeText
    if not fs then return end

    if type(seconds) == "nil" then
        MSUF_SetTextIfChanged(fs, "")
        return
    end

    local n = tonumber(seconds)
    if type(n) ~= "number" then
        MSUF_SetTextIfChanged(fs, "")
        return
    end

    local mode = frame._msufCastTimeFormat
    if not mode and frame.unit then
        mode = MSUF_GetCastbarTimeFormat(frame.unit)
    end
    mode = MSUF_NormalizeCastbarTimeFormat(mode)

    if mode == "CURRENT" and fs.SetFormattedText then
        if not IsSecretValue(n) and n > CASTBAR_REMAINING_TIME_LIMIT then
            MSUF_SetTextIfChanged(fs, CASTBAR_LONG_REMAINING_TEXT)
        else
            fs._msufLastText = nil
            fs:SetFormattedText("%.1f", n)
        end
    else
        local text = MSUF_FormatCastbarTimeText(mode, n, totalSeconds or frame._msufPlainTotal)
        MSUF_SetTextIfChanged(fs, text or "")
    end
end

local function MSUF_SetAlphaIfChanged(f, a)
    if not f or not f.SetAlpha or a == nil then return end
    local prev = f._msufAlpha
    if prev == nil or math_abs(prev - a) > 0.001 then
        f:SetAlpha(a)
        f._msufAlpha = a
    end
end

local function MSUF_SetWidthIfChanged(f, w)
    if not f or not f.SetWidth or not w or w <= 0 then return end
    local prev = f._msufW
    if prev == nil or math_abs(prev - w) > 0.01 then
        f:SetWidth(w)
        f._msufW = w
    end
end

local function MSUF_SetHeightIfChanged(f, h)
    if not f or not f.SetHeight or not h or h <= 0 then return end
    local prev = f._msufH
    if prev == nil or math_abs(prev - h) > 0.01 then
        f:SetHeight(h)
        f._msufH = h
    end
end

local function MSUF_SetPointIfChanged(f, point, relTo, relPoint, ofsX, ofsY)
    if not f or not f.SetPoint then return end
    local c = f._msufAnchor
    if not c then
        c = {}
        f._msufAnchor = c
    end
    if c.point ~= point or c.relTo ~= relTo or c.relPoint ~= relPoint or c.ofsX ~= ofsX or c.ofsY ~= ofsY then
        f:ClearAllPoints()
        f:SetPoint(point, relTo, relPoint, ofsX, ofsY)
        c.point, c.relTo, c.relPoint, c.ofsX, c.ofsY = point, relTo, relPoint, ofsX, ofsY
    end
end

local function MSUF_SetJustifyHIfChanged(fs, justify)
    if not fs or not fs.SetJustifyH or not justify then return end
    if fs._msufJustifyH ~= justify then
        fs:SetJustifyH(justify)
        fs._msufJustifyH = justify
    end
end

local function MSUF_SetSliderValueSilent(slider, value)
    if not slider or not slider.SetValue then return end
    slider.MSUF_SkipCallback = true
    slider:SetValue(value)
    slider.MSUF_SkipCallback = false
end

local function MSUF_ClampToSlider(slider, value)
    if type(value) ~= "number" then return value end
    if slider and type(slider.minVal) == "number" then
        value = math.max(slider.minVal, value)
    end
    if slider and type(slider.maxVal) == "number" then
        value = math.min(slider.maxVal, value)
    end
    return value
end

--- Table exports (optional convenience)
U.DeepCopy = MSUF_DeepCopy
U.CaptureKeys = MSUF_CaptureKeys
U.RestoreKeys = MSUF_RestoreKeys
U.Clamp = MSUF_Clamp
U.GetNumber = MSUF_GetNumber
U.SetTextIfChanged = MSUF_SetTextIfChanged
U.NormalizeCastbarTimeFormat = MSUF_NormalizeCastbarTimeFormat
U.GetCastbarTimeFormatDBKey = MSUF_GetCastbarTimeFormatDBKey
U.GetCastbarTimeFormat = MSUF_GetCastbarTimeFormat
U.CastbarRemainingTimeLimit = CASTBAR_REMAINING_TIME_LIMIT
U.CastbarLongRemainingText = CASTBAR_LONG_REMAINING_TEXT
U.FormatCastbarTimeText = MSUF_FormatCastbarTimeText
U.SetCastTimeText = MSUF_SetCastTimeText
U.SetAlphaIfChanged = MSUF_SetAlphaIfChanged
U.SetWidthIfChanged = MSUF_SetWidthIfChanged
U.SetHeightIfChanged = MSUF_SetHeightIfChanged
U.SetPointIfChanged = MSUF_SetPointIfChanged
U.SetJustifyHIfChanged = MSUF_SetJustifyHIfChanged
U.SetSliderValueSilent = MSUF_SetSliderValueSilent
U.ClampToSlider = MSUF_ClampToSlider

--- Also keep existing MSUF exports where older code expects them.
MSUF.MSUF_DeepCopy = MSUF_DeepCopy
MSUF.MSUF_CaptureKeys = MSUF_CaptureKeys
MSUF.MSUF_RestoreKeys = MSUF_RestoreKeys
ExportPublic("MSUF_DeepCopy", MSUF_DeepCopy)
ExportPublic("MSUF_CaptureKeys", MSUF_CaptureKeys)
ExportPublic("MSUF_RestoreKeys", MSUF_RestoreKeys)
ExportPublic("MSUF_GetNumber", MSUF_GetNumber)
ExportPublic("MSUF_Clamp", MSUF_Clamp)
ExportPublic("MSUF_SetTextIfChanged", MSUF_SetTextIfChanged)
ExportPublic("MSUF_NormalizeCastbarTimeFormat", MSUF_NormalizeCastbarTimeFormat)
ExportPublic("MSUF_GetCastbarTimeFormatDBKey", MSUF_GetCastbarTimeFormatDBKey)
ExportPublic("MSUF_GetCastbarTimeFormat", MSUF_GetCastbarTimeFormat)
ExportPublic("MSUF_FormatCastbarTimeText", MSUF_FormatCastbarTimeText, false)
ExportPublic("MSUF_SetCastTimeText", MSUF_SetCastTimeText)
ExportPublic("MSUF_SetAlphaIfChanged", MSUF_SetAlphaIfChanged)
ExportPublic("MSUF_SetWidthIfChanged", MSUF_SetWidthIfChanged)
ExportPublic("MSUF_SetHeightIfChanged", MSUF_SetHeightIfChanged)
ExportPublic("MSUF_SetPointIfChanged", MSUF_SetPointIfChanged)
ExportPublic("MSUF_SetJustifyHIfChanged", MSUF_SetJustifyHIfChanged)
ExportPublic("MSUF_SetSliderValueSilent", MSUF_SetSliderValueSilent)
ExportPublic("MSUF_ClampToSlider", MSUF_ClampToSlider)

--- Shared tiny helpers on the Bootstrap namespace. Runtime files alias these
--- (`local EnsureDBSafe = MSUF.Util.EnsureDBSafe`) instead of carrying their own
--- copy, so call sites and per-call cost stay the same.
MSUF.Util = MSUF.Util or {}
local Util = MSUF.Util

-- These two read the frame itself, for one that other code moves past a stamp.
do
    local function Same(a, b)
        return not (IsSecretValue(a) or IsSecretValue(b)) and type(a) == "number" and type(b) == "number"
            and math_abs(a - b) < 0.001
    end
    function Util.SetOnlyPoint(frame, point, relative, relativePoint, x, y)
        local oldPoint, oldRelative, oldRelativePoint, oldX, oldY = frame:GetPoint(1)
        if Same(oldX, x) and Same(oldY, y) and Same(frame:GetNumPoints(), 1)
            and not (IsSecretValue(oldPoint) or IsSecretValue(oldRelative) or IsSecretValue(oldRelativePoint))
            and oldPoint == point and oldRelative == relative and oldRelativePoint == relativePoint then return end
        frame:ClearAllPoints()
        frame:SetPoint(point, relative, relativePoint, x, y)
    end
    function Util.SetSizeOnce(frame, width, height)
        local oldWidth, oldHeight = frame:GetSize()
        if Same(oldWidth, width) and Same(oldHeight, height) then return end
        frame:SetSize(width, height)
    end
end

--- Run the full DB bootstrap only while MSUF_DB does not exist yet. The lookup
--- stays late-bound because State/MSUF_Defaults.lua loads after this file: a
--- call while the core is still loading, before Defaults, does nothing.
local function EnsureDBSafe()
    if not _G.MSUF_DB then
        local ensureDB = MSUF.Optional("MSUF_EnsureDB")
        if ensureDB then ensureDB() end
    end
end

--- The one combat-state question for visibility and fast-path decisions. The
--- client sends PLAYER_REGEN_DISABLED while InCombatLockdown() still answers
--- false (the lockdown starts after that dispatch) and PLAYER_REGEN_ENABLED
--- after the lockdown ended. A handler running for one of those events passes
--- the event and reads the state the event announces. The combat edge is also
--- remembered for the rest of its frame (GetTime() does not change within a
--- frame), so work that handler starts under a synthetic event name
--- ("MSUF_OOC", "MSUF_APPLY") during the same dispatch sees combat too; the
--- memory ends by itself on the next frame, when the lockdown answers. Every
--- other caller passes nothing. A guard in front of a protected write keeps
--- asking InCombatLockdown() itself: at PLAYER_REGEN_DISABLED those writes are
--- still allowed.
local combatEdgeTime
local function InCombat(event)
    if event == "PLAYER_REGEN_DISABLED" then
        combatEdgeTime = GetTime and GetTime() or nil
        return true
    end
    if event == "PLAYER_REGEN_ENABLED" then
        combatEdgeTime = nil
        return false
    end
    if InCombatLockdown and InCombatLockdown() then return true end
    return combatEdgeTime ~= nil and combatEdgeTime == GetTime()
end

--- Read a per-unit setting with the documented fallback chain: the unit's own
--- config table wins, then the shared `general` table, then the caller's
--- default. `Num` additionally coerces to a number and falls back to the
--- default when the stored value is not numeric; `Val` passes the value
--- through untouched. Icon layout (Runtime/MSUF_IconLayoutRuntime.lua) reads
--- every offset, size and anchor through these.
local function ScopedValue(conf, g, key, default)
    local value = conf and conf[key]
    if value == nil and g then value = g[key] end
    if value == nil then return default end
    return value
end

local function ScopedNumber(conf, g, key, default)
    local value = tonumber(ScopedValue(conf, g, key, nil))
    if value == nil then return default end
    return value
end

Util.EnsureDBSafe = EnsureDBSafe
Util.InCombat = InCombat
Util.DeepCopy = MSUF_DeepCopy
Util.IsSecret = IsSecretValue
-- Shared fallback for clients without the native secret-value API.
function Util.NoSecret() return false end
Util.Val = ScopedValue
Util.Num = ScopedNumber

do
    local UIParent = UIParent
    local GetPhysicalScreenSize = GetPhysicalScreenSize
    local InCombatLockdown = InCombatLockdown

    local _cachedPhysH
    local _cachedBase768

    local function EnsureBase()
        local physH
        if GetPhysicalScreenSize then
            local _, h = GetPhysicalScreenSize()
            physH = h
        end

        if physH and physH > 0 then
            if physH ~= _cachedPhysH then
                _cachedPhysH = physH
                _cachedBase768 = 768 / physH
            end
        else
            _cachedPhysH = nil
            _cachedBase768 = nil
        end
    end

    local function GetStepFor(frame)
        EnsureBase()

        local eff = 1
        if frame and frame.GetEffectiveScale then
            eff = frame:GetEffectiveScale() or 1
        elseif UIParent and UIParent.GetEffectiveScale then
            eff = UIParent:GetEffectiveScale() or 1
        elseif UIParent and UIParent.GetScale then
            eff = UIParent:GetScale() or 1
        end
        if eff == 0 then eff = 1 end

        if _cachedBase768 then
            return _cachedBase768 / eff
        end
        return 1 / eff
    end

    local function RoundToGrid(v, step)
        if step == 0 or v == 0 then
            return v
        end
        local q = v / step
        if q >= 0 then
            q = math.floor(q + 0.5)
        else
            q = math.ceil(q - 0.5)
        end
        local out = q * step
        if out == 0 then out = 0 end
        return out
    end

    local function MSUF_GetPhysicalPixelSize(frame, pixels)
        pixels = tonumber(pixels)
        if pixels == nil then pixels = 1 end
        return GetStepFor(frame) * pixels
    end

    -- Read one region in the common physical screen coordinate space used by
    -- GetScaledRect. The fallback converts the region's local coordinates with
    -- its effective scale into the same space.
    local function ReadPhysicalScreenRect(frame)
        if not frame then return nil end

        local left, bottom, width, height
        if frame.GetScaledRect then
            left, bottom, width, height = frame:GetScaledRect()
        end
        if type(left) ~= "number" or type(bottom) ~= "number"
            or type(width) ~= "number" or type(height) ~= "number"
        then
            if not (frame.GetLeft and frame.GetBottom and frame.GetWidth and frame.GetHeight) then
                return nil
            end
            local effectiveScale = (frame.GetEffectiveScale and frame:GetEffectiveScale()) or 1
            if effectiveScale == 0 then effectiveScale = 1 end
            left, bottom = frame:GetLeft(), frame:GetBottom()
            width, height = frame:GetWidth(), frame:GetHeight()
            if type(left) ~= "number" or type(bottom) ~= "number"
                or type(width) ~= "number" or type(height) ~= "number"
            then
                return nil
            end
            left, bottom = left * effectiveScale, bottom * effectiveScale
            width, height = width * effectiveScale, height * effectiveScale
        end

        return left, bottom, width, height
    end

    -- Return one absolute screen rectangle whose origin and dimensions are all
    -- integer physical pixels. GetScaledRect already uses the common
    -- screen-scale coordinate space, where 768 / physicalHeight is one pixel.
    local function MSUF_GetPhysicalScreenRect(frame)
        EnsureBase()
        local left, bottom, width, height = ReadPhysicalScreenRect(frame)
        if not (left and bottom and width and height) then return nil end

        local pixel = _cachedBase768 or 1
        local snappedLeft = RoundToGrid(left, pixel)
        local snappedBottom = RoundToGrid(bottom, pixel)
        local snappedWidth = math.max(pixel, RoundToGrid(width, pixel))
        local snappedHeight = math.max(pixel, RoundToGrid(height, pixel))
        return snappedLeft, snappedBottom,
            snappedLeft + snappedWidth, snappedBottom + snappedHeight,
            pixel
    end

    -- Place a region on an already-resolved absolute physical rectangle while
    -- retaining a live point relationship to its MSUF-owned layout root. The
    -- small parent-relative correction removes the root's fractional pixel
    -- phase, but later UIParent/provider movement still carries every child
    -- with the secure unit button instead of leaving it at a stale screen point.
    local function MSUF_SetRegionPhysicalScreenRect(region, left, bottom, right, top, owner)
        if not (region and region.SetPoint) then return false end
        if type(left) ~= "number" or type(bottom) ~= "number"
            or type(right) ~= "number" or type(top) ~= "number"
        then
            return false
        end
        if InCombatLockdown and InCombatLockdown() then
            return false
        end

        if not owner and region.GetParent then owner = region:GetParent() end
        owner = owner or UIParent
        if not owner then return false end
        local ownerLeft, ownerBottom = ReadPhysicalScreenRect(owner)
        if type(ownerLeft) ~= "number" or type(ownerBottom) ~= "number" then
            return false
        end

        local regionScale = (region.GetEffectiveScale and region:GetEffectiveScale())
            or (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale())
            or (UIParent.GetScale and UIParent:GetScale()) or 1
        if regionScale == 0 then regionScale = 1 end

        region:ClearAllPoints()
        region:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT",
            (left - ownerLeft) / regionScale, (bottom - ownerBottom) / regionScale)
        region:SetPoint("TOPRIGHT", owner, "BOTTOMLEFT",
            (right - ownerLeft) / regionScale, (top - ownerBottom) / regionScale)
        return true
    end

    --- 12.1.5 rounds layout in native code when a region carries the attribute,
    --- and it re-rounds on every layout change instead of only when MSUF_Snap's
    --- cached step is invalidated. SetRoundLayoutToNearestPixel is a protected
    --- function: on a protected frame - every secure unit button and every
    --- group header - it is refused under combat lockdown, so callers set it
    --- once at creation and never from a refresh path.
    ---
    --- Deliberately NOT recursive. MSUF turns pixel snapping off on purpose for
    --- its rounded-corner art, aura masks and logo textures; the recursive
    --- PixelUtil helper walks every child and would round exactly those back
    --- on. Rounding the root is what aligns the rect the children anchor to.
    ---
    --- Returns false on clients without the API, which leaves MSUF_Snap as the
    --- sole authority there.
    local function MSUF_SetRoundLayoutToNearestPixel(frame, enabled)
        local setRound = frame and frame.SetRoundLayoutToNearestPixel
        if not setRound then
            return false
        end
        if InCombatLockdown and InCombatLockdown()
            and frame.IsProtected and frame:IsProtected()
        then
            return false
        end
        setRound(frame, enabled ~= false)
        return true
    end

    -- Opt individual layout regions in on Midnight/Forever only. Preserve the
    -- requested anchors, offsets and sizes: the engine rounds the rendered
    -- layout again on scale changes, without rewriting any profile coordinates.
    -- Never recurse into masks, rounded art or status-bar fill textures.
    local mainlinePixelLayout = MSUF.Client.IsRetail == true
    function Util.EnablePixelPerfectLayout(region)
        if not mainlinePixelLayout or not region or region._msufPixelLayoutExcluded then return false end
        if region._msufPixelLayoutEnabled == true then return true end
        local setRound = region.SetRoundLayoutToNearestPixel
        if not setRound then return false end
        if InCombatLockdown and InCombatLockdown()
            and region.IsProtected and region:IsProtected() then
            return false
        end
        setRound(region, true)
        region._msufPixelLayoutEnabled = true
        return true
    end

    -- Creation boundary for MSUF-owned UI only. A logical owner (drag/anchor
    -- proxy) keeps its geometry; its separately created visible children round.
    -- No Blizzard globals, widget methods or profile values are replaced.
    -- Templates may create their own regions, so visit those once at creation.
    local VisitPixelLayout
    local function VisitPixelChild(inCombat, fill, child, pending, issecret)
        if issecret and issecret(child) == true then
            return true
        end
        if child and child ~= fill then
            local _, retry = VisitPixelLayout(child, false, inCombat)
            if retry then return true end
        end
        return pending
    end
    local function VisitPixelChunk(inCombat, fill, pending, issecret, n, a1, a2, a3, a4, a5, a6, a7, a8, ...)
        if n <= 0 then return pending end
        pending = VisitPixelChild(inCombat, fill, a1, pending, issecret)
        if n == 1 then return pending end
        pending = VisitPixelChild(inCombat, fill, a2, pending, issecret)
        if n == 2 then return pending end
        pending = VisitPixelChild(inCombat, fill, a3, pending, issecret)
        if n == 3 then return pending end
        pending = VisitPixelChild(inCombat, fill, a4, pending, issecret)
        if n == 4 then return pending end
        pending = VisitPixelChild(inCombat, fill, a5, pending, issecret)
        if n == 5 then return pending end
        pending = VisitPixelChild(inCombat, fill, a6, pending, issecret)
        if n == 6 then return pending end
        pending = VisitPixelChild(inCombat, fill, a7, pending, issecret)
        if n == 7 then return pending end
        pending = VisitPixelChild(inCombat, fill, a8, pending, issecret)
        if n <= 8 then return pending end
        return VisitPixelChunk(inCombat, fill, pending, issecret, n - 8, ...)
    end
    local function PixelLayoutChildren(inCombat, fill, ...)
        local n = select("#", ...)
        if n == 0 then return false end
        return VisitPixelChunk(inCombat, fill, false, issecretvalue, n, ...)
    end
    VisitPixelLayout = function(region, preserveLogicalGeometry, inCombat)
        if not mainlinePixelLayout or not region then return region end
        local visited = region._msufPixelLayoutTemplateVisited
        -- Completed owners/art never need another native type/combat query or
        -- template walk. Only a new region or an explicit policy change does.
        if visited then
            if preserveLogicalGeometry then
                if region._msufPixelLayoutExcluded and not region._msufPixelLayoutEnabled then return region end
            elseif visited == "ready" or region._msufPixelLayoutEnabled or region._msufPixelLayoutExcluded then
                return region
            end
        end
        -- A secure template can contain native aura widgets whose access changes with aura secrecy.
        -- Follow Blizzard_TextureInfoGenerator: ask before inspecting or touching the widget.
        if region.CanBeAccessedInContext then
            local accessible = region:CanBeAccessedInContext()
            if IsSecretValue(accessible) or accessible ~= true then return region, true end
        end
        local objectType = region.GetObjectType and region:GetObjectType()
        region._msufPixelLayoutOwned = true
        local isLeafRegion = objectType == "Texture" or objectType == "FontString" or objectType == "Line"
        if inCombat == nil and (region.IsProtected ~= nil or (not isLeafRegion and (region.GetChildren ~= nil or region.GetRegions ~= nil))) then
            inCombat = InCombatLockdown and InCombatLockdown() == true or false
        end
        local isProtected = inCombat == true and region.IsProtected and region:IsProtected() == true
        if preserveLogicalGeometry then
            region._msufPixelLayoutExcluded = true
            if region._msufPixelLayoutEnabled and not isProtected then
                local setRound = region.SetRoundLayoutToNearestPixel
                if setRound then
                    setRound(region, false)
                    region._msufPixelLayoutEnabled = nil
                end
            end
        elseif objectType ~= "MaskTexture" and not region._msufPixelLayoutExcluded and not isProtected then
            if region._msufPixelLayoutEnabled ~= true then
                local setRound = region.SetRoundLayoutToNearestPixel
                if setRound then
                    setRound(region, true)
                    region._msufPixelLayoutEnabled = true
                end
            end
        end
        -- A protected template skipped in combat may be retried by the next
        -- normal configuration pass. Never mark its unfinished children done.
        if isProtected then return region, true end
        if not region._msufPixelLayoutTemplateVisited then
            region._msufPixelLayoutTemplateVisited = true
            if not isLeafRegion and objectType ~= "MaskTexture" then
                local getRegions, getChildren = region.GetRegions, region.GetChildren
                if getRegions or getChildren then
                    local fill = objectType == "StatusBar" and region.GetStatusBarTexture and region:GetStatusBarTexture()
                    local pendingRegions = getRegions and PixelLayoutChildren(inCombat, fill, getRegions(region))
                    local pendingChildren = getChildren and PixelLayoutChildren(inCombat, fill, getChildren(region))
                    if pendingRegions or pendingChildren then
                        -- Hierarchy references can become readable on a later pass.
                        region._msufPixelLayoutTemplateVisited = nil
                        return region, true
                    end
                end
            end
        end
        -- Keep partial visits retryable without another per-region table field.
        if region._msufPixelLayoutEnabled or region._msufPixelLayoutExcluded then
            region._msufPixelLayoutTemplateVisited = "ready"
        end
        return region
    end
    -- BackdropTemplateMixin (12.1.5/Forever Backdrop.lua) owns exactly these
    -- nine regions. Revisit those, never unrelated children another addon may
    -- have attached since our frame was created.
    local backdropRegions = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner",
        "BottomRightCorner", "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center" }
    local setterRegionGetter = {
        SetNormalTexture = "GetNormalTexture", SetPushedTexture = "GetPushedTexture",
        SetHighlightTexture = "GetHighlightTexture", SetDisabledTexture = "GetDisabledTexture",
        SetThumbTexture = "GetThumbTexture",
    }
    local function PixelLayoutAfterSetter(region, method, ...)
        if mainlinePixelLayout and region._msufPixelLayoutOwned then
            if method == "SetBackdrop" then
                -- 12.1.5/Forever ApplyBackdrop creates all nine pieces once;
                -- ClearBackdrop only clears their textures, never the objects.
                -- Do not finish a partial/blocked setup: a later apply can retry.
                local complete = true
                for i = 1, #backdropRegions do
                    local piece = region[backdropRegions[i]]
                    if not piece or (not piece._msufPixelLayoutExcluded
                        and not Util.EnablePixelPerfectLayout(piece)) then complete = false end
                end
                if complete then region._msufPixelLayoutBackdropReady = true end
            else
                local getter = setterRegionGetter[method]
                if getter and region[getter] then
                    local texture = region[getter](region)
                    if texture and not texture._msufPixelLayoutEnabled and not texture._msufPixelLayoutExcluded then
                        Util.EnablePixelPerfectLayout(texture)
                    end
                end
            end
        end
        return ...
    end
    -- Only freshly created, childless owned regions may use this boundary.
    -- The caller knows the template is empty; protected/incomplete setup still
    -- goes through EnablePixelPerfectLayout and remains retryable.
    function Util.PreparePixelLayoutLeaf(region, preserveLogicalGeometry)
        if not mainlinePixelLayout or not region then return region end
        region._msufPixelLayoutOwned = true
        if preserveLogicalGeometry then
            region._msufPixelLayoutExcluded = true
        else
            if region._msufPixelLayoutExcluded then return region end
            if region._msufPixelLayoutEnabled ~= true then
                local setRound = region.SetRoundLayoutToNearestPixel
                if type(setRound) ~= "function" then return region end
                if type(region.IsProtected) == "function" and InCombatLockdown and InCombatLockdown()
                    and region:IsProtected() then
                    return region
                end
                setRound(region, true)
                region._msufPixelLayoutEnabled = true
            end
        end
        region._msufPixelLayoutTemplateVisited = "ready"
        return region
    end
    local function PixelLayoutRegion(region, policy, ...)
        if policy == nil then
            if not mainlinePixelLayout or not region or region._msufPixelLayoutTemplateVisited == "ready" then return region end
        elseif type(policy) == "string" then
            if not mainlinePixelLayout or not region._msufPixelLayoutOwned
                or (policy == "SetBackdrop" and (region._msufPixelLayoutBackdropReady or ... == nil)) then
                return region[policy](region, ...)
            end
            return PixelLayoutAfterSetter(region, policy, region[policy](region, ...))
        end
        return (VisitPixelLayout(region, policy == true))
    end
    ExportPublic("MSUF_PixelLayoutRegion", PixelLayoutRegion)

    local function MSUF_Snap(frame, v, step)
        if type(v) ~= "number" then
            return v
        end
        step = step or GetStepFor(frame)
        return RoundToGrid(v, step)
    end

    local function MSUF_Scale(v)
        return MSUF_Snap(UIParent, v)
    end

    local function MSUF_UpdatePixelPerfect()
        if InCombatLockdown and InCombatLockdown() then
            return false
        end
        _cachedPhysH = nil
        _cachedBase768 = nil
        EnsureBase()
        return true
    end

    ExportPublic("MSUF_Snap", MSUF_Snap)
    ExportPublic("MSUF_SetRoundLayoutToNearestPixel", MSUF_SetRoundLayoutToNearestPixel)
    ExportPublic("MSUF_Scale", MSUF_Scale)
    ExportPublic("MSUF_UpdatePixelPerfect", MSUF_UpdatePixelPerfect)
    ExportPublic("MSUF_GetPhysicalPixelSize", MSUF_GetPhysicalPixelSize)
    ExportPublic("MSUF_GetPhysicalScreenRect", MSUF_GetPhysicalScreenRect)
    ExportPublic("MSUF_SetRegionPhysicalScreenRect", MSUF_SetRegionPhysicalScreenRect)
end

--- Phase 2: Global helpers relocated from MSUF_UpdateManager.lua
--- (These must load before any consumer; MSUF_Util.lua is in TOC slot 2.)

--- EventBus and Scheduler call handlers directly. Their queue/subscription
--- bookkeeping is committed before invocation so errors cannot strand it.

--- Global helper: "any edit mode" (MSUF Edit Mode OR Blizzard Edit Mode)
local function IsInAnyEditMode()
    local st = rawget(_G, "MSUF_EditState")
    if st and st.active == true then
         return true
    end
    if rawget(_G, "MSUF_UnitEditModeActive") == true then
         return true
    end
     return false
end
ExportPublic("MSUF_IsInAnyEditMode", IsInAnyEditMode)

do
    local _lastConfigCombatMessage = 0

    --- The one combat refusal for configuration: the menu, its lifecycle, apply
    --- deferral and history commits. It reads InCombat(event), so it refuses on
    --- the PLAYER_REGEN_DISABLED frame too, while InCombatLockdown() still
    --- answers false. A handler running for a combat event passes that event;
    --- the edge then holds for the rest of the frame (InCombat). Guards in front
    --- of protected writes keep asking InCombatLockdown() themselves.
    local function IsConfigCombatLocked(event)
        return InCombat(event) == true
    end
    ExportPublic("MSUF_IsConfigCombatLocked", IsConfigCombatLocked)

    local function ShowConfigCombatLockMessage()
        local now = (GetTime and GetTime()) or 0
        if now > 0 and (now - _lastConfigCombatMessage) < 1.25 then return end
        _lastConfigCombatMessage = now

        local msg = MSUF.ChatLine("warn", MSUF.COMBAT_REFUSAL)
        local shownInline = false
        local m2 = (MSUF and MSUF.MSUF2) or _G.MSUF2
        if m2 and type(m2.ShowStatusFeedback) == "function" then
            m2.ShowStatusFeedback("Combat locked", "combat", 1.6)
            shownInline = true
        end
        if _G.UIErrorsFrame and _G.UIErrorsFrame.AddMessage then
            _G.UIErrorsFrame:AddMessage(msg, 1, 0.82, 0.1)
        end
        if (not shownInline) and print then print(msg) end
    end
    ExportPublic("MSUF_ShowConfigCombatLockMessage", ShowConfigCombatLockMessage)

    local function BlockConfigCombatLocked(event)
        local locked = IsConfigCombatLocked(event)
        if locked then
            if ShowConfigCombatLockMessage then ShowConfigCombatLockMessage() end
            return true
        end
        return false
    end
    ExportPublic("MSUF_BlockConfigCombatLocked", BlockConfigCombatLocked)
end

--- Global helper: restore UIPanelButtonTemplate pieces if another skin/hide pass removed them.
--- This is defensive and safe to call repeatedly; it only touches obvious regions (Left/Middle/Right/Normal/Font).
local function ForceShowUIPanelButtonPieces(btn)
    if not btn then return end

    local name = (btn.GetName and btn:GetName()) or nil
    local left  = btn.Left   or (name and _G[name .. "Left"])   or nil
    local mid   = btn.Middle or (name and _G[name .. "Middle"]) or nil
    local right = btn.Right  or (name and _G[name .. "Right"])  or nil

    local function ShowTex(t)
        if not t then return end
        if t.SetAlpha then t:SetAlpha(1) end
        if t.Show then t:Show() end
    end

    ShowTex(left)
    ShowTex(mid)
    ShowTex(right)

    local nt = (btn.GetNormalTexture and btn:GetNormalTexture()) or nil
    ShowTex(nt)

    local fs = (btn.GetFontString and btn:GetFontString()) or btn.Text or nil
    if fs then
        if fs.SetAlpha then fs:SetAlpha(1) end
        if fs.SetDrawLayer then fs:SetDrawLayer("OVERLAY", 7) end
        if fs.Show then fs:Show() end
    end

    if btn.SetAlpha then btn:SetAlpha(1) end
end
ExportPublic("MSUF_ForceShowUIPanelButtonPieces", ForceShowUIPanelButtonPieces)

local function GetProfileScopedCache(rootKey)
    if type(rootKey) ~= "string" or rootKey == "" then return nil end
    local gdb = _G.MSUF_GlobalDB
    if type(gdb) ~= "table" then gdb = ExportPublic("MSUF_GlobalDB", {}) end
    if MSUF.PublicGlobals.MSUF_GlobalDB ~= gdb then ExportPublic("MSUF_GlobalDB", gdb) end
    local root = gdb[rootKey]
    if type(root) ~= "table" then
        root = {}
        gdb[rootKey] = root
    end

    local charKey = "global"
    local charFn = MSUF.PublicGlobals.MSUF_GetCharKey
    if type(charFn) == "function" then
        local key = charFn()
        if type(key) == "string" and key ~= "" then
            charKey = key
        end
    end

    local profile = _G.MSUF_ActiveProfile
    if type(profile) ~= "string" or profile == "" then
        local char = type(gdb.char) == "table" and gdb.char[charKey]
        profile = type(char) == "table" and char.activeProfile or nil
    end
    if type(profile) ~= "string" or profile == "" then
        profile = "Default"
    end

    local byChar = root[charKey]
    if type(byChar) ~= "table" then
        byChar = {}
        root[charKey] = byChar
    end

    local bucket = byChar[profile]
    if type(bucket) ~= "table" then
        bucket = {}
        byChar[profile] = bucket
    end
    return bucket
end
ExportPublic("MSUF_GetProfileScopedCache", GetProfileScopedCache)

--- i18n UI helpers - prevent text overflow in translated locales.
--- Checkbox text in narrow columns can overflow when German/Spanish/French
--- strings are longer than English. These helpers clamp the FontString
--- width so text truncates instead of overlapping adjacent UI elements.
--- Usage: MSUF_ClampCheckboxText(cb, maxPixelWidth)

--- Clamp a checkbox's label FontString to a max pixel width.
--- Disables word-wrap so long translations truncate cleanly.
--- Safe to call on nil / non-checkbox frames (no-op).
local function MSUF_ClampCheckboxText(cb, maxWidth)
    if not cb or not maxWidth then return end
    local fs = cb.Text or cb.text
    if (not fs) and cb.GetName then
        local name = cb:GetName()
        if name then fs = _G[name .. "Text"] end
    end
    if not (fs and fs.SetWidth) then return end
    fs:SetWidth(maxWidth)
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end
end
ExportPublic("MSUF_ClampCheckboxText", MSUF_ClampCheckboxText)

-- Shared coordinate conversion must precede both Edit Mode and UF engine loading.
local FrameRectToUI = MSUF.Geometry.VisibleRect
U.FrameRectToUI = FrameRectToUI
ExportPublic("MSUF_UF_FrameRectToUI", FrameRectToUI)

-- Edit Mode resolves the shared core apply owner after the startup graph loads.
local function RequestGroupGeometryApply(kind, reason)
    if not kind then return false end
    local apply = MSUF.ApplyService
    if not (apply and type(apply.RequestGroup) == "function") then return false end
    apply.RequestGroup(kind, "geometry", reason or "EM2_GROUP_GEOMETRY")
    if type(apply.Flush) == "function" then apply.Flush() end
    return true
end
ExportPublic("MSUF_RequestGroupGeometryApply", RequestGroupGeometryApply)

local function GetGeneralDB()
    local db = _G.MSUF_DB
    return type(db) == "table" and type(db.general) == "table" and db.general or nil
end
U.GetGeneralDB = GetGeneralDB
ExportPublic("MSUF_GetGeneralDB", GetGeneralDB)

--- The Integrations module answers first: it also counts a third-party layout
--- provider. Without it the client model decides. The C_CooldownViewer namespace
--- is never the signal here: the shared engine exposes it on every client,
--- Classic Era, TBC and Mists included, while only the Mainline family ships
--- Blizzard's Cooldown Manager (Client.HostsCooldownManager).
local function CooldownAnchorSupported()
  local supported = _G.MSUF_IsCooldownAnchorSupported
  if type(supported) == "function" then return supported() == true end
  local client = MSUF.Client
  return client.HostsCooldownManager == true
end
U.CooldownAnchorSupported = CooldownAnchorSupported
ExportPublic("MSUF_CooldownAnchorSupported", CooldownAnchorSupported)

local function IsPlayerInCombat(event)
    return InCombat(event)
end
U.IsPlayerInCombat = IsPlayerInCombat
ExportPublic("MSUF_IsPlayerInCombat", IsPlayerInCombat)

local RoundOffset = MSUF.Geometry.RoundOffset
U.RoundOffset = RoundOffset
ExportPublic("MSUF_RoundOffset", RoundOffset)

local function IsGlobalCooldownAnchorEnabled(general)
  local isEnabled = _G.MSUF_IsCooldownAnchorEnabled
  if type(isEnabled) == "function" then return isEnabled(general) == true end
  return CooldownAnchorSupported() and general and general.anchorToCooldown == true or false
end
U.IsGlobalCooldownAnchorEnabled = IsGlobalCooldownAnchorEnabled
ExportPublic("MSUF_GlobalCooldownAnchorEnabled", IsGlobalCooldownAnchorEnabled)

-- Exact critically damped spring step, shared by menu and gameplay surfaces.
local SpringExp = math.exp
function Util.SpringDecay(rate, elapsed)
    return SpringExp(-rate * elapsed)
end

function Util.StepSpring(value, velocity, target, rate, elapsed, decay)
    local offset = value - target
    local impulse = velocity + rate * offset
    decay = decay or SpringExp(-rate * elapsed)
    return target + (offset + impulse * elapsed) * decay,
        (velocity - rate * impulse * elapsed) * decay
end

local function IsGroupUnitToken(unit)
    return type(unit) == "string" and (unit:match("^party%d+$") ~= nil or unit:match("^raid%d+$") ~= nil)
end
U.IsGroupUnitToken = IsGroupUnitToken
ExportPublic("MSUF_IsGroupUnitToken", IsGroupUnitToken)

-- Bind once: header compilation reads fresh GUIDs; range identity checks cache
-- the player's plain GUID. Both keep one Lua call and the original native calls.
function Util.CreatePlayerUnitCheck(isUnitToken, isSecret, cachePlayer)
    local cachedPlayerGUID
    return function(unit)
        if not isUnitToken(unit) then return false end
        if unit == "player" then return true end
        if not UnitGUID then return false end
        local guid = UnitGUID(unit)
        local playerGuid = cachePlayer and cachedPlayerGUID or nil
        if not playerGuid then
            playerGuid = UnitGUID("player")
            if cachePlayer and isSecret(playerGuid) ~= true then cachedPlayerGUID = playerGuid end
        end
        if isSecret(guid) == true or isSecret(playerGuid) == true then return false end
        return guid ~= nil and guid == playerGuid
    end
end

-- Cold registration cleanup; live visual identity removal stays inline.
function Util.RemoveIndexedItem(items, indexes, value)
    local position = indexes[value]
    local last = #items
    local tail = items[last]
    items[position] = tail
    items[last] = nil
    indexes[value] = nil
    if tail and tail ~= value then indexes[tail] = position end
end
