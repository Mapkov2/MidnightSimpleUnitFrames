-- Every shape media path referenced by IconShape.MEDIA and RoundedSurfaceKit exists on disk, and every SV fixture in
-- tools/fixtures/profiles/sv resolves to the original step-3 (G3/R3) media paths.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local NamespaceView = assert(loadfile(root .. "/tools/tests/namespace_view.lua"))()
local w = World.New(root, flavor)
local env, ns = NamespaceView(w), w.core
w:LoadGraph("MidnightSimpleUnitFrames", World.Graph(root, World.CoreTOC(w.client.tocSuffix or flavor), "enUS",
    w.client.isForever and "camelot" or nil), ns)
assert(w:FirstFailure() == nil, "core graph failed")

local checks = 0
local function CheckFile(path)
    if type(path) ~= "string" then return end
    if path:find("^Interface\\AddOns\\Blizzard_") then return end
    local rel = path:gsub("^Interface\\AddOns\\", ""):gsub("\\", "/")
    local f = io.open(root .. "/" .. rel, "rb")
    assert(f ~= nil, "missing shape media: " .. path)
    if f then f:close() end
    checks = checks + 1
end

local Shape = ns.MSUF_Auras3.IconShape
for id, media in pairs(Shape.MEDIA) do
    assert(Shape.VALID[id], "MEDIA id missing from VALID: " .. tostring(id))
    CheckFile(media.mask)
    CheckFile(media.border)
    CheckFile(media.swipe)
end

-- Verify every step id in STEP_IDS is in IconSkins Host SHAPES.
local hostShapes = {}
for _, id in ipairs(env.MSUF_HostAPI.GetIconSkins().SHAPES) do hostShapes[id] = true end
for family, steps in pairs(Shape.STEP_IDS) do
    for strength = 1, 5 do
        for lean = 1, 2 do
            local id = steps[strength][lean]
            assert(hostShapes[id], family .. " step " .. strength .. " lean " .. lean .. " missing from Host SHAPES: " .. id)
            checks = checks + 1
        end
    end
end

-- Check every rounded clean mask/edge (1-5) and every slanted bar mask/edge (1-5 x 6 directions).
local Surface, Kit = ns.RoundedSurface, ns.RoundedSurfaceKit
local directions = { "RIGHT_DOWN", "RIGHT_UP", "LEFT_DOWN", "LEFT_UP", "BOTH_DOWN", "BOTH_UP" }
env.MSUF_InitProfiles()
local db = env.MSUF_DB
for strength = 1, 5 do
    db.bars.roundedCornerStrength = strength
    local rMask, rEdge = Surface.ResolveMedia()
    CheckFile(rMask)
    CheckFile(rEdge)
    db.bars.slantedBarStrength = strength
    Kit.UpdateSlantedBarState()
    for _, dir in ipairs(directions) do
        local sMask, sEdge = Surface.ResolveSlantedMedia(nil, { slantedBarDirection = dir })
        CheckFile(sMask)
        CheckFile(sEdge)
    end
end

-- Golden: every SV fixture resolves to the original step-3 (no _s suffix) media names.
local fixtures = {
    "sv_anniversary_rev17.lua", "sv_era_rev15.lua", "sv_forever_beta_rev17.lua", "sv_mists_rev15.lua",
    "sv_pre6_feb.lua", "sv_pre6_mar.lua", "sv_ptr_rev13.lua", "sv_ptr_rev6.lua",
    "sv_retail_rev16_17.lua", "sv_tbcptr_rev14.lua", "sv_xptr_rev15.lua",
}
local function DeepCopy(v)
    if type(v) ~= "table" then return v end
    local copy = {}
    for k, val in pairs(v) do copy[k] = DeepCopy(val) end
    return copy
end
for _, name in ipairs(fixtures) do
    local fenv = setmetatable({ MSUF_FIXTURE_COPY = DeepCopy }, { __index = env })
    local chunk = assert(loadfile(root .. "/tools/fixtures/profiles/sv/" .. name))
    setfenv(chunk, fenv)
    chunk()
    local fdb = fenv.MSUF_DB or (fenv.MSUF_GlobalDB and fenv.MSUF_GlobalDB.profiles and fenv.MSUF_GlobalDB.profiles.Default)
    if fdb then
        local oldDB = env.MSUF_DB
        env.MSUF_DB = fdb
        Kit.UpdateSlantedBarState()
        local sMask, sEdge = Surface.ResolveSlantedMedia(nil, { slantedBarDirection = "RIGHT_DOWN" })
        assert(sMask:find("slanted_bar_mask%.png$"), name .. ": unexpected slanted mask " .. tostring(sMask))
        assert(sEdge:find("slanted_bar_edge%.png$"), name .. ": unexpected slanted edge " .. tostring(sEdge))
        assert(Surface.SlantStrength() == 3, name .. ": unexpected slant strength")
        env.MSUF_DB = oldDB
        checks = checks + 1
    end
end

print(("PASS shape_media_golden_smoke: %d checks (%s)"):format(checks, flavor))
