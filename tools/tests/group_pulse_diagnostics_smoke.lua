-- Diagnostics /msufgp: prediction flush restoration and lean mode backup safety.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local path = root .. "/MidnightSimpleUnitFrames/Features/Diagnostics/MSUF_Feature_GroupPulse.lua"

local clockCalls, clock = 0, 100
local frames = {}
local refreshCalls, lastMessage = 0, nil
local env = setmetatable({
    GetTimePreciseSec = function()
        clockCalls = clockCalls + 1
        clock = clock + 0.001
        return clock
    end,
    InCombatLockdown = function() return false end,
    SlashCmdList = {},
    MSUF_DB = {
        gf_party = { overAbsorbOverlay = true, fullHealthAbsorbStripe = true, aggroEnabled = false },
        gf_raid = { overAbsorbOverlay = false, fullHealthAbsorbStripe = true },
        gf_mythicraid = { overAbsorbOverlay = true },
    },
    print = function(message) lastMessage = message end,
}, { __index = _G })

local ns = {
    ExportPublic = function(k, v) env[k] = v return v end,
    Require = function(name)
        if name == "MSUF_GF_RefreshAll" then
            return function() refreshCalls = refreshCalls + 1 end
        end
        error("unexpected Require: " .. tostring(name))
    end,
    UF = { _updateKeys = { Health = "_hpUpdate", Power = "_powUpdate" } },
    GF = {
        ForEachFrame = function(fn)
            for i = 1, #frames do fn(frames[i]) end
        end,
    },
    Scheduler = { frame = {} },
}

local chunk = assert(loadfile(path))
setfenv(chunk, env)
chunk("MidnightSimpleUnitFrames", ns)
local slash = assert(env.SlashCmdList.MSUFGROUPPULSE, "/msufgp slash handler missing")

-- /msufgp off restores _msufPredictionFlushData even without _msufEventNames,
-- while preserving any replacement writer.
local flushCalls1, flushCalls2, replacedCalls = 0, 0, 0
local origFlush1 = function() flushCalls1 = flushCalls1 + 1 end
local origFlush2 = function() flushCalls2 = flushCalls2 + 1 end
local replacementFlush = function() replacedCalls = replacedCalls + 1 end
local f1 = { _msufEventNames = { "UNIT_HEALTH" }, UNIT_HEALTH = function() end, _msufPredictionFlushData = origFlush1 }
local f2 = { _msufEventNames = { "UNIT_HEALTH" }, UNIT_HEALTH = function() end, _msufPredictionFlushData = origFlush2 }
frames[1], frames[2] = f1, f2

slash("on")
assert(f1._msufPredictionFlushData ~= origFlush1, "f1 prediction flush was not wrapped")
assert(f2._msufPredictionFlushData ~= origFlush2, "f2 prediction flush was not wrapped")
f1._msufEventNames = nil
f2._msufPredictionFlushData = replacementFlush
slash("off")
assert(f1._msufPredictionFlushData == origFlush1, "f1 prediction flush stayed wrapped after /msufgp off")
assert(f2._msufPredictionFlushData == replacementFlush, "f2 replaced prediction flush was overwritten by /msufgp off")
clockCalls = 0
for _ = 1, 100 do f1._msufPredictionFlushData(f1) end
assert(flushCalls1 == 100 and clockCalls == 0,
    "wrapped prediction flush still called GetTimePreciseSec after off (" .. clockCalls .. " calls)")
f2._msufPredictionFlushData(f2)
assert(replacedCalls == 1 and flushCalls2 == 0, "replacement flush did not run cleanly")

-- Overlapping leanscope and leanabsorb must not overwrite saved absorb settings.
local function CheckOverlap(first, second)
    env.MSUF_DB.gf_party = { overAbsorbOverlay = true, fullHealthAbsorbStripe = true, aggroEnabled = false }
    env.MSUF_DB.gf_raid = { overAbsorbOverlay = false, fullHealthAbsorbStripe = true }
    env.MSUF_DB.gf_mythicraid = { overAbsorbOverlay = true }
    env.MSUF_DB._msufGPLeanScopeBackup = nil
    env.MSUF_DB._msufGPLeanAbsorbBackup = nil

    slash(first .. " on")
    local activeMessage = assert(lastMessage)
    slash(first .. " on")
    local before = refreshCalls
    lastMessage = nil
    slash(second .. " on")
    assert(lastMessage == activeMessage, "overlap must report the active mode, got " .. tostring(lastMessage))
    assert(refreshCalls == before, "rejected mode refreshed group frames")
    local otherBackup = second == "leanscope" and "_msufGPLeanScopeBackup" or "_msufGPLeanAbsorbBackup"
    assert(env.MSUF_DB[otherBackup] == nil, "rejected mode saved a second backup")
    slash(first .. " off")
    slash(second .. " off")

    assert(env.MSUF_DB.gf_party.overAbsorbOverlay == true and env.MSUF_DB.gf_party.fullHealthAbsorbStripe == true,
        first .. "->" .. second .. " corrupted party absorb settings")
    assert(env.MSUF_DB.gf_party.aggroEnabled == false, first .. "->" .. second .. " corrupted party false setting")
    assert(env.MSUF_DB.gf_raid.overAbsorbOverlay == false and env.MSUF_DB.gf_raid.fullHealthAbsorbStripe == true,
        first .. "->" .. second .. " corrupted raid absorb settings")
    assert(env.MSUF_DB.gf_mythicraid.overAbsorbOverlay == true and env.MSUF_DB.gf_mythicraid.fullHealthAbsorbStripe == nil,
        first .. "->" .. second .. " corrupted mythicraid nil/true settings")
end
CheckOverlap("leanscope", "leanabsorb")
CheckOverlap("leanabsorb", "leanscope")

print("PASS group_pulse_diagnostics_smoke")
