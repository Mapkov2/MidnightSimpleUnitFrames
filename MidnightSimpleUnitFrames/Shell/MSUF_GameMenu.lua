--- Shell/MSUF_GameMenu.lua
--- Adds a lightweight MSUF entry to Blizzard's Escape/Game Menu.

local addonName, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/MSUF_GameMenu.lua")

local _G = _G
local CreateFrame = CreateFrame
local C_Timer = C_Timer
local InCombatLockdown = InCombatLockdown

local ExportPublic = MSUF.ExportPublic
local UI = MSUF.UI
local function Space(role, fallback)
    return UI and UI.Space and UI.Space(role, fallback) or fallback
end

local BUTTON_NAME = "MSUF_GameMenuButton"
local BUTTON_LABEL = "Open MSUF"
local ICON_PATH = "Interface\\AddOns\\" .. tostring(addonName or "MidnightSimpleUnitFrames") .. "\\Media\\MSUF_MinimapIcon.tga"
local ICON_SIZE = 20
local ICON_GAP = Space("sm", 8)
local BODY_OFFSET_Y = Space("md", 12)
local EXIT_OFFSET_Y = -Space("xxl", 32) + Space("xs", 4)
local HEIGHT_PADDING = Space("md", 12)
local ELLESMERE_BUTTON_KEEP = { "MSUFGameMenuIcon" }

local exitLabels = {}
local runtimeEnabled = false
local positionGeneration = 0
local initFrame
local pendingGameMenu
local HookGameMenu
local ellesmereSkin
local menuButton, hookedGameMenu, queuedGeneration
local menuLayout = {}
local buttonOffsets = setmetatable({}, { __mode = "k" })

local function ApplyEllesmereSkin(button)
    if not (ellesmereSkin and button) then return end
    ellesmereSkin.Button(button, ELLESMERE_BUTTON_KEEP)
    ellesmereSkin.Font(button:GetFontString())
    ellesmereSkin.WhiteButtonLabel(button)
end

local function AddExitLabel(text)
    if type(text) == "string" and text ~= "" then
        exitLabels[text] = true
    end
end

local function RefreshExitLabels()
    AddExitLabel(LOGOUT)
    AddExitLabel(LOG_OUT)
    AddExitLabel(EXIT_GAME)
    AddExitLabel(RETURN_TO_GAME)
end

local function IsExitButtonText(text)
    RefreshExitLabels()
    return type(text) == "string" and exitLabels[text] == true
end

local function IsMacroButtonText(text)
    return type(text) == "string" and type(MACROS) == "string" and text == MACROS
end

local function GetGeneralDB()
    local db = MSUF_DB
    if type(db) ~= "table" then return nil end
    if type(db.general) ~= "table" then
        db.general = {}
    end
    return db.general
end

local function IsGameMenuButtonEnabled()
    local g = GetGeneralDB()
    return not g or g.showGameMenuButton ~= false
end

local function SetButtonLabel(button, styleSource)
    if not button then return end

    button:SetText(MSUF.Translate(BUTTON_LABEL))

    local width = button.GetWidth and button:GetWidth()
    local fontString = button.GetFontString and button:GetFontString()
    local sourceFontString = styleSource and styleSource.GetFontString and styleSource:GetFontString()
    if fontString and sourceFontString then
        fontString:SetFont(sourceFontString:GetFont())
    end
    if fontString and type(fontString.SetShadowOffset) == "function" then
        fontString:SetShadowOffset(1, -1)
    end
    if fontString and type(fontString.SetShadowColor) == "function" then
        fontString:SetShadowColor(0, 0, 0, 0.75)
    end

    local textWidth = 32
    if fontString and type(fontString.GetStringWidth) == "function" then
        textWidth = fontString:GetStringWidth()
    end
    local groupOffset = (ICON_SIZE + ICON_GAP) * 0.5

    if fontString and type(fontString.ClearAllPoints) == "function" and type(fontString.SetPoint) == "function" then
        fontString:ClearAllPoints()
        fontString:SetPoint("CENTER", button, "CENTER", groupOffset, 0)
    end

    if not button.MSUFGameMenuIcon and type(button.CreateTexture) == "function" then
        local icon = PixelLayoutRegion(button:CreateTexture(nil, "ARTWORK", nil, 1))
        icon:SetTexture(ICON_PATH)
        icon:SetSize(ICON_SIZE, ICON_SIZE)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        button.MSUFGameMenuIcon = icon
    end

    local icon = button.MSUFGameMenuIcon
    if icon and fontString and type(icon.ClearAllPoints) == "function" and type(icon.SetPoint) == "function" then
        icon:ClearAllPoints()
        icon:SetPoint("RIGHT", fontString, "LEFT", -ICON_GAP, 0)
        icon:Show()
    end

    if not width or width <= 0 or not fontString or type(fontString.GetStringWidth) ~= "function" then
        return
    end

    local totalWidth = textWidth + ICON_SIZE + ICON_GAP
    if totalWidth > width - 8 and icon then
        icon:Hide()
        fontString:ClearAllPoints()
        fontString:SetPoint("CENTER", button, "CENTER", 0, 0)
    end
end

-- WoW Forever's Gamepad UI routes HideUIPanel into Blizzard's frame controls
-- manager; called from this click it would leave MSUF's taint in the gamepad
-- input state (blocked spellbook casts and interact targets). There the game
-- menu stays open over the MSUF window, and B closes it the Blizzard way.
-- MSUF.PadNavigation exists only on WoW Forever (Game/Forever/PadNavigation.lua).
local function ForeverGamepadUI()
    local navigation = MSUF.PadNavigation
    return navigation ~= nil and navigation.IsGamepadUI()
end

local function OpenMSUFOptions()
    local gameMenu = GameMenuFrame
    if gameMenu and not ForeverGamepadUI() then
        if type(HideUIPanel) == "function" then
            HideUIPanel(gameMenu)
        else
            gameMenu:Hide()
        end
    end

    if type(MSUF.Optional("MSUF_OpenStandaloneOptionsWindow")) == "function" then
        MSUF.OpenOptionsFromLauncher()
        return
    end
    -- Kernel/MSUF_OptionsLoader.lua forwards this entry point until the menu loads.
    MSUF.Require("MSUF_ShowStandaloneOptionsWindow", "Shell/MSUF_GameMenu.lua")()
end

local function EnsureButton()
    local gameMenu = GameMenuFrame
    if not gameMenu or not CreateFrame then return nil end

    local button = menuButton or MSUF.Optional(BUTTON_NAME)
    if button then
        menuButton = button
        return button
    end

    local getTemplateInfo = C_XMLUtil and C_XMLUtil.GetTemplateInfo
    local buttonTemplate = gameMenu.buttonTemplate
    if not (getTemplateInfo and buttonTemplate and getTemplateInfo(buttonTemplate)) then
        buttonTemplate = "UIPanelButtonTemplate"
    end
    button = PixelLayoutRegion(CreateFrame("Button", BUTTON_NAME, gameMenu, buttonTemplate))
    if not button then return nil end

    SetButtonLabel(button)
    button:SetScript("OnClick", OpenMSUFOptions)
    button:Hide()

    menuButton = button
    return button
end

local ellesmere = EllesmereUI
if ellesmere and type(ellesmere.RegisterSkin) == "function" then
    ellesmere.RegisterSkin(tostring(addonName or "MidnightSimpleUnitFrames"), function(skin)
        ellesmereSkin = skin
        ApplyEllesmereSkin(MSUF.Optional(BUTTON_NAME))
    end)
end

--- Re-anchors a game menu button at a point snapshot, moved extraY.
local function PlaceButtonAtSnapshot(button, snapshot, extraY)
    button:ClearAllPoints()
    button:SetPoint(snapshot.point, snapshot.relativeTo, snapshot.relativePoint,
        snapshot.offsetX, snapshot.offsetY + extraY)
end

local function GetPointSnapshot(button)
    local point, relativeTo, relativePoint, offsetX, offsetY = button:GetPoint(1)
    if not point then return nil end
    return {
        point = point,
        relativeTo = relativeTo,
        relativePoint = relativePoint,
        offsetX = offsetX or 0,
        offsetY = offsetY or 0,
    }
end

local function IsSamePointWithOffset(current, original, offsetY)
    if not current or not original then return false end
    if current.point ~= original.point then return false end
    if current.relativeTo ~= original.relativeTo then return false end
    if current.relativePoint ~= original.relativePoint then return false end
    if math.abs((current.offsetX or 0) - (original.offsetX or 0)) > 0.01 then return false end
    return math.abs((current.offsetY or 0) - ((original.offsetY or 0) + offsetY)) <= 0.01
end

local function ApplyButtonOffset(button, offsetY)
    local current = GetPointSnapshot(button)
    if not current then return false end

    local state = buttonOffsets[button]
    local original = state and state.point
    local lastOffset = state and state.offsetY or 0
    if not IsSamePointWithOffset(current, original, lastOffset) then
        original = current
        state = { point = original }
        buttonOffsets[button] = state
    end

    state.offsetY = offsetY
    PlaceButtonAtSnapshot(button, original, offsetY)
    return true
end

local function ForEachGameMenuButton(callback)
    local gameMenu = GameMenuFrame
    if not gameMenu then return false end

    local pool = gameMenu.buttonPool
    if pool and type(pool.EnumerateActive) == "function" then
        for button in pool:EnumerateActive() do
            if button and button ~= menuButton and type(button.GetText) == "function" then
                callback(button)
            end
        end
        return true
    end

    local customButton = menuButton
    local children = { gameMenu:GetChildren() }
    for i = 1, #children do
        local child = children[i]
        if child and child ~= customButton and type(child.GetText) == "function" then
            callback(child)
        end
    end
    return true
end

local function GetBaseGameMenuHeight(gameMenu)
    local height = gameMenu:GetHeight() or 0
    local adjustedHeight = menuLayout.adjustedHeight
    local addedHeight = menuLayout.addedHeight or 0
    if adjustedHeight and math.abs(height - adjustedHeight) <= 0.01 then
        return height - addedHeight
    end
    return height
end

local function RestoreButtonOffset(button)
    local state = button and buttonOffsets[button]
    local original = state and state.point
    if not original then return false end

    local current = GetPointSnapshot(button)
    local lastOffset = state.offsetY or 0
    if current and IsSamePointWithOffset(current, original, lastOffset) then
        PlaceButtonAtSnapshot(button, original, 0)
    end

    buttonOffsets[button] = nil
    return true
end

-- No MSUF write reaches the Blizzard menu during combat lockdown, protected
-- (a secure child such as ConsolePort's trigger) or not: checked live, also
-- for callbacks queued before combat, and replayed once afterwards.
local function DeferLockedGameMenuLayout(gameMenu)
    if not InCombatLockdown() then
        if pendingGameMenu then
            pendingGameMenu = nil
            initFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
        end
        return false
    end

    if not pendingGameMenu then initFrame:RegisterEvent("PLAYER_REGEN_ENABLED") end
    pendingGameMenu = gameMenu
    local button = menuButton
    if button and not button:IsProtected() then button:Hide() end
    return true
end

local function RestoreGameMenuLayout()
    local gameMenu = GameMenuFrame
    if not gameMenu or DeferLockedGameMenuLayout(gameMenu) then return end

    local baseHeight = GetBaseGameMenuHeight(gameMenu)
    ForEachGameMenuButton(RestoreButtonOffset)

    local button = menuButton
    if button then
        button:Hide()
    end

    if menuLayout.adjustedHeight then
        gameMenu:SetHeight(baseHeight)
        menuLayout.adjustedHeight = nil
        menuLayout.addedHeight = nil
    end
end

local function PositionGameMenuButton()
    local gameMenu = GameMenuFrame
    if not gameMenu or DeferLockedGameMenuLayout(gameMenu) then return end

    if not IsGameMenuButtonEnabled() then
        RestoreGameMenuLayout()
        return
    end

    local button = EnsureButton()
    if not button then return end

    local baseHeight = GetBaseGameMenuHeight(gameMenu)
    local anchorButton
    local macroButton

    ForEachGameMenuButton(function(menuButton)
        local text = menuButton:GetText()
        if type(text) ~= "string" or text == "" then return end

        if IsExitButtonText(text) then
            ApplyButtonOffset(menuButton, EXIT_OFFSET_Y)
        else
            if IsMacroButtonText(text) then
                macroButton = menuButton
            end
            anchorButton = menuButton
            ApplyButtonOffset(menuButton, BODY_OFFSET_Y)
        end
    end)

    anchorButton = macroButton or anchorButton
    if not anchorButton then
        button:Hide()
        if menuLayout.adjustedHeight then
            gameMenu:SetHeight(baseHeight)
            menuLayout.adjustedHeight = nil
            menuLayout.addedHeight = nil
        end
        return
    end

    local anchorWidth, anchorHeight = anchorButton:GetSize()
    local skinInset = ellesmereSkin and 2 or 0
    button:SetSize(math.max(1, anchorWidth - skinInset * 2), math.max(1, anchorHeight - skinInset * 2))

    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", anchorButton, "BOTTOMLEFT", skinInset, -skinInset)
    button:SetPoint("TOPRIGHT", anchorButton, "BOTTOMRIGHT", -skinInset, -skinInset)
    SetButtonLabel(button, anchorButton)
    ApplyEllesmereSkin(button)
    button:Show()

    local addedHeight = anchorHeight + HEIGHT_PADDING
    local adjustedHeight = baseHeight + addedHeight
    menuLayout.addedHeight = addedHeight
    menuLayout.adjustedHeight = adjustedHeight
    gameMenu:SetHeight(adjustedHeight)
end

local function QueuePositionGameMenuButton()
    if not runtimeEnabled or queuedGeneration == positionGeneration then return end
    local generation = positionGeneration
    if C_Timer and type(C_Timer.After) == "function" then
        queuedGeneration = generation
        C_Timer.After(0, function()
            if queuedGeneration == generation then queuedGeneration = nil end
            if runtimeEnabled and generation == positionGeneration then PositionGameMenuButton() end
        end)
    else
        PositionGameMenuButton()
    end
end

local function RefreshGameMenuButton()
    runtimeEnabled = IsGameMenuButtonEnabled()
    positionGeneration = positionGeneration + 1
    if runtimeEnabled then
        if not HookGameMenu() and initFrame then initFrame:RegisterEvent("ADDON_LOADED") end
        -- A closed menu is laid out when it opens.
        if GameMenuFrame and GameMenuFrame:IsShown() then QueuePositionGameMenuButton() end
    else
        if initFrame then
            initFrame:UnregisterEvent("PLAYER_LOGIN")
            initFrame:UnregisterEvent("ADDON_LOADED")
        end
        RestoreGameMenuLayout()
    end
end

local function SetGameMenuButtonEnabled(enabled)
    local g = GetGeneralDB()
    if g then g.showGameMenuButton = enabled and true or false end
    RefreshGameMenuButton()
end

HookGameMenu = function()
    if not runtimeEnabled then return false end
    local gameMenu = GameMenuFrame
    if not gameMenu then return false end
    if hookedGameMenu == gameMenu then return true end

    if not DeferLockedGameMenuLayout(gameMenu) then EnsureButton() end
    gameMenu:HookScript("OnShow", function()
        if runtimeEnabled then QueuePositionGameMenuButton() end
    end)
    --- InitButtons re-pools the buttons (each show, store/trial events); the
    --- native Layout re-anchors them on a later OnUpdate: re-queue after it.
    if gameMenu.Layout then
        hooksecurefunc(gameMenu, "Layout", QueuePositionGameMenuButton)
    elseif gameMenu.InitButtons then
        hooksecurefunc(gameMenu, "InitButtons", QueuePositionGameMenuButton)
    end
    hookedGameMenu = gameMenu
    return true
end

initFrame = CreateFrame("Frame")
--- No profile read while this file loads: the client loads the SavedVariables
--- after every file ran, so that read always answered "on". The hook waits for
--- GameMenuFrame, every show reads the saved setting (PositionGameMenuButton),
--- and the menu toggle and a profile change set the runtime state.
runtimeEnabled = true
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:RegisterEvent("ADDON_LOADED")
initFrame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        local gameMenu = pendingGameMenu
        pendingGameMenu = nil
        self:UnregisterEvent(event)
        if gameMenu then
            -- This replay is the one combat-end layout: drop a pass queued
            -- during combat that has not run yet.
            positionGeneration = positionGeneration + 1
            if runtimeEnabled and IsGameMenuButtonEnabled() then
                if gameMenu:IsShown() then PositionGameMenuButton() end
            else
                RestoreGameMenuLayout()
            end
        end
        return
    end
    if HookGameMenu() then
        self:UnregisterEvent("PLAYER_LOGIN")
        self:UnregisterEvent("ADDON_LOADED")
    end
end)

MSUF.GameMenu = { RefreshProfileBinding = RefreshGameMenuButton }
ExportPublic("MSUF_PositionGameMenuButton", PositionGameMenuButton)
ExportPublic("MSUF_SetGameMenuButtonEnabled", SetGameMenuButtonEnabled)
