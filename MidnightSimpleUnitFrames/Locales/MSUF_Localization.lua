--- ============================================================================
--- MidnightSimpleUnitFrames - Localization Core
---
--- Single-locale localization scaffold:
--- - MSUF.L: active translation table with fallback to the key itself.
--- - MSUF.LOCALE: locale selected from SavedVariables at ADDON_LOADED.
--- - Locale files register cold loader functions while the addon files execute;
---   after SavedVariables are available, only the selected loader is run.
--- - Changing locale requires ReloadUI.
--- - MSUF.SetLocale(locale): records whether a reload is required. It never rebuilds
---   translation tables during play.
---
--- Translator workflow:
--- - Add translations in the matching Locales/<locale>.lua file.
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
function MSUF.GetCharacterProfileKey()
    local name, second = UnitName("player")
    local realm = GetRealmName()
    if issecretvalue and (issecretvalue(name) or issecretvalue(realm)) then return nil end
    if type(name) ~= "string" or name == "" then return nil end
    if MSUF.Client.HasCharacterSurnames then
        if issecretvalue and issecretvalue(second) then return nil end
        if type(second) ~= "string" then second = "" end
    else second = "" end
    if second ~= "" then
        local separators = Constants and Constants.CharacterNameSeparatorConsts
        local separator = separators and separators.CHARACTERNAME_SURNAME_SEPARATOR
        if type(separator) ~= "string" then return nil end
        name = name .. separator .. second
    end
    if type(realm) ~= "string" then realm = "" end
    return name .. "-" .. realm
end

-- When the realm disappears, look for a unique old full-name binding.
-- Only use the shorter 6.5x key for an exact lookup, as on older clients.
function MSUF.GetLegacyCharacterProfileKey(characters, charKey)
    if not MSUF.Client.HasCharacterSurnames then return nil end
    local name = UnitName("player")
    local realm = GetRealmName()
    if issecretvalue and (issecretvalue(name) or issecretvalue(realm)) then return nil end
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

--- In an English pack an identity pair (key == value) reads the same through
--- the fallback, so storing it only costs a hash node and keeps its key string
--- alive: ~4,400 lines, ~0.5 MB. FinalizeLocale drops them on write for enUS
--- and enGB only. Other packs keep theirs, because there an identity entry
--- marks text that is deliberately the same in that language.
local IDENTITY_FREE_LOCALES = { enUS = true, enGB = true }

local function SkipIdentityWrite(tableRef, k, v)
    if k ~= v then rawset(tableRef, k, v) end
end

EnsureFallback(L)

MSUF.LocaleRegistry = {}

local LocaleLoaders = {}
local LocaleFinalizers = {}
local LocaleCallbacks = {}
local localeFinalized = false
local localeFinalizing = false

--- Defensive sink for third-party callers that try to register an inactive pack.
--- Built-in packs return before registration, so this table never receives data.
local INACTIVE_LOCALE = setmetatable({}, { __newindex = function() end })

local function NormalizeLocale(locale)
    if not MSUF.SUPPORTED_LOCALES[locale or ""] then locale = CLIENT_LOCALE end
    if not MSUF.SUPPORTED_LOCALES[locale or ""] then locale = "enUS" end
    return locale
end

function MSUF.RegisterLocale(locale)
    if locale == MSUF.LOCALE then return L end
    return INACTIVE_LOCALE
end

function MSUF.RegisterLocaleLoader(locale, loader)
    if localeFinalized or not MSUF.SUPPORTED_LOCALES[locale or ""] or type(loader) ~= "function" then return false end
    LocaleLoaders[locale] = loader
    return true
end

function MSUF.RegisterLocaleFinalizer(loader)
    if localeFinalized or type(loader) ~= "function" then return false end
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
    if localeFinalized or type(key) ~= "string" or type(callback) ~= "function" then return false end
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
    if localeFinalized or localeFinalizing then return MSUF.LOCALE end
    localeFinalizing = true
    MSUF.LOCALE = NormalizeLocale(SavedLocale())
    if not LocaleLoaders[MSUF.LOCALE] then
        local requested = MSUF.LOCALE
        local addons = C_AddOns
        local loadAddon = addons and addons.LoadAddOn
        MSUF.LocaleAddonName = "MidnightSimpleUnitFrames_Locales"
        if InCombatLockdown() then
            MSUF.LocaleAddonLoaded, MSUF.LocaleAddonLoadError = false, "combat"
        elseif loadAddon then
            MSUF.LocaleAddonLoaded, MSUF.LocaleAddonLoadError = loadAddon(MSUF.LocaleAddonName)
        else
            MSUF.LocaleAddonLoaded, MSUF.LocaleAddonLoadError = false, "unavailable"
        end
        if not LocaleLoaders[requested] then
            local fallback = NormalizeLocale(CLIENT_LOCALE)
            MSUF.LOCALE = LocaleLoaders[fallback] and fallback or "enUS"
            -- Runs before the language pack loads below, so this line prints in English.
            MSUF.Chat("warn", "The menu language %s could not be loaded, so MSUF uses %s. Turn on "
                .. "\"Midnight Simple Unit Frames - Locales\" in the AddOns list, then type /reload outside combat.",
                MSUF.LOCALE_NAMES[requested] or requested, MSUF.LOCALE_NAMES[MSUF.LOCALE] or MSUF.LOCALE)
        end
    end
    -- Companion chunks register synchronously before this seal. Nested
    -- ADDON_LOADED callbacks cannot finalize twice while they are loading.
    localeFinalized = true
    localeFinalizing = false
    Wipe(L)
    local meta = getmetatable(L)
    if IDENTITY_FREE_LOCALES[MSUF.LOCALE] and meta and meta.__newindex == nil then
        meta.__newindex = SkipIdentityWrite
    end
    local loader = LocaleLoaders[MSUF.LOCALE]
    Wipe(LocaleLoaders)
    if type(loader) == "function" then loader() end

    for i = 1, #LocaleFinalizers do
        LocaleFinalizers[i]()
    end
    Wipe(LocaleFinalizers)

    MSUF.LocaleRegistry = { [MSUF.LOCALE] = L }
    for _, callback in pairs(LocaleCallbacks) do callback(MSUF.LOCALE) end
    Wipe(LocaleCallbacks)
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

--- Core TOCs select the client text locale. The companion registers every
--- pack only when a saved menu language has no loader; finalization executes
--- the selected pack and releases every inactive loader afterward.
MSUF.LocaleAddonName = nil
MSUF.LocaleAddonLoaded = nil
MSUF.LocaleAddonLoadError = nil
