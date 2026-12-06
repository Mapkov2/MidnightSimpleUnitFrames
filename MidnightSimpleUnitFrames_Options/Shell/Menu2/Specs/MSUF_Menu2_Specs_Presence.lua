local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs

-- List switches of a unit's parts, answered from the saved keys. Every switch listed here is locked while its
-- frame is turned off; the Whole frame switch is the one that stays reachable. A switch that needs more than its
-- saved bool reads it here (castbar backend, portrait mode). Writes stay on the page row until its spec exists
-- (see the row spec's `row` field: Specs/MSUF_Menu2_Specs_Alpha.lua).
local function FrameOn(unit) return M.UnitPage.FrameEnabled(unit) end

for _, key in ipairs({
    "unit.castbar.show_target_name\031spell",
    "unit.castbar.feature.msuf2_castbar_icon\031icon",
    "unit.castbar.feature.msuf2_castbar_text\031spell",
    "unit.castbar.feature.msuf2_castbar_time\031time",
}) do
    Specs.AddPresence(key, { enabled = FrameOn })
end
-- The aura lane and container switches write through the Schema row their own row spec declares (fromRow: Specs.Access).
for _, key in ipairs({
    "auras.unit-workspace.lane.buff.layout.visible\031buff_layout",
    "auras.unit-workspace.lane.debuff.layout.visible\031debuff_layout",
    "auras.custom-container.setup.enabled\031custom1_setup",
    "auras.custom-container.setup.enabled\031custom2_setup",
    "auras.custom-container.setup.enabled\031custom3_setup",
    "auras.custom-container.target-dots.enabled\031custom4_setup",
}) do
    Specs.AddPresence(key, { enabled = FrameOn, fromRow = true })
end

-- The two dispel master switches write through the Schema row their own row spec declares (fromRow: Specs.Access); the 7.0
-- page that first drew them is gone.
for _, key in ipairs({ "unit.dispel.overlay.enabled", "unit.dispel.symbol.enabled" }) do
    Specs.AddPresence(key, { enabled = FrameOn, fromRow = true })
end

Specs.AddPresence("unit.castbar.enabled", { enabled = FrameOn, read = function(unit)
    local UP = M.UnitPage
    local frameOff = unit == "player" and not UP.ReadBool(unit, "enabled", true)
    return MSUF.Castbars.Backend.Resolve(unit, UP.GetGeneral(), frameOff) ~= "HIDE"
end })
Specs.AddPresence("unit.portrait.enabled", { enabled = FrameOn, fromRow = true, read = function(unit)
    return M.UnitPage.NormalizePortrait(unit) ~= "OFF"
end })
