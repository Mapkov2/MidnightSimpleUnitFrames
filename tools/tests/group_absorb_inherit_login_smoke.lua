-- A group that uses its saved bar style without an absorb choice of its own follows All frames, also after the next login.
--   lua5.1 tools/tests/group_absorb_inherit_login_smoke.lua <repoRoot> <flavor>
local root, flavor = (arg[1] or "."):gsub("/$", ""), arg[2] or "Mainline"
local Corpus = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local function Login(saved)
    local w = Corpus.NewWorld(root, flavor, "Tester-Realm")
    Corpus.Login(w, saved or {}, true)
    w.core.GF.EnsureDB()
    return w
end
local function Copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = Copy(v) end
    return out
end
local function Shown(w, kind)
    local GF = w.core.GF
    GF.InvalidateConfCache()
    return GF.CompileSpecFromConf(kind, GF.GetConf(kind), 5).prediction
end
local w = Login()
local db = w.env.MSUF_DB
db.general.enableAbsorbBar, db.general.absorbTextMode = false, 1
db.general.healAbsorbEnabled = false
db.gf_raid.healAbsorbEnabled = true
-- Party and Mythic only open the saved bar style; the raid turned its own absorb bar on.
db.gf_party.hlOverride, db.gf_mythicraid.hlOverride = true, true
db.gf_raid.hlOverride, db.gf_raid.enableAbsorbBar, db.gf_raid.absorbTextMode = true, true, 2
local function Check(world, when)
    for kind, expected in pairs({ party = false, mythicraid = false, raid = true }) do
        local prediction = Shown(world, kind)
        assert((prediction.healAbsorb == true) == expected, flavor .. " " .. kind .. " inherited the wrong heal absorb at " .. when)
        assert(prediction.absorb == expected,
            ("%s, %s: the %s absorb bar is %s"):format(flavor, when, kind, expected and "gone" or "back"))
    end
end
Check(w, "before the login")
for pass = 1, 2 do
    w:FireEvent("PLAYER_LOGOUT")
    w = Login({ MSUF_DB = Copy(rawget(w.env, "MSUF_DB")), MSUF_GlobalDB = Copy(w.env.MSUF_GlobalDB) })
    Check(w, "login " .. pass)
end
-- A later change in All frames still reaches the groups without their own choice.
db = w.env.MSUF_DB
db.general.enableAbsorbBar, db.general.absorbTextMode = true, 2
w.core.GF.RepairGroupDB(db)
assert(Shown(w, "party").absorb == true, flavor .. ": the party no longer follows All frames")
-- A value that was reset to All frames is not written back by the next repair either.
db.general.healAbsorbEnabled = false
w.core.GF.RepairGroupDB(db)
assert(db.gf_party.healAbsorbEnabled == nil and Shown(w, "party").healAbsorb ~= true,
    flavor .. ": the repair turned heal absorbs back on")
db.general.healAbsorbEnabled = true
db.gf_mythicraid.healAbsorbEnabled = false
w.core.GF.RepairGroupDB(db)
assert(db.gf_party.healAbsorbEnabled == nil and Shown(w, "party").healAbsorb == true,
    flavor .. ": the repair turned an inherited off into a local off")
assert(db.gf_mythicraid.healAbsorbEnabled == false and Shown(w, "mythicraid").healAbsorb ~= true,
    flavor .. ": a saved off was replaced with the shared on")
print("PASS " .. flavor .. ": groups follow the shared absorb switches across logins")
