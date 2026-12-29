-- preview_other_profile_style_smoke.lua <repoRoot> <flavor>
-- A preview of a profile that is not applied shows that profile's own fonts, text colors and bar background tint on unit
-- and group frames, whatever the active profile uses. The global getters still answer for the active one.
local root = assert(arg and arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local world = assert(loadfile(root .. "/tools/tests/client_world.lua"))().New(root, flavor)
local env, core = world.env, world.core
env.TotemFrame, env.MAX_BOSS_FRAMES = false, 5
for _, name in ipairs({ "UnitPower", "UnitPowerMax", "UnitHealth", "UnitHealthMax" }) do env[name] = function() return 100 end end
env.UnitPowerType = function() return 0, "MANA" end
world:Boot()
local failure = world:FirstFailure()
assert(not failure, failure and failure.file .. ": " .. failure.message)
local GF, Config, exports = core.GF, core.UF.Config, core.PublicGlobals
-- The first compile binds the profile; only later swaps of MSUF_DB stay.
Config.Refresh()
GF.EnsureDB()

local function Check(ok, message) if not ok then error(flavor .. ": " .. message, 2) end end
local function Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = Copy(item) end
    return out
end
local function Merge(target, source) for key, value in pairs(source) do target[key] = value end end

local active, plain = env.MSUF_DB, Copy(env.MSUF_DB)
Merge(plain.general, { boldText = false, noOutline = false, fontMonochrome = false, fontSlug = false, textBackdrop = true,
    useCustomFontColor = false, fontColor = "white", nameColorMode = "DEFAULT", nameClassColor = false, darkMode = false,
    barBgColorMode = "custom", classBarBgR = .3, classBarBgG = .2, classBarBgB = .1, classBarBgA = 1 })
for _, key in ipairs({ "powerBarBgColorR", "powerBarBgColorG", "powerBarBgColorB", "powerBarBgColorA" }) do plain.general[key] = nil end
Merge(active.general, { boldText = false, noOutline = false, fontMonochrome = false, fontSlug = true, textBackdrop = true,
    useCustomFontColor = true, fontColorCustomR = 1, fontColorCustomG = 0, fontColorCustomB = 0, fontTextAlpha = .8,
    fontBaselineOffset = 2, fontShadowOpacity = .3, fontShadowDistance = 3, colorHealthTextByHealth = "CLASS", darkMode = false,
    barBgColorMode = "custom", classBarBgR = .8, classBarBgG = .1, classBarBgB = .9, classBarBgA = .7,
    powerBarBgColorR = .1, powerBarBgColorG = .9, powerBarBgColorB = .2, powerBarBgColorA = .6 })
local KINDS = { "party", "raid" }
for _, kind in ipairs(KINDS) do
    Merge(plain["gf_" .. kind], { enabled = true, showName = true, fontOverride = false, nameColorMode = "DEFAULT" })
    Merge(active["gf_" .. kind], { fontOverride = true, useGlobalFontColor = false, fontR = 0, fontG = 1, fontB = 0, fontOutline = "THICKOUTLINE" })
end

local function Use(db)
    env.MSUF_DB = db
    GF.InvalidateConfCache(true)
    Config.Refresh()
    Check(env.MSUF_DB == db, "the test profile was not applied")
end
local function Style(spec)
    local text = spec.text
    local out = { font = spec.font, flags = spec.fontFlags, shadow = spec.fontShadow, shadowAlpha = spec.fontShadowAlpha,
        shadowX = spec.fontShadowX, shadowY = spec.fontShadowY, r = spec.textColor.r, g = spec.textColor.g, b = spec.textColor.b,
        a = spec.textColor.a, nameY = text.nameY, healthY = text.healthY, byClass = text.healthColorByClass }
    for _, bar in ipairs(spec.scope ~= "group" and { "health", "power" } or {}) do
        for _, channel in ipairs({ "r", "g", "b", "a" }) do out[bar .. channel] = spec[bar].background[channel] end
    end
    return out
end
local function CompileUnit(profile) return Style(Config.CompileSpec("player", {}, true, profile)) end
local function CompileGroup(kind, profile)
    return Style(GF.CompileSpecFromConf(kind, profile["gf_" .. kind], 5, profile ~= env.MSUF_DB and profile.general or nil))
end

for name, Compile in pairs({ player = CompileUnit, party = function(p) return CompileGroup("party", p) end,
    raid = function(p) return CompileGroup("raid", p) end }) do
    for _, case in ipairs({ { plain, active, "plain profile" }, { active, plain, "styled profile" } }) do
        local shown, other, label = case[1], case[2], case[3]
        Use(shown)
        local applied = Compile(shown)
        Use(other)
        local preview, own = Compile(shown), Compile(other)
        for field, value in pairs(applied) do
            Check(preview[field] == value, name .. " preview of the " .. label .. " takes " .. field .. " from the active profile: "
                .. tostring(preview[field]) .. ", its own is " .. tostring(value))
        end
        Check(own.flags ~= applied.flags and own.r + own.g * 2 + own.b * 4 ~= applied.r + applied.g * 2 + applied.b * 4, name .. " profiles do not differ; the check proves nothing")
    end
end

-- The shared bar, prediction and highlight settings of a group come from that profile as well: its whole compiled spec is the
-- one it gets once it is applied.
do
    local draft, other = Copy(plain), Copy(plain)
    Merge(draft.general, { highlightEnabled = true, highlightThickness = 2, highlightColor = "white", highlightBorderThickness = 2,
        aggroOutlineMode = 1, dispelOutlineMode = 1, healPredEnabled = true, enableAbsorbBar = true, healAbsorbEnabled = true,
        absorbBarHeight = 10, tempMaxHealthEnabled = true, tempMaxHealthOpacity = .5, aggroMode = "ALL",
        levelColorEasyR = .1, levelColorEasyG = .2, levelColorEasyB = .3 })
    Merge(other.general, { highlightEnabled = false, highlightThickness = 5, highlightColor = "red", highlightBorderThickness = 6,
        aggroOutlineMode = 0, dispelOutlineMode = 0, healPredEnabled = false, enableAbsorbBar = false, healAbsorbEnabled = false,
        absorbBarHeight = 40, tempMaxHealthEnabled = false, tempMaxHealthOpacity = .9, aggroMode = "TANK",
        levelColorEasyR = .4, levelColorEasyG = .5, levelColorEasyB = .6 })
    Merge(draft.bars, { barOutlineThickness = 2, barOutlineLayer = 1, powerBarTexture = "Flat", powerBarBgTexture = "Flat" })
    Merge(other.bars, { barOutlineThickness = 7, barOutlineLayer = 9, powerBarTexture = "Blizzard", powerBarBgTexture = "Skills" })
    local function Flat(value, path, out)
        for key, item in pairs(value) do
            local name = path .. tostring(key)
            if type(item) == "table" then Flat(item, name .. ".", out)
            elseif type(item) ~= "function" and not name:find("Revision", 1, true) and not name:find("Serial", 1, true) then out[name] = item end
        end
        return out
    end
    local function Whole(kind, profile)
        return Flat(GF.CompileSpecFromConf(kind, profile["gf_" .. kind], 5, profile.general, profile), "", {})
    end
    for _, kind in ipairs(KINDS) do
        draft["gf_" .. kind].levelText, other["gf_" .. kind].levelText = true, true
        Use(draft)
        local applied = Whole(kind, draft)
        Use(other)
        local preview, own = Whole(kind, draft), Whole(kind, other)
        for _, field in ipairs({ "border.thickness", "border.layer", "border.highlightThickness", "border.aggro", "border.dispel",
            "border.aggroMode", "power.texture", "power.backgroundTexture", "prediction.heal", "prediction.absorb",
            "prediction.healAbsorb", "prediction.absorbHeight", "tempMaxHealth.enabled", "tempMaxHealth.a",
            "group.hoverHighlightEnabled", "group.hoverHighlightSize", "group.hoverHighlightG", "cornerIndicators.aggroMode",
            "status.level.difficultyColors.10" }) do
            Check(own[field] ~= applied[field], kind .. " " .. field .. " is the same in both profiles; the check proves nothing")
        end
        local wrong = {}
        for field, value in pairs(applied) do
            if preview[field] ~= value then wrong[#wrong + 1] = field .. " " .. tostring(preview[field]) .. " instead of " .. tostring(value) end
        end
        table.sort(wrong)
        Check(#wrong == 0, kind .. " preview reads the active profile: " .. table.concat(wrong, ", "))
    end
end

-- The group painter colors the sample names itself.
Use(active)
local scenes = GF.NewPreviewScene(env.CreateFrame("Frame", nil, env.UIParent), function() end)
scenes:Activate()
local function PaintGroup(kind, profile)
    local scene, conf = scenes:Group(kind), profile["gf_" .. kind]
    scene.choiceProfile = profile
    scene:Configure({ level = 5, ignoreOocFade = true })
    scene:SetChoice(GF.CompileSpecFromConf(kind, conf, 4, profile.general, profile), conf)
    scene:Show(4, { immediate = true })
    return scene:Frames()[1]
end
local function PaintedName(profile)
    local name = PaintGroup("party", profile).nameText
    local r, g, b, a = name:GetTextColor()
    return table.concat({ r, g, b, a }, " ")
end
Check(PaintedName(plain) == "1 1 1 1", "party preview paints the names in the active profile's color: " .. PaintedName(plain))

local resolve = core.Media.ResolveStatusbarTextureKey
local textures = Copy(plain)
active.general.barTexture, active.general.barBackgroundTexture = "RaidHP", "RaidPower"
for _, kind in ipairs(KINDS) do
    local conf, general = textures["gf_" .. kind], textures.general
    local function CheckTextures(fill, background)
        local frame = PaintGroup(kind, textures)
        Check(frame.hpBar:GetStatusBarTexture():GetTexture() == resolve(fill), kind .. " wrong preview fill")
        Check(frame.bg:GetTexture() == resolve(background), kind .. " wrong preview background")
    end
    conf.barStyle = { barTexture = false, barBackgroundTexture = false }
    general.barTexture, general.barBackgroundTexture = "Flat", "MSUF Lucent"
    CheckTextures("Flat", "MSUF Lucent")
    conf.barStyle.barTexture, conf.barTexture = true, "Blizzard"
    CheckTextures("Blizzard", "MSUF Lucent")
    conf.barStyle.barTexture, conf.barStyle.barBackgroundTexture = false, true
    conf.barBackgroundTexture, conf.barBgTexture = nil, "Skills"
    CheckTextures("Flat", "Skills")
    conf.barBackgroundTexture = ""
    CheckTextures("Flat", "Flat")
    general.barTexture, general.barBackgroundTexture = nil, nil
    conf.barStyle.barBackgroundTexture = false
    CheckTextures(nil, nil)
    Check(GF.ResolveBarTexture(kind, conf) == resolve("RaidHP") and GF.ResolveBarBgTexture(kind, conf) == resolve("RaidPower"),
        kind .. " active texture getters changed")
end

-- Legacy clipping is applied to the name region, not to the underlying sample string.
local names = Copy(plain)
active.shortenNames, names.shortenNames = false, true
names.general.nameFormat, names.general.shortenNameMaxChars, names.general.shortenNameShowDots = nil, 4, false
for _, kind in ipairs(KINDS) do
    local conf = names["gf_" .. kind]
    local scene = scenes:Group(kind)
    scene:SetSample({ name = "Slickrock", class = "WARRIOR" })
    conf.nameFormat, conf.fontStyle = nil, {}
    local function CheckClip(maxChars)
        local frame = PaintGroup(kind, names)
        local name, text = frame.nameText, frame.MSUFSpec.text
        Check(name:IsShown() and name:GetText() == "Slickrock", kind .. " sample name missing")
        Check(text.nameShorten == (maxChars > 0) and text.nameShortenMax == maxChars, kind .. " wrong shortening length")
        if maxChars > 0 then
            local clip = frame._msufNameInlineClip
            Check(clip and name:GetParent() == clip and clip:GetWidth() < name:GetStringWidth(), kind .. " sample was not clipped")
        else
            Check(name:GetParent() ~= frame._msufNameInlineClip, kind .. " sample still clipped")
        end
    end
    names.shortenNames, active.shortenNames = true, false
    CheckClip(4)
    conf.fontStyle.nameMaxChars, conf.nameMaxChars = true, 3
    CheckClip(3)
    names.shortenNames, active.shortenNames = false, true
    CheckClip(0)
    names.shortenNames = nil
    CheckClip(0)
    conf.fontStyle.nameShortenEnabled, conf.nameShortenEnabled = true, true
    conf.nameNoEllipsis, conf.nameMaxChars = true, 4
    CheckClip(4)
    conf.fontStyle.nameFormat, conf.nameFormat = true, "FULL"
    Check(not PaintGroup(kind, names).MSUFSpec.text.nameShorten, kind .. " FULL should prevent clipping")
end

-- Both group and unit scenes must paint the selected palette on the actual strings.
local palette = Copy(plain)
active.classColors = { WARRIOR = { r = .7, g = .8, b = .9 } }
palette.classColors = { WARRIOR = { r = .2, g = .3, b = .4 } }
palette.general.nameClassColor, palette.general.colorHealthTextByHealth = true, "CLASS"
palette.general.fontTextAlpha = .7
palette.targettarget.enabled, palette.targettarget.showName, palette.targettarget.showHP = true, true, true
palette.gf_raid.showHPText, palette.gf_raid.textCenter = true, "PERCENT"
local function Color(region, expected, label)
    Check(region and region:IsShown(), label .. " missing")
    local r, g, b, a = region:GetTextColor()
    local actual = table.concat({ r, g, b, a }, " ")
    Check(actual == expected, label .. " uses " .. actual .. " instead of " .. expected)
end
local function HealthRegion(frame)
    for _, key in ipairs({ "hpTextCenter", "hpTextLeft", "hpTextRight" }) do
        if frame[key] and frame[key]:IsShown() then return frame[key] end
    end
end
local function CheckPalette(profile, expected)
    local unit = scenes:Unit("targettarget")
    unit.choiceProfile = profile
    unit:Show()
    local frame = unit:Frame()
    Color(frame.nameText, expected, "targettarget name")
    Color(HealthRegion(frame), expected, "targettarget health")
    for _, kind in ipairs(KINDS) do
        local group = PaintGroup(kind, profile)
        Color(group.nameText, expected, kind .. " name")
        Color(HealthRegion(group), expected, kind .. " health")
    end
end
Use(active)
for _, kind in ipairs(KINDS) do scenes:Group(kind):SetSample({ name = "Warrior", class = "WARRIOR" }) end
CheckPalette(palette, "0.2 0.3 0.4 0.7")
local other = Copy(palette)
other.classColors.WARRIOR = { r = .6, g = .5, b = .4 }
CheckPalette(other, "0.6 0.5 0.4 0.7")
CheckPalette(palette, "0.2 0.3 0.4 0.7")
world:EnterCombat()
Check(not scenes:Unit("targettarget"):Show() and not scenes:Group("party"):Show(4, { immediate = true }), "combat preview")
world:LeaveCombat()
CheckPalette(palette, "0.2 0.3 0.4 0.7")
palette.general.nameClassColor, palette.general.colorHealthTextByHealth = false, false
for _, kind in ipairs(KINDS) do
    local conf = palette["gf_" .. kind]
    conf.fontStyle = { nameColorMode = true, colorHealthTextByHealth = true }
    conf.nameColorMode, conf.colorHealthTextByHealth = "CLASS", "CLASS"
    local frame = PaintGroup(kind, palette)
    Color(frame.nameText, "0.2 0.3 0.4 0.7", kind .. " local class name")
    Color(HealthRegion(frame), "0.2 0.3 0.4 0.7", kind .. " local class health")
    conf.nameColorMode, conf.nameColorR, conf.nameColorG, conf.nameColorB = "CUSTOM", .1, .2, .3
    Color(PaintGroup(kind, palette).nameText, "0.1 0.2 0.3 0.7", kind .. " custom name")
    conf.nameColorMode = "DEFAULT"
    Color(PaintGroup(kind, palette).nameText, "1 1 1 0.7", kind .. " default name")
end

-- Reusing the scene must not reuse a previous or active NPC palette.
local target = scenes:Unit("target")
active.npcColors = { neutral = { r = .8, g = .1, b = .2 } }
Config.RefreshSettingsCache()
local function CheckNeutral(colors, expected)
    palette.npcColors = colors
    palette.general.barMode, palette.general.npcNameRed = "class", true
    palette.target.enabled, palette.target.showName = true, true
    target.choiceProfile = palette
    assert(target:Show())
    local frame = target:Frame()
    Color(frame.nameText, expected .. " 0.7", "neutral name")
    local r, g, b = frame.hpBar:GetStatusBarColor()
    Check(table.concat({ r, g, b }, " ") == expected, "wrong neutral fill: " .. table.concat({ r, g, b }, " "))
end
CheckNeutral({ neutral = { .4, .5, .6 } }, "0.4 0.5 0.6")
CheckNeutral(nil, "1 1 0")
CheckNeutral({ neutral = { r = .2, g = .3, b = .4 } }, "0.2 0.3 0.4")
world:EnterCombat()
Check(not target:Show() and not target:RefreshData(false), "painted NPC sample in combat")
world:LeaveCombat()
CheckNeutral({ neutral = { .4, .5, .6 } }, "0.4 0.5 0.6")

-- Callers without arguments (also the Suite) keep the active profile.
local function Is(name, ...)
    local got = { exports[name]() }
    for index, value in ipairs({ ... }) do Check(got[index] == value, name .. " no longer answers for the active profile") end
end
Is("MSUF_GetConfiguredFontColor", 1, 0, 0)
Is("MSUF_GetFontFlags", "OUTLINE,SLUG")
Is("MSUF_GetBarBackgroundTintRGBA", .8, .1, .9, .7)
Is("MSUF_GetPowerBarBackgroundTintRGBA", .1, .9, .2, .6)
Check(GF.ResolveFontFlags("party") == "OUTLINE,SLUG" and select(2, GF.ResolveFontColor("party")) == 1
    and select(2, GF.ResolveNameColor("party")) ~= nil, "the group font getters no longer answer for the active profile")
Use(plain)
local resolveFontColor = GF.ResolveFontColor
GF.ResolveFontColor = function(kind, conf, ...)
    Check(conf == plain.gf_party and select("#", ...) == 0, "active name fallback passed a redundant profile argument")
    return resolveFontColor(kind, conf, ...)
end
Check(GF.ResolveNameColor("party", "MAGE") == 1, "wrong inherited name color")
GF.ResolveFontColor = resolveFontColor
Is("MSUF_GetConfiguredFontColor", 1, 1, 1)
Is("MSUF_GetFontFlags", "OUTLINE")
Is("MSUF_GetPowerBarBackgroundTintRGBA", .3, .2, .1, 1)
print("preview_other_profile_style_smoke: OK (" .. flavor .. ")")
