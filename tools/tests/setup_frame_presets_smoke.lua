-- The Core preset picker, with a real factory profile and real compact imports.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local Emulator = dofile(root .. "/tools/tests/encoding_util_emulator.lua")
local mw = MenuWorld.Open(root, flavor, {
    page = "home", clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world)
        MenuWorld.InstallNativeUnitInputs(world)
        world.env.C_EncodingUtil = Emulator.New()
        world.env.Enum.CompressionMethod = Emulator.CompressionMethod
        world.env.Enum.CompressionLevel = Emulator.CompressionLevel
    end,
})
local env, core, M = mw.env, mw.core, mw.M
local first, link = core.FirstLoad6, core.SuiteLink
local function Find(parent, match)
    for _, widget in ipairs({ parent:GetChildren() }) do
        if match(widget) then return widget end
        local found = Find(widget, match)
        if found then return found end
    end
end
local function Picker()
    if not mw.win:IsShown() then assert(M.Open("home") ~= false) end
    assert(M.OpenUnitFrameSetup())
    mw:RunTimers()
    return assert(Find(M.cache.home.wrapper, function(widget)
        return widget._msuf2OnValueChanged and widget._msuf2Title:GetText() == M.Tr("Preset")
    end), "missing frame preset dropdown")
end
local function Choose(picker, value)
    picker:SetValue(value)
    picker._msuf2OnValueChanged(value)
end
local function Click()
    local labels = link.CanContinueSetup() and { "Continue with these frames", "Continue to Suite" } or { "Apply and reload", "Done" }
    local button = assert(Find(M.cache.home.wrapper, function(widget)
        if widget:GetObjectType() ~= "Button" or not widget:IsShown() then return false end
        for _, name in ipairs(labels) do
            local label = M.Tr(name)
            if widget.GetText and widget:GetText() == label then return true end
            for _, region in ipairs({ widget:GetRegions() }) do
                if region:GetObjectType() == "FontString" and region:GetText() == label then return true end
            end
        end
    end), "missing setup action")
    button:Click()
    mw:RunTimers()
end

local db = env.MSUF_GlobalDB
local owner = core.GetCharacterProfileKey()
local original = env.MSUF_DB.player.width
assert(env.MSUF_ActiveProfile == "Default" and env.MSUF_ProfileWasUnboundAtLogin == true)
local state = first:GetState()
-- On an established account, a new character can have Default without ever choosing it.
local normal, continued, preview = 0, nil, nil
link.CanOpenInstaller = function() return true end
link.CanContinueSetup = function() return true end
link.CanPreviewSetup = function() return true end
link.OpenInstaller = function(key, request)
    if request then preview = key else normal = normal + 1 end
    return true
end
link.ContinueSetup = function(_, key)
    continued = key or "kept"
    return true
end
local function CheckLogin()
    state.status = "completed"
    db.global.defaultProfileForNewChars = "Default"
    assert(not core.HostAPI.OpenUnitFrameSetup(true) and normal == 0, "explicit account default lost")
    db.global.defaultProfileForNewChars = nil
    assert(core.HostAPI.OpenUnitFrameSetup(true) and normal == 1, "new character kept an implicit Default")
    env.MSUF_ProfileWasUnboundAtLogin = false
    assert(core.HostAPI.OpenUnitFrameSetup(true) and normal == 2, "reload after closing setup lost the pending preset")
    assert(core.PublicGlobals.MSUF_SwitchProfile("Default"))
    assert(not core.HostAPI.OpenUnitFrameSetup(true) and normal == 2, "configured frames lost")
    state.status, state.firstOpenAt = "pending", nil
    local launch = core.OpenOptionsFromLauncher
    core.OpenOptionsFromLauncher = function(_, callback) callback() end
    assert(core.HostAPI.OpenUnitFrameSetup(true) and state.firstOpenAt, "first open can interrupt the Suite preview")
    core.OpenOptionsFromLauncher = launch
end
CheckLogin()
local function CheckFirstRun()
    local compact = assert(core.MSUF_MODERN_DARK_PROFILE_COMPACT)
    link.SetupFramePresets = function()
        return { { key = "a", name = "First layout", compact = compact },
            { key = "b", name = "Second layout", compact = compact } }
    end
    local picker = Picker()
    assert(picker:GetValue() == "First layout", "first setup silently kept Default")
    Click()
    assert(preview == "a" and not continued, "implicit frames locked the Suite layout")
    assert(env.MSUF_ActiveProfile == "Default" and state.status == "pending", "opening Suite changed Core")
    picker = Picker()
    Choose(picker, "current")
    Click()
    assert(continued == "kept" and env.MSUF_ActiveProfile == "Default", "explicit Current was ignored")
    picker = Picker()
    Choose(picker, "Second layout")
    Click()
    assert(continued == "b" and env.MSUF_ActiveProfile == "Second layout", "explicit preset lost in handoff")
    assert(core.PublicGlobals.MSUF_SwitchProfile("Default"))
    link.SetupFramePresets = function() end
end
if flavor == "Mainline" or flavor == "Forever" then CheckFirstRun() end
link.SetupFramePresets = function() return { { name = "Missing payload" } } end
local fallback = Picker()
assert(#fallback.values == 12, "empty Suite catalog suppressed standalone presets")
link.CanOpenInstaller = function() return false end
link.CanContinueSetup = function() return false end
link.CanPreviewSetup = function() return false end
link.SetupFramePresets = function() end
env.ReloadUI = function() end
local picker = Picker()
assert(#picker.values == 12, "standalone setup has only " .. #picker.values .. " choices")
-- Core alone knows its built-in names, its own SharedMedia names and files: every texture a preset names must be one of them.
local ART = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Presets\\"
local drawn = {}
local function CheckTexture(label, key)
    if type(key) ~= "string" or key == "" then return end
    local path = core.Media.ResolveStatusbarTextureKey(key)
    assert(path ~= "Interface\\TargetingFrame\\UI-StatusBar" or key == "Blizzard", label .. " needs a texture Core does not have: " .. key)
    if path:sub(1, #ART) == ART then
        assert(io.open(root .. "/" .. path:sub(#"Interface\\AddOns\\" + 1):gsub("\\", "/"), "rb"), label .. " misses its file: " .. path):close()
        drawn[label] = path:sub(#ART + 1)
    end
end
local function CheckTextures(name, frames)
    for scope, conf in pairs(frames) do
        for key, value in pairs(type(conf) == "table" and conf or {}) do
            local layer = type(key) == "string" and key:match("^(texLayer%d?)Texture$")
            if layer then
                if conf[layer .. "Enabled"] then CheckTexture(name .. " " .. scope .. "." .. key, core.TextureLayer.ResolveLayerTexture(conf, layer)) end
            elseif type(key) == "string" and key:find("Texture$") and key:lower():find("bar") then CheckTexture(name .. " " .. scope .. "." .. key, value) end
        end
    end
end
local expected = { "Modern Raid UI", "MSUF Blizzard", "Modern Dark", "Wayfarer", "Nexus", "Centered UI",
    "Steam Deck", "Portrait Focused Glow", "Cinematic", "Yulu Style" }
for index, name in ipairs(expected) do
    local choice = picker.values[index + 2]
    assert(choice.name == name and choice.compact:match("^MSUF3:"), "missing standalone preset " .. name)
    local frames = assert(core.Require("MSUF_TryDecodeCompactString", "setup smoke")(choice.compact)).payload
    if index == 2 or index == 4 or index == 8 or index == 9 then
        local path = frames.player.texLayerCustomTexturePath
        assert(path:find("Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Presets\\", 1, true), "missing Core artwork")
        assert(io.open(root .. "/" .. path:sub(#"Interface\\AddOns\\" + 1):gsub("\\", "/"), "rb")):close()
    end
    CheckTextures(name, frames)
    assert(frames.player.width and frames.target.width and frames.gf_party.width and not frames.suite)
    local raid = frames.gf_raid
    assert(not raid.enabled or raid.maxColumns * raid.unitsPerColumn >= 40, name .. " hides raid members")
    if index == 1 or index == 2 then
        local player, bars = frames.player, frames.bars
        assert(player.anchorFrameName == "UIParent" and frames.target.offsetX - player.offsetX > player.width)
        assert(not bars.classPowerAnchorToCooldown and bars.classPowerWidthMode == "custom")
        local left = player.offsetX - player.width / 2 + 2 + bars.classPowerOffsetX
        assert(left == -bars.classPowerWidth / 2, "class power must be centered without Suite")
        if index == 1 then
            assert(frames.general.castbarPlayerDetached and not frames.general.castbarPlayerAnchorToUtility)
        end
    end
end
for label, file in pairs({ ["player.texLayerTexture"] = "YuluFrame.tga", ["target.texLayerTexture"] = "YuluFrame.tga",
    ["pet.texLayerTexture"] = "YuluCompanion.tga", ["targettarget.texLayerTexture"] = "YuluCompanion.tga",
    ["gf_party.barTexture"] = "YuluParty.tga" }) do
    assert(drawn["Yulu Style " .. label] == file, "Yulu Style " .. label .. " draws " .. tostring(drawn["Yulu Style " .. label]))
end
Choose(picker, "Nexus")
Click()
assert(env.MSUF_ActiveProfile == "Nexus" and db.char[owner].activeProfile == "Nexus", "preset did not bind")
assert(env.MSUF_DB.player.width == 201 and env.MSUF_DB.gf_party.width == 150, "preset geometry lost")
assert(db.profiles.Default and first:IsTerminal())
-- A second launch must preserve both the original and the first copy.
picker = Picker()
assert(picker:GetValue() == "current", "configured picker did not retain the current profile")
Choose(picker, "Nexus")
Click()
assert(env.MSUF_ActiveProfile == "Nexus 2" and db.profiles.Nexus, "previous preset overwritten")
assert(core.PublicGlobals.MSUF_SwitchProfile("Default") and env.MSUF_DB.player.width == original)
assert(core.PublicGlobals.MSUF_SwitchProfile("Nexus 2"))
core.DefaultsSchema.Persist(db)
local Corpus = dofile(root .. "/tools/profile_corpus_golden.lua")
local after = Corpus.NewWorld(root, flavor, "Tester-Realm")
Corpus.Login(after, { MSUF_GlobalDB = db }, true)
assert(after.env.MSUF_ActiveProfile == "Nexus 2" and after.env.MSUF_DB.player.width == 201
    and after.env.MSUF_DB.gf_party.width == 150, "reload restored the factory frames")
-- Lazy Suite preset API: keys-only availability and single-key fetch avoid full list decode,
-- while falling back to GetSetupFramePresets on older Suites without those methods.
do
    local calls = { full = 0, keys = 0, one = 0 }
    local api = {
        version = 1,
        GetSetupFramePresets = function()
            calls.full = calls.full + 1
            return { { key = "yulu", name = "Yulu", compact = "MSUF3:full" } }
        end,
        GetSetupFramePresetKeys = function()
            calls.keys = calls.keys + 1
            return { { key = "yulu", name = "Yulu", available = true } }
        end,
        GetSetupFramePreset = function(k)
            calls.one = calls.one + 1
            if k == "yulu" then return { key = "yulu", name = "Yulu", compact = "MSUF3:one" } end
        end,
    }
    after.env.MSUFSuite = { API = api }
    local sl = after.core.SuiteLink
    local list = sl.SetupFramePresets({ keysOnly = true })
    assert(calls.keys == 1 and calls.full == 0 and list[1].available == true, "keysOnly did not use GetSetupFramePresetKeys")
    local one = sl.SetupFramePresets({ key = "yulu" })
    assert(calls.one == 1 and calls.full == 0 and one[1] and one[1].compact == "MSUF3:one", "single key did not use GetSetupFramePreset")
    api.GetSetupFramePresetKeys, api.GetSetupFramePreset = nil, nil
    local fallbackKeys = sl.SetupFramePresets({ keysOnly = true })
    local fallbackOne = sl.SetupFramePresets({ key = "yulu" })
    assert(calls.full == 2 and fallbackKeys[1].compact == "MSUF3:full" and fallbackOne[1].compact == "MSUF3:full",
        "older Suite fallback did not use GetSetupFramePresets")
end
print("PASS first-run frame choice, handoff and standalone persistence (" .. flavor .. ")")
