-- First setup: Import a profile > Back to setup keeps the recommended layout and its two steps, the menu fits the screen again
-- in the profile the setup made, and a refused profile copy keeps the undo steps.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
local exists, hidden = nil, Secrets.New("boolean")
local greetings = 0
local function Open(saved)
    return MenuWorld.Open(root, flavor, { page = "home", clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
        beforeCore = function(world)
            MenuWorld.InstallNativeUnitInputs(world)
            local env = world.env
            env.PowerBarColor = { MANA = { r = 0, g = 0, b = 1 } }
            local nativeExists, secret = env.UnitExists, env.issecretvalue
            env.issecretvalue = function(value) return Secrets.IsSecret(value) or secret(value) end
            env.UnitExists = function(unit)
                if unit == "target" and exists ~= nil then return exists end
                return nativeExists(unit)
            end
            env.SetPortraitTexture = function(texture, unit) texture.setupPortraitUnit = unit end
            env.PlaySoundFile = function(path, channel)
                assert(path == "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\MSUF_MoonwellLight.mp3" and channel == "SFX")
                greetings = greetings + 1
                return true
            end
            env.C_EncodingUtil = codec.New()
            env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel },
                { __index = env.Enum })
            env.UIParent.GetHeight = function() return 768 end
            env.UIParent.GetWidth = function() return 1365 end
            for key, value in pairs(saved or {}) do env[key] = value end
        end })
end
local function Find(parent, match)
    for _, widget in ipairs({ parent:GetChildren() }) do
        local found = match(widget) and widget or Find(widget, match)
        if found then return found end
    end
end
local function Button(mw, page, text)
    return Find(mw.M.cache[page].wrapper, function(widget)
        if widget:GetObjectType() ~= "Button" or not widget:IsShown() then return false end
        if widget.GetText and widget:GetText() == text then return true end
        for _, region in ipairs({ widget:GetRegions() }) do
            if region:GetObjectType() == "FontString" and region:GetText() == text then return true end
        end
    end)
end
local function Preset(mw)
    return assert(Find(mw.M.cache.home.wrapper, function(widget)
        return widget._msuf2OnValueChanged and widget._msuf2Title and widget._msuf2Title:GetText() == "Preset"
    end), "no preset choice"):GetValue()
end

local mw = Open()
local M, env, first = mw.M, mw.env, mw.core.FirstLoad6
env.ReloadUI = function() end
local seeded = env.MSUF_DB.general.slashMenuScale
assert(seeded < 0.8, "the first menu does not fit itself to a 768 unit screen")
-- MenuWorld opens Options without dispatching the real addon bind phase.
mw.core.Lifecycle.Bound = true
M.InvalidatePage("home")
M.SelectPage("home")
mw:RunTimers()
assert(greetings == 1, "opening or rebuilding the first setup must play exactly one greeting")
local suggested, steps = Preset(mw), Button(mw, "home", "Skip") ~= nil
assert(suggested ~= "current", "no recommended layout")
local function Inline(suite)
    local view = assert(M.setupPreview, "the installer is missing its interactive scene")
    assert(view:IsVisible() and view.inline and view.db and view.root:IsActive(), "inactive preset scene")
    assert(not M.setupPreviewKey and not view.panel:IsShown(), "inline preview intercepted keyboard input")
    assert((view.modules ~= nil) == suite, "incorrect module visibility")
    assert(view.root.units.player:IsActive() and view.root.units.target:IsActive())
    return view
end
local toolbarLevel
local function CheckToolbar(view)
    local level = view.panel:GetFrameLevel()
    local top = view:GetFrameLevel() + 2 + mw.core.UF.Layers.ElementLevel(30, 30, 31)
    assert(view.panel:IsVisible() and level > top, "try-on toolbar below preview elements")
    assert(not toolbarLevel or toolbarLevel == level, "try-on toolbar level drifted on remount")
    toolbarLevel = level
end
do
    -- The shared widget stub only stores the parent. A parent change can also reset child levels.
    local view = Inline(false)
    local setParent = view.SetParent
    function view:SetParent(parent)
        local changed = self:GetParent() ~= parent
        setParent(self, parent)
        if changed then self.panel:SetFrameLevel(parent:GetFrameLevel() + 2) end
    end
end
MenuWorld.FireVisibilityScripts(M.setupPreview)
local beforeScale = M.setupPreview.db
for i = 1, 7 do mw.core.EventBus:Publish("CONFIG_APPLIED", "MSUF_ApplyCastbarUnitAndSync") end
assert(Inline(false).db == beforeScale, "live configuration replaced the staged draft")
mw.core.EventBus:Publish("PLAYER_ENTERING_WORLD")
assert(Inline(false).db == beforeScale, "world entry imported the same draft twice")
for i = 1, 3 do mw.core.EventBus:Publish("UI_SCALE_CHANGED") end
assert(Inline(false).db == beforeScale, "scale burst rebuilt a draft for intermediate sizes")
mw.core.Scheduler.frame:GetScript("OnUpdate")()
assert(Inline(false).db ~= beforeScale, "scale change did not rebuild the visible draft")
-- Each named preset opens directly without first selecting it or saving.
local scene = Button(mw, "home", "Try on"):GetParent():GetParent()
local catalog = M.StandaloneFramePresets()
assert(#catalog >= 10 and #scene.layoutCards == #catalog and scene:GetWidth() == 940 and scene:GetHeight() == 500)
assert(scene.layoutPreview.canvas:GetWidth() == 312 and scene.brand:GetText() == M.Tr("Setup"))
-- Compare against a separately installed profile, not a second preview.
-- The other world owns its own emulated SavedVariables and client bindings.
local installed = Open({ PlaySoundFile = function() return true end })
local api = installed.core.PublicGlobals
local fields = { "enabled", "width", "height", "offsetX", "offsetY", "point", "relativePoint", "anchorToUnitframe",
    "anchorFrameName", "portraitMode", "portraitRender", "portraitSizeOverride", "portraitOffsetX", "portraitOffsetY",
    "portraitShape", "healthColorMode", "gfBarMode", "showPowerBar", "powerBarDetached", "showPlayer", "growth",
    "spacing", "frameBarShape", "showName", "showHP" }
local function CheckImport(item, draft)
    local name = "Preview " .. item.key
    if item.factory then
        assert(api.MSUF_CreateProfile(name) and api.MSUF_SwitchProfile(name))
    else
        assert(api.MSUF_ImportIntoNewProfile(name, item.compact))
    end
    for _, key in ipairs({ "player", "target", "targettarget", "boss", "focus", "pet", "gf_party", "gf_raid", "gf_mythicraid" }) do
        local a, b = draft[key], installed.env.MSUF_DB[key]
        assert((a ~= nil) == (b ~= nil), item.key .. "." .. key)
        if a then
            for _, field in ipairs(fields) do
                assert(a[field] == b[field], item.key .. "." .. key .. "." .. field .. " differs after import")
            end
        end
    end
end
-- The installed copy supplies the reference palette while the active profile deliberately disagrees.
local colors = mw.core.Public.Colors
for _, token in ipairs({ "MAGE", "WARLOCK", "HUNTER", "ROGUE", "WARRIOR" }) do
    colors.SetClassColor(token, .111, .222, .333)
end
colors.SetNPCColor("neutral", .166, .344, .699)
mw.core.UF.Config.RefreshSettingsCache()
local function CheckName(sample, label, r, g, b)
    local name = sample:Frame().nameText
    assert(name and name:IsVisible() and name:GetText() and name:GetText() ~= "", label .. " missing name")
    local nr, ng, nb = name:GetTextColor()
    assert(nr == r and ng == g and nb == b, label .. " wrong name color: " .. table.concat({ nr, ng, nb }, "/"))
end
local function CheckTargetFill(sample, preset)
    local bar = sample:Frame().hpBar
    local health = installed.core.UF.Config.CompileSpec("target", {}, false, installed.env.MSUF_DB).health
    assert(sample:Sample().reaction == "neutral" and bar:IsVisible() and bar:GetValue() > 0, preset .. " missing target fill")
    local r, g, b = health.r, health.g, health.b
    if health.mode == "class" then
        r, g, b = api.MSUF_UFCore_GetNPCReactionColorFast("neutral")
    elseif health.mode ~= "dark" and health.mode ~= "unified" then
        return
    end
    local nr, ng, nb, alpha = bar:GetStatusBarColor()
    assert(nr == r and ng == g and nb == b and alpha > 0, preset .. " wrong target fill: " .. table.concat({ nr, ng, nb }, "/"))
end
for index, row in ipairs(scene.layoutCards) do
    local watch
    if catalog[index].key == "blizzard" and (flavor == "Mainline" or flavor == "Forever") then
        exists = hidden
        watch = Secrets.Watch(root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_SetupPreview.lua",
            { strict = true, secretCalls = { "UnitExists" } })
    else
        exists = true
    end
    local checkMana = catalog[index].key == "yulu" or catalog[index].key == "nexus"
    local general = env.MSUF_DB.general
    local previous = general.powerColorOverrides
    if checkMana then general.powerColorOverrides = { MANA = { .91, .12, .34 } } end
    row.try:Click()
    if watch then
        local violations = watch()
        assert(#violations == 0, table.concat(violations, "\n"))
    end
    local room = M.setupPreview
    assert(not room.inline and room.index == index + 2 and room.db and not room.modules, "wrong standalone trial")
    CheckToolbar(room)
    local item = room.choices[room.index]
    assert(item.key == catalog[index].key, "catalog and trial order differ")
    CheckImport(item, room.db)
    if checkMana then
        local group = room.root.groups.party
        local healer = group:Frames()[2]
        local bar = assert(healer.targetPowerBar)
        assert(group:IsActive() and mw.core.GF.PreviewSampleRole(healer) == "HEALER" and bar:IsVisible())
        local colors = installed.env.MSUF_DB.general.powerColorOverrides
        local mana = colors and colors.MANA
        local compiled = healer.MSUFSpec.power.colors.MANA
        local function CheckColor(r, g, b)
            local red, green, blue = bar:GetStatusBarColor()
            assert(red == r and green == g and blue == b, item.key .. " healer power colour differs from the imported profile")
        end
        local expected = mana or env.PowerBarColor.MANA
        local r, g, b = expected.r or expected[1], expected.g or expected[2], expected.b or expected[3]
        assert((mana and compiled and compiled.r == r and compiled.g == g and compiled.b == b) or
            (not mana and not compiled), item.key .. " compiled the active Mana override")
        CheckColor(r, g, b)
        group:SetSample({ powerColor = { .28, .87, .44 } })
        CheckColor(.28, .87, .44)
        group:SetSample(nil)
        CheckColor(r, g, b)
        local painted = bar.color
        room.root:SetClock(.31, true)
        assert(group:RefreshData() and bar.color == painted, item.key .. " animation repainted the healer power colour")
        room.root:SetClock(nil, true)
        if item.key == "nexus" then
            -- Alternative Mana belongs to the class resource, not the ordinary healer bar.
            assert(not mana)
            room.db.general.classPowerColorOverrides = { MANA = { .27, .73, .41 } }
            installed.env.MSUF_DB.general.classPowerColorOverrides = { MANA = { .27, .73, .41 } }
            room.sizes[1]:Click()
            room.sizes[5]:Click()
            healer = room.root.groups.party:Frames()[2]
            bar = assert(healer.targetPowerBar)
            assert(bar:IsVisible() and mw.core.GF.PreviewSampleRole(healer) == "HEALER")
            local red, green, blue = bar:GetStatusBarColor()
            assert(installed.core.UF.elements.Power.PaintSample(healer, "player", 52, 100, 0, "MANA"))
            CheckColor(red, green, blue)
        end
        general.powerColorOverrides = previous
    end
    for key, sample in pairs(room.root.units) do
        if sample:IsActive() then
            local frame, spec = sample:Frame(), sample.spec.portrait
            assert(frame:GetWidth() == sample.spec.width and frame:GetHeight() == sample.spec.height, item.key .. "." .. key .. " dimensions")
            local preset = item.key
            if key == "target" then CheckTargetFill(sample, preset) end
            if (preset == "nexus" or preset == "centered" or preset == "deck")
                and (key == "target" or key == "focus" or key == "pet" or key == "targettarget" or (key == "player" and preset ~= "centered")) then
                CheckName(sample, preset .. "." .. key, installed.core.UF.Config.ResolveClassColor(installed.env.MSUF_DB, sample:Sample().class))
            elseif preset == "preMidnight" and key == "target" then
                CheckName(sample, preset .. ".target", api.MSUF_UFCore_GetNPCReactionColorFast("neutral"))
            elseif preset == "wayfarer" and key == "target" then
                local ref = installed.core.UF.Config.CompileSpec(key, {}, false, installed.env.MSUF_DB)
                local color = ref.text.nameColor or ref.textColor
                CheckName(sample, preset .. ".target", color.r, color.g, color.b)
            end
            local holder = frame.MSUFPortraitHolder
            local visible = holder and holder:IsShown() or false
            assert(visible == spec.enabled, room.choices[room.index].label .. " / " .. key .. " portrait visibility")
            if visible then
                if spec.render == "2D" and (key == "player" or key == "target") then
                    local wanted = key == "target" and not watch and "target" or "player"
                    assert(frame.portrait.setupPortraitUnit == wanted, item.key .. " missing native " .. wanted .. " portrait for " .. key)
                end
                assert(holder:GetWidth() > 0 and holder:GetHeight() > 0 and holder:GetNumPoints() > 0)
                assert(frame._msufPortraitModelActive or frame.portrait:IsShown(), key .. " portrait has no image")
            end
        end
    end
    exists = nil
    assert(M.setupPreviewKey("ESCAPE") and Preset(mw) == suggested)
end
local originalDB = env.MSUF_DB
local raid = originalDB.gf_raid
local tiers, oldWidth, oldHeight, oldScale = raid.layoutTiersEnabled, raid.tier40Width, raid.tier40Height, raid._resolvedFrameScale
raid.layoutTiersEnabled, raid.tier40Width, raid.tier40Height, raid._resolvedFrameScale = true, 326, 165, .1234
local savedBefore = M.DeepCopy(originalDB)
assert(Button(mw, "home", "Try on")):Click()
local preview = assert(M.setupPreview, "no fitting room")
MenuWorld.FireVisibilityScripts(preview)
assert(preview:IsShown() and preview.db and preview.db ~= originalDB)
assert(preview.root.units.player:IsActive() and preview.root.units.target:IsActive())
for _, n in ipairs({ 1, 5, 20, 40 }) do
    preview.sizes[n]:Click()
    assert(preview.count == n)
end
preview.bossButton:Click()
preview.castButton:Click()
preview.castButton:Click()
local startIndex = preview.index
local seen = {}
for i = 1, #preview.choices do
    local entry = preview.choices[preview.index]
    assert(not seen[entry.value])
    seen[entry.value] = true
    local draft = preview.db
    assert(draft ~= originalDB and draft.general ~= originalDB.general and env.MSUF_DB == originalDB)
    assert(preview.root.units.player.spec.width == draft.player.width)
    local grid = preview.root.groups.raid
    if grid and grid:IsActive() then
        local firstFrame = grid:Frames()[1]
        assert(firstFrame.MSUFSpec.width == firstFrame:GetWidth(), "active raid tier leaked into the preview")
    end
    assert(M.setupPreviewKey("RIGHT"))
end
assert(preview.index == startIndex and #preview.choices >= 12)
assert(M.setupPreviewKey("LEFT"))
assert(M.setupPreviewKey("RIGHT"))
assert(M.setupPreviewKey("ESCAPE"))
assert(Inline(false) == preview and not preview.choices, "Escape did not restore the embedded scene")
assert(env.MSUF_DB == originalDB and Preset(mw) == suggested)
assert(raid._resolvedFrameScale == .1234, "preview wrote the active raid scale")
assert(mw.core.ProfileFields.Equal(originalDB, savedBefore), "preview changed live profile fields")
raid.layoutTiersEnabled, raid.tier40Width, raid.tier40Height, raid._resolvedFrameScale = tiers, oldWidth, oldHeight, oldScale
-- Corrupt entries cannot trap either arrow or apply the previous draft.
local openTrial = assert(Button(mw, "home", "Try on"))
openTrial:Click()
local broken = preview.choices[preview.index + 1]
local compact = broken.compact
broken.compact = "MSUF3:invalid"
assert(M.setupPreviewKey("RIGHT") and not preview.db and not preview.keep._msuf2Enabled)
broken.compact = compact
assert(M.setupPreviewKey("LEFT") and preview.db)
local privateRoot = preview.root
mw.core.Util.InCombat("PLAYER_REGEN_DISABLED")
mw.core.EventBus:Publish("PLAYER_REGEN_DISABLED")
assert(not preview:IsShown() and not privateRoot:IsActive() and not preview.identity)
mw.core.Util.InCombat("PLAYER_REGEN_ENABLED")
mw.core.EventBus:Publish("PLAYER_REGEN_ENABLED")
assert(not preview:IsShown() and not M.setupPreviewKey)
openTrial:Click()
assert(M.setupPreviewKey("RIGHT") and preview.db)
local selected = preview.choices[preview.index].value
preview.keep:Click()
assert(Preset(mw) == selected and selected ~= suggested and env.MSUF_DB == originalDB)
openTrial:Click()
assert(M.setupPreviewKey("LEFT"))
preview.keep:Click()
assert(Preset(mw) == suggested)
if mw.core.Client.IsRetail then
    local link = mw.core.SuiteLink
    local can, present, presets = link.CanPreviewSetup, link.CanContinueSetup, link.SetupFramePresets
    link.CanPreviewSetup, link.CanContinueSetup = function() return true end, function() return true end
    -- With no Suite payload the host supplies raw presets. These need the
    -- cold projection hints, including the fitted portrait and art layers.
    link.SetupFramePresets = function() return nil end
    assert(M.OpenUnitFrameSetup())
    mw:RunTimers()
    Inline(true)
    assert(Button(mw, "home", "Try on")):Click()
    CheckToolbar(preview)
    local tested = 0
    for i = 1, #preview.choices do
        local item = preview.choices[preview.index]
        if item.key then
            tested = tested + 1
            assert(preview.modules and #preview.modules > 0 and preview.slots[1]:IsShown(), item.key)
            local scene = preview.modules
            assert(preview.count == (scene.raid and scene.raid.count or 5) and preview.boss == (scene.boss ~= nil), item.key)
            for _, key in ipairs({ "player", "target", "focus", "pet", "boss1", "targettarget" }) do
                local rect = scene[key == "boss1" and "boss" or key]
                local unit = preview.root.units[key]
                if rect and unit and unit:IsActive() then
                    local frame = unit:Frame()
                    assert(frame:GetWidth() == rect.width and frame:GetHeight() == rect.height, item.key .. " fitted " .. key)
                end
            end
            if item.key == "nexus" then
                assert(preview.db.boss.portraitWidth == 26, "Nexus boss portrait fit")
            elseif item.key == "glow" then
                local player = preview.db.player
                assert(player.texLayer2Width == 188 and player.texLayer2Height == 39, "Glow health border fit")
                assert(player.texLayer3Width == 133 and player.texLayer3Height == 17, "Glow power border fit")
                assert(player.detachedPowerBarWidth == 128 and player.detachedPowerBarHeight == 12, "Glow power fit")
            elseif item.key == "yulu" then
                assert(preview.db.boss.portraitSizeOverride == 28, "Yulu boss portrait fit")
                for _, key in ipairs({ "player", "target" }) do
                    local row, sign = preview.db[key], key == "player" and -1 or 1
                    assert(row.portraitWidth == 40 and row.portraitHeight == 40 and row.portraitSizeOverride == 40,
                        key .. " portrait must use the same 1365 x 768 fit as the frame")
                    assert(row.portraitOffsetX == sign * 90 and row.portraitOffsetY == -7, key .. " portrait origin")
                    assert(row.texLayerWidth == 185 and row.texLayerHeight == 51 and row.texLayerOffsetX == sign * 23
                        and row.texLayerOffsetY == -7, key .. " portrait artwork")
                end
            end
            if scene.w1 then
                assert(preview.anchors.w1.parts[1]:GetHeight() == scene.w1.config.barHeight, item.key .. " cached meter")
            end
            preview.moduleButton:Click()
            assert(not preview.moduleLayer:IsShown())
            preview.moduleButton:Click()
            assert(preview.moduleLayer:IsShown())
        else
            assert(not preview.modules and not preview.moduleButton:IsShown())
        end
        assert(M.setupPreviewKey("RIGHT"))
    end
    assert(tested == #catalog and privateRoot == preview.root)
    assert(M.setupPreviewKey("ESCAPE"))
    -- The Suite supplies a compact already fitted for this exact viewport.
    -- The nearest reference size in the cold catalog is 1536 x 864.
    local width, height = env.UIParent.GetWidth, env.UIParent.GetHeight
    env.UIParent.GetWidth, env.UIParent.GetHeight = function() return 1506 end, function() return 847 end
    local supplied
    for _, item in ipairs(catalog) do
        if item.key == "yulu" then
            local envelope = assert(mw.core.PublicGlobals.MSUF_TryDecodeCompactString(item.compact))
            local row = envelope.payload.player
            row.width, row.height, row.portraitWidth, row.portraitOffsetX = 146, 36, 44, -100
            supplied = { { name = item.name, key = item.key, recommended = true,
                compact = assert(mw.core.PublicGlobals.MSUF_EncodeCompactTable(envelope)) } }
        end
    end
    link.SetupFramePresets = function() return assert(supplied) end
    assert(M.OpenUnitFrameSetup(supplied[1].name))
    mw:RunTimers()
    local function Exact()
        local row = preview.db.player
        assert(row.width == 146 and row.height == 36 and row.portraitWidth == 44 and row.portraitOffsetX == -100,
            "a nearest-size hint overwrote the exact Suite fit")
    end
    Inline(true)
    Exact()
    assert(Button(mw, "home", "Try on")):Click()
    Exact()
    assert(M.setupPreviewKey("ESCAPE"))
    env.UIParent.GetWidth, env.UIParent.GetHeight = width, height
    link.CanPreviewSetup, link.CanContinueSetup, link.SetupFramePresets = can, present, presets
    assert(M.OpenUnitFrameSetup(suggested))
    mw:RunTimers()
end
assert(Button(mw, "home", "Import a profile")):Click()
mw:RunTimers()
assert(M.activeKey == "profiles" and first:GetState().status == "active")
M.Widgets.EnsureSectionContent(M.cache.profiles.sections.profiles_io)
mw:RunTimers()
assert(Button(mw, "profiles", "Back to setup")):Click()
mw:RunTimers()
assert(M.activeKey == "home" and Preset(mw) == suggested and (Button(mw, "home", "Skip") ~= nil) == steps,
    "Back to setup dropped the recommended layout: " .. tostring(Preset(mw)))

assert(Button(mw, "home", "Full setup")):Click()
mw:RunTimers()
local function SetField(title, choice)
    local widget = assert(Find(M.cache.home.wrapper, function(w)
        return w._msuf2OnValueChanged and w._msuf2Title and w._msuf2Title:GetText() == title
    end), title)
    widget:SetValue(choice)
    widget._msuf2OnValueChanged(choice)
end
SetField("Pet", "off")
assert(Button(mw, "home", "Next")):Click()
mw:RunTimers()
SetField("Power Bar", "off")
SetField("Class Power", "off")
SetField("Player Castbar", "off")
assert(Button(mw, "home", "Back")):Click()
mw:RunTimers()
assert(Button(mw, "home", "Next")):Click()
mw:RunTimers()
assert(Button(mw, "home", "Next")):Click()
mw:RunTimers()
SetField("Party Frames", "on")
assert(Button(mw, "home", "Try on")):Click()
assert(preview == M.setupPreview and preview.db.pet.enabled == false and preview.db.gf_party.enabled == true)
assert(preview.db.player.showPowerBar == false and preview.db.bars.showClassPower == false)
assert(not preview.root.units.pet:IsActive() and not preview.root.surfaces["Castbar:player"]:IsActive())
assert(M.setupPreviewKey("ESCAPE") and env.MSUF_DB == originalDB)
assert(Button(mw, "home", "Apply and reload")):Click()
mw:RunTimers()
assert(first:GetState().status == "completed" and env.MSUF_ActiveProfile ~= "Default")
local after = Open({ MSUF_GlobalDB = env.MSUF_GlobalDB, MSUF_DB = env.MSUF_DB, MSUF_ActiveProfile = env.MSUF_ActiveProfile })
assert(greetings == 1, "setup navigation or a regular Dashboard replayed the greeting")
assert(after.env.MSUF_ActiveProfile == env.MSUF_ActiveProfile, "the reload changed the profile")
local installed = after.env.MSUF_DB
assert(installed.pet.enabled == false and installed.gf_party.enabled == true)
assert(installed.player.showPowerBar == false and installed.bars.showClassPower == false)
assert(installed.general.enablePlayerCastbar == false and installed.general.castbarPlayerBackend == "FORCE_OFF")
assert(suggested == "Modern Raid UI" and installed.general.barMode == "class", "recommended setup restored dark mode")
assert(installed.player.healthColorMode ~= "DARK" and installed.gf_party.gfBarMode ~= "dark")
assert(installed.classColors.MAGE.r == after.env.RAID_CLASS_COLORS.MAGE.r * .75, "setup lost the darker palette")
assert(after.env.MSUF_DB.general.slashMenuScale == seeded,
    "the menu fills the screen after the setup: " .. tostring(after.env.MSUF_DB.general.slashMenuScale))
assert(after.env.MSUF_DB.general._fontScopeKey == nil, "Global Font opens on the preset author's last frame, not on All frames")
-- One fit only: a later choice of 100% stays.
after.env.MSUF_DB.general.slashMenuScale = 0.8
local again = Open({ MSUF_GlobalDB = after.env.MSUF_GlobalDB, MSUF_DB = after.env.MSUF_DB, MSUF_ActiveProfile = after.env.MSUF_ActiveProfile })
assert(not mw.core.HostAPI.PlaySetupSound(), "Suite handoff replayed the first setup sound")
local intro = after.core.EditModeController.LogoIntro
after.core.Util.InCombat("PLAYER_REGEN_DISABLED")
assert(not intro.Play() and not after.core.HostAPI.PlaySetupSound() and greetings == 1, "combat consumed the greeting")
after.core.Util.InCombat("PLAYER_REGEN_ENABLED")
local methods = after.world.widgets.Methods
local createGroup, light, reveal = methods.CreateAnimationGroup
methods.CreateAnimationGroup = function(region, ...)
    local group = createGroup(region, ...)
    if region:GetObjectType() == "Texture" then light = group else reveal = group end
    return group
end
assert(intro.Play() and greetings == 2, "first Edit Mode after reload did not play the greeting")
methods.CreateAnimationGroup = createGroup
local overlay, flip = light:GetParent(), light.animations[1]
assert(overlay:GetTexture():match("MSUF_EditModeLichtlauf%.png$") and overlay.blendMode == "ADD", "missing Lichtlauf overlay")
assert(flip:GetObjectType() == "FlipBook" and flip.flipBookRows == 16 and flip.flipBookColumns == 16
    and flip.flipBookFrames == 228 and flip:GetDuration() == 3.8, "Lichtlauf must follow the 60 fps Moonwell master")
assert(light:IsPlaying() and reveal:IsPlaying())
reveal:GetScript("OnFinished")(reveal)
assert(not light:IsPlaying() and not reveal:IsPlaying() and not overlay:GetTexture(), "the intro retained its light sheet")
intro.Stop()
assert(not intro.Play() and greetings == 2, "stopping the intro reset it")
assert(not after.core.HostAPI.PlaySetupSound() and greetings == 2, "Suite setup repeated the greeting")
assert(again.env.MSUF_DB.general.slashMenuScale == 0.8, "a later choice of 100% was fitted again")

local general = again.env.MSUF_DB.general
general.muteMenuSounds, general.reduceMotion = true, true
assert(not again.core.EditModeController.LogoIntro.Play() and greetings == 2, "menu sound or motion preference ignored")
general.muteMenuSounds, general.reduceMotion = nil, nil
M = again.M
M.SelectPage("profiles")
again:RunTimers()
M.RunWithHistory("Test width", "test:width", function() M.SetUnitValue("player", "width", 301, "MSUF2_FRAME_SIZE") end)
local undo = #M.historyUndo
assert(undo > 0)
local input = assert(Find(M.cache.profiles.wrapper, function(widget)
    return widget:GetObjectType() == "EditBox" and widget._msuf2Title and widget._msuf2Title:GetText() == "New profile name"
end), "no profile name field")
input:SetText("Default")
assert(Button(again, "profiles", "Copy current profile")):Click()
again:RunTimers()
assert(#M.historyUndo == undo, "a refused profile copy dropped the undo steps")
print("menu_first_setup_return_smoke " .. flavor .. ": ok")
