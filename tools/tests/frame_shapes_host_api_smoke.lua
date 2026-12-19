-- MSUF_HostAPI.GetFrameShapes on the real core graph (Runtime/MSUF_FrameShapes.lua): Get over mixed per-frame shapes,
-- the size and lean mapping, Set per part (the other parts kept as they were) and for every part, one undo step and
-- one queued apply per call, the masters off once no part draws their family, the combat refusal, invalid input, and
-- Revision.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local NamespaceView = assert(loadfile(root .. "/tools/tests/namespace_view.lua"))()
local w = World.New(root, flavor)
local env, ns = NamespaceView(w), w.core
w:LoadGraph("MidnightSimpleUnitFrames", World.Graph(root, World.CoreTOC(w.client.tocSuffix or flavor), "enUS",
    w.client.isForever and "camelot" or nil), ns)
assert(w:FirstFailure() == nil, "core graph failed")
env.MSUF_InitProfiles()

local checks = 0
local function Check(ok, message)
    assert(ok, message)
    checks = checks + 1
end
local applies = 0
ns.PublicGlobals.MSUF_ApplyRoundedUnitframes = function() applies = applies + 1 end
local S = assert(env.MSUF_HostAPI.GetFrameShapes(), "no frame shapes interface")
local H, Kit, db = ns.History, ns.RoundedSurfaceKit, env.MSUF_DB
local bars = db.bars
local function Undos() return H.GetHistoryState().undoCount end
local function Expect(part, family, size, lean)
    local f, s, l = S.Get(part)
    Check(f == family and s == size and l == lean, ("%s: %s %s %s, expected %s %s %s"):format(part, tostring(f), tostring(s),
        tostring(l), tostring(family), tostring(size), tostring(lean)))
end
local function ExpectAll(family, size, lean)
    for _, part in ipairs(S.Parts()) do Expect(part, family, size, lean) end
end

Check(table.concat(S.Parts(), ",") == "unitFrames,groupFrames,powerBars,castbars,classResources", "part order")
Check(S.Label("castbars") == "Castbars" and S.Label("nope") == nil, "labels")
ExpectAll("square", 2, nil)

-- Get: one frame's own shape makes its part mixed; the corner strength maps to a size only at 2/3/5.
db.player.frameBarShape = "ROUNDED"
Expect("unitFrames", "mixed", 2, nil)
Expect("powerBars", "mixed", 2, nil)
Expect("groupFrames", "square", 2, nil)
db.player.frameBarShape = nil
for strength, size in pairs({ [2] = 1, [3] = 2, [5] = 3, [4] = false, [1] = false }) do
    bars.roundedCornerStrength = strength
    Expect("castbars", "square", size or nil, nil)
end
bars.roundedCornerStrength = nil

-- Revision moves for shape writes only.
local revision = S.Revision()
Check(S.Revision() == revision, "Revision moved without a write")
ns.ApplyService.NoteWrite()
Check(S.Revision() == revision, "Revision moved for a write that changed no shape")

-- One part rounded: the master turns on, the group frames keep square through their own switch. The apply only queues.
local undos = Undos()
Check(S.Set("unitFrames", "rounded", 3) == true and applies == 0 and Undos() == undos + 1, "unit frames rounded: one step")
w.widgets:RunTimers()
Check(applies == 1, "unit frames rounded: one queued apply")
Check(S.Revision() ~= revision, "Revision did not move for a shape write")
Expect("unitFrames", "rounded", 3, nil)
Expect("groupFrames", "square", 3, nil)
Expect("powerBars", "mixed", 3, nil)
Expect("castbars", "square", 3, nil)
Check(bars.roundedFramesEnabled == true and bars.roundedGroupFrames == false and bars.roundedCornerStrength == 5,
    "unit frames rounded wrote the wrong switches")

-- One part slanted with its own lean; the slanted switch is written explicitly.
S.Set("groupFrames", "slanted", nil, 2)
Expect("groupFrames", "slanted", 3, 2)
Expect("unitFrames", "rounded", 3, nil)
Check(bars.slantedBarsEnabled == true and db.gf_raid.slantedBarDirection == "RIGHT_UP", "group frames slanted: switch or lean")
S.Set("unitFrames", "slanted", nil, 1)
Expect("unitFrames", "slanted", 3, 1)
Expect("groupFrames", "slanted", 3, 2)
Check(db.player.slantedBarDirection == nil, "a lean the shared direction gives was stored per frame")
S.Set("castbars", "slanted")
Expect("castbars", "slanted", 3, 1)
Expect("classResources", "square", 3, nil)

-- Every part: square, then a slanted master turned on for one part keeps a group frame's saved slant off.
undos = Undos()
S.Set(nil, "square")
ExpectAll("square", 3, nil)
Check(Undos() == undos + 1 and db.gf_party.frameBarShape == "SLANTED", "square for every part: one step, saved slant kept")
S.Set("unitFrames", "slanted")
Expect("unitFrames", "slanted", 3, 1)
Expect("groupFrames", "square", 3, nil)
Expect("castbars", "square", 3, nil)
Check(bars.slantedGroupFrames == false and bars.slantedCastbars == false, "the slanted master restyled other parts")

S.Set(nil, "rounded", 1)
ExpectAll("rounded", 1, nil)
Check(bars.slantedBarsEnabled == false, "rounded for every part left the slanted master on")
S.Set(nil, "slanted", 2, 2)
ExpectAll("slanted", 2, 2)
Check(bars.roundedFramesEnabled == false and bars.slantedBarDirection == "RIGHT_UP", "slanted for every part: masters or lean")

-- Nothing to write, or input the contract does not know: no step, no apply, no revision.
local function Settle()
    w.widgets:RunTimers()
    undos, revision, applies = Undos(), S.Revision(), 0
end
Settle()
for _, call in ipairs({ { nil, "slanted", 2, 2 }, { "nope", "square" }, { "unitFrames", "mixed" }, { nil, "square", 4 },
    { nil, "slanted", nil, 3 } }) do
    Check(S.Set(call[1], call[2], call[3], call[4]) == false, "Set wrote for " .. tostring(call[1]) .. " " .. tostring(call[2]))
end
w.widgets:RunTimers()
Check(Undos() == undos and applies == 0 and S.Revision() == revision, "a refused Set left a trace")

-- Square part by part, as the Suite writes it: the masters turn off with the last part of their family, so the runtime
-- ends cold; six Sets queue one apply.
for _, family in ipairs({ "rounded", "slanted" }) do
    Settle()
    S.Set(nil, family)
    for _, part in ipairs(S.Parts()) do S.Set(part, "square") end
    Check(applies == 0, family .. " to square: an apply ran at once")
    w.widgets:RunTimers()
    Check(applies == 1, family .. " to square: " .. applies .. " applies, expected one")
    for _, part in ipairs(S.Parts()) do Check(S.Get(part) == "square", family .. " to square: " .. part) end
    Check(bars.roundedFramesEnabled == false and not bars.slantedBarsEnabled and not Kit.IsEnabled(),
        family .. " to square part by part left a master on")
end

-- The module sat switched off (nothing configured): the write still reads the frames its master turns on.
bars.roundedUnitFrames, bars.roundedGroupFrames = nil, nil
Kit.SetForceDisabled(true)
S.Set("castbars", "rounded")
Check(S.Get("castbars") == "rounded" and S.Get("unitFrames") == "square" and S.Get("groupFrames") == "square"
    and bars.roundedUnitFrames == false, "castbars rounded from an idle module restyled the frames")

-- Combat: refused like the menu, nothing written.
Settle()
w:EnterCombat()
Check(S.Set("castbars", "square") == false, "combat Set wrote")
w:LeaveCombat()
w.widgets:RunTimers()
Check(Undos() == undos and applies == 0 and S.Revision() == revision and bars.roundedCastbars == true,
    "a combat Set left a trace")

print(("frame_shapes_host_api_smoke: %d checks (%s)"):format(checks, flavor))
