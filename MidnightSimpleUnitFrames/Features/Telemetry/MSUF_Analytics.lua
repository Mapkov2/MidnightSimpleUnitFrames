--- Wago Analytics integration for MSUF beta telemetry.
--- Cold-path only: one session snapshot, never from combat, no OnUpdate or hot-path hooks.
--- Telemetry is off until the player turns it on (the Miscellaneous page switch or
--- /msuf analytics on). Only a choice counts: SetEnabled stores
--- MSUF_GlobalDB.global.analytics.chosen next to .enabled, and an .enabled without it is
--- the old default-on value, which login switches off once. It stays defensive and may
--- read coarse configuration state only; it should not observe unit events, frame
--- state, profile import payloads, or user text input.
local addonName, MSUF = ...
local ExportPublic, Optional = MSUF.ExportPublic, MSUF.Optional

local LibStub = LibStub
local CreateFrame = CreateFrame
local C_Timer = C_Timer
local GetAddOnMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata

local type = type
local tostring = tostring
local tonumber = tonumber
local pairs = pairs
local math_floor = math.floor
local string_lower = string.lower
local string_gsub = string.gsub
local string_match = string.match

local Analytics = MSUF.Analytics or {}
MSUF.Analytics = Analytics

local ADDON_NAME = addonName or "MidnightSimpleUnitFrames"
local eventFrame
local session
local registerAttempted = false
local sessionSent = false
local pendingAfterCombat = false

--- Chat line through the one MSUF chat line (Locales/MSUF_Localization.lua); the
--- commands to type are arguments, not part of the translated sentence.
local CMD_ON, CMD_OFF = "|cffc0caf5/msuf analytics on|r", "|cffc0caf5/msuf analytics off|r"
local CMD_STATUS = "|cffc0caf5/msuf analytics status|r"
local function Print(text, ...)
    MSUF.Chat("info", text, ...)
end

local function EnsureGlobalAnalytics(create)
    local gdb = MSUF_GlobalDB
    if type(gdb) ~= "table" then
        if not create then return nil end
        gdb = {}
        ExportPublic("MSUF_GlobalDB", gdb)
    end

    -- Read the account table through gdb: a bare `global` here would write the
    -- Lua global instead, so a later MSUF_GlobalDB replacement (fresh install,
    -- profile import) would keep the stale table and never re-link gdb.global.
    local global = gdb.global
    if type(global) ~= "table" then
        if not create then return nil end
        global = {}
        gdb.global = global
    end

    local analytics = global.analytics
    if type(analytics) ~= "table" then
        if not create then return nil end
        analytics = {}
        global.analytics = analytics
    end

    return analytics
end

local function IsEnabled()
    local analytics = EnsureGlobalAnalytics(false)
    return analytics ~= nil and analytics.chosen == true and analytics.enabled == true
end
Analytics.IsEnabled = IsEnabled

-- An .enabled = true stored without .chosen is the old default, not a choice: it is
-- written off once, so an older MSUF reading the same SavedVariables keeps it off too.
local function SettleOldDefault()
    local analytics = EnsureGlobalAnalytics(false)
    if analytics and analytics.chosen ~= true and analytics.enabled == true then analytics.enabled = false end
end

-- Event-derived combat state (Kernel/MSUF_Util.lua), not the latched MSUF_InCombat
-- mirror: only the group runtime's own PLAYER_REGEN_ENABLED handler clears that.
local function IsInCombat(event)
    return MSUF.Util.InCombat(event) == true
end

local FlushSession
local QueueAfterCombat

local function EnsureEventFrame()
    if eventFrame then return eventFrame end

    eventFrame = CreateFrame("Frame")
    eventFrame:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_LOGIN" then
            self:UnregisterEvent("PLAYER_LOGIN")
            SettleOldDefault()
            if not IsEnabled() then return end
            if IsInCombat() then
                -- Login can complete during combat reloads. Defer instead of touching analytics
                -- libraries while protected state is unstable.
                QueueAfterCombat()
                return
            end
            C_Timer.After(0, function()
                FlushSession("login")
            end)
        elseif event == "PLAYER_REGEN_ENABLED" then
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            pendingAfterCombat = false
            FlushSession("regen", event)
        end
    end)

    return eventFrame
end

QueueAfterCombat = function()
    if pendingAfterCombat then return end
    pendingAfterCombat = true
    EnsureEventFrame():RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function GetAnalyticsSession(event)
    if session then return session end
    if registerAttempted then return nil end
    if not IsEnabled() then return nil end
    if IsInCombat(event) then
        QueueAfterCombat()
        return nil
    end
    if not LibStub then return nil end

    local lib = LibStub("WagoAnalytics", true)
    if not lib then return nil end

    -- WagoAnalytics has shipped multiple registration names; use the one present.
    registerAttempted = true
    local result
    if type(lib.RegisterAddon) == "function" then
        result = lib:RegisterAddon(ADDON_NAME)
    elseif type(lib.RegisterAddOn) == "function" then
        result = lib:RegisterAddOn(ADDON_NAME)
    elseif type(lib.Register) == "function" and type(GetAddOnMetadata) == "function" then
        local wagoID = GetAddOnMetadata(ADDON_NAME, "X-Wago-ID")
        if wagoID then
            result = lib:Register(wagoID)
        end
    end

    if type(result) == "table" then
        session = result
    end

    return session
end

local function ApplySwitch(target, key, value)
    local fn = target and target.Switch
    if type(fn) ~= "function" then return end
    fn(target, key, value and true or false)
end

local function ApplyCounter(target, key, value)
    local n = tonumber(value)
    if not n then return end
    local fn = target and target.SetCounter
    if type(fn) ~= "function" then return end
    fn(target, key, n)
end

local function Round(value)
    local n = tonumber(value)
    if not n then return nil end
    if n >= 0 then return math_floor(n + 0.5) end
    return -math_floor((-n) + 0.5)
end

local function EnabledUnlessFalse(conf)
    return type(conf) == "table" and conf.enabled ~= false
end

local function Bool(value)
    return value and true or false
end

local function CountProfiles()
    local gdb = MSUF_GlobalDB
    local profiles = gdb and gdb.profiles
    if type(profiles) ~= "table" then return 0 end

    local count = 0
    for _ in pairs(profiles) do
        count = count + 1
    end
    return count
end

local function SanitizeMetricPart(value)
    local text = tostring(value or "")
    text = string_gsub(text, "[^%w]+", "_")
    text = string_gsub(text, "^_+", "")
    text = string_gsub(text, "_+$", "")
    return text
end

local function EnsureMSUFDB()
    local ensureDB = Optional("MSUF_EnsureDB")
    if type(ensureDB) == "function" then
        ensureDB()
    end

    local db = MSUF_DB
    if type(db) == "table" then return db end
    return nil
end

local function CollectSessionSnapshot(target)
    local db = EnsureMSUFDB()
    if not db then return end

    -- Snapshot data is coarse feature/config shape only. Do not include unit state, profile
    -- import strings, user-entered search text, or frame positions.
    local general = type(db.general) == "table" and db.general or {}
    local gameplay = type(db.gameplay) == "table" and db.gameplay or {}
    local auras3 = type(db.auras3) == "table" and db.auras3 or {}
    local aurasShared = type(auras3.shared) == "table" and auras3.shared or {}

    ApplySwitch(target, "Addon_Loaded", true)
    ApplySwitch(target, "Analytics_Enabled", true)

    -- One shared accessor, MSUF.GetAddonVersion from Game/Shared/Initialize.lua:
    -- the version is resolved once from the TOC this client loaded. An unreadable
    -- version sanitizes to the empty string and adds no switch, exactly as the
    -- old GetAddOnMetadata guard around this block did.
    local getVersion = MSUF.GetAddonVersion
    local versionKey = SanitizeMetricPart(getVersion())
    if versionKey ~= "" then
        ApplySwitch(target, "Version_" .. versionKey, true)
    end

    local unitCount = 0
    local function UnitSwitch(metric, key)
        local enabled = EnabledUnlessFalse(db[key])
        ApplySwitch(target, metric, enabled)
        if enabled then unitCount = unitCount + 1 end
    end

    UnitSwitch("UF_Player", "player")
    UnitSwitch("UF_Target", "target")
    UnitSwitch("UF_TargetTarget", "targettarget")
    UnitSwitch("UF_Focus", "focus")
    UnitSwitch("UF_Pet", "pet")
    UnitSwitch("UF_Boss", "boss")
    UnitSwitch("UF_Arena", "arena")
    ApplyCounter(target, "UF_EnabledCount", unitCount)

    ApplyCounter(target, "Player_Width", Round(db.player and db.player.width))
    ApplyCounter(target, "Player_Height", Round(db.player and db.player.height))
    ApplyCounter(target, "Target_Width", Round(db.target and db.target.width))
    ApplyCounter(target, "Target_Height", Round(db.target and db.target.height))

    local castbarCount = 0
    local function CastbarSwitch(metric, value)
        local enabled = value ~= false
        ApplySwitch(target, metric, enabled)
        if enabled then castbarCount = castbarCount + 1 end
    end

    CastbarSwitch("Castbar_Player", general.enablePlayerCastbar)
    CastbarSwitch("Castbar_Target", general.enableTargetCastbar)
    CastbarSwitch("Castbar_Focus", general.enableFocusCastbar)
    CastbarSwitch("Castbar_Boss", general.enableBossCastbar)
    CastbarSwitch("Castbar_Arena", general.enableArenaCastbar)
    ApplyCounter(target, "Castbar_EnabledCount", castbarCount)

    local groupCount = 0
    local function GroupSwitch(metric, key)
        local enabled = type(db[key]) == "table" and db[key].enabled == true
        ApplySwitch(target, metric, enabled)
        if enabled then groupCount = groupCount + 1 end
    end

    GroupSwitch("GF_Party", "gf_party")
    GroupSwitch("GF_Raid", "gf_raid")
    GroupSwitch("GF_MythicRaid", "gf_mythicraid")
    ApplyCounter(target, "GF_EnabledCount", groupCount)

    ApplySwitch(target, "Auras3_Enabled", auras3.enabled ~= false)
    ApplySwitch(target, "Auras3_Target", auras3.showTarget ~= false)
    ApplySwitch(target, "Auras3_Focus", auras3.showFocus ~= false)
    ApplySwitch(target, "Auras3_Boss", auras3.showBoss ~= false)
    ApplyCounter(target, "Auras3_MaxIcons", Round(aurasShared.maxIcons))

    local gameplayCount = 0
    local function GameplaySwitch(metric, value)
        local enabled = Bool(value)
        ApplySwitch(target, metric, enabled)
        if enabled then gameplayCount = gameplayCount + 1 end
    end

    GameplaySwitch("Gameplay_CombatTimer", gameplay.enableCombatTimer)
    GameplaySwitch("Gameplay_CombatStateText", gameplay.enableCombatStateText)
    GameplaySwitch("Gameplay_CombatCrosshair", gameplay.enableCombatCrosshair)
    GameplaySwitch("Gameplay_CrosshairRangeColor", gameplay.enableCombatCrosshairMeleeRangeColor)
    GameplaySwitch("Gameplay_PlayerTotems", gameplay.enablePlayerTotems)
    ApplyCounter(target, "Gameplay_EnabledCount", gameplayCount)

    ApplySwitch(target, "Style_ClassColors", general.useClassColors ~= false)
    ApplySwitch(target, "Style_DarkMode", general.darkMode == true)
    ApplySwitch(target, "Style_Gradient", general.enableGradient == true)
    ApplySwitch(target, "Style_HealthGradient", general.enableHealthGradient ~= false)
    local uiScale = (type(general.UIScale) == "table") and general.UIScale or nil
    ApplySwitch(target, "Style_GlobalScalingDisabled", not (uiScale and uiScale.Enabled == true))
    ApplyCounter(target, "Profiles_Count", CountProfiles())
    ApplyCounter(target, "MSUF_UiScalePct", Round((tonumber(general.msufUiScale) or 1) * 100))
end

FlushSession = function(reason, event)
    if sessionSent then return end
    if not IsEnabled() then return end
    if IsInCombat(event) then
        QueueAfterCombat()
        return
    end

    local target = GetAnalyticsSession(event)
    if not target then return end

    CollectSessionSnapshot(target)
    sessionSent = true
end
Analytics.FlushSession = FlushSession

function Analytics.SetEnabled(enabled, quiet)
    local analytics = EnsureGlobalAnalytics(true)
    if not analytics then return end

    analytics.enabled = enabled and true or false
    analytics.chosen = true

    if not analytics.enabled then
        if eventFrame then
            eventFrame:UnregisterAllEvents()
        end
        pendingAfterCombat = false
        if not quiet then
            Print("Wago Analytics disabled. Use %s to enable it again.", CMD_ON)
        end
        return
    end

    if not quiet then
        Print("Wago Analytics enabled. Use %s to disable it.", CMD_OFF)
    end
    FlushSession("slash")
end

function Analytics.PrintStatus()
    if IsEnabled() then
        Print("Wago Analytics is enabled. Use %s to disable it.", CMD_OFF)
    else
        Print("Wago Analytics is disabled. Use %s to enable it.", CMD_ON)
    end
end

function Analytics.HandleSlash(rest)
    rest = string_lower(tostring(rest or ""))
    rest = string_gsub(rest, "^%s+", "")
    rest = string_gsub(rest, "%s+$", "")

    local cmd = string_match(rest, "^(%S+)") or "status"
    if cmd == "off" or cmd == "disable" or cmd == "disabled" then
        Analytics.SetEnabled(false)
    elseif cmd == "on" or cmd == "enable" or cmd == "enabled" then
        Analytics.SetEnabled(true)
    elseif cmd == "status" or cmd == "" then
        Analytics.PrintStatus()
    else
        Print("Usage: %s, %s, %s", CMD_OFF, CMD_ON, CMD_STATUS)
    end
end

ExportPublic("MSUF_Analytics_HandleSlash", function(rest)
    Analytics.HandleSlash(rest)
end)
ExportPublic("MSUF_Analytics_SetEnabled", function(enabled, quiet)
    Analytics.SetEnabled(enabled, quiet)
end)
ExportPublic("MSUF_Analytics_IsEnabled", function()
    return Analytics.IsEnabled()
end)

--- The choice is read at login: SavedVariables arrive after every file ran.
EnsureEventFrame():RegisterEvent("PLAYER_LOGIN")
