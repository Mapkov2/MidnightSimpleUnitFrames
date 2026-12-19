-- MSUF_HostAPI.GetFrameShapes on the real core graph (Runtime/MSUF_FrameShapes.lua): Get over mixed per-frame shapes,
-- the size and lean mapping, Set per part (the other parts kept as they were) and for every part, one undo step and
-- one queued apply per call, the masters off once no part draws their family, the combat refusal, invalid input, and
-- Revision; the aura icons part (outside Parts()): Get over the icon types, Set, undo, combat, the slanted paint.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local NamespaceView = assert(loadfile(root .. "/tools/tests/namespace_view.lua"))()
local w = World.New(root, flavor)
local env, ns = NamespaceView(w), w.core
env.MAX_BOSS_FRAMES = 5
env.UnitPowerMax = function() return 0 end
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
local function Expect(part, family, size, lean, strength)
    local f, s, l, st = S.Get(part)
    Check(f == family and s == size and l == lean and st == strength,
        ("%s: %s %s %s %s, expected %s %s %s %s"):format(part, tostring(f), tostring(s),
        tostring(l), tostring(st), tostring(family), tostring(size), tostring(lean), tostring(strength)))
end
local function ExpectAll(family, size, lean, strength)
    for _, part in ipairs(S.Parts()) do Expect(part, family, size, lean, strength) end
end

Check(S.version == 2, "expected FrameShapes version 2")
Check(table.concat(S.Parts(), ",") == "unitFrames,groupFrames,powerBars,castbars,classResources", "part order")
Check(S.Label("castbars") == "Castbars" and S.Label("nope") == nil, "labels")
ExpectAll("square", 2, nil, nil)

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
Expect("unitFrames", "rounded", 3, nil, 5)
Expect("groupFrames", "square", 3, nil, nil)
Expect("powerBars", "mixed", 3, nil, nil)
Expect("castbars", "square", 3, nil, nil)
Check(bars.roundedFramesEnabled == true and bars.roundedGroupFrames == false and bars.roundedCornerStrength == 5,
    "unit frames rounded wrote the wrong switches")

-- One part slanted with its own lean; the slanted switch is written explicitly.
S.Set("groupFrames", "slanted", nil, 2)
Expect("groupFrames", "slanted", 3, 2, 3)
Expect("unitFrames", "rounded", 3, nil, 5)
Check(bars.slantedBarsEnabled == true and db.gf_raid.slantedBarDirection == "RIGHT_UP", "group frames slanted: switch or lean")
S.Set("unitFrames", "slanted", nil, 1)
Expect("unitFrames", "slanted", 3, 1, 3)
Expect("groupFrames", "slanted", 3, 2, 3)
Check(db.player.slantedBarDirection == nil, "a lean the shared direction gives was stored per frame")
S.Set("castbars", "slanted")
Expect("castbars", "slanted", 3, 1, 3)
Expect("classResources", "square", 3, nil, nil)

-- Every part: square, then a slanted master turned on for one part keeps a group frame's saved slant off.
undos = Undos()
S.Set(nil, "square")
ExpectAll("square", 3, nil, nil)
Check(Undos() == undos + 1 and db.gf_party.frameBarShape == "SLANTED", "square for every part: one step, saved slant kept")
S.Set("unitFrames", "slanted")
Expect("unitFrames", "slanted", 3, 1, 3)
Expect("groupFrames", "square", 3, nil, nil)
Expect("castbars", "square", 3, nil, nil)
Check(bars.slantedGroupFrames == false and bars.slantedCastbars == false, "the slanted master restyled other parts")

S.Set(nil, "rounded", 1)
ExpectAll("rounded", 1, nil, 2)
Check(bars.slantedBarsEnabled == false, "rounded for every part left the slanted master on")
S.Set(nil, "slanted", 2, 2)
ExpectAll("slanted", 2, 2, 3)
Check(bars.roundedFramesEnabled == false and bars.slantedBarDirection == "RIGHT_UP", "slanted for every part: masters or lean")

-- v2 strength argument: slanted strength moves Revision; rounded strength wins over size.
local revBeforeSlant = S.Revision()
Check(S.Set(nil, "slanted", nil, 2, 5) == true, "slanted strength 5")
ExpectAll("slanted", 2, 2, 5)
Check(bars.slantedBarStrength == 5 and S.Revision() ~= revBeforeSlant, "slantedBarStrength or Revision did not move")
Check(S.Set(nil, "rounded", 1, nil, 4) == true, "rounded strength 4 wins over size 1")
ExpectAll("rounded", nil, nil, 4)
Check(bars.roundedCornerStrength == 4, "strength did not win over size")
-- Repeating a v2 rounded call whose v1 size maps to another strength (1 -> 2, 4 -> 3) must be a no-op.
w.widgets:RunTimers()
local noopUndos, noopRev = Undos(), S.Revision()
applies = 0
Check(S.Set(nil, "rounded", 2, nil, 4) == false, "repeated rounded strength 4 with size 2 wrote a phantom change")
Check(Undos() == noopUndos and S.Revision() == noopRev and applies == 0, "repeated rounded strength 4 left a trace")
Check(S.Set(nil, "rounded", 1, nil, 1) == true and bars.roundedCornerStrength == 1, "rounded strength 1")
w.widgets:RunTimers()
noopUndos, noopRev, applies = Undos(), S.Revision(), 0
Check(S.Set(nil, "rounded", 1, nil, 1) == false, "repeated rounded strength 1 with size 1 wrote a phantom change")
Check(Undos() == noopUndos and S.Revision() == noopRev and applies == 0, "repeated rounded strength 1 left a trace")
Check(S.Set(nil, "slanted", 2, 2, 3) == true, "reset slanted strength to 3")
ExpectAll("slanted", 2, 2, 3)

-- Nothing to write, or input the contract does not know: no step, no apply, no revision.
local function Settle()
    w.widgets:RunTimers()
    undos, revision, applies = Undos(), S.Revision(), 0
end
Settle()
for _, call in ipairs({ { nil, "slanted", 2, 2, 3 }, { "nope", "square" }, { "unitFrames", "mixed" }, { nil, "square", 4 },
    { nil, "slanted", nil, 3 }, { nil, "slanted", nil, nil, 0 }, { nil, "slanted", nil, nil, 6 },
    { nil, "rounded", nil, nil, 2.5 } }) do
    Check(S.Set(call[1], call[2], call[3], call[4], call[5]) == false,
        "Set wrote for " .. tostring(call[1]) .. " " .. tostring(call[2]) .. " " .. tostring(call[5]))
end
Check(S.Open("nope") == false, "Open accepted unknown part")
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

-- Aura icons: a part outside Parts() that none of the Set(nil) calls above wrote. Get skips an icon type that follows
-- its portrait; Set writes every type through the menu model's writer, one step and one queued aura apply.
local A3 = ns.MSUF_Auras3
local Shape, Model = A3.IconShape, A3.MenuModel
local auraApplies = 0
Model.Apply = function() auraApplies = auraApplies + 1 end
local function AuraShape(kind) return Model.ReadSharedAppearanceIconShape(kind) end
local function ExpectAuras(family, lean, strength)
    local f, s, l, st = S.Get("auras")
    Check(f == family and s == nil and l == lean and st == strength,
        ("auras: %s %s %s %s, expected %s nil %s %s"):format(tostring(f), tostring(s),
        tostring(l), tostring(st), family, tostring(lean), tostring(strength)))
end
local function AllAuras(shape)
    for _, kind in ipairs(Model.ALL_APPEARANCE_KINDS) do
        if AuraShape(kind) ~= shape then return false end
    end
    return true
end
Check(S.Label("auras") == "Aura icons", "aura label")
for _, part in ipairs(S.Parts()) do Check(part ~= "auras", "auras listed in Parts()") end
Check(AuraShape("buff") == "RECTANGLE" and AuraShape("playerDefensives") == "FOLLOW_PORTRAIT",
    "a frame Set wrote the aura icons")
ExpectAuras("square", nil)

Settle()
local strength = bars.roundedCornerStrength
Check(S.Set("auras", "slanted", 3, 2) == true and Undos() == undos + 1 and auraApplies == 0, "aura slant: one step, queued")
w.widgets:RunTimers()
Check(auraApplies == 1 and applies == 0, "aura slant: " .. auraApplies .. " aura applies, " .. applies .. " frame applies")
Check(AllAuras("SLANTED_MIRROR") and bars.roundedCornerStrength == strength, "aura slant wrote the wrong values")
Check(S.Revision() ~= revision, "Revision did not move for an aura shape write")
ExpectAuras("slanted", 2, 3)
for _, part in ipairs(S.Parts()) do Check(S.Get(part) ~= nil, "an aura write broke " .. part) end

-- The slanted icon paints with its shipped mask and ring on the client's own aura stamp; a repaint adds nothing.
local shape = Shape.Resolve(AuraShape("debuff"))
local button = env.CreateFrame("Button")
local icon, cooldown = button:CreateTexture(), env.CreateFrame("Cooldown", nil, button)
Check(A3.ApplyAuraIconShape(button, shape, cooldown, icon) == "SLANTED_MIRROR", "aura stamp shape")
local media = Shape.MEDIA.SLANTED_MIRROR
local mask = icon:GetMaskTexture(1)
Check(mask and mask:GetTexture() == media.mask and cooldown.swipeTexture == media.mask, "slanted mask or swipe missing")
Shape.ApplyBorderRings(button, { borderEnabled = true, borderThickness = 1, borderR = 0, borderG = 0, borderB = 0,
    borderA = 1 }, shape)
Check(button._msufA3ShapedStyleBorders[1]:GetTexture() == media.border, "slanted ring missing")
for _, path in ipairs({ media.mask, media.border }) do
    local file = io.open(root .. "/" .. path:gsub("^Interface\\AddOns\\", ""):gsub("\\", "/"), "rb")
    Check(file ~= nil, "media not shipped: " .. path)
    if file then file:close() end
end
A3.ApplyAuraIconShape(button, shape, cooldown, icon)
Check(icon:GetNumMaskTextures() == 1, "a repaint stacked a second mask")

-- Get over the icon types; slanted without a lean keeps the icons' lean, else lean 1.
Model.WriteSharedAppearanceIconShape("buff", "SLANTED")
ExpectAuras("slanted", nil, 3)
Model.WriteSharedAppearanceIconShape("buff", "CIRCLE")
ExpectAuras("mixed", nil, nil)
Model.WriteAllSharedAppearanceIconShape("HEXAGON")
ExpectAuras("own", nil, nil)
Model.WriteAllSharedAppearanceIconShape("FOLLOW_PORTRAIT")
ExpectAuras("own", nil, nil)
Model.WriteAllSharedAppearanceIconShape("SLANTED_MIRROR")
Check(S.Set("auras", "slanted") == false, "slanted without a lean changed the icons' lean")
Check(S.Set("auras", "square") == true and AllAuras("RECTANGLE"), "aura square")
Check(S.Set("auras", "slanted") == true and AllAuras("SLANTED"), "slanted without a lean from square")
-- v2 strength on auras: writes step ids and shared bar strength.
Check(S.Set("auras", "slanted", nil, 2, 5) == true and AllAuras("SLANTED_MIRROR_S5") and bars.slantedBarStrength == 5,
    "auras slanted strength 5")
ExpectAuras("slanted", 2, 5)
Check(S.Set("auras", "rounded", nil, nil, 1) == true and AllAuras("ROUNDED_S1") and bars.roundedCornerStrength == 1,
    "auras rounded strength 1")
ExpectAuras("rounded", nil, 1)
Check(S.Set("auras", "slanted", nil, 1, 3) == true and AllAuras("SLANTED") and bars.slantedBarStrength == 3,
    "auras slanted reset to 3")
Check(S.Set("auras", "rounded", 1) == true and AllAuras("ROUNDED_S1"), "aura rounded keeps current strength")
ExpectAuras("rounded", nil, 1)
Check(S.Set("auras", "rounded", nil, nil, 3) == true and AllAuras("ROUNDED"), "aura rounded strength 3")
ExpectAuras("rounded", nil, 3)

-- Refused: unknown input, and combat.
Settle()
auraApplies = 0
for _, call in ipairs({ { "auras", "own" }, { "auras", "mixed" }, { "auras", "square", 4 }, { "auras", "slanted", nil, 3 },
    { "auras", "rounded", nil, nil, 0 }, { "auras", "slanted", nil, nil, 6 } }) do
    Check(S.Set(call[1], call[2], call[3], call[4], call[5]) == false, "auras Set wrote for " .. tostring(call[2]))
end
w:EnterCombat()
Check(S.Set("auras", "square") == false, "combat aura Set wrote")
w:LeaveCombat()
w.widgets:RunTimers()
Check(Undos() == undos and auraApplies == 0 and S.Revision() == revision and AllAuras("ROUNDED"),
    "a refused aura Set left a trace")

-- Undo takes the whole write back in one step and queues the aura apply.
Check(H.Undo() and AllAuras("ROUNDED_S1") and Undos() == undos - 1, "aura undo")
w.widgets:RunTimers()
Check(auraApplies >= 1, "aura undo queued no aura apply")
ExpectAuras("rounded", nil, 1)

print(("frame_shapes_host_api_smoke: %d checks (%s)"):format(checks, flavor))
