--- Classic-only bridge for legacy/portable Hide Permanent ownership.
---
--- The shared Menu Model must remain byte-identical to Retail. Classic's scan
--- backend additionally consumes legacy values stored in the effective filter
--- lane, so this post-load adapter makes the menu read that same compiled value
--- without creating an empty blacklist override merely by opening the page.
local _, MSUF = ...
local Client = MSUF.Client
if Client.IsClassic ~= true then return end

local type, tostring = type, tostring
local A3 = MSUF.MSUF_Auras3
local Model = A3.MenuModel
if type(Model) ~= "table" or A3.__classicAuraMenuCompatLoaded == true then return end
--- The Classic aura compiler and the shared menu model both load before this
--- adapter (Game/<Flavor>/Auras.xml).
local Compile = A3._ClassicCompile
assert(type(Compile) == "table", "Classic aura menu compat requires Game/Classic/Auras/MSUF_Auras3_Compile.lua")
local ReadBlacklistHidePermanent = Compile.ReadBlacklistHidePermanent

local DeepCopy = MSUF.MSUF_DeepCopy

local BOSS_UNITS = { "boss1", "boss2", "boss3", "boss4", "boss5" }
local BOSS_LOOKUP = {
    boss1 = true, boss2 = true, boss3 = true, boss4 = true, boss5 = true,
}
local ARENA_UNITS = { "arena1", "arena2", "arena3" }
local ARENA_LOOKUP = { arena1 = true, arena2 = true, arena3 = true }
for i = 4, tonumber(Client.MaxArenaOpponents) or 3 do
    ARENA_UNITS[#ARENA_UNITS + 1] = "arena" .. i
    ARENA_LOOKUP["arena" .. i] = true
end

local function AuraDB()
    local auras, shared = A3.EnsureDB()
    if type(auras.perUnit) ~= "table" then auras.perUnit = {} end
    shared = type(shared) == "table" and shared
        or (type(auras.shared) == "table" and auras.shared or nil)
    return auras, shared
end

local function EachRuntimeUnit(scope, callback)
    scope = tostring(scope or "player")
    if scope == "shared" then return end
    if scope == "boss" or BOSS_LOOKUP[scope] then
        for i = 1, #BOSS_UNITS do callback(BOSS_UNITS[i]) end
    elseif scope == "arena" or ARENA_LOOKUP[scope] then
        for i = 1, #ARENA_UNITS do callback(ARENA_UNITS[i]) end
    elseif scope == "pet" or scope == "target" or scope == "focus" then
        -- The same own-unit scopes as Menu_Common's NormalizeUnit: a Pet write
        -- prepares the Pet override, never Player's.
        callback(scope)
    else
        callback("player")
    end
end

local function PrepareBlacklistOverride(scope)
    local auras, shared = AuraDB()
    if type(auras) ~= "table" then return end
    local prepared = {}
    local sharedBlacklist = type(shared) == "table" and shared.blacklist or nil
    EachRuntimeUnit(scope, function(runtimeUnit)
        local pu = type(auras.perUnit[runtimeUnit]) == "table"
            and auras.perUnit[runtimeUnit] or {}
        auras.perUnit[runtimeUnit] = pu
        if pu.overrideBlacklist ~= true or type(pu.blacklist) ~= "table" then
            prepared[runtimeUnit] = { previous = pu.blacklist, override = pu.overrideBlacklist }
            pu.blacklist = DeepCopy(type(sharedBlacklist) == "table"
                and sharedBlacklist or { spells = {} })
        end
        pu.overrideBlacklist = true
        if type(pu.blacklist.spells) ~= "table" then pu.blacklist.spells = {} end
    end)
    return prepared
end

local WriteBlacklistHidePermanent = Model.WriteBlacklistHidePermanent

function Model.ReadBlacklistHidePermanent(scope, kind)
    return ReadBlacklistHidePermanent(scope, kind) == true
end

function Model.WriteBlacklistHidePermanent(scope, kind, value)
    return WriteBlacklistHidePermanent(scope, kind, value, PrepareBlacklistOverride(scope))
end

A3.__classicAuraMenuCompatLoaded = true
