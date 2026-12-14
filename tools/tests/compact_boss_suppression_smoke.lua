-- The 12.2 compact boss container owns secure members and remains managed by Blizzard.
local root = assert(arg[1])
local locked, watcher, queue = false, nil, nil
UIParent = {}
function InCombatLockdown() return locked end
function CreateFrame(_, _, parent)
    if parent == UIParent then
        return { SetAllPoints = function() end, Hide = function(self) self.hidden = true end }
    end
    watcher = {
        SetScript = function(_, _, callback) queue = callback end,
        RegisterEvent = function(_, event) assert(event == "PLAYER_REGEN_ENABLED") end,
        UnregisterEvent = function() end,
    }
    return watcher
end

local function Container()
    return {
        parent = UIParent,
        SetParent = function(self, parent)
            assert(not locked, "attempted to reparent the protected boss container in combat")
            self.parent = parent
        end,
        GetParent = function(self) return self.parent end,
        Hide = function() error("Blizzard owns the compact container's shown state") end,
        UnregisterAllEvents = function() error("Blizzard owns the compact container's event lifecycle") end,
    }
end

local ns = { Client = {}, ExportPublic = function() end,
    PublicGlobals = { MSUF_GetGeneralDB = function() return {} end } }
assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/MSUF_Require.lua"))("MidnightSimpleUnitFrames", ns)
assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/MSUF_BlizzardFrames.lua"))("MidnightSimpleUnitFrames", ns)
BossFrameContainer = Container()
MSUF_DB = { boss = { useBlizzardFrame = true } }
ns.UF.DisableBlizzardFrames()
assert(BossFrameContainer.parent == UIParent, "explicit native Bossframes lost ownership")

MSUF_DB.boss.useBlizzardFrame = false
locked = true
ns.UF.DisableBlizzardFrames()
assert(BossFrameContainer.parent == UIParent and watcher and queue, "combat did not defer suppression")
queue()
assert(BossFrameContainer.parent == UIParent, "an early regen event ignored combat lockdown")
locked = false
queue()
assert(BossFrameContainer.parent.hidden == true, "combat deferred suppression was not applied")

BossFrameContainer = Container()
ns.UF.DisableBlizzardFrames()
assert(BossFrameContainer.parent.hidden == true, "12.2 native boss container stayed visible")
print("compact_boss_suppression_smoke: OK")
