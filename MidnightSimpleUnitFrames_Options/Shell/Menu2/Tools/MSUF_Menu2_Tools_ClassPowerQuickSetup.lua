-- The Class Resources quick setup: the first-run offer, the Quick Setup button's confirmation, the one-click setup and its Undo.
local _, MSUF = ...
local M = MSUF.MSUF2
local FILE = "Shell/Menu2/Tools/MSUF_Menu2_Tools_ClassPowerQuickSetup.lua"
local ExportPublic = MSUF.ExportPublic
M.RequireGlobals(FILE, {
    "MSUF_GetEffectiveCooldownFrame",
    "MSUF_IsCooldownAnchorSupported",
})
local Core = {
    GetEffectiveCooldownFrame = MSUF.Require("MSUF_GetEffectiveCooldownFrame", FILE),
    GetUsableCooldownAnchorSize = MSUF.Require("MSUF_GetUsableCooldownAnchorSize", FILE),
}
local C_Timer = M.MenuTimer or C_Timer
local AP = M.AdvancedPage or {}
local Parts = M.ClassPowerPageParts

local floor = math.floor
local Bars, DeepCopyTable = Parts.Bars, AP.DeepCopyTable
local ApplyClassPower, QuickRefreshAll = Parts.ApplyClassPower, Parts.QuickRefreshAll
local QUICK_SETUP_FLAG = "quickSetupClassBarOffered"
local QUICK_RESULT, QUICK_OFFER = "MSUF2_CLASSPOWER_QUICK_RESULT", "MSUF2_CLASSPOWER_QUICK_OFFER"
local QUICK_CONFIRM = "MSUF2_CLASSPOWER_QUICK_CONFIRM"
local QUICK_CP_HEIGHT = 4
local QUICK_DPB_HEIGHT = 6
local QUICK_DPB_GAP = 4
local QUICK_CDM_GAP = 4
local QUICK_FALLBACK_Y_FRAC = 0.60
local QUICK_KEYS = {
    bars = M.WordList("showClassPower classPowerShape classPowerShapeAlign classPowerShowText classPowerTextMode classPowerAnchorToCooldown "
        .. "classPowerCooldownTopAnchor classPowerWidthMode showEleMaelstrom showEbonMight showChargedComboPoints runeShowTime runeShowTimeText "
        .. "classPowerOffsetX classPowerOffsetY classPowerOutline detachedPowerBarWidthMode smoothPowerBar chunkedPowerBar realtimePowerText "
        .. "classPowerSmoothFill altManaSmoothFill"),
    player = M.WordList("showPowerBar powerBarDetached detachedPowerBarShape detachedPowerOrbSize detachedPowerBarWidth detachedPowerBarHeight "
        .. "detachedPowerBarOriginX detachedPowerBarOriginY "
        .. "detachedPowerBarOffsetX detachedPowerBarOffsetY detachedPowerBarAnchorMode detachedPowerBarFrameLevelOffset detachedPowerBarTextOnBar "
        .. "detachedPowerBarSyncClassPower detachedPowerBarAnchorToClassPower powerSmoothFill powerChunkedFill"),
}
M.ClassPowerWorkspace.QuickWriteKeys = QUICK_KEYS
local quickSetupUndoSnapshot
local quickSetupFirstRunChecked = false
local function QuickTr(text) return (M.Tr and M.Tr(text)) or text end
local function QuickSnapshot()
    local db = M.EnsureDB()
    local snapshot = { profile = MSUF.ProfileRuntime.Identity() }
    for scope, keys in pairs(QUICK_KEYS) do
        local source, values = db[scope] or {}, {}
        for i = 1, #keys do values[keys[i]] = DeepCopyTable(source[keys[i]]) end
        snapshot[scope] = values
    end
    return snapshot
end
local function QuickRestore(snapshot)
    if type(snapshot) ~= "table" then return end
    local db = M.EnsureDB()
    for scope, keys in pairs(QUICK_KEYS) do
        db[scope] = db[scope] or {}
        local values = snapshot[scope] or {}
        for i = 1, #keys do
            local key = keys[i]
            db[scope][key] = DeepCopyTable(values[key])
        end
    end
end
local function QuickGetVisibleCDM()
    local ecv = Core.GetEffectiveCooldownFrame("EssentialCooldownViewer") or EssentialCooldownViewer
    if not MSUF.Client.IsClassic then
        return Core.GetUsableCooldownAnchorSize(ecv, true) and ecv or nil
    end
    if ecv and ecv.IsShown and ecv:IsShown() and ecv.GetHeight and ecv.GetCenter then
        local h = ecv:GetHeight()
        if type(h) == "number" and h > 0 then return ecv end
    end
    return nil
end
local function QuickPlayerFrame()
    local uf = MSUF and MSUF.UF
    local frame = uf and type(uf.GetFrame) == "function" and uf.GetFrame("player") or nil
    return frame or (uf and uf.frames and uf.frames.player) or MSUF_player
end
local function QuickClassPowerVisible()
    local frame = MSUF_ClassPowerContainer
    return frame and (frame._msufOocHidden == true or (frame.IsShown and frame:IsShown()))
end
local function QuickCalcCPAboveCDM(ecv)
    if not MSUF.Client.IsClassic then
        -- Retail anchors to Essential's top edge. No viewer-height offset.
        return { cpOffsetX = 0, cpOffsetY = 0, anchorCPtoCDM = true }
    end
    local bars = Bars()
    local player = M.EnsureDB().player or {}
    local cpH = tonumber(bars.classPowerHeight) or QUICK_CP_HEIGHT
    local dpbH = tonumber(player.detachedPowerBarHeight) or QUICK_DPB_HEIGHT
    local ecvH = (ecv and ecv.GetHeight and ecv:GetHeight()) or 0
    return {
        cpOffsetX = 0,
        cpOffsetY = math.ceil(ecvH + QUICK_CDM_GAP + cpH + QUICK_DPB_GAP + dpbH),
        anchorCPtoCDM = true,
    }
end
local function QuickCalcDPBAboveCDMNoCP(ecv)
    local player = M.EnsureDB().player or {}
    local dpbH = tonumber(player.detachedPowerBarHeight) or QUICK_DPB_HEIGHT
    local fallback = { dpbOffsetX = 0, dpbOffsetY = -QUICK_DPB_GAP, anchorDPBtoCP = true }
    local pf = QuickPlayerFrame()
    if not (pf and pf.GetCenter and pf.GetBottom and pf.GetEffectiveScale
        and ecv and ecv.GetCenter and ecv.GetTop and ecv.GetEffectiveScale) then
        return fallback
    end
    local pfCenterX = select(1, pf:GetCenter())
    local pfBottom = pf:GetBottom()
    local ecvCenterX = select(1, ecv:GetCenter())
    local ecvTop = ecv:GetTop()
    if not (pfCenterX and pfBottom and ecvCenterX and ecvTop) then return fallback end
    local pfScale = pf:GetEffectiveScale() or 1
    local ecvScale = ecv:GetEffectiveScale() or 1
    if pfScale <= 0 then pfScale = 1 end
    if ecvScale <= 0 then ecvScale = 1 end
    local targetCenterX = ecvCenterX * ecvScale
    local targetTop = ecvTop * ecvScale + (QUICK_CDM_GAP + dpbH) * pfScale
    return {
        dpbOffsetX = floor((targetCenterX - pfCenterX * pfScale) / pfScale + 0.5),
        dpbOffsetY = floor((targetTop - pfBottom * pfScale) / pfScale + 0.5),
        anchorDPBtoCP = false,
    }
end
local function QuickCalcScreenCenter()
    local fallback = { cpOffsetX = 0, cpOffsetY = 0, anchorCPtoCDM = false }
    local pf = QuickPlayerFrame()
    if not (pf and pf.GetLeft and pf.GetTop and pf.GetWidth and pf.GetEffectiveScale) then return fallback end
    local pfLeft, pfTop, pfW = pf:GetLeft(), pf:GetTop(), pf:GetWidth()
    if not (pfLeft and pfTop and pfW) then return fallback end
    local pfScale = (pf:GetEffectiveScale()) or 1
    if pfScale <= 0 then pfScale = 1 end
    local uip = UIParent
    local uipScale = (uip and uip.GetEffectiveScale and uip:GetEffectiveScale()) or 1
    if uipScale <= 0 then uipScale = 1 end
    local screenW = (uip and uip.GetWidth and uip:GetWidth()) or 1920
    local screenH = (uip and uip.GetHeight and uip:GetHeight()) or 1080
    local cpW = floor((pfW or 275) + 0.5)
    if cpW < 30 then cpW = 275 end
    return {
        cpOffsetX = floor((screenW * uipScale * 0.5) / pfScale - pfLeft - 2 - cpW * 0.5 + 0.5),
        cpOffsetY = floor((screenH * uipScale * QUICK_FALLBACK_Y_FRAC) / pfScale - pfTop + 2 + 0.5),
        anchorCPtoCDM = false,
    }
end
local function QuickApplyPhase1(offsets)
    local db = M.EnsureDB()
    db.bars = db.bars or {}
    db.player = db.player or {}
    local bars = db.bars
    local player = db.player
    -- Without a Cooldown Manager the bars keep the widths these clients can measure, as the width mode lists do (WidthModeValues).
    local manager = MSUF.Client.HostsCooldownManager == true
    M.Assign(bars, {
        showClassPower = true, classPowerShowText = true,
        classPowerWidthMode = manager and "cooldown" or "player", detachedPowerBarWidthMode = manager and "cooldown" or "manual",
        showEleMaelstrom = true, showEbonMight = true, showChargedComboPoints = true, runeShowTime = true, runeShowTimeText = true,
        classPowerOutline = 1,
        -- One-click always opts the managed Player power bar into native smooth
        -- interpolation and the high-frequency player power event contract.
        smoothPowerBar = true, chunkedPowerBar = false, realtimePowerText = true,
        classPowerSmoothFill = true, altManaSmoothFill = true,
    })
    bars.classPowerAnchorToCooldown = offsets.anchorCPtoCDM and true or false
    bars.classPowerCooldownTopAnchor = offsets.anchorCPtoCDM
        and not MSUF.Client.IsClassic and true or nil
    bars.classPowerOffsetX, bars.classPowerOffsetY = offsets.cpOffsetX, offsets.cpOffsetY
    M.Assign(player, {
        showPowerBar = true,
        powerBarDetached = true,
        detachedPowerBarAnchorToClassPower = true,
        detachedPowerBarSyncClassPower = true,
        detachedPowerBarShape = "BAR",
        detachedPowerOrbSize = tonumber(player.detachedPowerOrbSize) or 54,
        detachedPowerBarOffsetX = 0,
        detachedPowerBarOffsetY = -QUICK_DPB_GAP,
        detachedPowerBarAnchorMode = "CENTER",
        detachedPowerBarHeight = tonumber(player.detachedPowerBarHeight) or 6,
        detachedPowerBarFrameLevelOffset = tonumber(player.detachedPowerBarFrameLevelOffset) or 6,
        powerSmoothFill = true,
        powerChunkedFill = false,
    })
end
local function QuickApplyPhase2NoCP(offsets)
    local player = M.EnsureDB().player or {}
    player.detachedPowerBarSyncClassPower = offsets.anchorDPBtoCP and true or false
    player.detachedPowerBarAnchorToClassPower = offsets.anchorDPBtoCP and true or false
    player.detachedPowerBarAnchorMode = "CENTER"
    -- The fresh offsets were measured from the current Player bottom.
    player.detachedPowerBarOriginX, player.detachedPowerBarOriginY = nil, nil
    player.detachedPowerBarOffsetX = offsets.dpbOffsetX
    player.detachedPowerBarOffsetY = offsets.dpbOffsetY
end
local function QuickOffered(mark)
    local db = M.EnsureDB()
    db.general = db.general or {}
    if mark then db.general[QUICK_SETUP_FLAG] = true end
    return db.general and db.general[QUICK_SETUP_FLAG] == true
end
-- The result offers Undo; Escape must not answer it, so it is a menu-owned
-- prompt (M.ShowPrompt). The offer is Blizzard's generic confirmation.
local function ShowQuickSetupResult(popupText)
    M.ShowPrompt(QUICK_RESULT, {
        text = QuickTr(popupText), accept = OKAY, cancel = QuickTr("Undo"), hideOnEscape = false,
        -- Undo waits for the end of combat; Okay writes nothing.
        canAnswer = function(field) return field ~= "onCancel" or not M.BlockCombatAction() end,
        onAccept = function() quickSetupUndoSnapshot = nil end,
        onCancel = function()
            local snapshot = quickSetupUndoSnapshot
            quickSetupUndoSnapshot = nil
            if not (snapshot and MSUF.ProfileRuntime.IsCurrentIdentity(snapshot.profile)) then return end
            M.RunWithHistory("Quick Setup: Class Bar", "classpower:quick_setup_undo", function()
                QuickRestore(snapshot)
                QuickRefreshAll("ClassPowerQuickSetupUndo")
            end)
        end,
    })
end
-- The three questions outlive the menu window, but not the profile they were asked for.
function M.CloseQuickSetupForProfileChange()
    quickSetupUndoSnapshot = nil
    M.HidePrompt(QUICK_OFFER)
    M.HidePrompt(QUICK_CONFIRM)
    M.HidePrompt(QUICK_RESULT)
end
local function ShowQuickSetupOffer()
    M.ShowPrompt(QUICK_OFFER, {
        text = QuickTr("Welcome to Class Resources!\n\n"
            .. "Would you like to automatically set up a\n"
            .. "detached Class Bar positioned above your\n"
            .. "Essential Cooldowns?\n\n"
            .. "This configures class resource visibility,\n"
            .. "anchoring, width matching and detached\n"
            .. "Player Power in one click.\n\n"
            .. "You can always run this later via the\n"
            .. "|cff00ff00Quick Setup: Class Bar|r button above."),
        accept = QuickTr("Setup Now"), cancel = QuickTr("Not Now"), showAlert = true,
        onAccept = function()
            if M.BlockCombatAction() then return end
            QuickOffered(true)
            local profile = MSUF.ProfileRuntime.Identity()
            C_Timer.After(0.05, function()
                if not MSUF.ProfileRuntime.IsCurrentIdentity(profile) then return end
                MSUF.Require("MSUF2_ClassPowerQuickSetup", FILE)()
            end)
        end,
        onCancel = function()
            if not M.IsConfigCombatLocked() then QuickOffered(true) end
        end,
    })
end
local function ApplyQuickSetup()
    QuickOffered(true)
    local ecv = QuickGetVisibleCDM()
    local retail = not MSUF.Client.IsClassic
    local supportsCooldown = retail and MSUF.Require("MSUF_IsCooldownAnchorSupported", FILE)()
    local offsets = (ecv or supportsCooldown) and QuickCalcCPAboveCDM(ecv) or QuickCalcScreenCenter()
    quickSetupUndoSnapshot = QuickSnapshot()
    QuickApplyPhase1(offsets)
    ApplyClassPower()
    QuickRefreshAll("ClassPowerQuickSetup")
    -- The layout decision needs the newly enabled bar, not its visibility before the queued apply.
    if ecv then M.ApplyService.Flush() end
    local popupText
    if ecv and not QuickClassPowerVisible() then
        if not retail then
            QuickApplyPhase2NoCP(QuickCalcDPBAboveCDMNoCP(ecv))
            QuickRefreshAll("ClassPowerQuickSetup")
        end
        popupText = "Quick Setup applied!\n\nYour spec has no visible class\nresource bar right now.\n\nPlayer Power follows above\nEssential Cooldowns.\nIf "
            .. "you respec, Class Resources will\nappear automatically."
    elseif ecv then
        popupText = "Quick Setup applied!\n\nClass Power is now positioned\nabove Essential Cooldowns.\n\nPlayer Power is detached and\nattached below it.\n"
            .. "Use Edit Mode for fine-tuning."
    elseif supportsCooldown then
        popupText = "Quick Setup applied!\n\nClass Resources and Player Power\nwill follow above Essential\nCooldowns when the bar appears.\nUntil then they "
            .. "use the Player\nframe or the saved position."
    else
        popupText = "Quick Setup applied!\n\nClass Power is detached and\npositioned at screen center.\n\nEssential Cooldowns not detected.\nPlayer Power is "
            .. "detached and\nattached below it.\n\nUse Edit Mode for fine-tuning."
    end
    ShowQuickSetupResult(popupText)
end
local function ExecuteQuickSetup()
    return M.RunWithHistory("Quick Setup: Class Bar", "classpower:quick_setup", ApplyQuickSetup)
end
-- The Quick Setup button's click: the confirmation that runs the setup. The editor's button asks the same.
local function ConfirmQuickSetup()
    M.ShowPrompt(QUICK_CONFIRM, {
        text = M.Format(
            "Set up Class Resources and Player Power?\n\nChanges visibility, anchors, sizes and positions.\nPlacement: %s.\n\nUndo is available.",
            M.Tr("Essential Cooldowns or screen center")),
        accept = M.Tr("Setup Now"), cancel = CANCEL, onAccept = ExecuteQuickSetup,
    })
end
ExportPublic("MSUF2_ClassPowerQuickSetup", ExecuteQuickSetup)
ExportPublic("MSUF_QuickSetup_ResetFirstRun", function()
    local db = M.EnsureDB()
    db.general = db.general or {}
    db.general[QUICK_SETUP_FLAG] = nil
    quickSetupFirstRunChecked = false
end)
local function MaybeOfferQuickSetup()
    if quickSetupFirstRunChecked or QuickOffered() then return end
    quickSetupFirstRunChecked = true
    local profile = MSUF.ProfileRuntime.Identity()
    C_Timer.After(0.15, function()
        if MSUF.ProfileRuntime.IsCurrentIdentity(profile) and not QuickOffered() then ShowQuickSetupOffer() end
    end)
end
-- The Quick Setup button of the editor and the Class resource part's first-run offer reach these through the page parts.
Parts.ConfirmQuickSetup = ConfirmQuickSetup
Parts.MaybeOfferQuickSetup = MaybeOfferQuickSetup
