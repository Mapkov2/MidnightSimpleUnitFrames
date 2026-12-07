-- Unit editor tools with UI: the Copy To popup of a unit frame, the copy it runs and the status line after it.
local _, MSUF = ...
local M = MSUF.MSUF2
local UP = M.UnitPage
local UF_COPY_CATEGORIES, DefaultCopyTarget = UP.UF_COPY_CATEGORIES or {}, UP.DefaultCopyTarget
local UnitTopLabel, UnitTopLabelKey = UP.UnitTopLabel, UP.UnitTopLabelKey
local NewCopyScopeDefaults, ConfirmCopyToAll, CopyUnitSettings = UP.NewCopyScopeDefaults, UP.ConfirmCopyToAll, UP.CopyUnitSettings
local Schema, UnitSectionShared = M.ControlSchema, M.UnitSectionsShared or {}

local UF_COPY_TARGET_ORDER = { "player", "target", "targettarget", "focustarget", "focus", "boss", "arena", "pet", "pettarget", "all" }
-- The Copy To popup offers only frames the client can produce
-- (MSUF.Client.SupportsUnit): WoW Forever has no arena, TBC no boss, and
-- Classic Era no focus, focus target, boss or arena frames.
if type(M.SupportsFrameScope) == "function" then
    local kept = {}
    for i = 1, #UF_COPY_TARGET_ORDER do
        local target = UF_COPY_TARGET_ORDER[i]
        if target == "all" or M.SupportsFrameScope(target) then kept[#kept + 1] = target end
    end
    UF_COPY_TARGET_ORDER = kept
end
local UF_COPY_TARGET_WIDTHS = { player = 48, target = 50, targettarget = 38, focustarget = 34, focus = 48, boss = 46, arena = 50, pet = 38,
    pettarget = 40, all = 38 }
local UF_COPY_TARGET_SHORT_LABELS = { targettarget = "ToT", focustarget = "FT", pettarget = "PT", boss = "Boss", arena = "Arena", all = "All" }
-- Copy To: the status line after a copy, the shared target and the popup that runs it.
local UnitCopy = {
    failures = {
        no_categories = "No copy categories selected.",
        unsupported_aura_scope = "Aura settings are only available for Player, Target, Focus, Boss, and Arena Frames.",
        aura_copy_unavailable = "Aura settings are only available for Player, Target, Focus, Boss, and Arena Frames.",
        unsupported_castbar_scope = "Castbar settings are only available for Player, Target, Focus, Boss, and Arena Frames.",
    },
}
function UnitCopy.NormalizeDest(src)
    local dest = M.unitCopyTarget or (DefaultCopyTarget and DefaultCopyTarget(src)) or "target"
    if dest == src then dest = (DefaultCopyTarget and DefaultCopyTarget(src)) or "target" end
    M.unitCopyTarget = dest
    return dest
end
function UnitCopy.DefaultScopes()
    if type(NewCopyScopeDefaults) == "function" then return NewCopyScopeDefaults() end
    local t = {}
    for i = 1, #UF_COPY_CATEGORIES do
        local cat = UF_COPY_CATEGORIES[i]
        t[cat.key] = cat.default ~= false
    end
    return t
end
-- Status line after a copy: success names the target and any skipped categories, failure says why.
function UnitCopy.Feedback(popup, destinationLabel, applied, result)
    result = type(result) == "table" and result or {}
    if applied == true then
        local message = M.Format("Copied to %s", destinationLabel)
        if result.auraSkipped == true then
            message = message .. " " .. M.Tr("Aura settings were skipped for unsupported UnitFrames.")
        end
        if result.castbarSkipped == true then
            message = message .. " " .. M.Tr("Castbar settings were skipped for UnitFrames without Castbars.")
        end
        local skipped = result.auraSkipped == true or result.castbarSkipped == true
        if M.ShowStatusFeedback then
            M.ShowStatusFeedback(message, skipped and "warning" or "ok", 1.8, true)
        end
        popup:Hide()
        return
    end
    if M.ShowStatusFeedback then M.ShowStatusFeedback(UnitCopy.failures[result.reason] or "Nothing was copied.", "warning", 2.0) end
end
function UnitCopy.Run(unit, popup, copyScopes)
    -- Copy popup buttons deliberately bypass the generic combat-click
    -- proxy so this action owns the failure path instead of becoming a
    -- silent no-op before CopyUnitSettings is reached.
    if M.BlockCombatAction and M.BlockCombatAction() then return false end
    local dest = UnitCopy.NormalizeDest(unit)
    local destinationLabel = dest == "all" and M.Tr("All") or UnitTopLabel(dest)
    local function RunCopy(allConfirmed)
        return CopyUnitSettings(unit, dest, copyScopes, function(applied, result)
            UnitCopy.Feedback(popup, destinationLabel, applied, result)
        end, allConfirmed == true)
    end
    local historyKey = "unit:copy:" .. tostring(unit)
    if dest == "all" and type(ConfirmCopyToAll) == "function" then
        -- Confirm before opening the history transaction. The old order
        -- committed an empty undo step and announced success even when
        -- the player cancelled the confirmation dialog.
        ConfirmCopyToAll(function()
            M.RunWithHistory("Copy Unit Settings", historyKey, function() RunCopy(true) end)
        end)
        return true
    else
        return M.RunWithHistory("Copy Unit Settings", historyKey, RunCopy)
    end
end
function UnitCopy.MakePopup(ctx, copy, unit)
    M.unitCopyScopes = (type(M.unitCopyScopes) == "table") and M.unitCopyScopes or UnitCopy.DefaultScopes()
    local copyScopes = M.unitCopyScopes
    return UnitSectionShared.MakeScopeCopyPopup and UnitSectionShared.MakeScopeCopyPopup(copy, {
        controlDomain = "unit",
        controlPageKey = ctx and ctx.key,
        controlPath = "copy",
        declareControl = function(widget) Schema.Owned(widget, unit, "copy") end,
        width = 420,
        height = 304,
        categories = UF_COPY_CATEGORIES,
        scopes = copyScopes,
        targets = UF_COPY_TARGET_ORDER,
        targetWidths = UF_COPY_TARGET_WIDTHS,
        sourceKey = function() return unit end,
        sourceLabel = UnitTopLabel,
        targetLabelText = function(key) return UF_COPY_TARGET_SHORT_LABELS[key] or UnitTopLabelKey(key) end,
        selectedTarget = function() return UnitCopy.NormalizeDest(unit) end,
        isTargetVisible = function(key, source) return key ~= source end,
        onTargetClick = function(key) M.unitCopyTarget = key end,
        runLabel = "Copy Selected",
        runWidth = 128,
        onPopupCreated = function(popup)
            popup._msuf2GuidedNoScroll = true
            -- The one-row target strip keeps ToT/FT/PT compact; hover names the frame in full.
            for _, key in ipairs({ "targettarget", "focustarget", "pettarget" }) do
                local chip = popup._targetBtns and popup._targetBtns[key]
                if chip and M.AddTooltip then M.AddTooltip(chip, UnitTopLabelKey(key), nil, { hook = true }) end
            end
        end,
        onRun = function(_, popup) return UnitCopy.Run(unit, popup, copyScopes) end,
    })
end
UP.MakeCopyPopup = UnitCopy.MakePopup
