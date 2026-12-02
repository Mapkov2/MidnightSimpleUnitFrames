-- Partial worlds load the same early font owner as the TOCs, without copying policy.
local Fixture = {}
function Fixture.LoadFonts(root, ns, original, env)
    if ns.Fonts and ns.Fonts.ResolveKeyPath then return end
    original, env = original or loadfile, env or _G
    local castbars, groups, units = ns.Castbars, ns.GF, ns.UF
    local export = ns.ExportPublic
    local function Load(path)
        local chunk = assert(original(root .. "/MidnightSimpleUnitFrames/" .. path))
        setfenv(chunk, env)
        chunk("MidnightSimpleUnitFrames", ns)
    end
    Load("Kernel/MSUF_Bootstrap.lua")
    Load("Kernel/MSUF_Require.lua")
    -- Library readiness listeners need event-capable frames even in strict
    -- castbar-only worlds whose render widgets intentionally have no events.
    local createFrame = env.CreateFrame
    local stubs = assert(original(root .. "/.github/scripts/msuf_test_stubs.lua"))()
    local widgets = stubs.New({ timer = "queue" })
    env.CreateFrame = function(...) return widgets:CreateFrame(...) end
    Load("Kernel/MSUF_Libs.lua")
    env.CreateFrame = createFrame
    Load("Runtime/MSUF_Fonts.lua")
    -- Bootstrap's empty containers do not stand in for unloaded domain owners.
    ns.Castbars, ns.GF, ns.UF = castbars, groups, units
    ns.ExportPublic = export
end
function Fixture.CheckRegistrations(root)
    local lib, media, listeners, queued, calls = {}, {}, {}, {}, {}
    local env = setmetatable({ MSUF_DB = {} }, { __index = _G })
    env._G = env
    local ns = { PublicGlobals = {}, Castbars = { Core = {} }, Client = { Family = "Mainline" } }
    ns.ExportPublic = function(name, value) ns.PublicGlobals[name] = value end
    ns.Optional = function(name) return ns.PublicGlobals[name] end
    env.LibStub = function() return lib end
    function lib:HashTable(kind) return media[kind] end
    function lib:Fetch(kind, key) return media[kind] and media[kind][key] end
    function lib:Register(kind, key, path)
        media[kind] = media[kind] or {}
        media[kind][key] = path
        for _, fn in ipairs(listeners) do fn("LibSharedMedia_Registered", kind, key) end
    end
    lib.RegisterCallback = function(_, _, callback) listeners[#listeners + 1] = callback end
    ns.PublicGlobals.MSUF_ScheduleOnce = function(key, callback) queued[key] = callback end
    ns.PublicGlobals.MSUF_NormalizeFontKey = function(key) return key == "Alias font" and "Named font" or key end
    local combat, regen = false
    env.InCombatLockdown = function() return combat end
    env.CreateFrame = function() return { SetScript = function(_, _, callback) regen = callback end,
        RegisterEvent = function() end, UnregisterEvent = function() end } end
    local function Count(kind)
        return function() calls[kind] = (calls[kind] or 0) + 1 end
    end
    ns.PublicGlobals.MSUF_UpdateAllBarTextures_Immediate = Count("bars")
    ns.PublicGlobals.MSUF_RefreshStatusIconPacks = Count("icons")
    ns.PublicGlobals.MSUF_RequestFontRecovery = Count("fonts")
    ns.GF = { RefreshVisuals = Count("groups") }
    local chunk = assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/MSUF_Libs.lua"))
    setfenv(chunk, env)("MidnightSimpleUnitFrames", ns)
    local function Flush()
        local callback = queued.LSM_MEDIA_REFRESH
        queued.LSM_MEDIA_REFRESH = nil
        if callback then callback() end
    end
    env.MSUF_DB = { general = { barTexture = "Blizzard", fontKey = "Default" },
        gf_party = { barTexture = "Late party texture" }, nameplates = { fontKey = "Alias font" } }
    for i = 1, 24 do lib:Register("statusbar", "Pack texture " .. i, "Interface/Pack/" .. i) end
    lib:Register("background", "Pack background", "Interface/Pack/Background")
    lib:Register("font", "Unselected font", "Interface/Pack/Unselected.ttf")
    Flush()
    assert(not next(calls), "unselected startup media repainted Core bars, fonts or icon groups")
    lib:Register("statusbar", "Late party texture", "Interface/Pack/First")
    lib:Register("statusbar", "Late party texture", "Interface/Pack/Replacement")
    lib:Register("font", "Named font", "Interface/Pack/Named.ttf")
    Flush()
    assert(calls.bars == 1 and calls.fonts == 1 and calls.groups == 1 and not calls.icons,
        "late scoped texture or alternate font failed to apply once")
    env.MSUF_DB.nameplates.fontKey = "interface/pack/file.ttf"
    combat = true
    lib:Register("statusbar", "Late party texture", "Interface/Pack/Third")
    lib:Register("font", "File font", "Interface/Pack/File.ttf")
    lib:Register("background", "MSUF:StatusIcon:Example:leader", "Interface/Pack/Leader")
    assert(calls.bars == 1 and calls.fonts == 1 and not calls.icons, "new media applied during combat")
    combat = false
    assert(regen)()
    assert(calls.bars == 2 and calls.fonts == 2 and calls.icons == 1 and calls.groups == 2,
        "real media or icon-pack replacement failed after combat")
end
return Fixture
