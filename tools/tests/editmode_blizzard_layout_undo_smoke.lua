-- A Blizzard preset is read-only, so its elements have no state at Edit Mode entry. The layout made
-- inside the session gives them one: Undo and Cancel All must return to it. The player can also switch
-- layouts while the session is open: no step may write one layout's state into another.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local PRESETS, MINIMAP, MICRO_MENU, KEY = 3, 2, 13, "external:msuf.blizzard:minimap"
local function Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, child in pairs(value) do copy[key] = Copy(child) end
    return copy
end
-- Without x and y the minimap stands where Blizzard's presets put it.
local function Systems(x, y)
    return { { system = MINIMAP, settings = { { setting = 2, value = 5 } }, isInDefaultPosition = not x,
        anchorInfo = { point = "TOPRIGHT", relativeTo = "UIParent", relativePoint = "TOPRIGHT",
            offsetX = x or 0, offsetY = y or 0 } } }
end
local function Layout(name, x, y) return { layoutName = name, layoutType = 1, systems = Systems(x, y) } end

-- Edit Mode open on the active layout of this server.
local function Open(active, ...)
    local world = World.New(root, flavor)
    local env, core = world.env, world.core
    local server = { activeLayout = active, layouts = { ... } }
    local function Changed() world:FireEvent("EDIT_MODE_LAYOUTS_UPDATED", Copy(server)) end
    env.Enum = setmetatable({ EditModeSystem = { Minimap = MINIMAP, MicroMenu = MICRO_MENU },
        EditModeMinimapSetting = { HeaderUnderneath = 0, RotateMinimap = 1, Size = 2 },
        EditModePresetLayoutsMeta = { NumValues = PRESETS }, EditModeLayoutType = { Preset = 0, Account = 1, Character = 2 },
    }, { __index = env.Enum })
    -- The client answers both writes with a synchronous event.
    env.C_EditMode = {
        IsValidLayoutName = function(name) return name == "MSUF" end,
        GetLayouts = function() return Copy(server) end,
        SaveLayouts = function(info)
            server.layouts = Copy(info.layouts)
            Changed()
        end,
        SetActiveLayout = function(index)
            server.activeLayout = index
            Changed()
        end,
    }
    env.EditModePresetLayoutManager = { GetCopyOfPresetLayouts = function()
        return { { systems = Systems() }, { systems = Systems() }, { systems = Systems() } }
    end }
    env.EditModeManagerFrame, env.MicroMenuContainer, env.TotemFrame, env.MAX_BOSS_FRAMES = false, false, false, 5
    local minimap = env.CreateFrame("Frame", "MinimapCluster", env.UIParent)
    minimap:SetSize(200, 200)
    env.MinimapCluster = minimap
    world:Boot()
    local failure = world:FirstFailure()
    assert(not failure, failure and failure.message)
    core.PublicGlobals.MSUF_InitProfiles()
    assert(core.PublicGlobals.MSUF_BlizzardEditMode_SetEnabled(true) ~= false)
    local em, session = core.EditModeController, { env = env, server = server, minimap = minimap, warnings = 0, core = core }
    session.em, session.external = em, em.ExternalElements
    assert(session.external.GetRecord(KEY), "the Blizzard adapter did not register the minimap")
    core.Chat = function() session.warnings = session.warnings + 1 end
    function session.Anchor(name)
        for i, layout in ipairs(server.layouts) do
            if layout.layoutName == name or not name and i == server.activeLayout - PRESETS then
                return layout.systems[1].anchorInfo.offsetX .. "/" .. layout.systems[1].anchorInfo.offsetY
            end
        end
    end
    -- A choice in Blizzard's own Edit Mode. A silent one (a specialization change) sends no event.
    function session.Switch(name, silent)
        for i, layout in ipairs(server.layouts) do
            if layout.layoutName == name then server.activeLayout = PRESETS + i end
        end
        if not silent then Changed() end
        world.widgets:RunTimers()
    end
    function session.Start()
        assert(em.State.Enter("player") ~= false)
        world.widgets:RunTimers()
        return session
    end
    return session
end

for _, start in ipairs({ "preset", "existing", "editable" }) do
    local s = Open(start == "editable" and PRESETS + 1 or 1, start ~= "preset" and Layout("MSUF") or nil)
    local em, external, server, Anchor, other = s.em, s.external, s.server, s.Anchor, { x = 0, y = 0 }
    assert(s.core.EditModeAPI.RegisterElement("LayoutTest", { id = "other", label = "Other",
        getFrame = function() return s.minimap end,
        captureState = function() return { x = other.x, y = other.y, blizzardLayout = { custom = true } } end,
        restoreState = function(saved) other = { x = saved.x, y = saved.y } return true end,
        movePosition = function(request) other.x = request.state.x + request.deltaX return true end }))
    s.Start()
    assert(external.Nudge("external:layouttest:other", 5, 0) and other.x == 5)
    assert(s.core.PublicGlobals.MSUF_BlizzardEditMode_EnsureLayout())
    assert(server.activeLayout == PRESETS + 1 and #server.layouts == 1, start .. ": layout not active")
    assert(external.Nudge(KEY, -17, -9) and Anchor() == "-17/-9", start .. ": the move was not saved")
    em.Undo.DoUndo()
    assert(Anchor() == "0/0", start .. ": Undo left the minimap at " .. Anchor())
    assert(other.x == 5, start .. ": the new layout swallowed an earlier edit")
    em.Undo.DoUndo()
    assert(other.x == 0, start .. ": the edit made before the layout lost its Undo")
    assert(external.Nudge(KEY, -4, -1) and Anchor() == "-4/-1")
    em.State.CancelAll()
    assert(Anchor() == "0/0", start .. ": Cancel All left the minimap at " .. Anchor())
end

local OTHER = "137/53"
for _, silent in ipairs({ false, true }) do
    local tag = silent and " (silent switch)" or ""
    local function Kept(s, what)
        assert(s.Anchor("Other") == OTHER, what .. tag .. " moved the other layout to " .. s.Anchor("Other"))
    end
    local function Created()
        local s = Open(1, Layout("Other", 137, 53)).Start()
        assert(s.core.PublicGlobals.MSUF_BlizzardEditMode_EnsureLayout() and s.Anchor() == "0/0")
        return s
    end

    local s = Created()
    s.Switch("Other", silent)
    s.em.State.CancelAll()
    Kept(s, "Cancel All without a move")
    assert(s.warnings == 0, "Cancel All without a move warned about lost settings")

    s = Created()
    assert(s.external.Nudge(KEY, -17, -9))
    s.Switch("Other", silent)
    s.em.State.CancelAll()
    Kept(s, "Cancel All")
    assert(s.warnings == 1, "Cancel All kept a move of the inactive layout without a word")

    s = Created()
    assert(s.external.Nudge(KEY, -17, -9))
    s.Switch("Other", silent)
    s.em.Undo.DoUndo()
    Kept(s, "Undo")
    s.Switch("MSUF", silent)
    s.em.Undo.DoUndo()
    assert(s.Anchor("MSUF") == "0/0", "back in its layout, Undo left the minimap at " .. s.Anchor("MSUF"))
    Kept(s, "Undo in the first layout")

    -- An ordinary step after the switch must not carry the layout along.
    s = Open(PRESETS + 1, Layout("MSUF"), Layout("Other", 137, 53)).Start()
    s.Switch("Other", silent)
    local player = s.env.MSUF_DB.player
    local x = player.offsetX
    assert(s.em.Undo.BeginChange("unit", "player", "Move"))
    player.offsetX = x + 40
    s.em.Undo.CommitChange()
    s.em.Undo.DoUndo()
    assert(s.env.MSUF_DB.player.offsetX == x, "a layout switch blocked the Undo of a unit frame" .. tag)
    Kept(s, "Undo of a unit frame")
end

-- Blizzard's own Edit Mode (event or silent spec switch), not MSUF, leaves the preset or switches layout.
for _, silent in ipairs({ false, true }) do
    local tag = silent and " (silent)" or ""
    for _, active in ipairs({ 1, PRESETS + 2 }) do
        local s = Open(active, Layout("Other", 137, 53), Layout("MSUF")).Start()
        s.Switch("Other", silent)
        assert(s.external.Nudge(KEY, -17, -9) and s.Anchor() == "120/44")
        s.em.Undo.DoUndo()
        assert(s.Anchor() == OTHER, "chosen in Blizzard's Edit Mode" .. tag .. ", Undo left the layout at " .. s.Anchor())
        assert(s.external.Nudge(KEY, -4, -1))
        s.em.State.CancelAll()
        assert(s.Anchor() == OTHER, "chosen in Blizzard's Edit Mode" .. tag .. ", Cancel All left the layout at " .. s.Anchor())
        assert(s.Anchor("MSUF") == "0/0" and s.warnings == 0)
    end
end

-- ApplyControl after a silent switch and alternating silent switches with intervening unit-frame edits.
do
    local s = Open(PRESETS + 1, Layout("MSUF"), Layout("Other", 137, 53)).Start()
    s.Switch("Other", true)
    assert(s.external.GetControlValue(KEY, "size") == 100)
    assert(s.external.ApplyControl(KEY, "size", 120) and s.external.GetControlValue(KEY, "size") == 120)
    s.em.Undo.DoUndo()
    assert(s.external.GetControlValue(KEY, "size") == 100, "silent ApplyControl lost its Undo baseline")
    for _, target in ipairs({ "Other", "MSUF", "Other", "MSUF" }) do
        s.Switch(target, true)
        local before = s.Anchor()
        assert(s.external.Nudge(KEY, -4, -1) and before ~= s.Anchor())
        s.em.Undo.DoUndo()
        assert(s.Anchor() == before, target .. " silent Undo left the anchor at " .. s.Anchor())
    end
    for _, name in ipairs({ "Other", "MSUF" }) do
        local back = name == "MSUF" and "Other" or "MSUF"
        s.Switch(name, true)
        local player = s.env.MSUF_DB.player
        local x = player.offsetX
        assert(s.em.Undo.BeginChange("unit", "player", "Move"))
        player.offsetX = x + 24
        s.em.Undo.CommitChange()
        s.Switch(back, true)
        local anchor = s.Anchor()
        assert(s.external.Nudge(KEY, -4, -1) and s.Anchor() ~= anchor)
        s.em.Undo.DoUndo()
        assert(s.Anchor() == anchor, "after a unit gesture " .. back .. " stayed at " .. s.Anchor())
        s.em.Undo.DoUndo()
        assert(s.env.MSUF_DB.player.offsetX == x, "after a silent switch the unit remained changed")
    end
end

-- A profile of another client can name a frame this one lacks. Blizzard's login code raises on such an
-- anchor and leaves the element without a place, so the name must never stay in the layout.
do
    local function Row(session) return session.server.layouts[1].systems[1].anchorInfo end
    local s = Open(PRESETS + 1, Layout("MSUF", 12, -5))
    s.env.MainMenuBarArtFrame = false -- only the Classic clients have it; the test world makes up unknown names
    local function Import(relativeTo)
        s.env.MSUF_DB.general.blizzardEditModeSnapshot = { minimap = { point = "BOTTOMLEFT", relativeTo = relativeTo,
            relativePoint = "BOTTOM", x = 40, y = 2, forever = flavor == "Forever" or nil } }
        s.core.PublicGlobals.MSUF_BlizzardEditMode_ApplyProfileSnapshot(true)
        return Row(s)
    end
    local row = Import("MainMenuBarArtFrame")
    assert(row.relativeTo == "UIParent", "a Classic profile tied the minimap to " .. row.relativeTo
        .. ", a frame this client lacks: the next login leaves it without a place")
    assert(s.Anchor() == "12/-5", "a skipped entry of a Classic profile still moved the minimap to " .. s.Anchor())
    row = Import("UIParent")
    assert(row.point == "BOTTOMLEFT" and s.Anchor() == "40/2", "a profile no longer places the minimap on the screen")

    local broken = Layout("MSUF", 12, -5)
    broken.systems[1].anchorInfo.relativeTo = "MainMenuBarArtFrame"
    s = Open(PRESETS + 1, broken)
    s.env.MainMenuBarArtFrame = false
    s.Start()
    assert(s.external.Nudge(KEY, -17, -9) and s.Anchor() == "-5/-14")
    assert(Row(s).relativeTo == "UIParent", "an element lost by an earlier import was moved, and saved again on "
        .. Row(s).relativeTo .. ": the next login loses it again")
end

-- Blizzard ends its right action bars below a minimap that is saved as standing at its default place, and
-- offers "Reset To Default Position" for the others only. Every place MSUF saves has to say which it is.
do
    local s = Open(PRESETS + 1, Layout("MSUF"), Layout("Bare")).Start()
    local function AtDefault(expected, what)
        assert(s.server.layouts[s.server.activeLayout - PRESETS].systems[1].isInDefaultPosition == expected, what
            .. (expected and " is not saved as standing at Blizzard's default place any more"
                or " is still saved as standing at Blizzard's default place: the right action bars shrink to fit below it"))
    end
    assert(s.external.Nudge(KEY, 0, -262))
    AtDefault(false, "a minimap moved in MSUF Edit Mode")
    s.em.Undo.DoUndo()
    AtDefault(true, "after Undo the minimap")
    assert(s.external.Nudge(KEY, 0, -262))
    local general = s.env.MSUF_DB.general
    local moved = Copy(general.blizzardEditModeSnapshot)
    s.em.State.CancelAll()
    AtDefault(true, "after Cancel All the minimap")
    local home = Copy(general.blizzardEditModeSnapshot)
    local function Apply(snapshot)
        general.blizzardEditModeSnapshot = Copy(snapshot)
        assert(s.core.PublicGlobals.MSUF_BlizzardEditMode_ApplyProfileSnapshot(true))
    end
    Apply(moved)
    assert(s.Anchor() == "0/-262")
    AtDefault(false, "a minimap moved by a profile")
    Apply(home)
    assert(s.Anchor() == "0/0")
    AtDefault(true, "a minimap that a profile puts back")

    -- A layout older than the element has no row for it. The client requires the field in every row it saves.
    s.server.layouts[2].systems = {}
    s.minimap.left, s.minimap.bottom = 900, 500
    s.Switch("Bare")
    s.Start()
    assert(s.external.ApplyControl(KEY, "size", 120))
    AtDefault(false, "a row that MSUF adds from the place on the screen")
end
print("editmode_blizzard_layout_undo_smoke " .. flavor .. ": pass")
