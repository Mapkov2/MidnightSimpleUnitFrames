-- GroupIndicators: the Spell Icons model the Spell indicators part's rows (Specs/MSUF_Menu2_Specs_GroupIndicators.lua) read:
-- the style and record owners, the spell commands, preview all, and the selected spell's read, write and policy functions.
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.GroupIndicatorsParts
local C_Timer = Parts.C_Timer
local ControlMeta = Parts.ControlMeta
local CurrentAuraColor = Parts.CurrentAuraColor
local CurrentScope = Parts.CurrentScope
local CurrentSpellAura = Parts.CurrentSpellAura
local CurrentSpellConfig = Parts.CurrentSpellConfig
local CurrentSpellIsExternalDefensive = Parts.CurrentSpellIsExternalDefensive
local CurrentSpellMultiSpec = Parts.CurrentSpellMultiSpec
local CustomBuffSpellIDListText = Parts.CustomBuffSpellIDListText
local CustomBuffSpellIDs = Parts.CustomBuffSpellIDs
local EffectiveSpellSpec = Parts.EffectiveSpellSpec
local EnsureSpellDefaults = Parts.EnsureSpellDefaults
local ExternalAutoBlacklistActive = Parts.ExternalAutoBlacklistActive
local FrameEffectConfig = Parts.FrameEffectConfig
local IsAllSpecsSpellSpec = Parts.IsAllSpecsSpellSpec
local PlacedConfig = Parts.PlacedConfig
local QueueSpellIndicators = Parts.QueueSpellIndicators
local RefreshGFPreview = Parts.RefreshGFPreview
local SPELL_INDICATORS_121_PTR_DISABLED = Parts.SPELL_INDICATORS_121_PTR_DISABLED
local Schema = Parts.Schema
local SpellIndicators = Parts.SpellIndicators
local StepMeta = Parts.StepMeta
local floor = Parts.floor
local max = Parts.max
local min = Parts.min
local UsesWeakenedSoulFilter = MSUF.GF.SpellIndicatorUsesWeakenedSoulFilter
local WEAKENED_SOUL_DUPLICATES_REASON = "The debuff filter workaround for Weakened Soul cannot hide duplicate icons."

local function CombatLocked()
    if type(M.IsConfigCombatLocked) == "function" then return M.IsConfigCombatLocked() == true end
    return (InCombatLockdown and InCombatLockdown()) or MSUF.PublicGlobals.MSUF_InCombat == true
end
local function RefreshPreviewOnly(scope)
    if CombatLocked() then return false end
    if type(RefreshGFPreview) == "function" then RefreshGFPreview(scope or CurrentScope(), { spellOnly = true }) end
    return true
end
-- iconScale is the slider the lifecycle hooks (nil when the editor only reads the declaration).
local function IconScaleLifecycle(iconScale)
    local pendingApply, pendingScope, releaseScheduled
    local function FlushRuntime()
        if not pendingApply then return end
        if CombatLocked() then
            releaseScheduled = nil
            return false
        end
        local scope = pendingScope or CurrentScope()
        pendingApply, pendingScope, releaseScheduled = nil, nil, nil
        QueueSpellIndicators(scope, "auras")
        return true
    end
    local function ScheduleRelease()
        if not pendingApply or releaseScheduled or CombatLocked() then return end
        releaseScheduled = true
        if C_Timer and type(C_Timer.After) == "function" then C_Timer.After(0, FlushRuntime) else FlushRuntime() end
    end
    return {
        get = function() return tonumber(SpellIndicators(CurrentScope()).iconScale) or 100 end,
        customSetReason = "Changes preview or editor selection state through its existing owner.", set = function(value)
            value = floor((tonumber(value) or 100) + 0.5)
            local scope = CurrentScope()
            if pendingApply and pendingScope ~= scope then FlushRuntime() end
            local si = SpellIndicators(scope)
            if si.iconScale == value then return end
            si.iconScale = value
            pendingApply = true
            pendingScope = scope
            if (iconScale and iconScale._msuf2SliderActive) == true or releaseScheduled then RefreshPreviewOnly(scope) else FlushRuntime() end
        end,
        default = 100,
        afterBind = function()
            iconScale:HookScript("OnMouseUp", ScheduleRelease)
            iconScale:HookScript("OnHide", FlushRuntime)
            iconScale:HookScript("OnShow", FlushRuntime)
        end,
    }
end

local function Style(kind)
    local si = SpellIndicators(kind or CurrentScope())
    if type(si.style) ~= "table" then si.style = {} end
    return si.style
end
local function StyleMeta(ctx, path, step)
    local meta = step and StepMeta(ctx, path, step) or ControlMeta(ctx, path)
    local suffix = path == "spell.icon_zoom" and "iconZoom"
        or (path == "spell.icon_scale" and "iconScale" or path:match("^spell%.style%.(.+)$"))
    if suffix then
        -- Scope changes refresh these rows in place, so a key captured while
        -- building would become stale. The widget command resolves
        -- CurrentScope() at execution time, matching every other Group control.
        meta.searchSettingKeys = nil
        meta.searchSettingKeyPatterns = nil
    end
    return meta
end
-- The binder owner of the Spell Icon Style rows (a fresh table per call).
local function StyleOwner()
    return { config = Style, scope = CurrentScope, recordPath = "spellIndicators.style.",
        changed = function(scope) QueueSpellIndicators(scope, "auras") end,
        path = "spell.style.", meta = StyleMeta, stepMeta = StyleMeta, strictToggles = true, rawNumber = true }
end
-- The binder owners of the selected spell's records: its Show on Frame placement, its health bar highlight and the spell itself.
local SPELL_RECORDS = {
    placed = { config = PlacedConfig, recordPath = "spellIndicators.specs.{spec}.{spell}.placed.", path = "spell.placed." },
    frame = { config = FrameEffectConfig, recordPath = "spellIndicators.specs.{spec}.{spell}.frame.", path = "spell.frame." },
    selected = { config = CurrentSpellConfig, recordPath = "spellIndicators.specs.{spec}.{spell}.", path = "spell.selected." },
}
local function RecordOwner(which)
    local record = SPELL_RECORDS[which]
    return { config = record.config, scope = CurrentScope, recordPath = record.recordPath,
        companionWrites = { "gf_{scope}.spellIndicators.specs.{spec}" },
        changed = QueueSpellIndicators, path = record.path, meta = ControlMeta, stepMeta = StepMeta }
end
-- Opacity shows percent (kept as a fraction, 0.1 to 1); Swipe Direction shows a name and keeps a flag.
local function StyleAlphaGet() return floor(((tonumber(Style().alpha) or 1) * 100) + 0.5) end
local function StyleAlphaConvert(value) return min(1, max(0.1, (tonumber(value) or 100) / 100)) end
local function SwipeDirectionGet() return Style().cooldownSwipeReverse == true and "REVERSE" or "NORMAL" end
local function SwipeDirectionConvert(value) return value == "REVERSE" end
Parts.StyleAlphaGet, Parts.StyleAlphaConvert, Parts.SwipeDirectionGet, Parts.SwipeDirectionConvert =
    StyleAlphaGet, StyleAlphaConvert, SwipeDirectionGet, SwipeDirectionConvert
Parts.SpellStyleOwner, Parts.SpellRecordOwner = StyleOwner, RecordOwner
Parts.IconScaleLifecycle, Parts.RefreshSpellPreviewOnly = IconScaleLifecycle, RefreshPreviewOnly
Parts.WEAKENED_SOUL_DUPLICATES_REASON, Parts.UsesWeakenedSoulFilter = WEAKENED_SOUL_DUPLICATES_REASON, UsesWeakenedSoulFilter

local function TrackedSpecCommand(RefreshSpellIndicatorState, RequestSpellControlRefresh)
    return {
    get = function()
        local cfg = SpellIndicators(CurrentScope())
        local specKey = CurrentSpellMultiSpec(CurrentScope())
        if IsAllSpecsSpellSpec(specKey) then return true end
        return cfg.spec == "multi" and specKey ~= "" and cfg.multiSpecs and cfg.multiSpecs[specKey] == true
    end,
    companionWrites = { "gf_{scope}.spellIndicators.multiSpecs", "gf_{scope}.spellIndicators.specs.{spec}" },
    write = { source = function()
        local cfg = SpellIndicators(CurrentScope())
        cfg.multiSpecs = cfg.multiSpecs or {}
        return cfg.multiSpecs
    end,
        resolve = function()
            return "gf_" .. CurrentScope() .. ".spellIndicators.multiSpecs." .. CurrentSpellMultiSpec(CurrentScope())
        end,
        accept = function()
            local key = CurrentSpellMultiSpec(CurrentScope())
            return key ~= "" and not IsAllSpecsSpellSpec(key)
        end,
        targetAvailable = function()
            local key = CurrentSpellMultiSpec(CurrentScope())
            return key ~= "" and not IsAllSpecsSpellSpec(key)
        end,
        convert = function(value) return value and true or nil end,
        after = function()
            QueueSpellIndicators(CurrentScope())
            RefreshGFPreview()
            RefreshSpellIndicatorState()
            RequestSpellControlRefresh("gf-spell-multi-track")
        end
    } --[[schema setter: J5.Spell.Tracked]]
    }
end
-- The typed commands of the Show spell indicators, Spec and multi-spec rows. The two functions run after a write; the editor
-- refreshes its rows itself and hands in functions that do nothing.
local function SpellCommands(RefreshSpellIndicatorState, RequestSpellControlRefresh)
    local function ChangedSpec(kind, reason)
        EnsureSpellDefaults(kind, EffectiveSpellSpec(kind))
        CurrentSpellAura(kind)
        QueueSpellIndicators(kind)
        RefreshGFPreview()
        RefreshSpellIndicatorState()
        RequestSpellControlRefresh(reason)
    end
    return {
        enabled = {
        get = function()
            if SPELL_INDICATORS_121_PTR_DISABLED then return false end
            return SpellIndicators(CurrentScope()).enabled == true
        end,
        customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
            writeTargets = Schema.Record({ "gf_{scope}.spellIndicators" }),
        set = function(value)
            if SPELL_INDICATORS_121_PTR_DISABLED then
                SpellIndicators(CurrentScope()).enabled = false
                QueueSpellIndicators(CurrentScope())
                RefreshSpellIndicatorState()
                return
            end
            SpellIndicators(CurrentScope()).enabled = value and true or false
            EnsureSpellDefaults(CurrentScope(), EffectiveSpellSpec(CurrentScope()))
            QueueSpellIndicators(CurrentScope())
            RefreshSpellIndicatorState()
        end,
        },
        spec = {
        get = function() return SpellIndicators(CurrentScope()).spec or "auto" end,
        customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
            writeTargets = Schema.Record({ "gf_{scope}.spellIndicators" }),
        set = function(value)
            local kind = CurrentScope()
            SpellIndicators(kind).spec = value or "auto"
            ChangedSpec(kind, "gf-spell-spec")
        end,
        },
        multiSpec = {
        get = function() return CurrentSpellMultiSpec(CurrentScope()) end,
        customSetReason = "Changes editor selection or input state rather than a fixed profile field.",
            writeTargets = Schema.Record({ "gf_{scope}.spellIndicators" }),
        set = function(value)
            local kind = CurrentScope()
            M.gfSpellMultiSpecSelection = M.gfSpellMultiSpecSelection or {}
            M.gfSpellMultiSpecSelection[kind] = value or ""
            ChangedSpec(kind, "gf-spell-multi-spec")
        end,
        },
        tracked = TrackedSpecCommand(RefreshSpellIndicatorState, RequestSpellControlRefresh),
    }
end
-- The record the selected spell's Layer slider edits: the spell's own, or the section's while no spell is selected.
local function SelectedSpellConfigTable()
    return CurrentSpellConfig(CurrentScope(), true) or SpellIndicators(CurrentScope())
end
Parts.SpellCommands, Parts.SelectedSpellConfigTable = SpellCommands, SelectedSpellConfigTable
-- Preview all spells: menu state of the shown group, read by the group preview and set by the editor's row.
local function PreviewAllSpells()
    local previewAllState = M.gfPreviewAllSpecSpellIcons
    return type(previewAllState) == "table" and previewAllState[CurrentScope()] == true
end
local function SetPreviewAllSpells(enabled)
    if type(M.IsConfigCombatLocked) == "function" and M.IsConfigCombatLocked() then return false end
    if (InCombatLockdown and InCombatLockdown()) or MSUF.PublicGlobals.MSUF_InCombat == true then return false end
    M.gfPreviewAllSpecSpellIcons = M.gfPreviewAllSpecSpellIcons or {}
    M.gfPreviewAllSpecSpellIcons[CurrentScope()] = enabled == true or nil
    RefreshGFPreview()
    return true
end
Parts.PreviewAllSpells, Parts.SetPreviewAllSpells = PreviewAllSpells, SetPreviewAllSpells

-- The read, write and policy functions of the editor's selected-spell rows.
local function SpellIDsText(value)
    local ids = CustomBuffSpellIDs(value)
    return ids and CustomBuffSpellIDListText(ids) or ""
end
local ONLY_MINE_SET = "Resolves the currently selected record or text slot at input time."
-- The first edit of Only show my casts materializes this spell's stock placement and frame effect.
local ONLY_MINE_COMPANIONS = {
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}._msufCustomOnlyOwnExplicit",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.enabled",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.type",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.anchor",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.x",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.y",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.size",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.frame.type",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.frame.color",
    "gf_{scope}.spellIndicators.specs.{spec}.{spell}.frame.priority",
}
local function OnlyMineGet()
    local cfg = CurrentSpellConfig(CurrentScope(), false)
    if not cfg then return false end
    if cfg.custom == true and cfg._msufCustomOnlyOwnExplicit ~= true then return false end
    return cfg.onlyOwn ~= false
end
local function OnlyMineSet(value)
    local cfg = CurrentSpellConfig(CurrentScope(), true)
    if cfg then
        if cfg.custom == true then cfg._msufCustomOnlyOwnExplicit = true end
        cfg.onlyOwn = value and true or false
    end
    QueueSpellIndicators(CurrentScope())
end
local function AutoBlacklistGet()
    local kind = CurrentScope()
    local cfg, specKey, auraName = CurrentSpellConfig(kind, false)
    if UsesWeakenedSoulFilter(specKey, auraName, cfg) then return false end
    if CurrentSpellIsExternalDefensive(kind) and ExternalAutoBlacklistActive(kind) then return true end
    return cfg and cfg.autoBlacklist == true or false
end
local function AutoBlacklistAccept()
    local cfg, specKey, auraName = CurrentSpellConfig(CurrentScope(), false)
    return not UsesWeakenedSoulFilter(specKey, auraName, cfg)
end
-- What choosing a Display as shape or a health bar effect writes into a fresh record.
local function PlacedDefaults(placed)
    placed.type = placed.type or "icon"
    placed.anchor = placed.anchor or "TOPLEFT"
    placed.size = tonumber(placed.size) or 18
    placed.cooldownSize = tonumber(placed.cooldownSize) or 8
    placed.growth = placed.growth or "RIGHTDOWN"
    if placed.barSmoothFill == nil then placed.barSmoothFill = false end
    if placed.barShowTimer == nil then placed.barShowTimer = false end
    placed.barTimerAnchor = placed.barTimerAnchor or "CENTER"
    placed.barTimerX = tonumber(placed.barTimerX) or 0
    placed.barTimerY = tonumber(placed.barTimerY) or 0
    if placed.showCooldownSwipe == nil then placed.showCooldownSwipe = true end
end
local function FrameDefaults(frame)
    if not frame.color then
        local c = CurrentAuraColor(CurrentScope())
        frame.color = { c[1] or 1, c[2] or 1, c[3] or 1, 0.8 }
    end
    frame.priority = frame.priority or 5
    frame.layer = tonumber(frame.layer) or 0
    frame.strata = frame.strata or "AUTO"
end
-- The Selected Spell Color and Health bar highlight color shortcuts: the context color options the editor opens through its own
-- button.
local function SpellColorOptions()
    return {
        title = "Selected Spell Color",
        note = "The selected spell color is shared by its bar, square, and icon glow.",
        tooltipTitle = "Selected Spell Color",
        tooltipText = "The selected spell color is shared by its bar, square, and icon glow.",
        historySource = "menu:group-spell-indicator-color",
        getTargets = function()
            local kind = CurrentScope()
            return {{
                label = "Selected Spell Color",
                getRGB = function()
                    local cfg = CurrentSpellConfig(kind, false)
                    local color = cfg and type(cfg.color) == "table" and cfg.color or CurrentAuraColor(kind)
                    return color[1] or 1, color[2] or 1, color[3] or 1
                end,
                setRGB = function(r, g, bcol)
                    local cfg = CurrentSpellConfig(kind, true)
                    if cfg then
                        local alpha = type(cfg.color) == "table" and cfg.color[4] or 1
                        cfg.color = { r, g, bcol, alpha }
                        QueueSpellIndicators(kind)
                    end
                end,
            }}
        end,
    }
end
local function FrameColorOptions()
    return {
        title = "Health bar highlight",
        tooltipTitle = "Health bar highlight",
        historySource = "menu:group-spell-frame-color",
        getTargets = function()
            local kind = CurrentScope()
            return {{
                label = "Health bar highlight",
                getRGB = function()
                    local frame = FrameEffectConfig(kind, false)
                    local color = frame and frame.color or CurrentAuraColor(kind)
                    return color[1] or 1, color[2] or 1, color[3] or 1
                end,
                setRGB = function(r, g, bcol)
                    local frame = FrameEffectConfig(kind, true)
                    if frame then
                        -- Same order as the Tint Alpha slider, which keeps both in step.
                        local alpha = frame.alpha or (frame.color and frame.color[4]) or 0.8
                        frame.color = { r, g, bcol, alpha }
                    end
                    QueueSpellIndicators(kind)
                end,
            }}
        end,
    }
end
-- The Tint Alpha slider shows percent, keeps a fraction, and moves the color's own alpha with it.
local function FrameAlphaGet()
    local frame = FrameEffectConfig(CurrentScope(), false)
    return floor(((frame and (frame.alpha or (frame.color and frame.color[4])) or 0.25) * 100) + 0.5)
end
local function FrameAlphaConvert(value) return (tonumber(value) or 25) / 100 end
local function FrameAlphaAfterWrite(frame, alpha) if frame.color then frame.color[4] = alpha end end
Parts.FrameAlphaGet, Parts.FrameAlphaConvert, Parts.FrameAlphaAfterWrite = FrameAlphaGet, FrameAlphaConvert, FrameAlphaAfterWrite
Parts.PlacedDefaults, Parts.FrameDefaults = PlacedDefaults, FrameDefaults
Parts.SpellColorOptions, Parts.FrameColorOptions = SpellColorOptions, FrameColorOptions
Parts.SpellIDsText, Parts.OnlyMineGet, Parts.OnlyMineSet, Parts.ONLY_MINE_COMPANIONS = SpellIDsText, OnlyMineGet, OnlyMineSet, ONLY_MINE_COMPANIONS
Parts.AutoBlacklistGet, Parts.AutoBlacklistAccept, Parts.ONLY_MINE_SET = AutoBlacklistGet, AutoBlacklistAccept, ONLY_MINE_SET
