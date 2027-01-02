-- The preparation room shows the next opponents alone: no value, colour, sample or state that is not theirs.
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

M.SetFormattedText = function(self, f, ...) -- a secret cannot be formatted here
    for i = 1, select("#", ...) do if secrets.IsSecret((select(i, ...))) then self.text = f return end end
    self.text = f:format(...)
end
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
                elseif c == "exists" then ok = ok and U(cond:match("@(%w+)")) ~= nil
                elseif c == "petbattle" then ok = false end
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
-- The colour last given to the bar and its texture.
local function Paint(frame)
    local bar, out = frame.hpBar, {}
    for _, color in ipairs({ bar.color or {}, bar:GetStatusBarTexture().vertexColor or {} }) do
        for i = 1, 3 do out[#out + 1] = secrets.IsSecret(color[i]) and "secret" or tostring(color[i]) end
    end
    return table.concat(out, "/")
end
local prepPaint
local function Prep()
    state, specs = 2, 3
    if retail then world:FireEvent("PVP_MATCH_STATE_CHANGED") end
    world:FireEvent("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
    -- The class colour as the event paints it: the passes that a login or reload still has open run in Settle.
    if F.arena1._msufArenaPrepLabel then prepPaint = Paint(F.arena1) end
    Settle()
end
-- What a player sees: the region and every parent above it are shown.
local function Visible(region)
    while region do
        if not region.shown then return false end
        region = region.parent
    end
    return true
end
-- A shown value text carries the value of the opponent, not what was written before it came.
local function CheckValues(what, frame)
    for key, value in pairs({ hpTextRight = "^1000", powerTextRight = "^50" }) do
        local fs = frame[key]
        if fs and Visible(fs) and not opt.secret then
            assert(tostring(fs.text):find(value), ("%s: %s shows %s"):format(what, key, tostring(fs.text)))
        end
    end
end
local function Start(round)
    for i = 1, 3 do
        live["arena" .. i] = { hp = 1000, level = 78 + i, class = "ROGUE", absorb = 0, guid = "P" .. round .. i, name = "G" .. round .. i }
        world:FireEvent("ARENA_OPPONENT_UPDATE", "arena" .. i, "seen")
        CheckValues("match " .. round .. ", at the event of " .. i, F["arena" .. i])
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
local function Values(frame)
    local out = {}
    for _, key in ipairs({ "hpTextLeft", "hpTextCenter", "hpTextRight", "powerTextLeft", "powerTextCenter", "powerTextRight" }) do
        if frame[key] and Visible(frame[key]) then out[#out + 1] = key end
    end
    return table.concat(out, ", ")
end
local function CheckPrep(round)
    for i = 1, 3 do
        local frame = F["arena" .. i]
        assert(frame.shown, round .. ": arena" .. i .. " is hidden")
        local label = frame._msufArenaPrepLabel
        assert(label and label.shown and tostring(label.text):find("^Spec"), round .. ": arena" .. i .. " shows no spec")
        assert(Left(frame) == "", ("%s: arena%d still shows %s"):format(round, i, Left(frame)))
        assert(Values(frame) == "", ("%s: arena%d shows a value text without an opponent: %s"):format(round, i, Values(frame)))
        assert(Paint(frame) == prepPaint, ("%s: the bar of arena%d lost its class colour: %s, was %s"):format(round, i, Paint(frame), prepPaint))
        assert(frame.hpBar.minimum == 0 and frame.hpBar.maximum == 1 and frame.hpBar.value == 1, round .. ": arena" .. i .. " is not full")
    end
end
local function ApplyArena()
    core.UF.Config.Refresh()
    core.UF.Apply("arena")
    Settle()
end
-- The opponent is there: exactly the configured texts are back with its own values.
local function CheckLive(round, slots)
    for i = 1, 3 do
        local frame = F["arena" .. i]
        assert(Values(frame) == slots, ("%s: arena%d shows the texts '%s', expected '%s'"):format(round, i, Values(frame), slots))
        CheckValues(round, frame)
        assert(Visible(frame.nameText), round .. ": arena" .. i .. " shows no name")
    end
    if env.InCombatLockdown() then return end
    local before = Paint(F.arena1)
    ApplyArena()
    assert(Paint(F.arena1) == before, ("%s: the live colour was %s, an apply makes it %s"):format(round, before, Paint(F.arena1)))
end
inArena = true
world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
local getSpec = env.GetArenaOpponentSpec
if not opt.delegate then
    env.GetArenaOpponentSpec = function() return 0 end
    Prep()
    for i = 1, 3 do
        local frame = F["arena" .. i]
        assert(driver[frame] and Visible(frame), "the visibility driver does not show a slot without a known spec")
        assert(Values(frame) == "", ("a slot without a known spec shows the value text %s: %s"):format(Values(frame), tostring(frame.hpTextRight.text)))
    end
    env.GetArenaOpponentSpec = getSpec
end
Prep()
CheckPrep("first preparation")
Start(1)
CheckLive("first match", "hpTextRight")
local function Fight()
    live.arena2.absorb, live.arena2.hp = 300, 600
    UnitEvent("arena2", "UNIT_HEALTH")
    UnitEvent("arena2", "UNIT_ABSORB_AMOUNT_CHANGED")
    live.arena1.hp = 0
    UnitEvent("arena1", "UNIT_HEALTH")
    UnitEvent("arena1", "UNIT_FLAGS")
    Settle()
    assert(Left(F.arena1):find("state text"), "the dead opponent shows no state text")
    assert(Left(F.arena2):find("absorb"), "the shielded opponent shows no absorb bar")
end
local function End()
    state = 4
    if retail then world:FireEvent("PVP_MATCH_STATE_CHANGED") end
    for i = 1, 3 do
        live["arena" .. i] = nil
        world:FireEvent("ARENA_OPPONENT_UPDATE", "arena" .. i, "cleared")
    end
    Settle()
end
world:EnterCombat()
Fight()
world:LeaveCombat()
End()
if opt.pew then
    inArena, state, specs = false, 0, 0
    world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
    Settle()
    inArena = true
    world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
    Settle()
end
if client == "TBC" then
    local clear = core.UF.ClearUnitIdentity
    local clears = 0
    core.UF.ClearUnitIdentity = function(frame)
        clears = clears + 1
        return clear(frame)
    end
    env.GetArenaOpponentSpec = function() return 0 end
    Prep()
    local first = clears
    Prep()
    assert(clears == first, "repeated unknown specs cleared the same opponents again")
    env.GetArenaOpponentSpec, core.UF.ClearUnitIdentity = getSpec, clear
end
Prep()
CheckPrep("second preparation")
-- Nothing done in the room may bring values or the colour of a missing unit to the frames.
local function InRoom(what, change)
    if change then change() end
    ApplyArena()
    CheckPrep(what)
end
InRoom("apply in the room")
InRoom("power text on", function() db.arena.showPowerText = true end)
for _, mode in ipairs({ "dark", "gradient", "class" }) do
    InRoom(mode .. " bars", function() db.general.barMode = mode end)
end
local page = core.PublicGlobals.MSUF_ApplyArenaUnitframePreviewState
page(true, "MSUF2_ARENA_PAGE")
Settle()
assert(F.arena1.hpBar.value == 650000, "the Arena page shows no sample")
page(false, "MSUF2_ARENA_PAGE_OFF")
Settle()
CheckPrep("Arena page closed in the room")
InRoom("health text off", function() db.arena.showHP = false end)
world:FireEvent("PLAYER_ENTERING_WORLD", false, true)
Settle()
CheckPrep("reload in the room")
Start(2)
CheckLive("second match", "powerTextRight")
for i = 1, 3 do
    local frame = F["arena" .. i]
    assert(not (frame._msufArenaPrepLabel and frame._msufArenaPrepLabel.shown), "the spec label outlives the preparation")
    assert(Left(frame):find("level " .. (78 + i), 1, true), "arena" .. i .. " shows no level in the match")
    assert(not Left(frame):find("state text"), "arena" .. i .. " shows " .. Left(frame))
end
-- The gates open in combat: the protected frames wait, the texts do not.
End()
Prep()
InRoom("third preparation", function() db.arena.showHP, db.arena.showPowerText = true, false end)
for _, known in ipairs(opt.delegate and { true } or { true, false }) do
    if not known then env.GetArenaOpponentSpec = function() return 0 end end
    Prep()
    world:EnterCombat()
    Start(3)
    CheckLive("match that starts in combat", "hpTextRight")
    world:LeaveCombat()
    Settle()
    CheckLive("after that combat", "hpTextRight")
    env.GetArenaOpponentSpec = getSpec
    End()
end
-- Combat begins in the room and ends in the next one: the match between leaves nothing, with or without a known spec.
local clear, clears = core.UF.ClearUnitIdentity, 0
core.UF.ClearUnitIdentity = function(frame)
    assert(not env.InCombatLockdown(), "an opponent was released in combat")
    clears = clears + 1
    return clear(frame)
end
for _, known in ipairs(opt.delegate and { true } or { true, false }) do
    End()
    if not known then env.GetArenaOpponentSpec = function() return 0 end end
    Prep()
    clears = 0
    world:EnterCombat()
    Start(4)
    Fight()
    End()
    Prep()
    env.GetArenaOpponentSpec = getSpec
    world:LeaveCombat()
    Settle()
    CheckPrep("preparation after a match all in combat, spec known: " .. tostring(known))
    Prep()
    assert(clears == 3, "the opponents were released " .. clears .. " times instead of once each")
end
-- A menu page that closes takes only its own samples away, not those of an open Edit Mode.
End()
inArena, state, specs = false, 0, 0
world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
Settle()
local preview, public = core.UF.Preview, core.PublicGlobals
local families = { { "arena", "Arena", 650000 } }
if client ~= "TBC" then families[2] = { "boss", "Boss", 550000 } end
local function CheckSamples(what, shown)
    Settle()
    for _, family in ipairs(families) do
        local value = F[family[1] .. "1"].hpBar.value
        assert((value == family[3]) == shown, ("%s: %s1 stands at %s"):format(what, family[1], tostring(value)))
    end
end
local function Page(on)
    for _, family in ipairs(families) do
        public["MSUF_Apply" .. family[2] .. "UnitframePreviewState"](on, "MSUF2_" .. family[1]:upper() .. (on and "_PAGE" or "_PAGE_OFF"))
    end
end
local function EditMode(on)
    preview.SetEditMode(on)
    preview.SetAll(on)
    for _, family in ipairs(families) do public["MSUF_Sync" .. family[2] .. "UnitframePreviewWithUnitEdit"]() end
end
Page(true) CheckSamples("page open", true)
Page(false) CheckSamples("page closed", false)
EditMode(true) CheckSamples("Edit Mode open", true)
Page(false) CheckSamples("another page opened in Edit Mode", true)
Page(true) CheckSamples("own page opened in Edit Mode", true)
Page(false) CheckSamples("own page closed in Edit Mode", true)
EditMode(nil) CheckSamples("Edit Mode left", false)
print("PASS " .. client .. ": the preparation room shows the next opponents alone")
