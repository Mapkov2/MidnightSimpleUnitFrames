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
    local hp, reaction, deathReads, reactionReads = 1000, 2, 0, 0
    env.UnitExists = function(unit) return unit == "target" or unit == "player" end
    env.UnitIsConnected = function() return true end
    env.UnitIsPlayer = function(unit) return unit == "player" end
    env.UnitIsDeadOrGhost = function(unit)
        deathReads = deathReads + 1
        return unit == "target" and hp == 0
    end
    env.UnitIsDead = env.UnitIsDeadOrGhost
    env.UnitHealth = function() return hp end
    env.UnitHealthMax = function() return 1000 end
    env.UnitHealthPercent = function(_, _, curve) return hp / (curve and 10 or 1000) end
    env.UnitReaction = function()
        reactionReads = reactionReads + 1
        return reaction
    end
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

    -- A target acquired dead can revive with just a health event.
    actual, effective, classification = 30, 30, "normal"
    local UF = world.core.UF
    local target = env.CreateFrame("Button", nil, env.UIParent)
    target.MSUFUnitKey = "target"
    UF.frames.target = target
    UF.AttachFrame(target, { scope = "single" })
    local config = UF.Config
    local conf = config.GetUnitDB("target")
    conf.enabled, conf.healthColorMode = true, "class"
    config.GetDB().general.npcColorMode = "reaction"
    config.Refresh()
    UF.ApplySpec(target, config.GetSpec("target"), "MSUF_APPLY", true)
    local function HealthTick()
        target.scripts.OnEvent(target, "UNIT_HEALTH", "target")
    end
    for _, disposition in ipairs({ 2, 5, 4 }) do
        hp, reaction = 1000, disposition
        UF.RunLeanIdentity(target, "MSUF_UNIT_IDENTITY")
        local bar = target.hpBar
        local r, g, b = bar._msufStatusR, bar._msufStatusG, bar._msufStatusB
        hp = 0
        UF.RunLeanIdentity(target, "MSUF_UNIT_IDENTITY")
        assert(bar._msufStatusR == .35 and bar._msufStatusG == .35 and bar._msufStatusB == .35, "dead target was not grey")
        hp, deathReads, reactionReads = 850, 0, 0
        HealthTick()
        assert(bar._msufStatusR == r and bar._msufStatusG == g and bar._msufStatusB == b,
            flavor .. " revived NPC retained the dead color for reaction " .. reaction)
        assert(deathReads == 1 and reactionReads == 1, "revival must reuse the death read and resolve reaction once")
        hp = 900
        HealthTick()
        assert(deathReads == 1 and reactionReads == 1, "living target repeated status or reaction reads")
    end
end
print("npc_elite_level_smoke: Forever high-level elites, Retail boss sentinel and revived NPC colors passed")
