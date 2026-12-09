-- Bars tools with UI: the reload prompts of the Bars rows, the Corner rounding slider's applier and the drag-order list of the highlight priority.
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.GlobalBarsParts
local ApplyRoundedRuntime = Parts.ApplyRoundedRuntime
local BarScopeSet = Parts.BarScopeSet
local CurrentBarsScope = Parts.CurrentBarsScope
local G = Parts.G
local HighlightControls = Parts.HighlightControls
local HighlightPriorityEnabled = Parts.HighlightPriorityEnabled
local PRIORITY_LABELS = Parts.PRIORITY_LABELS
local PriorityColor = Parts.PriorityColor
local PriorityOrder = Parts.PriorityOrder
local RequestHighlightPriorityRuntime = Parts.RequestHighlightPriorityRuntime
local C_Timer = M.MenuTimer or C_Timer
local ROUNDED_STRENGTH_APPLY_DELAY = 0.12

local ReloadAfterCombatCheck = function()
    if InCombatLockdown and InCombatLockdown() then
        if print then print(M.Tr("|cffff5555MSUF|r: Can't reload UI in combat. Leave combat, then type /reload.")) end
    elseif type(ReloadUI) == "function" then
        ReloadUI()
    end
end

-- One Reload button, and Escape does not answer: menu-owned prompts
-- (M.ShowPrompt), which also take the menu's popup priority.
local function ShowDispelBorderReloadRequiredPopup()
    M.ShowPrompt("MSUF2_DISPEL_BORDER_RELOAD_REQUIRED", {
        text = M.Tr("Dispel border") .. "\n\n" .. M.Tr("Requires a UI reload."),
        accept = RELOAD or M.Tr("Reload"), single = true, hideOnEscape = false,
        onAccept = ReloadAfterCombatCheck,
    })
end

local function ShowRoundedReloadRequiredPopup()
    M.ShowPrompt("MSUF2_ROUNDED_RELOAD_REQUIRED", {
        text = M.Tr("Rounded frame texture was changed.\n\nA UI reload is required because this " ..
            "style rebuilds frame masks and protected frame visuals.\n\nReload now?"),
        accept = RELOAD or M.Tr("Reload"), single = true, hideOnEscape = false,
        onAccept = ReloadAfterCombatCheck,
    })
end

-- Corner rounding applies when its drag ends, or a moment after a click or key step; a slider that hides or shows applies what is
-- pending. The editor's Corner rounding row (Specs/MSUF_Menu2_Specs_BarsGlobal.lua) shares it: Queue is the write's `after`,
-- Attach hooks the slider the row built.
local function RoundingApplier()
    local slider, pending, timer, releaseScheduled
    local function CancelTimer()
        if timer and type(timer.Cancel) == "function" then timer:Cancel() end
        timer = nil
    end
    local function Flush()
        if not pending then
            releaseScheduled = nil
            CancelTimer()
            return
        end
        if M.IsConfigCombatLocked and M.IsConfigCombatLocked(true) then
            releaseScheduled = nil
            CancelTimer()
            return false
        end
        pending = nil
        releaseScheduled = nil
        CancelTimer()
        ApplyRoundedRuntime()
        return true
    end
    local function ScheduleRelease()
        if not pending or releaseScheduled then return end
        releaseScheduled = true
        CancelTimer()
        if C_Timer and type(C_Timer.After) == "function" then C_Timer.After(0, Flush)
        else Flush() end
    end
    local applier = {}
    function applier.Queue()
        pending = true
        if slider and slider._msuf2SliderActive == true then
            releaseScheduled = nil
            CancelTimer()
            return
        end
        if releaseScheduled then return end
        CancelTimer()
        if C_Timer and type(C_Timer.NewTimer) == "function" then
            timer = C_Timer.NewTimer(ROUNDED_STRENGTH_APPLY_DELAY, Flush)
        else
            Flush()
        end
    end
    function applier.Attach(control)
        slider = control
        control:HookScript("OnMouseUp", ScheduleRelease)
        control:HookScript("OnHide", Flush)
        control:HookScript("OnShow", Flush)
    end
    return applier
end

-- The drag-order list of the highlight priority: builds the rows under `parent` and returns the container and a
-- refresh. invoke(fn, ...) runs the read and write in the caller's bars scope; active() gates the drag. The editor spec
-- (Specs/MSUF_Menu2_Specs_Health.lua) builds the list from here.
local function BuildOrder(parent, x, y, width, invoke, active)
    local rowMax = 4
    local prioContainer, prioRows, prioCount
    local function SavePriorityRows()
        local function WritePriorityRows()
            local sorted = {}
            for i = 1, prioCount do sorted[i] = prioRows[i] end
            table.sort(sorted, function(a, b) return a.slotIndex < b.slotIndex end)
            local order = {}
            for i = 1, prioCount do order[i] = sorted[i].key end
            BarScopeSet("hlPrioOrder", order, "MSUF2_HIGHLIGHT_PRIORITY_ORDER", true)
            if CurrentBarsScope() == "shared" then
                G().hlPrioOrder = order
                G().highlightPrioOrder = order
            end
            RequestHighlightPriorityRuntime()
        end
        M.RunWithHistory("Highlight Priority Order", "global:highlightPriorityOrder", WritePriorityRows)
    end
    local function CanOrder() return HighlightControls() and HighlightPriorityEnabled() end
    local function Allowed()
        if active and (not active() or M.IsConfigCombatLocked()) then return false end
        if invoke then return invoke(CanOrder) end
        return CanOrder()
    end
    prioContainer = M.UnitSectionsShared.MakeDragSortRows(parent, nil, {
        x = x, y = y, width = width, rowHeight = 22, gap = 4, maxRows = rowMax,
        bg = { 0.12, 0.12, 0.12, 0.85 },
        border = { 0.30, 0.30, 0.30, 0.60 },
        disabledAlpha = 0.4,
        dragAllowed = Allowed,
        onReorder = function()
            if not active then return SavePriorityRows() end
            if Allowed() then return invoke(SavePriorityRows) end
        end,
    })
    prioRows = prioContainer.rows
    local function RefreshOrder()
        local order = PriorityOrder()
        prioCount = math.min(#order, rowMax)
        for i = 1, prioCount do
            local key = order[i]
            local r, g, bcol = PriorityColor(key)
            local row = prioRows[i]
            row.key = key
            row.slotIndex = i
            row.frame._stripe:SetColorTexture(r, g, bcol, 1)
            row.frame._label:SetText(PRIORITY_LABELS[key] or key)
            row.frame._numText:SetText(tostring(i))
        end
        prioContainer:SetActiveCount(prioCount)
        prioContainer:SetRowsEnabled(CanOrder())
    end
    return prioContainer, function()
        if invoke then return invoke(RefreshOrder) end
        return RefreshOrder()
    end
end

-- Explicit load-time exports for the editor specs and the Bars model.
Parts.BuildHighlightOrder = BuildOrder
Parts.RoundingApplier = RoundingApplier
Parts.ShowDispelBorderReloadRequiredPopup = ShowDispelBorderReloadRequiredPopup
Parts.ShowRoundedReloadRequiredPopup = ShowRoundedReloadRequiredPopup
