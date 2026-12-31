-- Kernel library adapter: centralizes optional library lookup, cache, and compatibility exports.
-- Runs during boot; callers should depend on exported helpers rather than direct LibStub probes.
local addonName, MSUF = ...
MSUF = MSUF or _G.MSUF_NS or _G.MSUF or {}
_G.MSUF = _G.MSUF or MSUF
local ExportPublic = MSUF.ExportPublic
--- The font, texture, castbar, class power and status icon owners load after
--- this file. Media can register (and in combat refresh synchronously) while
--- the core is still loading, so each refresh below resolves its owners as
--- optional and skips one that has not loaded yet.
local Optional = MSUF.Optional

local function GetLSM()
    local LSM = (MSUF and MSUF.LSM) or MSUF.PublicGlobals.MSUF_LSM
    if not LSM and type(_G.LibStub) == "function" then
        LSM = _G.LibStub("LibSharedMedia-3.0", true)
    end
    return LSM
end

local _MSUF_KnownFileAssetCache = {}
local _MSUF_LSMFontAssetPaths = {}
local _MSUF_FontApplyFailureSerial = tonumber(MSUF.PublicGlobals.MSUF_FontApplyFailureSerial) or 0
MSUF.ExportPublic("MSUF_FontApplyFailureSerial", _MSUF_FontApplyFailureSerial)
_G.MSUF_FontApplyEpoch = tonumber(_G.MSUF_FontApplyEpoch) or 0

local function MSUF_NormalizeFileAssetPath(asset)
    if type(asset) ~= "string" or asset == "" then return nil end
    return asset:gsub("/", "\\")
end

local function MSUF_FileAssetPathKey(asset)
    local normalized = MSUF_NormalizeFileAssetPath(asset)
    if not normalized then return nil end
    return normalized:lower(), normalized
end

local function MSUF_RememberLSMFontAsset(asset)
    local key, normalized = MSUF_FileAssetPathKey(asset)
    if key then
        -- The exact normalized entry is the allocation-free common lookup.
        -- The folded alias handles old/imported profiles with different case.
        _MSUF_LSMFontAssetPaths[normalized] = normalized
        _MSUF_LSMFontAssetPaths[key] = normalized
    end
    return normalized
end

local function MSUF_GetRegisteredLSMFontPath(asset)
    if type(asset) ~= "string" or asset == "" then return nil end
    local registered = _MSUF_LSMFontAssetPaths[asset]
    if registered then return registered end
    local key, normalized = MSUF_FileAssetPathKey(asset)
    if not key then return nil end
    return _MSUF_LSMFontAssetPaths[normalized] or _MSUF_LSMFontAssetPaths[key]
end

local function MSUF_IsRegisteredLSMFontPath(asset)
    return MSUF_GetRegisteredLSMFontPath(asset) ~= nil
end

local function MSUF_FileAssetPathsEqual(a, b)
    local aKey = MSUF_FileAssetPathKey(a)
    local bKey = MSUF_FileAssetPathKey(b)
    return aKey ~= nil and bKey ~= nil and aKey == bKey
end

local function MSUF_SeedLSMFontAssets(lsm)
    if not (lsm and type(lsm.HashTable) == "function") then return end
    local fonts = lsm:HashTable("font")
    if type(fonts) ~= "table" then return end
    for _, path in pairs(fonts) do
        MSUF_RememberLSMFontAsset(path)
    end
end

local function MSUF_GetLSMFontAsset(lsm, key)
    if not lsm or type(key) ~= "string" or key == "" then return nil end
    local path
    if type(lsm.HashTable) == "function" then
        local fonts = lsm:HashTable("font")
        if type(fonts) == "table" then path = fonts[key] end
    end
    if not path and type(lsm.Fetch) == "function" then
        path = lsm:Fetch("font", key, true)
    end
    return MSUF_RememberLSMFontAsset(path)
end

local function MSUF_FontApplicationMatches(fs, expectedPath, expectedSize)
    if not fs or type(fs.GetFont) ~= "function" then return true end
    local actualPath, actualSize = fs:GetFont()
    if not MSUF_FileAssetPathsEqual(expectedPath, actualPath) then return false end
    actualSize, expectedSize = tonumber(actualSize), tonumber(expectedSize)
    return actualSize ~= nil and expectedSize ~= nil and math.abs(actualSize - expectedSize) <= 0.01
end

local function MSUF_ApplyFontScaleAnimationMode(fs, flags)
    if not fs then return end
    local modes = _G.FontStringScaleAnimationMode
    if type(modes) ~= "table" or type(fs.SetScaleAnimationMode) ~= "function" then return end
    local useSlug = type(flags) == "string" and flags:upper():find("SLUG", 1, true) ~= nil
    local mode = useSlug and modes.Vertex or modes.FontSize
    if mode == nil or fs._msufFontScaleAnimationMode == mode then return end
    fs.SetScaleAnimationMode(fs, mode)
    do
fs._msufFontScaleAnimationMode = mode
end
end

--- SetFont validates assets/arguments natively; native errors propagate. On
--- the Mainline family (Midnight, WoW Forever) an unavailable asset returns
--- false, so the caller's fallback font runs. On Classic clients the return
--- value and immediate readback are no synchronous readiness guarantee on a
--- cold client: success is reported and readiness stays with the caller and
--- the font coordinator.
local SETFONT_RESULT_IS_READY = MSUF.Client.Family == "Mainline"
local function MSUF_SetFontChecked(fs, path, size, flags)
    local accepted = fs:SetFont(path, size, flags or "")
    if SETFONT_RESULT_IS_READY then return accepted ~= false end
    return true
end

local function MSUF_ClearFontStringApplyCaches(fs)
    if not fs then return end
    fs._msufFontAppliedPath = nil
    fs._msufFontAppliedSize = nil
    fs._msufFontAppliedFlags = nil
    fs._msufFontAppliedEpoch = nil
    fs._msufFontRequestPath = nil
    fs._msufFontRequestSize = nil
    fs._msufFontRequestFlags = nil
    fs._msufFontRequestAppliedPath = nil
    fs._msufFontRequestEpoch = nil
    fs._msufFontSource = nil
    fs._msufFontRev = nil
    fs._msufFontEpoch = nil
    fs._msufFont = nil
    fs._msufFontSize = nil
    fs._msufFontFlags = nil
    fs._msufFontAttemptEpoch = nil
    fs._msufTextFontEpoch = nil
    fs._msufStatusFont = nil
    fs._msufStatusFontSize = nil
    fs._msufStatusFontFlags = nil
    fs._msufStatusFontEpoch = nil
    fs._msufStatusFontAttemptEpoch = nil
    fs._msufCastbarFontEpoch = nil
    fs._msufFontScaleAnimationMode = nil
end

local function MSUF_MarkFontApplyFailed(path)
    _MSUF_FontApplyFailureSerial = _MSUF_FontApplyFailureSerial + 1
    MSUF.PublicGlobals.MSUF_FontApplyFailureSerial = _MSUF_FontApplyFailureSerial
    local notify = MSUF.PublicGlobals.MSUF_OnFontApplyFailed
    if type(notify) == "function" then notify(_MSUF_FontApplyFailureSerial, path) end
    return _MSUF_FontApplyFailureSerial
end

local function MSUF_IsKnownFileAsset(asset)
    asset = MSUF_NormalizeFileAssetPath(asset)
    if not asset then return false end

    local cacheKey = asset:lower()
    local cached = _MSUF_KnownFileAssetCache[cacheKey]
    if cached ~= nil then return cached end

    if cacheKey:sub(1, 17) == "interface\\addons\\" then
        _MSUF_KnownFileAssetCache[cacheKey] = true
        return true
    end

    local api = _G.C_UIFileAsset
    if type(api) ~= "table" then
        return nil
    end

    if type(api.IsKnownFile) == "function" then
        if api.IsKnownFile(asset) == true then
            _MSUF_KnownFileAssetCache[cacheKey] = true
            return true
        end
    end

    if type(api.GetFileID) == "function" then
        local fileID = api.GetFileID(asset)
        if type(fileID) == "number" then
            _MSUF_KnownFileAssetCache[cacheKey] = true
            return true
        end
    end

    -- 12.1 no longer publishes all new Interface texture filenames through the
    -- ManifestInterfaceData DB. Unknown here must stay "unknown", not "invalid".
    return nil
end

ExportPublic("MSUF_IsKnownFileAsset", MSUF.PublicGlobals.MSUF_IsKnownFileAsset or MSUF_IsKnownFileAsset)
ExportPublic("MSUF_GetRegisteredLSMFontPath", MSUF_GetRegisteredLSMFontPath, false)
ExportPublic("MSUF_IsRegisteredLSMFontPath", MSUF_IsRegisteredLSMFontPath, false)
ExportPublic("MSUF_FontApplicationMatches", MSUF_FontApplicationMatches)
ExportPublic("MSUF_ApplyFontScaleAnimationMode", MSUF_ApplyFontScaleAnimationMode)
ExportPublic("MSUF_ClearFontStringApplyCaches", MSUF_ClearFontStringApplyCaches)
ExportPublic("MSUF_SetFontChecked", MSUF_SetFontChecked)
ExportPublic("MSUF_MarkFontApplyFailed", MSUF_MarkFontApplyFailed)
MSUF.Util = MSUF.Util or {}
MSUF.Util.IsKnownFileAsset = MSUF.Util.IsKnownFileAsset or MSUF_IsKnownFileAsset

--- Shared Lib initialization (loaded BEFORE Options and Main)
--- Goal: stable MSUF.LSM reference regardless of load order / refactors.

local function TryInitLSM()
    if MSUF.LSM then return true end

    local libStub = _G.LibStub
    if not libStub then return false end

    --- LibStub("LibSharedMedia-3.0", true) returns nil if not available.
    local lsm = libStub("LibSharedMedia-3.0", true)
    if lsm then
        MSUF.LSM = lsm
        ExportPublic("MSUF_LSM", lsm)

        --- Inform Main (which caches LSM in a local upvalue) that LSM is now ready.
        if MSUF.PublicGlobals.MSUF_OnLSMReady then
            MSUF.PublicGlobals.MSUF_OnLSMReady(lsm)
        end

        return true
    end
    return false
end

local LSM_REGISTERED_EVENT = "LibSharedMedia_Registered"
local LSM_CALLBACK_OWNER = MSUF.LSMCallbackOwner
if type(LSM_CALLBACK_OWNER) ~= "table" then
    LSM_CALLBACK_OWNER = { name = "MSUF_LSM_CallbackOwner" }
    MSUF.LSMCallbackOwner = LSM_CALLBACK_OWNER
end

local _MSUF_StatusbarMediaRefreshPending = false
local _MSUF_StatusIconMediaRefreshPending = false
local _MSUF_BundledMediaRegistrationPending = false
local registeredBars, registeredFonts
local forceStatusbars, forceFonts = false, false

local RegisterBundledFonts

local function IsCombatLocked()
    return (type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown()) and true or false
end

local function RunStatusbarMediaRefresh()
    _MSUF_StatusbarMediaRefreshPending = false

    local updateBars = MSUF.PublicGlobals.MSUF_UpdateAllBarTextures_Immediate or MSUF.PublicGlobals.MSUF_UpdateAllBarTextures
    if type(updateBars) == "function" then
        updateBars()
    else
        local core = MSUF.Castbars.Core
        local updateCastbars = core and (core.UpdateCastbarTextures_Immediate or core.UpdateCastbarTextures)
        if type(updateCastbars) == "function" then updateCastbars() end
    end

    local updateAbsorb = Optional("MSUF_UpdateAbsorbBarTextures")
    if updateAbsorb then updateAbsorb() end
end

local function RunStatusIconMediaRefresh()
    _MSUF_StatusIconMediaRefreshPending = false

    local refreshPacks = Optional("MSUF_RefreshStatusIconPacks")
    if refreshPacks then refreshPacks() end

    local refreshIcons = Optional("MSUF_RequestStatusIconsRefreshForCurrent")
    if refreshIcons then refreshIcons() end

end

local function RunFontMediaRefresh()
    local recoverFonts = Optional("MSUF_RequestFontRecovery")
    if recoverFonts then
        recoverFonts("LSM_FONT_REGISTERED")
        return
    end
    local updateFonts = Optional("MSUF_UpdateAllFonts_Immediate") or Optional("MSUF_UpdateAllFonts")
    if updateFonts then updateFonts() end
end

local function RefreshMediaGroupVisuals(statusbars)
    local gf = (_G.MSUF_NS and _G.MSUF_NS.GF) or (MSUF and MSUF.GF)
    if gf and type(gf.InvalidateConfCache) == "function" then gf.InvalidateConfCache() end
    if gf and type(gf.RefreshVisuals) == "function" then
        gf.RefreshVisuals(nil, not statusbars and gf.DIRTY_VISUAL or nil)
    else
        local refresh = MSUF.Optional(statusbars and "MSUF_GF_RefreshOverlays" or "MSUF_GF_RefreshVisuals")
        if type(refresh) == "function" then refresh() end
    end
end

-- Only registration callbacks collect these names. Compare a whole registration burst with the
-- active profile once, including group, class-power, castbar and scoped font overrides.
local function SelectedMedia()
    local bars, fonts = registeredBars, registeredFonts
    local needsBars, needsFonts = forceStatusbars, forceFonts
    registeredBars, registeredFonts, forceStatusbars, forceFonts = nil, nil, false, false
    local normalizeFont = MSUF.PublicGlobals.MSUF_NormalizeFontKey
    if fonts and normalizeFont then
        local aliases = {}
        for key in pairs(fonts) do aliases[normalizeFont(key)] = true end
        for key in pairs(aliases) do fonts[key] = true end
    end
    local seen = {}
    local function Visit(scope)
        if type(scope) ~= "table" or seen[scope] then return end
        seen[scope] = true
        for field, value in pairs(scope) do
            if (not bars or needsBars) and (not fonts or needsFonts) then return end
            if type(value) == "table" then
                Visit(value)
            elseif type(value) == "string" and type(field) == "string" then
                if bars and bars[value] and field:find("[Tt]exture") then needsBars = true end
                if fonts and not needsFonts and field:find("[Ff]ont") then
                    local name = normalizeFont and normalizeFont(value) or value
                    if fonts[name] or fonts[MSUF_FileAssetPathKey(value)] then needsFonts = true end
                end
            end
        end
    end
    Visit(_G.MSUF_DB)
    return needsBars, needsFonts
end

-- One coalesced flush owns all changed media kinds, and it is the only combat
-- deferral for media: the LibSharedMedia callback stays registered for the whole
-- session and records what changed through the pending flags; while the player
-- is in combat the flush parks behind one PLAYER_REGEN_ENABLED listener and runs
-- once afterwards. Flags are cleared by each owner before it calls consumers.
local mediaRefreshFrame
local mediaRefreshQueued = false
local function FlushMediaRefresh()
    mediaRefreshQueued = false
    if IsCombatLocked() then
        mediaRefreshQueued = true
        if not mediaRefreshFrame then
            mediaRefreshFrame = _G.CreateFrame("Frame")
            mediaRefreshFrame:SetScript("OnEvent", FlushMediaRefresh)
        end
        mediaRefreshFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if mediaRefreshFrame then mediaRefreshFrame:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    -- Bundled media that could not register in combat; it raises its own flags.
    if _MSUF_BundledMediaRegistrationPending then RegisterBundledFonts() end
    local statusbars, fonts = SelectedMedia()
    local icons = _MSUF_StatusIconMediaRefreshPending
    if _MSUF_StatusbarMediaRefreshPending then
        -- A replaced texture can still be cached from a previously selected profile.
        local clear = Optional("MSUF_ClearResolvedStatusbarTextureCache")
        if clear then clear() end
    end
    _MSUF_StatusbarMediaRefreshPending = false
    if statusbars then RunStatusbarMediaRefresh() end
    if icons then RunStatusIconMediaRefresh() end
    if statusbars or icons then RefreshMediaGroupVisuals(statusbars) end
    if fonts then RunFontMediaRefresh() end
end

local function ScheduleMediaRefresh()
    if mediaRefreshQueued then return end
    if IsCombatLocked() then
        FlushMediaRefresh()
        return
    end
    mediaRefreshQueued = true
    if MSUF.PublicGlobals.MSUF_ScheduleOnce then
        MSUF.PublicGlobals.MSUF_ScheduleOnce("LSM_MEDIA_REFRESH", FlushMediaRefresh)
    else
        _G.C_Timer.After(0, FlushMediaRefresh)
    end
end

--- Menu2 lists LibSharedMedia fonts live when a font dropdown opens, so a newly
--- registered font needs no choice-list rebuild here.
local function RefreshFontMedia(key, forceApply, registeredPath)
    if forceApply then
        forceFonts = true
    elseif key then
        registeredFonts = registeredFonts or {}
        registeredFonts[key] = true
        local path = MSUF_FileAssetPathKey(registeredPath)
        if path then registeredFonts[path] = true end
    else
        return
    end
    ScheduleMediaRefresh()
end

local function RefreshStatusbarMedia(key)
    if key then
        registeredBars = registeredBars or {}
        registeredBars[key] = true
    else
        forceStatusbars = true
    end
    _MSUF_StatusbarMediaRefreshPending = true
    ScheduleMediaRefresh()
end

local function RefreshStatusIconMedia()
    _MSUF_StatusIconMediaRefreshPending = true
    ScheduleMediaRefresh()
end

--- Every registration is handled the same way, in or out of combat: the refresh
--- requests below park behind the flush's single combat listener, so media a
--- mod registers mid-combat is applied once, right after combat.
local function OnLSMRegistered(_, mediatype, key)
    if mediatype == "font" then
        -- The registered path is recorded first: registered media is cold-path
        -- metadata and lets the refresh bypass a stale negative file probe. A
        -- font that arrives in combat refreshes unconditionally afterwards.
        RefreshFontMedia(key, IsCombatLocked(), MSUF_GetLSMFontAsset(MSUF.LSM, key))
    elseif mediatype == "statusbar" or mediatype == "background" then
        if mediatype == "statusbar" then RefreshStatusbarMedia(key) end
        -- Only named MSUF packs in these two general-purpose categories feed the icon catalog.
        if type(key) == "string" and (key:match("^MSUF%s+Status") or key:match("^MSUF:StatusIcon:")) then
            RefreshStatusIconMedia()
        end
    elseif mediatype == "msuf_statusicon" then
        RefreshStatusIconMedia()
    end
end

local function EnsureLSMCallbacks()
    local LSM = MSUF.LSM
    if not LSM then return end
    MSUF_SeedLSMFontAssets(LSM)
    ExportPublic("MSUF_LSM_CallbacksRegistered", true)
    LSM.RegisterCallback(LSM_CALLBACK_OWNER, LSM_REGISTERED_EVENT, OnLSMRegistered)
end

--- Shared statusbar texture choices for Menu2 dropdowns.
--- Returns LibSharedMedia entries with a texture path so the native dropdown can
--- render a small statusbar preview for every texture.
local FALLBACK_STATUSBAR_TEXTURES = {
    { key = "MSUF Blizzard Cast", path = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Castbars\\CastFill.tga" },
    { key = "Blizzard",      path = "Interface\\TargetingFrame\\UI-StatusBar" },
    { key = "Solid",         path = "Interface\\Buttons\\WHITE8X8" },
    { key = "MSUF Lucent",   path = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Bars\\MSUF_Lucent_v2.tga" },
    { key = "Flat",          path = "Interface\\Buttons\\WHITE8x8" },
    { key = "RaidHP",        path = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" },
    { key = "RaidPower",     path = "Interface\\RaidFrame\\Raid-Bar-Resource-Fill" },
    { key = "Blizzard Absorb",      path = "Interface\\RaidFrame\\Shield-Fill" },
    { key = "Blizzard Heal Absorb", path = "Interface\\RaidFrame\\Absorb-Fill" },
    { key = "Skills",        path = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar" },
    { key = "Outline",       path = "Interface\\Tooltips\\UI-Tooltip-Background" },
    { key = "TooltipBorder", path = "Interface\\Tooltips\\UI-Tooltip-Border" },
    { key = "DialogBG",      path = "Interface\\DialogFrame\\UI-DialogBox-Background" },
    { key = "Parchment",     path = "Interface\\AchievementFrame\\UI-Achievement-StatsBackground" },
}

local GetStatusbarLSM = GetLSM

local function StatusbarAssetAllowed(texture)
    if type(texture) ~= "string" or texture == "" then return nil end
    local isKnown = MSUF.PublicGlobals.MSUF_IsKnownFileAsset or MSUF_IsKnownFileAsset
    if type(isKnown) == "function" and isKnown(texture) == false then return nil end
    return texture
end

local function FetchStatusbarTexture(lsm, key)
    if type(key) ~= "string" or key == "" then return nil end
    local builtins = MSUF.PublicGlobals.MSUF_BUILTIN_BAR_TEXTURES
    if type(builtins) == "table" then
        local texture = builtins[key]
        texture = StatusbarAssetAllowed(texture)
        if texture then return texture end
    end
    for i = 1, #FALLBACK_STATUSBAR_TEXTURES do
        local item = FALLBACK_STATUSBAR_TEXTURES[i]
        if item.key == key then return StatusbarAssetAllowed(item.path) end
    end
    if key:find("\\", 1, true) or key:find("/", 1, true) then return StatusbarAssetAllowed(key) end
    if lsm and type(lsm.Fetch) == "function" then
        local texture = StatusbarAssetAllowed(lsm:Fetch("statusbar", key, true))
        if texture then return texture end
    end
    return nil
end

local function AddStatusbarItem(out, used, value, text, texture, translate)
    if type(value) ~= "string" or value == "" or used[value] then return end
    used[value] = true
    out[#out + 1] = {
        value = value,
        text = text or value,
        texture = texture,
        texturePreview = texture,
        previewKind = "statusbar",
        texturePath = "texture",
        translate = translate,
    }
end

local function StatusbarNameLess(a, b)
    return tostring(a):lower() < tostring(b):lower()
end

-- LibSharedMedia's own list, sorted in place as other readers have always seen it. It only changes when a texture
-- registers or another addon reorders it, so the sort runs only when the list differs from the order it last left.
local sortedStatusbarNames, statusbarListRevision = {}, 0
local function SortStatusbarNames(names)
    local count = #names
    if count == #sortedStatusbarNames then
        local i = 1
        while i <= count and names[i] == sortedStatusbarNames[i] do i = i + 1 end
        if i > count then return end
    end
    table.sort(names, StatusbarNameLess)
    local copy = {}
    for i = 1, count do copy[i] = names[i] end
    sortedStatusbarNames, statusbarListRevision = copy, statusbarListRevision + 1
end

local function BuildStatusbarItems(followText, lsm, names)
    local out, used = {}, {}
    if followText then
        out[#out + 1] = { value = "", text = followText }
        used[""] = true
    end

    for i = 1, #FALLBACK_STATUSBAR_TEXTURES do
        local item = FALLBACK_STATUSBAR_TEXTURES[i]
        AddStatusbarItem(out, used, item.key, item.key, item.path, false)
    end

    if names then
        local hash
        if type(lsm.HashTable) == "function" then
            local h = lsm:HashTable("statusbar")
            if type(h) == "table" then hash = h end
        end
        for i = 1, #names do
            local name = names[i]
            if type(name) == "string" and name ~= "" then
                local texture = type(hash) == "table" and hash[name] or nil
                texture = texture or FetchStatusbarTexture(lsm, name)
                AddStatusbarItem(out, used, name, name, texture, false)
            end
        end
    end

    return out
end

-- The list is the same until a texture registers (the sort above notices): every dropdown refresh reads it, so it is built once per
-- list and follow text and handed out as it is. Readers do not change it (a reader that rewrites values copies the items).
local builtStatusbarItems = {}
local function StatusBarTextureItems(followText)
    local lsm = GetStatusbarLSM()
    local names = lsm and type(lsm.List) == "function" and lsm:List("statusbar")
    names = type(names) == "table" and names or nil
    if names then SortStatusbarNames(names) end
    local key = followText or false
    local built = builtStatusbarItems[key]
    if built and built.lsm == lsm and built.revision == statusbarListRevision then return built.out end
    local out = BuildStatusbarItems(followText, lsm, names)
    builtStatusbarItems[key] = { out = out, lsm = lsm, revision = statusbarListRevision }
    return out
end
MSUF.UI = MSUF.UI or {}
MSUF.UI.StatusBarTextureItems = StatusBarTextureItems
ExportPublic("MSUF_StatusBarTextureItems", StatusBarTextureItems)

--- Bundled fonts (Media/Fonts)

MSUF.Fonts = MSUF.Fonts or {}
MSUF.Fonts.Bundled = {
    { key = "EXPRESSWAY", name = "Expressway Regular (MSUF)", file = "Expressway Regular.ttf", aliases = { "Expressway (MSUF)" } },
    { key = "EXPRESSWAY_BOLD", name = "Expressway Bold (MSUF)", file = "Expressway Bold.ttf" },
    { key = "EXPRESSWAY_SEMIBOLD", name = "Expressway SemiBold (MSUF)", file = "Expressway SemiBold.ttf" },
    { key = "EXPRESSWAY_EXTRABOLD", name = "Expressway ExtraBold (MSUF)", file = "Expressway ExtraBold.ttf" },
    { key = "EXPRESSWAY_CONDENSED_LIGHT", name = "Expressway Condensed Light (MSUF)", file = "Expressway Condensed Light.otf" },
    { key = "SOUNDSCAPE", name = "Fritz Soundscape", file = "Fritz Soundscape.ttf" },
    { key = "AVANTGARDE_LT_BOOK_REGULAR_CRUZEN", name = "AvantGarde LT Book Regular_Cruzen", file = "AvantGarde LT Book Regular_Cruzen.ttf" },
    { key = "GOTHAM_NARROW_ULTRA_CRUZEN", name = "Gotham Narrow Ultra_Cruzen", file = "Gotham Narrow Ultra_Cruzen.otf" },
    { key = "GILROY_BOLD", name = "Gilroy Bold", file = "Gilroy-Bold.ttf" },
    { key = "GILROY_HEAVY", name = "Gilroy Heavy", file = "Gilroy-Heavy.ttf" },
    { key = "GILROY_LIGHT", name = "Gilroy Light", file = "Gilroy-Light.ttf" },
    { key = "GILROY_MEDIUM", name = "Gilroy Medium", file = "Gilroy-Medium.ttf" },
    { key = "GILROY_REGULAR", name = "Gilroy Regular", file = "Gilroy-Regular.ttf" },
    { key = "ITC_AVANT_GARDE_GOTHIC_BOOK_REGULAR", name = "ITC Avant Garde Gothic Book Regular", file = "ITC Avant Garde Gothic Book Regular.otf" },
}

-- MSUF_LocalMedia is an optional, data-only addon. Only the offline importer
-- can inspect file contents. Never accept paths or executable code from its TOC.
local function RegisterLocalMedia(lsm)
    local pack = "MSUF_LocalMedia"
    if not (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(pack)) then return end
    local metadata = C_AddOns.GetAddOnMetadata
    if not metadata or metadata(pack, "X-MSUF-Media") ~= "1" then return end

    local total = metadata(pack, "X-MSUF-Count")
    if type(total) ~= "string" or not total:match("^[1-9][0-9]?$") then return end
    local count = tonumber(total)
    if count > 32 or metadata(pack, "X-MSUF-" .. (count + 1)) ~= nil then return end
    local entries, seen = {}, {}
    for i = 1, count do
        local row = metadata(pack, "X-MSUF-" .. i)
        if type(row) ~= "string" or #row > 44 then return end
        local kind, mask, name = row:match("^([a-z]+):([0-9]+):([A-Za-z0-9][A-Za-z0-9 _%-]*)$")
        if not name or #name > 32 or name:sub(-1) == " " or seen[name:lower()] then return end
        local font = kind == "ttf" or kind == "otf"
        if font then
            if #mask ~= 3 or tonumber(mask) < 128 or tonumber(mask) > 143 then return end
        elseif (kind ~= "texture" and kind ~= "border") or mask ~= "0" then
            return
        end
        seen[name:lower()] = true
        entries[i] = {
            key = "MSUF Local - " .. name,
            path = "Interface\\AddOns\\" .. pack .. "\\" .. kind .. "-" .. name .. "." .. (font and kind or "tga"),
            kind = kind,
            mask = font and tonumber(mask),
        }
    end
    for _, entry in ipairs(entries) do
        if entry.mask then
            lsm:Register("font", entry.key, entry.path, entry.mask)
        elseif entry.kind == "border" then
            lsm:Register("border", entry.key, entry.path)
        else
            lsm:Register("statusbar", entry.key, entry.path)
            lsm:Register("background", entry.key, entry.path)
        end
    end
end

RegisterBundledFonts = function()
    if MSUF.PublicGlobals.MSUF_BUNDLED_FONTS_REGISTERED == true then return end

    if IsCombatLocked() then
        _MSUF_BundledMediaRegistrationPending = true
        ExportPublic("MSUF_BUNDLED_MEDIA_REGISTRATION_DEFERRED", true)
        -- Parks the media flush behind PLAYER_REGEN_ENABLED; it registers the bundle.
        ScheduleMediaRefresh()
        return
    end

    local LSM = MSUF.LSM
    if not LSM or type(LSM.Register) ~= "function" then return end
    local wasDeferred = _MSUF_BundledMediaRegistrationPending == true
        or MSUF.PublicGlobals.MSUF_BUNDLED_MEDIA_REGISTRATION_DEFERRED == true
    _MSUF_BundledMediaRegistrationPending = false
    ExportPublic("MSUF_BUNDLED_MEDIA_REGISTRATION_DEFERRED", nil)

    local base = "Interface/AddOns/" .. tostring(addonName) .. "/Media/Fonts/"
    for _, info in ipairs(MSUF.Fonts.Bundled) do
        local path = base .. info.file
        LSM:Register("font", info.key, path)
        LSM:Register("font", info.name, path)
        if type(info.aliases) == "table" then
            for i = 1, #info.aliases do
                LSM:Register("font", info.aliases[i], path)
            end
        end
    end

    --- Bundled bar/castbar textures (Media/Bars).
    --- Registered here to be load-order-safe.
    local baseBars = "Interface/AddOns/" .. tostring(addonName) .. "/Media/Bars/"
    local function Reg(name, file)
        LSM:Register("statusbar", name, baseBars .. file)
    end

    Reg("MSUF Charcoal",   "Charcoal.tga")
    Reg("MSUF Lucent",     "MSUF_Lucent_v2.tga")
    Reg("MSUF Minimalist", "Minimalist.tga")
    Reg("MSUF Slickrock",  "Slickrock.tga")
    Reg("MSUF Smooth",     "MSUF_Smooth.tga")
    Reg("MSUF Smooth v2",  "Smoothv2.tga")
    Reg("MSUF Smoother",   "smoother.tga")
    Reg("MSUF Arcane Pulse",   "MSUF_ArcanePulse.tga")
    Reg("MSUF Aurora Silk",    "MSUF_AuroraSilk.tga")
    Reg("MSUF Deep Current",   "MSUF_DeepCurrent.tga")
    Reg("MSUF Dragon Scale",   "MSUF_DragonScale.tga")
    Reg("MSUF Ember Weave",    "MSUF_EmberWeave.tga")
    Reg("MSUF Forged Steel",   "MSUF_ForgedSteel.tga")
    Reg("MSUF Frosted Quartz", "MSUF_FrostedQuartz.tga")
    Reg("MSUF Lunar Mist",     "MSUF_LunarMist.tga")
    Reg("MSUF Obsidian Glass", "MSUF_ObsidianGlass.tga")
    Reg("MSUF Runic Circuit",  "MSUF_RunicCircuit.tga")
    --- Bar art contributed by Aur0r4 (bundled with permission).
    Reg("MSUF Dreamy",            "MSUF_Dreamy.tga")
    Reg("MSUF Dreamy Soft",       "MSUF_DreamySoft.tga")
    Reg("MSUF Dreamy Ultra Soft", "MSUF_DreamyUltraSoft.tga")
    Reg("MSUF Foggy",             "MSUF_Foggy.tga")
    Reg("MSUF Glass",             "MSUF_Glass.tga")
    Reg("MSUF Mirrored Glass",    "MSUF_MirroredGlass.tga")
    Reg("Better Blizzard", "BetterBlizzard.blp")

    RegisterLocalMedia(LSM)
    ExportPublic("MSUF_BUNDLED_FONTS_REGISTERED", true)
    if wasDeferred then
        RefreshFontMedia(nil, true)
        RefreshStatusbarMedia()
    end
end

ExportPublic("MSUF_RegisterBundledMediaWithLSM", RegisterBundledFonts)

--- Initial attempt (works when libs are already available)
if TryInitLSM() then
    RegisterBundledFonts()
    EnsureLSMCallbacks()
else
    --- Load-order-safe fallback: retry when other addons load / on login.
    local f = CreateFrame("Frame")
    f:RegisterEvent("ADDON_LOADED")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function()
        if TryInitLSM() then
            RegisterBundledFonts()
            EnsureLSMCallbacks()
            f:UnregisterEvent("ADDON_LOADED")
            f:UnregisterEvent("PLAYER_LOGIN")
            f:SetScript("OnEvent", nil)
        end
    end)
end

--- LoD module helpers (GamePlay/etc.; castbars now load with core)

--- Export the core namespace for optional modules/sub-addons.

--- Safe helper to load a LoD sub-addon at runtime.
--- Returns true if the addon is loaded after the call.
local function MSUF_EnsureAddonLoaded(addonName)
    if type(addonName) ~= "string" or addonName == "" then
        return false
    end

    local function IsLoaded()
        if _G.C_AddOns and type(_G.C_AddOns.IsAddOnLoaded) == "function" then
            return _G.C_AddOns.IsAddOnLoaded(addonName)
        end
        if type(_G.IsAddOnLoaded) == "function" then
            return _G.IsAddOnLoaded(addonName)
        end
        return false
    end

    if IsLoaded() then
        return true
    end

    local loader
    if _G.C_AddOns and type(_G.C_AddOns.LoadAddOn) == "function" then
        loader = _G.C_AddOns.LoadAddOn
    elseif type(_G.LoadAddOn) == "function" then
        loader = _G.LoadAddOn
    end

    if type(loader) ~= "function" then
        return false
    end

    loader(addonName)
    return IsLoaded()
end

ExportPublic("MSUF_EnsureAddonLoaded", MSUF_EnsureAddonLoaded)

--- Compatibility hook retained for older callers. The current scale owner in
--- Runtime/MSUF_UIScaleRuntime.lua is itself combat-safe and creates a PLAYER_REGEN_ENABLED
--- watcher only while an apply is pending, so a second permanent gate/frame is
--- unnecessary.
local function MSUF_InstallGlobalScaleGate()
    return Optional("MSUF_SetGlobalUiScale") ~= nil
end

ExportPublic("MSUF_InstallGlobalScaleGate", MSUF_InstallGlobalScaleGate)

-- Font flags have one owner for unit/group compilation, runtime and Options.
local function MSUF_ComposeFontFlags(outline, monochrome, slug)
    local flags = ""
    outline = tostring(outline or "OUTLINE"):upper()
    if slug == true then
        return (outline == "NONE" or outline == "") and "SLUG" or "OUTLINE,SLUG"
    end
    if outline == "THICKOUTLINE" then
        flags = "THICKOUTLINE"
    elseif outline ~= "NONE" and outline ~= "" then
        flags = "OUTLINE"
    end
    if monochrome == true then
        flags = flags ~= "" and (flags .. ",MONOCHROME") or "MONOCHROME"
    end
    return flags
end
ExportPublic("MSUF_ComposeFontFlags", MSUF_ComposeFontFlags)

ExportPublic("MSUF_GetSharedMedia", GetLSM)
