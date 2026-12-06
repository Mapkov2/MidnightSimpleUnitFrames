-- GlobalBars: Highlights responsibility.
local addonName, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.GlobalBarsParts
local BarScopeGet = Parts.BarScopeGet
local BarScopeSet = Parts.BarScopeSet
local CurrentBarsScope = Parts.CurrentBarsScope
local G = Parts.G
local HighlightControls = Parts.HighlightControls
local PRIORITY_LABELS = Parts.PRIORITY_LABELS
local PriorityColor = Parts.PriorityColor
local PriorityOrder = Parts.PriorityOrder
local RequestHighlightPriorityRuntime = Parts.RequestHighlightPriorityRuntime

local function HighlightPriorityEnabled()
    local value = BarScopeGet("hlPrioEnabled", nil)
    if value == nil then value = BarScopeGet("highlightPrioEnabled", false) end
    return value == true or value == 1 or value == "1"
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

-- The editor owns every Bars row; this descriptor keeps the page key, title and cache version for navigation and search.
M.RegisterEditorSource("opt_bars", { title = "MSUF Bars", version = 19 })

-- Explicit load-time exports for the following responsibility modules.
Parts.BuildHighlightOrder = BuildOrder
Parts.HighlightPriorityEnabled = HighlightPriorityEnabled
