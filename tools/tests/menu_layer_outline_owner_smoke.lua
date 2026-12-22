-- menu_layer_outline_owner_smoke.lua <repoRoot> [flavor]
--
-- A group Frame Outline layer or strata edit in the Layer Overview owns that one key, like every other bar
-- writer. It never turns on the group's whole Custom settings switch, and a saved switch stays as it is.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MW.Open(root, flavor)
mw:Fire("PLAYER_LOGIN")
local M, env, core = mw.M, mw.env, mw.core
assert(M.Open("uf_player") ~= false, "the menu did not open")
mw:RunTimers()

local db, Owned = env.MSUF_DB, core.UF.BarKeyOwned
local function Row(id)
    for _, row in ipairs(M.CollectLayerOverviewRows()) do
        if row.id == id then return row end
    end
    error("no layer row " .. id)
end
local function Fresh(key, hl)
    db[key] = db[key] or {}
    db[key].hlOverride, db[key].barStyle = hl, nil
end

for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do Fresh(key, false) end
assert(M.LayerOverview.SetLayerValue(Row("bars.gf_party.barOutlineLayer"), 5), "the party layer edit was refused")
-- The strata rows carry the same edit as the provider emits them.
local strata = { id = "bars.gf_raid.barOutlineStrata", label = "Frame Outline", strata = "AUTO", edit = { kind = "bar-outline", scope = "gf_raid" } }
assert(M.LayerOverview.SetStrataValue(strata, "HIGH"), "the raid strata edit was refused")
mw:RunTimers()
assert(db.gf_party.hlOverride ~= true, "a party layer edit turned on the whole Custom settings switch")
assert(Owned(db.gf_party, "barOutlineLayer") and db.gf_party.barOutlineLayer == 5, "the party layer is not owned")
assert(not Owned(db.gf_party, "absorbBarTexture"), "a party layer edit took over other bar keys")
for _, key in ipairs({ "gf_raid", "gf_mythicraid" }) do
    assert(db[key].hlOverride ~= true, key .. ": a strata edit turned on the whole Custom settings switch")
    assert(Owned(db[key], "barOutlineStrata") and db[key].barOutlineStrata == "HIGH", key .. ": the strata is not owned")
    assert(not Owned(db[key], "absorbBarTexture"), key .. ": a strata edit took over other bar keys")
end

Fresh("gf_party", true)
assert(M.LayerOverview.SetLayerValue(Row("bars.gf_party.barOutlineLayer"), 7), "the second party edit was refused")
assert(db.gf_party.hlOverride == true and Owned(db.gf_party, "absorbBarTexture"), "a saved Custom settings switch was changed")

-- The live unit frame follows a layer edit of All frames and of its own row at once, without a second request.
assert(core.UF.Factory.SpawnAll(), "the unit frames did not spawn")
mw:RunTimers()
local frame = assert(core.UF.frames.player)
local overlay = assert(frame.MSUFBorderOverlay, "the player frame has no outline")
for _, case in ipairs({ { "shared", 14 }, { "player", 20 } }) do
    local before = overlay:GetFrameLevel()
    assert(M.LayerOverview.SetLayerValue(Row("bars." .. case[1] .. ".barOutlineLayer"), case[2]), case[1] .. ": the layer edit was refused")
    mw:RunTimers()
    local level = overlay:GetFrameLevel()
    assert(frame.MSUFSpec.border.layer == case[2] and level > before, case[1] .. ": the live outline kept its old level " .. before)
    M.ApplyService.RequestBarOutline("CONTROL", case[1])
    mw:RunTimers()
    assert(overlay:GetFrameLevel() == level, case[1] .. ": the edit left work for a later outline refresh")
end

print("menu_layer_outline_owner_smoke (" .. flavor .. "): ok")
