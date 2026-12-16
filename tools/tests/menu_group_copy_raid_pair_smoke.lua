-- Group Copy To into Raid or Mythic Raid keeps their shared aura set whole: the copied style, filters and blacklist reach the
-- partner row too (the menu reads both through gf_raid), the partner keeps its own lane layout, a copy between the two pair
-- members changes neither source, undo restores both rows, and Sync look to all groups ends as before.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor)
local M, env, core = mw.M, mw.env, mw.core
assert(M.Open("home"))
mw:RunTimers()
local db = env.MSUF_DB
local Model = core.MSUF_Auras3.MenuModel
local GP = M.GroupPage

local function Seed(key, spell, token, stack, max)
    db[key] = db[key] or {}
    db[key].auras = {
        renderer = "CUSTOM", dynamicScale = spell == "111",
        buff = { stackSize = stack, max = max, filterToken = token },
        debuff = { stackSize = stack, max = max, filterToken = token, hideBlizzardHidden = spell == "111",
            blacklist = { spells = { [spell] = true } } },
    }
end
local function Row(key) return db[key].auras end
local function Shown(scope)
    local out = {}
    for _, entry in ipairs(Model.GroupBlacklistEntries(scope, "debuff")) do out[#out + 1] = entry.value end
    return table.concat(out, ",")
end
local function Stored(key)
    local out = {}
    for spell, on in pairs(Row(key).debuff.blacklist.spells) do if on then out[#out + 1] = spell end end
    return table.concat(out, ",")
end
local function Reset()
    Seed("gf_party", "111", "Player", 14, 2)
    Seed("gf_raid", "222", "ALL", 10, 3)
    Seed("gf_mythicraid", "222", "ALL", 10, 5)
end
local function Pair(why)
    local raid, mythic = Row("gf_raid"), Row("gf_mythicraid")
    for _, lane in ipairs({ "buff", "debuff" }) do
        assert(raid[lane].stackSize == mythic[lane].stackSize and raid[lane].filterToken == mythic[lane].filterToken,
            flavor .. ": " .. why .. ": the " .. lane .. " style or filter split")
    end
    assert(raid.dynamicScale == mythic.dynamicScale and raid.debuff.hideBlizzardHidden == mythic.debuff.hideBlizzardHidden,
        flavor .. ": " .. why .. ": the shared root or filter split")
    assert(Shown("mythicraid") == Stored("gf_mythicraid") and Stored("gf_raid") == Stored("gf_mythicraid"),
        flavor .. ": " .. why .. ": Mythic Raid shows " .. Shown("mythicraid") .. " but blocks " .. Stored("gf_mythicraid"))
end

-- Party to Raid with the default categories plus Aura Options; then Party to Mythic Raid with Aura Style only.
Reset()
M.CheckpointHistory()
local scopes = GP.NewGFCopyScopes()
scopes.auras = true
assert(M.RunWithHistory("Copy Group Settings", "group:copy:party:raid", function() return GP.CopyGroupSettings("party", "raid", scopes) end))
Pair("copy to Raid")
assert(Stored("gf_mythicraid") == "111" and Row("gf_mythicraid").debuff.max == 5 and Row("gf_mythicraid").buff.max == 5,
    flavor .. ": the copy to Raid did not reach Mythic Raid, or moved its own layout")
assert(M.Undo(), flavor .. ": the copy has no undo step")
assert(Stored("gf_raid") == "222" and Stored("gf_mythicraid") == "222" and Row("gf_mythicraid").debuff.stackSize == 10,
    flavor .. ": undo did not restore both raid rows")
Reset()
assert(GP.CopyGroupSettings("party", "mythicraid", { aurastyle = true }))
Pair("style copy to Mythic Raid")
assert(Row("gf_raid").debuff.stackSize == 14 and Row("gf_raid").debuff.max == 3 and Stored("gf_raid") == "222",
    flavor .. ": a style copy changed more than the style of Raid")

-- Raid to Mythic Raid: the source is the partner, so Raid stays exactly as it was.
Reset()
Row("gf_raid").debuff.stackSize = 12
assert(GP.CopyGroupSettings("raid", "mythicraid", { auras = true, aurastyle = true }))
assert(Row("gf_raid").debuff.max == 3 and Row("gf_raid").debuff.stackSize == 12, flavor .. ": a copy to Mythic Raid rewrote its Raid source")
Pair("copy from Raid")

-- Sync look to all groups writes every row from the source: the pair ends equal to the source's shared set.
Reset()
assert(GP.SyncLookToAllGroups("party"))
Pair("sync look")
assert(Stored("gf_raid") == "111" and Row("gf_raid").debuff.stackSize == 14, flavor .. ": sync look lost its result")
print("menu_group_copy_raid_pair_smoke: PASS (" .. flavor .. ": copy to Raid/Mythic Raid, pair source, undo, sync look)")
