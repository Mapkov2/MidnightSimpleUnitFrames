-- First setup: Import a profile > Back to setup keeps the recommended layout and its two steps, the menu fits the screen again
-- in the profile the setup made, and a refused profile copy keeps the undo steps.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local greetings = 0
local function Open(saved)
    return MenuWorld.Open(root, flavor, { page = "home", clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
        beforeCore = function(world)
            MenuWorld.InstallNativeUnitInputs(world)
            local env = world.env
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
M.InvalidatePage("home")
M.SelectPage("home")
mw:RunTimers()
assert(greetings == 1, "opening or rebuilding the first setup must play exactly one greeting")
local suggested, steps = Preset(mw), Button(mw, "home", "Skip") ~= nil
assert(suggested ~= "current", "no recommended layout")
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
assert(not preview:IsShown() and not preview.root:IsActive() and not preview.db and not M.setupPreviewKey)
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
    link.SetupFramePresets = M.StandaloneFramePresets
    assert(M.OpenUnitFrameSetup())
    mw:RunTimers()
    assert(Button(mw, "home", "Try on")):Click()
    local tested = 0
    for i = 1, #preview.choices do
        local item = preview.choices[preview.index]
        if item.key then
            tested = tested + 1
            assert(preview.modules and #preview.modules > 0 and preview.slots[1]:IsShown(), item.key)
            preview.moduleButton:Click()
            assert(not preview.moduleLayer:IsShown())
            preview.moduleButton:Click()
            assert(preview.moduleLayer:IsShown())
        else
            assert(not preview.modules and not preview.moduleButton:IsShown())
        end
        assert(M.setupPreviewKey("RIGHT"))
    end
    assert(tested >= 10 and privateRoot == preview.root)
    assert(M.setupPreviewKey("ESCAPE"))
    link.CanPreviewSetup, link.CanContinueSetup, link.SetupFramePresets = can, present, presets
    assert(M.OpenUnitFrameSetup())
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
