local _, MSUF = ...
local FILE = "Shell/Menu2/Model/MSUF_Menu2_Model_Advanced.lua"
local M = MSUF.MSUF2

-- AdvancedPage base, shared by the advanced pages and the editor: the DB section readers, the value helpers, the
-- history-routed writer and the coalesced aura apply. The row binders and layout primitives that build widgets live
-- in Public/MSUF_Menu2_Advanced.lua.
local C_Timer = M.MenuTimer or C_Timer

local ControlMeta = M.ControlMeta
local RegisterControl = M.RegisterControlMetadata

local function DB()
    return M.EnsureDB()
end
local function DBSection(key)
    return function()
        local db = DB()
        db[key] = db[key] or {}
        return db[key]
    end
end
local G, Bars, Gameplay = DBSection("general"), DBSection("bars"), DBSection("gameplay")
local function BoolValue(tbl, key, default)
    local value = tbl and tbl[key]
    if value == nil then return default and true or false end
    return value and true or false
end
local function NumValue(tbl, key, default)
    return tonumber(tbl and tbl[key]) or default or 0
end
local function SetValue(...)
    return MSUF.History.SetAdvancedValue(...)
end
local DeepCopyTable = M.DeepCopy
local A3_APPLY_QUEUED = false
local A3_APPLY_DELAY = 0.04
local function ApplyAuras()
    if A3_APPLY_QUEUED then return end
    A3_APPLY_QUEUED = true
    local function Run()
        A3_APPLY_QUEUED = false
        local api = MSUF and MSUF.MSUF_Auras3
        if api and api.DB and type(api.DB.InvalidateCache) == "function" then api.DB.InvalidateCache() end
        if api and api.Colors and type(api.Colors.InvalidateCache) == "function" then api.Colors.InvalidateCache() end
        local apply = M.ApplyService or MSUF.Require("MSUF_Menu2_ApplyService", FILE)
        apply.RequestAuras("shared", "MSUF2_AURAS_APPLY")
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(A3_APPLY_DELAY, Run)
    else
        Run()
    end
end
local AdvancedPage = M.AdvancedPage or {}
M.AdvancedPage = AdvancedPage
M.Assign(AdvancedPage, {
    DB = DB, G = G, Bars = Bars, Gameplay = Gameplay,
    ControlMeta = ControlMeta, RegisterControl = RegisterControl,
    BoolValue = BoolValue, NumValue = NumValue, SetValue = SetValue, DeepCopyTable = DeepCopyTable,
    ApplyAuras = ApplyAuras,
})
