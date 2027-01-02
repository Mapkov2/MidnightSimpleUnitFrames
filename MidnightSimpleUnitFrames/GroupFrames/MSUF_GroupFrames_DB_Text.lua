--- GroupFrames/MSUF_GroupFrames_DB_Text.lua
--- Group-frame text: font, colour and name truncation resolvers, and the
--- secret-safe health and power text formatters.
--- Split by cohesion from MSUF_GroupFrames_DB.lua (2026-10-01). Loads right
--- after it (UFCore_Group.xml and the Classic GroupFrames.xml manifests) and
--- shares the one MSUF.GF table; see that file for the module's API surface.
local _, MSUF = ...
local TEXT_CONTEXT = "GroupFrames/MSUF_GroupFrames_DB_Text.lua"
local Require = MSUF.Require

MSUF.GF = MSUF.GF or {}
local GF = MSUF.GF
local math_floor = math.floor
local tonumber = tonumber
local tostring = tostring
local type = type

-- The engine loads before Group DB text; its validation sits next to the formatters below.
local Text = Require("MSUF_NS", TEXT_CONTEXT).UFText
local ComposeFontFlags = Require("MSUF_ComposeFontFlags", TEXT_CONTEXT)
local GetFontPath = Require("MSUF_GetFontPath", TEXT_CONTEXT)

local function ClampTextAlpha(value)
    value = tonumber(value) or 1
    if value < 0.7 then return 0.7 end
    if value > 1 then return 1 end
    return value
end

local function ClampBaselineOffset(value)
    value = tonumber(value) or 0
    if value < -4 then return -4 end
    if value > 4 then return 4 end
    return value
end

local ShadowMetrics = Require("MSUF_ResolveFontShadowMetrics", TEXT_CONTEXT)

---
--- Health text modes (matches EQoL healthTextModeOptions)
---
GF.HEALTH_TEXT_MODES = {
    { key = "NONE",           label = "None"                           },
    { key = "ABSORB",         label = "Absorb"                         },
    { key = "CURRENTABSORB",  label = "Current + Absorb"               },
    { key = "FULLVALUEABSORB", label = "Full Value + Absorb"           },
    { key = "MAXABSORB",      label = "Max + Absorb"                   },
    { key = "DEFICITABSORB",  label = "Deficit + Absorb"               },
    { key = "CURMAXABSORB",   label = "Current / Max + Absorb"         },
    { key = "PERCENTABSORB",  label = "Percent + Absorb"               },
    { key = "CURPERCENTABSORB", label = "Current / Percent + Absorb"   },
    { key = "CURMAXPERCENTABSORB", label = "Current / Max / Percent + Absorb" },
    { key = "MAXPERCENTABSORB", label = "Max / Percent + Absorb"       },
    { key = "PERCENTCURABSORB", label = "Percent / Current + Absorb"   },
    { key = "PERCENTMAXABSORB", label = "Percent / Max + Absorb"       },
    { key = "PERCENTCURMAXABSORB", label = "Percent / Current / Max + Absorb" },
    { key = "PERCENT",        label = "Percent"                        },
    { key = "CURRENT",        label = "Current"                        },
    { key = "FULLVALUE",      label = "Full Value"                     },
    { key = "MAX",            label = "Max"                            },
    { key = "DEFICIT",        label = "Deficit"                        },
    { key = "CURMAX",         label = "Current / Max"                  },
    { key = "CURPERCENT",     label = "Current / Percent"              },
    { key = "CURMAXPERCENT",  label = "Current / Max / Percent"        },
    { key = "MAXPERCENT",     label = "Max / Percent"                  },
    { key = "PERCENTCUR",     label = "Percent / Current"              },
    { key = "PERCENTMAX",     label = "Percent / Max"                  },
    { key = "PERCENTCURMAX",  label = "Percent / Current / Max"        },
}

GF.DELIMITER_OPTIONS = {
    { key = " ",    label = "Space"        },
    { key = "  ",   label = "Double Space"  },
    { key = " / ",  label = "/"            },
    { key = " - ",  label = "-"            },
    { key = " : ",  label = ":"            },
    { key = " | ",  label = "|"            },
}


--- The font resolvers read the applied profile; a preview of another one passes that profile's `conf` and `general`.

local function FontKeyOwned(conf, key)
    local fn = MSUF.UF and MSUF.UF.FontKeyOwned
    if fn then return fn(conf, key) end
    return conf ~= nil and conf.fontOverride == true
end

local function GroupText(general)
    local gen = general or MSUF_DB and MSUF_DB.general
    local base = gen and gen.groupFrameText
    if type(base) == "table" and base.enabled == true then return base end
    return gen
end

--- Resolve the family against the supplied preview record or the current group.
function GF.ResolveFontPath(kind, conf, general)
    conf = conf or GF.GetConf(kind)
    local family = conf and conf.fontFamily
    if type(family) == "string" and family ~= "" and FontKeyOwned(conf, "fontFamily") then
        return MSUF.MSUF_GetFontPathForKey(family)
    end
    return GetFontPath(GroupText(general))
end

--- Resolve font outline flags
function GF.ResolveFontFlags(kind, conf, general)
    conf = conf or GF.GetConf(kind)
    local gen = GroupText(general)
    local monochrome = gen and gen.fontMonochrome == true
    local slug = gen and gen.fontSlug == true
    local ownMonochrome = FontKeyOwned(conf, "fontMonochrome")
    local ownSlug = FontKeyOwned(conf, "fontSlug")
    local ownOutline = FontKeyOwned(conf, "fontOutline")
    if ownMonochrome and conf.fontMonochrome ~= nil then monochrome = conf.fontMonochrome == true end
    if ownSlug and conf.fontSlug ~= nil then slug = conf.fontSlug == true end
    if slug then monochrome = false end
    if ownOutline then
        local v = conf.fontOutline
        if v ~= nil then
            if v == "" then v = "NONE" end
            if v == "NONE" or v == "OUTLINE" or v == "THICKOUTLINE" then return ComposeFontFlags(v, monochrome, slug) end
        end
    end
    --- Fallback: derive from global boldText / noOutline
    local outline = "OUTLINE"
    if gen then
        if gen.boldText then outline = "THICKOUTLINE"
        elseif gen.noOutline then outline = "NONE" end
    end
    if slug then monochrome = false end
    return ComposeFontFlags(outline, monochrome, slug)
end

function GF.ResolveFontTextAlpha(kind, conf, general)
    conf = conf or GF.GetConf(kind)
    if FontKeyOwned(conf, "fontTextAlpha") and conf.fontTextAlpha ~= nil then
        return ClampTextAlpha(conf.fontTextAlpha)
    end
    local gen = GroupText(general)
    return ClampTextAlpha(gen and gen.fontTextAlpha)
end

function GF.ResolveFontBaselineOffset(kind, conf, general)
    conf = conf or GF.GetConf(kind)
    if FontKeyOwned(conf, "fontBaselineOffset") and conf.fontBaselineOffset ~= nil then
        return ClampBaselineOffset(conf.fontBaselineOffset)
    end
    local gen = GroupText(general)
    return ClampBaselineOffset(gen and gen.fontBaselineOffset)
end

function GF.ResolveFontShadow(kind, conf, general)
    conf = conf or GF.GetConf(kind)
    local gen = GroupText(general)
    local enabled = not (gen and gen.textBackdrop == false)
    local alpha, x, y = ShadowMetrics(gen and gen.fontShadowOpacity, gen and gen.fontShadowDistance,
        gen and gen.fontShadowStrength)
    if FontKeyOwned(conf, "textBackdrop") and conf.textBackdrop ~= nil then
        enabled = conf.textBackdrop == true
    end
    local ownOpacity = FontKeyOwned(conf, "fontShadowOpacity") and conf.fontShadowOpacity or nil
    local ownDistance = FontKeyOwned(conf, "fontShadowDistance") and conf.fontShadowDistance or nil
    local ownStrength = FontKeyOwned(conf, "fontShadowStrength") and conf.fontShadowStrength or nil
    if ownOpacity ~= nil or ownDistance ~= nil or ownStrength ~= nil then
        alpha, x, y = ShadowMetrics(ownOpacity, ownDistance, ownStrength, alpha, x)
    end
    if tostring(GF.ResolveFontFlags(kind, conf, general) or ""):upper():find("SLUG", 1, true) then enabled = false end
    return enabled, alpha, x, y
end

--- Resolve font color (base color for non-name text)
function GF.ResolveFontColor(kind, conf, general)
    conf = conf or GF.GetConf(kind)
    --- Override with local color only when override + useGlobalFontColor=false
    if FontKeyOwned(conf, "useGlobalFontColor") and conf.useGlobalFontColor == false then
        if conf.fontR then
            return conf.fontR, conf.fontG or 1, conf.fontB or 1
        end
    end
    local base = GroupText(general)
    local fn = MSUF.MSUF_GetConfiguredFontColor
    if type(fn) == "function" then return fn(base and base.useCustomFontColor and base or general) end
    return 1, 1, 1
end

--- UF_Config's class colour export (it loads before the group DB), resolved once
--- on first use so a fixture that never colours a name need not stub it.
local GetClassBarColorFast

local function ClassNameColor(classToken)
    GetClassBarColorFast = GetClassBarColorFast
        or Require("MSUF_UFCore_GetClassBarColorFast", TEXT_CONTEXT)
    local r, g, b = GetClassBarColorFast(classToken)
    if r then return r, g, b end
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken]
    if cc then return cc.r, cc.g, cc.b end
    return nil
end

--- Resolve name text color (CLASS / CUSTOM / DEFAULT fallback to font color)
function GF.ResolveNameColor(kind, classToken)
    local conf = GF.GetConf(kind)

    --- When override active: use GF-local nameColorMode
    if FontKeyOwned(conf, "nameColorMode") then
        local mode = conf.nameColorMode or "DEFAULT"
        if mode == "CLASS" and classToken then
            local r, g, b = ClassNameColor(classToken)
            if r then return r, g, b end
        end
        if mode == "CUSTOM" then
            return conf.nameColorR or 1, conf.nameColorG or 1, conf.nameColorB or 1
        end
        return GF.ResolveFontColor(kind, conf)
    end

    --- No override: the shared custom color, else the global nameClassColor boolean (shared with UF)
    local gen = MSUF_DB and MSUF_DB.general
    if gen and gen.nameColorMode == "CUSTOM" then
        return gen.nameColorR or 1, gen.nameColorG or 1, gen.nameColorB or 1
    end
    if gen and gen.nameClassColor and classToken then
        local r, g, b = ClassNameColor(classToken)
        if r then return r, g, b end
    end

    --- DEFAULT: use global font color
    return GF.ResolveFontColor(kind, conf)
end

--- Resolve name truncation
--- Returns maxChars, noEllipsis, clipSide
function GF.ResolveNameTruncation(kind, conf, profile, general)
    conf = conf or GF.GetConf(kind)
    local localMax = tonumber(conf.nameMaxChars) or 0

    if FontKeyOwned(conf, "nameShortenEnabled") or FontKeyOwned(conf, "nameFormat") then
        local enabled = conf.nameShortenEnabled
        if enabled == nil then enabled = localMax > 0 end
        if enabled ~= true then
            return 0, conf.nameNoEllipsis or false, conf.nameClipSide or "RIGHT"
        end
        if localMax <= 0 then localMax = 6 end
        local side = conf.nameClipSide or "RIGHT"
        if side ~= "LEFT" and side ~= "RIGHT" then side = "RIGHT" end
        return localMax, conf.nameNoEllipsis or false, side
    end

    local db = profile or MSUF_DB
    local gen = general or db and db.general
    if db and db.shortenNames == true then
        local maxChars = tonumber(gen and gen.shortenNameMaxChars) or 6
        local side = (gen and gen.shortenNameClipSide) or "LEFT"
        local noEllipsis = (gen and gen.shortenNameShowDots == false) or false
        -- An own length, side or dots changes only that detail, as on unit frames: All frames decides whether names are cut.
        if FontKeyOwned(conf, "nameMaxChars") then maxChars = localMax > 0 and localMax or 6 end
        if FontKeyOwned(conf, "nameClipSide") then side = conf.nameClipSide or side end
        if FontKeyOwned(conf, "nameNoEllipsis") then noEllipsis = conf.nameNoEllipsis == true end
        if side ~= "LEFT" and side ~= "RIGHT" then side = "LEFT" end
        return maxChars, noEllipsis, side
    end

    return 0, false, "RIGHT"
end

---
--- Health text formatter - WoW 12.0 SECRET-SAFE (EQoL method)
---
--- In Midnight, UnitHealth/UnitPower return secret values for other
--- players. C-side abbreviators (AbbreviateNumbers, BreakUpLargeNumbers)
--- accept secret values and return secret strings. Secret strings can be
--- concatenated with ".." and passed to FontString:SetText (C-side).
--- Percent comes from UnitHealthPercent / UnitPowerPercent (non-secret).
---
--- Signature: FormatHealthText(mode, hp, hpMax, delimiter, reverse, unit, hidePercentSymbol, shortNumbers, totalAbsorb, absorbIcon)
--- The optional "unit" parameter enables the secret-safe path.
--- Preview mode (fake numeric values) omits unit - non-secret path runs.
---
--- Mode-swap table for reverse: the unit-frame text owns it (UFText.REVERSE_HEALTH_MODE).
function GF.ReverseHealthTextMode(mode)
    return Text.REVERSE_HEALTH_MODE[mode] or mode
end

function GF.ResolveHealthTextSlots(conf)
    local hpTextOn = not conf or conf.showHPText ~= false
    local tl = hpTextOn and (conf and conf.textLeft or "NONE") or "NONE"
    local tc = hpTextOn and (conf and conf.textCenter or "NONE") or "NONE"
    local tr = hpTextOn and (conf and conf.textRight or "NONE") or "NONE"
    if conf and conf.hpTextReverse == true then
        tl, tr = tr, tl
        tl = GF.ReverseHealthTextMode(tl)
        tc = GF.ReverseHealthTextMode(tc)
        tr = GF.ReverseHealthTextMode(tr)
    end
    return tl, tc, tr
end

---
--- Global text-formatting inheritance
---
local function _GF_GetGlobalTextOpt(key, fallback)
    local gen = MSUF_DB and MSUF_DB.general
    if gen and gen[key] ~= nil then return gen[key] end
    return fallback
end

--- Module-level cache for hot-path text formatting options
--- Avoids 3 table lookups per _GF_GetGlobalTextOpt call (9+ calls per UNIT_HEALTH)
local _cachedHidePct
local _cachedUseShort
local function _GF_GetHidePct()
    if _cachedHidePct == nil then _cachedHidePct = _GF_GetGlobalTextOpt("hidePercentSymbol", false) and true or false end
    return _cachedHidePct
end
local function _GF_ResolveHidePct(hidePercentSymbol)
    if hidePercentSymbol ~= nil then return hidePercentSymbol == true end
    return _GF_GetHidePct()
end
local function _GF_GetUseShort()
    if _cachedUseShort == nil then _cachedUseShort = _GF_GetGlobalTextOpt("useShortNumbers", true) and true or false end
    return _cachedUseShort
end
function GF.InvalidateTextFormatCache()
    _cachedHidePct = nil
    _cachedUseShort = nil
end

-- The engine loads before Group DB text. Keep inherited options on the existing
-- invalidation boundary; return-value formatting is explicitly the GROUP contract.
if type(Text) ~= "table" then
    error("MSUF: missing required dependency 'UFText' required by " .. TEXT_CONTEXT, 2)
end
for _, name in ipairs({ "FormatValue", "FormatPercentValue", "FormatHealthString", "FormatPowerString", "TruncateName",
    "PercentFromValues", "MissingHealthFromValues" }) do
    -- Validate field readiness in the same resolve/type phase as MSUF.Require.
    local kind = type(Text[name])
    if kind ~= "function" then
        error("MSUF: missing required dependency 'UFText." .. name .. "' required by " .. TEXT_CONTEXT, 2)
    end
end

function GF.FormatHealthText(mode, hp, hpMax, delimiter, reverse, unit, hidePercentSymbol, shortNumbers,
    totalAbsorb, absorbIcon, percentDecimals)
    if not mode or mode == "NONE" then return "" end
    if reverse then mode = GF.ReverseHealthTextMode(mode) end
    if shortNumbers == nil then shortNumbers = _GF_GetUseShort() end
    return Text.FormatHealthString(mode, hp, hpMax, delimiter, unit, _GF_ResolveHidePct(hidePercentSymbol),
        shortNumbers == true, totalAbsorb, absorbIcon, percentDecimals, "GROUP")
end

function GF.TruncateName(name, maxChars, noEllipsis, clipSide)
    return Text.TruncateName(name, maxChars, not noEllipsis, clipSide)
end

function GF.FormatPowerText(mode, pw, pwMax, delimiter, unit, hidePercentSymbol)
    if not mode or mode == "NONE" then return "" end
    return Text.FormatPowerString(mode, pw, pwMax, delimiter, unit, _GF_ResolveHidePct(hidePercentSymbol),
        _GF_GetUseShort(), "GROUP")
end
