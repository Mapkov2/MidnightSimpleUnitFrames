-- A frame's place belongs to the screen height it was measured at. Recording a display variant must not move a frame.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Corpus = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()

-- UIParent is 768 / UI scale units high on every screen (Blizzard_SharedXML/PixelUtil.lua).
local function Open(width, height, scale)
    local screen, world = { width = width, height = height, scale = scale }, nil
    world = Corpus.NewWorld(root, flavor, "Tester-Realm", function(new)
        local env, parent = new.env, new.env.UIParent
        parent.GetEffectiveScale = function() return screen.scale end
        parent.GetScale = parent.GetEffectiveScale
        parent.SetScale = function(_, value) screen.scale = value end
        parent.GetHeight = function() return 768 / screen.scale end
        parent.GetWidth = function() return 768 / screen.scale * screen.width / screen.height end
        env.GetPhysicalScreenSize = function() return screen.width, screen.height end
    end)
    Corpus.Login(world, {})
    function world.Settle() for _ = 1, 6 do world.widgets:RunTimers(20) end end
    function world.Screen(newWidth, newHeight, newScale)
        screen.width, screen.height, screen.scale = newWidth, newHeight, newScale
        world:FireEvent("DISPLAY_SIZE_CHANGED")
        world:FireEvent("UI_SCALE_CHANGED")
        world.Settle()
    end
    world.Settle()
    return world, world.env.MSUF_DB, world.core
end
local FULL_HD = 768 / 1080
-- Where the spawned frame stands, in parts of the screen height from the middle of the screen.
local function Place(world, unit)
    local point, _, _, x, y = world.env["MSUF_" .. unit]:GetPoint(1)
    assert(point == "CENTER", unit .. " does not stand on the middle of the screen")
    local height = world.env.UIParent:GetHeight()
    return { x / height, y / height }
end
-- The place a settings table stores: its offsets in units of the height they belong to.
local function Stored(world, conf)
    local height = conf.screenPositionMode == "relativeHeight" and conf.screenPositionHeight or world.env.UIParent:GetHeight()
    return { conf.offsetX / height, conf.offsetY / height }
end
local function Same(actual, expected, message)
    assert(math.abs(actual[1] - expected[1]) < .002 and math.abs(actual[2] - expected[2]) < .002,
        ("%s: %s: stands at %.3f / %.3f of the screen height, expected %.3f / %.3f")
            :format(flavor, message, actual[1], actual[2], expected[1], expected[2]))
end
local function Healthy(world)
    local errors = Corpus.UnexpectedErrors({ world = world, flavor = flavor }, {})
    assert(#errors == 0, table.concat(errors, "; "))
end
local UNITS, GROUPS = { "player", "target", "targettarget", "pet" }, { "gf_party", "gf_raid", "gf_mythicraid" }

do -- Profiles > Variants for your display > Record a variant for this display
    local world, db, core = Open(1920, 1080, FULL_HD)
    local places = {}
    for _, unit in ipairs(UNITS) do places[unit] = Place(world, unit) end
    for _, key in ipairs(GROUPS) do places[key] = Stored(world, db[key]) end
    local function Unmoved(stage)
        for _, unit in ipairs(UNITS) do Same(Place(world, unit), places[unit], stage .. ", " .. unit) end
        for _, key in ipairs(GROUPS) do Same(Stored(world, db[key]), places[key], stage .. ", " .. key) end
    end
    assert(core.ProfileWorkbench.BeginDisplayLayout("Desk"))
    world.Settle()
    Unmoved("the recording started")
    assert(core.ProfileVariants.SaveRecording())
    world.Settle()
    Unmoved("the recording was saved without a change")
    for _, field in ipairs(db.profileVariants.entries[1].patch) do
        assert(not field.path[2]:find("^offset"), "a recording without a change stored a place for " .. field.path[1])
    end
    Healthy(world)
end

print("PASS a frame keeps its place on a changed screen " .. flavor)
