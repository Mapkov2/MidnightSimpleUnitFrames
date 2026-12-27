-- Shared statusbar media resolution; castbar styling remains with Castbars.
local _, MSUF = ...
MSUF.Media = MSUF.Media or {}
local Media = MSUF.Media
local ExportPublic = MSUF.ExportPublic
local FILE = "Runtime/MSUF_MediaRuntime.lua"
local IsKnownFileAsset = MSUF.Require("MSUF_IsKnownFileAsset", FILE)
local EnsureDBProvider = MSUF.Require("MSUF_EnsureDB", FILE)
local SharedMedia = MSUF.Require("MSUF_GetSharedMedia", FILE)
local lsm = MSUF.LSM
local function EnsureDB()
    local db = MSUF_DB
    if not db then EnsureDBProvider() db = MSUF_DB end
    db.general = db.general or {}
    return db
end

local function GetLSM()
    local resolved = SharedMedia() or lsm
    if resolved then lsm = resolved end
    return resolved
end

local function IsKnownAsset(path)
    if type(path) ~= "string" or path == "" then return false end

    local validator = IsKnownFileAsset
    if validator(path) == false then
        return false
    end
    return true
end

local resolvedStatusbarTextureCache = {}

local function ClearCastbarTextureCache(cache)
    if type(cache) == "table" then
        for key in pairs(cache) do cache[key] = nil end
    end
end

local function ClearResolvedStatusbarTextureCache()
    resolvedStatusbarTextureCache = {}
    local core = MSUF.Castbars and MSUF.Castbars.Core
    if core then
        ClearCastbarTextureCache(core.CastbarTextureCache)
        ClearCastbarTextureCache(core.CastbarBackgroundTextureCache)
    end

    GetLSM()
end
Media.ClearResolvedStatusbarTextureCache = ClearResolvedStatusbarTextureCache
ExportPublic("MSUF_ClearResolvedStatusbarTextureCache", Media.ClearResolvedStatusbarTextureCache)

local function ResolveExternalTexture(key)
    local media = GetLSM()
    local path
    -- Fetch honors SetGlobal even for missing keys. Keep unregistered file paths literal.
    if (key:find("\\") or key:find("/")) and not (media and media.IsValid and media:IsValid("statusbar", key)) then
        path = key
    elseif media and type(media.Fetch) == "function" then
        path = media:Fetch("statusbar", key, true)
    end
    if IsKnownAsset(path) then return path, true end
    return nil, false
end

local function ResolveStatusbarTextureKey(key)
    if type(key) ~= "string" or key == "" then return "Interface\\TargetingFrame\\UI-StatusBar" end

    local cached = resolvedStatusbarTextureCache[key]
    if cached then return cached end

    local builtin = Media.BUILTIN_BAR_TEXTURES
    local resolved = type(builtin) == "table" and builtin[key]
    if not resolved or not IsKnownAsset(resolved) then resolved = ResolveExternalTexture(key) end
    if not resolved then return "Interface\\TargetingFrame\\UI-StatusBar" end

    resolvedStatusbarTextureCache[key] = resolved
    return resolved
end
Media.ResolveStatusbarTextureKey = ResolveStatusbarTextureKey
ExportPublic("MSUF_ResolveStatusbarTextureKey", Media.ResolveStatusbarTextureKey)

Media.BUILTIN_BAR_TEXTURES = Media.BUILTIN_BAR_TEXTURES or {
    ["MSUF Blizzard Cast"] = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Castbars\\CastFill.tga",
    Blizzard = "Interface\\TargetingFrame\\UI-StatusBar",
    Flat = "Interface\\Buttons\\WHITE8x8",
    ["MSUF Lucent"] = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Bars\\MSUF_Lucent_v2.tga",
    RaidHP = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill",
    RaidPower = "Interface\\RaidFrame\\Raid-Bar-Resource-Fill",
    -- Blizzard's own absorb art; the absorb bar adds the shield's stripes over Shield-Fill.
    ["Blizzard Absorb"] = "Interface\\RaidFrame\\Shield-Fill",
    ["Blizzard Heal Absorb"] = "Interface\\RaidFrame\\Absorb-Fill",
    Skills = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar",
    Outline = "Interface\\Tooltips\\UI-Tooltip-Background",
    TooltipBorder = "Interface\\Tooltips\\UI-Tooltip-Border",
    DialogBG = "Interface\\DialogFrame\\UI-DialogBox-Background",
    Parchment = "Interface\\AchievementFrame\\UI-Achievement-StatsBackground",
}
ExportPublic("MSUF_BUILTIN_BAR_TEXTURES", Media.BUILTIN_BAR_TEXTURES)

local function GetBarTexture(general)
    general = general or EnsureDB().general
    return ResolveStatusbarTextureKey(general and general.barTexture)
end
Media.GetBarTexture = GetBarTexture
ExportPublic("MSUF_GetBarTexture", Media.GetBarTexture)

local function GetBarBackgroundTexture(general)
    general = general or EnsureDB().general
    local key = general and general.barBackgroundTexture
    if key == nil or key == "" then key = general and general.barTexture end
    return ResolveStatusbarTextureKey(key)
end
Media.GetBarBackgroundTexture = GetBarBackgroundTexture
ExportPublic("MSUF_GetBarBackgroundTexture", Media.GetBarBackgroundTexture)

local function ResolveTextureCandidate(key)
    if type(key) ~= "string" or key == "" then return nil, true end

    local builtin = Media.BUILTIN_BAR_TEXTURES
    if type(builtin) == "table" then
        local path = builtin[key]
        if type(path) == "string" and path ~= "" then
            if IsKnownAsset(path) then return path, true end
            return nil, false
        end
    end

    return ResolveExternalTexture(key)
end

Media.ResolveTextureCandidate = ResolveTextureCandidate
