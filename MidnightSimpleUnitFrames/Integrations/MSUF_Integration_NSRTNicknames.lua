--- Integrations/MSUF_Integration_NSRTNicknames.lua
--- Optional Northern Sky Raid Tools nickname resolver for unit-frame display names.
---
--- Foreign symbols this file depends on (NorthernSkyRaidTools; undocumented):
---   NSRT.Settings: settings table. GlobalNickNames plus the per-addon opt-in
---     key ("MSUF", or MSUF's folder name) gate the resolver. Absent: no
---     provider is registered and discovery keeps retrying on ADDON_LOADED /
---     PLAYER_LOGIN until PLAYER_ENTERING_WORLD, after which discovery stops.
---   NSRT.NickNames: fullName -> nickname map copied into the local cache on
---     every refresh. Absent or empty: zero nicknames, provider unregistered.
---   NSAPI.RegisterCallback(owner, event, fn): subscribes to
---     "NSRT_NICKNAME_UPDATED" and "MSUF_NICKNAME_TOGGLE". Absent: no live
---     updates; nicknames refresh only on the discovery events and through
---     the MSUF_NSRTNicknames_ApplySetting export.

local addonName, MSUF = ...
local Text = MSUF and MSUF.UFText
if not Text then return end
local ExportPublic = MSUF.ExportPublic
local NicknameAPI = MSUF.API and MSUF.API.Nicknames
if not (NicknameAPI and NicknameAPI.GetVersion and NicknameAPI.GetVersion() >= 1) then return end

local UnitName = Text.UnitName
local UnitIsPlayer = Text.UnitIsPlayer
local CreateFrame = Text.CreateFrame
local InCombatLockdown = Text.InCombatLockdown
local UnitFullName = UnitFullName
local GetNormalizedRealmName = GetNormalizedRealmName
local issecretvalue = issecretvalue
local type = type
local pairs = pairs

local CALLBACK_OWNER = "MidnightSimpleUnitFrames"
local NSRT_ADDON_KEY = "MSUF"
local PROVIDER_OWNER = "NorthernSkyRaidTools"
local PROVIDER_PRIORITY = 100
-- WoW Forever: UnitFullName returns first name and surname, and NSRT keys on "First Surname" without a realm.
local HAS_SURNAMES = MSUF.Client.HasCharacterSurnames == true

local eventFrame
local providerRegistered = false
local callbacksRegistered = false
local pendingNameRefresh = false
local nicknameByFullName = {}
local nicknameByName = {}
local nicknameCacheCount = 0

local function InCombat()
  return InCombatLockdown and InCombatLockdown()
end

local function WipeTable(tbl)
  for key in pairs(tbl) do
    tbl[key] = nil
  end
end

local function ValidUnitToken(unit)
  if issecretvalue(unit) == true then
    return false
  end
  return type(unit) == "string" and unit ~= ""
end

local function GetNSRT()
  local api = NSAPI
  local nsrt = NSRT
  local settings = nsrt and nsrt.Settings
  if type(settings) ~= "table" then
    return nil
  end
  return api, settings, nsrt.NickNames
end

local function NSRTAddonKey(settings)
  if type(settings) ~= "table" then
    return nil
  end
  if settings[NSRT_ADDON_KEY] ~= nil then
    return NSRT_ADDON_KEY
  end
  if type(addonName) == "string"
    and addonName ~= ""
    and addonName ~= NSRT_ADDON_KEY
    and settings[addonName] ~= nil then
    return addonName
  end
  return nil
end

local function NSRTSettingsEnabled(settings)
  if type(settings) ~= "table" or settings.GlobalNickNames ~= true then
    return false, nil
  end
  local addonKey = NSRTAddonKey(settings)
  if addonKey and settings[addonKey] ~= true then
    return false, addonKey
  end
  return true, addonKey
end

local function MSUFIntegrationEnabled()
  local db = MSUF_DB
  local general = type(db) == "table" and db.general
  return not (type(general) == "table" and general.nsrtNicknameIntegration == false)
end

local function CacheShortName(fullName, nickname)
  local shortName = fullName:match("^([^-]+)")
  if shortName and shortName ~= "" then
    -- Two players share the short name: false keeps the native name while the realm is unknown.
    local known = nicknameByName[shortName]
    nicknameByName[shortName] = (known == nil or known == nickname) and nickname
  end
end

local function RebuildNicknameCache(nicknames)
  WipeTable(nicknameByFullName)
  WipeTable(nicknameByName)
  nicknameCacheCount = 0

  if type(nicknames) ~= "table" then
    return 0
  end

  for fullName, nickname in pairs(nicknames) do
    if type(fullName) == "string"
      and fullName ~= ""
      and issecretvalue(fullName) ~= true
      and type(nickname) == "string"
      and nickname ~= ""
      and issecretvalue(nickname) ~= true then
      nicknameByFullName[fullName] = nickname
      CacheShortName(fullName, nickname)
      nicknameCacheCount = nicknameCacheCount + 1
    end
  end

  return nicknameCacheCount
end

local function CleanDisplayName(displayName, fallback)
  if issecretvalue(displayName) == true then
    return fallback
  end
  if type(displayName) == "string" and displayName ~= "" then
    return displayName
  end
  return fallback
end

-- hot path: kept whole (perf rule)
local function FullNameForUnit(unit)
  if not (UnitFullName and ValidUnitToken(unit)) then
    return nil
  end
  local name, realm = UnitFullName(unit)
  if issecretvalue(name) == true or issecretvalue(realm) == true then
    return nil
  end
  if type(name) ~= "string" or name == "" then
    return nil
  end
  if type(realm) ~= "string" or realm == "" then
    realm = GetNormalizedRealmName and GetNormalizedRealmName() or nil
    if issecretvalue(realm) == true or type(realm) ~= "string" or realm == "" then
      return nil
    end
  end
  return name .. "-" .. realm
end

local function SurnameNickname(unit)
  if not UnitFullName or not ValidUnitToken(unit) then return nil end
  local first, surname = UnitFullName(unit)
  if issecretvalue(first) then return nil end
  if issecretvalue(surname) then return nil end
  if type(first) ~= "string" or first == "" then return nil end
  if type(surname) == "string" and surname ~= "" then
    return nicknameByFullName[first .. " " .. surname]
  end
  return nicknameByFullName[first]
end

local function ResolveDisplayName(unit, name, fullName, playerOnlyPrevalidated, identityPrepared)
  if not UnitName then
    return nil
  end

  if name == nil and identityPrepared ~= true then
    name = UnitName(unit)
  end
  local nameSecret = issecretvalue(name) == true
  if not nameSecret and name == nil then
    return ""
  end

  if playerOnlyPrevalidated ~= true and UnitIsPlayer then
    local isPlayer = UnitIsPlayer(unit)
    if issecretvalue(isPlayer) == true or isPlayer ~= true then
      return name
    end
  end

  if nameSecret then
    return name
  end

  if type(name) ~= "string" or name == "" then
    return name
  end

  if nicknameCacheCount <= 0 then
    return name
  end

  if HAS_SURNAMES then
    -- The whole name or nothing: another "First" is another player.
    return CleanDisplayName(SurnameNickname(unit), name)
  end

  if fullName == nil and identityPrepared ~= true then
    fullName = FullNameForUnit(unit)
  end
  if fullName then
    -- Another realm's entry is another player; an entry saved without a realm still counts.
    return CleanDisplayName(nicknameByFullName[fullName] or nicknameByFullName[name], name)
  end

  return CleanDisplayName(nicknameByName[name], name)
end

local function UpdateResolver()
  local _, settings, nicknames = GetNSRT()
  if not settings then
    return false
  end

  local enabled = MSUFIntegrationEnabled() and NSRTSettingsEnabled(settings)
  local nicknameCount = enabled and RebuildNicknameCache(nicknames) or 0
  if enabled and nicknameCount > 0 then
    if not providerRegistered then
      local ok = NicknameAPI.RegisterProvider(PROVIDER_OWNER, {
        resolve = ResolveDisplayName,
        priority = PROVIDER_PRIORITY,
        playerOnly = true,
      })
      providerRegistered = ok == true
    else
      NicknameAPI.NotifyChanged(PROVIDER_OWNER)
    end
  else
    RebuildNicknameCache(nil)
    if providerRegistered then
      NicknameAPI.UnregisterProvider(PROVIDER_OWNER)
      providerRegistered = false
    end
  end
  return true
end

local function QueuePostCombatRefresh()
  pendingNameRefresh = true
  if eventFrame then
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  end
end

local function RefreshNamesNow()
  UpdateResolver()
end

local function RefreshNames()
  if InCombat() then
    QueuePostCombatRefresh()
    return
  end
  RefreshNamesNow()
end

ExportPublic("MSUF_NSRTNicknames_ApplySetting", RefreshNames)

local function RegisterNSRTCallbacks()
  if callbacksRegistered then
    return true
  end
  local api = GetNSRT()
  local register = api and api.RegisterCallback
  if type(register) ~= "function" then
    return false
  end
  register(CALLBACK_OWNER, "NSRT_NICKNAME_UPDATED", RefreshNames)
  register(CALLBACK_OWNER, "MSUF_NICKNAME_TOGGLE", RefreshNames)
  callbacksRegistered = true
  return true
end

local function StopDiscoveryEvents()
  if not eventFrame then
    return
  end
  eventFrame:UnregisterEvent("ADDON_LOADED")
  eventFrame:UnregisterEvent("PLAYER_LOGIN")
  eventFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
end

local function TryEnableNSRT(stopAfterThisEvent)
  local ready = UpdateResolver()
  local registered = RegisterNSRTCallbacks()
  if (ready and registered) or stopAfterThisEvent then
    StopDiscoveryEvents()
  end
  return ready
end

if CreateFrame then
  eventFrame = CreateFrame("Frame")
  eventFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
      if not InCombat() then
        eventFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if pendingNameRefresh then
          pendingNameRefresh = false
          RefreshNamesNow()
        end
      end
      return
    end
    TryEnableNSRT(event == "PLAYER_ENTERING_WORLD")
  end)
  eventFrame:RegisterEvent("ADDON_LOADED")
  eventFrame:RegisterEvent("PLAYER_LOGIN")
  eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
end

-- Not tried while this file loads: the nickname switch lives in the profile,
-- and the SavedVariables arrive after every file ran. A try at load could see
-- NSRT ready with no profile, stop the discovery events and keep nicknames on
-- for a player who turned the integration off. MSUF's own ADDON_LOADED (right
-- after its SavedVariables), PLAYER_LOGIN and PLAYER_ENTERING_WORLD try it.
