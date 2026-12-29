-- Looks for all frames (Unit Frames > All frames, Group Frames > All groups): a look changes exactly its look settings.
--   lua tools/tests/menu_looks_smoke.lua <repo root> <Mainline|Forever|...> [suite root]
-- Without a Suite root the Suite checkout next to the repository is used when it exists; else the Suite presets are left out
-- and a made-up look stands in (every number and switch of a profile changed, so every family of keys is exercised).
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local client = arg[2] or "Mainline"
local suiteRoot = arg[3]
if not suiteRoot then
    local probe = io.open(root .. "/../MSUF-Suite/MSUF_Suite_Presets/WayfarerFactory.lua", "rb")
    if probe then probe:close() suiteRoot = root .. "/../MSUF-Suite" end
end
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Emulator = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local w = World.Open(root, client, { beforeCore = function(world)
    World.InstallNativeUnitInputs(world)
    world.env.C_EncodingUtil = Emulator.New()
    local enum = world.env.Enum
    enum.CompressionMethod, enum.CompressionLevel = Emulator.CompressionMethod, Emulator.CompressionLevel
end, clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true })
local env, core, M = w.env, w.core, w.M
local Looks, Rules, Fields = M.Looks, M.LookRules, core.ProfileFields
local function Check(ok, message) if not ok then error(client .. ": " .. message, 2) end return ok end
-- The fixture writes the active profile raw; a menu writer announces it (ApplyService.NoteWrite) before a repaint.
local function Wrote() core.ApplyService.NoteWrite() end
do
    local first = M.FramePicture.Create(env.UIParent, 160, 60)
    local second = M.FramePicture.Create(env.UIParent, 160, 60)
    local function Paint(picture, sample)
        Check(picture:Paint("party", nil, 1, sample, 0), "party picture did not paint")
        return picture.root.units.party
    end
    local scene = Paint(first)
    first:Rest()
    local compile, paints = scene.Compile, 0
    scene.Compile = function(self)
        paints = paints + 1
        return compile(self)
    end
    Paint(first)
    scene.Compile = compile
    Check(paints == 1 and scene:Frame():IsShown(), "restored party picture painted " .. paints .. " times")
    local original = scene.spec
    local align, x = original.text.nameAnchor, original.text.nameX
    local other = Paint(second, { leftName = true })
    Check(other.spec.text.nameX == 3 and original.text.nameAnchor == align and original.text.nameX == x,
        "an aligned sample changed the ordinary group preview")
    Check(Paint(second).spec == original, "unchanged group members recompiled the same spec")
    Wrote()
    Check(Paint(first).spec ~= original, "announced write reused the previous group spec")
    local _, _, _, measured = M.FramePicture.Size("player")
    Check(first:Paint("player") and first.root.units.player.spec == measured, "unit was compiled again after sizing")
    local trial = M.CopyPlan.NewTrial()
    local width = measured.width
    trial.player.width = width + 37
    Check(first:Paint("player", trial) and first.root.units.player.spec.width == width + 37, "private width missing")
    Check(measured.width == width and first:Paint("player") and first.root.units.player.spec == measured,
        "private picture overwrote the current profile's size")
    first:Hide()
    second:Hide()
end
local function Profile() return core.ProfileVariants.BaseSnapshot(env.MSUF_DB, true) end

-- The look of a changed path: the class of its first prefix a rule names.
local function ClassOf(path)
    local first, rest = path:match("^([^.]+)%.?(.*)$")
    local family = Rules.roots[first]
    if not family then return Looks.Classify("root", first), first end
    local prefix
    for part in rest:gmatch("[^.]+") do
        prefix = prefix and prefix .. "." .. part or part
        local class = Looks.Classify(family, prefix)
        if class then return class, first end
    end
    return nil, first
end
-- A group's ownership flag of a kept font value (fontStyle.<key>) may be written only to keep the value its own or
-- inherited as before, when the look's shared fontOverride flag changes.
local function KeptOwner(before, after, path)
    local root, key = path:match("^(gf_[^.]+)%.fontStyle%.([^.]+)$")
    if not root or Rules.roots[root] ~= "group" or Looks.Classify("group", key) ~= "keep" then return false end
    local Owned = core.UF.FontKeyOwned
    return Owned(before[root], key) == Owned(after[root], key)
end
local function Diff(a, b, prefix, out)
    for key, value in pairs(a) do
        local path = prefix and prefix .. "." .. tostring(key) or tostring(key)
        if type(value) == "table" and type(b[key]) == "table" then Diff(value, b[key], path, out)
        elseif not Fields.Equal(value, b[key]) then out[path] = true end
    end
    for key, value in pairs(b) do
        local path = prefix and prefix .. "." .. tostring(key) or tostring(key)
        if a[key] == nil then
            if type(value) == "table" then Diff({}, value, path, out) else out[path] = true end
        end
    end
    return out
end

------------------------------------------------------------------ looks
local presets = {}
local suiteLooks = {}
if suiteRoot then
    local P = {}
    for _, file in ipairs({ "ModernDark", "Blizzard", "Wayfarer", "Yulu" }) do
        assert(loadfile(suiteRoot .. "/MSUF_Suite_Presets/" .. file .. "Factory.lua"))("MSUF_Suite_Presets", P)
    end
    presets = { { key = "modernDark", compact = P.ModernDarkUnitFramesCompact }, { key = "wayfarer", compact = P.WayfarerFramesCompact },
        { key = "yulu", compact = P.YuluFramesCompact }, { key = "blizzard", compact = P.BlizzardFramesCompact } }
    suiteLooks = { "modernDark", "wayfarer", "yulu", "blizzard" }
end
-- The made-up look: every number one higher and every switch turned, exported like a profile string.
local factory = Profile()
local function Mutate(t)
    for key, value in pairs(t) do
        if type(value) == "number" then t[key] = value + 1
        elseif type(value) == "boolean" then t[key] = not value
        elseif type(value) == "table" then Mutate(value) end
    end
end
local made = M.DeepCopy(factory)
-- Gameplay helpers and menu preferences stay: the harness has no spec data, and the menu writes its own window back.
for root, value in pairs(made) do
    if type(value) == "table" and root ~= "gameplay" and root ~= "general" then Mutate(value) end
end
for key, value in pairs(made.general) do
    if Fields.GeneralOwner(key) ~= "profile" then
        local one = { value }
        Mutate(one)
        made.general[key] = one[1]
    end
end
made._msufProfileSchema, made._msufStateSchema = factory._msufProfileSchema, factory._msufStateSchema
-- Like an import: the profile runtime starts a new identity, so "Current look" starts over.
local function Commit(profile)
    core.ProfileRuntime.BeforeMutation()
    Check(core.ProfileImportReview.Commit(assert(core.ProfileImportReview.PrepareSnapshot(profile)), true), "a starting profile did not commit")
    w:RunTimers()
end
Commit(made)
local madeOk, madeCompact = env.MSUF_ExportExternal(env.MSUF_ActiveProfile)
Check(madeOk and type(madeCompact) == "string", "the made-up look did not export")
Commit(factory)
-- Without the Suite, Unit Frames and Group Frames still expose all four look presets from StandaloneFramePresets.
do
    local standalone = Looks.Presets(true)
    for _, key in ipairs({ "modernDark", "wayfarer", "yulu", "blizzard" }) do
        Check(standalone[key] ~= nil, "standalone Looks.Presets(true) is missing " .. key)
        local look = Check(Looks.Stage(key), "standalone Looks.Stage failed for " .. key)
        if key == "wayfarer" or key == "blizzard" then
            local path = look.player and look.player.texLayerCustomTexturePath
            Check(type(path) == "string" and path:find("MidnightSimpleUnitFrames\\Media\\Presets\\", 1, true),
                "standalone " .. key .. " did not use Core preset artwork: " .. tostring(path))
        end
    end
    for _, scope in ipairs({ "units", "groups" }) do
        Commit(factory)
        local before = Profile()
        Check(Looks.Apply("wayfarer", scope), "standalone wayfarer did not apply to " .. scope)
        w:RunTimers()
        Check(next(Diff(before, Profile(), nil, {})) ~= nil, "standalone wayfarer changed nothing on " .. scope)
        Check(Looks.Apply("current", scope), "standalone Current look failed on " .. scope)
        w:RunTimers()
        Check(next(Diff(before, Profile(), nil, {})) == nil, "standalone Current look left diff on " .. scope)
    end
    Commit(factory)
end
presets[#presets + 1] = { key = "made", compact = madeCompact }
local suitePresets = core.SuiteLink.SetupFramePresets
-- The synthetic looks are compact payloads, not entries for the dashboard's full catalog.
core.SuiteLink.SetupFramePresets = function(options)
    if options and (options.key or options.keysOnly) then return presets end
    return suitePresets(options)
end
local keys = { "default", "made" }
for _, key in ipairs(suiteLooks) do keys[#keys + 1] = key end

------------------------------------------------------------------ rules name every key
local starts = { { name = "MSUF Default", profile = Profile() } }
local own = M.DeepCopy(factory)
own.player.width, own.player.nameFontSize, own.target.barTexture, own.gf_party.width = 301, 21, "Smooth", 199
own.gf_raid = own.gf_raid or {}
own.gf_raid.height = 16
own.player.height, own.target.height, own.targettarget.height = 22, 18, 12
-- Switches a look never turns (power bars, tooltips), look switches it does (opacity), and remembered shared defaults.
own.player.showPowerBar, own.player.opacityEnabled, own.bars.showPlayerPowerBar = false, false, false
own.arena.showTrinket = false
local ownParty = own.gf_party
ownParty.powerBarEnabled, ownParty.powerShowHealer, ownParty.opacityEnabled = false, false, false
own.general.dispelOutlineMode, ownParty.dispelOutlineMode = 1, 0
own.general.cooldownAnchorPosition, own.general.cooldownAnchorLayoutY = "BOTTOM", -167.5
own.general.cooldownAnchorLayoutPlayerY, own.general.cooldownAnchorLayoutTargetY = -8, 8
-- Absorbs switched off are one choice in two keys; the defaults pass of an import reads the mode and rewrites the switch.
for _, conf in ipairs({ own.general, own.player, ownParty }) do conf.enableAbsorbBar, conf.absorbTextMode = false, 1 end
ownParty.barStyle = ownParty.barStyle or {}
ownParty.barStyle.dispelOutlineMode = true
-- Castbar and interrupt features that are switched on, and the provider a switched-off castbar goes back to.
local FEATURES = { "castbarShowLatency", "castbarShowLatencyText", "castbarShowPushback", "castbarShowChannelTicks", "castbarChannelTickSound",
    "castbarAccentLastTick", "castbarPlayerShowSpellRank", "kickReadyTimeMarker", "kickReadyTimeSegment" }
for _, key in ipairs(FEATURES) do own.general[key] = true end
own.general.castbarPlayerBackendBeforeHide = "BLIZZARD"
-- Timer bars live in one table, Weapon Enchants is a switch: no look has a value for them.
own.general.castbarTimers = { breath = { enabled = true, x = 321, y = -45, width = 333, anchor = "player" } }
own.auras3 = own.auras3 or {}
own.auras3.shared = own.auras3.shared or {}
own.auras3.shared.showWeaponEnchants = true
-- An outline of Party's own through the shared override flag, with no flag of its own.
ownParty.fontOverride, ownParty.fontOutline = true, "THICKOUTLINE"
if type(ownParty.fontStyle) == "table" then ownParty.fontStyle.fontOutline = nil end
ownParty.spellIndicators = ownParty.spellIndicators or {}
ownParty.spellIndicators.style = ownParty.spellIndicators.style or {}
ownParty.spellIndicators.style.showTooltip = false
ownParty.auras = ownParty.auras or {}
ownParty.auras.buff = ownParty.auras.buff or {}
ownParty.auras.buff.trackedShowTooltip = false
-- Filters, tracked choices and list orders no look has a value for.
ownParty.auras.debuff = ownParty.auras.debuff or {}
ownParty.auras.debuff.hideBlizzardHidden = true
ownParty.spellIndicators.sortOrder = { HolyPriest = { "Renew", "PrayerOfMending" } }
ownParty.buffCoverageBlessingPriorities, ownParty.buffCoverageBlessingTank1, ownParty.buffCoverageBlessingWARRIOR = true, 6, 1
for root, family in pairs(Rules.roots) do
    local conf = own[root]
    if family == "unit" and conf then
        conf.unitDispelOverlayEnabled, conf.unitDispelSymbolEnabled = true, true
    elseif family == "group" and conf then
        conf.dispelOverlayEnabled, conf.dispelSymbolEnabled = true, true
    end
end
own.general.frameDefaults = { showName = false, nameFontSize = 21 }
own.general.frameDefaultOverrides = { ["player.nameFontSize"] = true }
starts[2] = { name = "own changes", profile = own }
starts[3] = { name = "made-up", profile = assert(Looks.Stage("made")) }
if suiteRoot then starts[3] = { name = "Yulu", profile = assert(Looks.Stage("yulu")) } end
for _, start in ipairs(starts) do
    for _, key in ipairs(keys) do
        local look = Check(Looks.Stage(key), key .. " did not stage")
        local copy = M.DeepCopy(start.profile)
        local _, unnamed = Looks.Merge(copy, look, false)
        Check(#unnamed == 0, "no look rule names " .. tostring(unnamed[1]) .. " (" .. key .. " on " .. start.name .. ")")
        _, unnamed = Looks.Merge(M.DeepCopy(look), start.profile, false)
        Check(#unnamed == 0, "no look rule names " .. tostring(unnamed[1]) .. " (" .. start.name .. ")")
    end
end

-- Every setting an editor row saves is named as well: a profile holds only the keys somebody changed. saves: the row's access by key.
local saves = {}
do
    local unnamed = {}
    local function Name(path)
        if type(path) == "table" then
            for _, item in ipairs(path.keys or path) do Name(item) end
        elseif path then
            local class, rootKey = ClassOf(path)
            if Rules.roots[rootKey] and not class then unnamed[path] = true end
        end
    end
    local function Row(row, scope)
        local access = M.EditorSpecs.Access(row, scope)
        saves[row.key] = saves[row.key] or access
        Name(row.key)
        if access then
            Name(access.declaration.setting)
            Name(access.declaration.companionWrites)
        end
    end
    for editor, prefix in pairs({ ["Unit frames"] = "", ["Party/Raid"] = "gf_" }) do
        for _, scope in ipairs(M.EditorCatalog.Scopes(editor)) do
            for _, part in ipairs(M.EditorCatalog.Scope(editor, scope)) do
                for _, group in ipairs(part.groups) do
                    for _, row in ipairs(group.rows) do
                        if row.kind ~= "button" then Row(row, prefix .. scope) end
                    end
                end
            end
        end
    end
    Check(not next(unnamed), "no look rule names " .. tostring(next(unnamed)) .. ", which an editor row saves")
end

------------------------------------------------------------------ applying
-- Named here on their own, not through the rules: what a look must never change.
local FIXED = {}
for _, rootKey in ipairs({ "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget", "boss", "arena" }) do
    for _, key in ipairs({ "width", "height", "offsetX", "offsetY", "point", "relativePoint", "anchorFrameName", "anchorToUnitframe",
        "unitDispelOverlayEnabled", "unitDispelSymbolEnabled", "dispelOutlineMode", "barStyle.dispelOutlineMode",
        "enableAbsorbBar", "absorbTextMode", "barStyle.absorbTextMode",
        "enabled", "spacing", "useBlizzardFrame", "portraitClickable", "powerBarDetached", "detachedPowerBarWidth", "detachedPowerBarOffsetX" }) do
        FIXED[#FIXED + 1] = rootKey .. "." .. key
    end
end
for _, rootKey in ipairs({ "gf_party", "gf_raid", "gf_mythicraid", "gf_priority" }) do
    for _, key in ipairs({ "width", "height", "offsetX", "offsetY", "point", "relativePoint", "anchorMode", "enabled", "spacing", "growth",
        "groupGrowth", "sortMode", "sortByRole", "roleOrder", "unitsPerColumn", "maxColumns", "clickCastEnabled", "showPlayer", "showSolo",
        "dispelOverlayEnabled", "dispelSymbolEnabled", "dispelEnabled", "hlDispelEnabled", "debuffStripeEnabled",
        "dispelOutlineMode", "barStyle.dispelOutlineMode", "enableAbsorbBar", "absorbTextMode", "barStyle.absorbTextMode",
        "auras.buff.filterToken", "auras.buff.blacklist", "auras.debuff.filterToken", "auras.debuff.blacklist", "auras.buff.x",
        "auras.buff.anchor", "auras.debuff.hideBlizzardHidden", "spellIndicators.specs", "spellIndicators.sortOrder",
        "buffCoverageBlessingPriorities", "buffCoverageBlessingTank1", "buffCoverageBlessingWARRIOR",
        "healerManaX", "healerManaY", "healerManaWidth", "healerManaHeight", "petsEnabled", "targetsEnabled", "tier20Width" }) do
        FIXED[#FIXED + 1] = rootKey .. "." .. key
    end
end
for _, key in ipairs({ "general.unitDispelOverlayEnabled", "general.unitDispelSymbolEnabled", "general.dispelOutlineMode",
    "general.enableAbsorbBar", "general.absorbTextMode",
    "general.dispelBorderEnabled", "general.hlDispelBorderEnabled", "general.castbarPlayerBarWidth",
    "general.castbarPlayerOffsetX", "general.castbarTargetDetached", "general.castbarTimers",
    "general.cooldownAnchorPosition", "general.cooldownAnchorLayoutY", "general.cooldownAnchorLayoutPlayerY", "general.cooldownAnchorLayoutTargetY",
    "general.enablePlayerCastbar", "general.bossCastbarOffsetY", "general.anchorToCooldown", "general.unitTooltipMode", "general.editModeSnapEnabled",
    "general.msuf2WindowW", "bars.classPowerWidth", "bars.classPowerOffsetY", "bars.showClassPower", "bars.playerHPBarEnabled",
    "auras3.perUnit.player.filters", "auras3.perUnit.target.layout.buffAnchor", "auras3.shared.maxBuffs", "auras3.shared.showWeaponEnchants", "auras3.customContainers",
    "auras3.showTarget", "gameplay", "swingTimers", "player.showPowerBar", "target.showPowerBar", "gf_party.powerBarEnabled",
    "gf_party.powerShowHealer", "gf_raid.powerShowTank", "bars.showPlayerPowerBar", "bars.showTargetPowerBar",
    "gf_party.spellIndicators.style.showTooltip", "gf_party.auras.buff.trackedShowTooltip" }) do
    FIXED[#FIXED + 1] = key
end
for _, key in ipairs(FEATURES) do FIXED[#FIXED + 1] = "general." .. key end
FIXED[#FIXED + 1] = "general.castbarPlayerBackendBeforeHide"
-- Look settings that must come out as the look has them.
local FOLLOW = { units = { "player.opacityEnabled", "gf_party.opacityEnabled", "general.frameDefaults",
    "general.frameDefaultOverrides" }, groups = { "gf_party.opacityEnabled" } }
local function Read(profile, path)
    local value = profile
    for part in path:gmatch("[^.]+") do
        if type(value) ~= "table" then return nil end
        value = value[part]
    end
    return value
end
local SIZE_KEYS = { "nameFontSize", "hpFontSize", "powerFontSize" }
local OFFSET_KEYS = { "nameOffsetY", "hpOffsetY", "powerOffsetY" }
local function CheckTexts(profile, look, groupsOnly, label)
    for rootKey, family in pairs(Rules.roots) do
        local conf, from = profile[rootKey], look[rootKey]
        if (family == "group" or family == "unit" and not groupsOnly) and type(conf) == "table" and type(from) == "table" then
            local height, made = tonumber(conf.height), tonumber(from.height)
            -- A text the look places inside its frame stays inside a lower one.
            for _, key in ipairs(height and made and height > 0 and height < made and OFFSET_KEYS or {}) do
                local offset, original = tonumber(conf[key]), tonumber(from[key])
                if offset and original and math.abs(original) <= made / 2 then
                    Check(math.abs(offset) <= height / 2 + 0.5, label .. ": " .. rootKey .. "." .. key .. " " .. offset
                        .. " puts the text outside its frame of height " .. height)
                end
            end
            -- Group frames keep their own text sizes (checked below: a look never writes them).
            if family == "unit" and height and made and height > 0 and made > 0 then
                for _, key in ipairs(SIZE_KEYS) do
                    local size, original = Looks.TextSize(profile, rootKey, key), Looks.TextSize(look, rootKey, key)
                    if size and original and original <= made then
                        Check(size <= height or size <= Looks.MIN_TEXT_SIZE, label .. ": " .. rootKey .. "." .. key .. " " .. size
                            .. " leaves its frame of height " .. height)
                    end
                end
            end
        end
    end
end
-- The bar texture a group frame draws, as GF.ResolveBarTexture / ResolveBarBgTexture pick it (own one or the global one).
local function OwnTexture(conf, field)
    local keys = conf.barStyle
    if type(keys) == "table" and keys[field] ~= nil then return keys[field] == true end
    if conf.barTextureOverride ~= nil then return conf.barTextureOverride == true end
    return conf.hlOverride == true
end
local function GroupTexture(profile, root, field)
    local conf, general = profile[root] or {}, profile.general or {}
    if OwnTexture(conf, field) then
        if field == "barTexture" then return conf.barTexture end
        if conf.barBackgroundTexture == nil then return conf.barBgTexture end
        return conf.barBackgroundTexture
    end
    local bg = general.barBackgroundTexture
    return field == "barTexture" and general.barTexture or (bg == nil or bg == "") and general.barTexture or bg
end
local applied = 0
for _, start in ipairs(starts) do
    for _, key in ipairs(keys) do
        for _, scope in ipairs({ "units", "groups" }) do
            Commit(start.profile)
            local label = scope .. " " .. key .. " on " .. start.name
            local before = Profile()
            local name = "made"
            for _, card in ipairs(Looks.CARDS) do if card.key == key then name = card.name end end
            local ok = Looks.Apply(key, scope)
            local stepName = (scope == "groups" and "All groups" or "All frames") .. ", Look: " .. name
            w:RunTimers()
            local after = Profile()
            if start.profile == own and scope == "groups" then
                core.GF.InvalidateCompiledSpecs("party")
                Check(core.GF.GetCompiledSpec("party").border.dispel == false, label .. " enabled the shared Dispel border on Party")
            end
            local changed = Diff(before, after, nil, {})
            if next(changed) then
                Check(ok, label .. ": changed the profile but reported no change")
                applied = applied + 1
                Check(M.GetHistoryState().undoLabel == stepName, label .. ": not one undo step with its name")
            end
            Check(Fields.Equal(M.AurasParts.SensorPaths(before.auras3), M.AurasParts.SensorPaths(after.auras3)),
                label .. " changed aura sensor keys")
            for path in pairs(changed) do
                local class, rootKey = ClassOf(path)
                Check(class == "look" or KeptOwner(before, after, path), label .. " changed " .. path .. ", which is no look setting")
                if scope == "groups" then
                    Check(Rules.roots[rootKey] == "group" or (Rules.groupShared[rootKey] or {})[path:match("^[^.]+%.([^.]+)")],
                        label .. " changed " .. path .. ", which is no group frame setting")
                end
            end
            for _, path in ipairs(FIXED) do
                Check(Fields.Equal(Read(before, path), Read(after, path)), label .. " changed " .. path)
            end
            if ok then
                for _, path in ipairs(FOLLOW[scope]) do
                    Check(Fields.Equal(Read(after, path), Read(Looks.Stage(key), path)), label .. ": " .. path .. " is not the look's")
                end
            end
            CheckTexts(after, Looks.Stage(key), scope == "groups", label)
            if ok and scope == "groups" then
                for _, field in ipairs({ "barTexture", "barBackgroundTexture" }) do
                    Check(GroupTexture(after, "gf_party", field) == GroupTexture(Looks.Stage(key), "gf_party", field),
                        label .. ": Party draws " .. tostring(GroupTexture(after, "gf_party", field)) .. " as " .. field)
                end
            end
            if next(changed) then
                Check(M.Undo(), label .. ": undo refused")
                w:RunTimers()
                local back = next(Diff(before, Profile(), nil, {}))
                Check(back == nil, label .. ": undo left " .. tostring(back))
                Check(Looks.Selected(scope) == "current" and Looks.Selected("groups") == "current",
                    label .. ": after Undo " .. Looks.Selected(scope) .. " is still selected")
                Check(M.Redo(), label .. ": redo refused")
                w:RunTimers()
                Check(Looks.Selected(scope) == key, label .. ": the picked card is not selected")
                Check(Looks.Apply("current", scope), label .. ": Current look refused")
                w:RunTimers()
                back = next(Diff(before, Profile(), nil, {}))
                Check(back == nil, label .. ": Current look left " .. tostring(back))
            end
        end
    end
end
Check(applied >= #keys * 2, "too few looks changed anything: " .. applied)

do
    local target = { arena = { showTrinket = false, trinketSize = 31 } }
    Looks.Merge(target, { arena = { showTrinket = true, trinketSize = 20 } }, false)
    Check(target.arena.trinketSize == 20, "look did not apply arena trinket size")
    Check(target.arena.showTrinket == false, "look enabled the arena trinket")
    Looks.Merge(target, { arena = {} }, false)
    Check(target.arena.showTrinket == false, "sparse look cleared the arena trinket switch")
end

-- Shared and per-frame appearance must leave display switches, their owners and missing aura sensors intact.
do
    local source, target = M.DeepCopy(factory), M.DeepCopy(factory)
    source.player.showPetXPBar, source.gf_party.healerManaEnabled = true, true
    target.player.showPetXPBar, target.gf_party.healerManaEnabled = false, false
    target.auras3.perUnit.target, target.auras3.perUnit.player.layoutShared = nil, nil
    local sensors = M.AurasParts.SensorPaths(target.auras3)
    local switches = { "enableAbsorbBar", "healAbsorbEnabled", "healPredEnabled", "tempMaxHealthEnabled" }
    for _, key in ipairs(switches) do
        source.general[key], target.general[key] = true, false
        for _, name in ipairs({ "player", "gf_party" }) do
            local from, to = source[name], target[name]
            from.barStyle, to.barStyle = from.barStyle or {}, to.barStyle or {}
            from[key], from.barStyle[key], to[key], to.barStyle[key] = true, false, false, true
        end
    end
    Looks.Merge(target, source, false)
    Check(Fields.Equal(sensors, M.AurasParts.SensorPaths(target.auras3)), "look created missing aura sensor tables")
    Check(not target.player.showPetXPBar and not target.gf_party.healerManaEnabled, "look enabled an extra bar")
    for _, key in ipairs(switches) do
        Check(target.general[key] == false, "look changed shared " .. key)
        for _, name in ipairs({ "player", "gf_party" }) do
            Check(target[name][key] == false and target[name].barStyle[key] == true, "look changed " .. name .. "." .. key)
        end
    end
end

-- Switched-off absorbs stay off through a look and the import after it.
do
    Commit(own)
    Check(Looks.Apply("default", "units"), "Default did not apply with absorbs off")
    w:RunTimers()
    for _, step in ipairs({ "a look", "the next import" }) do
        local general = Profile().general
        Check(general.enableAbsorbBar == false and general.absorbTextMode == 1, step .. " split or turned on the absorb switch: "
            .. tostring(general.enableAbsorbBar) .. "/" .. tostring(general.absorbTextMode))
        Commit(Profile())
    end
end

-- Default may omit a saved form or auto-hide choice. Neither the pick nor Current look controls resource visibility.
do
    Commit(factory)
    local bars = M.EnsureDB().bars
    local kept = { classPowerCatVisibility = 4, classPowerCasterVisibility = 2, classPowerBearVisibility = 3,
        classPowerMoonkinVisibility = 4, showArcaneWindow = true, showIgnorePain = true, showChargedComboPoints = false,
        classPowerShowPrediction = false, guardianIronfurShowHashLines = false, manaRegenPause = true, manaGainPulse = true,
        classPowerSyncPlayerPowerOOC = true, playerHPBarEnabled = true, showClassPower = false, showAltMana = true }
    for _, prefix in ipairs({ "classPower", "altMana", "playerHPBar", "playerPower", "resourceExtra" }) do
        for _, suffix in ipairs({ "IndependentVisibility", "HideWhenEmpty", "HideWhenFull", "HideOOC" }) do kept[prefix .. suffix] = true end
    end
    for key, value in pairs(kept) do bars[key] = value end
    local defaultTexture = Looks.Stage("default").bars.classPowerTexture
    bars.classPowerTexture = defaultTexture == "Solid" and "Blizzard" or "Solid"
    Check(Looks.Apply("default", "units"), "Default did not apply to a custom resource")
    Check(M.EnsureDB().bars.classPowerTexture == defaultTexture, "Default kept the custom resource texture")
    for key, value in pairs(kept) do Check(M.EnsureDB().bars[key] == value, "Default changed " .. key) end
    M.EnsureDB().bars.classPowerCatVisibility = 2
    Check(Looks.Apply("current", "units") and M.EnsureDB().bars.classPowerCatVisibility == 2, "Current look reset Cat Form")
end

-- Promoting an inherited colour must not activate dormant local channels.
do
    local source, target = M.DeepCopy(factory), M.DeepCopy(factory)
    source.general.barMode, source.general.unifiedBarR = "unified", .9
    source.gf_party.gfUnifiedG = .3
    Looks.Merge(target, source, true)
    Check(target.gf_party.gfBarMode == "unified" and target.gf_party.gfUnifiedR == .9
        and target.gf_party.gfUnifiedG == source.general.unifiedBarG
        and target.gf_party.gfUnifiedB == source.general.unifiedBarB, "inherited RGB mixed with local swatches")
    source.general.barMode, source.general.enableHealthGradient = "gradient", true
    target.general.barMode, target.general.enableHealthGradient = "gradient", false
    Looks.Merge(target, source, true)
    Check(target.gf_party.gfBarMode == "gradient", "disabled live gradient replaced the look's gradient")
end

-- All groups must draw the preset's health colours even under a different global bar mode.
do
    local dark = M.DeepCopy(factory)
    dark.general.barBgColorMode, dark.general.classBarBgR = "class", .73
    dark.general.barMode, dark.general.darkBarR, dark.general.darkBarG, dark.general.darkBarB = "dark", .13, .24, .35
    for _, root in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        dark[root].gfBarMode = "unified"
    end
    Commit(dark)
    local before = Profile()
    Check(Looks.Apply("default", "groups"), "Default did not replace unified groups")
    w:RunTimers()
    for _, kind in ipairs({ "party", "raid", "mythicraid" }) do
        core.GF.InvalidateCompiledSpecs(kind)
        Check(core.GF.GetCompiledSpec(kind).health.backgroundColorMode == "custom", kind .. " inherited class background")
        Check(core.GF.GetCompiledSpec(kind).health.mode == "class", kind .. " Default inherited the global dark bar")
    end
    local priority = core.GF.GetCompiledSpec(core.GF.GetPriorityBaseKind(), { _msufGFPriorityFrame = true }, "player")
    Check(priority.health.mode == "class", "Priority inherited the global dark bar")
    local party = M.EnsureDB().gf_party
    Check(party.barBgColorOverride and party.bgR == factory.general.classBarBgR, "Default kept the live background tint")
    Check(M.EnsureDB().general.barMode == "dark", "All groups recoloured unit frames")
    Check(Looks.Apply("current", "groups"), "Current did not restore unified groups")
    Check(not next(Diff(before, Profile(), nil, {})), "Current lost the previous group colours")
end

do
    local dark = M.DeepCopy(factory)
    dark.general.barMode = "dark"
    Commit(dark)
    local before = Profile()
    Check(Looks.Apply("default", "groups"), "inherited dark groups kept the global mode")
    w:RunTimers()
    Check(Looks.Apply("current", "groups"), "Current did not restore inherited dark groups")
    w:RunTimers()
    Check(not next(Diff(before, Profile(), nil, {})), "Current added local overrides to inherited groups")
end

-- The bar textures a group (frame: one of its members) is compiled to draw.
local function BarTextures(kind, frame)
    core.GF.InvalidateCompiledSpecs(kind)
    local health = core.GF.GetCompiledSpec(kind, frame, frame and "player").health
    return tostring(health.texture) .. " over " .. tostring(health.backgroundTexture)
end
-- Priority frames draw their group's bar textures, after a card on All groups and after the next texture change of the group.
do
    local member = { _msufGFPriorityFrame = true }
    local function CheckMember(when)
        local drawn, group = BarTextures("party", member), BarTextures("party")
        Check(drawn == group, when .. " the Priority frames draw " .. drawn .. ", their group " .. group)
    end
    Commit(factory)
    Check(Looks.Apply("blizzard", "groups"), "Blizzard did not apply to the groups")
    w:RunTimers()
    CheckMember("After the Blizzard look on All groups")
    local look = BarTextures("party")
    M.GroupPage.Set("party", "barTexture", "Flat")
    w:RunTimers()
    Check(BarTextures("party") ~= look, "a new Party texture changed nothing")
    CheckMember("After a new Party texture")
end

-- A Party marked as using its own bar settings, but left without a texture by the look, draws the look's shared one.
do
    Commit(factory)
    Check(Looks.Apply("modernDark", "groups"), "Modern Dark did not apply to the groups")
    w:RunTimers()
    local look = BarTextures("party")
    local old = M.DeepCopy(factory)
    old.gf_party.barTexture, old.gf_party.barBgTexture, old.gf_party._barTextureOverrideMigrated = "Flat", "Flat", nil
    old.general.barTexture = "Blizzard"
    for name, start in pairs({ ["An older profile with own Party textures"] = function() Commit(old) end,
        ["Party's Saved bar style"] = function()
            Commit(factory)
            M.EnsureDB().gf_party.barTexture = "Blizzard"
            M.EnsureDB().general.barTexture = "Blizzard"
            M.GlobalPage.ScopeSetOverride("gf_party", "hlOverride", true)
        end }) do
        start()
        Check(M.EnsureDB().gf_party.hlOverride == true, name .. " did not mark Party's bars as its own")
        local before = BarTextures("party")
        Check(before ~= look and Looks.Apply("modernDark", "groups"), name .. ": Modern Dark did not apply to the groups")
        w:RunTimers()
        Check(BarTextures("party") == look, name .. ": Party draws " .. BarTextures("party") .. " after Modern Dark, not " .. look)
        Check(Looks.Apply("current", "groups"), name .. ": Current look refused")
        w:RunTimers()
        Check(BarTextures("party") == before, name .. ": Current look draws " .. BarTextures("party") .. ", not " .. before)
    end
end

-- Highlight borders, their priority, gradients and the status icon style follow a look, also under keys no shipped profile holds.
do
    local function Drawn()
        local drawn = {}
        core.GF.InvalidateConfCache()
        for _, kind in ipairs({ "party", "raid", "mythicraid" }) do
            core.GF.InvalidateCompiledSpecs(kind)
            local spec = core.GF.GetCompiledSpec(kind)
            drawn[kind] = { thickness = spec.border.highlightThickness, priority = spec.border.prioEnabled,
                order = table.concat(spec.border.prioOrder, " "), target = spec.group.targetIndicatorSize,
                gradient = M.DeepCopy(spec.health.barGradient), power = M.DeepCopy(spec.power.barGradient),
                powerText = spec.text.powerColorByType == true }
        end
        local player = core.UF.Config.CompileSpec("player", {}, false)
        drawn.player = { thickness = player.border.highlightThickness, priority = player.border.prioEnabled,
            midnight = player.status.useMidnight, resting = player.status.resting.size }
        return drawn
    end
    -- A 7.x profile: Raid has one mark for all its own bar settings, Player a large rested icon.
    local old = M.DeepCopy(factory)
    local raid = old.gf_raid
    raid.hlOverride, raid.highlightBorderThickness, raid.hlAggroSize = true, 6, 6
    raid.gradientOverride, raid.gradientOverrideVersion, raid.gradientOverrideKeys = true, 2, { enableGradient = true }
    raid.enableGradient = not factory.general.enableGradient
    old.player.restedStateIndicatorSize = 60
    -- All frames settings that All groups leaves alone: a group whose own value the look removes must not draw these.
    local general = old.general
    general.hlPrioOrder, general.colorPowerTextByType = { "purge", "aggro", "dispel", "bossTarget" }, not factory.general.colorPowerTextByType
    general.gradientDirUp, general.gradientDirRight, general.gradientStrength = true, false, .9
    general.powerGradientDirDown, general.powerGradientDirRight, general.powerGradientStrength = true, false, .2
    general.healthBarGradientColorR, general.powerBarGradientColorB = .5, .7
    Commit(factory)
    local fresh = Drawn()
    local groups = "party.target raid.thickness raid.gradient.enabled mythicraid.thickness mythicraid.priority mythicraid.order "
        .. "mythicraid.gradient.enabled mythicraid.gradient.up mythicraid.gradient.strength mythicraid.gradient.r mythicraid.power.enabled "
        .. "mythicraid.power.down mythicraid.power.strength mythicraid.power.b mythicraid.powerText"
    for scope, frames in pairs({ units = { "party", "raid", "mythicraid", "player" }, groups = { "party", "raid", "mythicraid" } }) do
        Commit(old)
        saves["general.highlightBorderThickness"].command.set(7)
        for _, key in ipairs({ "highlightPrioEnabled", "statusIconsUseMidnightStyle", "enableGradient", "enablePowerGradient" }) do
            saves["general." .. key].command.set(true)
        end
        saves["gf_party.targetIndicatorSize"].command.set(6)
        w:RunTimers()
        local shared = Drawn()
        if scope == "groups" then
            M.GlobalPage.ScopeSetOverride("gf_party", "hlOverride", true)
            saves["gf_party.highlightBorderThickness"].command.set(2)
            saves["gf_party.enableGradient"].command.set(false)
            w:RunTimers()
        end
        local edited = Drawn()
        if scope == "groups" then
            Check(edited.party.thickness == 2 and not edited.party.gradient.enabled and shared.party.thickness == 7
                and shared.party.gradient.enabled, "Party's Saved bar style did not draw its own highlight border and gradient")
        end
        local changed = Diff(fresh, edited, nil, {})
        for path in (groups .. " player.thickness player.priority player.midnight player.resting"):gmatch("%S+") do
            Check(changed[path], scope .. ": the edit of " .. path .. " drew nothing")
        end
        Check(Looks.Apply("default", scope), "MSUF Default changed nothing on edited " .. scope)
        w:RunTimers()
        local drawn = Drawn()
        for _, frame in ipairs(frames) do
            local left = next(Diff(fresh[frame], drawn[frame], frame, {}))
            Check(not left, "after MSUF Default on " .. scope .. " " .. tostring(left) .. " is not drawn as in a new profile")
        end
        Check(Looks.Apply("current", scope), "Current look refused on " .. scope)
        w:RunTimers()
        local lost = next(Diff(edited, Drawn(), nil, {}))
        Check(not lost, "Current look on " .. scope .. " lost the edit of " .. tostring(lost))
    end

    -- Release a legacy whole-frame style between two look picks. Current
    -- should restore its artwork without taking ownership of all bars again.
    raid.barStyle = nil
    Commit(old)
    local beforeReset = Drawn().raid
    Check(Looks.Apply("default", "units"), "Default did not replace the legacy raid style")
    w:RunTimers()
    local rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local ui = rows.Open(w, "all frames")
    local reset = ui.mod.adapter.HeaderAction("all frames", ui)
    local prompt, accept = M.ShowPrompt
    Check(reset.enabled(), "legacy style reset is disabled")
    M.ShowPrompt = function(_, spec) accept = spec.onAccept end
    reset.click()
    M.ShowPrompt = prompt
    Check(accept and accept(), "legacy style reset refused")
    w:RunTimers()
    Check(Looks.Apply("current", "units"), "Current look refused after resetting bar styles")
    w:RunTimers()
    local current = Drawn().raid
    Check(M.EnsureDB().gf_raid.hlOverride ~= true, "Current reclaimed every bar setting")
    Check(current.thickness == beforeReset.thickness and current.gradient.enabled == beforeReset.gradient.enabled,
        "Current lost the visible raid border or gradient after resetting bar styles")
end

-- The old unified colour must survive edits made between the two picks.
for _, scope in ipairs({ "units", "groups" }) do
    Commit(factory)
    local party = M.EnsureDB().gf_party
    party.gfBarMode, party.gfUnifiedR, party.gfUnifiedG, party.gfUnifiedB = "unified", .2, .4, .6
    local before = Profile()
    Check(Looks.Apply("default", scope), "Default did not replace Party's custom look")
    party = M.EnsureDB().gf_party
    party.gfUnifiedR, party.gfUnifiedG, party.gfUnifiedB = .9, .8, .7
    Check(Looks.Apply("current", scope), "Current look refused after a unified colour edit")
    local difference = next(Diff(before, Profile(), nil, {}))
    Check(not difference, scope .. " Current look left " .. tostring(difference))
end

-- A profile variant that sets the name size keeps its own value through a look and Current look.
Commit(factory)
local db = M.EnsureDB()
db.player.nameFontSize = 15
db.profileVariants = { version = 1, entries = { { name = "Big names", enabled = true, conditions = {},
    patch = { { path = { "player", "nameFontSize" }, value = 23 } } } } }
core.ProfileVariants.Resolve(db)
Check(db.player.nameFontSize == 23, "the variant did not set the name size")
Check(Looks.Apply("made", "units") and Looks.Apply("current", "units"), "a look or Current look refused over a variant")
w:RunTimers()
db = M.EnsureDB()
Check(db.player.nameFontSize == 23, "Current look did not bring the variant's name size back: " .. tostring(db.player.nameFontSize))
local patch = Profile().profileVariants.entries[1].patch[1]
Check(patch.value == 23, "Current look wrote " .. tostring(patch.value) .. " into the variant")
Check(Profile().player.nameFontSize == 15, "Current look changed the base name size")
-- A pick that changes nothing does not freeze the Current look.
Commit(factory)
Check(not Looks.Apply("default", "units"), "MSUF Default on MSUF Default reported a change")
M.EnsureDB().player.nameFontSize = 23
Check(Looks.Apply("made", "units") and Looks.Apply("current", "units"), "a look or Current look refused")
w:RunTimers()
Check(M.EnsureDB().player.nameFontSize == 23, "Current look went back to before a pick that changed nothing: "
    .. tostring(M.EnsureDB().player.nameFontSize))
-- Current look moves Selected also when the settings already equal it.
Check(Looks.Apply("made", "units"), "a look refused")
w:RunTimers()
Looks.Merge(M.EnsureDB(), Looks.Before(), false)
Check(Looks.Apply("current", "units") and Looks.Selected("units") == "current",
    "Current look over equal settings kept " .. tostring(Looks.Selected("units")) .. " selected")

-- On All groups the group frames draw the look's text alpha, shadow and color also where it is global in the look; their
-- font, its sizes and outline stay ("Size, position and font stay"). A kept slug font draws no shadow (ResolveFontShadow).
local function GroupFont()
    local GF = core.GF
    GF.InvalidateConfCache()
    local r, g, b = GF.ResolveFontColor("party")
    local shadow, alpha, x, y = GF.ResolveFontShadow("party")
    return table.concat({ GF.ResolveFontTextAlpha("party"), alpha, x, y, r, g, b }, " "), tostring(GF.ResolveFontFlags("party")),
        shadow
end
local function GroupArt()
    local art = {}
    core.GF.InvalidateConfCache()
    for _, kind in ipairs({ "party", "raid" }) do
        core.GF.InvalidateCompiledSpecs(kind)
        local spec = core.GF.GetCompiledSpec(kind)
        local text = spec.text
        art[kind] = { class = text.nameClassColor == true, name = M.DeepCopy(text.nameColor), npc = text.nameNpcColor == true,
            npcClass = text.nameNpcClassColor == true, power = spec.power.texture, background = spec.power.backgroundTexture,
            health = { text.healthColorByHealth == true, text.healthColorByClass == true } }
        local border, edge = spec.border, spec.power
        art[kind].outline = { size = border.thickness, r = border.r, g = border.g, b = border.b, a = border.a,
            class = border.classColor, texture = border.textureKey, inside = border.textureInside }
        art[kind].powerEdge = { edge.borderR, edge.borderG, edge.borderB, edge.borderA }
    end
    return art
end
local function SameArt(want, message)
    local actual = GroupArt()
    local diff = Diff(want, actual, nil, {})
    Check(not next(diff), message .. " changed " .. tostring(next(diff)))
end
do
    local old = M.DeepCopy(factory)
    old.general.nameClassColor, old.general.npcNameRed, old.general.nameNpcClassColor = true, true, true
    old.bars.barOutlineThickness, old.bars.powerBarTexture, old.bars.powerBarBgTexture = 0, "Solid", ""
    old.general.colorHealthTextByHealth, old.bars.barOutlineTexture, old.bars.barOutlineClassColor = "CLASS", "Solid", true
    local look = M.DeepCopy(factory)
    look.general.nameColorMode = "CUSTOM"
    look.general.nameColorR, look.general.nameColorG, look.general.nameColorB = .21, .53, .84
    look.bars.barOutlineThickness, look.bars.powerBarTexture, look.bars.powerBarBgTexture = 5, "", "Flat"
    look.general.barOutlineColorR, look.general.barOutlineColorG, look.general.barOutlineColorB = .22, .17, .1
    look.general.barOutlineColorA, look.bars.barOutlineInside = .6, true
    look.bars.barOutlineTexture = "BORDER:DIALOG"
    look.gf_raid.barStyle, look.gf_raid.barOutlineThickness = { barOutlineThickness = true }, 0
    look.gf_raid.fontStyle, look.gf_raid.nameColorMode = { nameColorMode = true, npcNameRed = true }, "CLASS"
    look.gf_raid.npcNameRed, look.gf_raid.powerBarTexture = false, "Solid"
    look.gf_raid.barStyle.barOutlineClassColor, look.gf_raid.barOutlineClassColor = true, true
    Commit(old)
    local original = GroupArt()
    local combined = Profile()
    Looks.Merge(combined, look, false)
    Commit(combined)
    local wanted = GroupArt()
    Looks.Merge(M.EnsureDB(), old, true)
    Wrote()
    SameArt(original, "restoring inherited group art")
    Commit(old)
    Looks.Merge(M.EnsureDB(), look, true)
    Wrote()
    SameArt(wanted, "group-only custom name, NPC, outline or textures")
    Check(M.EnsureDB().bars.powerBarTexture == "Solid" and M.EnsureDB().bars.barOutlineThickness == 0, "groups changed shared bars")
end
-- Wayfarer's outline color is a global one: over a fresh profile the groups must not keep the live color.
for _, key in ipairs(suiteRoot and keys or { "default", "made", "wayfarer" }) do
    Commit(Looks.Stage(key))
    local wanted = GroupArt()
    local want, sourceFlags, sourceShadow = GroupFont()
    -- A source Slug font masks the saved shadow switch. All groups keeps the destination font.
    local source = M.EnsureDB()
    local wantShadow = core.UF.FontScopedValue(source.gf_party, source.general, "textBackdrop", true)
    Check(sourceShadow == (wantShadow and not sourceFlags:upper():find("SLUG", 1, true)), key .. ": incorrect source shadow")
    Commit(factory)
    local font, _, flags = M.EnsureDB().general.fontKey, GroupFont()
    wantShadow = wantShadow and not flags:upper():find("SLUG", 1, true)
    Looks.Apply(key, "groups")
    w:RunTimers()
    SameArt(wanted, "All groups " .. key)
    local drawn, drawnFlags, shadow = GroupFont()
    Check(drawn == want, "All groups " .. key .. ": Party draws its text as " .. drawn .. ", the look as " .. want)
    Check(shadow == wantShadow, "All groups " .. key .. ": Party draws its shadow " .. tostring(shadow) .. ", want " .. tostring(wantShadow))
    Check(drawnFlags == flags, "All groups " .. key .. " changed the Party outline to " .. drawnFlags .. " from " .. flags)
    Check(M.EnsureDB().general.fontKey == font, "All groups " .. key .. " changed the global font")
end
-- No look writes a size, a position or a font on a group, and no size or position on a unit frame, on either page.
local FRAME = { "^[^.]+%.width$", "^[^.]+%.height$", "^[^.]+%.offset[XY]$", "^[^.]+%.point$", "^[^.]+%.relativePoint$",
    "^[^.]+%.spacing$" }
local STAY = { unit = { unpack(FRAME) }, group = { "[Ff]ontSize$", "TextSize$", "fontKey$", "%.font$", "fontOutline$", "fontMonochrome$",
    "fontSlug$", "^[^.]+%.powerHeight$" } }
for _, pattern in ipairs(FRAME) do table.insert(STAY.group, pattern) end
-- Power bar heights are size; status icons and indicators are never switched on or off (text switches may be).
local SWITCHES = { "%.powerBarHeight$", "%.leaderIcon$", "%.assistIcon$", "%.roleIcon$", "%.roleIconShow%a+$", "%.raidMarker$",
    "%.phaseIcon$", "%.pvpIcon$", "%.readyCheckIcon$", "%.resurrectIcon$", "%.summonIcon$", "%.targetIndicator$",
    "%.show%a*Icon$", "%.show%a*Indicator$", "%.showRaidMarker$", "%.showGroupNumber$", "%.showTrinket$", "%.levelText$" }
STAY.general, STAY.bars = {}, { "%.powerBarHeight$" }
for _, pattern in ipairs(SWITCHES) do
    table.insert(STAY.unit, pattern)
    table.insert(STAY.group, pattern)
    table.insert(STAY.general, pattern)
end
local function FontFlags()
    core.GF.InvalidateConfCache()
    return tostring(core.GF.ResolveFontFlags("party"))
end
for _, key in ipairs(keys) do
    for _, scope in ipairs({ "units", "groups" }) do
        Commit(starts[2].profile)
        local before, flags = Profile(), FontFlags()
        Looks.Apply(key, scope)
        w:RunTimers()
        local after = Profile()
        for path in pairs(Diff(before, after, nil, {})) do
            local root = path:match("^([^.]+)")
            for _, pattern in ipairs(KeptOwner(before, after, path) and {} or STAY[Rules.roots[root]] or {}) do
                Check(not path:find(pattern), key .. " on " .. scope .. " wrote " .. path)
            end
        end
        -- Party's own outline (owned through its shared fontOverride flag) stays its own; on All groups it draws as before
        -- (All frames changes the global slug and monochrome flags it combines with).
        Check(core.UF.FontKeyOwned(after.gf_party, "fontOutline") == core.UF.FontKeyOwned(before.gf_party, "fontOutline"),
            key .. " on " .. scope .. " made Party's own outline inherited")
        Check(scope == "units" or FontFlags() == flags, key .. " on groups turned Party's outline " .. flags .. " into " .. FontFlags())
    end
end

------------------------------------------------------------------ the page
Commit(starts[2].profile)
-- Without the Suite the page asks the real link and falls back to StandaloneFramePresets.
if not suiteRoot then core.SuiteLink.SetupFramePresets = suitePresets end
Check(M.Open("home"), "the menu did not open")
w:RunTimers()
local function Click(button) World.FireScript(button, "OnClick", "LeftButton") w:RunTimers() end
local function LooksUI(kind)
    local key = M.LooksPage.KINDS[kind].page
    Check(M.activeKey == key, "expected " .. key .. ", got " .. tostring(M.activeKey))
    local ui = Check(M.cache[key] and M.cache[key].looksUI, key .. " built no looks")
    -- The client shows the page's frames with its wrapper (the harness does not): OnShow as the game fires it.
    World.FireScript(ui.body, "OnShow")
    -- Sized once, as the window does: a later order change must reach the page when it shows.
    if ui.body:GetWidth() ~= 1400 then
        ui.body:SetSize(1400, 900)
        World.FireScript(ui.body, "OnSizeChanged", 1400, 900)
    end
    return ui
end
local CARD_KEYS = "current default modernDark wayfarer yulu blizzard"
local function CheckCards(ui)
    -- Model a subtitle wrapping at the smaller width while the cards still fit beside the preview.
    local titleHeight, lineHeight = ui.title.GetStringHeight, ui.line.GetStringHeight
    ui.title.GetStringHeight = function() return 34 end
    ui.line.GetStringHeight = function(self) return self:GetWidth() < 520 and 44 or 22 end
    local scroll, child, body = M.scrollFrame, M.scrollChild, ui.body
    local oldH, childTop, bodyTop = scroll:GetHeight(), child.GetTop, body.GetTop
    child.GetTop, body.GetTop = function() return 1000 end, function() return 900 end
    local function CheckHeader(size, room)
        scroll:SetHeight(room + 100 + 16)
        body:SetWidth(size)
        World.FireScript(body, "OnSizeChanged", size, 900)
        local top = -select(5, ui.cards[1]:GetPoint(1))
        local bottom = 34 - select(5, ui.title:GetPoint(1)) - select(5, ui.line:GetPoint(1)) + ui.line:GetStringHeight()
        Check(top > bottom, ui.kind .. ": subtitle crosses the first card at " .. size)
        Check(size ~= 1412 or top == 84, ui.kind .. ": wide header did not return to its original height")
        -- At minimum card height the setup row may scroll, but Customize must still fit.
        local point, parent, anchor, _, y = ui.customize:GetPoint(1)
        Check(point == "TOPLEFT" and parent == ui.looks and anchor == "TOPLEFT", ui.kind .. ": unexpected Customize anchor")
        local customizeBottom = ui.customize:GetHeight() - y
        Check(customizeBottom <= room and ui.cards[1]:GetHeight() >= 130, ui.kind .. ": header broke card fit at " .. size)
        local setupPoint, relative, edge, _, offset = ui.setup:GetPoint(1)
        Check(setupPoint == "TOPLEFT" and relative == ui.customize and edge == "BOTTOMLEFT" and offset < 0,
            ui.kind .. ": setup must follow Customize")
        Check(ui.looks:GetHeight() == customizeBottom - offset + ui.setup:GetHeight(), ui.kind .. ": column must end at setup")
    end
    for _, size in ipairs({ 1412, 944, 1412 }) do CheckHeader(size, 600) end
    CheckHeader(944, 664)
    local narrowHeight = ui.looks:GetHeight()
    Check(narrowHeight <= 664, ui.kind .. ": column with both buttons at width 944 is " .. narrowHeight .. " high, expected <= 664")
    -- Back at the wide header, both buttons fit in 648 pixels for units and groups.
    CheckHeader(1412, 648)
    Check(ui.looks:GetHeight() <= 648, ui.kind .. ": column still scrolls with room for both buttons")
    child.GetTop, body.GetTop = childTop, bodyTop
    scroll:SetHeight(oldH)
    ui.title.GetStringHeight, ui.line.GetStringHeight = titleHeight, lineHeight
    -- Native double anchors may still report the old bounds while the button is being sized.
    local card = ui.cards[1]
    local width, height = card.frame.GetWidth, card.frame.GetHeight
    card.frame.GetWidth, card.frame.GetHeight = function() return 0 end, function() return 0 end
    for _, size in ipairs({ 720, 1400 }) do
        ui.body:SetWidth(size)
        World.FireScript(ui.body, "OnSizeChanged", size, 900)
        for _, picture in ipairs(card.live) do
            local slot = (card:GetHeight() - 8 - 34 - 8) / #card.live
            Check(math.abs(picture:GetWidth() - (card:GetWidth() - 32)) < 0.1
                and math.abs(picture:GetHeight() - (slot - 4)) < 0.1 and picture.body:GetScale() > 0.05,
                ui.kind .. ": Current look used stale anchor bounds")
        end
    end
    card.frame.GetWidth, card.frame.GetHeight = width, height
    local seen = {}
    for _, card in ipairs(ui.cards) do seen[#seen + 1] = card.key end
    Check(table.concat(seen, " ") == CARD_KEYS, ui.kind .. " shows the cards " .. table.concat(seen, " "))
    Check(ui.cards[1].selected:IsShown() and not ui.cards[2].selected:IsShown(), ui.kind .. ": Current look is not selected first")
end
-- The preview stacks one picture per member, each with its own name and health; a repaint reuses the pictures.
local function CheckStack(ui, scope, names, hps)
    ui.preview.Refresh()
    local cell = Check(ui.preview.cells[scope], ui.kind .. ": the preview has no " .. scope)
    local first = cell.pictures[1]
    local size, measured = M.FramePicture.Size, 0
    M.FramePicture.Size = function(key, ...)
        if key == scope then measured = measured + 1 end
        return size(key, ...)
    end
    ui.preview.Refresh()
    M.FramePicture.Size = size
    Check(measured == 1, ui.kind .. ": measured " .. scope .. " " .. measured .. " times for one stack")
    Check(cell.pictures[1] == first, ui.kind .. ": a repaint made new " .. scope .. " pictures")
    local seen = {}
    for index, name in ipairs(names) do
        local picture = Check(cell.pictures[index], ui.kind .. ": " .. scope .. " has no member " .. index)
        local sample = Check(picture.root.units[picture.scope], scope .. " member " .. index .. " has no scene").sample
        Check(picture:IsShown() and sample.name == name and (not hps or sample.hp == hps[index]),
            ui.kind .. ": " .. scope .. " member " .. index .. " shows " .. tostring(sample.name) .. " " .. tostring(sample.hp))
        Check(not seen[sample.name], ui.kind .. ": " .. scope .. " shows " .. sample.name .. " twice")
        seen[sample.name] = true
    end
    Check(not cell.pictures[#names + 1] or not cell.pictures[#names + 1]:IsShown(), ui.kind .. ": " .. scope .. " shows too many")
end
-- Unit Frames opens on All frames the first time; building the page asks the Suite for its presets once.
local presetCalls, askSuite = 0, core.SuiteLink.SetupFramePresets
core.SuiteLink.SetupFramePresets = function(...)
    presetCalls = presetCalls + 1
    return askSuite(...)
end
Click(Check(M.navButtons.uf_player, "missing Unit Frames rail item"))
local units = LooksUI("units")
Check(presetCalls == 1, "building All frames asked the Suite for its presets " .. presetCalls .. " times")
CheckCards(units)
-- The Current look card's pictures paint at their laid-out size, not at the 1x1 they are made with.
for _, picture in ipairs(units.cards[1].live) do
    Check(picture.body:GetScale() > 0.05, "the Current look card painted " .. picture.scope .. " at scale " .. picture.body:GetScale())
end
-- The player can have a detached power bar wider than the entire card.
do
    local picture = units.cards[1].live[1]
    local db = M.DeepCopy(M.EnsureDB())
    db.bars.showPlayerPowerBar = true
    local player = db.player
    player.showPowerBar, player.powerBarDetached, player.detachedPowerBarSyncClassPower = true, true, false
    player.detachedPowerBarWidth, player.detachedPowerBarHeight = 540, 20
    player.detachedPowerBarOffsetX, player.detachedPowerBarOffsetY = 80, -28
    for _, mode in ipairs({ "CENTER", "LEGACY_TOPLEFT" }) do
        player.detachedPowerBarAnchorMode = mode
        picture:Paint("player", db)
        local frame = picture.root.units.player:Frame()
        local bar, scale = frame.targetPowerBar, picture.body:GetScale()
        Check(bar:IsShown() and bar._msufDetached and bar:GetWidth() == 540, "missing detached power fixture")
        local point, _, _, x, y = bar:GetPoint(1)
        local _, _, _, fx, fy = frame:GetPoint(1)
        local center = fx + x + (point == "TOPLEFT" and (bar:GetWidth() - frame:GetWidth()) / 2 or 0)
        Check((math.abs(center) + bar:GetWidth() / 2) * scale <= picture:GetWidth() / 2 + 0.1
            and (frame:GetHeight() / 2 - fy - y + bar:GetHeight()) * scale <= picture:GetHeight() / 2 + 0.1,
            mode .. " power bar spills out of Current look")
    end
    picture:Paint("player")
    -- Nothing wrote the active profile: its repaint must not reuse the copy's spec (both compile into the scene's table).
    local bar = picture.root.units.player:Frame().targetPowerBar
    Check(not (bar:IsShown() and bar._msufDetached and bar:GetWidth() == 540), "Current look repainted the copy's detached power bar")
end
-- The selected card wears an accent ring of its own (the skin may own its backdrop); the others none.
local accent = M.Theme.colors.accent
for i, card in ipairs(units.cards) do
    local r, g, b = card.ring[1]:GetVertexColor()
    if card.ring[1].GetColorTexture then r, g, b = card.ring[1]:GetColorTexture() end
    Check(card.ring:IsShown() == (i == 1), "card " .. card.key .. " ring shown: " .. tostring(card.ring:IsShown()))
    Check(i ~= 1 or math.abs(r - accent[1]) + math.abs(g - accent[2]) + math.abs(b - accent[3]) < 0.01,
        "the selected card's ring is not the accent color")
end
do
    local button = units.customize
    local _, _, _, tint = button.ring.tint:GetVertexColor()
    Check(button.ring:IsShown() and tint > 0, "Customize lost its accent ring or fill")
    Check(button.arrow:GetTexture() == M.Theme.media.dropdownChevron and button.arrow.rotation == math.pi * 0.5
        and button.arrow:GetWidth() >= 28, "Customize lost its large right chevron")
    local knobs = 0
    for _, region in ipairs({ button:GetRegions() }) do
        if region:GetTexture() == M.Theme.media.switchKnob then knobs = knobs + 1 end
    end
    Check(knobs == 3, "Customize lost its sliders icon")
    local function CheckLabels(stacked)
        World.FireScript(units.body, "OnSizeChanged", units.body:GetWidth(), units.body:GetHeight())
        local _, _, _, x, y = button.title:GetPoint()
        local _, _, _, sx, sy = button.line:GetPoint()
        Check(button:GetHeight() == 64 and x >= 48 and sx + button.line:GetWidth() <= button:GetWidth() - 42,
            "Customize labels do not fit between icon and chevron")
        Check(stacked and x == sx and y > sy or not stacked and x + button.title:GetWidth() < sx and y == sy,
            "Customize did not adapt its description to the available space")
    end
    CheckLabels(false)
    button.line.stringWidth = button:GetWidth()
    M.LooksPage.Paint(units)
    Check(select(5, button.title:GetPoint()) > select(5, button.line:GetPoint()),
        "Customize kept stale text widths after a font change without resizing")
    CheckLabels(true)
    button.line.stringWidth = nil
    CheckLabels(false)
end
Check(not units.preview.host.previewBackgroundButton:IsShown(), "the preview still shows the unlabeled ground swatch")
do
    local preview = units.preview
    -- Only active frames are shown: a frame that is off has no cell until it is switched on (the owner's picture rule).
    for _, scope in ipairs({ "pettarget", "focustarget", "arena" }) do
        local conf = M.SupportsFrameScope(scope) and M.EnsureDB()[scope]
        local was = conf and conf.enabled
        if conf then
            conf.enabled = false
            preview.Refresh()
            Check(not (preview.cells[scope] and preview.cells[scope]:IsShown()), "the overview shows " .. scope .. " while it is off")
            conf.enabled = true
            preview.Refresh()
        end
        local cell = preview.cells[scope]
        if M.SupportsFrameScope(scope) then
            Check(cell and cell:IsShown() and cell.pictures[1]:IsShown(), "missing supported frame " .. scope)
            Check(not cell.off:IsShown(), scope .. " is shown with an Off tag")
            Click(cell)
            Check(M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI.scope == scope, "wrong navigation for " .. scope)
            Click(M.cache.uf_editor.editorUI.selector.buttons[1])
            LooksUI("units")
            conf.enabled = was
            preview.Refresh()
        else
            Check(not cell, "unsupported frame " .. scope)
        end
    end
    -- The Boss / Arena overflow tab draws the dropdowns' chevron art, not a glyph the menu fonts lack (it read as a stray "0").
    local editor = M.cache.uf_editor and M.cache.uf_editor.editorUI
    local selector, overflow = editor and editor.selector, 0
    for i, entry in ipairs(selector and selector.values or {}) do
        if entry.choices then
            local tab = selector.buttons[i]
            overflow = overflow + 1
            Check((tab:GetText() or "") == "" and tab._msuf2TabChevron and tab._msuf2TabChevron:IsShown(),
                "the overflow tab shows " .. tostring(tab:GetText()) .. " instead of the chevron art")
        end
    end
    Check(overflow == ((M.SupportsFrameScope("boss") and M.SupportsFrameScope("arena")) and 1 or 0), "wrong overflow tab count " .. overflow)
    local expected = core.Client.IsRetail and "dark_stone" or "studio"
    Check(M.previewBackground == expected, "Looks changed the shared preview default")
    local image = preview.host._msuf2PreviewCanvasImage
    Check(image:IsShown() and image:GetTexture():find("dark_stone", 1, true), "Looks lost its own background")
    local other = env.CreateFrame("Frame", nil, preview.host)
    M.PreviewHelpers.ApplyPreviewChrome(other, "canvas", M.Theme)
    local shared = other._msuf2PreviewCanvasImage
    Check(shared:IsShown() == core.Client.IsRetail, "wrong initial shared canvas")
    Check(M.PreviewHelpers.SetPreviewBackground("bright_stone"), "shared background selection failed")
    Check(shared:IsShown() and shared:GetTexture():find("bright_stone", 1, true), "shared preview ignored the selection")
    Check(image:GetTexture():find("dark_stone", 1, true), "shared background replaced the Looks background")
    Check(M.PreviewHelpers.SetPreviewBackground(expected), "could not restore the shared background")
    Check(preview.snap:IsShown() and preview.animate:IsShown(), "the overview lost its preview controls")
    Check(not preview.host.zoomReadout:IsShown() and not preview.host.zoomOneButton:IsShown(), "the overview duplicated zoom actions")
    Click(preview.animate)
    Check(preview.animate:GetText() == "Stop", "the overview animation did not start")
    Click(preview.animate)
    Check(preview.animate:GetText() == "Animate", "the overview animation did not stop")
end
-- A frame that draws 18 above its box (a name plaque) gets that room below its tag and below the member above.
-- The harness lays out no anchors, so the drawn top is given.
do
    local Preview, drawnTop = M.LooksPreview, M.LooksPreview.DrawnTop
    Preview.DrawnTop = function(body) return body:GetParent():GetTop() + 18 end
    units.preview.Refresh()
    Preview.DrawnTop = drawnTop
    local cell = units.preview.cells.boss or units.preview.cells.party
    local first, second = cell.pictures[1], cell.pictures[2]
    local _, _, _, _, y1 = first:GetPoint(1)
    local _, _, _, _, y2 = second:GetPoint(1)
    Check(cell.over == 18 and y1 == -(20 + 4 + 18), "the preview label has no room for what the frame draws above: " .. tostring(y1))
    Check(y2 - y1 == -(first:GetHeight() + 6 + 18), "a member has no room for what the one below draws above itself")
    units.preview.Refresh()
end
-- The preview lays its columns out by the frames' own widths: a wide attached portrait does not push Player's frame
-- toward Target's column.
do
    local conf = M.EnsureDB().player
    local cell = units.preview.cells.player
    local left, right
    function cell:SetHitRectInsets(l, r, top, bottom)
        left, right = l, r
        Check(top == 0 and bottom == 0, "portrait changed the vertical hit area")
    end
    local target = M.EnsureDB().target
    local shapes = { conf.portraitShape, target.portraitShape }
    local modes = { conf.portraitSizeMode, target.portraitSizeMode }
    local placements = { conf.portraitPlacement, target.portraitPlacement }
    conf.portraitSizeMode, target.portraitSizeMode = "UNIFORM", "UNIFORM"
    conf.portraitPlacement, target.portraitPlacement = "ATTACHED", "ATTACHED"
    if core.Client.IsVanilla then conf.portraitShape = "BLIZZARD" end
    local mode, size = conf.portraitMode, conf.portraitSizeOverride
    conf.portraitMode, conf.portraitSizeOverride = "LEFT", 192
    Wrote()
    units.preview.Refresh()
    local picture = units.preview.cells.player.pictures[1]
    local _, _, _, x = picture.root.units.player:Frame():GetPoint(1)
    Check(picture.root.units.player.spec.portrait.width == 192, "the Player preview drew no 192 wide portrait")
    Check(x == 0, "a wide attached portrait moves the Player preview frame by " .. tostring(x))
    local playerSpec = picture.root.units.player.spec
    local _, _, above, below = M.FramePicture.PortraitOutside(playerSpec, playerSpec.height)
    -- Classic Era draws the Blizzard portrait's gold ring outside the portrait (the runtime's ring inflation, thickness 2).
    local p, padX, padY = playerSpec.portrait, 0, 0
    if core.Client.IsVanilla then
        Check(p.shape == "BLIZZARD", "the Era preview lost its Blizzard portrait")
        padX, padY = core.UF.elements.Portrait.RingInflation(p, p, 2)
        Check(padX > 0 and padY > 0, "the Era Blizzard portrait ring has no reach")
    end
    Check(left == p.x - 192 - padX and right == 0, "wide Player portrait is outside the clickable cell")
    local extra, offset = (192 - playerSpec.height) / 2 + padY, playerSpec.portrait.y
    Check(above == extra + offset and below == extra - offset, "the preview lost the portrait's vertical reach")
    conf.portraitMode, conf.portraitSizeOverride = mode, size
    -- The column checks below count the portrait alone: square portraits draw no ring outside on any client.
    conf.portraitShape, target.portraitShape = "SQUARE", "SQUARE"
    -- Its column makes room for it instead: Target's 96 wide left portrait stays out of a 340 wide Player, also moved
    -- 100 further left by its X offset.
    local widths, tMode, tSize, tX = { conf.width, target.width }, target.portraitMode, target.portraitSizeOverride,
        target.portraitOffsetX
    conf.width, target.width, target.portraitMode, target.portraitSizeOverride = 340, 340, "LEFT", 96
    for _, offset in ipairs({ 0, -100 }) do
        target.portraitOffsetX = offset
        Wrote()
        units.preview.Refresh()
        local _, _, _, playerX = units.preview.cells.player:GetPoint(1)
        local _, _, _, targetX = units.preview.cells.target:GetPoint(1)
        local reach = targetX - 96 + offset
        Check(reach >= playerX + 340, string.format("Target's portrait (X offset %d, from %d) reaches into Player (to %d)",
            offset, reach, playerX + 340))
    end
    conf.width, target.width, target.portraitMode, target.portraitSizeOverride = widths[1], widths[2], tMode, tSize
    target.portraitOffsetX = tX
    -- A left portrait moved right past the frame: 64 wide at X +180 on a 100 wide Player sticks out 80 on the right,
    -- and Player's column keeps that room before Target's (340 wide at X +420: also 80; Target without a portrait).
    local pX = conf.portraitOffsetX
    conf.width, conf.portraitMode, conf.portraitSizeOverride, conf.portraitOffsetX = 100, "LEFT", 64, 180
    Wrote()
    units.preview.Refresh()
    local spec = units.preview.cells.player.pictures[1].root.units.player.spec
    local reachL, reachR = M.FramePicture.PortraitOutside(spec, spec.height)
    Check(reachL == 0 and reachR == 80, "a 64 wide left portrait at X +180 on a 100 wide frame reaches out "
        .. tostring(reachL) .. " left, " .. tostring(reachR) .. " right")
    Check(left == 0 and right == -80, "the hit rectangle did not follow the portrait to the right")
    conf.width, conf.portraitOffsetX = 60, 110
    Wrote()
    units.preview.Refresh()
    Check(cell:GetWidth() == 80 and left == 0 and right == -30, "the hit rectangle counted the minimum width twice")
    conf.portraitMode = "OFF"
    Wrote()
    units.preview.Refresh()
    Check(left == 0 and right == 0, "turning off a portrait left a stale hit area")
    cell.SetHitRectInsets = nil
    conf.width, conf.portraitOffsetX, conf.portraitMode, target.portraitMode = 340, 420, "LEFT", "OFF"
    Wrote()
    units.preview.Refresh()
    local _, _, _, playerX = units.preview.cells.player:GetPoint(1)
    local _, _, _, targetX = units.preview.cells.target:GetPoint(1)
    Check(targetX >= playerX + 420, string.format("Player's portrait (to %d) reaches into Target (from %d)", playerX + 420, targetX))
    conf.width, conf.portraitMode, conf.portraitSizeOverride, conf.portraitOffsetX = widths[1], mode, size, pX
    target.portraitMode = tMode
    conf.portraitShape, target.portraitShape = shapes[1], shapes[2]
    conf.portraitSizeMode, target.portraitSizeMode = modes[1], modes[2]
    conf.portraitPlacement, target.portraitPlacement = placements[1], placements[2]
    Wrote()
    units.preview.Refresh()
end
-- On a short page (1920x1080 at 80 % menu scale) the cards get lower and Customize every detail stays in view. The page
-- top and the column top are given (no anchor layout here): the column starts 100 below the page top.
do
    local scroll, child, body = M.scrollFrame, M.scrollChild, units.body
    local oldH, childTop, bodyTop = scroll:GetHeight(), child.GetTop, body.GetTop
    scroll:SetHeight(700)
    child.GetTop, body.GetTop = function() return 1000 end, function() return 900 end
    World.FireScript(body, "OnSizeChanged", body:GetWidth(), body:GetHeight())
    -- The complete-layout shortcut now follows Customize. Measure the button itself.
    local point, parent, anchor, _, y = units.customize:GetPoint(1)
    Check(point == "TOPLEFT" and parent == units.looks and anchor == "TOPLEFT", "unexpected Customize anchor")
    local bottom = units.customize:GetHeight() - y
    Check(bottom <= 700 - 100 - 16, "Customize every detail ends " .. bottom .. " below the column top on a 584 high room")
    Check(units.cards[2]:GetHeight() >= 130, "the cards got lower than 130: " .. units.cards[2]:GetHeight())
    -- With room for the second button, the full column should fit without scrolling.
    scroll:SetHeight(764)
    World.FireScript(body, "OnSizeChanged", body:GetWidth(), body:GetHeight())
    Check(units.looks:GetHeight() <= 764 - 100 - 16, "the looks column still scrolls with room for both buttons")
    child.GetTop, body.GetTop = childTop, bodyTop
    scroll:SetHeight(oldH)
    World.FireScript(body, "OnSizeChanged", body:GetWidth(), body:GetHeight())
end
-- Zoom and Fit only scale the preview: no frame is compiled again.
local sizeCalls, frameSize = 0, M.FramePicture.Size
M.FramePicture.Size = function(...)
    sizeCalls = sizeCalls + 1
    return frameSize(...)
end
units.preview.host:Refresh("zoom")
M.FramePicture.Size = frameSize
Check(sizeCalls == 0, "a zoom step compiled " .. sizeCalls .. " frames")
-- A body too narrow for the preview beside the cards stacks the preview below them.
units.body:SetSize(690, 900)
World.FireScript(units.body, "OnSizeChanged", 690, 900)
Check(units.stacked and units.preview.host:GetWidth() == 690 and units.looks:GetWidth() == 690,
    "a body of 690 keeps the preview beside the cards")
-- Stacked, the preview is as high as its scene needs at the scale the width allows (a fixed 440 drew it at 55 %).
do
    local host, view = units.preview.host, units.preview
    units.preview.Refresh()
    local fit = math.min(1, (690 - 16) / view.sceneW)
    local scale = math.min((host:GetWidth() - 16) / view.sceneW, (host:GetHeight() - 16 - 28) / view.sceneH)
    Check(scale >= fit - 0.01, string.format("the stacked preview draws at %.2f, its width allows %.2f", scale, fit))
end
units.body:SetSize(1400, 900)
World.FireScript(units.body, "OnSizeChanged", 1400, 900)
Check(not units.stacked, "a body of 1400 stacks the preview")
CheckStack(units, "party", { "Thrynn", "Kazzara", "Sylvia", "Jainara" }, { 0.64, 1, 0.35, 0.88 })
-- A frame the client lacks (Focus and Boss in Vanilla) is left out of the preview.
local function Has(scope) return M.SupportsFrameScope(scope) and M.FramePicture.Size(scope) end
if Has("boss") then CheckStack(units, "boss", { "Ragnaros", "Majordomo", "Flamewaker" }, { 1, 0.64, 0.41 }) end
if Has("boss") then
    local db, preview = M.EnsureDB(), units.preview
    local saved, drawnTop = db.boss, M.LooksPreview.DrawnTop
    local boss = M.DeepCopy(saved)
    db.boss = boss
    boss.height, boss.portraitMode, boss.portraitPlacement = 40, "LEFT", "ATTACHED"
    boss.portraitSizeMode, boss.portraitWidth, boss.portraitHeight = "SEPARATE", 32, 256
    M.LooksPreview.DrawnTop = function(body) return body:GetParent():GetTop() end
    for _, case in ipairs({ { -120, 0 }, { 120, 0 }, { -120, 12 }, { 120, 12 }, { 0, 12 } }) do
        local offset, pad = case[1], case[2]
        boss.portraitBorderStyle, boss.portraitBorderThickness = pad > 0 and "SOLID" or "NONE", 12
        boss.portraitOffsetY = offset
        Wrote()
        preview.Refresh()
        local cell = preview.cells.boss
        local first, second = cell.pictures[1], cell.pictures[2]
        local _, _, _, _, y1 = first:GetPoint(1)
        local _, _, _, _, y2 = second:GetPoint(1)
        local bar = first.root.units.boss:Frame().hpBar
        local center = offset + (bar._msufHealthPowerInset - bar._msufHealthTopInset) / 2
        local above = math.max(0, center + 128 + pad - 20)
        local span = above + math.max(first:GetHeight(), 20 - center + 128 + pad)
        Check(y1 == -(24 + above), "Boss tag covers the portrait at Y " .. offset)
        Check(y1 - y2 == span + 6, "Boss spacing at Y " .. offset .. " was " .. (y1 - y2) .. ", expected " .. (span + 6))
        Check(cell:GetHeight() == 24 + 3 * span + 12, "Boss stack height missed portrait overflow at Y " .. offset)
    end
    db.boss, M.LooksPreview.DrawnTop = saved, drawnTop
    Wrote()
    preview.Refresh()
end
if Has("focus") then CheckStack(units, "focus", { "Anduin" }, { 0.72 }) end
CheckStack(units, "pet", { "Wolf" }, { 0.95 })
Check(not M.navButtons.frame_defaults, "the Frame Defaults rail item is still there")
local pick = 4
local before = Profile()
-- The Current look card draws the old look: its group frames carry the old global bar texture as their own.
-- Its unit frames draw the old global font and background tint, which the painters read from MSUF_DB.
local paintedWith, drawn = nil, {}
local function Drawn(spec)
    local bg = spec.health.background
    return table.concat({ tostring(spec.font), bg.r, bg.g, bg.b, bg.a }, " ")
end
for _, picture in ipairs(units.cards[1].live) do
    local paint = picture.Paint
    picture.Paint = function(self, scope, db, ...)
        paintedWith = db
        local done = paint(self, scope, db, ...)
        local scene = self.root.units[scope]
        if scene and scene.spec and scene.spec.health then drawn[scope] = Drawn(scene.spec) end
        return done
    end
end
local oldTexture = M.EnsureDB().general.barTexture
local oldDrawn = Drawn(core.UF.Config.CompileSpec("player", {}, false))
Click(units.cards[pick])
local party = Check(paintedWith and paintedWith.gf_party, "the Current look card painted no old look")
Check(GroupTexture(paintedWith, "gf_party", "barTexture") == oldTexture and OwnTexture(party, "barTexture"),
    "the Current look card's groups draw the live global texture, not " .. tostring(oldTexture))
Check(drawn.player == oldDrawn, "the Current look card's Player draws " .. tostring(drawn.player) .. ", the old look " .. oldDrawn)
Check(M.GetHistoryState().undoLabel == Looks.Label("units", units.cards[pick].key), "a card click is not one undo step")
Check(next(Diff(before, Profile(), nil, {})) ~= nil, "a card click changed nothing")
Check(units.cards[pick].selected:IsShown() and units.cards[1].before:IsShown(), "the picked card is not selected")
do
    local card, player, party = units.cards[pick], M.EnsureDB().player, M.EnsureDB().gf_party
    local function Status(text)
        Wrote()
        M.LooksPage.Paint(units)
        Check(card.selected:GetText() == M.Tr(text), "look marker should read " .. text)
    end
    Check(units.cards[1].caption:GetText() == M.Tr("Original look"), "the restore card still claims to be current")
    Check(Looks.Label("units", "current"):find(M.Tr("Original look"), 1, true), "restore history names a different card")
    local x, size, texture = player.offsetX, player.nameFontSize, party.barTexture
    player.offsetX = (x or 0) + 10
    Status("Selected")
    player.nameFontSize = size == 23 and 24 or 23
    Status("Customized")
    Check(player.nameFontSize ~= size, "comparing a look changed the active profile")
    player.offsetX, player.nameFontSize = x, size
    Status("Selected")
    party.barTexture = texture == "Flat" and "RaidHP" or "Flat"
    Status("Customized")
    party.barTexture = texture
    Status("Selected")
end
Click(units.cards[1])
Check(next(Diff(before, Profile(), nil, {})) == nil, "Current look did not bring the profile back")
-- The frame tabs open the editor; the editor's first tab comes back here; afterwards the rail opens the last tab.
Click(units.selector.buttons[2])
Check(M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI.scope == units.selector.values[2].value, "the Player tab did not open")
local editor = M.cache.uf_editor.editorUI
Check(editor.selector.values[1].page == "looks_units" and editor.selector.values[1].text == "All frames", "the editor has no All frames tab")
Click(M.navButtons.home)
Click(M.navButtons.uf_player)
Check(M.activeKey == "uf_editor", "the rail did not keep the last unit tab")
Click(editor.selector.buttons[1])
LooksUI("units")
-- Group Frames opens on All groups the first time; a look there changes the group frames only.
Click(Check(M.navButtons.gf_layout, "missing Group Frames rail item"))
local groups = LooksUI("groups")
CheckCards(groups)
Check(groups.customize.arrow:GetText() == "›" and select(4, groups.customize.ring.tint:GetVertexColor()) == 0,
    "All groups unexpectedly adopted the All frames button style")
do
    -- The harness does not propagate the wrapper's OnShow to its children. Fire it before the page refresher, as on activation.
    local view, paints = groups.preview, 0
    local paint = view.paint
    view.paint = function(...) paints = paints + 1 return paint(...) end
    World.FireScript(view.host, "OnShow")
    M.RunEntryRefreshers(M.cache.looks_groups, { force = true })
    view.paint = paint
    Check(paints == 1, "All groups painted " .. paints .. " times on show")
end
local groupNames = {}
for index = 1, 5 do groupNames[index] = core.GF.PreviewSamples.PREVIEW_NAMES[index] end
CheckStack(groups, "party", groupNames)
CheckStack(groups, "raid", groupNames)
-- Priority shows its own on/off, not Party's.
local live = M.EnsureDB()
do
    local view, host = groups.preview, groups.preview.host
    local width, height, saved = host:GetWidth(), host:GetHeight(), live.gf_party
    local party = M.DeepCopy(saved)
    party.height, party.portraitMode, party.portraitPlacement = 40, "LEFT", "ATTACHED"
    party.portraitSizeMode, party.portraitWidth, party.portraitHeight, party.portraitOffsetY = "SEPARATE", 32, 256, -450
    live.gf_party = party
    core.GF.InvalidateConfCache()
    Wrote()
    host:SetSize(520, 540)
    view.Refresh()
    view.zoom.SetZoom(host, "fit")
    local drawn = view.sceneH * view.scene:GetScale()
    Check(view.sceneH > 540 / 0.2 and drawn <= 540, string.format("All groups Fit draws %.1f in a 540 high preview", drawn))
    local fitted = view.scene:GetScale()
    view.zoom.Step(host, -1)
    local down, keptFit = view.scene:GetScale(), host._msuf2KeepFit
    view.zoom.Step(host, 1)
    local up = view.scene:GetScale()
    Check(keptFit and down == fitted and up == view.zoom.MIN,
        string.format("All groups Fit %.3f stepped down to %.3f then up to %.3f", fitted, down, up))
    view.zoom.SetZoom(host, "fit")
    party.nameBarEnabled, party.nameBarHeight, party.powerBarEnabled = true, 32, false
    party.portraitHeight, party.portraitOffsetY = 40, 0
    core.GF.InvalidateConfCache()
    Wrote()
    view.Refresh()
    local cell = view.cells.party
    local _, _, _, _, first = cell.pictures[1]:GetPoint(1)
    local _, _, _, _, second = cell.pictures[2]:GetPoint(1)
    local spec = cell.pictures[1].root.units.party.spec
    local _, _, above, below = M.FramePicture.PortraitOutside(spec, spec.height)
    Check(above == 0 and below == 16 and first - second == cell.over + 40 + 16 + 6,
        string.format("Party portrait below a 32 px name strip has %g px bottom overflow and %g px row spacing", below, first - second))
    live.gf_party = saved
    core.GF.InvalidateConfCache()
    Wrote()
    host:SetSize(width, height)
    view.zoom.SetZoom(host, nil)
    view.Refresh()
end
live.gf_party.enabled, live.gf_priority = true, live.gf_priority or {}
live.gf_priority.enabled = false
live.gf_priority.width, live.gf_priority.barOutlineThickness = 220, 7
core.GF.InvalidateConfCache()
Wrote()
groups.preview.Refresh()
local priorityCell = groups.preview.cells.priority
Check(not priorityCell or priorityCell.off:IsShown() and not groups.preview.cells.party.off:IsShown(),
    "Priority shows Party's on/off")
do
    local picture = priorityCell and priorityCell.pictures[1]
    local scene = picture and picture.root.units.priority
    Check(scene and picture:GetWidth() == 220 and scene.spec.width == 220 and scene.spec.border.thickness == 7,
        "All groups did not size and paint Priority's own frame")
end
before = Profile()
do
    local current = groups.cards[1].live[1]
    local member = groups.preview.cells.party.pictures[1]
    local oldCurrent, oldMember = current.Paint, member.Paint
    local cards, frames = 0, 0
    current.Paint = function(...) cards = cards + 1 return oldCurrent(...) end
    member.Paint = function(...) frames = frames + 1 return oldMember(...) end
    World.FireScript(groups.cards[pick], "OnClick", "LeftButton")
    Check(groups.cards[pick].selected:IsShown() and cards == 1 and frames == 1,
        "a group pick must immediately paint once, got " .. cards .. "/" .. frames)
    w:RunTimers()
    Check(cards == 1 and frames == 1, "the queued refresh repeated the group pick")
    for _ = 1, 12 do member.root.onConfig() end
    w:RunTimers()
    Check(frames == 2, "config burst did not settle once")
    member.root.onConfig()
    member:Rest()
    w:RunTimers()
    Check(frames == 2 and not member.root:IsActive(), "queued work woke a resting picture")
    current.Paint, member.Paint = oldCurrent, oldMember
    groups.preview.Refresh()
end
for path in pairs(Diff(before, Profile(), nil, {})) do
    local rootKey = path:match("^[^.]+")
    Check(Rules.roots[rootKey] == "group" or (Rules.groupShared[rootKey] or {})[path:match("^[^.]+%.([^.]+)")],
        "All groups changed " .. path)
end
-- Customize from All groups comes back to All groups; a later way into the editor from a unit tab goes to All frames.
-- The Current look card shows three different members, as the group preview does; its Customize names no castbar.
do
    local seen = {}
    for _, picture in ipairs(groups.cards[1].live) do
        local name = picture.sample and picture.sample.name
        Check(name and not seen[name], "the All groups Current look card shows " .. tostring(name) .. " twice or no member")
        seen[name] = true
    end
    local text = groups.customize.line:GetText():lower()
    Check(not text:find("castbar"), "the group Customize line names a castbar")
    -- The editor it opens is shared: its changes reach the unit frames too.
    Check(text:find("unit frames", 1, true), "the group Customize line does not say the editor is shared: " .. text)
end
Click(groups.customize)
Check(M.activeKey == "frame_defaults", "Customize on All groups did not open the editor")
Check(M.navButtons.gf_layout._msuf2Active and not M.navButtons.uf_player._msuf2Active,
    "Customize on All groups moved the rail to Unit Frames")
-- The window's breadcrumb names the same rail item (Forever shows its own title instead).
local title = tostring(M.frame and M.frame._msuf2TitleKey)
Check(client == "Forever" or title:find("Group Frames", 1, true) and not title:find("Unit Frames", 1, true),
    "Customize on All groups reads " .. title)
-- Back from another page brings the editor back with the rail item it was opened from.
Click(M.navButtons.home)
M.GoBackPage()
w:RunTimers()
Check(M.activeKey == "frame_defaults" and M.navButtons.gf_layout._msuf2Active and not M.navButtons.uf_player._msuf2Active,
    "Back to the editor from All groups lit Unit Frames")
Click(M.cache.frame_defaults.editorUI.looksButton)
LooksUI("groups")
Click(groups.selector.buttons[2])
Check(M.activeKey == "gf_editor", "the Party tab did not open")
Check(M.cache.gf_editor.editorUI.selector.values[1].page == "looks_groups", "the group editor has no All groups tab")
Click(M.navButtons.uf_player)
Click(LooksUI("units").selector.buttons[2])
Check(M.activeKey == "uf_editor", "the Player tab did not open")
Check(M.NavigateMenu(M.SelectPage, "frame_defaults"), "a unit link did not open the editor")
Click(M.cache.frame_defaults.editorUI.looksButton)
Check(M.activeKey == "looks_units", "the Looks button went to " .. tostring(M.activeKey) .. " after a unit link")
-- Customize every detail opens the Frame Defaults editor; its Looks button comes back.
Click(M.navButtons.uf_player)
Click(M.cache.uf_editor.editorUI.selector.buttons[1])
Click(LooksUI("units").customize)
Check(M.activeKey == "frame_defaults" and M.cache.frame_defaults.editorUI.scope == "all frames", "Customize did not open the editor")
Check(M.navButtons.uf_player._msuf2Active and not M.navButtons.gf_layout._msuf2Active, "Customize on All frames left Unit Frames")
Click(Check(M.cache.frame_defaults.editorUI.looksButton, "the editor has no Looks button"))
LooksUI("units")

-- The Layout button: the looks follow the editors' saved column order and swap with the preview at once.
local view = M.GetPersistentMenuStateTable("editorView")
local PREVIEW_LEFT = { right = false, center = true, first = false, settingsPreviewParts = false, previewPartsSettings = true,
    previewSettingsParts = true }
local function X(frame) return select(4, frame:GetPoint(1)) end
local function Choices(button)
    local choices, choose
    local open = M.Widgets.OpenDropdown
    M.Widgets.OpenDropdown = function(_, items, _, callback) choices, choose = items, callback end
    button:GetScript("OnClick")(button)
    M.Widgets.OpenDropdown = open
    return choices, choose
end
local function CheckSide(ui, order)
    local left = X(ui.preview.host) < X(ui.looks)
    Check(left == PREVIEW_LEFT[order], ui.kind .. ": the preview is " .. (left and "left" or "right") .. " with the order " .. order)
end
Click(units.customize)
local defaults = M.cache.frame_defaults.editorUI
defaults.body:SetSize(1400, 700)
local choices, choose = Choices(defaults.layoutButton)
Check(#choices == 6, "Customize every detail lost a column order")
for _, option in ipairs(choices) do
    choose(option.value)
    w:RunTimers()
    defaults:Layout()
    local c = defaults.columns
    Check(view.order == option.value and c.order == option.value, "the editor did not take the order " .. option.value)
    Check((c.previewX < c.inspectorX) == PREVIEW_LEFT[option.value], "the editor placed its preview wrong for " .. option.value)
    Click(defaults.looksButton)
    CheckSide(LooksUI("units"), option.value)
    Click(M.navButtons.gf_layout)
    Click(M.cache.gf_editor.editorUI.selector.buttons[1])
    CheckSide(LooksUI("groups"), option.value)
    Click(M.navButtons.uf_player)
    Click(units.customize)
end
for _, kind in ipairs({ "units", "groups" }) do
    view.order, view.beforePreview = "first", nil
    if kind == "units" then Click(defaults.looksButton) else Click(M.navButtons.gf_layout) end
    local ui = LooksUI(kind)
    CheckSide(ui, "first")
    local pair
    pair, choose = Choices(ui.layoutButton)
    Check(#pair == 2 and pair[1].value == "right" and pair[2].value == "center", kind .. ": the looks offer other orders")
    Check(ui.layoutButton._msuf2DropdownFocus, kind .. ": missing hover preview")
    local play, motion = M.Widgets.PlayLayoutMotion
    M.Widgets.PlayLayoutMotion = function(driver) motion = driver play(driver, true) end
    local opened = M.Widgets.IsDropdownOpen
    M.Widgets.IsDropdownOpen = function(owner) return owner == ui.layoutButton end
    ui.layoutButton._msuf2DropdownFocus(pair[2])
    w:RunTimers()
    CheckSide(ui, "center")
    Check(view.order == "first", kind .. ": hover saved an order")
    ui.layoutButton._msuf2DropdownFocus(nil)
    CheckSide(ui, "first")
    M.Widgets.IsDropdownOpen = opened
    choose("center")
    Check(motion, kind .. ": layout did not move")
    CheckSide(ui, "center")
    Check(view.order == "center", kind .. ": the looks did not save the order the editors read")
    _, choose = Choices(ui.layoutButton)
    choose("right")
    M.Widgets.PlayLayoutMotion = play
    CheckSide(ui, "first")
    Check(view.order == "first", kind .. ": the looks did not give the editors their order back")
    if kind == "units" then Click(units.customize) end
end

-- Every old way to Frame Defaults still opens its editor, behind All frames.
local function Defaults(label, part)
    local ui = M.cache.frame_defaults and M.cache.frame_defaults.editorUI
    Check(M.activeKey == "frame_defaults" and ui and ui.scope == "all frames", label .. " did not open the Frame Defaults editor")
    Check(not part or ui.inspectedKey == part, label .. " opened " .. tostring(ui.inspectedKey) .. ", not " .. tostring(part))
    Check(M.NavPath("frame_defaults") == M.Tr("Frames") .. " > " .. M.Tr("Unit Frames") .. " > " .. M.Tr("All frames"),
        "the Frame Defaults editor is no longer under Unit Frames > All frames: " .. tostring(M.NavPath("frame_defaults")))
    Click(M.navButtons.home)
end
local routes = 0
for _, key in ipairs({ "frame_defaults", "framedefaults", "defaults", "framestyle", "frame_style" }) do
    Check(M.SelectPage(key), key .. " did not open") w:RunTimers() Defaults("the link " .. key)
    Check(M.EditorPilot.Navigate(key), key .. " did not navigate") w:RunTimers() Defaults("the route " .. key)
    routes = routes + 2
end
for key, part in pairs({ opt_bars = "Health", opt_castbar = "Castbar", auras3_styling = "Auras" }) do
    Check(M.SelectPage(key), key .. " did not open") w:RunTimers() Defaults("the old page " .. key, part)
    routes = routes + 1
end
Check(M.EditorPilot.Open("all frames", "Health")) w:RunTimers() Defaults("a Set in All frames link", "Health")
Check(M.EditorPilot.RevealResult("opt_bars", { controlId = "menu2.opt.bars.global.gradient.health.strength",
    settingKey = "general.gradientStrength" }), "a search result for Frame Defaults did not open")
w:RunTimers() Defaults("a search result")
Check(M.PageHasReset("frame_defaults") and M.BuildPageResetWarning("frame_defaults"), "the Frame Defaults editor lost its page reset")
-- The editor is part of the All frames tab: the rail comes back to that tab.
Click(M.navButtons.uf_player)
Click(LooksUI("units").customize)
Click(M.cache.frame_defaults.editorUI.looksButton)
LooksUI("units")
Check(M.GoBackPage() and M.activeKey == "frame_defaults", "Back did not return to the Frame Defaults editor")
Check(M.GoForwardPage() and M.activeKey == "looks_units", "Forward did not return to All frames")
routes = routes + 5
-- A look can change the font shared with other pages. Keep the original across picks and restore just that font.
do
    local ui = LooksUI("units")
    Click(ui.cards[1])
    local original = "EXPRESSWAY_EXTRABOLD"
    M.GetGeneralDB().menuFontKey = "GLOBAL"
    M.GetGeneralDB().fontKey = original
    local hidden = M.cache.frame_defaults.wrapper
    local getChildren, visits = hidden.GetChildren, 0
    hidden.GetChildren = function(self)
        visits = visits + 1
        return getChildren(self)
    end
    local refresh, calls = M.Theme.RefreshMenuFonts, 0
    M.Theme.RefreshMenuFonts = function(root, ...)
        if not root then calls = calls + 1 end
        return refresh(root, ...)
    end
    Click(ui.cards[2])
    Check(ui.restoreFont and ui.restoreFont:IsShown() and ui.fontNotice:IsShown() and not ui.line:IsShown(),
        "no inline font restore after changing the global font")
    Click(ui.cards[3])
    local selected, styled = Looks.Selected("units"), Profile()
    Check(Looks.PreviousFont() == original and styled.general.fontKey ~= original, "lost original font between picks")
    Click(ui.restoreFont)
    local expected = M.DeepCopy(styled)
    expected.general.fontKey = original
    Check(next(Diff(expected, Profile(), nil, {})) == nil and Looks.Selected("units") == selected,
        "font restore changed more than the global font")
    Check(ui.line:IsShown() and not ui.restoreFont:IsShown(), "stale font notice after restore")
    Check(Looks.Modified("units"), "restoring my own font should mark the preset customized")
    local prior = calls
    Check(M.Undo(), "font restore undo refused")
    w:RunTimers()
    Check(Looks.PreviousFont() == original and M.GetGeneralDB().fontKey == styled.general.fontKey, "undo lost the font offer")
    Check(not Looks.Modified("units"), "undo left a stale customized marker")
    Check(calls == prior + 1, "undo failed to update the linked menu font once")
    Check(M.Redo(), "font restore redo refused")
    w:RunTimers()
    Check(visits == 0, "linked font traversed a hidden page")
    Check(not Looks.PreviousFont() and M.GetGeneralDB().fontKey == original, "redo lost the font choice")
    Check(Looks.Modified("units"), "redo lost the customized marker")
    Click(ui.cards[2])
    M.GetGeneralDB().fontKey = "EXPRESSWAY_CONDENSED_LIGHT"
    Click(ui.restoreFont)
    Check(M.GetGeneralDB().fontKey == "EXPRESSWAY_CONDENSED_LIGHT" and not Looks.PreviousFont(), "overwrote a manual font")
    M.GetGeneralDB().fontKey = "EXPRESSWAY"
    Check(core.MSUF_GetFontPathForKey("EXPRESSWAY") == core.MSUF_GetFontPathForKey(Looks.Stage("default").general.fontKey),
        "default font alias fixture changed")
    prior = calls
    Click(ui.cards[2])
    M.Theme.RefreshMenuFonts = refresh
    Check(not ui.restoreFont:IsShown(), "offered to restore the same font under a different key")
    Check(calls == prior, "a font alias refreshed the menu")
    Click(ui.customize)
    hidden.GetChildren = getChildren
    Check(visits == 1, "hidden menu font did not catch up once on activation")
end

-- Compiling the Before picture must not recolor the next live level paint.
do
    local config, gf, db = core.UF.Config, core.GF, M.EnsureDB()
    local partyConf = gf.GetConf("party")
    partyConf.levelText, partyConf.levelTextDifficultyColor = true, true
    db.target.showLevelIndicator, db.target.levelIndicatorDifficultyColor = true, true
    local function Standard(profile, r, g, b)
        local general = profile.general
        general.levelColorStandardR, general.levelColorStandardG, general.levelColorStandardB = r, g, b
    end
    Standard(db, 0, 1, 0)
    Wrote()
    config.Refresh()
    gf.InvalidateCompiledSpecs("party")
    local target, group = config.GetSpec("target"), gf.GetCompiledSpec("party")
    local region = env.UIParent:CreateFontString(nil, "OVERLAY")
    local function Color(spec, r, g, b, label)
        local level = spec.status.level
        Check(level.enabled and level.difficultyColor, label .. " has no colored level")
        core.UFStatusRuntime.ApplyLevelDifficultyColor(region, { MSUFSpec = spec }, spec.unit, 75, level, 3)
        local rgb = region.textColor
        Check(rgb[1] == r and rgb[2] == g and rgb[3] == b, label .. " drew the wrong level color")
    end
    local picture, snapshot = M.FramePicture.Create(env.UIParent, 220, 80), Fields.CopySnapshot(db)
    Color(target, 0, 1, 0, "live target")
    Check(picture:Paint("target", snapshot), "matching level picture failed")
    picture:Rest()
    Color(group, 0, 1, 0, "party after matching picture")
    Standard(snapshot, 1, 0, 0)
    Check(picture:Paint("target", snapshot), "different level picture failed")
    local private = picture.root.units.target.spec
    Color(private, 1, 0, 0, "Before picture")
    picture:Rest()
    Check(env.MSUF_DB == db and db.general.levelColorStandardG == 1, "picture changed the live profile")
    Color(target, 0, 1, 0, "target after Before picture")
    Color(group, 0, 1, 0, "party after Before picture")
    Standard(db, 0, 0, 1)
    Wrote()
    config.RefreshUnit("target")
    Check(gf.RefreshCompiledSpecDomains("party", gf.DIRTY_COLOR), "party color refresh failed")
    Color(config.GetSpec("target"), 0, 0, 1, "updated target")
    Color(group, 0, 0, 1, "updated party")
    Color(private, 1, 0, 0, "Before picture after live change")
    picture:Hide()
end

print(("menu_looks_smoke %s: page ok (%d old routes)"):format(client, routes))
print(("menu_looks_smoke %s: ok (%d looks, %d applied%s)"):format(client, #keys, applied, suiteRoot and "" or ", without Suite presets"))
