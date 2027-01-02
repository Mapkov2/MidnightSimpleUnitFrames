-- castbar_interrupt_ready_geometry.lua <repoRoot> [client]
--
-- The interrupt-ready box lays itself out (Castbars/MSUF_InterruptReady.lua,
-- ApplyBoxLayout) on every cast start, interruptibility switch and cooldown
-- repaint; a restricted readiness, which is every combat read, never dedupes the
-- paint. The 2026-10-26 M+ trace counted 432 such calls rewriting a size and
-- anchors that only a castbar resize or a setting change moves. The layout now
-- writes the size when the size moved and the anchors when an anchor input
-- moved, and nothing else.
--
-- The real core runs in tools/tests/castbar_secret_world.lua. Every SetSize,
-- ClearAllPoints and SetPoint is counted per widget, and each step is checked
-- against the layout rule restated from its public inputs (Rule below):
--   * the box ends exactly where the rule puts it (behaviour unchanged);
--   * the step wrote the size only if the size moved and the anchors only if an
--     anchor input moved (no repeated write).
-- Steps: casts, channels and empowers with readable and restricted data,
-- interruptibility flips, cooldown repaints, a castbar resize, a settings sweep
-- through the profile refresh, a boss pool re-enable, a rebuilt status bar,
-- style and visibility toggles, and a write that raises (the next call repeats
-- it). Boss bars run where the client has them.
--
-- Plain Lua 5.1, repo root (absolute) as arg 1, optional client as arg 2.

local root = assert(arg and arg[1], "repository root argument missing"):gsub("\\", "/"):gsub("/$", "")
local World = dofile(root .. "/tools/tests/castbar_secret_world.lua")
local CLIENTS = arg[2] and { arg[2] } or { "Mainline", "Forever", "Vanilla", "TBC", "Mists" }
local INTERRUPT_SPELL = 2139

-- A setting the profile no longer holds.
local NIL = {}

-- The layout rule from its public inputs: the castbar height (or the fixed
-- size), the clamp, the status bar the box hangs on, the anchor and offsets.
local function Rule(frame, general)
    local bar = frame.statusBar
    local height = bar and bar:GetHeight() or frame:GetHeight() or 16
    local size = general.kickReadyAutoSize == false and tonumber(general.kickReadySize) or height
    local anchor = general.kickReadyAnchor or "RIGHT"
    local relative = anchor == "RIGHT" and "LEFT"
        or anchor == "LEFT" and "RIGHT"
        or anchor == "TOP" and "BOTTOM"
        or anchor == "BOTTOM" and "TOP"
        or anchor
    return { size = math.max(8, math.min(size or 16, 80)), target = bar or frame, point = relative, anchor = anchor,
        x = tonumber(general.kickReadyOffsetX) or 4, y = tonumber(general.kickReadyOffsetY) or 0 }
end

-- Where a box really sits, read from the widget the harness keeps.
local function Live(box)
    if not box then return { count = 0 } end
    local point = box.points[1]
    return { size = box.width, height = box.height, count = #box.points, point = point and point.point,
        target = point and point.relativeTo, anchor = point and point.relativePoint, x = point and point.x,
        y = point and point.y }
end

local function SizeMoved(live, want) return live.size ~= want.size or live.height ~= want.size end
local function AnchorsMoved(live, want)
    return live.count ~= 1 or live.point ~= want.point or live.target ~= want.target or live.anchor ~= want.anchor
        or live.x ~= want.x or live.y ~= want.y
end

local function CorePath(world, suffix)
    for index = 1, #world.corePaths do
        local path = world.corePaths[index]
        if path:sub(-#suffix) == suffix then return path end
    end
end

-- The combined strip belongs to the main bar even when the off-hand frame is hidden.
if not arg[2] or arg[2] == "Forever" then
    local speed = 1.8
    local world = World.New(root, { flavor = "Forever", setup = function(env)
        env.UnitAttackSpeed = function() return 2.6, speed end
    end })
    local env, swing = world.env, world.core.SwingTimer
    env.MSUF_DB = {}
    assert(swing.SetEnabled(true))
    local main = assert(world:Named("MSUF_SwingTimer_main"))
    local off = assert(world:Named("MSUF_SwingTimer_off"))
    assert(swing.SetPreview(true))
    assert(off:IsShown() and off.PreviewBar:IsShown() and off.PreviewBar:GetValue() == 0.65)
    assert(swing.SetPreview(false))
    assert(swing.Set("main", "offhandLane", true))
    local live = assert(off.Lane)
    local function LiveSwing()
        world:Broadcast("PLAYER_SWING", 1.8, env.Enum.PlayerSwingType.OffHand)
        assert(live:IsShown() and live.timerDuration:IsActive() and not off:IsShown())
    end
    LiveSwing()
    assert(swing.SetPreview(true))
    local sample = off.PreviewLane
    assert(sample and sample:IsShown() and sample:GetParent() == main and sample:GetValue() == 0.35,
        "combined elapsed preview must show the Fighting off-hand strip on the main bar")
    assert(not live:IsShown() and live.timerDuration:IsZero() and not off:IsShown())
    assert(swing.Set("main", "offhandLane", false))
    assert(off:IsShown() and off.PreviewBar:IsShown() and not sample:IsShown())
    assert(swing.Set("main", "offhandLane", true))
    assert(swing.Set("main", "fill", "remaining"))
    world:Broadcast("WEAPON_SLOT_CHANGED")
    assert(off.PreviewLane == sample and sample:IsShown() and sample:GetValue() == 0.65)
    assert(swing.SetPreview(false))
    assert(not sample:IsShown())
    LiveSwing()
    assert(swing.StartMove("main", function() end))
    assert(main.dragging and sample:IsShown() and not live:IsShown() and sample:GetValue() == 0.65)
    speed = nil
    world:Broadcast("WEAPON_SLOT_CHANGED")
    assert(not sample:IsShown() and not live:IsShown())
    speed = 1.8
    world:Broadcast("WEAPON_SLOT_CHANGED")
    assert(sample:IsShown() and not live:IsShown())
    swing.StopMove(true)
    assert(not sample:IsShown())
    LiveSwing()
    assert(#world.errors == 0, table.concat(world.errors, " | "))
end

local function RunClient(flavor, ptr)
    local world = World.New(root, { flavor = flavor, setup = function(env)
        if flavor == "Mainline" then
            env.GetBuildInfo = function()
                if ptr then return "12.2.0", "71269", "2026-12-03", 120200 end
                return "12.1.7", "71263", "2026-12-03", 120107
            end
        end
    end })
    local ns, env = world.core, world.env
    local Castbars = ns.Castbars
    local KickReady, Config = Castbars.KickReady, Castbars.Config
    env.TotemFrame = env.CreateFrame("Frame", "TotemFrame", env.UIParent)
    -- Gameplay startup can replace the temporary DB. Edit the bound character profile.
    ns.PublicGlobals.MSUF_InitProfiles()
    ns.Require("MSUF_EnsureDB", "interrupt-ready geometry test")(true)
    local bound = assert(env.MSUF_GlobalDB.profiles[env.MSUF_ActiveProfile], "missing active profile")
    -- Read fresh: the profile code may replace the table.
    local function Profile() return env.MSUF_DB.general end

    -- Counted before the first layout: the boxes are built by the settings pass.
    local writes = setmetatable({}, { __mode = "k" })
    local Methods = world.widgets.Methods
    for _, name in ipairs({ "SetSize", "ClearAllPoints", "SetPoint" }) do
        local plain = Methods[name]
        Methods[name] = function(self, ...)
            local count = writes[self]
            if not count then
                count = { SetSize = 0, ClearAllPoints = 0, SetPoint = 0 }
                writes[self] = count
            end
            count[name] = count[name] + 1
            return plain(self, ...)
        end
    end
    local function Writes(box)
        local count = box and writes[box]
        if not count then return 0, 0, 0 end
        return count.SetSize, count.ClearAllPoints, count.SetPoint
    end

    -- Profile edits as the menu makes them, then the refresh it triggers.
    local function Apply(changes)
        local profile = Profile()
        for key, value in pairs(changes) do
            if value == NIL then profile[key] = nil else profile[key] = value end
        end
        Config.Invalidate()
    end
    Apply({ kickReadyShowTarget = true, kickReadyShowBoss = true, kickReadyStyle = "box", showGCDBar = false })
    ns.Require("MSUF_Castbars_OnSettingsChanged", "interrupt-ready geometry test")()
    world:Advance(0.5)
    assert(#world.errors == 0, table.concat(world.errors, " | "))
    assert(env.MSUF_DB == bound and Profile().kickReadyShowTarget and Profile().kickReadyShowBoss
        and Profile().kickReadyStyle == "box", "startup lost interrupt-ready settings")

    local readyFrame = assert(world:Named("MSUF_InterruptReady_EventFrame"), "interrupt-ready event frame missing")
    local context = flavor
    local function Expect(ok, message)
        if not ok then error(context .. ": " .. message, 0) end
    end

    -- One step: run it, then check the box end state and the writes it made.
    local function Step(label, frame, run)
        context = ("%s %s %s"):format(flavor, frame.unit, label)
        local before = Live(frame.kickReadyBox)
        local size0, clear0, point0 = Writes(frame.kickReadyBox)
        run()
        local box = frame.kickReadyBox
        Expect(box, "no box built")
        local want, live = Rule(frame, Profile()), Live(box)
        Expect(live.size == want.size and live.height == want.size, ("box size %s x %s, rule says %s"):format(
            tostring(live.size), tostring(live.height), tostring(want.size)))
        Expect(not AnchorsMoved(live, want), ("box anchors %s/%s/%s %s,%s x%d, rule says %s/%s/%s %s,%s"):format(
            tostring(live.point), tostring(live.target), tostring(live.anchor), tostring(live.x), tostring(live.y),
            live.count, tostring(want.point), tostring(want.target), tostring(want.anchor), tostring(want.x),
            tostring(want.y)))
        local size1, clear1, point1 = Writes(box)
        local sizeWrites, clearWrites, pointWrites = size1 - size0, clear1 - clear0, point1 - point0
        local wantSize, wantAnchors = SizeMoved(before, want) and 1 or 0, AnchorsMoved(before, want) and 1 or 0
        Expect(sizeWrites == wantSize and clearWrites == wantAnchors and pointWrites == wantAnchors,
            ("SetSize/ClearAllPoints/SetPoint ran %d/%d/%d times, expected %d/%d/%d"):format(
                sizeWrites, clearWrites, pointWrites, wantSize, wantAnchors, wantAnchors))
    end

    -- A step that must not touch the box geometry at all.
    local function Quiet(label, frame, run)
        context = ("%s %s %s"):format(flavor, frame.unit, label)
        local size0, clear0, point0 = Writes(frame.kickReadyBox)
        run()
        local size1, clear1, point1 = Writes(frame.kickReadyBox)
        Expect(size1 == size0 and clear1 == clear0 and point1 == point0,
            ("SetSize/ClearAllPoints/SetPoint ran %d/%d/%d times"):format(size1 - size0, clear1 - clear0, point1 - point0))
    end

    local EVENTS = {
        cast = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP" },
        channel = { "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" },
        empower = { "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_STOP" },
    }
    local castID = 100
    local function Begin(frame, kind)
        castID = castID + 1
        local unit = frame.unit
        if kind == "cast" then
            world:StartCast(unit, "Frostbolt", 3, castID)
        elseif kind == "channel" then
            world:StartChannel(unit, "Drain Life", 3, castID)
        else
            world:StartChannel(unit, "Fire Breath", 3, castID, { empowered = true, spellID = 357208 })
        end
        world:Fire(frame, EVENTS[kind][1], world:Payload(EVENTS[kind][1], unit, castID))
        world:Advance(0.1)
        return castID
    end
    local function Finish(frame, kind, id)
        local unit = frame.unit
        world.casting[unit], world.channeling[unit] = nil, nil
        world:Fire(frame, EVENTS[kind][2], world:Payload(EVENTS[kind][2], unit, id))
        world:Advance(0.6)
    end

    -- One whole cast; `during` runs while it is up. The indicator shows for the
    -- cast (it is a child of the castbar, which hides with the cast's end).
    local function Cast(frame, kind, during)
        local id = Begin(frame, kind)
        local box = frame.kickReadyBox
        Expect(box and box.shown == true, kind .. " did not show the indicator")
        if during then during(frame, box) end
        Finish(frame, kind, id)
    end

    local function Layout(frame) KickReady.KickReady_ApplyLayout(frame) end

    -- Not interruptible hides the indicator, interruptible shows it again.
    local function Flip(frame, box)
        local unit = frame.unit
        world:Fire(frame, "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", world:Payload("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", unit))
        Expect(box.shown == false, "not interruptible left the indicator up")
        world:Fire(frame, "UNIT_SPELLCAST_INTERRUPTIBLE", world:Payload("UNIT_SPELLCAST_INTERRUPTIBLE", unit))
        Expect(box.shown == true, "interruptible did not show the indicator again")
    end

    -- The interrupt's cooldown events repaint every active indicator.
    local function Repaints()
        for _ = 1, 5 do
            world:Fire(readyFrame, "SPELL_UPDATE_COOLDOWN", INTERRUPT_SPELL, INTERRUPT_SPELL)
            world:Advance(0.02)
        end
    end

    -- Readable data only: the interrupt goes on cooldown and recovers mid-cast,
    -- repainting the indicator both ways.
    local function Recovery()
        world.cooldowns[INTERRUPT_SPELL] = { startTime = world.clock, total = 0.4 }
        world:Fire(readyFrame, "SPELL_UPDATE_COOLDOWN", INTERRUPT_SPELL, INTERRUPT_SPELL)
        world:Advance(0.5)
        world.cooldowns[INTERRUPT_SPELL] = nil
    end

    -- Readable data only: a cast MSUF hides (longer than five minutes) starts while the last bar still waits for its
    -- stop check. The indicator leaves with that bar, and the next cast shows it again.
    local function HiddenCast(frame)
        local unit, id = frame.unit, Begin(frame, "cast")
        world.casting[unit] = nil
        world:Fire(frame, "UNIT_SPELLCAST_STOP", world:Payload("UNIT_SPELLCAST_STOP", unit, id))
        Expect(frame:IsShown() and frame.kickReadyBox.shown == true, "the bar did not wait for its stop check")
        castID = castID + 1
        world:StartChannel(unit, "Long ritual", 600, castID)
        world:Fire(frame, "UNIT_SPELLCAST_CHANNEL_START", world:Payload("UNIT_SPELLCAST_CHANNEL_START", unit, castID))
        Expect(not frame:IsShown() and frame.kickReadyBox.shown == false, "a hidden cast left the last bar or its indicator up")
        Finish(frame, "channel", castID)
        Cast(frame, "cast")
    end

    local function Restricted(on) world.secretCasts, world.secretCooldowns = on, on end

    local function Everything(frame, restricted)
        Restricted(restricted)
        local tag = restricted and "restricted" or "readable"
        Step(tag .. " layout pass", frame, function() Layout(frame) end)
        for round = 1, 3 do
            Step(("%s cast %d"):format(tag, round), frame, function() Cast(frame, "cast") end)
        end
        Step(tag .. " channel", frame, function() Cast(frame, "channel") end)
        if ns.Client.HasEmpoweredCasts == true then
            Step(tag .. " empower", frame, function() Cast(frame, "empower") end)
        end
        Step(tag .. " interruptibility flips", frame, function()
            Cast(frame, "cast", function(bar, box)
                Flip(bar, box)
                Flip(bar, box)
            end)
        end)
        Step(tag .. " cooldown repaints", frame, function() Cast(frame, "cast", Repaints) end)
        if not restricted then
            Step("cooldown recovery", frame, function() Cast(frame, "cast", Recovery) end)
            Step("cast after a hidden one", frame, function() HiddenCast(frame) end)
        end
    end

    local function Resize(frame)
        Restricted(false)
        local bar = frame.statusBar
        local height = bar:GetHeight()
        for _, grown in ipairs({ height + 7, height + 7, 4, height }) do
            Step("castbar height " .. grown, frame, function()
                bar:SetHeight(grown)
                Layout(frame)
                Cast(frame, "cast")
                Cast(frame, "cast")
            end)
        end
        -- The first cast after a resize with no layout pass in between. Only a
        -- restricted readiness repaints every cast (a readable one dedupes the
        -- unchanged paint, as it always did, and waits for the layout pass).
        Restricted(true)
        Step("castbar height found by a cast", frame, function()
            bar:SetHeight(height + 3)
            Cast(frame, "cast")
        end)
        Restricted(false)
        Step("castbar height restored", frame, function()
            bar:SetHeight(height)
            Layout(frame)
        end)
    end

    -- Deterministic walk through the setting domains, a few settings at a time;
    -- the profile refresh (Apply) comes before every step.
    local DOMAINS = {
        kickReadyAutoSize = { NIL, true, false },
        kickReadySize = { NIL, 2, 8, 16, 20, 22.5, "24", 80, 500, "bad" },
        kickReadyAnchor = { NIL, "RIGHT", "LEFT", "TOP", "BOTTOM", "CENTER" },
        kickReadyOffsetX = { NIL, 4, -7, "9", 12.5, "x" },
        kickReadyOffsetY = { NIL, 0, 3, "-2", "y" },
    }
    local KEYS = { "kickReadyAutoSize", "kickReadySize", "kickReadyAnchor", "kickReadyOffsetX", "kickReadyOffsetY" }
    local HEIGHTS = { 8, 12, 16, 18, 24, 100 }
    local function Sweep(frame, seed, steps)
        Restricted(true)
        local bar = frame.statusBar
        local original = bar:GetHeight()
        local function Next(limit)
            seed = (seed * 16807) % 2147483647
            return seed % limit + 1
        end
        for index = 1, steps do
            local changes = {}
            for _ = 1, Next(3) - 1 do
                local key = KEYS[Next(#KEYS)]
                changes[key] = DOMAINS[key][Next(#DOMAINS[key])]
            end
            local height = Next(4) == 1 and HEIGHTS[Next(#HEIGHTS)] or nil
            Apply(changes)
            Step("sweep step " .. index, frame, function()
                if height then bar:SetHeight(height) end
                if index % 3 == 0 then Cast(frame, "cast") else Layout(frame) end
            end)
        end
        bar:SetHeight(original)
        Apply({ kickReadyAutoSize = NIL, kickReadySize = NIL, kickReadyAnchor = NIL, kickReadyOffsetX = NIL,
            kickReadyOffsetY = NIL })
        Step("sweep back to the defaults", frame, function() Layout(frame) end)
    end

    -- The refresh a menu change runs: it re-anchors the castbars and repaints.
    local function ProfileRefresh(frame)
        Restricted(true)
        local apply = Castbars.Core.ApplyAllCastbarsAndSync
        Step("unchanged profile refresh", frame, function() apply() end)
        for _, changes in ipairs({
            { kickReadyAutoSize = false, kickReadySize = 22 },
            { kickReadyAnchor = "TOP" },
            { kickReadyOffsetX = 9 },
            { kickReadyOffsetX = 9 },
            { kickReadyAutoSize = NIL, kickReadyAnchor = NIL, kickReadyOffsetX = NIL, kickReadySize = NIL },
        }) do
            Apply(changes)
            Step("profile refresh " .. tostring((next(changes))), frame, function() apply(true) end)
        end
        Step("settled profile refresh", frame, function() apply() end)
    end

    local function Toggles(frame)
        Restricted(false)
        Step("settled before toggles", frame, function()
            Layout(frame)
            Cast(frame, "cast")
        end)
        Apply({ kickReadyStyle = "border" })
        Step("border style layout", frame, function() Layout(frame) end)
        Quiet("border style cast", frame, function()
            local id = Begin(frame, "cast")
            Expect(frame.kickReadyBox.shown == false, "the border style showed the box")
            Finish(frame, "cast", id)
        end)
        Apply({ kickReadyStyle = "box" })
        Quiet("back to the box style", frame, function()
            Layout(frame)
            Cast(frame, "cast")
        end)
        local key = frame.unit == "target" and "kickReadyShowTarget" or "kickReadyShowBoss"
        Apply({ [key] = false })
        Quiet("indicator off", frame, function()
            local id = Begin(frame, "cast")
            Expect(frame.kickReadyBox.shown == false, "the box showed with its setting off")
            Finish(frame, "cast", id)
            Layout(frame)
        end)
        Apply({ [key] = true })
        Quiet("indicator on again", frame, function()
            Layout(frame)
            Cast(frame, "cast")
        end)
    end

    -- A write that raises leaves the remembered inputs alone: the next call
    -- repeats it.
    local function Raising(frame)
        Restricted(false)
        local box = frame.kickReadyBox
        for _, case in ipairs({
            { "SetPoint", { kickReadyOffsetX = 31 } },
            { "SetSize", { kickReadyAutoSize = false, kickReadySize = 31 } },
        }) do
            Apply(case[2])
            rawset(box, case[1], function() error("write failed") end)
            local ok = pcall(KickReady.KickReady_ApplyLayout, frame)
            rawset(box, case[1], nil)
            context = ("%s %s %s raising"):format(flavor, frame.unit, case[1])
            Expect(not ok, "the failing write did not reach the caller")
            Step(case[1] .. " retried", frame, function() Layout(frame) end)
        end
        Apply({ kickReadyAutoSize = NIL, kickReadySize = NIL, kickReadyOffsetX = NIL })
        Step("raising writes undone", frame, function() Layout(frame) end)
    end

    -- A pooled bar keeps its box through a disable and enable; a status bar
    -- rebuilt on the frame takes the box over.
    local function Reuse(frame)
        Restricted(false)
        local kind = frame.unit:gsub("%d+$", "")
        local pools = Castbars.Pools.order
        for index = 1, #pools do
            if pools[index].kind == kind then
                local box = frame.kickReadyBox
                Step("pool disabled and enabled", frame, function()
                    pools[index].SetEnabled(false)
                    pools[index].SetEnabled(true)
                    world:Advance(0.2)
                end)
                Expect(frame.kickReadyBox == box, "the pool built a second box")
                Step("cast after the pool re-enable", frame, function() Cast(frame, "cast") end)
            end
        end
        local old = frame.statusBar
        local bar = world.widgets:CreateFrame("StatusBar", nil, frame)
        bar:SetSize(old:GetWidth() or 100, old:GetHeight() + 5)
        frame.statusBar = bar
        Step("rebuilt status bar", frame, function() Layout(frame) end)
        Step("cast on the rebuilt status bar", frame, function() Cast(frame, "cast") end)
        frame.statusBar = old
        Step("original status bar", frame, function()
            Layout(frame)
            Cast(frame, "cast")
        end)
    end

    if flavor == "Mainline" then
        local player = assert(Castbars.Frames.Get("player"))
        local bar = player.statusBar
        Restricted(false)
        local id = Begin(player, "empower")
        local oldWidth, oldHeight = bar:GetSize()
        local tick = assert(player.empowerTicks[1])
        assert(player.isEmpower and tick:IsShown() and not player.MSUF_empowerLayoutPending, "missing settled empower")
        -- The shared widgets store sizes without emitting the native notification.
        local changed = assert(bar:GetScript("OnSizeChanged"))
        local function ResizeBar(width, height)
            bar:SetSize(width, height)
            changed(bar, width, height)
        end
        local function CheckStages()
            local width, height = bar:GetSize()
            local sign = bar:GetReverseFill() and -1 or 1
            local left = 0
            for i, stageEnd in ipairs(player.empowerStageEnds) do
                local mark, segment = player.empowerTicks[i], player.empowerSegments[i]
                local x = width * stageEnd / player.empowerTotalWithGrace
                assert(math.abs(mark.points[1].x - sign * x) < .001, "stale empower position")
                assert(mark:GetHeight() == height and mark.MSUF_flash:GetHeight() == height, "stale empower height")
                assert(segment:IsShown() and math.abs(segment.points[1].x - sign * left) < .001
                    and math.abs(segment:GetWidth() - (x - left)) < .001, "stale empower colour")
                left = x
            end
            local hold = player.empowerSegments[#player.empowerStageEnds + 1]
            assert(hold:IsShown() and math.abs(hold.points[1].x - sign * left) < .001
                and math.abs(hold:GetWidth() - (width - left)) < .001 and hold.colorTexture[4] == .10, "bad empower hold")
            assert(not player.MSUF_empowerLayoutPending, "settled layout kept updating")
        end
        CheckStages()
        local _, clears = Writes(tick)
        ResizeBar(oldWidth + 40, oldHeight)
        ResizeBar(oldWidth + 40, oldHeight + 8)
        world:Advance(.1)
        CheckStages()
        world:Advance(.1)
        assert(select(2, Writes(tick)) == clears + 1, "resize burst must lay out once")
        Finish(player, "empower", id)
        ResizeBar(oldWidth, oldHeight)
        assert(not player.MSUF_empowerLayoutPending, "inactive resize requested work")
    end

    if flavor == "Mainline" then
        local frame = Castbars.Frames.Get("target")
        Apply({ kickReadyTimeMarker = true, kickReadyTimeSegment = true })
        Restricted(false)
        world.cooldowns[INTERRUPT_SPELL] = { startTime = world.clock, total = 10 }
        world:Fire(readyFrame, "SPELL_UPDATE_COOLDOWN", INTERRUPT_SPELL, INTERRUPT_SPELL)
        local id = Begin(frame, "cast")
        local look = ns.KickReady.Look()
        if ptr then
            assert(frame.kickReadyBox.shown and not frame._msufKickTimeProjections,
                "PTR must keep ordinary readiness and never build the time projection")
            assert(not look.marker and not look.segment, "the PTR host offered the time projection to consumers")
            world.secretCooldowns = true
            world:Fire(readyFrame, "SPELL_UPDATE_COOLDOWN", INTERRUPT_SPELL, INTERRUPT_SPELL)
            assert(frame.kickReadyBox.shown and not frame._msufKickTimeProjections,
                "protected PTR cooldown stopped readiness or created a marker")
            Expect(#world.errors == 0, "PTR castbar errors: " .. table.concat(world.errors, " | "))
            return
        end
        local projection = assert(frame._msufKickTimeProjections[1], "the readable projection was not created")
        assert(projection.shown and frame.kickReadyBox.shown and look.marker and look.segment)
        world.secretCooldowns = true
        world:Fire(readyFrame, "SPELL_UPDATE_COOLDOWN", INTERRUPT_SPELL, INTERRUPT_SPELL)
        assert(projection.shown and frame.kickReadyBox.shown, "an older client lost its restricted projection")
        world.secretCooldowns = false
        world:Fire(readyFrame, "SPELL_UPDATE_COOLDOWN", INTERRUPT_SPELL, INTERRUPT_SPELL)
        Finish(frame, "cast", id)
        world.cooldowns[INTERRUPT_SPELL] = nil
        Apply({ kickReadyTimeMarker = false, kickReadyTimeSegment = false })
    end

    -- The line watcher flags a compare or truth test of a restricted value.
    local stop = world:Watch({ assert(CorePath(world, "/Castbars/MSUF_InterruptReady.lua")) })
    -- Fetched when its turn comes: a pool may have rebuilt the boss bar meanwhile.
    for _, slot in ipairs({ { "target" }, { "boss", 1 } }) do
        local frame = Castbars.Frames.Get(slot[1], slot[2])
        Expect(frame or slot[1] == "boss", "target castbar missing")
        if not frame then break end
        Everything(frame, false)
        Everything(frame, true)
        Resize(frame)
        Sweep(frame, 20261026, 60)
        ProfileRefresh(frame)
        Toggles(frame)
        Raising(frame)
        Reuse(frame)
    end
    local violations = stop()
    Expect(#violations == 0, "restricted value misuse: " .. table.concat(violations, " | "))
    Expect(#world.errors == 0, "castbar errors: " .. table.concat(world.errors, " | "))
end

for _, flavor in ipairs(CLIENTS) do
    RunClient(flavor)
    if flavor == "Mainline" then RunClient(flavor, true) end
end
-- Forever uses the same swing text layout on the active bar and its menu sample.
if not arg[2] or arg[2] == "Forever" then
    local world = World.New(root, { flavor = "Forever" })
    local env, swing = world.env, world.core.SwingTimer
    env.MSUF_DB = {}
    assert(swing.SetEnabled(true))
    local main = assert(world:Named("MSUF_SwingTimer_main"))
    local samples = {}
    for _, hand in ipairs({ "main", "off", "ranged" }) do
        samples[hand] = swing.CreateMenuPreview(env.UIParent, hand)
    end
    world:Broadcast("PLAYER_SWING", 2.4, env.Enum.PlayerSwingType.MainHand)
    local function Check(titleSide, timerSide, timerX, timeShown)
        swing.PaintMenuPreview(samples)
        for _, frame in ipairs({ main, samples.main }) do
            local title, time = frame.Title, frame.Time
            assert(title:IsVisible() and time:IsVisible() == timeShown)
            assert(title:GetNumPoints() == 1 and time:GetNumPoints() == 1)
            local p, parent, relative, x, y = title:GetPoint(1)
            assert(p == titleSide and parent == frame.Text and relative == p and title.justifyH == p
                and x == (p == "RIGHT" and -5 or 5) and y == 0, "swing title must leave the countdown side free")
            p, parent, relative, x, y = time:GetPoint(1)
            assert(p == timerSide and parent == frame.Text and relative == p and time.justifyH == p
                and x == timerX and y == 0, "swing timer alignment or offset changed")
        end
    end
    Check("LEFT", "RIGHT", -5, true)
    assert(swing.Set("main", "textAlign", "LEFT"))
    Check("RIGHT", "LEFT", 5, true)
    main.binding:UpdateFontString()
    swing.Apply()
    Check("RIGHT", "LEFT", 5, true)
    assert(swing.Set("main", "time", false))
    Check("LEFT", "LEFT", 5, false)
    assert(swing.Set("main", "time", true))
    assert(swing.Set("main", "textX", 100))
    Check("RIGHT", "LEFT", 105, true)
    assert(swing.Set("main", "textX", 0))
    assert(swing.Set("main", "textAlign", "AUTO"))
    Check("LEFT", "RIGHT", -5, true)

    -- The clickable region covers just the glyphs inside the wider title box.
    local Menu = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
    local mw = Menu.Open(root, "Forever", { open = false, clientScriptBindings = true })
    mw.core.FirstLoad6:Dismiss("existing_installation")
    mw.env.MSUF_DB.swingTimers = { enabled = true }
    assert(mw:OpenNativePage("swingtimers") ~= false)
    local preview = mw.M.cache.swingtimers.editorUI.preview
    local sample, settings = preview.samples.main, mw.core.SwingTimer
    local hit = sample.hitTargets.title
    local function CheckHit(side)
        preview.Paint(true)
        local p, parent, relative, x, y = hit:GetPoint(1)
        assert(hit:IsVisible() and hit:GetNumPoints() == 1 and parent == sample.Title
            and p == side and relative == side and x == 0 and y == 0, "title hit target missed the visible text")
        assert(hit:GetWidth() == math.min(sample.Title:GetStringWidth(), sample.Title:GetWidth()))
        preview.pick.pickFocus(hit)
        local guide = preview.guide
        assert(guide:IsShown() and select(2, guide:GetPoint(1)) == hit and select(2, guide:GetPoint(2)) == hit)
    end
    CheckHit("LEFT")
    assert(settings.Set("main", "textAlign", "LEFT"))
    CheckHit("RIGHT")
    assert(settings.Set("main", "nextSwingText", true))
    assert(settings.Set("main", "nextSwingLabel78", "Q"))
    preview.ShowScene("Next swing", 78)
    CheckHit("RIGHT")
    assert(sample.Title:GetText() == "Q")
    assert(settings.Set("main", "time", false))
    CheckHit("LEFT")
    assert(settings.Set("main", "time", true))
    CheckHit("RIGHT")
    assert(settings.Set("main", "textAlign", "AUTO"))
    CheckHit("LEFT")

    -- "Reset <hand>" also takes back the layer, which has its only row in the layer overview.
    local M, hands, wrong = mw.M, { "main", "off", "ranged" }, {}
    local ui, prompt = M.cache.swingtimers.editorUI, nil
    M.ShowPrompt = function(_, spec) prompt = spec end
    assert(M.StartHistorySession("menu"))
    local function Expect(where, layers, widths)
        for i, hand in ipairs(hands) do
            for key, want in pairs({ layer = layers[i], width = widths[i] }) do
                local value = settings.Get(hand, key)
                if value ~= want then
                    wrong[#wrong + 1] = ("%s: %s %s is %s, not %s"):format(where, hand, key, tostring(value), want)
                end
            end
        end
    end
    Expect("new profile", { -1, -1, -1 }, { 260, 260, 260 })
    M.RunWithHistory("Edit", "test:swing", function()
        for i, hand in ipairs(hands) do
            assert(settings.Set(hand, "layer", 19 + i) and settings.Set(hand, "width", 399 + i))
        end
    end)
    for i, hand in ipairs(hands) do
        local layers, widths = { 20, 21, 22 }, { 400, 401, 402 }
        ui:SetScope(hand)
        mw:RunTimers()
        widths[i] = 260
        preview.bar.resetButton:Click()
        Expect("size and place reset of " .. hand, layers, widths)
        assert(M.Undo())
        prompt = nil
        ui.headerSecondaryAction:Click()
        assert(prompt and prompt.onAccept() == true, hand .. ": the confirmed reset was refused")
        layers[i] = -1
        Expect("Reset " .. hand, layers, widths)
        assert(M.Undo())
        Expect("Undo " .. hand, { 20, 21, 22 }, { 400, 401, 402 })
        assert(M.Redo())
        Expect("Redo " .. hand, layers, widths)
        assert(M.Undo())
    end
    assert(#wrong == 0, table.concat(wrong, "\n"))
end
print(("PASS castbar_interrupt_ready_geometry (%s)"):format(table.concat(CLIENTS, ", ")))
