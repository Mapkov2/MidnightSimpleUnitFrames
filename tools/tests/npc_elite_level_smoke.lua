-- On Forever a high-level elite can have a skull effective level while its real level is readable.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local World = dofile(root .. "/tools/tests/client_world.lua")
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
for _, flavor in ipairs({"Forever", "Mainline"}) do
    local world = World.New(root, flavor)
    local effective, actual, classification, boss, mana = -1, 60, "elite", false, false
    local env = world.env
    env.UnitEffectiveLevel = function(unit) return unit == "player" and 30 or effective end
    env.UnitLevel = function(unit) return unit == "player" and 30 or actual end
    env.UnitClassification = function() return classification end
    env.UnitIsBossMob = function() return boss end
    env.UnitIsLieutenant = function() return false end
    env.UnitSelectionType = function() return 0 end
    env.UnitHasPowerType = function() return mana end
    env.IsInInstance = function() return false end
    env.issecretvalue = Secrets.IsSecret
    world:Boot()
    assert(not world:FirstFailure(), "Core boot failed")
    local spec = { key = "target", health = { npcColorMode = "type" }, text = { npcColorMode = "type" } }
    local function Check(kind)
        for _, text in ipairs({true, false}) do
            local actualKind = world.core.UFBarTextCommon.UnitNPCKind({}, "target", spec, text)
            assert(actualKind == kind, flavor .. ": expected " .. kind .. ", got " .. tostring(actualKind))
        end
    end
    Check(flavor == "Forever" and "npcMelee" or "npcBoss")
    mana = true
    Check(flavor == "Forever" and "npcCaster" or "npcBoss")
    boss = true
    Check("npcBoss")
    boss, classification = false, "worldboss"
    Check("npcBoss")
    classification, actual = "elite", -1
    Check("npcBoss")
    actual = Secrets.New("number")
    local stop = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_BarsCommon.lua", { strict = true })
    Check("npcBoss")
    assert(#stop() == 0, "inspected a restricted level")
end
print("npc_elite_level_smoke: Forever high-level elites and Retail boss sentinel passed")
