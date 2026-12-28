-- A frame's place belongs to the screen height it was measured at. Recording a display variant must not move a frame,
-- and the variant is active on the screen it was recorded for.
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
local FULL_HD, SMALLER_UI = 768 / 1080, 0.64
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

do -- A shared profile passed on before a party or raid was shown on this screen: its groups still count in the author's height.
    local world, db, core = Open(1920, 1080, SMALLER_UI)
    local P, place = core.PublicGlobals, { -560 / 1200, 180 / 1200 }
    for _, key in ipairs(GROUPS) do
        db[key].anchorToFrame, db[key].offsetX, db[key].offsetY = "UIParent", -560, 180
        db[key].screenPositionMode, db[key].screenPositionHeight = nil, nil
    end
    local text = assert(P.MSUF_ExportSelectionToString("all"))
    world.Screen(1920, 1080, FULL_HD)
    for _, name in ipairs({ "Shared", "Passed on" }) do
        assert(P.MSUF_ImportIntoNewProfile(name, text))
        world.Settle()
        for _, key in ipairs(GROUPS) do Same(Stored(world, world.env.MSUF_DB[key]), place, name .. ", " .. key) end
        text = assert(P.MSUF_ExportSelectionToString("all"))
    end
    -- An upgraded profile follows the screen but has no usable height yet: its offsets count in the current one.
    for name, height in pairs({ Upgraded = false, Broken = 0 }) do
        for _, key in ipairs(GROUPS) do world.env.MSUF_DB[key].screenPositionHeight = height or nil end
        assert(P.MSUF_ImportIntoNewProfile(name, assert(P.MSUF_ExportSelectionToString("all"))))
        for _, key in ipairs(GROUPS) do
            assert(world.env.MSUF_DB[key].screenPositionHeight == 1080, flavor .. ": " .. name .. " copy has no height, " .. key)
        end
    end
    Healthy(world)
end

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

do -- A display variant belongs to the screen it was recorded on, and its width bounds are the screen's width in pixels.
    local world, db, core = Open(1920, 1080, FULL_HD)
    local own = db.target.width
    local function Width(expected, message)
        local width = world.env.MSUF_target:GetWidth()
        assert(math.abs(width - expected) < .01, ("%s: %s: Target is %.1f wide, expected %.1f"):format(flavor, message, width, expected))
    end
    local function Record(name, width)
        assert(core.ProfileWorkbench.BeginDisplayLayout(name))
        db.target.width = width
        assert(core.ProfileVariants.SaveRecording())
        world.Settle()
        Width(width, name .. " recorded")
    end
    Record("Laptop", own + 11)
    world.Screen(1921, 1080, SMALLER_UI)
    Width(own, "the adjacent pixel width should not match")
    world.Screen(2560, 1440, 768 / 1440)
    Width(own, "the laptop's variant on a larger screen of the same shape")
    Record("Desk", own + 22)
    world.Screen(1920, 1080, SMALLER_UI)
    Width(own + 11, "back on the laptop at another UI scale")
    assert(core.ProfileWorkbench.DisplayRule("Desk", 2560, 0, 32000, 8))
    world.Screen(3440, 1440, 768 / 1440)
    Width(own + 22, "a minimum display width of 2560 on a screen 3440 pixels wide")
    -- Older recordings hold the width of a screen 768 units high.
    db.profileVariants.entries[1].conditions.display = { minWidth = 1365, maxWidth = 1365, minAspect = 1.768, maxAspect = 1.788 }
    world.Screen(1920, 1080, FULL_HD)
    Width(own + 11, "an older recording on its screen")
    world.Screen(1920, 1200, .64)
    Width(own, "an older recording on a screen of another shape")
    -- A screen 768 pixels high is as wide as those numbers say.
    world.Screen(1366, 768, .8)
    Record("Small", own + 33)
    world.Screen(1920, 1080, SMALLER_UI)
    Width(own + 11, "the small laptop's variant on a larger screen of the same shape")
    world.Screen(1366, 768, .7)
    Width(own + 33, "back on the small laptop")
    Healthy(world)
end

print("PASS a frame keeps its place on a changed screen " .. flavor)
