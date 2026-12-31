-- Every composed owner rejects a missing dependency before publishing its stages.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local Open = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().Open
local captured = {}
local contracts = {
    UnitLayout = { "Stage", "Shared" },
    UnitPresentation = { "Stage", "Shared" },
    Auras = { "Runtime", "Scene" },
    GroupPlan = { "Runtime", "Scene" },
    GroupPresentation = { "Runtime", "Layout", "Layers" },
}
local fields = {
    UnitLayout = { Stage = "", Shared = "AnimatedPreviewData PreviewLayerWanted RefillTable BodyAliases StatusRegions Empty" },
    UnitPresentation = { Stage = "", Shared = "PreviewLayerWanted ClassPowerWidth" },
    Auras = { Runtime = "Core Menu Wipe Max", Scene = "Stage" },
    GroupPlan = { Runtime = "Exports Wipe",
        Scene = "AuraLanes BuildAuraLanes BuildSpells StatusAvailable AuraAvailable AuraTextAvailable SampleLayerSections" },
    GroupPresentation = { Runtime = "Menu", Layout = "SetFrameLevel TextHandleKeys TextSlotHandleKeys AuraLanes",
        Layers = "IsOn Alpha" },
}
local function Watch(owner, key, name)
    local factory = assert(owner[key], "missing owner " .. name)
    owner[key] = function(...)
        assert(not captured[name], "owner rebound during menu boot: " .. name)
        captured[name] = { factory = factory, args = { ... }, count = select("#", ...) }
        return factory(...)
    end
end
local mw = Open(root, arg[2] or "Mainline", { open = false, beforeCore = function(world)
    world.env.GetMirrorTimerInfo = function() return "UNKNOWN" end
    world.env.GetMirrorTimerProgress = function() return 0 end
    local load = world.LoadFile
    function world:LoadFile(path, addon, ns)
        if path:match("MSUF_Menu2_UnitPreview_Render.lua$") then
            Watch(ns.UFPreviewLayout, "Install", "UnitLayout")
            Watch(ns.UFPreviewPresentation, "Install", "UnitPresentation")
        elseif path:match("MSUF_Menu2_GroupPreview_Render.lua$") then
            local factories = ns.MSUF2.GroupRenderFactories
            Watch(factories, "Auras", "Auras")
            Watch(factories, "Plan", "GroupPlan")
            Watch(factories, "Presentation", "GroupPresentation")
        end
        return load(self, path, addon, ns)
    end
end })
-- The Colors strip requests the regular and full samples by value. Rune paint reads each cooldown.
do
    local preview, spec = mw.M.ClassPowerPreview, assert(mw.M.ClassPowerPreviewSpecs.deathknight_runes)
    local sample = {}
    local function CheckRunes(value, elapsed, animated, full)
        preview.SceneValues(sample, spec, value, elapsed, animated)
        assert(sample.maximum == 6 and sample.count == (full and 6 or 3), "wrong ready count for rune preview")
        for i = 1, 6 do
            local rune = sample.runes[i]
            local ready = full or i % 2 == 1
            assert(rune.ready == ready and (rune.start == 0) == ready and rune.duration == spec.runeDuration,
                "wrong preview cooldown for rune " .. i)
        end
    end
    CheckRunes(spec.value, nil, false, false)
    local runes = sample.runes
    CheckRunes(spec.segments, nil, false, true)
    -- At the wave peak the independent cooldowns still own the animated sample.
    CheckRunes(spec.segments, 2.6, true, false)
    CheckRunes(spec.segments, nil, false, true)
    CheckRunes(nil, nil, nil, false)
    assert(sample.runes == runes, "rune preview replaced its cooldown buffer")
end
local checks = 0
-- The plan owns status availability. Presentation consumes the resulting layers.
assert(type(captured.GroupPlan.args[2].StatusAvailable) == "function"
    and captured.GroupPresentation.args[3].StatusAvailable == nil, "status availability escaped the group plan")
checks = checks + 1
for name, domains in pairs(contracts) do
    local record = assert(captured[name], "owner was not composed: " .. name)
    assert(record.count == #domains, "unexpected owner arity: " .. name)
    for index, domainName in ipairs(domains) do
        local domain, prefix = record.args[index], name .. "." .. domainName
        for _, invalid in ipairs({ false, "missing" }) do
            if invalid == "missing" then record.args[index] = nil else record.args[index] = false end
            local ok, why = pcall(record.factory, unpack(record.args, 1, record.count))
            record.args[index] = domain
            assert(not ok and tostring(why):find(prefix .. " interface is required", 1, true), prefix .. " was not required")
            checks = checks + 1
        end
        local required = {}
        for key in fields[name][domainName]:gmatch("%S+") do
            required[key] = true
            local value = assert(domain[key], prefix .. "." .. key .. " was not supplied")
            domain[key] = nil
            local ok, why = pcall(record.factory, unpack(record.args, 1, record.count))
            domain[key] = value
            assert(not ok and tostring(why):find(prefix .. "." .. key .. " is required", 1, true), prefix .. "." .. key)
            checks = checks + 1
        end
        -- Stage is an output table filled by its owner, not a dependency bag.
        if domainName ~= "Stage" then
            for key in pairs(domain) do assert(required[key], prefix .. "." .. key .. " lacks a dependency test") end
        end
    end
end
local selection = mw.core.UFPreviewSelection
for key in ("SelectHandle RefreshVisuals ReadOffsets WriteOffsets NudgeSelected StatusRefresh EnsureGear"):gmatch("%S+") do
    local value = assert(selection[key])
    selection[key] = nil
    local chunk = assert(loadfile(root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/Preview/MSUF_Menu2_UnitPreview_Input.lua"))
    setfenv(chunk, mw.env)
    local ok, why = pcall(chunk, "Options", mw.core)
    selection[key] = value
    assert(not ok and tostring(why):find("UnitInput.Selection." .. key .. " is required", 1, true), "input dependency " .. key)
    checks = checks + 1
end
-- Native assembly passes separate required domains to the two consumers.
local groupOwners = {
    { name = "GroupHandles", api = mw.M.GroupPreviewHandles, depsAt = 2,
      domains = {
        Config = "Round ResolveAnchor PointOffset HandleOffset CurrentStatusSpec CurrentSpellConfig StatusLabel OffsetToConfig",
        Selection = "HandleText HandleOffsets RefreshHandleSelection Helpers OpenGFSection",
        Interaction = "StartPan StopPan ZoomWheel",
      } },
    { name = "GroupRender", api = mw.M.GroupPreviewRender, depsAt = 3,
      domains = {
        Config = "GF_PREVIEW_ROLE_DEFAULT StatusSpecs ScaleValue ConfigToOffset CompiledSpec CompiledAuraLane RuntimeStatusConfig "
            .. "CurrentStatusSpec StatusSpecEnabled StatusSpecInMode StatusSpecIsText StatusText CurrentSpellInfo "
            .. "PreviewAllSpecSpellIcons CurrentSpellConfig CurrentSpellPlaced CurrentSpellTexture CurrentSpellColor MockSpellTexture "
            .. "Round ClampLayer ClassColor AuraGrowth Int",
        Selection = "RefreshHandleSelection Helpers",
        Interaction = "ResolveDefaultZoomLock UpdateZoomControls ClampZoom",
        Handles = "statusHandles SelectHandle NudgeHandlePosition",
      } },
}
for _, owner in ipairs(groupOwners) do
    owner.factory = owner.api.Install
    owner.api.Install = function(...)
        owner.args = { ... }
        return owner.factory(...)
    end
end
local box = mw.M.GroupPreview.CreateNative(mw.env.UIParent, { width = 760, key = "gf_layout" })
for _, owner in ipairs(groupOwners) do
    owner.api.Install = owner.factory
    local args = assert(owner.args, owner.name .. " was not composed")
    local deps = args[owner.depsAt]
    for domainName, words in pairs(owner.domains) do
        local domain = assert(deps[domainName])
        local prefix = owner.name .. "." .. domainName
        deps[domainName] = nil
        local ok, why = pcall(owner.factory, unpack(args))
        deps[domainName] = domain
        assert(not ok and tostring(why):find(prefix .. " interface is required", 1, true), prefix)
        checks = checks + 1
        for key in words:gmatch("%S+") do
            local value = assert(domain[key], prefix .. "." .. key)
            domain[key] = nil
            ok, why = pcall(owner.factory, unpack(args))
            domain[key] = value
            assert(not ok and tostring(why):find(prefix .. "." .. key .. " is required", 1, true), prefix .. "." .. key)
            checks = checks + 1
        end
    end
end
box:Hide()

-- Both nudge routes move the saved timer point by a delta, including on imported profiles.
do
    local core, env = mw.core, mw.env
    local bars, preview = core.TimerBars, core.UFPreview
    -- An unmodified arrow press with no edit box focused.
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.IsControlKeyDown = function() return false end
    env.IsShiftKeyDown = env.IsControlKeyDown
    -- Bind the active profile before seeding offsets in this unopened menu.
    local profile = mw.M.EnsureDB()
    assert(bars.IsAvailable("breath") and bars.Set("breath", "x", 10) and bars.Set("breath", "y", 200))
    local cfg = core.Castbars.Config.Source(false).general.castbarTimers.breath
    local function At(x, y)
        return core.Castbars.Config.Source(false) == profile and profile.general.castbarTimers.breath == cfg
            and cfg.x == x and cfg.y == y
    end
    local parent = env.CreateFrame("Frame", nil, env.UIParent)
    parent:SetSize(900, 400)
    local panel = env.CreateFrame("Frame", nil, env.UIParent)
    panel._msufGetCurrentKey = function() return "player" end
    local player = preview._BuildPreview(parent, panel, 900, 400)
    player:Show()
    player.canvas:SetSize(400, 200)
    mw.M.TimerBarPreview.Show(player, "breath")
    local bar = assert(player.handleTimer_breath_bar, "missing Breath preview handle")
    assert(bar._msuf2CommandAction.set())
    assert(At(10, 200), "Breath preview lost the initial timer position")
    assert(core.UFPreviewInput.ArrowKeyDown(bar, "LEFT"))
    assert(At(9, 200), "integer timer nudge changed")
    assert(bars.Set("breath", "x", 10.25) and bars.Set("breath", "y", 200.375))
    assert(At(10.25, 200.375), "fractional timer position was not saved")
    assert(core.UFPreviewInput.ArrowKeyDown(bar, "RIGHT"))
    assert(At(11.25, 200.375), "RIGHT lost fractional timer offsets")
    assert(selection.NudgeSelectedDelta(player, 0, -1))
    assert(At(11.25, 199.375), "vertical timer nudge lost fractional offsets")
    assert(selection.WriteOffsets(bar, 10.25, 200.375, "UNIT_PREVIEW_DRAG"))
    assert(At(10, 200), "timer drag no longer snaps")
    player:Hide()
end
print("PASS preview owner contracts: " .. checks .. " required domain/field cases")
