-- "Reset this group" on Raid or Mythic Raid keeps their shared aura set whole: the partner row takes the reset style, filters
-- and blacklist (the menu reads both through gf_raid), keeps its own lane layout, and one undo restores both rows. The
-- shared Raid Manager choice survives the reset of one group.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor)
local M, env, core = mw.M, mw.env, mw.core
assert(M.Open("home"))
mw:RunTimers()
local db = env.MSUF_DB
local Model = core.MSUF_Auras3.MenuModel

-- One header button serves every tab. Its tooltip must follow the current action in both directions.
do
    local line, owner
    local oldOwner, oldLine = env.GameTooltip.SetOwner, env.GameTooltip.AddLine
    local oldGet, oldHide = env.GameTooltip.GetOwner, env.GameTooltip.Hide
    env.GameTooltip.SetOwner = function(_, frame) owner = frame end
    env.GameTooltip.GetOwner = function() return owner end
    env.GameTooltip.Hide = function() owner = nil end
    env.GameTooltip.AddLine = function(_, text) line = text end
    for _, scope in ipairs({ "party", "raid", "party" }) do
        local ui = assert(M.GroupEditor.Open(scope))
        line = nil
        MenuWorld.FireScript(ui.headerSecondaryAction, "OnEnter")
        local expected = scope == "raid" and "Also resets shared auras for Raid and Mythic Raid."
            or "Resets only this group scope to defaults. Other group tabs stay unchanged."
        assert(line == expected, flavor .. " " .. scope .. " reset tooltip: " .. tostring(line))
        assert(owner == ui.headerSecondaryAction, "the reset tooltip uses the wrong owner")
        MenuWorld.FireScript(ui.headerSecondaryAction, "OnHide")
        assert(not owner, "hidden reset button kept its tooltip")
        owner = ui.head
        MenuWorld.FireScript(ui.headerSecondaryAction, "OnHide")
        assert(owner == ui.head, "hidden reset button closed another tooltip")
    end
    env.GameTooltip.SetOwner, env.GameTooltip.AddLine = oldOwner, oldLine
    env.GameTooltip.GetOwner, env.GameTooltip.Hide = oldGet, oldHide
end

local function Seed(key, max)
    db[key] = db[key] or {}
    db[key].auras = {
        buff = { stackSize = 10, max = max, filterToken = "ALL" },
        debuff = { stackSize = 10, max = max, filterToken = "ALL", blacklist = { spells = { ["222"] = true } } },
    }
end
local function Lane(key, lane) return type(db[key].auras) == "table" and db[key].auras[lane] or {} end
local function Shown(scope)
    local out = {}
    for _, entry in ipairs(Model.GroupBlacklistEntries(scope, "debuff")) do out[#out + 1] = entry.value end
    table.sort(out)
    return table.concat(out, ",")
end
local function Stored(key)
    local out = {}
    local list = type(Lane(key, "debuff").blacklist) == "table" and Lane(key, "debuff").blacklist.spells or {}
    for spell, on in pairs(list) do if on then out[#out + 1] = spell end end
    table.sort(out)
    return table.concat(out, ",")
end
local function Pair(why)
    for _, lane in ipairs({ "buff", "debuff" }) do
        assert(Lane("gf_raid", lane).stackSize == Lane("gf_mythicraid", lane).stackSize
            and Lane("gf_raid", lane).filterToken == Lane("gf_mythicraid", lane).filterToken,
            flavor .. ": " .. why .. ": the " .. lane .. " style or filter split")
    end
    assert(Shown("mythicraid") == Stored("gf_mythicraid") and Stored("gf_raid") == Stored("gf_mythicraid"),
        flavor .. ": " .. why .. ": Mythic Raid shows " .. Shown("mythicraid") .. " but blocks " .. Stored("gf_mythicraid"))
end
-- The factory rows: another blacklist and lane layout than the seeded ones.
core.MSUF_CreateFactoryDefaultProfile = function()
    local function Row(max)
        return { raidManagerMode = "AUTO", auras = {
            buff = { stackSize = 14, max = max, filterToken = "Player" },
            debuff = { stackSize = 14, max = max, filterToken = "Player", blacklist = { spells = { ["111"] = true } } },
        } }
    end
    return { gf_party = Row(6), gf_raid = Row(7), gf_mythicraid = Row(8) }
end
local accept
M.ShowPrompt = function(_, opts) accept = opts.onAccept end
local function ResetGroup(scope)
    local ui = assert(M.GroupEditor.Open(scope), "the group editor did not open")
    accept = nil
    ui.mod.adapter.HeaderSecondaryAction(scope).click()
    assert(accept, flavor .. ": Reset this group asked nothing")
    -- No timer drain: the group DB repair would migrate these minimal seeded rows.
    accept()
end

-- Without a Mythic Raid tab (Classic, Forever) only the Raid reset runs; it still mirrors into the gf_mythicraid row.
local offered = {}
for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do offered[entry.value] = true end
assert(offered.raid, flavor .. ": no Raid tab")
for _, scope in ipairs(offered.mythicraid and { "raid", "mythicraid" } or { "raid" }) do
    local partner = scope == "raid" and "gf_mythicraid" or "gf_raid"
    Seed("gf_raid", 3)
    Seed("gf_mythicraid", 5)
    M.CheckpointHistory()
    ResetGroup(scope)
    Pair("reset " .. scope)
    assert(Stored(partner) == "111", flavor .. ": the reset of " .. scope .. " left the old blacklist in " .. partner)
    assert(Lane(partner, "debuff").max == (scope == "raid" and 5 or 3), flavor .. ": the reset moved the lane layout of " .. partner)
    assert(M.Undo(), flavor .. ": the reset has no undo step")
    assert(Stored("gf_raid") == "222" and Stored("gf_mythicraid") == "222", flavor .. ": undo did not restore both raid rows")
end
-- Blizzard Raid Manager is one choice kept in all three rows: the reset of one group leaves it alone.
for _, scope in ipairs(offered.mythicraid and { "party", "raid", "mythicraid" } or { "party", "raid" }) do
    M.GroupPage.SetRaidManagerMode("SHOW")
    ResetGroup(scope)
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        assert(db[key].raidManagerMode == "SHOW", flavor .. ": reset " .. scope .. " changed the Raid Manager of " .. key
            .. " to " .. tostring(db[key].raidManagerMode))
    end
end
print("menu_group_reset_raid_pair_smoke: PASS (" .. flavor .. ": reset Raid" .. (offered.mythicraid and ", reset Mythic Raid" or "") .. ", undo)")
