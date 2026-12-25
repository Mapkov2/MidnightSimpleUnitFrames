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
assert(db.gf_raid.hlOverride ~= true, "a raid strata edit turned on the whole Custom settings switch")
assert(Owned(db.gf_raid, "barOutlineStrata") and db.gf_raid.barOutlineStrata == "HIGH", "the raid strata is not owned")
assert(not Owned(db.gf_raid, "absorbBarTexture"), "a raid strata edit took over other bar keys")
assert(not Owned(db.gf_mythicraid, "barOutlineStrata"), "a raid strata edit reached Mythic Raid")

-- Raid and Mythic Raid are two rows with a value each: an edit of one leaves the other alone, in the Layer Overview and in the
-- outline popup. A client without Mythic Raid lists no such row.
local raid, mythic = db.gf_raid, db.gf_mythicraid
local supported = core.Client.SupportsGroupKind("mythicraid") == true
local anchor = env.CreateFrame("Frame", nil, env.UIParent)
local gear = M.AttachOutlineOverview(anchor, function() return "core.frame.gf_raid" end, true)
gear:GetScript("OnClick")(gear, "LeftButton")
local outlines
for _, panel in ipairs(mw.world.widgets.frames) do
    if panel.anchor == gear and panel.rows then outlines = panel.rows end
end
assert(outlines and (outlines["core.frame.gf_mythicraid"] ~= nil) == supported, "the outline popup lists the wrong raid sizes")
if supported then
    local function Reset()
        for entry, values in pairs({ [raid] = { 2, 2, "LOW", .1 }, [mythic] = { 9, 4, "MEDIUM", .7 } }) do
            entry.hlOverride = false
            entry.barStyle = { barOutlineLayer = true, barOutlineThickness = true, barOutlineStrata = true, barOutlineColorR = true }
            entry.barOutlineLayer, entry.barOutlineThickness, entry.barOutlineStrata, entry.barOutlineColorR = unpack(values)
        end
    end
    local function Pair(field) return tostring(raid[field]) .. "/" .. tostring(mythic[field]) end
    local function Expect(field, wanted, what)
        mw:RunTimers()
        assert(Pair(field) == wanted, what .. ": Raid/Mythic Raid " .. field .. " is " .. Pair(field) .. ", wanted " .. wanted)
    end
    Reset()
    assert(M.LayerOverview.SetLayerValue(Row("bars.gf_mythicraid.barOutlineLayer"), 10), "the mythic layer edit was refused")
    Expect("barOutlineLayer", "2/10", "a Mythic Raid layer edit")
    assert(M.LayerOverview.SetLayerValue(Row("bars.gf_raid.barOutlineLayer"), 3), "the raid layer edit was refused")
    Expect("barOutlineLayer", "3/10", "a Raid layer edit")
    strata.id, strata.edit.scope = "bars.gf_mythicraid.barOutlineStrata", "gf_mythicraid"
    assert(M.LayerOverview.SetStrataValue(strata, "HIGH"), "the mythic strata edit was refused")
    Expect("barOutlineStrata", "LOW/HIGH", "a Mythic Raid strata edit")
    local raidRow, mythicRow = outlines["core.frame.gf_raid"], outlines["core.frame.gf_mythicraid"]
    assert(raidRow.getWidth() == 2 and mythicRow.getWidth() == 4 and mythicRow.getColor() == .7, "the popup shows the other size's outline")
    raidRow.setWidth(5)
    raidRow.setColor(.2, .3, .4)
    Expect("barOutlineThickness", "5/4", "a Raid outline width")
    Expect("barOutlineColorR", "0.2/0.7", "a Raid outline color")
    mythicRow.setWidth(6)
    mythicRow.setColor(.5, .3, .4)
    Expect("barOutlineThickness", "5/6", "a Mythic Raid outline width")
    Expect("barOutlineColorR", "0.2/0.5", "a Mythic Raid outline color")
    raid.barStyle.barOutlineThickness = nil
    assert(not raidRow.batch() and mythicRow.batch(), "All outlines takes a raid size without its own width, or misses one with it")
end
-- The group's own outlines keep a color each as well: a row reads and writes the group it names.
for name, prefix in pairs({ border = "groupBorder", target = "target", focus = "hlFocusColor" }) do
    local field = prefix .. "R"
    db.gf_party[field], raid[field], mythic[field] = .1, .2, .3
    local row = outlines["core.group." .. name .. ".raid"]
    assert(row.getColor() == .2, "the Raid " .. name .. " row shows another group's color")
    row.setColor(.9, .1, .1)
    mw:RunTimers()
    assert(db.gf_party[field] == .1 and raid[field] == .9 and mythic[field] == .3, "a Raid " .. name .. " color reached another group")
end
M.CloseOutlineOverview()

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
