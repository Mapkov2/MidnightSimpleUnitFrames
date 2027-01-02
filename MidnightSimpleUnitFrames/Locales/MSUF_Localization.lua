--- ============================================================================
--- MidnightSimpleUnitFrames - Localization Core
---
--- Single-locale localization scaffold:
--- - MSUF.L: active translation table with fallback to the key itself.
--- - MSUF.LOCALE: locale selected from SavedVariables at ADDON_LOADED.
--- - Core registers compact loaders for all possible saved languages.
---   Options carries the client pack and English wording. Other overrides use the companion.
--- - Changing locale requires ReloadUI.
--- - MSUF.SetLocale(locale): records whether a reload is required. It never rebuilds
---   translation tables during play.
---
--- Translator workflow:
--- - Edit Locales/<locale>.lua and run tools/generate_module_manifest.py --write.
--- - Keys are the original English UI strings (the current UI text).
---
--- Notes:
--- - This is UI-only (no combat/secure/secret interactions).
--- - Safe: does not touch protected frames or unit APIs.
--- ============================================================================
local addonName, MSUF = ...
MSUF = MSUF or {}

---@diagnostic disable-next-line: undefined-global
local CLIENT_LOCALE = (type(GetLocale) == "function" and GetLocale()) or "enUS"

MSUF.SUPPORTED_LOCALES = MSUF.SUPPORTED_LOCALES or {
    enUS = true,
    enGB = true,
    deDE = true,
    esES = true,
    esMX = true,
    frFR = true,
    itIT = true,
    koKR = true,
    ptBR = true,
    ruRU = true,
    zhCN = true,
    zhTW = true,
}

MSUF.LOCALE_NAMES = MSUF.LOCALE_NAMES or {
    enUS = "English (US)",
    enGB = "English (UK)",
    deDE = "Deutsch",
    esES = "Español (EU)",
    esMX = "Español (AL)",
    frFR = "Français",
    itIT = "Italiano",
    koKR = "한국어",
    ptBR = "Português (BR)",
    ruRU = "Русский",
    zhCN = "简体中文",
    zhTW = "繁體中文",
}

local function LocaleFromDB(db)
    local general = type(db) == "table" and db.general
    local value = type(general) == "table" and general.menuLocale
    if type(value) == "string" and MSUF.SUPPORTED_LOCALES[value] then return value end
    return nil
end

-- Pure startup choice shared with profile binding. Locale loading must use
-- the same donor as a missing-profile repair without initializing runtime UI.
-- legacyKey (optional) names an earlier binding of the same character; it is
-- read only while the character has no binding of its own.
function MSUF.ResolveStartupProfile(globalDB, legacyDB, charKey, legacyKey)
    local profiles = type(globalDB) == "table" and globalDB.profiles
    local characters = type(globalDB) == "table" and globalDB.char
    local character = type(characters) == "table" and characters[charKey]
    if type(character) ~= "table" and type(characters) == "table"
        and type(legacyKey) == "string" and legacyKey ~= charKey then
        character = characters[legacyKey]
    end
    local active = type(character) == "table" and character.activeProfile
    if type(active) ~= "string" or active == "" then active = nil end
    if type(profiles) ~= "table" or not next(profiles) then
        return active or "Default", type(legacyDB) == "table" and legacyDB or nil
    end
    if not active then
        local meta = globalDB.global
        local configured = type(meta) == "table" and meta.defaultProfileForNewChars
        active = type(configured) == "string" and type(profiles[configured]) == "table"
            and configured or "Default"
    end
    if type(profiles[active]) == "table" then return active, profiles[active] end
    if type(profiles.Default) == "table" then return active, profiles.Default end
    local first
    for name, profile in pairs(profiles) do
        if type(name) == "string" and name ~= "" and type(profile) == "table"
            and (not first or name < first) then first = name end
    end
    return active, first and profiles[first] or nil
end

-- Profile ownership uses the full character identity, independently of the
-- display-name setting. Forever returns a surname where other clients return
-- a realm; their ordinary name-realm keys therefore stay unchanged.
function MSUF.GetCharacterProfileKey(includeParts)
    local name, second = UnitName("player")
    local realm = GetRealmName()
    if issecretvalue and (issecretvalue(name) or issecretvalue(realm)) then return nil end
    if type(name) ~= "string" or name == "" then return nil end
    if MSUF.Client.HasCharacterSurnames then
        if issecretvalue and issecretvalue(second) then return nil end
        if type(second) ~= "string" then second = "" end
    else second = "" end
    local firstName = name
    if second ~= "" then
        local separators = Constants and Constants.CharacterNameSeparatorConsts
        local separator = separators and separators.CHARACTERNAME_SURNAME_SEPARATOR
        if type(separator) ~= "string" then return nil end
        name = name .. separator .. second
    end
    if type(realm) ~= "string" then realm = "" end
    local key = name .. "-" .. realm
    if includeParts then return key, firstName, realm end
    return key
end

-- When the realm disappears, look for a unique old full-name binding.
-- Only use the shorter 6.5x key for an exact lookup, as on older clients.
function MSUF.GetLegacyCharacterProfileKey(characters, charKey, name, realm)
    if not MSUF.Client.HasCharacterSurnames then return nil end
    -- Startup passes the same public name and realm that made the full key.
    if issecretvalue and issecretvalue(name) then return nil end
    if name == nil then
        name = UnitName("player")
        realm = GetRealmName()
        if issecretvalue and issecretvalue(name) then return nil end
    end
    if issecretvalue and issecretvalue(realm) then return nil end
    if type(name) ~= "string" or name == "" then return nil end
    charKey = charKey or MSUF.GetCharacterProfileKey()
    if not charKey then return nil end
    local firstNameKey = name .. "-"
    if type(realm) == "string" and realm ~= "" then
        local legacyKey = firstNameKey .. realm
        if legacyKey ~= charKey then return legacyKey end
        return nil
    end
    if type(characters) ~= "table" or type(characters[charKey]) == "table" then return nil end
    local found
    for key, entry in pairs(characters) do
        if type(key) == "string" and #key > #charKey and key:sub(1, #charKey) == charKey
            and type(entry) == "table" and getmetatable(entry) == nil then
            if found then return nil end
            found = key
        end
    end
    if found then return found end
    if firstNameKey ~= charKey and type(characters[firstNameKey]) == "table" then
        return firstNameKey
    end
end

local function ActiveProfileLocale()
    local globalDB = rawget(_G, "MSUF_GlobalDB")
    local unitName = _G.UnitName
    local getRealmName = _G.GetRealmName
    if type(unitName) ~= "function" or type(getRealmName) ~= "function" then return nil end
    local key = MSUF.GetCharacterProfileKey()
    if not key then return nil end
    local _, profile = MSUF.ResolveStartupProfile(globalDB, rawget(_G, "MSUF_DB"), key,
        MSUF.GetLegacyCharacterProfileKey(type(globalDB) == "table" and globalDB.char, key))
    return LocaleFromDB(profile)
end

local function SavedLocale()
    local value = ActiveProfileLocale()
    if value then return value end
    return CLIENT_LOCALE
end

MSUF.CLIENT_LOCALE = CLIENT_LOCALE
--- SavedVariables are not reliable while addon Lua files are still executing.
--- Keep the client locale as a harmless provisional value until ADDON_LOADED,
--- when the active profile and its menuLocale can be resolved deterministically.
MSUF.LOCALE = CLIENT_LOCALE
if not MSUF.SUPPORTED_LOCALES[MSUF.LOCALE] then MSUF.LOCALE = "enUS" end

MSUF.L = MSUF.L or {}
local L = MSUF.L

local function EnsureFallback(tableRef)
    if not getmetatable(tableRef) then
        setmetatable(tableRef, { __index = function(_, k) return k end })
    end
end

--- English falls back to the original key. Skip redundant writes in the
--- active dictionary and omit the built-in template when this rule applies.
--- Other languages keep explicit matches, including deliberate loanwords.
local IDENTITY_FREE_LOCALES = { enUS = true, enGB = true }

local function SkipIdentityWrite(tableRef, k, v)
    if k ~= v then rawset(tableRef, k, v) end
end

EnsureFallback(L)

MSUF.LocaleRegistry = {}

local LocaleLoaders = {}
local LocaleFinalizers = {}
local LocaleCallbacks = {}
MSUF.LocaleFinalized = false
local loadingFullLocale = false
local sharedLocale = false
local fallbackKeys, fallbackCallbacks
local localeFinalizing = false

--- Defensive sink for third-party callers that try to register an inactive pack.
--- Built-in packs return before registration, so this table never receives data.
local INACTIVE_LOCALE = setmetatable({}, { __newindex = function() end })

local function NormalizeLocale(locale)
    if not MSUF.SUPPORTED_LOCALES[locale or ""] then locale = CLIENT_LOCALE end
    if not MSUF.SUPPORTED_LOCALES[locale or ""] then locale = "enUS" end
    return locale
end

-- Only a saved override shared before Options opens needs to distinguish
-- the compact Core keys from entries subsequently contributed by Suite.
local function ShareLocale()
    if sharedLocale or not MSUF.LocaleFinalized or MSUF.LocaleAddonLoaded then return end
    sharedLocale = true
    if MSUF.LOCALE ~= NormalizeLocale(CLIENT_LOCALE) then
        fallbackKeys = {}
        for key in pairs(L) do fallbackKeys[#fallbackKeys + 1] = key end
    end
end

function MSUF.RegisterLocale(locale)
    if locale == MSUF.LOCALE then
        ShareLocale()
        return L
    end
    return INACTIVE_LOCALE
end

function MSUF.RegisterLocaleLoader(locale, loader, fallback, builtin)
    if not MSUF.SUPPORTED_LOCALES[locale or ""] or type(loader) ~= "function" then return false end
    if MSUF.LocaleFinalized then
        -- The companion can also be loaded directly. Never retain its chunks.
        if locale ~= MSUF.LOCALE or MSUF.LocaleAddonLoaded then return false end
        -- Suite may already have translated a key that Core repeats verbatim.
        -- Built-in packs stage only those entries. Other loaders keep the original
        -- single-argument contract and merge their entire dictionary as before.
        local entries = sharedLocale and {} or L
        if builtin then
            local live = L
            if IDENTITY_FREE_LOCALES[locale] then
                local meta = getmetatable(L)
                if fallback or not meta or meta.__newindex ~= SkipIdentityWrite then live = nil end
            end
            loader(entries, live)
        else
            loader(entries)
        end
        if entries ~= L then
            for k, v in pairs(entries) do
                if k ~= v or fallback or rawget(L, k) == nil then L[k] = v end
            end
        end
        fallbackKeys, fallbackCallbacks = nil, nil
        MSUF.LocaleAddonLoaded, MSUF.LocaleAddonLoadError = true, nil
        return true
    end
    LocaleLoaders[locale] = loader
    return true
end

function MSUF.RegisterLocaleFinalizer(loader)
    if MSUF.LocaleFinalized or type(loader) ~= "function" then return false end
    LocaleFinalizers[#LocaleFinalizers + 1] = loader
    return true
end

function MSUF.GetEffectiveLocale()
    return MSUF.LOCALE or CLIENT_LOCALE or "enUS"
end

function MSUF.ResolveConfiguredLocale(db)
    return LocaleFromDB(db) or CLIENT_LOCALE or "enUS"
end

function MSUF.SetLocale(locale)
    locale = NormalizeLocale(locale)
    local reloadRequired = locale ~= MSUF.LOCALE
    MSUF.PendingLocale = reloadRequired and locale or nil
    MSUF.LocaleReloadRequired = reloadRequired or nil
    return MSUF.LOCALE, reloadRequired
end

function MSUF.RegisterLocaleCallback(key, callback)
    if MSUF.LocaleFinalized or type(key) ~= "string" or type(callback) ~= "function" then return false end
    LocaleCallbacks[key] = callback
    return true
end

function MSUF.Translate(text)
    if type(text) ~= "string" then return text end
    local direct = rawget(L, text)
    if direct ~= nil then return direct end
    return text
end

--- Every MSUF chat line: one "MSUF:" prefix in the colour of its tone (info,
--- warn or error), then the translated text. Arguments format the text only
--- when given, so a plain sentence keeps any "%" it carries.
local CHAT_PREFIX = { info = "|cff00b7ebMSUF:|r ", warn = "|cffffd700MSUF:|r ", error = "|cffff4040MSUF:|r " }
function MSUF.ChatLine(tone, text, ...)
    text = MSUF.Translate(text)
    if select("#", ...) > 0 then text = string.format(text, ...) end
    return CHAT_PREFIX[tone] .. text
end
function MSUF.Chat(tone, text, ...)
    print(MSUF.ChatLine(tone, text, ...))
end
--- The one combat refusal (N15): slash commands print it, the menu shows it.
MSUF.COMBAT_REFUSAL = "Not available in combat."

--- Public global handle for external modules / debugging.
MSUF.ExportPublic("MSUF_L", L)

function MSUF.AddLocale(locale, dict)
    if locale ~= MSUF.LOCALE or type(dict) ~= "table" then return end
    ShareLocale()
    for k, v in pairs(dict) do
        if type(k) == "string" and type(v) == "string" then
            L[k] = v
        end
    end
end

local function Wipe(tableRef)
    for key in pairs(tableRef) do tableRef[key] = nil end
end

function MSUF.FinalizeLocale()
    if MSUF.LocaleFinalized or localeFinalizing then return MSUF.LOCALE end
    localeFinalizing = true
    MSUF.LOCALE = NormalizeLocale(SavedLocale())
    MSUF.LocaleFinalized = true
    localeFinalizing = false
    Wipe(L)
    local meta = getmetatable(L)
    if IDENTITY_FREE_LOCALES[MSUF.LOCALE] and meta and meta.__newindex == nil then
        meta.__newindex = SkipIdentityWrite
    end
    local loader = LocaleLoaders[MSUF.LOCALE]
    LocaleLoaders = nil
    if type(loader) == "function" then loader() end

    for i = 1, #LocaleFinalizers do
        LocaleFinalizers[i]()
    end
    LocaleFinalizers = nil

    MSUF.LocaleRegistry = { [MSUF.LOCALE] = L }
    -- If Options arrived early it resolves the final language before any
    -- binding or formatter caches it. Never replay the Options loader.
    if LocaleCallbacks.Options then
        LocaleCallbacks.Options(MSUF.LOCALE)
        LocaleCallbacks.Options = nil
    end
    for _, callback in pairs(LocaleCallbacks) do callback(MSUF.LOCALE) end
    if not MSUF.LocaleAddonLoaded and MSUF.LOCALE ~= NormalizeLocale(CLIENT_LOCALE) then
        fallbackCallbacks = LocaleCallbacks
    end
    LocaleCallbacks = nil
    return MSUF.LOCALE
end

if type(_G.CreateFrame) == "function" then
    local localeFrame = _G.CreateFrame("Frame")
    localeFrame:RegisterEvent("ADDON_LOADED")
    localeFrame:SetScript("OnEvent", function(self, _, loadedAddon)
        if loadedAddon ~= addonName then return end
        self:UnregisterEvent("ADDON_LOADED")
        self:SetScript("OnEvent", nil)
        MSUF.FinalizeLocale()
    end)
end

-- Options calls this before any menu file caches translated labels. The
-- active pack writes into the same table used by Core and Suite throughout.
MSUF.LocaleAddonName = "MidnightSimpleUnitFrames_Locales"
function MSUF.EnsureFullLocaleLoaded(clientLoader, builtin, englishLoader)
    if MSUF.LocaleAddonLoaded then return true end
    if not MSUF.LocaleFinalized or loadingFullLocale then return false end
    local client = NormalizeLocale(CLIENT_LOCALE)
    local requested = MSUF.LOCALE
    if requested ~= client or not clientLoader then
        -- English needs only wording overrides when identity keys fall through
        -- to the original text. Keep full packs for custom dictionaries.
        if englishLoader and IDENTITY_FREE_LOCALES[requested] then
            local meta = getmetatable(L)
            if meta and meta.__newindex == SkipIdentityWrite then
                return MSUF.RegisterLocaleLoader(requested, englishLoader, nil, true)
            end
        end
        local inCombat = MSUF.HostAPIPlayerInCombat or InCombatLockdown
        local loadAddon = C_AddOns and C_AddOns.LoadAddOn
        if inCombat() then
            MSUF.LocaleAddonLoadError = "combat"
        elseif not loadAddon then
            MSUF.LocaleAddonLoadError = "unavailable"
        else
            loadingFullLocale = true
            local _, reason = loadAddon(MSUF.LocaleAddonName)
            loadingFullLocale = false
            if MSUF.LocaleAddonLoaded then return true end
            MSUF.LocaleAddonLoadError = reason or "missing locale"
        end
        if not clientLoader then return false end
        MSUF.Chat("warn", "The menu language %s could not be loaded, so MSUF uses %s. Turn on "
            .. "\"Midnight Simple Unit Frames - Locales\" in the AddOns list, then type /reload outside combat.",
            MSUF.LOCALE_NAMES[requested] or requested, MSUF.LOCALE_NAMES[client] or client)
        -- Some packs only fill untranslated keys. Remove the old Core
        -- values in place, retaining Suite-only text and the shared handle.
        if fallbackKeys then
            for _, key in ipairs(fallbackKeys) do L[key] = nil end
        else
            Wipe(L)
        end
        MSUF.LOCALE = client
        MSUF.LocaleRegistry[requested], MSUF.LocaleRegistry[client] = nil, L
        local meta = getmetatable(L)
        if meta and (meta.__newindex == nil or meta.__newindex == SkipIdentityWrite) then
            meta.__newindex = IDENTITY_FREE_LOCALES[client] and SkipIdentityWrite or nil
        end
    end
    local refresh = fallbackCallbacks
    local loaded = MSUF.RegisterLocaleLoader(client, clientLoader, requested ~= client, builtin)
    if refresh then
        for _, callback in pairs(refresh) do callback(client) end
    end
    return loaded
end
