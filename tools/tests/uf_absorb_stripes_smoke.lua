-- "Blizzard Absorb" draws Blizzard's shield: Shield-Fill under the tiled
-- Shield-Overlay stripes, which share the fill's opacity. Other textures draw
-- no stripes. Usage: lua uf_absorb_stripes_smoke.lua <repoRoot> <flavor>
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local World = dofile(root .. "/tools/tests/health_tick_world.lua")
local w = World.New(root, arg[2] or "Mainline")
local Prediction = w.core.UF.elements.Prediction

for _, frame in ipairs({ w.single, w.group }) do
    local spec = frame.MSUFSpec
    spec.prediction.absorb = true
    spec.prediction.absorbTexture = "Blizzard Absorb"
    Prediction.Apply(frame, spec)
    local bar = frame.absorbBar
    local stripes = assert(bar and bar._msufFillOverlay, "absorb bar has no stripe layer")
    assert(bar._msufTexture == "Interface\\RaidFrame\\Shield-Fill", "Blizzard Absorb resolved to " .. tostring(bar._msufTexture))
    assert(stripes:IsShown(), "Blizzard Absorb drew no stripes")

    w.core.UF.elements.Alpha.ApplyPredictionFills(frame, spec, true)
    local fill = bar:GetStatusBarTexture()
    assert(fill._msufAlphaPrediction ~= nil and stripes._msufAlphaPrediction == fill._msufAlphaPrediction,
        "stripes did not take the fill's opacity")

    spec.prediction.absorbTexture = "Solid"
    Prediction.Apply(frame, spec)
    assert(not stripes:IsShown(), "stripes stayed on another absorb texture")
end
print("uf_absorb_stripes_smoke: ok")
