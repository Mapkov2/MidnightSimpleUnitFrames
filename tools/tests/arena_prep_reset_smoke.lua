-- The preparation room shows the next opponents alone: nothing of the round before stays on their frames.
--   lua5.1 tools/tests/arena_prep_reset_smoke.lua <repoRoot> <flavor> [pew] [delegate] [secret]
-- pew: a loading screen between two matches. delegate, secret: Blizzard's own spec display, secret unit values.
local root, client = (arg[1] or "."):gsub("/$", ""), arg[2] or "Mainline"
local opt = {}
for i = 3, #arg do opt[arg[i]] = true end
local secrets = assert(loadfile(root .. "/tools/tests/classpower_secrets.lua"))()
secrets.Install()
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, client)
local env, core = world.env, world.core
local M = world.widgets.Methods
local retail = client == "Mainline"

local live = { player = { hp = 1000, level = 80, class = "MAGE" } }
local function U(u) return type(u) == "string" and live[u] or nil end
local function N(v) if opt.secret then return secrets.New("number") end return v end
env.issecretvalue = secrets.IsSecret
env.MAX_BOSS_FRAMES, env.TotemFrame = 5, false
env.UnitExists = function(u) return U(u) ~= nil end
env.UnitGUID = function(u) return U(u) and (U(u).guid or "Player-1-" .. u) end
env.UnitName = function(u) return U(u) and (U(u).name or u) or nil end
env.UnitClass = function(u) if U(u) then return U(u).class, U(u).class, 1 end end
env.UnitIsPlayer = function(u) return U(u) ~= nil end
env.UnitIsConnected = function(u) return U(u) ~= nil end
env.UnitHealth = function(u) return U(u) and N(U(u).hp) or 0 end
env.UnitHealthMax = function(u) return U(u) and N(1000) or 0 end
env.UnitHealthPercent = function(u) return U(u) and N(U(u).hp / 10) or 0 end
env.UnitHealthMissing = function(u) return U(u) and N(1000 - U(u).hp) or 0 end
env.UnitPower = function(u) return U(u) and N(50) or 0 end
env.UnitPowerMax = function(u) return U(u) and N(100) or 0 end
env.UnitPowerPercent = function(u) return U(u) and N(50) or 0 end
env.UnitPowerType = function() return 0, "MANA" end
env.UnitIsDead = function(u) return U(u) ~= nil and U(u).hp == 0 end
env.UnitIsDeadOrGhost = env.UnitIsDead
env.UnitIsGhost = function() return false end
env.UnitIsAFK, env.UnitIsDND = env.UnitIsGhost, env.UnitIsGhost
env.UnitLevel = function(u) return U(u) and U(u).level or 0 end
env.UnitEffectiveLevel = env.UnitLevel
env.UnitGetTotalAbsorbs = function(u) return U(u) and N(U(u).absorb or 0) or 0 end
env.UnitGetTotalHealAbsorbs = function() return 0 end
env.UnitGetIncomingHeals = function() return 0 end
env.CreateUnitHealPredictionCalculator = false
env.UnitCastingInfo, env.UnitChannelInfo = function() end, function() end
env.AbbreviateNumbers, env.AbbreviateLargeNumbers, env.BreakUpLargeNumbers = tostring, tostring, tostring

M.SetFormattedText = function(self, f) self.text = f end -- a secret cannot be formatted here
local specs, state, inArena = 0, 0, false
env.Enum = setmetatable({ PvPMatchState = { Inactive = 0, Waiting = 1, StartUp = 2, Engaged = 3, PostRound = 4, Complete = 5 },
    PowerType = { Mana = 0, Rage = 1, Energy = 3, ComboPoints = 4 } }, { __index = function() return World.Stub end })
env.GetNumArenaOpponentSpecs = function() return specs end
env.GetArenaOpponentSpec = function(i) if i <= specs then return 60 + i, 2 end return 0 end
env.GetSpecializationInfoByID = function(id) return id, "Spec" .. id, "", 1, "DAMAGER", "MAGE", "Mage" end
env.IsActiveBattlefieldArena = function() return inArena end
env.IsInInstance = function() return inArena, inArena and "arena" or "none" end
if retail then
    env.C_EventUtils = { IsEventValid = function() return true end }
    env.C_PvP = setmetatable({ IsMatchConsideredArena = function() return inArena end,
        GetActiveMatchState = function() return state end }, { __index = function() return World.Stub end })
else
    env.C_EventUtils = { IsEventValid = function(e) return e ~= "PVP_MATCH_STATE_CHANGED" end }
    env.C_PvP = { }
end
if opt.delegate then
    env.UnitFrameUtil = {
        UpdateArenaOpponentSpecDisplay = function(el) if el.barTexture then el.barTexture:SetVertexColor(0.2, 0.7, 0.9) end end,
        UpdateArenaOpponentSpecDisplayName = function(fs, i) fs:SetText("SpecDelegate" .. i) end }
end

-- The unit watch and the visibility driver answer at once, with the OnShow and OnHide they bring.
local function Arena(f) return type(f.MSUFUnitKey) == "string" and f.MSUFUnitKey:match("^arena%d$") end
local function Flip(f, shown)
    local was = f.shown == true
    f.shown = shown
    if was ~= shown and f.scripts and Arena(f) then
        local h = f.scripts[shown and "OnShow" or "OnHide"]
        if h then h(f) end
    end
end
M.Show = function(f) Flip(f, true) end
M.Hide = function(f) Flip(f, false) end
M.SetShown = function(f, s) Flip(f, s and true or false) end
local watch, driver = {}, {}
local function Resolve(f)
    if driver[f] then
        for clause in (driver[f] .. ";"):gmatch("%s*(.-);") do
            local cond, action = clause:match("^%[(.-)%]%s*(%a+)$")
            if not cond then cond, action = "", clause end
            local ok = true
            for c in cond:gmatch("[^,]+") do
                if c == "nocombat" then ok = ok and not env.InCombatLockdown()
                elseif c == "exists" then ok = ok and U(cond:match("@(%w+)")) ~= nil end
            end
            if ok then return Flip(f, action == "show") end
        end
    elseif watch[f] then Flip(f, U(f.attributes.unit) ~= nil) end
end
env.RegisterUnitWatch = function(f) watch[f] = true Resolve(f) end
env.UnregisterUnitWatch = function(f) watch[f] = nil end
env.UnitWatchRegistered = function(f) return watch[f] == true end
env.RegisterStateDriver = function(f, _, e) driver[f] = e Resolve(f) end
env.UnregisterStateDriver = function(f) driver[f] = nil end
local function Settle()
    for f in pairs(watch) do Resolve(f) end
    for f in pairs(driver) do Resolve(f) end
    for _ = 1, 12 do
        world.widgets:RunTimers(50)
        local s = core.Scheduler and core.Scheduler.frame
        local tick = s and s:GetScript("OnUpdate")
        if tick then tick(s, 0.02) end
    end
end

world:Boot()
local fail = world:FirstFailure()
assert(not fail, fail and (fail.file .. ": " .. fail.message))
for _, unit in ipairs(core.UF.unitOrder) do env[core.UF.FrameName(unit)] = false end
;(core.PublicGlobals.MSUF_InitProfiles or env.MSUF_InitProfiles)()
local db = env.MSUF_DB
db.arena.showLevelIndicator = true
core.UF.Factory.SpawnAll()
core.ExportPublic("MSUF_GF_PredictionSync", true)
Settle()
local F = core.UF.frames

local function UnitEvent(unit, event, ...)
    local f = F[unit]
    if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, unit, ...) end
end
local function Prep()
    state, specs = 2, 3
    if retail then world:FireEvent("PVP_MATCH_STATE_CHANGED") end
    world:FireEvent("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
    Settle()
end
local function Start(round)
    for i = 1, 3 do
        live["arena" .. i] = { hp = 1000, level = 78 + i, class = "ROGUE", absorb = 0, guid = "P" .. round .. i, name = "G" .. round .. i }
        world:FireEvent("ARENA_OPPONENT_UPDATE", "arena" .. i, "seen")
    end
    state = 3
    if retail then world:FireEvent("PVP_MATCH_STATE_CHANGED") end
    Settle()
end

local function Left(frame)
    local out = {}
    local state, level = frame.statusIndicatorText, frame.levelText
    if state and state.shown and (state.text or "") ~= "" then out[#out + 1] = "state text " .. tostring(state.text) end
    if level and level.shown and (level.text or "") ~= "" then out[#out + 1] = "level " .. tostring(level.text) end
    local absorb = frame.absorbBar
    if absorb and absorb.shown and absorb.alpha ~= 0 then out[#out + 1] = "an absorb bar" end
    return table.concat(out, ", ")
end
local function CheckPrep(round)
    for i = 1, 3 do
        local frame = F["arena" .. i]
        assert(frame.shown, round .. ": arena" .. i .. " is hidden")
        local label = frame._msufArenaPrepLabel
        assert(label and label.shown and tostring(label.text):find("^Spec"), round .. ": arena" .. i .. " shows no spec")
        assert(Left(frame) == "", ("%s: arena%d still shows %s"):format(round, i, Left(frame)))
    end
end
inArena = true
world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
Prep()
CheckPrep("first preparation")
Start(1)
world:EnterCombat()
live.arena2.absorb, live.arena2.hp = 300, 600
UnitEvent("arena2", "UNIT_HEALTH")
UnitEvent("arena2", "UNIT_ABSORB_AMOUNT_CHANGED")
live.arena1.hp = 0
UnitEvent("arena1", "UNIT_HEALTH")
UnitEvent("arena1", "UNIT_FLAGS")
Settle()
assert(Left(F.arena1):find("state text"), "the dead opponent shows no state text")
assert(Left(F.arena2):find("absorb"), "the shielded opponent shows no absorb bar")
world:LeaveCombat()
state = 4
if retail then world:FireEvent("PVP_MATCH_STATE_CHANGED") end
for i = 1, 3 do
    live["arena" .. i] = nil
    world:FireEvent("ARENA_OPPONENT_UPDATE", "arena" .. i, "cleared")
end
Settle()
if opt.pew then
    inArena, state, specs = false, 0, 0
    world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
    Settle()
    inArena = true
    world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
    Settle()
end
Prep()
CheckPrep("second preparation")
Start(2)
for i = 1, 3 do
    local frame = F["arena" .. i]
    assert(not (frame._msufArenaPrepLabel and frame._msufArenaPrepLabel.shown), "the spec label outlives the preparation")
    assert(Left(frame):find("level " .. (78 + i), 1, true), "arena" .. i .. " shows no level in the match")
    assert(not Left(frame):find("state text"), "arena" .. i .. " shows " .. Left(frame))
end
print("PASS " .. client .. ": the preparation room starts from clean frames")
