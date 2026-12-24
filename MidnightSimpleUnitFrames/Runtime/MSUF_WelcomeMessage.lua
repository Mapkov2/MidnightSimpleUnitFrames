--- Login greeting in the addon's own brand colors, without loading Options.
---
--- Gated by Global > Misc "Show welcome message" (general.showWelcomeMessage,
--- default on). This is the only startup chat notice owned by MSUF.
---
--- Cost profile: one PLAYER_LOGIN handler that drops both its event and its
--- script after the first dispatch, one 2s timer, three chat lines. Nothing
--- polls, nothing survives login, and no protected or layout write is involved.

local addonName, MSUF = ...

local type, format = type, string.format

local ExportPublic = MSUF.ExportPublic

--- Brand colors: the two title colors from the TOC plus the Menu2 theme's
--- `muted` ramp, so the login line reads as MSUF instead of a generic print.
local BRAND = "|cff38c7f0"
local BRAND_SOFT = "|cffcce0ff"
local MUTED = "|cffa8b4c7"
local ACCENT = "|cffffd700"
local STOP = "|r"

local Tr = MSUF.Translate

MSUF.WebsiteURL = "https://msuf.dev"

--- One shared accessor, MSUF.GetAddonVersion from Game/Shared/Initialize.lua:
--- the version is resolved once from the TOC this client loaded, so no consumer
--- asks a TOC again.
local function AddonVersion()
    local getVersion = MSUF.GetAddonVersion
    local version = getVersion()
    if type(version) == "string" and version ~= "" then return version end
    return nil
end

local function WriteWelcome(write, chat, moveHint)
    local line = BRAND .. "Midnight" .. STOP .. " " .. BRAND_SOFT .. "Simple Unit Frames" .. STOP
    local version = AddonVersion()
    if version then
        line = line .. " " .. MUTED .. "v" .. version .. STOP
    end
    write(chat, line)
    local patch = MSUF.Client.GameVersion
    local website = BRAND .. format(Tr("Check out the website %s"), ACCENT .. MSUF.WebsiteURL) .. STOP
    if patch then
        website = BRAND_SOFT .. format(Tr("Welcome to Patch %s"), patch) .. STOP .. " - " .. website
    end
    write(chat, website)
    --- `/msuf` closes its own color and reopens the muted one, so the rest of the
    --- hint keeps a single color regardless of how the client nests |r.
    local slash = ACCENT .. "/msuf" .. STOP .. MUTED
    local hint = moveHint and Tr("Open /msuf and choose Move & resize to position your frames."):gsub("/msuf", slash)
        or format(Tr("Type %s to open the menu."), slash)
    write(chat, MUTED .. hint .. STOP)
end

local function PrintLine(_, text)
    print(text)
end

local function WelcomeEnabled()
    local db = MSUF_DB
    local general = type(db) == "table" and db.general
    if type(general) ~= "table" then return true end
    return general.showWelcomeMessage ~= false
end

local function ShowWelcomeMessage(force)
    local moveHint = MSUF.FirstLoad6.TakeMoveHint()
    if force ~= true and not WelcomeEnabled() then return false end

    local chat = DEFAULT_CHAT_FRAME
    if chat and type(chat.AddMessage) == "function" then
        WriteWelcome(chat.AddMessage, chat, moveHint)
    elseif type(print) == "function" then
        WriteWelcome(PrintLine, nil, moveHint)
    end
    return true
end

if type(CreateFrame) == "function" then
    local welcomeFrame = CreateFrame("Frame")
    welcomeFrame:RegisterEvent("PLAYER_LOGIN")
    welcomeFrame:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_LOGIN")
        self:SetScript("OnEvent", nil)
        --- Delayed so the greeting lands after Blizzard's own login spam, and
        --- late enough for SavedVariables to have seeded the toggle.
        if C_Timer and C_Timer.After then
            C_Timer.After(2, ShowWelcomeMessage)
        else
            ShowWelcomeMessage()
        end
    end)
end

--- Debug: /run MSUF_ShowWelcomeMessage() replays it even with the toggle off.
ExportPublic("MSUF_ShowWelcomeMessage", function(force)
    return ShowWelcomeMessage(force ~= false)
end)
