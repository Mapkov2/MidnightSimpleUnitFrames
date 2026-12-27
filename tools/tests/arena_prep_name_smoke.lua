-- arena_prep_name_smoke.lua <repoRoot> <flavor>
-- The preparation room writes the opponent's spec into the arena name. A name the player switched off must be gone
-- when the match starts: out of combat, first seen in combat, and hidden and shown again in combat.
local root = assert(arg and arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local RETAIL = flavor == "Mainline"
local WAITING, ENGAGED = 1, 3

local function Room(showName, delegate)
    local world = World.New(root, flavor)
    local env, core = world.env, world.core
    local label = flavor .. (delegate and " delegate" or " plain") .. (showName and " name on: " or " name off: ")
    local live, state = { player = true }, WAITING
    env.UnitExists = function(unit) return live[unit] == true end
    env.UnitName = function(unit) return live[unit] and "Real_" .. unit or nil end
    env.UnitGUID = function(unit) return live[unit] and "Player-1-" .. unit or nil end
    env.UnitIsConnected = env.UnitExists
    env.UnitClass = function() return "Mage", "MAGE", 8 end
    env.UnitRace = function() return "Orc", "Orc", 2 end
    env.UnitPowerType = function() return 0, "MANA" end
    env.UnitLevel = function() return 80 end
    env.UnitEffectiveLevel = env.UnitLevel
    for _, name in ipairs({ "UnitPower", "UnitPowerMax", "UnitPowerPercent", "UnitHealth", "UnitHealthMax", "UnitHealthPercent",
        "UnitGetTotalAbsorbs", "UnitGetIncomingHeals", "UnitGetTotalHealAbsorbs" }) do
        env[name] = function() return 100 end
    end
    env.TotemFrame, env.MAX_BOSS_FRAMES = false, 5
    env.GetNumArenaOpponentSpecs = function() return 2 end
    env.GetArenaOpponentSpec = function() return 64, 2 end
    env.GetSpecializationInfoByID = function() return 64, "Frost", "", 1, "DAMAGER", "MAGE", "Mage" end
    env.IsActiveBattlefieldArena = function() return true end
    -- Only Retail announces the match state; elsewhere the first opponent update starts the match.
    rawset(env, "C_EventUtils", { IsEventValid = function(event) return RETAIL or event ~= "PVP_MATCH_STATE_CHANGED" end })
    rawset(env, "UnitFrameUtil", delegate and {
        UpdateArenaOpponentSpecDisplay = function(elements)
            if elements.specNameText then elements.specNameText:SetText("Frost") end
            return true
        end,
        UpdateArenaOpponentSpecDisplayName = function(text) text:SetText("Frost") end,
    } or nil)
    world:Boot()
    local failure = world:FirstFailure()
    assert(not failure, failure and failure.file .. ": " .. failure.message)
    -- Fresh tables: the world's own are stubs every world shares.
    rawset(env, "Enum", setmetatable({ PvPMatchState = { Waiting = WAITING, StartUp = 2, Engaged = ENGAGED } }, { __index = env.Enum }))
    rawset(env, "C_PvP", RETAIL and {
        IsMatchConsideredArena = function() return true end,
        GetActiveMatchState = function() return state end,
        IsMatchActive = function() return state == ENGAGED end,
        IsMatchComplete = function() return false end,
        RequestCrowdControlSpell = function() end,
    } or nil)
    for _, unit in ipairs(core.UF.unitOrder) do env[core.UF.FrameName(unit)] = false end
    core.PublicGlobals.MSUF_InitProfiles()
    env.MSUF_DB.arena.enabled, env.MSUF_DB.arena.showName = true, true
    core.UF.Factory.SpawnAll()
    env.MSUF_DB.arena.showName = showName
    core.UF.Config.Refresh()
    core.UF.Apply("arena")

    local room = { env = env, frame = core.UF.frames.arena1, world = world }
    function room.Settle()
        for _ = 1, 16 do
            world.widgets:RunTimers(600)
            local tick = core.Scheduler.frame:GetScript("OnUpdate")
            if not tick then return end
            tick(core.Scheduler.frame, 0.016)
        end
    end
    function room.Fire(...) world:FireEvent(...); room.Settle() end
    function room.Engage()
        state = ENGAGED
        if RETAIL then room.Fire("PVP_MATCH_STATE_CHANGED") end
    end
    function room.Seen()
        live.arena1 = true
        room.frame:Show() -- the secure unit watch
        room.Fire("ARENA_OPPONENT_UPDATE", "arena1", "seen")
    end
    function room.Expect(when)
        local text = room.frame.nameText
        assert(room.frame:IsShown(), label .. "the opponent frame is hidden " .. when)
        assert((text:IsShown() == true) == showName, label .. (showName and "the name is missing " or "the switched-off name shows ")
            .. when .. " (" .. tostring(text:GetText()) .. ")")
        assert(not showName or text:GetText() == "Real_arena1", label .. "the name still reads " .. tostring(text:GetText()) .. " " .. when)
    end
    room.Fire("PLAYER_ENTERING_WORLD", false, false)
    room.Fire("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
    assert(room.frame._msufArenaPrepForced == true and room.frame.nameText:IsShown() == true
        and room.frame.nameText:GetText():find("Frost", 1, true), label .. "the preparation room does not show the spec")
    return room
end

for _, delegate in ipairs(RETAIL and { true, false } or { false }) do
    for _, showName in ipairs({ true, false }) do
        local room = Room(showName, delegate)
        room.Engage()
        room.Seen()
        room.Expect("at match start")
        room.world:EnterCombat()
        room.frame:Hide()
        room.frame:Show()
        room.Settle()
        room.Expect("after hiding and showing again in combat")
        room.world:LeaveCombat()
        room.Settle()
        room.Expect("after that combat")

        room = Room(showName, delegate)
        room.world:EnterCombat()
        room.frame:Hide() -- the preparation driver only shows out of combat
        room.Engage()
        room.Seen()
        room.Expect("when the match starts in combat")
        room.world:LeaveCombat()
        room.Settle()
        room.Expect("after the combat the match started in")
    end
end
print("arena_prep_name_smoke: OK (" .. flavor .. ")")
