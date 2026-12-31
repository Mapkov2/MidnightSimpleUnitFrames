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
-- The factory also has unit-relative frames (pet and target of target).
local function Place(world, unit)
    local point, parent, relative, x, y = world.env["MSUF_" .. unit]:GetPoint(1)
    local height = world.env.UIParent:GetHeight()
    return { x / height, y / height, point, parent, relative }
end
-- The place a settings table stores: its offsets in units of the height they belong to.
local function Stored(world, conf)
    local height = conf.screenPositionMode == "relativeHeight" and conf.screenPositionHeight or world.env.UIParent:GetHeight()
    return { conf.offsetX / height, conf.offsetY / height }
end
local function Same(actual, expected, message)
    assert(actual[3] == expected[3] and actual[4] == expected[4] and actual[5] == expected[5], message .. ": anchor changed")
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

do -- Export on a wide screen, then import into a fresh client at another UI scale.
    local world, db, core = Open(3440, 1440, 768 / 1440)
    db.general.globalUiScalePreset, db.general.UIScale.Enabled, db.general.msufUiScale = "pixel", true, 1
    for unit, x in pairs({ player = -140, target = 140, focus = -1450 }) do
        local c = db[unit]
        c.width, c.height, c.offsetX, c.offsetY = 240, 40, x, 160
        c.anchorFrameName, c.anchorToUnitframe, c.point, c.relativePoint = "UIParent", nil, "CENTER", "CENTER"
        c.screenPositionMode, c.screenPositionHeight = nil, nil
    end
    local original = assert(core.PublicGlobals.MSUF_ExportSelectionToString("all"))
    local function Import(width, height, text)
        local w, _, k = Open(width, height, 768 / height)
        assert(k.PublicGlobals.MSUF_ImportIntoNewProfile("Display", text))
        w.Settle()
        local function Center(unit)
            local f = w.env["MSUF_" .. unit]
            local point, parent, relative, x = f:GetPoint(1)
            assert(point == "CENTER" and parent == w.env.UIParent and relative == point)
            assert(f:GetWidth() == 240 and f:GetHeight() == 40, "the saved frame size changed")
            return x
        end
        local left, right, focus = Center("player"), Center("target"), Center("focus")
        assert(right - left > 240, "the player and target overlap on the destination display")
        assert(focus - 120 >= -width / 2 - 1, "the original wide screen's focus frame is off screen")
        if width == 3440 then
            assert(math.abs(left + 140) < 1 and math.abs(right - 140) < 1 and math.abs(focus + 1450) < 1,
                "re-exporting the smaller layout changed the original positions")
            -- Repeated aspect and UI-scale changes may not compound the conversion.
            w.env.MSUF_DB.general.UIScale.Enabled = false
            w.env.MSUF_DB.general.globalUiScalePreset = "auto"
            for _, display in ipairs({ { 1920, 1080, 1 }, { 1280, 1024, .8 }, { 3840, 2160, 768 / 2160 } }) do
                w.Screen(unpack(display))
                local view = w.env.UIParent:GetWidth()
                assert(Center("target") - Center("player") > 240 and Center("focus") - 120 >= -view / 2 - 1,
                    "the live screen change moved a frame outside its available space")
            end
            w.Screen(width, height, 768 / height)
            assert(math.abs(Center("focus") - focus) < 1 and math.abs(Center("player") - left) < 1,
                "repeated screen changes drifted")
        end
        Healthy(w)
        return assert(k.PublicGlobals.MSUF_ExportSelectionToString("all"))
    end
    local smaller = Import(1920, 1080, original)
    Import(2560, 1440, original)
    Import(3440, 1440, smaller)
end

do -- Hidden frames can be reset or moved before their first compile on the receiving display.
    local world, db, core = Open(1920, 1080, FULL_HD)
    local ui, cfg = world.env.UIParent, core.UF.Config
    local conf = { screenPositionMode = "relativeHeight", screenPositionHeight = 1440, screenPositionWidth = 3440,
        offsetX = 140, offsetY = 160 }
    -- A height-only import can still tell whether a fixed-width frame crossed
    -- the center. Keep its original gap on the correct side at a smaller scale.
    local legacy = { screenPositionMode = "relativeHeight", screenPositionHeight = 1440, width = 240, offsetX = -140 }
    cfg.AdaptScreenPosition(legacy, "UIParent", nil, 1)
    assert(legacy.offsetX < -120 and legacy.offsetX > -140, "a height-only pair now overlaps")
    local width = ui.GetWidth
    ui.GetWidth = function() return 0 end
    cfg.AdaptScreenPosition(conf, "UIParent", nil, 1)
    ui.GetWidth = width
    assert(conf.offsetX == 140 and conf.screenPositionWidth == 3440 and conf.screenPositionHeight == 1440,
        "an unsettled display consumed the reference")
    cfg.AdaptScreenPosition(conf, "UIParent", nil, 1, { width = 240, height = 40 })
    assert(conf.offsetX > 120 and conf.offsetX < 140, "a frame using its default width crossed the center")

    local drag = { bar = world.env.MSUF_player, anchor = ui, point = "CENTER", relativePoint = "CENTER", conf = conf,
        unitCenterDX = 0, unitCenterDY = 0, unitBiasX = 0, unitBiasY = 0, unitStartX = 0, unitStartY = 0,
        unitBaseX = 0, unitBaseY = 0, unitAnchorPX = 0, unitAnchorPY = 0 }
    conf.screenPositionWidth, conf.screenPositionHeight = 3440, 1440
    assert(core.EditModeKinds.unit.move(drag, 740, 330, FULL_HD, "commit", FULL_HD))
    local x, y = conf.offsetX, conf.offsetY
    cfg.AdaptScreenPosition(conf, "UIParent", nil, 1)
    assert(x == conf.offsetX and y == conf.offsetY and conf.screenPositionWidth == 1920, "dragged position moved on compile")

    local raid = db.gf_raid
    raid.screenPositionMode, raid.screenPositionWidth, raid.screenPositionHeight = "relativeHeight", 3440, 1440
    raid.tier10Position, raid.tier20Position, raid.tier25Position, raid.tier40Position = false, false, false, false
    local place = core.PublicGlobals.MSUF_ResetFramePlace("gf_raid", {})
    assert(core.PublicGlobals.MSUF_GF_EM2_ResetPosition("raid"))
    assert(raid.screenPositionWidth == place.screenPositionWidth and raid.offsetX == place.offsetX,
        "group reset retained the source viewport")
    Healthy(world)
end

do -- A Core-only snapshot never serializes the optional provider's own settings.
    local world, _, core = Open(1920, 1080, FULL_HD)
    core.ProfileFields.RegisterExternal("suiteModules", {
        Resolve = function() return {} end,
        Snapshot = function() return nil, false end,
    })
    local P = core.PublicGlobals
    assert(P.MSUF_ExportSelectionToString("all"), "a failing external provider blocked Core-only export")
    assert(P.MSUF_ExportExternal(world.env.MSUF_ActiveProfile), "a failing external provider blocked the named Core export")
end

print("PASS a frame keeps its place on a changed screen " .. flavor)
