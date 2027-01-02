-- Window: Chrome responsibility.
local addonName, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.WindowParts
local L = Parts.L
local ApplyMenuFramePriority = Parts.ApplyMenuFramePriority
local ApplyMenuFrameScale = Parts.ApplyMenuFrameScale
local ApplyScrollMetrics = Parts.ApplyScrollMetrics
local ApplyWindowResizeBounds = Parts.ApplyWindowResizeBounds
local BuildNav = Parts.BuildNav
local C_Timer = Parts.C_Timer
local RawCTimer = MSUF.Optional("C_Timer") or C_Timer
local EffectiveMenuScale = Parts.EffectiveMenuScale
local EnsurePersistentMenuState = Parts.EnsurePersistentMenuState
local FEEDBACK_COLOR_KEYS = Parts.FEEDBACK_COLOR_KEYS
local FILE = Parts.FILE
local HISTORY_STRIP_GAP, HISTORY_STRIP_H = Parts.HISTORY_STRIP_GAP, Parts.HISTORY_STRIP_H
local BuildHistoryStrip = M.BuildHistoryStrip
local BuildHeaderSearch = M.BuildHeaderSearch
--- One shared accessor, MSUF.GetAddonVersion from Game/Shared/Initialize.lua:
--- the core resolves it once from the TOC this client loaded, so the Options
--- package never reports its own "## Version" here.
local GetAddonVersion = MSUF.Require("GetAddonVersion", FILE, MSUF)
local RefreshMenuFramePriority = M.RefreshMenuFramePriority
local MENU_SCALE_MAX_PERCENT = Parts.MENU_SCALE_MAX_PERCENT
local MENU_SCALE_MIN_PERCENT = Parts.MENU_SCALE_MIN_PERCENT
local MENU_SCALE_REFERENCE = Parts.MENU_SCALE_REFERENCE
local MENU_SCALE_STEP_PERCENT = Parts.MENU_SCALE_STEP_PERCENT
local MenuScaleFitPercent = Parts.MenuScaleFitPercent
local MaximizeSlashMenuWindow = Parts.MaximizeSlashMenuWindow
local MenuRuntime = Parts.MenuRuntime
local MenuScalePercent = Parts.MenuScalePercent
local MenuScaleValue = Parts.MenuScaleValue
local MinimizeSlashMenuWindow = Parts.MinimizeSlashMenuWindow
local NAV_W = Parts.NAV_W
local PixelLayoutRegion = Parts.PixelLayoutRegion
local QueueVisiblePageLayoutSettle = Parts.QueueVisiblePageLayoutSettle
local ReadSavedWindowSize = Parts.ReadSavedWindowSize
local RestoreMinimizedSlashMenu = Parts.RestoreMinimizedSlashMenu
local RefreshSearchResultsPage = Parts.RefreshSearchResultsPage
local RefreshWindowMetrics = Parts.RefreshWindowMetrics
local RequestBossPagePreviewForKey = Parts.RequestBossPagePreviewForKey
local RequestGroupPagePreviewForKey = Parts.RequestGroupPagePreviewForKey
local ResetBossPagePreviewCache = Parts.ResetBossPagePreviewCache
local ResetStatusIndicatorTestModeOnMenuExit = Parts.ResetStatusIndicatorTestModeOnMenuExit
local ResetWindowState = Parts.ResetWindowState
local SavePersistentMenuState = Parts.SavePersistentMenuState
local SetCachedText = Parts.SetCachedText
local SetWindowMetrics = Parts.SetWindowMetrics
local SyncBossPagePreviewForKey = Parts.SyncBossPagePreviewForKey
local T = Parts.T
local W = Parts.W
local WINDOW_FOOTER_H = Parts.WINDOW_FOOTER_H
local WINDOW_H = Parts.WINDOW_H
local WINDOW_W = Parts.WINDOW_W
local WindowDragStartAllowed = Parts.WindowDragStartAllowed
local floor = Parts.floor
local max = Parts.max
local min = Parts.min

-- Edit Mode parks the window in the same bar as the minimize button.
local IsEditModeActive = M.IsMSUFEditModeActive
local IsEditModeCombatLocked = M.IsEditModeCombatLocked
local function RefreshDashboardEditModeButton()
    local active = IsEditModeActive()
    local combatLocked = IsEditModeCombatLocked() and true or false
    local buttons = { M.dashboardEditModeButton, M.dashboardToolbarEditModeButton }
    for i = 1, #buttons do
        local btn = buttons[i]
        if btn then
            if active then
                btn:SetText(L.editModeOn, true)
            elseif combatLocked then
                btn:SetText(L.editModeOffCombat, true)
            else
                btn:SetText(L.editModeOff, true)
            end
            T.FitButtonWidth(btn, 152)
            if btn.SetEnabled then btn:SetEnabled(active or not combatLocked) end
            if btn.SetActive then btn:SetActive(active) end
        end
    end
end
-- The unit whose page is open, so that Edit Mode started from the toolbar
-- lands on that frame instead of always on the player frame.
local EDITABLE_GROUP_SCOPES = { party = true, raid = true, mythicraid = true, priority = true }
function M.ActiveEditUnitKey()
    if M.activeKey == "uf_editor" then
        local ui = M.cache and M.cache.uf_editor and M.cache.uf_editor.editorUI
        if ui and ui.scope and ui.scope ~= "all frames" then return ui.scope end
    elseif M.activeKey == "gf_editor" then
        local ui = M.cache and M.cache.gf_editor and M.cache.gf_editor.editorUI
        if ui and ui.scope and EDITABLE_GROUP_SCOPES[ui.scope] then return "gf_" .. ui.scope end
    end
    local unitPage = M.UnitPage
    local page = unitPage and unitPage.UNIT_PAGES[M.activeKey]
    return page and page.unit or nil
end
-- Once the menu is parked, the element it was editing lights up once on its own mover: the open page's frame, or the Suite element
-- its page handed over. A page without one (All frames, a Suite page's shared tab) lights nothing, nor does combat or a restore.
local TARGET_FLASH = { alpha = 0.6, duration = 1.1 }
local function EditTargetKey(em)
    local key = em.State.GetUnitKey()
    if not key or key == M.ActiveEditUnitKey() then return key end
    local record, id = em.ExternalElements.GetRecord(key), tostring(M.activeKey):match("^suite_(.+)$")
    return record and id and record.owner == "MSUFSuite." .. id and key or nil
end
-- The window's OnHide: the end of the glide into the bar. It takes the target whatever happens, so none waits for a later hide.
local function FlashEditTarget(frame)
    local key = frame._msuf2EditTarget
    if not key then return end
    frame._msuf2EditTarget = nil
    if IsEditModeCombatLocked() or not (frame._msuf2EditModeParked and frame._msuf2Minimized and IsEditModeActive()) then return end
    local em = MSUF.Require("MSUF_EM2", FILE)
    local mover = em.State.GetUnitKey() == key and em.Movers.Get(key)
    if mover and mover:IsVisible() then T.PlayNeonFlash(mover, "info", TARGET_FLASH) end
end
-- Edit Mode started from the toolbar or Move on screen parks the window in its
-- minimized bar, so the frames are free to drag, and the window returns when Edit Mode ends.
function M.ParkMenuForEditMode(onMoversReady)
    local frame = M.frame
    if not (frame and frame:IsShown() and IsEditModeActive()) or frame._msuf2Minimized then return false end
    if not MinimizeSlashMenuWindow(frame) then return false end
    frame._msuf2EditModeParked = true
    -- Reduced motion hides the window at once: then there is no effect to wait for.
    local em = MSUF.Optional("MSUF_EM2")
    if em and em.Movers then em.Movers.onEntry = onMoversReady end
    frame._msuf2EditTarget = frame:IsShown() and em and EditTargetKey(em) or nil
    return true
end
-- A window the player restored, minimized again or closed in between is left
-- alone, and nothing reopens on the frame that starts combat. Deferring the
-- restore by one frame lets State.Exit finish its runtime teardown before the
-- menu glides back open, preventing both exit-frame hitching and skipped frames.
local function ReturnMenuAfterEditMode(frame)
    if not frame._msuf2EditModeParked or IsEditModeActive() then return false end
    if not frame._msuf2Minimized or M.IsConfigCombatLocked() then
        frame._msuf2EditModeParked = nil
        return false
    end
    local function RunRestore()
        if not (frame and frame._msuf2EditModeParked) then return end
        if IsEditModeActive() then return end
        local parked = frame._msuf2Minimized
        frame._msuf2EditModeParked = nil
        if parked and not frame._msuf2Closing and not M.IsConfigCombatLocked() then
            RestoreMinimizedSlashMenu(frame)
        end
    end
    if RawCTimer and RawCTimer.After then
        RawCTimer.After(0, RunRestore)
    else
        RunRestore()
    end
    return true
end
local editModeUIHooked = false
local function EnsureEditModeUIHook()
    if editModeUIHooked then return end
    local register = MSUF.Require("MSUF_RegisterAnyEditModeListener", FILE)
    register(function(active)
        RefreshMenuFramePriority()
        local frame = M.frame
        if frame and ReturnMenuAfterEditMode(frame) then return end
        -- A hidden or parking/minimized window repaints its Edit Mode buttons on restore.
        if not (frame and frame:IsShown()) or frame._msuf2Minimized then return end
        if frame.RefreshStatus then frame:RefreshStatus() end
        M.RequestOrRefresh(nil, "edit-mode-ui")
        -- Edit Mode stopped the shared test cast even if the restored page still owns the same unit.
        local restart = active == false and M.activeKey == "frame_defaults"
            and MSUF.PublicGlobals.MSUF2_CastbarPagePreviewUnit ~= nil and not M.IsConfigCombatLocked()
        RequestBossPagePreviewForKey(M.activeKey, restart)
        RequestGroupPagePreviewForKey(M.activeKey)
    end)
    editModeUIHooked = true
end
local function BuildWindowShell()
    EnsurePersistentMenuState()
    SetWindowMetrics(ReadSavedWindowSize())
    local WINDOW_W, WINDOW_H = Parts.WindowSize()
    local f = T.Panel(UIParent, "MSUF2_Window", T.colors.glassShell or T.colors.bg, T.colors.border)
    T.ApplySurface(f, "shell")
    f:SetSize(WINDOW_W, WINDOW_H)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    ApplyMenuFramePriority(f)
    f:EnableMouse(true)
    f:SetMovable(true)
    if f.SetResizable then f:SetResizable(true) end
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    ApplyWindowResizeBounds(f)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if WindowDragStartAllowed(self) then self:_msuf2BeginWindowDrag() end
    end)
    f:SetScript("OnDragStop", function(self) self:_msuf2FinishWindowDrag(true) end)
    f:SetScript("OnSizeChanged", function(self)
        if self._msuf2LiveResizing then
            self._msuf2ResizeMetricsDirty = true
            return
        end
        if self._msuf2WindowLayoutAnim then
            -- Raw animation geometry changes every render frame. Responsive
            -- metrics and preview layout commit once in the onFinished rebuild;
            -- recalculating them here makes the preview visibly chase the shell.
            return
        end
        RefreshWindowMetrics(self)
        ApplyScrollMetrics()
    end)
    f:Hide()
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "MSUF2_Window") end
    local title = T.Font(f, "GameFontDisableSmall", "MSUF", T.colors.accent)
    title:SetPoint("TOPLEFT", T.spacing.md, -T.spacing.sm)
    title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -112, -T.spacing.sm)
    title:SetJustifyH("LEFT")
    title:SetAlpha(0.82)
    f.title = title
    local subtitle = T.Font(f, "GameFontDisableSmall", "", T.colors.muted)
    subtitle:SetPoint("TOPRIGHT", f, "TOPRIGHT", -112, -16)
    subtitle:SetJustifyH("RIGHT")
    subtitle:Hide()
    f.subtitle = subtitle
    local windowControls = M.CreateWindowControlGroup(f, 3)
    if windowControls._msuf2CaptionGroup then
        windowControls:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -3)
    else
        -- The segmented strip extends 3 units past the hit area. Leave 8 units of outer spacing.
        windowControls:SetPoint("TOPRIGHT", f, "TOPRIGHT", -11, -7)
    end
    f.windowControls = windowControls
    local function AddControl(anchor, anchorPoint, kind, tooltipTitle, tooltipText, segment, onClick, path, label, meta)
        local btn = M.CreateWindowControlButton(windowControls, kind, tooltipTitle, tooltipText, segment)
        btn:SetPoint("TOPRIGHT", anchor, anchorPoint, 0, 0)
        btn:SetScript("OnClick", onClick)
        meta.historyMode = "none"
        M.RegisterMenuChromeControl(btn, path, label, "action", meta)
        return btn
    end
    local close = AddControl(windowControls, "TOPRIGHT", "close", "Close", "Close the MSUF menu window.", 3,
        function() M.HideSlashMenuAndMinibar(f) end, "window.close", "Close MSUF menu", {
            actionKey = "menu_window_close",
            help = "Closes the MSUF menu window, including its minimized bar.",
        })
    if M.minimizedBar and M.minimizedBar.closeButton and M.MarkRuntimeControlComponent then
        M.MarkRuntimeControlComponent(M.minimizedBar.closeButton, close)
    end
    f.closeButton = close
    local maximize = AddControl(close, "TOPLEFT", "maximize", "Maximize", "Maximize or restore the MSUF menu window.", 2,
        function() MaximizeSlashMenuWindow(f) end, "window.maximize", "Maximize MSUF menu", {
            actionKey = "menu_window_maximize",
            help = "Maximizes the MSUF menu window; the same title-bar button restores it when maximized.",
            command = {
                kind = "button",
                historyMode = "none",
                set = function()
                    if f._msuf2WindowState == "maximized" then return false end
                    return MaximizeSlashMenuWindow(f)
                end,
            },
        })
    f.maximizeButton = maximize
    f.minimizeButton = AddControl(maximize, "TOPLEFT", "minimize", "Minimize", "Collapse the MSUF menu to a small taskbar-style bar.", 1,
        function() MinimizeSlashMenuWindow(f) end, "window.minimize", "Minimize MSUF menu", {
            actionKey = "menu_window_minimize",
            help = "Minimizes the MSUF menu to its compact draggable bar.",
        })
    return { frame = f }
end

local function CreateMenuScaleControl(f)
    local control = T.Panel(f, nil, T.colors.glassStatus or T.colors.header, T.colors.borderSoft)
    T.ApplySurface(control, "status")
    control:SetSize(190, 22)
    control:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -28, 4)
    control:SetFrameLevel(f:GetFrameLevel() + 20)
    control:EnableMouse(true)

    local label = T.Font(control, "GameFontDisableSmall", "", T.colors.muted)
    label:SetPoint("LEFT", control, "LEFT", 8, 0)
    label:SetWidth(76)
    label:SetJustifyH("LEFT")

    local slider = PixelLayoutRegion(CreateFrame("Slider", nil, control))
    slider:SetPoint("LEFT", label, "RIGHT", 6, 0)
    slider:SetPoint("RIGHT", control, "RIGHT", -8, 0)
    slider:SetHeight(20)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(MENU_SCALE_MIN_PERCENT, MENU_SCALE_MAX_PERCENT)
    slider:SetValueStep(MENU_SCALE_STEP_PERCENT)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    if slider.SetStepsPerPage then slider:SetStepsPerPage(0) end
    -- Keep the Slider display-only so native CSimpleSlider drag never fights our
    -- cursor-follow drag; the overlay frame owns all pointer input.
    if slider.EnableMouse then slider:EnableMouse(false) end
    if slider.EnableMouseWheel then slider:EnableMouseWheel(false) end
    slider._msuf2CursorDrag = true
    T.StyleSlider(slider)
    local hit = CreateFrame("Frame", nil, slider)
    hit:SetAllPoints(slider)
    hit:SetFrameLevel(slider:GetFrameLevel() + 1)
    hit:EnableMouse(true)
    if hit.EnableMouseWheel then hit:EnableMouseWheel(true) end
    if hit.SetPropagateMouseWheel then hit:SetPropagateMouseWheel(false) end
    return control, label, slider, hit
end

local function SliderCursorPercent(slider, Percent)
    if not (GetCursorPosition and slider.GetLeft and slider.GetWidth) then return nil end
    local left, width = slider:GetLeft(), slider:GetWidth()
    if not left or not width or width <= 0 then return nil end
    local scale = (slider.GetEffectiveScale and slider:GetEffectiveScale()) or 1
    if not scale or scale == 0 then scale = 1 end
    -- Inverse of T.SliderThumbX so the thumb tracks directly under the cursor.
    local inset = T.SLIDER_THUMB_INSET or 9
    local fraction = ((tonumber((GetCursorPosition())) or 0) / scale - left - inset) / max(1, width - 2 * inset)
    if fraction < 0 then fraction = 0 elseif fraction > 1 then fraction = 1 end
    return Percent(MENU_SCALE_MIN_PERCENT + ((MENU_SCALE_MAX_PERCENT - MENU_SCALE_MIN_PERCENT) * fraction))
end

local function WireMenuScaleControl(f, control, label, slider, hit, Percent, Refresh, Commit, UpdateVisual)
    local tooltip = "Scales only the MSUF menu. Drag and release the slider, or scroll to adjust the size."
    M.AddTooltip(control, "MSUF Menu Scale", tooltip, { hook = true, owner = "ANCHOR_TOP" })
    M.AddTooltip(slider, "MSUF Menu Scale", tooltip, { hook = true, owner = "ANCHOR_TOP" })
    M.AddTooltip(hit, "MSUF Menu Scale", tooltip, { hook = true, owner = "ANCHOR_TOP" })
    M.RegisterMenuChromeControl(slider, "window.menu-scale", "MSUF Menu Scale", "setting", {
        kind = "slider",
        settingKey = "general.slashMenuScale",
        historyMode = "none",
        help = "Reads and applies the MSUF configuration-menu scale percentage directly.",
        command = {
            kind = "slider", min = MENU_SCALE_MIN_PERCENT, max = MENU_SCALE_MAX_PERCENT,
            step = MENU_SCALE_STEP_PERCENT, percentIsValue = true, historyMode = "none",
            get = function()
                local g = M.GetGeneralDB and M.GetGeneralDB()
                return Percent(MenuScalePercent(type(g) == "table" and g.slashMenuScale or MENU_SCALE_REFERENCE))
            end,
            set = function(value)
                slider:SetValue(Percent(value))
                return Commit(slider:GetValue())
            end,
            refresh = Refresh,
        },
    })
    control.slider, control.label, control.Refresh, control.sliderHit = slider, label, Refresh, hit
    f.menuScaleControl, f.menuScaleSlider = control, slider
    f.RefreshMenuScaleControl = Refresh
    Refresh()
end

local function InstallMenuScaleControl(f)
    if not (f and T) then return end
    local control, label, slider, hit = CreateMenuScaleControl(f)

    local function Percent(value)
        local pct, top = tonumber(value) or 100, MenuScaleFitPercent()
        if pct < MENU_SCALE_MIN_PERCENT then pct = MENU_SCALE_MIN_PERCENT
        elseif pct > top then pct = top end
        return floor((pct / MENU_SCALE_STEP_PERCENT) + 0.5) * MENU_SCALE_STEP_PERCENT
    end
    local function SetValueSilently(value)
        slider._msuf2Refreshing = true
        slider:SetValue(value)
        slider._msuf2Refreshing = nil
    end
    local function UpdateVisual(value)
        local pct = Percent(value or slider:GetValue())
        -- One translated format; the raw setter keeps every percentage out of
        -- the locale-key tracking (Theme FontSetText).
        T.SetTranslatedText(label, M.Format("Menu %d%%", pct))
        local fill = slider._msufFill
        if fill then
            local span = MENU_SCALE_MAX_PERCENT - MENU_SCALE_MIN_PERCENT
            local fraction = span > 0 and ((pct - MENU_SCALE_MIN_PERCENT) / span) or 0
            fill:SetWidth(max(1, T.SliderThumbX(slider, fraction) - 1))
        end
        if slider._msuf2UpdateThumb then slider:_msuf2UpdateThumb() end
    end
    slider._msuf2UpdateFill = function(self) UpdateVisual(self:GetValue()) end

    local function Refresh()
        local g = M.GetGeneralDB and M.GetGeneralDB()
        local pct = Percent(MenuScalePercent(type(g) == "table" and g.slashMenuScale or MENU_SCALE_REFERENCE))
        SetValueSilently(pct)
        UpdateVisual(pct)
    end
    local function Commit(value)
        local g = M.GetGeneralDB and M.GetGeneralDB()
        if type(g) ~= "table" then return false end
        local pct = Percent(value or slider:GetValue())
        g.slashMenuScale = MenuScaleValue(pct)
        if ApplyMenuFrameScale then
            ApplyMenuFrameScale(f)
        elseif f.SetScale then
            f:SetScale(EffectiveMenuScale(g.slashMenuScale))
            ApplyWindowResizeBounds(f)
        end
        Refresh()
        if M.RefreshDashboardMenuScale then M.RefreshDashboardMenuScale() end
        return true
    end
    -- Keep the preview local until release so external writes cannot flicker mid-drag.
    local dragValue
    local function SetValueFromCursor()
        local target = SliderCursorPercent(slider, Percent)
        if target == nil then return false end
        dragValue = target
        if target ~= tonumber(slider:GetValue()) then
            SetValueSilently(target)
            UpdateVisual(target)
        end
        return true
    end
    local function StopDrag(cancel)
        if M.stopSliderDrag == StopDrag then M.stopSliderDrag = nil end
        slider._msuf2MenuScaleDragging, slider._msuf2SliderActive, dragValue = nil, nil, nil
        slider:SetScript("OnUpdate", nil)
        if cancel == true then
            T.StyleSlider(slider)
            Refresh()
        end
    end
    local function FinishDrag(self, button)
        if not self._msuf2MenuScaleDragging or button and button ~= "LeftButton" then return end
        SetValueFromCursor()
        local target = dragValue
        StopDrag()
        T.StyleSlider(self)
        Commit(target or self:GetValue())
    end
    local function FollowScaleCursor(self)
        if not self._msuf2MenuScaleDragging then return self:SetScript("OnUpdate", nil) end
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then return FinishDrag(self) end
        SetValueFromCursor()
    end
    local function BeginDrag(self, button)
        if button and button ~= "LeftButton" then return end
        self._msuf2MenuScaleDragging, self._msuf2SliderActive = true, true
        M.stopSliderDrag = StopDrag
        if not SetValueFromCursor() then
            Refresh()
            dragValue = Percent(self:GetValue())
        end
        T.StyleSlider(self)
        self:SetScript("OnUpdate", FollowScaleCursor)
    end
    local function OnScaleWheel(_, delta)
        if not delta or delta == 0 then return end
        local step = MENU_SCALE_STEP_PERCENT
        slider:SetValue(Percent((tonumber(slider:GetValue()) or 100) + (delta > 0 and step or -step)))
        Commit(slider:GetValue())
    end

    slider:HookScript("OnValueChanged", function(self, value)
        if self._msuf2Refreshing then return end
        if self._msuf2MenuScaleDragging then
            if dragValue ~= nil and tonumber(self:GetValue()) ~= dragValue then SetValueSilently(dragValue) end
            UpdateVisual(dragValue)
            return
        end
        UpdateVisual(value)
    end)
    slider:SetScript("OnMouseDown", BeginDrag)
    slider:SetScript("OnMouseUp", FinishDrag)
    slider:SetScript("OnMouseWheel", OnScaleWheel)
    hit:SetScript("OnMouseDown", function(_, button) BeginDrag(slider, button) end)
    hit:SetScript("OnMouseUp", function(_, button) FinishDrag(slider, button) end)
    hit:SetScript("OnEnter", function()
        slider._msuf2SliderHovered = true
        T.StyleSlider(slider)
    end)
    hit:SetScript("OnLeave", function()
        slider._msuf2SliderHovered = nil
        T.StyleSlider(slider)
    end)
    hit:SetScript("OnMouseWheel", OnScaleWheel)
    control:EnableMouseWheel(true)
    control:SetScript("OnMouseWheel", OnScaleWheel)
    slider:HookScript("OnHide", StopDrag)
    WireMenuScaleControl(f, control, label, slider, hit, Percent, Refresh, Commit, UpdateVisual)
end

-- Same links as the dashboard support card, parked in the free bottom-left
-- corner of the footer band: faint until hovered so the chrome stays quiet.
-- The marks keep their colors at rest -- at 14px the brand color is the only
-- thing that tells them apart, so desaturating them on top of the low alpha
-- left five identical gray blobs. Anchored to the nav rail so the row lines up
-- with the nav buttons above it, and centered in the 30px band so it shares a
-- baseline with the menu-scale control on the right.
local SUPPORT_STRIP_NAV_INSET = 8 -- mirrors NAV_ITEM_X in MSUF_Menu2_NavRail
local function InstallSupportLinkStrip(f)
    if not (f and type(CreateFrame) == "function") then return end
    if f.supportLinkStrip then return end
    local iconDir = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Masks\\"
    local links = {
        { texture = "Discord.png", title = "Discord", tooltip = "Copy Discord Link", url = "https://discord.gg/2Gf9b2Wprz" },
        { texture = "Patreon.png", title = "Patreon", tooltip = "Click to copy the Patreon support link.",
            url = "https://www.patreon.com/cw/MidnightSimpleUnitframes" },
        { texture = "PayPal.png", title = "PayPal", tooltip = "Click to copy the PayPal support link.",
            url = "https://www.paypal.com/ncp/payment/H3N2P87S53KBQ" },
        { texture = "Ko-Fi.png", title = "Ko-fi", tooltip = "Click to copy the Ko-fi link.", url = "https://ko-fi.com/midnightsimpleunitframes#linkModal" },
        { texture = "GitHub.png", title = "GitHub", tooltip = "Click to copy the GitHub repository link.",
            url = "https://github.com/Mapkov2/MidnightSimpleUnitFrames" },
    }
    local size, gap, idleAlpha = 14, 7, 0.45
    local strip = PixelLayoutRegion(CreateFrame("Frame", nil, f))
    strip:SetSize((#links * size) + ((#links - 1) * gap), size)
    local rail = f.nav
    if rail then
        strip:SetPoint("TOPLEFT", rail, "BOTTOMLEFT", SUPPORT_STRIP_NAV_INSET, -floor((WINDOW_FOOTER_H - size) * 0.5))
    else
        strip:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16 + SUPPORT_STRIP_NAV_INSET, floor((WINDOW_FOOTER_H - size) * 0.5))
    end
    strip:SetFrameLevel(f:GetFrameLevel() + 20)
    local previous
    for i = 1, #links do
        local data = links[i]
        local btn = PixelLayoutRegion(CreateFrame("Button", nil, strip))
        btn:SetSize(size, size)
        if previous then
            btn:SetPoint("LEFT", previous, "RIGHT", gap, 0)
        else
            btn:SetPoint("LEFT", strip, "LEFT", 0, 0)
        end
        local icon = PixelLayoutRegion(btn:CreateTexture(nil, "ARTWORK"))
        icon:SetAllPoints()
        icon:SetTexture(iconDir .. data.texture)
        icon:SetAlpha(idleAlpha)
        btn:SetScript("OnEnter", function() icon:SetAlpha(1) end)
        btn:SetScript("OnLeave", function() icon:SetAlpha(idleAlpha) end)
        btn:SetScript("OnClick", function()
            MSUF.Require("MSUF_ShowCopyLink", "Shell/Menu2/MSUF_Menu2_Window.lua")(data.title, data.url)
        end)
        M.AddTooltip(btn, data.title, data.tooltip, { hook = true, owner = "ANCHOR_TOP" })
        previous = btn
    end
    f.supportLinkStrip = strip
end

-- Header geometry, used by BuildWindowChrome and LayoutWindowHeader (see there).
local HEADER_PAD, HEADER_GAP, HEADER_BUTTON_GAP, HEADER_BUTTON_RIGHT, HEADER_PROFILE_X = 16, 16, 12, 24, 24
local HEADER_FIELD_X, HEADER_FIELD_MIN_W, HEADER_FIELD_MAX_W, HEADER_FIELD_H, HEADER_STACKED_FIELD_H = 186, 220, 690, 36, 24
local HISTORY_HALF_W, HEADER_LINK_GAP = 30, 14
local HEADER_ARROWS_RIGHT, HEADER_LINE_MIN_W = HEADER_PROFILE_X + 2 * HISTORY_HALF_W, 40

local function HistoryNavButton(status, isBack, onClick)
    local btn = PixelLayoutRegion(CreateFrame("Button", nil, status))
    btn:SetSize(HISTORY_HALF_W, T.controlHeights.toolbar)
    btn._msuf2HeightRole = "toolbar"
    -- Extend only the outside edges. The two targets meet exactly at the divider.
    if btn.SetHitRectInsets then btn:SetHitRectInsets(isBack and -12 or 0, isBack and 0 or -14, -5, -11) end

    local tint = PixelLayoutRegion(btn:CreateTexture(nil, "BACKGROUND"))
    tint:SetTexture(T.media.historyPill)
    tint:SetTexCoord(isBack and 0 or 0.5, isBack and 0.5 or 1, 0, 1)
    tint:SetSize(HISTORY_HALF_W - 1, T.controlHeights.toolbar - 2)
    local inner = isBack and "RIGHT" or "LEFT"
    tint:SetPoint(inner, btn, inner, 0, 0)
    local accent = T.colors.accent
    tint:SetVertexColor(accent[1], accent[2], accent[3], 1)
    btn._msuf2HistNavFill = tint

    local icon = PixelLayoutRegion(btn:CreateTexture(nil, "ARTWORK"))
    icon:SetTexture(T.media.dropdownChevron)
    icon:SetSize(22, 22)
    icon:SetPoint("CENTER", 0, 0)
    if icon.SetRotation then icon:SetRotation((isBack and -0.5 or 0.5) * math.pi) end
    btn._msuf2HistNavIcon = icon

    local function Paint(self)
        local enabled = self:IsEnabled()
        local color = enabled and T.colors.pillTextActive or T.colors.disabled
        icon:SetVertexColor(color[1], color[2], color[3], enabled and 1 or 0.55)
        tint:SetAlpha(enabled and (self._msuf2Down and 0.44 or self._msuf2Hover and 0.28) or 0)
    end
    local function Reset(self)
        self._msuf2Hover, self._msuf2Down = nil, nil
        Paint(self)
    end
    btn:SetScript("OnEnter", function(self)
        self._msuf2Hover = true
        Paint(self)
    end)
    btn:SetScript("OnLeave", Reset)
    btn:SetScript("OnHide", Reset)
    btn:SetScript("OnMouseDown", function(self)
        T.CommitFocusedInput()
        self._msuf2Down = true
        Paint(self)
    end)
    local function Release(self)
        self._msuf2Down = nil
        Paint(self)
    end
    btn:SetScript("OnMouseUp", Release)
    btn:SetScript("OnEnable", Paint)
    btn:SetScript("OnDisable", Release)
    btn:SetScript("OnClick", onClick)
    -- Disabled arrows keep their tooltip so the affordance stays learnable.
    if btn.SetMotionScriptsWhileDisabled then btn:SetMotionScriptsWhileDisabled(true) end
    Paint(btn)
    return btn
end

-- The profile line is the way to the profiles page: hovered it lights up, and the arrow says a page opens.
local PROFILE_ARROW_W = 16
local function BuildProfileButton(status, text)
    local button = PixelLayoutRegion(CreateFrame("Button", nil, status))
    button:SetHeight(20)
    button:SetPoint("LEFT", text, "LEFT", 0, 0)
    button:SetPoint("RIGHT", text, "RIGHT", PROFILE_ARROW_W, 0)
    button._msuf2SkipHistoryCheckpoint = true
    local arrow = PixelLayoutRegion(button:CreateTexture(nil, "ARTWORK"))
    arrow:SetSize(10, 10)
    arrow:SetPoint("RIGHT", button, "RIGHT", -2, 0)
    arrow:SetTexture(T.media.collapseArrow)
    local function Paint(color)
        text:SetTextColor(color[1], color[2], color[3], 1)
        arrow:SetVertexColor(color[1], color[2], color[3], 0.9)
    end
    Paint(T.colors.muted)
    button:SetScript("OnEnter", function() Paint(T.colors.text) end)
    button:SetScript("OnLeave", function() Paint(T.colors.muted) end)
    button:SetScript("OnMouseDown", T.CommitFocusedInput)
    button:SetScript("OnClick", function()
        M.Widgets.PlayMenuClickSound()
        M.SelectPage("profiles")
    end)
    M.AddTooltip(button, "Profiles", "Switch, create or copy profiles.", { hook = true })
    return button
end
-- Header texts that copy their web page. A faint rule marks them at rest; drags go on to the window behind them.
local HOMEPAGE_URL = "https://msuf.dev/"
local CORE_URL = "https://www.curseforge.com/wow/addons/midnightsimpleunitframes"
local SUITE_URL = "https://www.curseforge.com/wow/addons/msuf-suite"
local function BuildHeaderLink(f, parent, title, url)
    local button = PixelLayoutRegion(CreateFrame("Button", nil, parent))
    button._msuf2SkipHistoryCheckpoint = true
    local rule = PixelLayoutRegion(button:CreateTexture(nil, "ARTWORK"))
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
    rule:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
    local accent = T.colors.accent
    local function Paint(alpha) rule:SetColorTexture(accent[1], accent[2], accent[3], alpha) end
    local function Rest() Paint(0.30) end
    Rest()
    button:SetScript("OnEnter", function() Paint(1) end)
    button:SetScript("OnLeave", Rest)
    button:SetScript("OnHide", function(self)
        Rest()
        if GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    -- A drag released over the link still clicks it: that click copies nothing.
    local dragged
    button:SetScript("OnMouseDown", function() dragged = nil end)
    button:SetScript("OnClick", function()
        if dragged then return end
        M.Widgets.PlayMenuClickSound()
        MSUF.Require("MSUF_ShowCopyLink", FILE)(title, url)
    end)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function()
        dragged = true
        f:GetScript("OnDragStart")(f)
    end)
    button:SetScript("OnDragStop", function() f:GetScript("OnDragStop")(f) end)
    M.AddTooltip(button, title, url, { hook = true })
    return button
end
local function TextWidth(text)
    return math.ceil((text.GetUnboundedStringWidth or text.GetStringWidth)(text)) + 2
end
local function BuildVersionLink(f, status, text, title, url)
    local button = BuildHeaderLink(f, status, title, url)
    button:SetHeight(18)
    button:SetPoint("LEFT", text, "LEFT", 0, 0)
    button:SetPoint("RIGHT", text, "RIGHT", 0, 0)
    return button
end
local function BuildHistoryPill(status)
    local back = HistoryNavButton(status, true, function() M.GoBackPage() end)
    local forward = HistoryNavButton(status, false, function() M.GoForwardPage() end)
    forward:SetPoint("LEFT", back, "RIGHT", 0, 0)

    -- One rim and inset surface span both buttons, including when the header stacks.
    local function Layer(level, inset, color, alpha)
        local tex = PixelLayoutRegion(status:CreateTexture(nil, "ARTWORK", nil, level))
        tex:SetTexture(T.media.historyPill)
        tex:SetPoint("TOPLEFT", back, "TOPLEFT", inset, -inset)
        tex:SetPoint("BOTTOMRIGHT", forward, "BOTTOMRIGHT", -inset, inset)
        tex:SetVertexColor(color[1], color[2], color[3], alpha)
    end
    Layer(1, 0, T.colors.pillEdge, 0.90)
    Layer(2, 1, T.colors.pillBase, 0.90)
    local line = PixelLayoutRegion(back:CreateTexture(nil, "OVERLAY"))
    line:SetSize(1, 14)
    line:SetPoint("RIGHT", back, "RIGHT", 0, 0)
    local c = T.colors.muted
    line:SetColorTexture(c[1], c[2], c[3], 0.35)
    return back, forward
end

local function BuildWindowChrome(state)
    local f = state.frame
    if f.content then f.content:Hide() end
    local content = PixelLayoutRegion(CreateFrame("Frame", nil, f))
    content:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -40)
    content:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, WINDOW_FOOTER_H)
    f.content = content
    local nav = T.Panel(content, nil, T.colors.glassRail or T.colors.panelNav or T.colors.panel, T.colors.borderSoft)
    T.ApplySurface(nav, "rail")
    nav:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    nav:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 0, 0)
    nav:SetWidth(NAV_W)
    f.nav = nav
    f._msufNavRail = nav
    f._msufNavStack = nav
    M.nav = nav
    local buildRows = BuildNav(nav, true)
    -- Parented to the logo, so the folded rail takes the target away with the brand.
    local brandIcon = nav._msuf2BrandIconFrame
    nav._msuf2BrandLink = BuildHeaderLink(f, brandIcon, "MSUF Homepage", HOMEPAGE_URL)
    nav._msuf2BrandLink:SetPoint("TOPLEFT", brandIcon, "TOPLEFT", 0, 0)
    nav._msuf2BrandLink:SetSize(brandIcon:GetWidth() + 8 + TextWidth(nav._msuf2BrandTitle), brandIcon:GetHeight())
    InstallSupportLinkStrip(f)
    -- Undo/redo for every page, under the page area; the page area ends above it.
    local historyStrip = T.Panel(content, nil, T.colors.glassStatus or T.colors.header, T.colors.borderSoft)
    T.ApplySurface(historyStrip, "status")
    historyStrip:SetPoint("BOTTOMLEFT", nav, "BOTTOMRIGHT", T.spacing.sm, 0)
    historyStrip:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 0, 0)
    historyStrip:SetHeight(HISTORY_STRIP_H)
    BuildHistoryStrip(historyStrip)
    f.historyStrip = historyStrip
    local host = T.Panel(content, nil, T.colors.glassHost or T.colors.panel, T.colors.borderSoft)
    T.ApplySurface(host, "host")
    host:SetPoint("TOPLEFT", nav, "TOPRIGHT", T.spacing.sm, 0)
    host:SetPoint("BOTTOMRIGHT", historyStrip, "TOPRIGHT", 0, HISTORY_STRIP_GAP)
    f.host = host
    f._msufMirrorHost = host
    if T.ApplyMenuAtmosphere then T.ApplyMenuAtmosphere(f, host, nav) end
    local status = T.Panel(host, nil, T.colors.glassStatus or T.colors.header, T.colors.borderSoft)
    T.ApplySurface(status, "status")
    status:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    status:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
    status:SetHeight(60)
    local function StatusDivider(edge, inset, alpha)
        local line = PixelLayoutRegion(status:CreateTexture(nil, "ARTWORK", nil, 6))
        line:SetHeight(1)
        line:SetPoint(edge .. "LEFT", status, edge .. "LEFT", inset, 0)
        line:SetPoint(edge .. "RIGHT", status, edge .. "RIGHT", -inset, 0)
        line:SetColorTexture(T.colors.accent[1], T.colors.accent[2], T.colors.accent[3], alpha)
    end
    StatusDivider("TOP", 0, 0.25)
    StatusDivider("BOTTOM", 16, 0.16)
    local function StatusText(point, relativeTo, relativePoint, x, y, justify, alpha)
        local fs = T.Font(status, "GameFontDisableSmall", "", T.colors.muted)
        fs:SetPoint(point, relativeTo, relativePoint, x, y)
        fs:SetJustifyH(justify or "LEFT")
        fs:SetWordWrap(false)
        if alpha then fs:SetAlpha(alpha) end
        return fs
    end
    local histBack, histForward = BuildHistoryPill(status)
    M.pageHistoryBackButton = histBack
    M.pageHistoryForwardButton = histForward
    -- Same history step as the arrow, with a named destination when room permits.
    local link = T.Button(status, "", 90, 22, { history = false, noSearch = true })
    link:SetPoint("LEFT", histForward, "RIGHT", 6, 0)
    link:SetScript("OnClick", function() M.GoBackPage() end)
    link._msuf2SkipHistoryCheckpoint = true
    link._msuf2Label:ClearAllPoints()
    link._msuf2Label:SetPoint("CENTER")
    link._msuf2Label:SetWordWrap(false)
    histBack.returnLink = link
    function link:Fit()
        if not self.caption or not self.room or self.room < 48 then self:Hide() return end
        local label = self._msuf2Label
        T.SetTranslatedText(label, "< " .. self.caption)
        local width = math.ceil(label.GetUnboundedStringWidth and label:GetUnboundedStringWidth() or label:GetStringWidth()) + 14
        self:SetWidth(math.min(self.room, width))
        self:SetShown(width <= self.room)
    end
    local function HistoryTargetTitle(field)
        local history = M.GetPageHistoryState() or nil
        local caption = history and history[field == "previousPage" and "previousLabel" or "nextLabel"]
        if caption then return caption end
        local spec = history and history[field] and M.pages and M.pages[history[field]]
        return spec and spec.title and M.Tr(spec.title) or ""
    end
    M.AddTooltip(histBack, function() return M.Tr("Previous page") end,
        function() return HistoryTargetTitle("previousPage") end, { hook = true })
    M.AddTooltip(histForward, function() return M.Tr("Next page") end,
        function() return HistoryTargetTitle("nextPage") end, { hook = true })
    M.RegisterMenuChromeControl(histBack, "toolbar.page-back", "Previous Page", "action", {
        actionKey = "dashboard_page_back",
        historyMode = "none", help = "Opens the previous page from the menu page history.",
    })
    M.RegisterMenuChromeControl(histForward, "toolbar.page-forward", "Next Page", "action", {
        actionKey = "dashboard_page_forward",
        historyMode = "none", help = "Opens the next page from the menu page history.",
    })
    M.RefreshPageHistoryNav()
    status.backButton, status.forwardButton = histBack, histForward
    status.profileText = StatusText("LEFT", status, "LEFT", HEADER_PROFILE_X, 15)
    status.profileButton = BuildProfileButton(status, status.profileText)
    status.versionText = StatusText("RIGHT", status, "RIGHT", -HEADER_PAD, 15, "RIGHT", 0.50)
    status.suiteText = StatusText("RIGHT", status, "RIGHT", -HEADER_PAD, 15, "RIGHT", 0.50)
    status.versionLink = BuildVersionLink(f, status, status.versionText, "CurseForge: MSUF", CORE_URL)
    status.suiteLink = BuildVersionLink(f, status, status.suiteText, "CurseForge: MSUF Suite", SUITE_URL)
    status.feedbackText = StatusText("RIGHT", status, "RIGHT", -HEADER_PAD, 15, "RIGHT", 0)
    status.text = status.profileText
    -- The menu's one search field. Callers reach it as M.nav.searchBox, the name the rail field had.
    status.searchField = BuildHeaderSearch(status)
    nav.searchBox = status.searchField
    f.status = status
    return buildRows
end

-- The header, as drawn: the profile line over Back/Forward on the left, the search field, the version line over
-- the buttons on the right. A narrower window shrinks the field down to HEADER_FIELD_MIN_W, then the profile and
-- version lines; when even that does not fit, the field takes the top row beside the arrows and the buttons the
-- row under it. Feedback stands in the version slot (in the stacked header left of the buttons).
local function HeaderButtonsWidth(status)
    local width = HEADER_BUTTON_RIGHT + status.editModeButton:GetWidth() + HEADER_BUTTON_GAP + status.seeNewFeaturesButton:GetWidth()
    local reset = status.resetPageButton
    if reset:IsShown() then width = width + HEADER_BUTTON_GAP + reset:GetWidth() end
    return width
end
local function PlaceHeaderLine(text, width, shown)
    text:SetWidth(max(1, width))
    text:SetShown(shown and width >= HEADER_LINE_MIN_W)
end
local function LayoutWindowHeader(status)
    local width = tonumber(status:GetWidth()) or 0
    if width <= 0 or not status.editModeButton then return end
    local buttonsW = HeaderButtonsWidth(status)
    local right = width - buttonsW - HEADER_GAP
    local left = max(HEADER_ARROWS_RIGHT + HEADER_GAP, min(HEADER_FIELD_X, right - HEADER_FIELD_MIN_W))
    local fieldW = min(HEADER_FIELD_MAX_W, right - left)
    local stacked = fieldW < HEADER_FIELD_MIN_W
    local field, feedback, back, edit = status.searchField, status.feedbackText, status.backButton, status.editModeButton
    field:ClearAllPoints()
    back:ClearAllPoints()
    edit:ClearAllPoints()
    feedback:ClearAllPoints()
    if stacked then
        left, fieldW = HEADER_ARROWS_RIGHT + HEADER_GAP, width - HEADER_ARROWS_RIGHT - HEADER_GAP - HEADER_PAD
        field:SetPoint("TOPLEFT", status, "TOPLEFT", left, -5)
        field:SetSize(fieldW, HEADER_STACKED_FIELD_H)
        back:SetPoint("TOPLEFT", status, "TOPLEFT", HEADER_PROFILE_X, -5)
        edit:SetPoint("BOTTOMRIGHT", status, "BOTTOMRIGHT", -HEADER_BUTTON_RIGHT, 5)
        feedback:SetPoint("RIGHT", status, "RIGHT", -(buttonsW + HEADER_GAP), -13)
        feedback:SetWidth(max(1, width - buttonsW - HEADER_GAP - HEADER_PROFILE_X))
    else
        field:SetPoint("LEFT", status, "LEFT", left, 2)
        field:SetSize(fieldW, HEADER_FIELD_H)
        back:SetPoint("BOTTOMLEFT", status, "BOTTOMLEFT", HEADER_PROFILE_X, 12)
        edit:SetPoint("BOTTOMRIGHT", status, "BOTTOMRIGHT", -HEADER_BUTTON_RIGHT, 12)
        feedback:SetPoint("RIGHT", status, "RIGHT", -HEADER_PAD, 15)
        feedback:SetWidth(max(1, width - HEADER_PAD - left - fieldW - HEADER_GAP))
    end
    local profile, profileRoom = status.profileText, left - HEADER_GAP - HEADER_PROFILE_X - PROFILE_ARROW_W
    PlaceHeaderLine(profile, min(profileRoom, TextWidth(profile)), not stacked)
    status.profileButton:SetShown(profile:IsShown())
    -- The Suite version stands at the right edge, the Core version left of it; without the Suite the Core takes the edge.
    local version, suite = status.versionText, status.suiteText
    local room = width - HEADER_PAD - left - fieldW - HEADER_GAP
    local hasVersion, hasSuite = (version:GetText() or "") ~= "", (suite:GetText() or "") ~= ""
    local versionW = hasVersion and min(room, TextWidth(version)) or room
    local suiteRoom = room - (hasVersion and versionW + HEADER_LINK_GAP or 0)
    local suiteW = hasSuite and min(suiteRoom, TextWidth(suite)) or 0
    -- The minimum is for the room, not the text: a short "v8.0" still shows.
    suite:SetWidth(max(1, suiteW))
    suite:SetShown(not stacked and hasSuite and suiteRoom >= HEADER_LINE_MIN_W)
    version:SetWidth(max(1, versionW))
    version:SetShown(not stacked and room >= HEADER_LINE_MIN_W)
    version:ClearAllPoints()
    if suite:IsShown() then
        version:SetPoint("RIGHT", suite, "LEFT", -HEADER_LINK_GAP, 0)
    else
        version:SetPoint("RIGHT", status, "RIGHT", -HEADER_PAD, 15)
    end
    -- A status message covers both lines (InstallWindowFeedback), so their targets go with them.
    local covered = status._msuf2FeedbackShown
    status.versionLink:SetShown(not covered and hasVersion and version:IsShown())
    status.suiteLink:SetShown(not covered and hasSuite and suite:IsShown())
    if back.returnLink then
        back.returnLink.room = left - HEADER_ARROWS_RIGHT - HEADER_GAP - 6
        back.returnLink:Fit()
    end
    status._msuf2HeaderStacked = stacked
end
-- Width changes come from the window, the Edit Mode label, the Changelog badge and the page's reset button.
local function InstallHeaderLayout(status)
    local function Relayout() LayoutWindowHeader(status) end
    status:HookScript("OnSizeChanged", Relayout)
    status.editModeButton:HookScript("OnSizeChanged", Relayout)
    status.seeNewFeaturesButton:HookScript("OnSizeChanged", Relayout)
    for _, script in ipairs({ "OnSizeChanged", "OnShow", "OnHide" }) do status.resetPageButton:HookScript(script, Relayout) end
    Relayout()
end

local function InstallWindowFeedback(f)
    -- The fade-out runs on a MenuTimer task; when the menu quiesces (or the
    -- task is refused in combat) the message is cleared at once instead.
    local function ClearStatusFeedback()
        local feedback = f and f.status and f.status.feedbackText
        if not feedback then return end
        f.status._msuf2FeedbackSerial = (f.status._msuf2FeedbackSerial or 0) + 1
        feedback:SetAlpha(0)
        feedback:SetText("")
        f.status.versionText:SetAlpha(0.50)
        f.status.suiteText:SetAlpha(0.50)
        f.status._msuf2FeedbackShown = nil
        LayoutWindowHeader(f.status)
    end
    MenuRuntime:SetQuiesceSettler("status-feedback", ClearStatusFeedback)
    --- translated = true marks text the caller translated already (a formatted
    --- message); it is shown as it is.
    function M.ShowStatusFeedback(text, kind, seconds, translated)
        if not (f and f.status and f.status.feedbackText and text and text ~= "") then return end
        local feedback = f.status.feedbackText
        local colorKey = FEEDBACK_COLOR_KEYS[kind]
        local color = colorKey and T.colors[colorKey] or T.colors.muted
        f.status._msuf2FeedbackSerial = (f.status._msuf2FeedbackSerial or 0) + 1
        local serial = f.status._msuf2FeedbackSerial
        T.SetTranslatedText(feedback, translated == true and tostring(text) or M.Tr(tostring(text)))
        if feedback.SetTextColor then feedback:SetTextColor(color[1], color[2], color[3], color[4] or 1) end
        feedback:SetAlpha(1)
        f.status.versionText:SetAlpha(0)
        f.status.suiteText:SetAlpha(0)
        f.status._msuf2FeedbackShown = true
        f.status.versionLink:Hide()
        f.status.suiteLink:Hide()
        if T.PlayMotion then T.PlayMotion(feedback, "controlFocusIn", { fromAlpha = 0.25, toAlpha = 1, duration = 0.10 }) end
        local delay = tonumber(seconds) or 1.4
        local fade = C_Timer.After(delay, function()
            if not (f and f.status and f.status.feedbackText) then return end
            if f.status._msuf2FeedbackSerial ~= serial then return end
            if T.PlayMotion then
                T.PlayMotion(feedback, "controlFocusOut", {
                    fromAlpha = feedback.GetAlpha and feedback:GetAlpha() or 1,
                    toAlpha = 0,
                    duration = 0.16,
                    onFinished = function()
                        if f.status and f.status._msuf2FeedbackSerial == serial then ClearStatusFeedback() end
                    end,
                })
            else
                ClearStatusFeedback()
            end
        end)
        if not fade then ClearStatusFeedback() end
    end
    M.ShowInlineFeedback = M.ShowStatusFeedback
end

local function BuildWindowToolbar(state)
    local f, status = state.frame, state.frame.status
    local function RunToolbarSeeNewFeatures()
        if type(M.OpenSeeNewFeatures) == "function" then return M.OpenSeeNewFeatures() end
        if type(M.SelectPage) == "function" then return M.SelectPage("changelog") end
        return false
    end
    local function RunToolbarEditMode()
        if type(M.ToggleDashboardEditMode) == "function" then return M.ToggleDashboardEditMode() end
        if IsEditModeCombatLocked and IsEditModeCombatLocked() then
            M.BlockCombatAction()
            RefreshDashboardEditModeButton()
            return
        end
        local active = IsEditModeActive and IsEditModeActive()
        MSUF.Require("MSUF_SetMSUFEditModeDirect", FILE)(not active, not active and M.ActiveEditUnitKey() or nil)
        if not active and M.ParkMenuForEditMode(M.EditorPilot and M.EditorPilot.FocusEditMover) then return end
        RefreshDashboardEditModeButton()
        if f.RefreshStatus then f:RefreshStatus() end
    end
    local toolbarEdit = T.Button(status, "Move & resize", 152, 24)
    toolbarEdit:SetPoint("BOTTOMRIGHT", status, "BOTTOMRIGHT", -24, 12)
    T.CenterButtonLabel(toolbarEdit)
    T.FitButtonWidth(toolbarEdit, 152)
    toolbarEdit:SetScript("OnClick", RunToolbarEditMode)
    -- The button reads as an action; the tooltip keeps the name Edit Mode findable.
    M.AddTooltip(toolbarEdit, "Edit Mode", "Toggles MSUF Edit Mode.", { hook = true })
    M.RegisterMenuChromeControl(toolbarEdit, "toolbar.edit-mode", "Edit Mode", "action", {
        actionKey = "menu.action.editMode.toggle",
        historyMode = "none", help = "Toggles MSUF Edit Mode.",
    })
    M.dashboardToolbarEditModeButton = toolbarEdit
    local toolbarFeatures = T.Button(status, "Changelog", 132, 24)
    toolbarFeatures:SetPoint("RIGHT", toolbarEdit, "LEFT", -12, 0)
    T.CenterButtonLabel(toolbarFeatures)
    toolbarFeatures:SetScript("OnClick", RunToolbarSeeNewFeatures)
    M.RegisterMenuChromeControl(toolbarFeatures, "toolbar.see-new-features", "Changelog", "ephemeral", {
        historyMode = "none", help = "Opens the full changelog with direct links to highlighted features.",
    })
    local FEATURES_BADGE_GAP = 8
    local function RefreshSeeNewFeaturesBadge()
        local unseen = type(M.HasUnseenChangelog) == "function" and M.HasUnseenChangelog() == true
        if (toolbarFeatures._msuf2Active == true) ~= unseen then
            toolbarFeatures:SetActive(unseen)
        end

        local badge = toolbarFeatures._msuf2NewBadge
        if unseen and not badge and type(NewFeatureLabelMixin) == "table" then
            -- The button's accent carries the emphasis, with Blizzard's localized badge beside it.
            badge = PixelLayoutRegion(CreateFrame("Frame", nil, toolbarFeatures, "NewFeatureLabelNoAnimateTemplate"))
            badge:SetFrameLevel(toolbarFeatures:GetFrameLevel() + 5)
            if badge.Glow then badge.Glow:Hide() end
            toolbarFeatures._msuf2NewBadge = badge
        end

        local label = toolbarFeatures._msuf2Label
        local badgeWidth = badge and badge.GetTextWidth and badge:GetTextWidth() or 0
        local badgeRoom = badgeWidth > 0 and (FEATURES_BADGE_GAP + badgeWidth) or 0
        -- Keep the hit area stable when the badge goes away on click.
        toolbarFeatures:SetWidth(max(132, T.MeasureButtonWidth(toolbarFeatures, 0) + badgeRoom))
        label:ClearAllPoints()
        label:SetPoint("CENTER", toolbarFeatures, "CENTER", unseen and -badgeRoom * 0.5 or 0, 0)
        if badge then
            local shown = unseen and badgeWidth > 0
            badge:SetShown(shown)
            if shown then
                badge:ClearAllPoints()
                badge:SetPoint("CENTER", label, "RIGHT", FEATURES_BADGE_GAP + badgeWidth * 0.5, 0)
            end
        end
    end
    M.RefreshSeeNewFeaturesBadge = RefreshSeeNewFeaturesBadge
    RefreshSeeNewFeaturesBadge()
    local toolbarReset = T.Button(status, "Reset page", 88, 24)
    toolbarReset:SetPoint("RIGHT", toolbarFeatures, "LEFT", -12, 0)
    T.CenterButtonLabel(toolbarReset)
    T.FitButtonWidth(toolbarReset, 88)
    -- The group editor's header resets one group, so its toolbar reset names all of them; on Profiles it
    -- resets the whole active profile.
    local function ToolbarResetLabel()
        local key = M.activeKey
        return key == "gf_editor" and "Reset all groups" or key == "profiles" and "Reset profile…" or "Reset page"
    end
    local shownResetLabel = "Reset page"
    M.AddTooltip(toolbarReset, ToolbarResetLabel, function()
        local key = M.activeKey
        local scoped = key and M.BuildScopedPageResetWarning and M.BuildScopedPageResetWarning(key)
        if scoped then return scoped end
        -- The breadcrumb only names the page; the group editor's reset reaches every group scope.
        if key == "gf_editor" then
            return M.Tr(M.GroupEditor.ResetAllTip[2])
        end
        if key == "profiles" then
            return M.Tr("Resets the entire active profile to the MSUF defaults after you confirm. This cannot be undone.")
        end
        local route = key and M.GetMenuBreadcrumb(key) or ""
        if route == "" then return nil end
        return M.Format("Resets all settings on %s to their defaults. Asks for confirmation first.", route)
    end, { hook = true })
    toolbarReset:SetScript("OnClick", function()
        local key = M.activeKey
        if key and M.ShowPageResetConfirm and M.PageHasReset and M.PageHasReset(key) then
            M.ShowPageResetConfirm(key)
        end
    end)
    M.RegisterMenuChromeControl(toolbarReset, "toolbar.reset-page", "Reset current page", "action", {
        actionKey = "menu_reset_current_page_prompt",
        confirmRequired = true, historyMode = "none",
        command = { kind = "button", historyMode = "none", confirmRequired = true, set = function()
            local key = M.activeKey
            return key and M.PageHasReset and M.PageHasReset(key) and M.ResetPageToDefaults
                and M.ResetPageToDefaults(key) or false
        end },
    })
    local function RefreshToolbarPageReset()
        local key = M.activeKey
        local editor = key == "gf_editor" and M.cache[key] and M.cache[key].editorUI
        local shown = key and not (editor and editor.homes) and M.PageHasReset and M.PageHasReset(key)
        toolbarReset:SetShown(shown and true or false)
        if toolbarReset.SetEnabled then toolbarReset:SetEnabled(shown and true or false) end
        local label = ToolbarResetLabel()
        if shown and label ~= shownResetLabel then
            shownResetLabel = label
            T.SetTranslatedText(toolbarReset._msuf2Label, M.Tr(label))
            T.FitButtonWidth(toolbarReset, 88)
        end
    end
    M.RefreshToolbarPageReset = RefreshToolbarPageReset
    RefreshToolbarPageReset()
    status.seeNewFeaturesButton = toolbarFeatures
    status.resetPageButton = toolbarReset
    status.editModeButton = toolbarEdit
    InstallHeaderLayout(status)
    InstallWindowFeedback(f)
end

local function InstallWindowStatusRuntime(state)
    local f, status = state.frame, state.frame.status
    local sbProfile, sbVersion = status.profileText, status.versionText
    local RefreshToolbarPageReset = M.RefreshToolbarPageReset
    local RefreshSeeNewFeaturesBadge = M.RefreshSeeNewFeaturesBadge
    local suiteVersionText
    function f:RefreshStatus()
        local profile = tostring(MSUF_ActiveProfile or "Default")
        local profileText = M.Format("Profile: %s", profile)
        SetCachedText(status, "_msuf2ProfileText", sbProfile, profileText)
        local version = GetAddonVersion()
        local versionText = type(version) == "string" and version ~= ""
            and (version:match("^%d") and ("v" .. version) or version) or ""
        if suiteVersionText == nil then
            -- The TOC version is fixed once the Suite starts. Avoid recounting its modules on status events.
            local overview = M.GetSuiteOverview()
            if overview then
                local suiteVersion = overview.version
                suiteVersionText = type(suiteVersion) == "string" and suiteVersion ~= ""
                    and M.FormatSuiteTitle(overview) or ""
            end
        end
        -- The one condition that limits the next action leads the version line.
        if InCombatLockdown() then versionText = "|cffef4444" .. L.inCombat .. "|r  " .. versionText end
        SetCachedText(status, "_msuf2VersionText", sbVersion, versionText)
        SetCachedText(status, "_msuf2SuiteVersionText", status.suiteText, suiteVersionText or "")
        RefreshDashboardEditModeButton()
        RefreshToolbarPageReset()
        if RefreshSeeNewFeaturesBadge then RefreshSeeNewFeaturesBadge() end
        LayoutWindowHeader(status)
        self._msuf2StatusSession = M._msuf2MenuSessionSerial
    end
    local STATUS_EVENTS = {
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE",
        "PLAYER_ENTERING_WORLD", "PLAYER_DIFFICULTY_CHANGED",
        "PLAYER_SPECIALIZATION_CHANGED", "UPDATE_BINDINGS", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
    }
    local function SetStatusEventsRegistered(registered)
        if (status._msuf2EventsRegistered == true) == (registered == true) then return end
        status._msuf2EventsRegistered = registered and true or nil
        local method = registered and status.RegisterEvent or status.UnregisterEvent
        for i = 1, #STATUS_EVENTS do method(status, STATUS_EVENTS[i]) end
    end
    status:SetScript("OnEvent", function(_, event)
        if not (f and f:IsShown()) then
            SetStatusEventsRegistered(false)
            return
        end
        if event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
            if not f._msuf2Minimized then ApplyMenuFrameScale(f, true) end
            return
        end
        if event == "PLAYER_REGEN_DISABLED" then
            -- The event marks the combat edge before the lockdown starts, so
            -- the teardown below (history commit, runtime quiesce) refuses too.
            M.BlockCombatAction(event)
            M.HideSlashMenuAndMinibar(f)
            return
        elseif event == "PLAYER_REGEN_ENABLED" then
            if M.Search and M.Search.ResumeAfterCombat then M.Search.ResumeAfterCombat() end
            if M.activeKey == "search" then RefreshSearchResultsPage() end
        end
        f:RefreshStatus()
        M.RequestOrRefresh(nil, event or "menu-status-event")
        RequestBossPagePreviewForKey(M.activeKey)
        RequestGroupPagePreviewForKey(M.activeKey)
    end)
    state.SetStatusEventsRegistered = SetStatusEventsRegistered
end

local function RestoreWindowKeyboardPropagation(f)
    if not (f and f.SetPropagateKeyboardInput) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    f._msuf2KbdPropagateSuppressed = nil
    f:SetPropagateKeyboardInput(true)
end

local function InstallWindowShortcuts(f)
    if not (f and f.EnableKeyboard and f.SetScript) then return end
    f:EnableKeyboard(true)
    if f.SetPropagateKeyboardInput then f:SetPropagateKeyboardInput(true) end
    f:SetScript("OnKeyDown", function(self, key)
        if M.IsConfigCombatLocked and M.IsConfigCombatLocked() then return end
        if InCombatLockdown and InCombatLockdown() then return end
        if M.IsPromptShown("MSUF2_MENU_STYLE_8") then
            if key == "ESCAPE" then M.HideSlashMenuAndMinibar(self) end
            self:SetPropagateKeyboardInput(key ~= "ESCAPE")
            return
        end
        if GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() then
            RestoreWindowKeyboardPropagation(self)
            return
        end
        if M.setupPreviewKey then
            local handled = M.setupPreviewKey(key)
            if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(not handled) end
            return
        end
        -- Keep Escape available to dialogs that rely on the game binding for cancellation.
        if key == "ESCAPE" and not M.previewHandleDriver and not M.PreviewHelpers.PreviewPopupOpen()
            and not MSUF.UI.HasOpenPrompt() and StaticPopup_IsAnyDialogShown() ~= true then
            M.HideSlashMenuAndMinibar(self)
            -- OnHide restores propagation. Consume this press afterwards, until OnShow resets it.
            if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
            return
        end
        local ctrl = IsControlKeyDown and IsControlKeyDown()
        local handled = false
        if ctrl and M.previewHandleDriver and (key == "Z" or key == "Y") then
            handled = true
        elseif ctrl and key == "Z" then
            if IsShiftKeyDown and IsShiftKeyDown() then
                if M.Redo then M.Redo() end
            elseif M.Undo then
                M.Undo()
            end
            handled = true
        elseif ctrl and key == "Y" then
            if M.Redo then M.Redo() end
            handled = true
        elseif ctrl and key == "F" then
            local box = M.nav and M.nav.searchBox
            if box and box.IsVisible and box:IsVisible() then
                box:SetFocus()
                if box.HighlightText then box:HighlightText() end
                handled = true
            end
        end
        if self.SetPropagateKeyboardInput then
            self._msuf2KbdPropagateSuppressed = handled or nil
            self:SetPropagateKeyboardInput(not handled)
        end
        if handled and RawCTimer and RawCTimer.After then
            RawCTimer.After(0, function() RestoreWindowKeyboardPropagation(self) end)
        end
    end)
    f:SetScript("OnKeyUp", function(self)
        if self._msuf2KbdPropagateSuppressed then RestoreWindowKeyboardPropagation(self) end
    end)
end

local function SetEditorMenuVisible(visible)
    local em = MSUF.Optional("MSUF_EM2")
    local hud = em and em.HUD
    if hud and hud.SetMenuVisible then hud.SetMenuVisible(visible) end
end

local function InstallWindowLifecycle(state)
    local f = state.frame
    InstallWindowShortcuts(f)
    local SetStatusEventsRegistered = state.SetStatusEventsRegistered
    f:SetScript("OnShow", function(self)
        if M.BlockCombatAction and M.BlockCombatAction() then
            self:Hide()
            return
        end
        RestoreWindowKeyboardPropagation(self)
        SetEditorMenuVisible(true)
        W.PlayMenuSound("IG_CHARACTER_INFO_OPEN")
        -- A monotonic, runtime-only token lets expensive-setting warnings show
        -- once per real Menu2 visit without persisting acknowledgement state.
        M._msuf2MenuSessionSerial = (tonumber(M._msuf2MenuSessionSerial) or 0) + 1
        if type(MenuRuntime.Resume) == "function" then MenuRuntime:Resume("menu-show") end
        M.AttachRuntimeUI(true)
        self._msuf2Closing = nil
        if self.SetAlpha then self:SetAlpha(1) end
        ApplyMenuFramePriority(self)
        M.RefreshWindowControls(self)
        self._msuf2Minimized = nil
        if M.minimizedBar and M.minimizedBar.Hide then M.minimizedBar:Hide() end
        M.StartHistorySession("menu")
        SetStatusEventsRegistered(true)
        EnsureEditModeUIHook()
        -- A new history baseline already updates the header. Restores and
        -- refused captures can enter without a history notification.
        if self._msuf2StatusSession ~= M._msuf2MenuSessionSerial then self:RefreshStatus() end
        if M.scrollFrame and M.scrollFrame._msuf2RefreshScrollBar then M.scrollFrame:_msuf2RefreshScrollBar() end
        M.LooksPage.FollowProfile()
        local activeEntry = M.activeKey and M.cache and M.cache[M.activeKey]
        M.SetActivePageHeader(activeEntry)
        if activeEntry then QueueVisiblePageLayoutSettle(M.activeKey, activeEntry) end
        M.ResumePinnedPreviews("WINDOW_SHOW")
        M.ResumeGFNativePreviews("WINDOW_SHOW", M.activeKey)
        -- Reopening the window is a page-show for the docked previews too: the
        -- window frame is visible here, so their ownership gates pass again.
        M.RunStickyHeaderActivation()
        if activeEntry and M.ShouldExpandFixedPreview() then
            M.RestoreFixedPreview(M.activeKey, activeEntry, {
                reason = "WINDOW_SHOW_DEFAULT_EXPANDED",
            })
        end
        RequestBossPagePreviewForKey(M.activeKey)
        RequestGroupPagePreviewForKey(M.activeKey)
        M.UpdateMenuCombatListener()
    end)
    f:SetScript("OnHide", function()
        M.HidePrompt("MSUF2_MENU_STYLE_8")
        M.FlushSlider()
        if M.CancelEditorReset then M.CancelEditorReset() end
        SetEditorMenuVisible(false)
        RestoreWindowKeyboardPropagation(f)
        M.ClearPendingFixedPreviewExpansion()
        M.SetActivePageHeader(nil)
        M.HideLayerOverview()
        Parts.StopWindowLayoutOnHide(f)
        if f._msuf2CancelWindowInteractions then
            f:_msuf2CancelWindowInteractions()
        end
        if f._msuf2Closing then ResetWindowState(f, true) end
        -- Only changes after hide should replace the retained size on reopen.
        if not f._msuf2Minimized then f._msuf2ViewportW, f._msuf2ViewportH = UIParent:GetWidth(), UIParent:GetHeight() end
        SetStatusEventsRegistered(false)
        -- The dropdown and its focus veil are UIParent-owned modal surfaces.
        -- They must be torn down synchronously when their menu owner disappears;
        -- an animated close can otherwise outlive the hidden window and veil the
        -- cached page when it is shown again.
        if W then W.CloseDropdown({ immediate = true }) end
        M.HideNavSearchPalette()
        M.HideMenuPreviewPopups()
        M.HideMenuCopyLinkPopup()
        M.ResetFocusVeil(nil, { force = true })
        M.EndHistorySession("menu")
        ResetStatusIndicatorTestModeOnMenuExit()
        SavePersistentMenuState()
        M.SuspendPinnedPreviews("WINDOW_HIDE")
        M.ReleaseGFNativePreviews("WINDOW_HIDE", nil)
        -- Retain the owned preview state through cleanup, so an active castbar
        -- stops while already inactive families can skip their structural apply.
        SyncBossPagePreviewForKey(nil)
        ResetBossPagePreviewCache()
        RequestGroupPagePreviewForKey(nil)
        M.UpdateMenuCombatListener()
        if type(MenuRuntime.Quiesce) == "function" then
            local reason = M.IsConfigCombatLocked and M.IsConfigCombatLocked() and "combat" or "menu-hide"
            MenuRuntime:Quiesce(reason)
        end
        -- After Quiesce, which stops every menu animation.
        FlashEditTarget(f)
        M.AttachRuntimeUI(false)
        f._msuf2Closing = nil
    end)
end


-- Explicit load-time exports for the following responsibility modules.
Parts.BuildWindowChrome = BuildWindowChrome
Parts.BuildWindowShell = BuildWindowShell
Parts.RefreshDashboardEditModeButton = RefreshDashboardEditModeButton
Parts.BuildWindowToolbar = BuildWindowToolbar
Parts.InstallMenuScaleControl = InstallMenuScaleControl
Parts.InstallWindowLifecycle = InstallWindowLifecycle
Parts.InstallWindowStatusRuntime = InstallWindowStatusRuntime
