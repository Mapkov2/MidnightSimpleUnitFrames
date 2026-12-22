--- Versioned public nickname-provider API for unit and group frame display names.
--- Providers are never invoked in combat. Changes received in combat are
--- coalesced and applied once after PLAYER_REGEN_ENABLED.
---
--- Foreign symbols this file depends on: none. This is the inbound side of
--- the integration: third-party addons (and MSUF_Integration_NSRTNicknames.lua)
--- register resolvers through MSUF.API.Nicknames. A raising resolver is
--- quarantined until explicitly registered again. Only Blizzard API is read here (UnitName,
--- UnitFullName, UnitIsPlayer, GetNormalizedRealmName, InCombatLockdown,
--- issecretvalue).

local _, MSUF = ...

local Text = MSUF.UFText
if not Text then return end

local UnitName = Text.UnitName or UnitName
local UnitFullName = UnitFullName
local UnitIsPlayer = UnitIsPlayer
local ReadUnitIsPlayerCached = MSUF.UF and MSUF.UF.ReadUnitIsPlayerCached
local GetNormalizedRealmName = GetNormalizedRealmName
local CreateFrame = Text.CreateFrame or CreateFrame
local InCombatLockdown = Text.InCombatLockdown or InCombatLockdown
local issecretvalue = issecretvalue
local type = type
local pairs = pairs
local sort = table.sort
-- Providers are foreign code inside every name update: a record is marked
-- failed before its resolver runs and cleared when it returns, so one that
-- raised stays quarantined and cuts no later update.
local CallQuarantined = MSUF.CallQuarantined

local API = { VERSION = 1 }
local providers = {}
local orderedProviders = {}
local providerCount = 0
local playerOnlyProviderCount = 0
local resolverInstalled = false
local orderDirty = false
local pendingApply = false
local pendingPaint = false
local eventFrame
local EnsurePostCombatEvent

-- Each realm has its own name map. Entries without a usable realm are for out-of-combat lookups only.
local resolved, nonPlayers = {}, {}
local UNKNOWN_REALM = {}

local function InCombat()
  return InCombatLockdown and InCombatLockdown() == true
end

local function ValidOwner(owner)
  return type(owner) == "string"
    and owner ~= ""
    and #owner <= 80
    and owner:match("^[%w_.%-]+$") ~= nil
end

local function ValidNotificationUnit(unit)
  if issecretvalue(unit) then return false end
  return unit == nil or (type(unit) == "string" and unit ~= "" and #unit <= 80)
end

local function FiniteNumber(value)
  return type(value) == "number"
    and value == value
    and value > -math.huge
    and value < math.huge
end

local function OwnerKey(owner)
  return owner:lower()
end

local function Wipe(tbl)
  for key in pairs(tbl) do
    tbl[key] = nil
  end
end

local function OwnRealm()
  local realm = GetNormalizedRealmName and GetNormalizedRealmName()
  if not issecretvalue(realm) and type(realm) == "string" and realm ~= "" then return realm end
end

local function FullIdentity(nativeName, name, realm)
  if type(name) ~= "string" or name == "" then name = nativeName end
  if type(realm) ~= "string" or realm == "" then
    realm = OwnRealm()
    if not realm then return nil end
  end
  return name .. "-" .. realm, name, realm
end

local function FullNameForUnit(unit, nativeName)
  if not UnitFullName or issecretvalue(unit) or type(unit) ~= "string" or unit == "" then return nil end
  local name, realm = UnitFullName(unit)
  if issecretvalue(name) or issecretvalue(realm) then return nil end
  return FullIdentity(nativeName, name, realm)
end

local function ValidNativeName(unit)
  local nativeName
  if UnitName then nativeName = UnitName(unit) end
  if issecretvalue(nativeName) == true
    or type(nativeName) ~= "string"
    or nativeName == "" then
    return nil
  end
  return nativeName
end

local function UnitMatchesIdentity(unit, targetUnit, targetFullName)
  if issecretvalue(unit) then return false end
  if unit == targetUnit then return true end
  if type(targetFullName) ~= "string" or targetFullName == ""
    or type(unit) ~= "string" or unit == "" then
    return false
  end
  local nativeName = ValidNativeName(unit)
  if not nativeName then return false end
  return FullNameForUnit(unit, nativeName) == targetFullName
end

local function RebuildProviderOrder()
  Wipe(orderedProviders)
  providerCount = 0
  playerOnlyProviderCount = 0
  for _, record in pairs(providers) do
    providerCount = providerCount + 1
    if record.playerOnly == true then
      playerOnlyProviderCount = playerOnlyProviderCount + 1
    end
    orderedProviders[providerCount] = record
  end
  sort(orderedProviders, function(a, b)
    if a.priority == b.priority then
      return a.ownerKey < b.ownerKey
    end
    return a.priority > b.priority
  end)
  orderDirty = false
end

-- Only mixed provider sets need a second cache for pets and NPCs with a player's name.
local function CacheForUnit(unit, frame)
  if playerOnlyProviderCount == 0 then return resolved end
  local isPlayer, known
  if frame and ReadUnitIsPlayerCached then
    isPlayer, known = ReadUnitIsPlayerCached(frame, unit)
    if not known then return nil end
  elseif UnitIsPlayer then
    isPlayer = UnitIsPlayer(unit)
    if issecretvalue(isPlayer) then return nil end
  else
    return nil
  end
  if isPlayer == true then return resolved end
  if playerOnlyProviderCount < providerCount then return nonPlayers end
end

local function RequestPostCombatPaint(combatKnown)
  if not pendingPaint and not pendingApply and (combatKnown or InCombat()) then
    pendingPaint = true
    EnsurePostCombatEvent()
  end
end

local function ResolveMiss(cache, unit, nativeName, name, realm, fullName)
  if InCombat() then
    RequestPostCombatPaint(true)
    return nativeName
  end

  if not fullName and (name or realm) then fullName, name, realm = FullIdentity(nativeName, name, realm) end
  if not fullName then name, realm = nativeName, UNKNOWN_REALM end
  local names = cache[realm]
  if not names then
    names = {}
    cache[realm] = names
  elseif names[name] ~= nil then
    return names[name] or nativeName
  end

  local displayName = nativeName
  for i = 1, providerCount do
    local record = orderedProviders[i]
    if record and (not record.playerOnly or cache == resolved) then
      local ok, result = CallQuarantined(record, record.resolve, unit, nativeName, fullName, record.playerOnly or nil, true)
      if ok and issecretvalue(result) ~= true
        and type(result) == "string"
        and result ~= ""
        and result ~= nativeName then
        displayName = result
        break
      end
    end
  end

  names[name] = displayName ~= nativeName and displayName or false
  return displayName
end

local function ResolveDisplayName(unit, frame)
  local nativeName = UnitName(unit)
  if issecretvalue(nativeName) or not nativeName or nativeName == "" then
    RequestPostCombatPaint()
    return nativeName
  end
  if issecretvalue(unit) then return nativeName end

  local cache = resolved
  if playerOnlyProviderCount > 0 then
    cache = CacheForUnit(unit, frame)
    if not cache then return nativeName end
  end

  -- A token can change realms without changing its short name. Only an exact hit is safe during combat.
  if UnitFullName then
    local name, realm = UnitFullName(unit)
    if not issecretvalue(name) and not issecretvalue(realm) then
      local names = cache[realm]
      if names then
        local cached = names[name]
        if cached then return cached end
        if cached == false then return nativeName end
      elseif not realm or realm == "" then
        -- The client leaves out the player's own realm; the answer is stored under its name.
        names = cache[OwnRealm()]
        local cached = names and names[name]
        if cached ~= nil then return cached or nativeName end
      end
      return ResolveMiss(cache, unit, nativeName, name, realm)
    end
  end
  return ResolveMiss(cache, unit, nativeName)
end

local function SetResolver(resolver)
  if type(Text.SetDisplayNameResolver) == "function" then
    Text.SetDisplayNameResolver(resolver)
  else
    Text._pendingDisplayNameResolver = resolver
  end
end

local function SyncResolver()
  local shouldInstall = providerCount > 0 and UnitName ~= nil
  if shouldInstall == resolverInstalled then return end
  SetResolver(shouldInstall and ResolveDisplayName or nil)
  resolverInstalled = shouldInstall
end

local function RefreshUnitFrameName(frame, _, runtime, targetUnit, targetFullName)
  local active = frame and frame._msufActiveElements
  if not active then return false end
  local touched = false
  if active.NameText == true and runtime.UpdateName
    and (not targetUnit or UnitMatchesIdentity(frame.MSUFUnitKey, targetUnit, targetFullName)) then
    runtime.UpdateName(frame, "MSUF_NICKNAME_UPDATE", frame.MSUFUnitKey)
    touched = true
  end
  if active.Text == true and runtime.UpdateInline then
    -- The inline name belongs to another unit than the frame that shows it.
    local inline = frame._msufTextRuntime and frame._msufTextRuntime.inlineToT
    if not targetUnit or inline and UnitMatchesIdentity(inline.unit or "targettarget", targetUnit, targetFullName) then
      runtime.UpdateInline(frame, "MSUF_NICKNAME_UPDATE", nil)
      touched = true
    end
  end
  return touched
end

local function RefreshUnitFrameNames(unit, targetFullName)
  local UF = MSUF.UF
  local runtime = MSUF.UFTextRuntime
  if not (UF and UF.ForEachFrame and runtime) then return false end
  return UF.ForEachFrame(RefreshUnitFrameName, runtime, unit, targetFullName) == true
end

local function CollectMatchingGroupUnit(_, frameUnit, _, targetUnit, targetFullName, matchingUnits)
  if UnitMatchesIdentity(frameUnit, targetUnit, targetFullName) then
    matchingUnits[frameUnit] = true
  end
  return false
end

local function RefreshGroupFrameNames(unit, targetFullName)
  local GF = MSUF.GF
  if not (GF and GF.RefreshGroupNames) then return false end
  if unit and targetFullName and type(GF.ForEachFrame) == "function" then
    local matchingUnits = {}
    GF.ForEachFrame(CollectMatchingGroupUnit, true, unit, targetFullName, matchingUnits)
    local touched = false
    for matchingUnit in pairs(matchingUnits) do
      if GF.RefreshGroupNames(matchingUnit) == true then touched = true end
    end
    return touched
  end
  return GF.RefreshGroupNames(unit) == true
end

local function ApplyChanges()
  if InCombat() then return false end
  if orderDirty then RebuildProviderOrder() end
  Wipe(resolved)
  Wipe(nonPlayers)
  SyncResolver()
  RefreshUnitFrameNames()
  RefreshGroupFrameNames()
  return true
end

local function ApplyUnitChanges(unit)
  if InCombat() then return false end
  if orderDirty then return ApplyChanges() end
  local nativeName = ValidNativeName(unit)
  if not nativeName then return false end

  local fullName, name, realm = FullNameForUnit(unit, nativeName)
  if not fullName then return false end

  local cache = CacheForUnit(unit)
  if not cache then return false end
  local names = cache[realm]
  if names then names[name] = nil end
  local short = cache[UNKNOWN_REALM]
  if short then short[nativeName] = nil end

  SyncResolver()
  -- Prime the notified unit first so every alias uses the same provider result.
  ResolveMiss(cache, unit, nativeName, name, realm, fullName)
  RefreshUnitFrameNames(unit, fullName)
  RefreshGroupFrameNames(unit, fullName)
  return true
end

local function FlushPendingChanges()
  local apply, paint = pendingApply, pendingPaint
  pendingApply, pendingPaint = false, false
  if apply then
    ApplyChanges()
  elseif paint then
    RefreshUnitFrameNames()
    RefreshGroupFrameNames()
  end
end

function EnsurePostCombatEvent()
  if not eventFrame and CreateFrame then
    eventFrame = CreateFrame("Frame")
    eventFrame:SetScript("OnEvent", function(_, event)
      if event ~= "PLAYER_REGEN_ENABLED" or InCombat() then return end
      eventFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
      FlushPendingChanges()
    end)
  end
  if eventFrame then
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  end
end

local function RequestApply(unit)
  if InCombat() then
    -- The unit can be somebody else by the end of combat, so the deferred pass drops every cached name.
    if not pendingApply and not pendingPaint then EnsurePostCombatEvent() end
    pendingApply = true
    return true, "deferred_combat"
  end

  if pendingApply then
    if eventFrame then eventFrame:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    FlushPendingChanges()
  elseif unit then
    ApplyUnitChanges(unit)
  else
    ApplyChanges()
  end
  return true
end

function API.GetVersion()
  return API.VERSION
end

function API.GetCapabilities()
  return {
    multipleProviders = true,
    priorities = true,
    cached = true,
    targetedUpdates = true,
    playerOnlyProviders = true,
    eventDriven = true,
    combatUpdates = false,
    polling = false,
  }
end

function API.RegisterProvider(owner, provider, priority)
  if not ValidOwner(owner) then return false, "invalid_owner" end

  local resolve = provider
  local playerOnly = false
  if type(provider) == "table" then
    resolve = provider.resolve
    priority = provider.priority
    playerOnly = provider.playerOnly == true
  end
  if type(resolve) ~= "function" then return false, "invalid_resolver" end
  if priority == nil then priority = 0 end
  if not FiniteNumber(priority) then return false, "invalid_priority" end

  local ownerKey = OwnerKey(owner)
  local current = providers[ownerKey]
  if current and current.resolve == resolve and current.priority == priority
    and current.playerOnly == playerOnly and not current.failed then
    return true, "unchanged"
  end

  local record = {
    owner = owner,
    ownerKey = ownerKey,
    resolve = resolve,
    priority = priority,
    playerOnly = playerOnly,
    failed = false,
  }
  providers[ownerKey] = record
  orderDirty = true
  return RequestApply()
end

function API.UnregisterProvider(owner)
  if not ValidOwner(owner) then return false, "invalid_owner" end
  local ownerKey = OwnerKey(owner)
  if not providers[ownerKey] then return true, "not_registered" end
  providers[ownerKey] = nil
  orderDirty = true
  return RequestApply()
end

function API.NotifyChanged(owner, unit)
  if not ValidOwner(owner) then return false, "invalid_owner" end
  if not ValidNotificationUnit(unit) then return false, "invalid_unit" end
  local record = providers[OwnerKey(owner)]
  if not record then return false, "not_registered" end
  return RequestApply(unit)
end

function API.IsProviderRegistered(owner)
  return ValidOwner(owner) and providers[OwnerKey(owner)] ~= nil or false
end

MSUF.API = MSUF.API or MSUF.Public or {}
MSUF.Public = MSUF.Public or MSUF.API
MSUF.API.Nicknames = API
MSUF.Public.Nicknames = API

-- Internal compatibility hook for the pre-provider display-name service.
Text.RefreshDisplayNames = RequestApply
