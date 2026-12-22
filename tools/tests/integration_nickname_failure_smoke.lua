-- Nickname lookups: the combat identity rule and the warm budget. A provider that raises now ends that lookup's turn
-- at its own line; its quarantine and retry need a child process per case (full-release checklist).
local root = assert(arg[1])
local resolver, combat = nil, false
local env = setmetatable({}, { __index = _G })
env._G = env
env.issecretvalue = function() return false end
env.UnitName = function(unit) return unit end
env.UnitFullName = function(unit) return unit, "Realm" end
env.InCombatLockdown = function() return combat end
local ns = { ExportPublic = function() end, UFText = { SetDisplayNameResolver = function(fn) resolver = fn end } }
local function Load(path)
    local chunk = assert(loadfile(root .. "/MidnightSimpleUnitFrames/" .. path))
    setfenv(chunk, env)("MidnightSimpleUnitFrames", ns)
end
Load("Kernel/MSUF_Boundary.lua")
Load("Integrations/MSUF_Integration_NicknameProviders.lua")
local api = ns.API.Nicknames
if arg[2] ~= "budget" then
assert(api.RegisterProvider("fallback", function() return "Nick" end, 1))
combat = true
assert(resolver("unknown") == "unknown", "provider invoked for unknown combat identity")
combat = false

-- A small world for the refresh paths: names per token, one target frame with an inline target of target, regen event.
local function World(playerOnly)
    local w = { units = { target = "Alice", party1 = "Alice", targettarget = "Bob" }, nicks = { Alice = "Old" }, paints = 0 }
    w.calls, w.playerReads = 0, 0
    local frame = { MSUFUnitKey = "target", _msufActiveElements = { NameText = true, Text = true },
        _msufTextRuntime = { inlineToT = { unit = "targettarget" } } }
    local regen, OnEvent
    local host = setmetatable({
        UnitName = function(unit) return w.units[unit] end,
        UnitFullName = function(unit) return w.units[unit], "Realm" end,
        UnitIsPlayer = function(unit)
            w.playerReads = w.playerReads + 1
            return unit ~= "pet"
        end,
        CreateFrame = function()
            return { RegisterEvent = function() regen = true end, UnregisterEvent = function() regen = false end,
                SetScript = function(_, _, handler) OnEvent = handler end }
        end,
    }, { __index = env })
    host._G = host
    local core = { ExportPublic = function() end, UFText = { SetDisplayNameResolver = function(fn) w.resolve = fn end },
        UF = { ForEachFrame = function(visit, ...) visit(frame, nil, ...) end },
        UFTextRuntime = {
            UpdateName = function() w.paints = w.paints + 1; w.name = w.resolve("target", frame) end,
            UpdateInline = function() w.inline = w.resolve("targettarget", frame) end,
        } }
    for _, path in ipairs({ "Kernel/MSUF_Boundary.lua", "Integrations/MSUF_Integration_NicknameProviders.lua" }) do
        setfenv(assert(loadfile(root .. "/MidnightSimpleUnitFrames/" .. path)), host)("MidnightSimpleUnitFrames", core)
    end
    w.api = core.API.Nicknames
    assert(w.api.RegisterProvider("world", { playerOnly = playerOnly, priority = 10,
        resolve = function(unit, name, fullName, checked)
            assert(not combat, "player provider called in combat")
            w.calls = w.calls + 1
            if not playerOnly or checked or host.UnitIsPlayer(unit) then return w.nicks[name] end
        end }))
    function w.Notify(unit) return core.API.Nicknames.NotifyChanged("world", unit) end
    function w.EndCombat()
        combat = false
        if regen then OnEvent(nil, "PLAYER_REGEN_ENABLED") end
    end
    return w
end

-- A nickname changed in combat is new after combat, whoever holds the notified token by then.
for _, later in ipairs({ "Bob", false }) do
    local w = World()
    assert(w.resolve("party1") == "Old")
    combat = true
    w.nicks.Alice = "New"
    assert(select(2, w.Notify("target")) == "deferred_combat")
    w.units.target = later or nil
    w.EndCombat()
    assert(w.resolve("party1") == "New", "a target swap in combat kept the old nickname: " .. w.resolve("party1"))
end

-- A pet with the name of a nicknamed player keeps its own name in combat too.
do
    local w = World(true)
    w.units.pet = "Alice"
    assert(w.resolve("party1") == "Old" and w.resolve("pet") == "Alice")
    combat = true
    local player, pet = w.resolve("party1"), w.resolve("pet")
    combat = false
    assert(player == "Old" and pet == "Alice", "combat showed the player as " .. player .. " and the pet as " .. pet)
end

-- Mixed providers must keep the player and pet separate even when both full names are identical.
do
    local w = World(true)
    w.units.pet = "Alice"
    local petName, genericCalls = nil, 0
    assert(w.api.RegisterProvider("generic", function(unit)
        assert(not combat, "generic provider called in combat")
        genericCalls = genericCalls + 1
        if unit == "pet" then return petName end
    end, 1))
    combat = true
    local pet = w.resolve("pet")
    assert(pet == "Alice", "mixed providers gave a cold pet the player's nickname: " .. pet)
    w.EndCombat()
    assert(w.resolve("pet") == "Alice", "the player's full-name cache leaked to the pet")
    local calls, reads, generic = w.calls, w.playerReads, genericCalls
    for _ = 1, 10 do assert(w.resolve("pet") == "Alice" and w.resolve("party1") == "Old") end
    assert(w.calls == calls and genericCalls == generic, "a cached native name repeated provider calls")
    assert(w.playerReads == reads + 20, "repeated player checks in mixed mode")
    petName = "Buddy"
    assert(w.api.NotifyChanged("generic", "pet"))
    assert(w.resolve("pet") == "Buddy" and w.resolve("party1") == "Old", "pet edit replaced a player nickname")
    w.nicks.Alice = "New"
    w.Notify("party1")
    combat = true
    assert(w.resolve("pet") == "Buddy" and w.resolve("party1") == "New", "a player edit lost the pet's frozen nickname")
    w.EndCombat()
    assert(w.api.UnregisterProvider("generic"))
    assert(w.resolve("pet") == "Alice", "a removed provider's pet nickname survived")
end
end
assert(api.RegisterProvider("budget", function() return "Budget" end, 200))
assert(resolver("party1") == "Budget")
-- Warm lookup and combat paths allocate nothing; these bypass all foreign calls.
local function Measure(unit)
    collectgarbage("collect")
    collectgarbage("stop")
    local instructions = 0
    local function Count() instructions = instructions + 1 end
    local before = collectgarbage("count")
    debug.sethook(Count, "", 1)
    for _ = 1, 100 do resolver(unit) end
    debug.sethook()
    local delta = collectgarbage("count") - before
    collectgarbage("restart")
    return instructions, delta
end
local count, kb = Measure("party1")
local _, kbAgain = Measure("party1")
kb = math.min(kb, kbAgain)
combat = true
local combatCount, combatKB = Measure("party1")
local _, combatKBAgain = Measure("party1")
combatKB = math.min(combatKB, combatKBAgain)
assert(kb == 0 and combatKB == 0, "cached name lookup allocated")
assert(count <= 11508 and combatCount <= 5008, "cached name lookup instruction budget grew")

-- Northern Sky Raid Tools names players by character and realm: a nickname never reaches a namesake from another realm.
local SECRET, frames, resolve = {}, {}, nil
local units = { raid1 = { "Bob", "RealmA" }, focus = { "Bob", "RealmC" }, target = { "Bob", "RealmB" },
    party1 = { "Bob", SECRET }, party2 = { "Ann", SECRET }, party3 = { "Cat", "RealmB" }, party4 = { "Dan", "RealmB" } }
local function UnitIdentity(unit) return units[unit][1], units[unit][2] end
local function CreateFrame()
    local frame = { events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(_, handler) self.handler = handler end
    frames[#frames + 1] = frame
    return frame
end
combat = false
env.issecretvalue = function(value) return value == SECRET end
env.UnitName, env.UnitFullName, env.UnitIsPlayer = UnitIdentity, UnitIdentity, function() return true end
env.NSAPI = { RegisterCallback = function() end }
env.NSRT = { Settings = { GlobalNickNames = true }, NickNames = { ["Bob-RealmA"] = "Tim", ["Bob-RealmC"] = "Alice",
    ["Bob-RealmD"] = "Tim", ["Ann-RealmA"] = "Nan", Cat = "Kit" } }
ns = { ExportPublic = function() end, UFText = { UnitName = UnitIdentity, UnitIsPlayer = env.UnitIsPlayer, CreateFrame = CreateFrame,
    InCombatLockdown = env.InCombatLockdown, SetDisplayNameResolver = function(fn) resolve = fn end } }
Load("Kernel/MSUF_Boundary.lua")
Load("Integrations/MSUF_Integration_NicknameProviders.lua")
Load("Integrations/MSUF_Integration_NSRTNicknames.lua")
for _, frame in ipairs(frames) do if frame.events.PLAYER_LOGIN then frame:handler("PLAYER_LOGIN") end end
assert(resolve("raid1") == "Tim" and resolve("party1") == "Bob", "an unknown realm took the nickname of the only namesake seen")
assert(resolve("raid1") == "Tim" and resolve("focus") == "Alice", "a listed player lost the nickname")
for _ = 1, 2 do assert(resolve("target") == "Bob", "a player got the nickname of a namesake from another realm") end
assert(resolve("party1") == "Bob", "an unknown realm picked one of two nicknames")
assert(resolve("party2") == "Nan" and resolve("party3") == "Kit", "a nickname without a known realm was dropped")
local other, asked = "Bobby", 0
assert(ns.API.Nicknames.RegisterProvider("fallback", function(_, name) asked = asked + 1 return name == "Bob" and other or nil end, 1))
assert(resolve("target") == "Bobby" and resolve("raid1") == "Tim", "an unlisted player did not reach the next provider")
assert(resolve("party1") == "Bobby", "a new provider left the old answer for an unknown realm")
other = "Robby"
assert(ns.API.Nicknames.NotifyChanged("fallback", "target"))
assert(resolve("party1") == "Robby", "a changed nickname left the old answer for an unknown realm")
asked = 0
for _ = 1, 2 do assert(resolve("party4") == "Dan") end
assert(asked == 1, "a player without a nickname was looked up again")
print(string.format("PASS integration_nickname_failure_smoke warm=%d/100 combat=%d/100 KB=%.3f/%.3f", count, combatCount, kb, combatKB))
