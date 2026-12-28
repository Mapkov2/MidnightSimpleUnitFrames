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
-- Check both ends of the anchor as well as its offsets in units of screen height.
local function Place(world, unit, attached)
    local point, parent, relative, x, y = world.env["MSUF_" .. unit]:GetPoint(1)
    if attached and unit == "targettarget" then
        assert(point == "TOPRIGHT" and parent == world.env.MSUF_target and relative == "BOTTOMRIGHT", "lost target anchor")
    elseif attached and unit == "pet" then
        assert(point == "TOPLEFT" and parent == world.env.MSUF_player and relative == "BOTTOMLEFT", "lost player anchor")
    else
        assert(point == "CENTER" and parent == world.env.UIParent and relative == "CENTER", unit .. " lost its screen anchor")
    end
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

for _, attached in ipairs({ true, false }) do -- Profiles > Variants for your display > Record a variant for this display
    local world, db, core = Open(1920, 1080, FULL_HD)
    -- The corpus normally models no child centers. Supply the two laid-out parents for the factory attachments.
    local function Center(frame)
        local _, _, _, x, y = frame:GetPoint(1)
        return world.env.UIParent:GetWidth() / 2 + x, world.env.UIParent:GetHeight() / 2 + y
    end
    world.env.MSUF_player.GetCenter, world.env.MSUF_target.GetCenter = Center, Center
    for _, key in ipairs({ "targettarget", "pet" }) do
        if not attached then
            local conf = db[key]
            conf.anchorFrameName, conf.anchorToUnitframe = nil, "FREE"
            conf.point, conf.relativePoint = "CENTER", "CENTER"
            conf.offsetX, conf.offsetY = key == "pet" and -201 or 201, -321
        end
        core.UF.Config.RefreshUnit(key)
        core.UF.Factory.Apply(key)
    end
    world.Settle()
    local places = {}
    for _, unit in ipairs(UNITS) do places[unit] = Place(world, unit, attached) end
    for _, key in ipairs(GROUPS) do places[key] = Stored(world, db[key]) end
    local function Unmoved(stage)
        for _, unit in ipairs(UNITS) do Same(Place(world, unit, attached), places[unit], stage .. ", " .. unit) end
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
