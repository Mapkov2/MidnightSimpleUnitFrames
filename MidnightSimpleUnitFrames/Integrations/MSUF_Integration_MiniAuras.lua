local addonName, MSUF = ...

-- Foreign symbols this file depends on (MiniAuras / MiniCC; undocumented
-- provider API):
--   MiniAurasApi.v1 or MiniCCApi.v1: table whose RegisterFrameProvider(api,
--     provider) accepts MSUF's party/raid frame provider. When neither exists
--     at load, a watcher frame retries on ADDON_LOADED "MiniAuras"/"MiniCC"
--     until PLAYER_LOGIN when the API is absent. A throwing API retains the
--     filtered ADDON_LOADED watcher until registration succeeds.
--   The refresh callback MiniAuras hands to provider.RegisterRefreshFrames:
--     quarantined after a failure until MiniAuras registers another callback.

local GF = MSUF.GF
if not (GF and type(GF.ForEachFrame) == "function"
    and type(GF.RegisterFrameRegistryObserver) == "function") then return end
local PROVIDER_NAME = "MidnightSimpleUnitFrames"
local OBSERVER_OWNER = addonName or PROVIDER_NAME
local providerFrames = {}
local refreshFrames
-- MiniAuras's callback runs inside every group frame track and rebind (GF registry observer). The mark is set
-- before the call: one that raised cuts that one rebind and no later one, until MiniAuras registers again.
local refreshFailed = false
local observerRegistered = false
local registered = false
local loadWatcher

local IsGroupUnit = MSUF.Require("MSUF_IsGroupUnitToken", "Integrations/MSUF_Integration_MiniAuras.lua")

local function CollectFrame(frame, unit)
    if frame and frame._msufGFIsPreviewFrame ~= true and IsGroupUnit(unit) then
        providerFrames[#providerFrames + 1] = frame
    end
end

local function GetFrames()
    for i = #providerFrames, 1, -1 do providerFrames[i] = nil end
    GF.ForEachFrame(CollectFrame, true)
    return providerFrames
end

local function RequestRefresh()
    if not refreshFrames or refreshFailed then return end
    refreshFailed = true
    refreshFrames()
    refreshFailed = false
end

local function RegisterRefreshFrames(callback)
    refreshFrames = type(callback) == "function" and callback or nil
    refreshFailed = false
    if not observerRegistered then
        observerRegistered = GF.RegisterFrameRegistryObserver(OBSERVER_OWNER, RequestRefresh) == true
    end
    RequestRefresh()
end

local provider = {
    Name = PROVIDER_NAME,
    GetFrames = GetFrames,
    RegisterRefreshFrames = RegisterRefreshFrames,
}

local function StopLoadWatcher()
    if not loadWatcher then return end
    loadWatcher:UnregisterEvent("ADDON_LOADED")
    loadWatcher:UnregisterEvent("PLAYER_LOGIN")
    loadWatcher:SetScript("OnEvent", nil)
    loadWatcher = nil
end

local function TryRegister()
    if registered then return true end
    local apiRoot = MiniAurasApi or MiniCCApi
    local api = type(apiRoot) == "table" and apiRoot.v1
    if type(api) ~= "table" or type(api.RegisterFrameProvider) ~= "function" then return false end
    api.RegisterFrameProvider(api, provider)
    registered = true
    StopLoadWatcher()
    return true
end

-- The watcher comes first: a raise in the first try ends this file and leaves it waiting.
if type(CreateFrame) == "function" then
    loadWatcher = CreateFrame("Frame")
    loadWatcher:RegisterEvent("ADDON_LOADED")
    loadWatcher:RegisterEvent("PLAYER_LOGIN")
    loadWatcher:SetScript("OnEvent", function(_, event, loadedAddon)
        if event == "PLAYER_LOGIN" then
            -- Dropped first, so a raising API keeps only the ADDON_LOADED retry.
            loadWatcher:UnregisterEvent("PLAYER_LOGIN")
            if not TryRegister() then StopLoadWatcher() end
        elseif loadedAddon == "MiniAuras" or loadedAddon == "MiniCC" then
            TryRegister()
        end
    end)
end
TryRegister()
