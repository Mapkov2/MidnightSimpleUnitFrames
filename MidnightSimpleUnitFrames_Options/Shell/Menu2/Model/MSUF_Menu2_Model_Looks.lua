local _, MSUF = ...
local M = MSUF.MSUF2
-- Looks for all frames at once (Unit Frames > All frames, Group Frames > All groups). A look is staged like an import
-- (ProfileImportReview: decoded and normalized in a private table, nothing live is touched), then only its look settings
-- (Model_LookRules.lua) are written into the active profile: one undo step, one refresh as a profile switch does.
local Looks = {}
M.Looks = Looks
local Rules = M.LookRules
local Fields = MSUF.ProfileFields
local DeepCopy, Equal = M.DeepCopy, Fields.Equal
-- The cards in their order. Presets come from the Suite when loaded, else from StandaloneFramePresets.
Looks.CARDS = {
    { key = "current", name = "Current look" }, { key = "default", name = "MSUF Default" },
    { key = "modernDark", name = "Modern Dark" }, { key = "wayfarer", name = "Wayfarer" },
    { key = "yulu", name = "Yulu" }, { key = "blizzard", name = "Blizzard" },
}
local compiled, memo = {}, {}
local function Compile(family)
    local list = {}
    for line in M.Lines(Rules[family]) do
        local class, patterns = line:match("^(%a+) (.+)$")
        for pattern in patterns:gmatch("%S+") do list[#list + 1] = { class, pattern } end
    end
    compiled[family], memo[family] = list, {}
    return list
end
-- "look", "keep" or nil when no rule names the path (a table is then walked into, a value stays as it is).
function Looks.Classify(family, path)
    local list = compiled[family] or Compile(family)
    local known = memo[family][path]
    if known ~= nil then return known or nil end
    local class = false
    for i = 1, #list do
        local rule = list[i]
        local pattern = rule[2]
        local owner = pattern:match("^@(%a+)$")
        if owner and not path:find(".", 1, true) and Fields.GeneralOwner(path) == owner
            or not owner and path:find(pattern) then
            class = rule[1] ~= "walk" and rule[1]
            break
        end
    end
    memo[family][path] = class
    return class or nil
end

local function Keys(a, b)
    local keys, seen = {}, {}
    for key in pairs(a or {}) do keys[#keys + 1], seen[key] = key, true end
    for key in pairs(b or {}) do
        if not seen[key] then keys[#keys + 1] = key end
    end
    return keys
end
-- Writes the look values of source into target below one family root; returns the number of values that changed. only:
-- the paths that may change (nil: every look path). unnamed: collects the paths no rule names.
local function Walk(family, target, source, prefix, only, unnamed)
    local changed = 0
    for _, key in ipairs(Keys(target, source)) do
        local path = prefix and prefix .. "." .. tostring(key) or tostring(key)
        local class = Looks.Classify(family, path)
        local mine, theirs = target[key], source and source[key]
        -- The presence of a unit or lane layout is itself part of the aura sensor state.
        if family == "auras3" and mine == nil and (prefix == "perUnit" or key == "layout" or key == "layoutShared") then
            class = "keep"
        end
        if class == "look" then
            if (not only or only[path]) and not Equal(mine, theirs) then
                target[key] = DeepCopy(theirs)
                changed = changed + 1
            end
        elseif class == nil then
            if type(mine) == "table" and (theirs == nil or type(theirs) == "table") or mine == nil and type(theirs) == "table" then
                local child = mine or {}
                changed = changed + Walk(family, child, theirs, path, only, unnamed)
                if mine == nil and next(child) ~= nil then target[key] = child end
            elseif unnamed then
                unnamed[#unnamed + 1] = family .. ":" .. path
            end
        end
    end
    return changed
end

-- Smaller frames keep their size: a look's texts made for a taller frame shrink with the height so they stay inside it.
local TEXT_SIZES = { "nameFontSize", "hpFontSize", "powerFontSize", "hpTextLeftFontSize", "hpTextCenterFontSize",
    "hpTextRightFontSize", "powerTextLeftFontSize", "powerTextCenterFontSize", "powerTextRightFontSize" }
local TEXT_OFFSETS, NO_SIZES = {}, {}
for _, prefix in ipairs({ "name", "hp", "power", "hpTextLeft", "hpTextCenter", "hpTextRight", "powerTextLeft", "powerTextCenter",
    "powerTextRight", "directName", "directHealthLeft", "directHealthCenter", "directHealthRight", "directPowerLeft",
    "directPowerCenter", "directPowerRight" }) do
    TEXT_OFFSETS[#TEXT_OFFSETS + 1], TEXT_OFFSETS[#TEXT_OFFSETS + 2] = prefix .. "OffsetX", prefix .. "OffsetY"
end
Looks.MIN_TEXT_SIZE = 8
function Looks.TextSize(profile, root, key)
    local conf, general = profile[root] or {}, Rules.roots[root] == "unit" and profile.general or {}
    return tonumber(conf[key] or general[key] or conf.fontSize or general.fontSize)
end
-- sizes false: only the places move (group frames keep their own font sizes, "Size, position and font stay").
local function FitTexts(profile, look, root, sizes)
    local conf, from = profile[root], look[root]
    local height, made = type(conf) == "table" and tonumber(conf.height), type(from) == "table" and tonumber(from.height)
    if not (height and made and height > 0 and height < made) then return 0 end
    local ratio, changed = height / made, 0
    for _, key in ipairs(sizes and TEXT_SIZES or NO_SIZES) do
        local size = (key:find("Text", 1, true) and tonumber(conf[key])) or not key:find("Text", 1, true) and Looks.TextSize(profile, root, key)
        if size then
            local fitted = math.max(Looks.MIN_TEXT_SIZE, math.floor(size * ratio + 0.5))
            if fitted < size then conf[key], changed = fitted, changed + 1 end
        end
    end
    for _, key in ipairs(TEXT_OFFSETS) do
        local offset = tonumber(conf[key])
        if offset and offset ~= 0 then
            local fitted = offset < 0 and -math.floor(-offset * ratio + 0.5) or math.floor(offset * ratio + 0.5)
            if fitted ~= offset then conf[key], changed = fitted, changed + 1 end
        end
    end
    return changed
end

-- A group frame without its own bar texture or text style draws the global one (GF.ResolveBarTexture / ResolveBarBgTexture
-- test barStyle, barTextureOverride, hlOverride; the MSUF_GroupFrames_DB_Text resolvers test fontStyle, fontOverride). Both
-- need a value: a flag without one still draws the global. The font face has no group setting: it stays global. Each pin: the
-- group key, its flag table, the global value as the resolvers read it.
local function Background(g)
    local key = g.barBackgroundTexture
    if key == nil or key == "" then return g.barTexture end
    return key
end
local function Shadow(g, index)
    return (select(index, MSUF.Require("MSUF_ResolveFontShadowMetrics", "Model_Looks")(g.fontShadowOpacity,
        g.fontShadowDistance, g.fontShadowStrength)))
end
local function FontColor(g)
    if g.useCustomFontColor and g.fontColorCustomR and g.fontColorCustomG and g.fontColorCustomB then
        return { g.fontColorCustomR, g.fontColorCustomG, g.fontColorCustomB }
    end
    local colors = MSUF.MSUF_FONT_COLORS
    local c = colors[tostring(g.fontColor or "white"):lower()] or colors.white
    return { c[1], c[2], c[3] }
end
local PINS = {
    { "barTexture", "barStyle", function(g) return g.barTexture end }, { "barBackgroundTexture", "barStyle", Background },
    { "fontTextAlpha", "fontStyle", function(g) return tonumber(g.fontTextAlpha) or 1 end },
    { "textBackdrop", "fontStyle", function(g) return g.textBackdrop ~= false end },
    { "fontShadowOpacity", "fontStyle", function(g) return Shadow(g, 1) end },
    { "fontShadowDistance", "fontStyle", function(g) return Shadow(g, 2) end },
    { "useGlobalFontColor", "fontStyle", FontColor },
}
local function Owned(conf, key, flags)
    local keys = conf[flags]
    local own
    if type(keys) == "table" and keys[key] ~= nil then own = keys[key] == true
    elseif flags == "barStyle" then own = conf.barTextureOverride == true or conf.barTextureOverride == nil and conf.hlOverride == true
    else own = conf.fontOverride == true end
    if key == "useGlobalFontColor" then return own and conf.useGlobalFontColor == false and conf.fontR ~= nil end
    if key == "barBackgroundTexture" and conf[key] == nil then key = "barBgTexture" end
    return own and conf[key] ~= nil
end
-- All groups keeps the live general settings. Resolve the look's inherited health
-- mode here, before the group compiler can fall back to the live palette.
local function HealthMode(g)
    if g.barMode == "gradient" and g.enableHealthGradient == false then return "class" end
    return g.barMode or "class"
end
local function FixedColor(g, mode)
    if mode == "dark" then
        local gray = g.darkBarGray or g.darkBgBrightness or .07
        return g.darkBarR or gray, g.darkBarG or gray, g.darkBarB or gray
    end
    return g.unifiedBarR or .10, g.unifiedBarG or .60, g.unifiedBarB or .90
end
local function PinHealth(conf, general, live)
    local inherited = not conf.gfBarMode or conf.gfBarMode == "GLOBAL"
    local mode = inherited and HealthMode(general) or conf.gfBarMode
    local pin = inherited and (not live or mode ~= HealthMode(live))
    local prefix = mode == "dark" and "gfDark" or mode == "unified" and "gfUnified"
    if prefix then
        local red, green, blue = prefix .. "R", prefix .. "G", prefix .. "B"
        local r, g, b = FixedColor(general, mode)
        if not inherited then r, g, b = conf[red] or r, conf[green] or g, conf[blue] or b end
        local lr, lg, lb = FixedColor(live or general, mode)
        if pin or not live or r ~= (not inherited and conf[red] or lr)
            or g ~= (not inherited and conf[green] or lg) or b ~= (not inherited and conf[blue] or lb) then
            conf.gfBarMode, conf[red], conf[green], conf[blue] = mode, r, g, b
            return 1
        end
    elseif pin then
        conf.gfBarMode = mode
        return 1
    end
    return 0
end
local function BackgroundRGB(g)
    return MSUF.Bars._DarkTint(g, g.classBarBgR or 0, g.classBarBgG or 0, g.classBarBgB or 0)
end
local function PinBackground(conf, general, live)
    local mode = conf.barBgColorMode or general.barBgColorMode or "custom"
    local changed = 0
    if not conf.barBgColorMode and (not live or mode ~= (live.barBgColorMode or "custom")) then
        conf.barBgColorMode, changed = mode, 1
    end
    if mode == "custom" and not conf.barBgColorOverride then
        local r, g, b = BackgroundRGB(general)
        local lr, lg, lb = BackgroundRGB(live or general)
        if not live or r ~= lr or g ~= lg or b ~= lb then
            conf.barBgColorOverride, conf.bgR, conf.bgG, conf.bgB = true, r, g, b
            changed = changed + 1
        end
    end
    local fill = general.barBgFillMode or "full"
    if not conf.barBgFillMode and (not live or fill ~= (live.barBgFillMode or "full")) then
        conf.barBgFillMode, changed = fill, changed + 1
    end
    return changed
end
-- A custom text color is one choice. Its three channels follow the owner of the mode, even
-- when the look and the active profile both use Custom with different RGB values.
local function PinTextColor(conf, general, live, key, prefix)
    if Owned(conf, key, "fontStyle") or key == "colorPowerTextByType" and Owned(conf, "powerTextColorByType", "fontStyle") then return 0 end
    local mode = general[key] or false
    local differs = not live or mode ~= (live[key] or false)
    if mode == "CUSTOM" and prefix then
        local r, g, b = prefix .. "R", prefix .. "G", prefix .. "B"
        if not differs and general[r] == live[r] and general[g] == live[g] and general[b] == live[b] then return 0 end
        conf[r], conf[g], conf[b] = general[r], general[g], general[b]
    elseif not differs then return 0 end
    conf.fontStyle = type(conf.fontStyle) == "table" and conf.fontStyle or {}
    conf.fontStyle[key], conf[key] = true, mode
    return 1
end
-- Pin writes general's values into conf as its own where conf would draw another global one than general's (live: the
-- general conf draws under; nil: always). Returns the number of changed values.
local function Pin(conf, general, live)
    local changed = PinHealth(conf, general, live) + PinBackground(conf, general, live)
        + PinTextColor(conf, general, live, "colorHealthTextByHealth", "healthTextColor")
        + PinTextColor(conf, general, live, "colorPowerTextByType", "powerTextColor")
    for _, pin in ipairs(PINS) do
        local key, flags, value = pin[1], pin[2], pin[3](general)
        if not Owned(conf, key, flags) and (not live or not Equal(pin[3](live), value)) then
            conf[flags] = type(conf[flags]) == "table" and conf[flags] or {}
            conf[flags][key], changed = true, changed + 1
            if key == "useGlobalFontColor" then conf.useGlobalFontColor, conf.fontR, conf.fontG, conf.fontB = false, value[1], value[2], value[3]
            else conf[key] = value end
        end
    end
    return changed
end
local function NameMode(g)
    if g.nameColorMode == "CUSTOM" then return "CUSTOM" end
    return g.nameClassColor == true and "CLASS" or "DEFAULT"
end
local function Outline(bars)
    return math.min(8, math.max(0, math.floor((tonumber(bars and bars.barOutlineThickness) or 2) + .5)))
end
-- The rest of the outline, read like CompileBorderSpec reads it. Each row: the value when nothing is saved, then the keys pinned together.
local OUTLINE_COLOR = { { 0, "barOutlineColorR", "barOutlineColorG", "barOutlineColorB" }, { 1, "barOutlineColorA" } }
local OUTLINE_STYLE = { { "", "barOutlineTexture" }, { false, "barOutlineInside" }, { false, "barOutlineClassColor" } }
local function OutlineValue(conf, shared, key, default)
    local channel = key:match("^barOutlineColor(%u)$")
    local older = channel and (conf["border" .. channel] or shared and shared["barBorder" .. channel])
    local value = MSUF.UF.ConfigScopedValue(conf, shared, key, older)
    if value == nil then return default end
    return value
end
local function PinOutline(conf, rows, shared, live)
    local changed = 0
    for _, keys in ipairs(rows) do
        local values, differs = {}, not live
        for i = 2, #keys do
            values[i] = OutlineValue(conf, shared, keys[i], keys[1])
            differs = differs or values[i] ~= OutlineValue(conf, live, keys[i], keys[1])
        end
        for i = 2, differs and #keys or 0 do
            conf.barStyle = type(conf.barStyle) == "table" and conf.barStyle or {}
            conf.barStyle[keys[i]], conf[keys[i]], changed = true, values[i], changed + 1
        end
    end
    return changed
end
local function PinGroupArt(conf, general, live, bars, liveBars)
    local changed, mode = 0, NameMode(general)
    local own = MSUF.UF.FontKeyOwned
    if own(conf, "nameColorMode") then
        mode = conf.nameColorMode or "DEFAULT"
    elseif not live or mode ~= NameMode(live) or mode == "CUSTOM" and
        (general.nameColorR ~= live.nameColorR or general.nameColorG ~= live.nameColorG or general.nameColorB ~= live.nameColorB) then
        conf.fontStyle = type(conf.fontStyle) == "table" and conf.fontStyle or {}
        conf.fontStyle.nameColorMode, conf.nameColorMode = true, mode
        if mode == "CUSTOM" then
            conf.nameColorR, conf.nameColorG, conf.nameColorB = general.nameColorR, general.nameColorG, general.nameColorB
        end
        changed = changed + 1
    end
    if mode ~= "CUSTOM" then
        changed = changed + PinTextColor(conf, general, live, "npcNameRed")
            + PinTextColor(conf, general, live, "nameNpcClassColor", "npcNameColor")
    end
    if (not MSUF.UF.BarKeyOwned(conf, "barOutlineThickness") or conf.barOutlineThickness == nil)
        and (not live or Outline(bars) ~= Outline(liveBars)) then
        conf.barStyle = type(conf.barStyle) == "table" and conf.barStyle or {}
        conf.barStyle.barOutlineThickness, conf.barOutlineThickness, changed = true, Outline(bars), changed + 1
    end
    changed = changed + PinOutline(conf, OUTLINE_COLOR, general, live) + PinOutline(conf, OUTLINE_STYLE, bars, liveBars)
    for _, key in ipairs({ "powerBarTexture", "powerBarBgTexture" }) do
        local value = bars and bars[key] or ""
        if conf[key] == nil and (not live or value ~= (liveBars and liveBars[key] or "")) then
            conf[key], changed = value, changed + 1
        end
    end
    return changed
end
-- The highlight borders, bar gradients and bar gloss a group draws, resolved like CompileBorderSpec and CompileBarMaterials do.
-- Each row: the keys that hold one choice of the menu.
local function BarArt(conf, general, bars)
    local UF = MSUF.UF
    local size = UF.ConfigScopedValue(conf, general, "highlightBorderThickness")
    if size == nil then size = UF.ConfigScopedValue(conf, general, "hlAggroSize") end
    size = tonumber(size) or Outline({ barOutlineThickness = UF.ConfigScopedValue(conf, bars, "barOutlineThickness") })
    local enabled, order = UF.CompileBorderPriority(conf, general)
    local rows = { { highlightBorderThickness = size, hlAggroSize = size }, { hlPrioEnabled = enabled }, { hlPrioOrder = order } }
    for _, keys in ipairs({ { "enableGradient", "gradientStrength", "gradientDir", "healthBarGradientColor" },
        { "enablePowerGradient", "powerGradientStrength", "powerGradientDir", "powerBarGradientColor" } }) do
        local gradient, dir, color = UF.ResolveBarGradient(conf, general, keys[1]), keys[3], keys[4]
        rows[#rows + 1] = { [keys[1]] = gradient.enabled }
        rows[#rows + 1] = { [keys[2]] = gradient.strength }
        rows[#rows + 1] = { [dir .. "Left"] = gradient.left, [dir .. "Right"] = gradient.right, [dir .. "Up"] = gradient.up,
            [dir .. "Down"] = gradient.down }
        rows[#rows + 1] = { [color .. "R"] = gradient.r, [color .. "G"] = gradient.g, [color .. "B"] = gradient.b }
    end
    for _, kind in ipairs({ "health", "power" }) do
        local gloss = UF.ResolveBarGloss(conf, general, kind)
        rows[#rows + 1] = { [kind .. "GlossEnabled"] = gloss.enabled }
        rows[#rows + 1] = { [kind .. "GlossStrength"] = gloss.strength }
    end
    return rows
end
-- from: the look's group. conf can keep a mark of its own bars (hlOverride) that the look's group does not have.
local function PinBarArt(conf, from, general, live, bars, liveBars)
    local changed = 0
    for i, row in ipairs(BarArt(from, general, bars)) do
        -- Read again for each row: the power bar of an older group borrows its health gradient until that one is written.
        if not live or not Equal(row, BarArt(conf, live, liveBars)[i]) then
            conf.barStyle = type(conf.barStyle) == "table" and conf.barStyle or {}
            for key, value in pairs(row) do conf.barStyle[key], conf[key], changed = true, value, changed + 1 end
        end
    end
    return changed
end
local function PinGroups(profile, look, liveProfile)
    local general, live = look.general, liveProfile and liveProfile.general
    local changed = 0
    for root, family in pairs(Rules.roots) do
        -- Priority frames inherit their group's art, never a global value: a pin would be a choice of their own.
        if family == "group" and root ~= "gf_priority" and type(profile[root]) == "table" then
            changed = changed + Pin(profile[root], general, live)
            changed = changed + PinGroupArt(profile[root], general, live, look.bars, liveProfile and liveProfile.bars)
            changed = changed + PinBarArt(profile[root], look[root], general, live, look.bars, liveProfile and liveProfile.bars)
        end
    end
    return changed
end

-- A group's kept font values (sizes, outline) stay its own or inherited as they were: the look's shared fontOverride
-- flag must not turn a value it owned into an inherited one (or the other way). Records before, restores after: the
-- value's own flag (fontStyle.<key>) takes the look's flag where that keeps the owner (so Current look after a look
-- brings the profile back as it was), else the flag that does.
local function FontStyleFlag(conf, key)
    local style = conf.fontStyle
    if type(style) == "table" then return style[key] end
end
local function OwnedWith(flag, fallback)
    if flag ~= nil then return flag == true end
    return fallback
end
local function KeptFonts(conf)
    local owned = {}
    for key, value in pairs(conf) do
        if value ~= nil and type(key) == "string" and Looks.Classify("group", key) == "keep"
            and (key:find("[Ff]ontSize$") or key:find("TextSize$") or key:find("^font[KOMS]")) then
            owned[key] = MSUF.UF.FontKeyOwned(conf, key)
        end
    end
    return owned
end
local function SetFontStyleFlag(conf, key, flag)
    conf.fontStyle = type(conf.fontStyle) == "table" and conf.fontStyle or {}
    conf.fontStyle[key] = flag
    return 1
end
local function KeepFontOwners(conf, owned, source, oldFallback)
    local changed, fallback = 0, conf.fontOverride == true
    -- Only a changed shared flag moves an owner: then nothing else is touched.
    if fallback == oldFallback then return 0 end
    for key, own in pairs(owned) do
        local theirs = type(source) == "table" and FontStyleFlag(source, key) or nil
        if FontStyleFlag(conf, key) ~= theirs and OwnedWith(theirs, fallback) == own then
            changed = changed + SetFontStyleFlag(conf, key, theirs)
        elseif MSUF.UF.FontKeyOwned(conf, key) ~= own then
            changed = changed + SetFontStyleFlag(conf, key, own)
        end
    end
    return changed
end

-- Writes look's look settings into profile (both full profiles). groupsOnly: the group frames alone ("All groups").
-- Returns the number of changed values and the paths no rule names.
function Looks.Merge(profile, look, groupsOnly)
    local changed, unnamed = 0, {}
    for _, root in ipairs(Keys(profile, look)) do
        local family = Rules.roots[root]
        local only = groupsOnly and family ~= "group" and Rules.groupShared[root]
        if family and (not groupsOnly or family == "group" or only) then
            local mine = profile[root]
            local child = mine or {}
            local fonts, override = family == "group" and KeptFonts(child), child.fontOverride == true
            changed = changed + Walk(family, child, look[root], nil, only, unnamed)
            if fonts then changed = changed + KeepFontOwners(child, fonts, look[root], override) end
            if mine == nil and next(child) ~= nil then profile[root] = child end
            if family == "unit" or family == "group" then changed = changed + FitTexts(profile, look, root, family == "unit") end
        elseif not family and not groupsOnly then
            local class = Looks.Classify("root", tostring(root))
            if class == "look" and not Equal(profile[root], look[root]) then
                profile[root], changed = DeepCopy(look[root]), changed + 1
            elseif class == nil then
                unnamed[#unnamed + 1] = "root:" .. tostring(root)
            end
        end
    end
    -- The global textures stay on "All groups": a look's group frames that draw its global ones get them as their own.
    if groupsOnly and type(profile.general) == "table" and type(look.general) == "table" then
        changed = changed + PinGroups(profile, look, profile)
    elseif type(profile.general) == "table" and type(look.general) == "table" then
        -- Reset bars and fonts can release the legacy all-bars override between
        -- two look picks. Restore only the artwork the saved look actually drew.
        for root, family in pairs(Rules.roots) do
            local conf, from = profile[root], look[root]
            if family == "group" and root ~= "gf_priority" and type(conf) == "table" and type(from) == "table"
                and (conf.hlOverride == true) ~= (from.hlOverride == true) then
                changed = changed + PinBarArt(conf, from, look.general, profile.general, look.bars, profile.bars)
            end
        end
    end
    return changed, unnamed
end

local function BaseProfile() return MSUF.ProfileVariants.BaseSnapshot(M.EnsureDB(), true) end
local standalonePresets
local function StandalonePresets()
    if not standalonePresets then standalonePresets = M.StandaloneFramePresets() end
    return standalonePresets
end
local function AddPresets(byKey, list, keysOnly)
    for _, preset in ipairs(list or {}) do
        local hasPayload = type(preset.compact) == "string" and preset.compact ~= ""
        if type(preset.key) == "string" and not byKey[preset.key]
            and (hasPayload or (keysOnly and preset.available == true)) then
            byKey[preset.key] = preset
        end
    end
end
local function NeedsStandalone(byKey)
    for _, card in ipairs(Looks.CARDS) do
        if card.key ~= "current" and card.key ~= "default" and not byKey[card.key] then return true end
    end
end
-- Available presets by key: Suite presets first, with Core's StandaloneFramePresets as fallback.
-- keysOnly checks Suite availability without decoding when the Suite exposes GetSetupFramePresetKeys.
function Looks.Presets(keysOnly)
    local byKey = {}
    AddPresets(byKey, MSUF.SuiteLink.SetupFramePresets(keysOnly and { keysOnly = true } or nil), keysOnly)
    if NeedsStandalone(byKey) then AddPresets(byKey, StandalonePresets(), keysOnly) end
    return byKey
end
--- presets: Looks.Presets(true) of the caller (one list for all cards of a page).
function Looks.Available(card, presets)
    if card.key == "current" or card.key == "default" then return true end
    return (presets or Looks.Presets(true))[card.key] ~= nil
end
-- Staged looks are kept for the session: decoding a preset is a long step.
local staged = {}
local function FindCompact(list, key)
    for _, preset in ipairs(list or {}) do
        if preset.key == key and type(preset.compact) == "string" and preset.compact ~= "" then
            return preset.compact
        end
    end
end
local function PresetCompact(key)
    return FindCompact(MSUF.SuiteLink.SetupFramePresets({ key = key }), key)
        or FindCompact(StandalonePresets(), key)
end
function Looks.Stage(key)
    local cached = staged[key]
    if cached then return cached end
    local Review, look = MSUF.ProfileImportReview, nil
    if key == "default" then
        local factory = Review.Factory()
        look = factory and Review.PrepareSnapshot(factory)
    else
        local compact = PresetCompact(key)
        look = compact and Review.Prepare(compact, BaseProfile())
    end
    staged[key] = look or nil
    return staged[key]
end
-- "Current look": the profile as it was before the first pick of this session (until the menu reloads). A profile switch,
-- import or reset starts over (ProfileRuntime identity); undo and redo keep it.
local before
local function Before() return before and MSUF.ProfileRuntime.IsCurrentIdentity(before.identity) and before or nil end
function Looks.Before() return Before() and before.look end
--- Looks.Before() for pictures: its group frames carry its global bar textures as their own (FramePicture compiles a
--- group from its settings, while the texture resolvers read the live global ones).
function Looks.BeforePicture()
    if not Before() then return nil end
    if not before.picture then
        before.picture = M.DeepCopy(before.look)
        if type(before.picture.general) == "table" then PinGroups(before.picture, before.picture, nil) end
    end
    return before.picture
end
function Looks.Selected(scope)
    return Before() and before.picked[scope] or "current"
end
-- Would picking the highlighted card change the look? Compare the result, not the write count:
-- fitting text into a shorter frame can write a preset size and then restore the size already shown.
local function WouldRestyle(profile, look, groupsOnly)
    local trial = {}
    for root, value in pairs(profile) do
        local family = Rules.roots[root]
        if family and (not groupsOnly or family == "group" or Rules.groupShared[root]) then
            trial[root] = DeepCopy(value)
        elseif root == "general" or not groupsOnly and Looks.Classify("root", tostring(root)) == "look" then
            -- Group pinning only reads general. Whole-root look fields are replaced, never edited in place.
            trial[root] = value
        end
    end
    if Looks.Merge(trial, look, groupsOnly) == 0 then return false end
    for root, value in pairs(trial) do
        if value ~= profile[root] and not Equal(value, profile[root]) then return true end
    end
    for root in pairs(profile) do
        if trial[root] == nil and not groupsOnly and Looks.Classify("root", tostring(root)) == "look" then return true end
    end
    return false
end
local function Mark(scope, key, modified)
    before[scope] = { serial = MSUF.ApplyService.writeSerial, key = key, modified = modified }
    return modified
end
function Looks.Modified(scope)
    local session = Before()
    if not session or M.IsConfigCombatLocked() then return false end
    local key, serial = Looks.Selected(scope), MSUF.ApplyService.writeSerial
    local mark = session[scope]
    if mark and mark.serial == serial and mark.key == key then return mark.modified end
    local look = key == "current" and session.look or staged[key]
    return Mark(scope, key, look and WouldRestyle(M.EnsureDB(), look, scope == "groups") or false)
end
-- While trying several looks, keep the font from before the first change. A manual edit supersedes the offer.
local SamePath = MSUF.Require("MSUF_FontPathEquals", "Model_Looks")
local FontPath = MSUF.MSUF_GetFontPathForKey
local function FontChanged(a, b)
    return a ~= b and not SamePath(FontPath(a), FontPath(b))
end
function Looks.PreviousFont()
    local picked = Before() and before.picked
    if picked and picked.fontFrom and picked.fontTo == M.GetGeneralDB().fontKey then return picked.fontFrom end
end
local function UpdateFontOffer(key, previous, original)
    local g, picked = M.GetGeneralDB(), before.picked
    picked.fontFrom, picked.fontTo = nil, nil
    if key ~= "current" and original and FontChanged(original, g.fontKey) then
        picked.fontFrom, picked.fontTo = original, g.fontKey
    end
    if g.menuFontKey == "GLOBAL" and FontChanged(previous, g.fontKey) then M.Theme.RefreshMenuFonts() end
end
function Looks.RestoreFont()
    local original = Looks.PreviousFont()
    if not original or M.BlockCombatAction() then return false end
    return M.RunWithHistory(M.Tr("Restore my font"), "looks:units:font", function()
        local g = M.GetGeneralDB()
        g.fontKey = original
        before.picked.fontFrom, before.picked.fontTo = nil, nil
        M.GlobalPage.ApplyFontsFor("shared", "MSUF2_FONT_KEY")
        if g.menuFontKey == "GLOBAL" then M.Theme.RefreshMenuFonts() end
        return true
    end) ~= false
end

-- The picked cards are part of each history step: Undo and Redo bring back the card that was selected with the settings.
MSUF.History.RegisterHistoryProvider("menu:looks", function()
    local picked = Before() and before.picked
    return picked and M.DeepCopy(picked) or {}
end, function(value)
    if Before() then before.picked = M.DeepCopy(value) end
    return true
end)

local function Refresh(reason)
    MSUF.ProfileRuntime.Apply(reason, true)
    M.ApplyService.RequestAuras("shared", reason)
end
-- The undo step's name: "All frames, Look: Wayfarer".
function Looks.Label(scope, key)
    local name = key
    for _, card in ipairs(Looks.CARDS) do
        if card.key == key then name = M.Tr(key == "current" and Before() and "Original look" or card.name) end
    end
    return M.Format("%s, Look: %s", M.Tr(scope == "groups" and "All groups" or "All frames"), name)
end
-- Applies a look card as one undo step. scope: "units" (All frames) or "groups" (All groups).
function Looks.Apply(key, scope)
    if M.BlockCombatAction() then return false end
    local look = key == "current" and Looks.Before() or key ~= "current" and Looks.Stage(key)
    if not look then return false end
    -- The look the frames show now, variant overlay included: Current look writes these values back through the same
    -- live table, so a variant keeps its own values. Kept only once a pick changed something.
    local first = not Before() and { identity = MSUF.ProfileRuntime.Identity(), look = Fields.CopySnapshot(M.EnsureDB()), picked = {} }
    if first then
        local keys, valid = MSUF.HistoryProviders.CaptureOne("menu:barKeys")
        if not valid then return false end
        first.externalProviders = { ["menu:barKeys"] = keys }
    end
    local previous = scope == "units" and M.GetGeneralDB().fontKey
    local original = previous and (Looks.PreviousFont() or previous)
    local alreadyMatches
    local done = M.RunWithHistory(Looks.Label(scope, key), "looks:" .. scope .. ":" .. key, function()
        local changed = Looks.Merge(M.EnsureDB(), look, scope == "groups")
        -- Bind a fresh copy of the original edits to the restored unit styles on every return.
        if key == "current" and scope == "units" then
            MSUF.HistoryProviders.Restore(before, "PROFILE_LOOK", "looks:units:current")
        end
        -- A pick equal to the settings still moves Selected once a look was picked (the step holds only the selection).
        if changed == 0 and not Before() then
            alreadyMatches = true
            return false
        end
        -- Inside the step, so the step's after state holds the new selection.
        before = first or before
        before.picked[scope] = key
        if scope == "units" then before.picked.groups = key end
        if changed > 0 then Refresh("PROFILE_LOOK") end
        if scope == "units" then UpdateFontOffer(key, previous, original) end
        return true
    end)
    -- Applying already produced the final, fitted style. Only an intervening edit needs a comparison.
    if done ~= false and Before() then
        Mark(scope, key, false)
        if scope == "units" then Mark("groups", key, false) end
    end
    return done ~= false, alreadyMatches
end
