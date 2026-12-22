-- A registered font whose file the client cannot read gets one recovery, not an endless series of full
-- font refreshes. Other fonts, media registered later and the end of combat still get theirs.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, flavor)
local env, W, core = world.env, world.widgets, world.core
env.MAX_BOSS_FRAMES, env.TotemFrame = 5, false
env.UnitPower, env.UnitPowerMax = function() return 0 end, function() return 5 end
local combat = false
env.InCombatLockdown = function() return combat end
world:LoadGraph("MidnightSimpleUnitFrames", World.Graph(root, World.CoreTOC(world.client.tocSuffix or flavor), env.GetLocale()), core)
local failure = world:FirstFailure()
assert(not failure, failure and failure.message)

local FOLDER = "Interface\\AddOns\\SharedMedia_Test\\font\\"
local unreadable, applied = {}, {}
local SetFont = W.Methods.SetFont
W.Methods.SetFont = function(self, path, ...)
    if unreadable[path] then return false end
    applied[path or ""] = true
    SetFont(self, path, ...)
    return true
end
local LSM = env.LibStub("LibSharedMedia-3.0")
local function Register(name)
    LSM:Register("font", name, FOLDER .. name .. ".ttf")
    -- Plain Lua 5.1 drops the arguments CallbackHandler passes on.
    for _, listener in pairs(LSM.callbacks.events.LibSharedMedia_Registered) do
        listener("LibSharedMedia_Registered", "font", name)
    end
    return FOLDER .. name .. ".ttf"
end
local readable, missing, late, fought = Register("Readable"), Register("Missing"), Register("Late"), Register("Fought")
unreadable[missing], unreadable[late], unreadable[fought] = true, true, true
world:LoadSavedVariables("MidnightSimpleUnitFrames", {})
world:FireEvent("PLAYER_LOGIN")
-- The initial and settled font epochs must reach text without recompiling unchanged unit specs.
local UF = core.UF
local refresh, epochs, rebuilds = UF.RefreshElements, 0, 0
local firstEpoch = env.MSUF_FontApplyEpoch + 1
UF.RefreshElements = function(unit, names, reason, ...)
    local serial = UF.Config.serial
    local result = refresh(unit, names, reason, ...)
    if reason == "FONT_RUNTIME" then
        if serial ~= UF.Config.serial then rebuilds = rebuilds + 1 end
        if UF.frames.player.hpTextRight._msufFontEpoch == firstEpoch + epochs then epochs = epochs + 1 end
    end
    return result
end
world:FireEvent("PLAYER_ENTERING_WORLD", true, false)

local passes, clock = 0, 0
core.EventBus:Register("CONFIG_APPLIED", "FontRecoveryTest", function(_, source)
    if source == "MSUF_UpdateAllFonts" then passes = passes + 1 end
end)
local function Run(seconds)
    for _ = 1, seconds * 20 do
        clock = clock + 0.05
        local update = core.Scheduler.frame:GetScript("OnUpdate")
        if update then update(core.Scheduler.frame, 0.05) end
        for index = #W.timers, 1, -1 do
            local timer = W.timers[index]
            timer.due = timer.due or clock + (timer.delay or 0)
            if timer.due <= clock then
                table.remove(W.timers, index)
                if not (timer.timer and timer.timer.cancelled) then timer.callback(timer.timer) end
            end
        end
    end
end
local function Expect(count, seconds, what)
    Run(seconds)
    assert(passes == count, ("%s: %d full font refreshes in %d s, not %d"):format(what, passes, seconds, count))
    passes = 0
end
local function TimeFont(path) assert(core.TimerBars.Set("breath", "timeFont", path)) end

Run(20)
UF.RefreshElements = refresh
assert(epochs == 2, "login did not reapply both font epochs to player text")
assert(rebuilds == 0, "login font recovery recompiled unit specs " .. rebuilds .. " times")
local size = UF.Config.specs.target.nameFontSize + 1
env.MSUF_DB.target.nameFontSize = size
core.MSUF_UpdateAllFonts()
assert(UF.frames.target.nameText._msufFontSize == size, "an explicit font change reused stale unit specs")
passes = 0
assert(core.TimerBars.Set("breath", "enabled", true))
TimeFont(readable)
Expect(0, 10, "readable font")
assert(applied[readable], "the readable font did not reach the timer")

TimeFont(missing)
Expect(2, 10, "unreadable font")
Expect(0, 20, "unreadable font after its recovery")

TimeFont(late)
unreadable[late] = nil
Expect(2, 10, "another font that becomes readable")
assert(applied[late], "the recovery did not apply the font that became readable")

-- The refresh of the registration still fails; only the recovery after it can apply the file.
TimeFont(missing)
Expect(0, 5, "unreadable font chosen again")
Register("Missing")
Run(1)
unreadable[missing] = "until the recovery"
Run(0.5)
unreadable[missing] = nil
Run(5)
passes = 0
assert(applied[missing], "a font registered again got no recovery")
Expect(0, 10, "after the registration")

TimeFont(fought)
combat = true
Expect(0, 10, "in combat")
combat = false
world:FireEvent("PLAYER_REGEN_ENABLED")
Expect(2, 10, "after combat")
Expect(0, 20, "after combat and its recovery")
print(("font_unreadable_recovery_smoke %s: pass"):format(flavor))