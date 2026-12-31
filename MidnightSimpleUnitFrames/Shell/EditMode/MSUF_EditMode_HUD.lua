--- EditMode/MSUF_EditMode_HUD.lua - the Edit Mode toolbar
--- Builds the dock's controls, lays them out for the docked edge, and keeps
--- the inspector row, the status hint and the control states current.
--- Builds EditMode HUD widgets only; secure frame mutation stays behind EditMode helpers.
--- Loads last of the toolbar files in MSUF_EditMode.xml.
local addonName, MSUF = ...
local Preview = MSUF.Require("MSUF", "Shell/EditMode/MSUF_EditMode_HUD.lua").UF.Preview
local previewKind = type(Preview)
assert(previewKind == "table",
  "MSUF: missing required dependency 'UF.Preview' required by Shell/EditMode/MSUF_EditMode_HUD.lua")
local validateKind = type(Preview.Validate)
assert(validateKind == "function",
  "MSUF: missing required dependency 'UF.Preview.Validate' required by Shell/EditMode/MSUF_EditMode_HUD.lua")
Preview.Validate("Shell/EditMode/MSUF_EditMode_HUD.lua")
local SetUnitPage = Preview.SetUnitPage
local previewState = Preview.State
-- Functions other modules publish are resolved where they are called
-- (most load after Edit Mode): MSUF.Require raises naming this file when
-- one is missing, and a hook installed on the global still applies.
local CALLER = "Shell/EditMode/MSUF_EditMode_HUD.lua"
local ExportPublic = MSUF.ExportPublic
local EM2 = MSUF.Optional("MSUF_EM2")
if not EM2 then return end

local HUD, DockUI, Kit, Selection = EM2.HUD, EM2.HUDDock, EM2.HUDKit, EM2.HUDSelection
local MEDIA = "Interface\\AddOns\\" .. tostring(addonName or "MidnightSimpleUnitFrames") .. "\\Media\\"
local floor, max, min = math.floor, math.max, math.min
local ApplyAllSettingsSafe = (EM2.Util or {}).ApplyAllSettingsSafe

local L, FONT, W8, SharedUI, HelpText, TH = Kit.L, Kit.FONT, Kit.W8, Kit.SharedUI, Kit.HelpText, Kit.TH
local BTN_H, BTN_H2, CLUSTER_H, CLUSTER_BTN_H = Kit.BTN_H, Kit.BTN_H2, Kit.CLUSTER_H, Kit.CLUSTER_BTN_H
local DOCK_HORIZONTAL_W, DOCK_HORIZONTAL_H, DOCK_VERTICAL_W = Kit.DOCK_HORIZONTAL_W, Kit.DOCK_HORIZONTAL_H, Kit.DOCK_VERTICAL_W
local RefreshHUDTheme, ApplyHUDMaterial, MakeFS, MakeBtn = Kit.RefreshHUDTheme, Kit.ApplyHUDMaterial, Kit.MakeFS, Kit.MakeBtn
local SetActive, SetControlEnabled, SetHistoryEnabled = Kit.SetActive, Kit.SetControlEnabled, Kit.SetHistoryEnabled
local SetTip, AttachHistoryIcon, ApplyButtonRole = Kit.SetTip, Kit.AttachHistoryIcon, Kit.ApplyButtonRole
local AddCluster, FinishCluster, AddRowButton, AddAdjustWidget = Kit.AddCluster, Kit.FinishCluster, Kit.AddRowButton, Kit.AddAdjustWidget
local LayoutClusterRow, LayoutClusterColumn = Kit.LayoutClusterRow, Kit.LayoutClusterColumn
local CurrentFocusSelection, SelectionValues = Selection.CurrentFocusSelection, Selection.SelectionValues
local ResetTarget, DefaultHintText = Selection.ResetTarget, Selection.DefaultHintText
local EnsureDockState, ClampDockNumber, IsVerticalDock = DockUI.EnsureDockState, DockUI.ClampDockNumber, DockUI.IsVerticalDock
local RefreshDockContext, AttachDockHover = DockUI.RefreshDockContext, DockUI.AttachDockHover
local PlacePositionPopup, EnsurePositionPopup, RefreshPositionPopup = DockUI.PlacePositionPopup, DockUI.EnsurePositionPopup, DockUI.RefreshPositionPopup
local SetDockExpanded, ScheduleDockAutoHide, StopDockDrag = DockUI.SetDockExpanded, DockUI.ScheduleDockAutoHide, DockUI.StopDockDrag

local hudFrame, row2Frame
local previewBtn, previewAnimBtn, auraBtn, snapToggle, resetBtn, settingsBtn, cdmBtn, anchorBtn
local RESET_TIP = "Reset the position of the selected frame,\nor of the part in the open popup. Size stays unchanged."
local previewAddonSlot

local previewAnimRefreshRegistered
local undoBtn, redoBtn, cancelAllBtn, exitBtn
local alphaFS, stepFS
local selectionFS, hintFS
local hudStatusText, hudStatusKind, hudStatusUntil
local selectionLastText, hintLastText, hintLastR, hintLastG, hintLastB, hintLastA
local bgWidget, gridWidget

local function RegisterPreviewAnimationRefreshOwner()
    if previewAnimRefreshRegistered or not previewAnimBtn then return end
    MSUF.Require("MSUF_RegisterPreviewAnimationRefreshOwner", CALLER)(previewAnimBtn, function(btn, active)
        SetActive(btn, active == true)
    end)
    previewAnimRefreshRegistered = true
end

local function SetHint(text, r, g, b, a)
    if not hintFS then return end
    text = text or ""
    r, g, b, a = r or TH.mutedR, g or TH.mutedG, b or TH.mutedB, a or 0.78
    if hintLastText ~= text then
        hintFS:SetText(text)
        hintLastText = text
    end
    if hintLastR ~= r or hintLastG ~= g or hintLastB ~= b or hintLastA ~= a then
        hintFS:SetTextColor(r, g, b, a)
        hintLastR, hintLastG, hintLastB, hintLastA = r, g, b, a
    end
end

function HUD.SetStatus(text, kind, seconds)
    seconds = seconds or 1.6
    hudStatusText = text
    hudStatusKind = kind
    hudStatusUntil = (GetTime and GetTime() or 0) + seconds
    HUD.RefreshControls()
    EM2.State.After("EditMode.HUDStatus", seconds, function()
        if HUD.IsShown and HUD.IsShown() then HUD.RefreshControls() end
    end)
end

local function ApplyDockLayout(skipControls)
    if not (hudFrame and UIParent) then return end
    local state = EnsureDockState()
    local dock = state.dock
    local vertical = IsVerticalDock(dock)
    local screenW = tonumber(UIParent:GetWidth()) or 1920
    local screenH = tonumber(UIParent:GetHeight()) or 1080
    local edge = state.edgeOffset

    hudFrame:ClearAllPoints()
    DockUI.primaryContainer:ClearAllPoints()
    DockUI.historyContainer:ClearAllPoints()
    DockUI.grip:ClearAllPoints()
    DockUI.logo:ClearAllPoints()
    DockUI.title:ClearAllPoints()
    DockUI.contextBtn:ClearAllPoints()
    cancelAllBtn:ClearAllPoints()
    exitBtn:ClearAllPoints()
    DockUI.inspectorHasSize = nil
    row2Frame:ClearAllPoints()
    DockUI.inspectorSelection:ClearAllPoints()
    hintFS:ClearAllPoints()
    DockUI.historyContainer:SetScale(1)
    if DockUI.primaryContainer.SetScale then DockUI.primaryContainer:SetScale(1) end
    if vertical then
        DockUI.inspectorCompact = true
        local columnHeight = LayoutClusterColumn(DockUI.historyContainer, DockUI.row2 or {})
            + LayoutClusterColumn(DockUI.primaryContainer, DockUI.row1 or {})
        local headAndExit = 38 + 34 + 28 + 78
        local dockHeight = max(418, min(screenH - 32, headAndExit + columnHeight))
        hudFrame:SetSize(DOCK_VERTICAL_W, dockHeight)
        -- On a low screen the tools shrink into what the frame picker, Discard and Done leave free.
        local columnScale = min(1, (dockHeight - headAndExit) / columnHeight)
        DockUI.historyContainer:SetScale(columnScale)
        DockUI.primaryContainer:SetScale(columnScale)
        DockUI.AnchorDock(dock, edge)

        DockUI.grip:SetSize(58, 16)
        DockUI.grip:SetPoint("TOP", hudFrame, "TOP", 0, -8)
        DockUI.logo:SetSize(30, 30)
        DockUI.logo:SetPoint("TOP", DockUI.grip, "BOTTOM", 0, -4)
        DockUI.title:Hide()
        DockUI.contextBtn:Show()
        DockUI.contextBtn:SetSize(58, 22)
        DockUI.contextBtn:SetPoint("TOP", DockUI.logo, "BOTTOM", 0, -4)
        DockUI.historyContainer:SetPoint("TOP", DockUI.contextBtn, "BOTTOM", 0, -6)
        DockUI.primaryContainer:SetPoint("TOP", DockUI.historyContainer, "BOTTOM", 0, -7)
        exitBtn:SetSize(58, 28)
        exitBtn:SetPoint("BOTTOM", hudFrame, "BOTTOM", 0, 8)
        cancelAllBtn:SetSize(58, 28)
        cancelAllBtn:SetPoint("BOTTOM", exitBtn, "TOP", 0, 4)

        row2Frame:SetSize(320, 86)
        if dock == "LEFT" then row2Frame:SetPoint("LEFT", hudFrame, "RIGHT", 8, 0)
        else row2Frame:SetPoint("RIGHT", hudFrame, "LEFT", -8, 0) end
        DockUI.inspectorSelection:SetSize(145, 30)
        DockUI.inspectorSelection:SetPoint("TOPLEFT", row2Frame, "TOPLEFT", 4, -2)
        hintFS:SetPoint("CENTER", row2Frame, "CENTER", 0, -8)
        hintFS:SetJustifyH("CENTER")
    else
        DockUI.inspectorCompact = false
        LayoutClusterRow(DockUI.historyContainer, DockUI.row2 or {})
        LayoutClusterRow(DockUI.primaryContainer, DockUI.row1 or {})
        local targetWidth = DockUI.horizontalWidth or DOCK_HORIZONTAL_W
        local dockWidth = min(targetWidth, max(320, screenW - 32))
        hudFrame:SetSize(dockWidth, DOCK_HORIZONTAL_H)
        if dock == "FREE" then
            local maxFreeX = max(0, (screenW - dockWidth) * 0.5)
            local maxFreeY = max(0, (screenH - DOCK_HORIZONTAL_H) * 0.5)
            state.freeX = ClampDockNumber(state.freeX, -maxFreeX, maxFreeX, 0)
            state.freeY = ClampDockNumber(state.freeY, -maxFreeY, maxFreeY, 0)
        end
        DockUI.AnchorDock(dock, edge)

        DockUI.grip:SetSize(20, BTN_H)
        DockUI.grip:SetPoint("LEFT", hudFrame, "LEFT", 12, 0)
        DockUI.logo:SetSize(32, 32)
        DockUI.logo:SetPoint("LEFT", DockUI.grip, "RIGHT", 4, 0)
        local compact = dockWidth < 1080
        DockUI.title:SetShown(not compact)
        if not compact then DockUI.title:SetPoint("LEFT", DockUI.logo, "RIGHT", 7, 0) end
        DockUI.contextBtn:Show()
        DockUI.contextBtn:SetSize(compact and 80 or 96, BTN_H)
        DockUI.contextBtn:SetPoint("LEFT", compact and DockUI.logo or DockUI.title, "RIGHT", 8, 0)
        DockUI.historyContainer:SetPoint("LEFT", DockUI.contextBtn, "RIGHT", 8, 0)
        exitBtn:SetSize(80, BTN_H)
        exitBtn:SetPoint("RIGHT", hudFrame, "RIGHT", -16, -7)
        cancelAllBtn:SetSize(88, BTN_H)
        cancelAllBtn:SetPoint("RIGHT", exitBtn, "LEFT", -8, 0)

        -- Keep the task clusters physically anchored after History.  Merely
        -- centering a scaled container inside an estimated lane allowed its
        -- left edge to slide back over Redo even while the right edge passed
        -- the clipping check.  The relative LEFT anchor makes that collision
        -- impossible; the measured lane is used when WoW has resolved it and
        -- the deterministic width remains the safe first-pass fallback.
        local titleWidth = 0
        if not compact then
            titleWidth = DockUI.title.GetStringWidth and tonumber(DockUI.title:GetStringWidth()) or 72
            titleWidth = min(160, max(56, titleWidth or 72))
        end
        local contextWidth = compact and 80 or 96
        local historyWidth = max(1, tonumber(DockUI.historyContainer:GetWidth()) or 1)
        local laneLeft = 12 + 20 + 4 + 32
            + (compact and 8 or (7 + titleWidth + 8))
            + contextWidth + 8 + historyWidth
        local laneRight = dockWidth - 16 - 80 - 8 - 88
        local laneWidth = max(1, laneRight - laneLeft - 16)
        local measuredLeft = DockUI.historyContainer:GetRight()
        local measuredRight = cancelAllBtn:GetLeft()
        if measuredLeft and measuredRight and measuredRight > measuredLeft + 16 then
            laneWidth = measuredRight - measuredLeft - 16
        end
        local contentWidth = max(1, tonumber(DockUI.primaryContainer:GetWidth()) or 1)
        if DockUI.primaryContainer.SetScale then
            DockUI.primaryContainer:SetScale(min(1, laneWidth / contentWidth))
        end
        DockUI.primaryContainer:SetPoint("LEFT", DockUI.historyContainer, "RIGHT", 8, 0)

        local inspectorWidth = min(800, max(240, dockWidth - 80))
        local inspectorHeight = DockUI.inspectorH + 18
        row2Frame:SetSize(inspectorWidth, inspectorHeight)
        local row2Above = dock == "BOTTOM"
        if dock == "FREE" then
            local freeCenterY = screenH * 0.5 + state.freeY
            local spaceBelow = freeCenterY - DOCK_HORIZONTAL_H * 0.5
            local spaceAbove = screenH - freeCenterY - DOCK_HORIZONTAL_H * 0.5
            row2Above = spaceBelow < inspectorHeight + 4 and spaceAbove > spaceBelow
        end
        if row2Above then row2Frame:SetPoint("BOTTOM", hudFrame, "TOP", 0, 4)
        else row2Frame:SetPoint("TOP", hudFrame, "BOTTOM", 0, -4) end
        DockUI.inspectorSelection:SetSize(DockUI.inspectorLabelW, BTN_H)
        DockUI.inspectorSelection:SetPoint("LEFT", row2Frame, "LEFT", 4, 9)
        hintFS:SetPoint("RIGHT", row2Frame, "RIGHT", -16, 9)
        hintFS:SetJustifyH("RIGHT")
    end

    Selection.LayoutGroupList()
    if DockUI.groupPreviewBar then EM2.GroupPreview.Layout() end
    RefreshDockContext()
    PlacePositionPopup()
    if DockUI.positionPopup and DockUI.positionPopup:IsShown() then RefreshPositionPopup() end
    if not skipControls and hudFrame:IsShown() and HUD.RefreshControls then
        selectionLastText = nil
        HUD.RefreshControls(true)
    end
    SetDockExpanded(true)
    EM2.RefitPopups()
    if state.autoHide then ScheduleDockAutoHide() end
end

--- The dock frame, its entry slide and the six-dot drag grip.
local function BuildDockFrame()
    --- Compact MSUF command dock.  The existing actions remain unchanged;
    --- only their chrome and cold-path layout are owned here.
    hudFrame = DockUI.PixelLayoutRegion(CreateFrame("Frame", "MSUF_EM2_HUD", UIParent, "BackdropTemplate"))
    hudFrame:SetFrameStrata("TOOLTIP")
    hudFrame:SetFrameLevel(1200)
    hudFrame:SetSize(DockUI.horizontalWidth, DOCK_HORIZONTAL_H)
    DockUI.PixelLayoutRegion(hudFrame, "SetBackdrop", { bgFile=W8, edgeFile=W8, edgeSize=1, insets={left=2,right=2,top=2,bottom=2} })
    hudFrame:SetBackdropColor(unpack(TH.r1Bg))
    hudFrame:SetBackdropBorderColor(TH.onR, TH.onG, TH.onB, 0.48)
    ApplyHUDMaterial(hudFrame, "status")
    hudFrame:SetMovable(true)
    hudFrame:SetClampedToScreen(true)
    hudFrame:EnableMouse(true)
    hudFrame:Hide()

    --- Entry slide: built once, driven entirely C-side.  Both animations share
    --- order 1 so the fade and the move run together.
    if hudFrame.CreateAnimationGroup then
        local intro = hudFrame:CreateAnimationGroup()
        local slide = intro:CreateAnimation("Translation")
        slide:SetDuration(EM2.Util.ENTRY_MOTION_DURATION)
        slide:SetOrder(1)
        slide:SetSmoothing("IN")
        local fade = intro:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0)
        fade:SetDuration(EM2.Util.ENTRY_MOTION_DURATION)
        fade:SetOrder(1)
        fade:SetSmoothing("IN")
        intro:SetScript("OnFinished", function() DockUI.FinishDockIntro() end)
        intro:SetScript("OnStop", function() DockUI.FinishDockIntro() end)
        DockUI.introGroup = intro
        DockUI.introSlide = slide
    end

    DockUI.grip = DockUI.PixelLayoutRegion(CreateFrame("Button", nil, hudFrame))
    DockUI.grip:RegisterForDrag("LeftButton")
    DockUI.grip:SetScript("OnDragStart", function()
        if DockUI.positionPopup then DockUI.positionPopup:Hide() end
        SetDockExpanded(true)
        DockUI.grip._dockDragging = DockUI.BeginDrag() or nil
    end)
    DockUI.grip:SetScript("OnDragStop", function()
        if not DockUI.grip._dockDragging then return end
        DockUI.grip._dockDragging = nil
        StopDockDrag()
    end)
    for row = 0, 2 do
        for col = 0, 1 do
            local dot = DockUI.PixelLayoutRegion(DockUI.grip:CreateTexture(nil, "ARTWORK"))
            dot:SetSize(2, 2)
            dot:SetPoint("CENTER", DockUI.grip, "CENTER", (col - 0.5) * 6, (row - 1) * 6)
            dot:SetColorTexture(TH.mutedR, TH.mutedG, TH.mutedB, 0.86)
        end
    end
end

--- Logo, title and the frame picker button.
local function BuildDockHeader()
    DockUI.logo = DockUI.PixelLayoutRegion(CreateFrame("Frame", nil, hudFrame))
    local logoTexture = DockUI.PixelLayoutRegion(DockUI.logo:CreateTexture(nil, "ARTWORK"))
    logoTexture:SetAllPoints(DockUI.logo)
    logoTexture:SetTexture(MEDIA .. "MSUF_EditModeIcon.png")
    if logoTexture.SetSnapToPixelGrid then
        logoTexture:SetSnapToPixelGrid(false)
        logoTexture:SetTexelSnappingBias(0)
    end

    DockUI.title = MakeFS(hudFrame, "body", TH.onR, TH.onG, TH.onB, 1)
    DockUI.title:SetText(HelpText("Edit Mode"))

    DockUI.contextBtn = MakeBtn(hudFrame, "Groups", 96, BTN_H, "caption", function()
        HUD.ToggleFramePicker()
    end)
    if DockUI.contextBtn._label then
        DockUI.contextBtn._label:ClearAllPoints()
        DockUI.contextBtn._label:SetPoint("LEFT", DockUI.contextBtn, "LEFT", 9, 0)
        DockUI.contextBtn._label:SetPoint("RIGHT", DockUI.contextBtn, "RIGHT", -18, 0)
        DockUI.contextBtn._label:SetJustifyH("LEFT")
    end
    local contextChevron = MakeFS(DockUI.contextBtn, "micro", TH.mutedR, TH.mutedG, TH.mutedB, 0.88)
    contextChevron:SetPoint("RIGHT", DockUI.contextBtn, "RIGHT", -7, 1)
    contextChevron:SetText("v")
    SetTip(DockUI.contextBtn, "Pick the frame or group to edit, including ones hidden behind another frame.")
end

local function BuildExitControls()
    --- Right-side: Cancel All | Exit
    exitBtn = MakeBtn(hudFrame, "EM_TOUR_DONE", 80, BTN_H, "body", function()
        if EM2.State then EM2.State.Exit("hud_exit") end
    end)
    ApplyButtonRole(exitBtn, "primary")
    exitBtn._dot:Hide()
    SetTip(exitBtn, "Keep the current positions and exit Edit Mode.")

    cancelAllBtn = MakeBtn(hudFrame, "Discard", 88, BTN_H, "body", function()
        if not EM2.State or not EM2.State.CancelAll then return end
        local cf = MSUF.Optional("MSUF_EM2_CancelConfirm")
        if cf then
            cf:Show()
            return
        end
        cf = DockUI.PixelLayoutRegion(CreateFrame("Frame", "MSUF_EM2_CancelConfirm", UIParent, "BackdropTemplate"))
        cf:SetSize(360, 136)
        cf:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
        cf:SetFrameStrata("TOOLTIP")
        cf:SetFrameLevel(1400)
        DockUI.PixelLayoutRegion(cf, "SetBackdrop", { bgFile=W8, edgeFile=W8, edgeSize=1, insets={left=1,right=1,top=1,bottom=1} })
        cf:SetBackdropColor(TH.r1Bg[1], TH.r1Bg[2], TH.r1Bg[3], TH.r1Bg[4] or 0.97)
        cf:SetBackdropBorderColor(TH.edge[1], TH.edge[2], TH.edge[3], 0.90)
        ApplyHUDMaterial(cf, "popup")
        cf:SetBackdropBorderColor(TH.edge[1], TH.edge[2], TH.edge[3], 0.90)
        cf:EnableMouse(true)
        --- Discard rolls the whole profile back to the Edit Mode entry snapshot,
        --- options window changes made meanwhile included: the question says so.
        local msg = MakeFS(cf, "body", TH.textR, TH.textG, TH.textB, 1)
        msg:SetPoint("TOP", cf, "TOP", 0, -20)
        msg:SetWidth(320)
        msg:SetText(HelpText("Discard everything changed since Edit Mode was switched on, options settings included?"))
        local function ConfBtn(text, xOff, role, onClick)
            local ui = SharedUI()
            local b = ui and ui.Button and ui.Button(cf, HelpText(text), 112, 32, {
                align = "CENTER",
                skipHistory = true,
                variant = role == "danger" and "danger" or nil,
                onClick = onClick,
            }) or DockUI.PixelLayoutRegion(CreateFrame("Button", nil, cf, "BackdropTemplate"))
            b:SetSize(112, 32)
            b:SetPoint("BOTTOM", cf, "BOTTOM", xOff, 16)
            if ui and ui.ApplyButtonRole then ui.ApplyButtonRole(b, role or "normal") end
            --- Same Blizzard-font-object inheritance as the toolbar buttons.
            local sharedLabel = b._msuf2Label or b._label
            if sharedLabel and ui and ui.ApplyFontRole then
                ui.ApplyFontRole(sharedLabel, "body", FONT, "")
            end
            if not (ui and ui.Button) then
                DockUI.PixelLayoutRegion(b, "SetBackdrop", { bgFile=W8, edgeFile=W8, edgeSize=1 })
                b:SetBackdropColor(TH.r2Bg[1], TH.r2Bg[2], TH.r2Bg[3], TH.r2Bg[4] or 0.90)
                b:SetBackdropBorderColor(TH.edge[1], TH.edge[2], TH.edge[3], 0.65)
                local hl = DockUI.PixelLayoutRegion(b:CreateTexture(nil, "HIGHLIGHT"))
                hl:SetAllPoints()
                hl:SetColorTexture(1, 1, 1, 0.06)
                local fs = MakeFS(b, "body", TH.textR, TH.textG, TH.textB, 1)
                fs:SetPoint("CENTER")
                fs:SetText(HelpText(text))
                b:SetScript("OnClick", onClick)
            end
            return b
        end
        cf._discardBtn = ConfBtn("Discard", -64, "danger", function()
            cf:Hide()
            EM2.State.CancelAll()
        end)
        cf._cancelBtn = ConfBtn("Cancel", 64, "normal", function() cf:Hide() end)
        cf._message = msg
        cf:EnableKeyboard(true)
        cf:SetScript("OnKeyDown", function(s, k)
            if k == "ESCAPE" then
                s:SetPropagateKeyboardInput(false)
                cf:Hide()
            else
                s:SetPropagateKeyboardInput(true)
            end
        end)
        -- Reset here, not during Hide: Escape must not also reach the game.
        cf:HookScript("OnShow", function(s)
            if s.SetPropagateKeyboardInput then s:SetPropagateKeyboardInput(true) end
        end)
        cf:Show()
    end)
    ApplyButtonRole(cancelAllBtn, "normal")
    cancelAllBtn._label:SetTextColor(TH.mutedR, TH.mutedG, TH.mutedB, 0.90)
    cancelAllBtn._dot:Hide()
    SetTip(cancelAllBtn, "Discard everything changed since Edit Mode was switched on,\noptions settings included, and leave Edit Mode.")
end

--- The unit-page preview request, read from the canonical state.
function HUD.UnitPageActive()
    return previewState.unitPage == true
end

local function BuildPreviewCluster()
    local previewCluster, previewItems = AddCluster(DockUI.row1, DockUI.primaryContainer, "Preview", CLUSTER_H, true)
    previewBtn = AddRowButton(previewItems, previewCluster, "Preview", 72, CLUSTER_BTN_H, "caption", function()
        DockUI.resumeUnitPreview = nil
        SetUnitPage(previewState.unitPage ~= true)
        MSUF.Require("MSUF_SyncAllUnitPreviews", CALLER)()
        SetActive(previewBtn, previewState.unitPage)
        HUD.SetStatus(HelpText(previewState.unitPage and "EM_PREVIEW_ON" or "EM_PREVIEW_OFF"), "info")
    end, "Show placeholder data on unitframes\nwithout real units (target, focus, etc.)")

    previewAddonSlot = DockUI.PixelLayoutRegion(CreateFrame("Frame", "MSUF_EM2_HUD_PreviewAddonSlot", previewCluster))
    previewAddonSlot:SetSize(104, CLUSTER_BTN_H)
    previewItems[#previewItems+1] = previewAddonSlot

    previewAnimBtn = AddRowButton(previewItems, previewCluster, "Motion", 64, CLUSTER_BTN_H, "caption", function()
        local ok, reason = MSUF.Require("MSUF_TogglePreviewAnimation", CALLER)("edit_mode")
        local active = MSUF.Require("MSUF_IsPreviewAnimationEnabled", CALLER)() == true
        SetActive(previewAnimBtn, active)
        if previewBtn then SetActive(previewBtn, previewState.unitPage == true) end
        if ok == false and reason == "combat" then
            HUD.SetStatus(HelpText("Preview animation pauses during combat."), "warn")
        else
            HUD.SetStatus(HelpText(active and "Preview animation on" or "Preview animation off"), "info")
        end
    end, "Animate visible preview dummy frames.\nStops automatically in combat\nor when previews are hidden.")
    RegisterPreviewAnimationRefreshOwner()

    auraBtn = AddRowButton(previewItems, previewCluster, "Auras", 64, CLUSTER_BTN_H, "caption", function()
        local db = MSUF_DB
        if not db then
            return
        end
        local a2 = db.auras3
        if not a2 then
            return
        end
        local sh = a2.shared
        if not sh then
            return
        end
        local undo = EM2.Undo
        local tracked = undo and undo.BeginChange and undo.BeginChange("aura", "shared", "Toggle") == true
        sh.showInEditMode = not (sh.showInEditMode and true or false)
        if tracked then undo.CommitChange() end
        SetActive(auraBtn, sh.showInEditMode and previewState.unitPage == true)
        local a3 = MSUF and MSUF.MSUF_Auras3
        if a3 and type(a3.RefreshEditPreview) == "function" then
            a3.RefreshEditPreview()
        elseif a3 and type(a3.RefreshAll) == "function" then
            a3.RefreshAll()
        end
        HUD.SetStatus(HelpText(sh.showInEditMode and "EM_AURAS_ON" or "EM_AURAS_OFF"), "info")
    end, "Toggle aura preview icons\nand aura mover boxes.")
    DockUI.previewCluster = previewCluster
    FinishCluster(previewCluster, previewItems, CLUSTER_H, -7)
end

local function RefreshPreviewCluster(skipLayout)
    local db = MSUF_DB
    local advanced = db and db.general and db.general.hideAdvancedMenu == false or false
    if DockUI.advancedHUD == advanced then return end
    DockUI.advancedHUD = advanced
    DockUI.horizontalWidth = advanced and DOCK_HORIZONTAL_W + 52 or DOCK_HORIZONTAL_W
    local items = { previewBtn, previewAddonSlot }
    if advanced then
        previewAnimBtn:Show()
        items[#items + 1] = previewAnimBtn
    else
        previewAnimBtn:Hide()
    end
    -- Auras stays in every toolbar: it is the only switch for aura previews in Edit Mode,
    -- so a profile that turned them off must be able to turn them back on.
    auraBtn:Show()
    items[#items + 1] = auraBtn
    FinishCluster(DockUI.previewCluster, items, CLUSTER_H, -7)
    if not skipLayout then ApplyDockLayout(true) end
end

local function BuildLayoutCluster()
    local layoutCluster, layoutItems = AddCluster(DockUI.row1, DockUI.primaryContainer, "Layout", CLUSTER_H, true)
    snapToggle = AddRowButton(layoutItems, layoutCluster, "Snap", 56, CLUSTER_BTN_H, "caption", function()
        if EM2.Snap then
            local on = not EM2.Snap.IsEnabled()
            EM2.Snap.SetEnabled(on)
            SetActive(snapToggle, on)
            HUD.SetStatus(HelpText(on and "EM_SNAP_ON" or "EM_SNAP_OFF"), "info")
        end
    end, "Snap frames to edges of\nother frames while dragging.")

    gridWidget, stepFS = AddAdjustWidget(layoutItems, layoutCluster, 72, CLUSTER_BTN_H, true, function(_, d)
        if not EM2.Grid then return end
        EM2.Grid.SetGridStep(max(8, min(64, EM2.Grid.GetGridStep() + d * 4)))
        HUD.RefreshControls()
    end, function(_, button)
        if not EM2.Grid then return end
        if button == "RightButton" then
            local cur = EM2.Grid.GetGridStep()
            local nextStep = cur < 16 and 16 or cur < 32 and 32 or cur < 64 and 64 or 8
            EM2.Grid.SetGridStep(nextStep)
            HUD.RefreshControls()
            return
        end
        if button ~= "LeftButton" or not EM2.Grid.ToggleEnabled then return end
        EM2.Grid.ToggleEnabled()
        HUD.SetStatus(HelpText((not EM2.Grid.GetEnabled or EM2.Grid.GetEnabled()) and "EM_GRID_ON" or "EM_GRID_OFF"), "info")
        HUD.RefreshControls()
    end, "Left-click: toggle grid lines.\nRight-click or scroll: adjust spacing.")

    bgWidget, alphaFS = AddAdjustWidget(layoutItems, layoutCluster, 68, CLUSTER_BTN_H, false, function(_, d)
        if not EM2.Grid then return end
        EM2.Grid.SetBgAlpha(max(0, min(0.85, EM2.Grid.GetBgAlpha() + d * 0.05)))
        HUD.RefreshControls()
    end, function(_, button)
        if not EM2.Grid then return end
        local cur = EM2.Grid.GetBgAlpha()
        if button == "RightButton" then
            EM2.Grid.SetBgAlpha(cur > 0.01 and 0 or 0.50)
        else
            local nextAlpha = cur < 0.24 and 0.25 or cur < 0.49 and 0.50 or cur < 0.74 and 0.75 or 0
            EM2.Grid.SetBgAlpha(nextAlpha)
        end
        HUD.RefreshControls()
    end, "Background overlay opacity.\nLeft-click, right-click or scroll to adjust.")

    resetBtn = AddRowButton(layoutItems, layoutCluster, "Reset", 56, CLUSTER_BTN_H, "caption", function()
        HUD.ResetCurrentPosition()
    end, RESET_TIP)
    FinishCluster(layoutCluster, layoutItems, CLUSTER_H, -7)
    layoutCluster._stepFS = stepFS
    layoutCluster._alphaFS = alphaFS
    layoutCluster._gridWidget = gridWidget
    layoutCluster._bgWidget = bgWidget
    ExportPublic("MSUF_EditModeGridTools", layoutCluster)
end

local COOLDOWN_TIP = "Attach all unit frames to the\nEssential Cooldown Manager."
local ANCHOR_TIP = "Left-click: pick a frame that all unit frames attach to.\n"
    .. "Picking one stops attaching them to the Cooldown Manager."
local ANCHOR_SET_TIP = "Unit frames are attached to %s.\nLeft-click: pick another frame.\n"
    .. "Right-click: clear the anchor (back to the screen)."

--- Every unit frame moved to another anchor: the movers and an open popup follow.
local function SyncMovedFrames()
    EM2.Movers.SyncAll()
    EM2.UnitPopup.Sync()
    EM2.AuraPopup.Sync()
    EM2.Focus.NotifyPositionChanged(nil, true)
end

--- Pick and clear write the one global anchor with an undo step; a picked
--- frame replaces the Cooldown Manager attachment, the screen (UIParent) leaves it.
local function SetGlobalAnchor(frameName, status)
    local db = MSUF_DB
    if not db then return end
    EM2.QuickPopup.CommitFocusedEdits()
    db.general = db.general or {}
    local undo = EM2.Undo
    local tracked = undo and undo.BeginChange and undo.BeginChange("general", "anchor", "Set") == true
    db.general.anchorName = frameName
    if frameName ~= "UIParent" then
        MSUF.Require("MSUF_SetCooldownAnchorEnabled", CALLER)(false, true)
        SetActive(cdmBtn, false)
    end
    if tracked then undo.CommitChange() end
    ApplyAllSettingsSafe()
    HUD.SetStatus(status, "ok")
    EM2.State.After("EditMode.AnchorPickSync", 0.1, SyncMovedFrames)
end

--- Lit while unit frames follow a picked frame; the tooltip names it (cold: only on change).
local function RefreshAnchorButton(force)
    local anchorName = HUD.GlobalAnchorName()
    if not force and anchorBtn._msufAnchorName == anchorName then return end
    anchorBtn._msufAnchorName = anchorName
    anchorBtn._msufTipText = anchorName and string.format(HelpText(ANCHOR_SET_TIP), HUD.AnchorLabel(anchorName))
        or ANCHOR_TIP
    SetActive(anchorBtn, anchorName ~= nil)
end

local function PickGlobalAnchor(frameName)
    SetGlobalAnchor(frameName, string.format(HelpText("Attached to %s"), HUD.AnchorLabel(frameName)))
end

local function BuildToolsCluster()
    local linksCluster, linksItems = AddCluster(DockUI.row1, DockUI.primaryContainer, "Tools", CLUSTER_H, true)
    DockUI.positionBtn = AddRowButton(linksItems, linksCluster, "Dock", 76, CLUSTER_BTN_H, "caption", function()
        local popup = EnsurePositionPopup()
        if popup:IsShown() then popup:Hide() else popup:Show() end
    end, "Dock the Edit Mode toolbar at any screen edge.")
    settingsBtn = AddRowButton(linksItems, linksCluster, "Settings", 76, CLUSTER_BTN_H, "caption", function()
        HUD.OpenSelectedSettings()
    end, "Open the menu at the selected\nframe or component settings.")

    if HUD.CooldownAnchorSupported() then
        cdmBtn = AddRowButton(linksItems, linksCluster, "Cooldown Manager", 116, CLUSTER_BTN_H, "caption", function()
            local db = MSUF_DB
            if not db then
                return
            end
            EM2.QuickPopup.CommitFocusedEdits()
            db.general = db.general or {}
            local enabled = not HUD.CooldownAnchorEnabled(db.general)
            local undo = EM2.Undo
            local tracked = undo and undo.BeginChange and undo.BeginChange("general", "cooldown", "Toggle") == true
            MSUF.Require("MSUF_SetCooldownAnchorEnabled", CALLER)(enabled, true)
            if tracked then undo.CommitChange() end
            SetActive(cdmBtn, HUD.CooldownAnchorEnabled(db.general))
            ApplyAllSettingsSafe()
            HUD.SetStatus(HelpText(enabled and "EM_CDM_ON" or "EM_CDM_OFF"), "info")
            EM2.State.After("EditMode.CooldownAnchorSync", 0.1, function()
                SyncMovedFrames()
                MSUF.Require("MSUF_EM2_ReforcePreviewFrames", CALLER)()
            end)
        end, COOLDOWN_TIP)
    end

    anchorBtn = AddRowButton(linksItems, linksCluster, "Anchor", 60, CLUSTER_BTN_H, "caption", function(_, button)
        if button == "RightButton" then
            if HUD.GlobalAnchorName() then SetGlobalAnchor("UIParent", HelpText("Anchor cleared")) end
            return
        end
        local ov = MSUF.Require("MSUF_EnsureAnchorPicker", CALLER)()
        if not ov then return end
        ov._isCandidateAllowed = function(frame)
            local factory = MSUF and MSUF.UF and MSUF.UF.Factory
            return not factory or type(factory.IsAnchorCandidateAllowed) ~= "function"
                or factory.IsAnchorCandidateAllowed(frame)
        end
        ov._onPick = PickGlobalAnchor
        ov:Show()
    end, ANCHOR_TIP)
    if anchorBtn.RegisterForClicks then anchorBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    FinishCluster(linksCluster, linksItems, CLUSTER_H, -7)
end

local function BuildInspectorRow()
    --- Compact contextual status capsule.  History lives in the main dock.
    row2Frame = DockUI.PixelLayoutRegion(CreateFrame("Frame", "MSUF_EM2_HUD_Row2", hudFrame, "BackdropTemplate"))
    row2Frame:SetSize(800, DockUI.inspectorH + 18)
    DockUI.PixelLayoutRegion(row2Frame, "SetBackdrop", { bgFile=W8, edgeFile=W8, edgeSize=1, insets={left=2,right=2,top=2,bottom=2} })
    row2Frame:SetBackdropColor(unpack(TH.r2Bg))
    row2Frame:SetBackdropBorderColor(unpack(TH.edge))
    ApplyHUDMaterial(row2Frame, "status")
    row2Frame:EnableMouse(true)

    DockUI.inspectorSelection = DockUI.PixelLayoutRegion(CreateFrame("Button", nil, row2Frame))
    DockUI.inspectorSelection:SetSize(DockUI.inspectorLabelW, BTN_H)
    local selectionBg = DockUI.PixelLayoutRegion(DockUI.inspectorSelection:CreateTexture(nil, "BACKGROUND"))
    selectionBg:SetAllPoints()
    selectionBg:SetColorTexture(TH.onR, TH.onG, TH.onB, 0.055)
    local selectionHL = DockUI.PixelLayoutRegion(DockUI.inspectorSelection:CreateTexture(nil, "HIGHLIGHT"))
    selectionHL:SetAllPoints()
    selectionHL:SetColorTexture(TH.onR, TH.onG, TH.onB, 0.10)
    DockUI.inspectorSelection:SetScript("OnClick", function() HUD.ToggleMenuPicker() end)
    SetTip(DockUI.inspectorSelection, "Choose which frame's settings page to open.")

    selectionFS = MakeFS(DockUI.inspectorSelection, "caption", TH.textR, TH.textG, TH.textB, 0.92)
    selectionFS:SetPoint("LEFT", DockUI.inspectorSelection, "LEFT", 12, 0)
    selectionFS:SetPoint("RIGHT", DockUI.inspectorSelection, "RIGHT", -24, 0)
    selectionFS:SetJustifyH("LEFT")
    selectionFS:SetText("")

    local selectionChevron = MakeFS(DockUI.inspectorSelection, "micro", TH.mutedR, TH.mutedG, TH.mutedB, 0.82)
    selectionChevron:SetPoint("RIGHT", DockUI.inspectorSelection, "RIGHT", -10, 1)
    selectionChevron:SetText("v")

    row2Frame._inspectorSelection = DockUI.inspectorSelection
    row2Frame._inspectorSelectionFS = selectionFS

    -- The size action belongs to the selected frame. Resolve it at click time, just like Settings.
    local size = MakeBtn(row2Frame, "Size and position", 152, 28, "caption", function()
        if Selection.BlockHUDConfigLocked() then return end
        local key = CurrentFocusSelection()
        if Selection.HasFrameSize(key) and EM2.Popups.Open(key) then EM2.Movers.ClearGroup() end
    end)
    size:SetPoint("LEFT", DockUI.inspectorSelection, "RIGHT", 6, 0)
    DockUI.inspectorSize = size
    local view = MakeBtn(row2Frame, "Selected only", 118, 28, "caption", function()
        if Selection.BlockHUDConfigLocked() then return end
        EM2.Movers.SetSelectionOnly(not EM2.Movers.SelectionOnly())
    end)
    SetTip(view, "Dim the rest of the screen and edit only the selected frame. Your layout stays unchanged.")
    DockUI.inspectorView = view

    hintFS = MakeFS(row2Frame, "caption", TH.mutedR, TH.mutedG, TH.mutedB, 0.78)
    hintFS:SetPoint("RIGHT", row2Frame, "RIGHT", -16, 9)
    hintFS:SetWidth(300)
    hintFS:SetJustifyH("RIGHT")
    hintFS:SetText("")

    local groupHintFS = MakeFS(row2Frame, "caption", TH.textR, TH.textG, TH.textB, 0.96)
    groupHintFS:SetPoint("BOTTOMLEFT", row2Frame, "BOTTOMLEFT", 10, 4)
    groupHintFS:SetPoint("BOTTOMRIGHT", row2Frame, "BOTTOMRIGHT", -10, 4)
    groupHintFS:SetJustifyH("CENTER")
    groupHintFS:SetWordWrap(false)
    groupHintFS:SetText(HelpText("Shift-click to select multiple frames, then drag them together."))
    DockUI.groupHintFS = groupHintFS
end

local function BuildHistoryRow()
    DockUI.historyContainer = DockUI.PixelLayoutRegion(CreateFrame("Frame", nil, hudFrame))
    DockUI.historyContainer:SetSize(1, BTN_H2)
    DockUI.row2 = {}

    local historyItems
    DockUI.historyCluster, historyItems = AddCluster(DockUI.row2, DockUI.historyContainer, nil, BTN_H2 + 4, false)
    undoBtn = AddRowButton(historyItems, DockUI.historyCluster, "", BTN_H, BTN_H2, "caption", function()
        if EM2.Undo and EM2.Undo.DoUndo then
            EM2.Undo.DoUndo()
        else
            MSUF.Require("MSUF_EM_UndoUndo", CALLER)()
        end
        HUD.RefreshControls()
    end, "Undo the last MSUF change from Edit Mode or the in-game menu.")
    ExportPublic("MSUF_EditModeUndoBtn", undoBtn)
    AttachHistoryIcon(undoBtn, MEDIA .. "msuf_history_undo_red.png")

    redoBtn = AddRowButton(historyItems, DockUI.historyCluster, "", BTN_H, BTN_H2, "caption", function()
        if EM2.Undo and EM2.Undo.DoRedo then
            EM2.Undo.DoRedo()
        else
            MSUF.Require("MSUF_EM_UndoRedo", CALLER)()
        end
        HUD.RefreshControls()
    end, "Redo the last MSUF change from Edit Mode or the in-game menu.")
    ExportPublic("MSUF_EditModeRedoBtn", redoBtn)
    AttachHistoryIcon(redoBtn, MEDIA .. "msuf_history_redo_green.png")
    FinishCluster(DockUI.historyCluster, historyItems, BTN_H2 + 4, 0)

    LayoutClusterRow(DockUI.historyContainer, DockUI.row2)
end

local function AttachDockHovers()
    AttachDockHover(hudFrame)
    AttachDockHover(row2Frame)
    AttachDockHover(DockUI.grip)
    AttachDockHover(DockUI.logo)
    AttachDockHover(DockUI.contextBtn)
    AttachDockHover(exitBtn)
    AttachDockHover(cancelAllBtn)
    AttachDockHover(DockUI.positionBtn)
    AttachDockHover(DockUI.inspectorSelection)
    AttachDockHover(DockUI.inspectorSize)
    AttachDockHover(DockUI.inspectorView)
    for _, cluster in ipairs(DockUI.row1) do
        AttachDockHover(cluster)
        for _, item in ipairs(cluster._dockItems or {}) do AttachDockHover(item) end
    end
    for _, cluster in ipairs(DockUI.row2) do
        AttachDockHover(cluster)
        for _, item in ipairs(cluster._dockItems or {}) do AttachDockHover(item) end
    end
end

local function RestoreHUDKeyboardPropagation(frame)
    if not (frame and frame.SetPropagateKeyboardInput) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    frame._msufKbdPropagateSuppressed = nil
    frame:SetPropagateKeyboardInput(true)
end

local function HasHigherOrModalOverlayOpen()
    local popups = EM2.Popups
    if popups and popups.IsAnyOpen and popups.IsAnyOpen() then return true end
    local layoutDialog = EM2.BlizzardLayoutDialog
    if layoutDialog and layoutDialog.IsShown and layoutDialog:IsShown() then return true end
    local cf = MSUF.Optional("MSUF_EM2_CancelConfirm")
    if cf and cf.IsShown and cf:IsShown() then return true end
    local anchorPicker = MSUF.Optional("MSUF_AnchorPicker")
    if anchorPicker and anchorPicker.IsShown and anchorPicker:IsShown() then return true end
    local ui = MSUF.UI
    if ui and ui.HasOpenPrompt and ui.HasOpenPrompt() then return true end
    local menuFrame = MSUF.MSUF2 and MSUF.MSUF2.frame
    if menuFrame and menuFrame.IsShown and menuFrame:IsShown() then return true end
    return false
end

local function EnsureHUD()
    if hudFrame then return false end
    RefreshHUDTheme()
    DockUI.horizontalWidth = DOCK_HORIZONTAL_W

    BuildDockFrame()
    BuildDockHeader()
    BuildExitControls()

    --- Center controls: grouped by task so the HUD scans as Preview | Layout | Tools.
    DockUI.primaryContainer = DockUI.PixelLayoutRegion(CreateFrame("Frame", nil, hudFrame))
    DockUI.primaryContainer:SetSize(1, CLUSTER_H)
    DockUI.row1 = {}

    BuildPreviewCluster()
    BuildLayoutCluster()
    BuildToolsCluster()

    LayoutClusterRow(DockUI.primaryContainer, DockUI.row1)

    BuildInspectorRow()
    BuildHistoryRow()
    ApplyButtonRole(DockUI.positionBtn, "primary")
    AttachDockHovers()
    DockUI.AttachToolbar(hudFrame, row2Frame, ApplyDockLayout)
    if hudFrame.EnableKeyboard and hudFrame.SetScript then
        hudFrame:EnableKeyboard(true)
        if hudFrame.SetPropagateKeyboardInput then hudFrame:SetPropagateKeyboardInput(true) end
        hudFrame:SetScript("OnKeyDown", function(self, key)
            if InCombatLockdown and InCombatLockdown() then return end
            if GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() then
                RestoreHUDKeyboardPropagation(self)
                return
            end
            local handled = false
            local ctrl = IsControlKeyDown and IsControlKeyDown()
            if key == "ESCAPE" then
                if not HasHigherOrModalOverlayOpen() then
                    local picker = DockUI.framePicker
                    if EM2.OverlapPicker.IsOpen() then
                        EM2.OverlapPicker.Close()
                    elseif picker and picker.IsShown and picker:IsShown() then
                        HUD.CloseFramePicker()
                    elseif not EM2.Movers.ClearGroup() and EM2.State then
                        EM2.State.Exit("hud_escape")
                    end
                    handled = true
                end
            elseif ctrl and key == "Z" then
                if IsShiftKeyDown and IsShiftKeyDown() then
                    if redoBtn then redoBtn:Click() end
                elseif undoBtn then
                    undoBtn:Click()
                end
                handled = true
            elseif ctrl and key == "Y" then
                if redoBtn then redoBtn:Click() end
                handled = true
            end
            if self.SetPropagateKeyboardInput then
                self._msufKbdPropagateSuppressed = handled or nil
                self:SetPropagateKeyboardInput(not handled)
            end
            if handled and C_Timer and C_Timer.After then
                C_Timer.After(0, function() RestoreHUDKeyboardPropagation(self) end)
            end
        end)
        hudFrame:SetScript("OnKeyUp", function(self)
            if self._msufKbdPropagateSuppressed then RestoreHUDKeyboardPropagation(self) end
        end)
    end
    return true
end

local function SetLayoutEventsEnabled(enabled)
    if enabled and not DockUI.layoutEvents then
        DockUI.layoutEvents = DockUI.PixelLayoutRegion(CreateFrame("Frame", "MSUF_EM2_HUD_LayoutEvents"))
        DockUI.layoutEvents:SetScript("OnEvent", function()
            -- The frames take their new places in their own handlers of the same event.
            EM2.Ticker.RequestIdleSync()
            if InCombatLockdown and InCombatLockdown() then return end
            if hudFrame and hudFrame:IsShown() then
                ApplyDockLayout()
                DockUI.ScheduleLayoutSettle()
            else
                EM2.RefitPopups()
            end
        end)
    end
    local frame = DockUI.layoutEvents
    if not frame or frame._msufEnabled == (enabled == true) then return end
    frame._msufEnabled = enabled == true
    if enabled then
        frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
        frame:RegisterEvent("UI_SCALE_CHANGED")
    else
        frame:UnregisterEvent("DISPLAY_SIZE_CHANGED")
        frame:UnregisterEvent("UI_SCALE_CHANGED")
    end
end

function HUD.RefreshUnitSelector()
    HUD.RefreshControls()
end

local function RefreshHint(key, popupOpen)
    if hintFS then
        local now = GetTime and GetTime() or 0
        if InCombatLockdown and InCombatLockdown() then
            SetHint(HelpText("Combat locked"), TH.exitR, TH.exitG, TH.exitB, 0.95)
        elseif hudStatusText and hudStatusUntil and now <= hudStatusUntil then
            if hudStatusKind == "ok" then
                SetHint(hudStatusText, TH.okR, TH.okG, TH.okB, 0.95)
            elseif hudStatusKind == "warn" then
                SetHint(hudStatusText, TH.warnR, TH.warnG, TH.warnB, 0.95)
            else
                SetHint(hudStatusText, TH.onR, TH.onG, TH.onB, 0.95)
            end
        else
            hudStatusText, hudStatusKind, hudStatusUntil = nil, nil, nil
            SetHint(DefaultHintText(key, popupOpen), TH.mutedR, TH.mutedG, TH.mutedB, 1)
        end
    end
end

local function RefreshInspector(hasSize)
    local view, size = DockUI.inspectorView, DockUI.inspectorSize
    local width = row2Frame:GetWidth()
    local compact = width < 440 and hasSize
    local single = EM2.Movers.SelectionOnly()
    if DockUI.inspectorHasSize == hasSize and view.single == single and view.room == width then return end
    view.single, view.room, DockUI.inspectorHasSize = single, width, hasSize
    local labelWidth = DockUI.inspectorCompact and 145 or DockUI.inspectorLabelW
    local viewWidth = compact and 66 or 118
    local sizeWidth = hasSize and (compact and 132 or 152) or 0
    labelWidth = max(40, min(labelWidth, width - sizeWidth - viewWidth - 24))
    DockUI.inspectorSelection:SetWidth(labelWidth)
    size:SetShown(hasSize)
    if hasSize then
        size:SetWidth(sizeWidth)
        size._dot:SetWidth(sizeWidth - 8)
    end
    view:ClearAllPoints()
    view:SetPoint("LEFT", hasSize and size or DockUI.inspectorSelection, "RIGHT", 6, 0)
    view:SetWidth(viewWidth)
    view._dot:SetWidth(viewWidth - 8)
    local text = single and "Show all" or "Selected only"
    if compact then text = single and "All" or "Focus" end
    view._label:SetText(HelpText(text))
    SetActive(view, single)
    local remaining = DockUI.inspectorCompact and width - 20 or width - labelWidth - sizeWidth - viewWidth - 44
    hintFS:SetShown(remaining >= 110)
    hintFS:SetWidth(max(1, remaining))
end

-- Unit samples can sit inside the selected chat window. Pause only the
-- temporary preview, and respect an explicit click on Preview while focused.
local function UpdateSelectionPreview(key)
    local single = EM2.Movers.SelectionOnly()
    if not single and not DockUI.externalFocus then return end
    local entry = single and key and EM2.Registry.Get(key)
    local external = entry and entry.popupType == "external" or false
    if external == DockUI.externalFocus or not EM2.State.IsActive() or EM2.Util.IsConfigCombatLocked() then return end
    DockUI.externalFocus = external
    if external then
        DockUI.resumeUnitPreview = HUD.UnitPageActive()
        if not DockUI.resumeUnitPreview then return end
    elseif DockUI.resumeUnitPreview then
        DockUI.resumeUnitPreview = nil
    else
        return
    end
    if SetUnitPage(not external) then MSUF.Require("MSUF_SyncAllUnitPreviewsAsync", CALLER)() end
end

function HUD.RefreshControls(force)
    local visible = hudFrame and (force or hudFrame:IsShown())
    -- The movers stay on screen while the menu hides the toolbar or keeps it from being built.
    if not visible and not DockUI.menuPaused then return end
    local key, component, slot = CurrentFocusSelection()
    UpdateSelectionPreview(key)
    if visible then RefreshPreviewCluster() end
    if EM2.Movers and EM2.Movers.MarkSelection then
        local moverKey = key
        if component == "auras" and slot and EM2.Movers.GetAuraGroupAdapter then
            local adapter = EM2.Movers.GetAuraGroupAdapter()
            local auraUnit = MSUF.PublicGlobals.MSUF_EM2_ActiveAuraUnit or key
            local auraKey = adapter and adapter.KeyFor and adapter.KeyFor(auraUnit, slot)
            if auraKey then moverKey = auraKey end
        end
        EM2.Movers.MarkSelection(moverKey)
    end
    if not visible then return end
    --- The toolbar names the selection only; its numbers are the open popup's fields.
    local text = SelectionValues(key, component, slot)
    if selectionLastText ~= text then
        selectionFS:SetText(text)
        selectionLastText = text
    end
    RefreshDockContext(key)
    local popupOpen = EM2.Popups.IsAnyOpen()
    RefreshInspector(Selection.HasFrameSize(key) and not popupOpen)
    --- Keep the open list's highlight on whatever is selected now, even when the
    --- selection changed through a mover click instead of the list itself.
    HUD.RefreshFramePicker()
    RefreshHint(key, popupOpen)
    if alphaFS and EM2.Grid then
        local value = floor(EM2.Grid.GetBgAlpha() * 100 + 0.5)
        if force or alphaFS._msufValue ~= value then
            alphaFS._msufValue = value
            alphaFS:SetText(string.format(HelpText("Backdrop %d%%"), value))
        end
    end
    if stepFS and EM2.Grid then
        local enabled = not EM2.Grid.GetEnabled or EM2.Grid.GetEnabled()
        local value = floor(EM2.Grid.GetGridStep())
        if force or stepFS._msufValue ~= value then
            stepFS._msufValue = value
            stepFS:SetText(string.format(HelpText("Grid %d"), value))
        end
        if gridWidget._msufEnabled ~= enabled then
            gridWidget._msufEnabled = enabled
            local r, g, b = TH.okR, TH.okG, TH.okB
            if not enabled then r, g, b = TH.exitR, TH.exitG, TH.exitB end
            local base = gridWidget._msufHoverAccentActive and gridWidget._msufHoverAccentBase
            if base then
                base[1], base[2], base[3], base[4] = r, g, b, 0.95
            else
                stepFS:SetTextColor(r, g, b, 0.95)
            end
            gridWidget._stateBg:SetColorTexture(r, g, b, enabled and 0.18 or 0.20)
        end
    end
    if snapToggle and EM2.Snap then SetActive(snapToggle, EM2.Snap.IsEnabled()) end
    local selectedCfg = key and EM2.Registry and EM2.Registry.Get and EM2.Registry.Get(key) or nil
    local external = selectedCfg and selectedCfg.externalPublicElement == true and EM2.ExternalElements or nil
    --- Reset mirrors the open popup's "Reset position"; greyed, its tooltip says why.
    local resetKind, _, resetReason = ResetTarget()
    SetControlEnabled(resetBtn, resetKind ~= nil)
    resetBtn._msufTipText = resetReason or RESET_TIP
    SetControlEnabled(settingsBtn, key ~= nil and (not external
        or (external.CanOpenSettings and external.CanOpenSettings(key))))
    RegisterPreviewAnimationRefreshOwner()
    if previewBtn then SetActive(previewBtn, HUD.UnitPageActive()) end
    if previewAnimBtn then
        -- 20 Hz during a drag: require the preview-animation getter once and keep it.
        local isAnimationEnabled = HUD._previewAnimationEnabledGetter
        if not isAnimationEnabled then
            isAnimationEnabled = MSUF.Require("MSUF_IsPreviewAnimationEnabled", CALLER)
            HUD._previewAnimationEnabledGetter = isAnimationEnabled
        end
        local active = isAnimationEnabled() == true
        SetActive(previewAnimBtn, active)
    end
    if cdmBtn then
        local db = MSUF_DB
        local general = db and db.general
        local providerId, providerLabel = HUD.AutomaticCooldownProvider()
        local detected = providerId ~= nil
        local verticalDock = IsVerticalDock(EnsureDockState().dock)
        local providerAnchorText = detected
            and (verticalDock and providerLabel or string.format(HelpText("%s Anchor"), providerLabel))
            or HelpText("Cooldown Manager")
        if force or cdmBtn._msufProviderAnchorText ~= providerAnchorText then
            cdmBtn._msufProviderAnchorText = providerAnchorText
            if cdmBtn._label and cdmBtn._label.SetText then cdmBtn._label:SetText(providerAnchorText) end
        end
        if force or cdmBtn._msufAutomaticProviderId ~= providerId then
            cdmBtn._msufAutomaticProviderId = providerId
            cdmBtn._msufTipText = detected
                and string.format(L["%s found. Attach all unit frames to it, or detach them again."], providerLabel)
                or L[COOLDOWN_TIP]
        end
        SetActive(cdmBtn, HUD.CooldownAnchorEnabled(general))
    end
    RefreshAnchorButton(force)
    if auraBtn then
        local db = MSUF_DB
        local a2 = db and db.auras3
        local sh = a2 and a2.shared
        SetActive(auraBtn, sh and sh.showInEditMode and HUD.UnitPageActive())
    end
    SetHistoryEnabled(undoBtn, EM2.Undo and EM2.Undo.CanUndo())
    SetHistoryEnabled(redoBtn, EM2.Undo and EM2.Undo.CanRedo())
    if DockUI.positionPopup and DockUI.positionPopup:IsShown() then RefreshPositionPopup() end
end

-- Leave the edit session, its undo stack, selection and preview state intact while the menu owns the screen.
function HUD.SetMenuVisible(visible)
    if visible then
        if not hudFrame or not hudFrame:IsShown() then return end
        DockUI.menuPaused = true
        if DockUI.groupList then DockUI.groupList:Hide() end
        if DockUI.drag then StopDockDrag() end
        if DockUI.tooltipRestoreLevel ~= nil then DockUI.ReleaseTooltip() end
        HUD.CloseFramePicker()
        if DockUI.positionPopup then DockUI.positionPopup:Hide() end
        RestoreHUDKeyboardPropagation(hudFrame)
        row2Frame:Hide()
        hudFrame:Hide()
        DockUI.StopDockIntro()
        DockUI.CancelAutoHide()
    elseif DockUI.menuPaused then
        DockUI.menuPaused = nil
        if EM2.State.IsActive() and not EM2.Util.IsConfigCombatLocked() then HUD.Show() end
    end
end

function HUD.Show()
    if DockUI.menuPaused then return true end
    if InCombatLockdown and InCombatLockdown() then return false end
    SetLayoutEventsEnabled(true)
    local menuFrame = MSUF.MSUF2 and MSUF.MSUF2.frame
    if menuFrame and menuFrame:IsShown() then
        DockUI.menuPaused = true
        HUD.RefreshControls()
        return true
    end
    -- A new HUD session re-resolves the optional cooldown getters (HUD_Selection).
    HUD.ResolveCooldownGetters()
    EnsureHUD()
    --- Only a real entry animates.  The group-frame bridge wraps HUD.Show and
    --- calls it again while the toolbar is already on screen, which must not
    --- replay the slide.
    local entering = not hudFrame:IsShown()
    RestoreHUDKeyboardPropagation(hudFrame)
    hudFrame:Show()
    if row2Frame then
        row2Frame:Show()
    end
    RefreshPreviewCluster(true)
    ApplyDockLayout(true)
    DockUI.ScheduleLayoutSettle()
    selectionLastText = nil
    HUD.RefreshControls(true)
    SetDockExpanded(true)
    if entering then DockUI.ArmDockIntro() end
    if EnsureDockState().autoHide then ScheduleDockAutoHide() end
    return true
end

function HUD.Hide()
    DockUI.menuPaused = nil
    DockUI.externalFocus, DockUI.resumeUnitPreview = nil, nil
    if DockUI.tooltipRestoreLevel ~= nil then DockUI.ReleaseTooltip() end
    if DockUI.drag then StopDockDrag() end
    local cf = MSUF.Optional("MSUF_EM2_CancelConfirm")
    if cf then
        cf:Hide()
    end
    SetLayoutEventsEnabled(false)
    if row2Frame then
        row2Frame:Hide()
    end
    if hudFrame then
        RestoreHUDKeyboardPropagation(hudFrame)
        hudFrame:Hide()
    end
    --- Stop after hiding so completion cannot schedule more dock work.
    DockUI.StopDockIntro()
    if DockUI.positionPopup then DockUI.positionPopup:Hide() end
    HUD.CloseFramePicker()
    local picker = MSUF.Optional("MSUF_AnchorPicker")
    if picker and picker._onPick == PickGlobalAnchor then picker:Hide() end
    DockUI.CancelAutoHide()
end

function HUD.IsShown() return hudFrame and hudFrame:IsShown() or false end

local function MSUF_EM2_SetHUDStatus(text, kind, seconds)
    return HUD.SetStatus(text, kind, seconds)
end
ExportPublic("MSUF_EM2_SetHUDStatus", MSUF_EM2_SetHUDStatus)
