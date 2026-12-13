-- Bars model: the corner rounding and slanted bar shape writes.
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.GlobalBarsParts
local Bars = Parts.Bars
local CurrentBarsScope = Parts.CurrentBarsScope
local DB = Parts.DB
local FILE = Parts.FILE
local SLANTED_DIRECTION_VALUES = Parts.SLANTED_DIRECTION_VALUES
local SLANTED_PRESET_GROUPS = Parts.SLANTED_PRESET_GROUPS
local SLANTED_PRESET_UNITS = Parts.SLANTED_PRESET_UNITS
local ScopeDBKeys = Parts.ScopeDBKeys

local function SlantedStylesSelected(keys)
    local db = DB()
    local function InScope(scope)
        for _, key in ipairs(scope) do
            if db[key] and db[key].frameBarShape == "SLANTED" then return true end
        end
        return false
    end
    if keys then return InScope(keys) end
    return InScope(SLANTED_PRESET_UNITS) or InScope(SLANTED_PRESET_GROUPS)
end

-- The Suite's nameplate slanting follows the preset and the switch without drawing core UI: a target has no row, scope
-- entry or preview sample. Registering a key again replaces its target.
local slantedPresetTargets = {}
function M.RegisterSlantedPresetTarget(key, target)
    if type(key) ~= "string" or key == "" or type(target) ~= "table"
        or not (target.getEnabled and target.setEnabled) then return false end
    slantedPresetTargets[key] = target
    return true
end

local function SlantedSwitchOn()
    local saved = Bars().slantedBarsEnabled
    if saved ~= nil then return saved == true end
    if SlantedStylesSelected() then return true end
    for _, target in pairs(slantedPresetTargets) do
        if target.getEnabled() == true then return true end
    end
    return false
end

local function SlantedDirectionForScope()
    local keys = ScopeDBKeys(CurrentBarsScope())
    local value = keys and DB()[keys[1]] and DB()[keys[1]].slantedBarDirection
        or (not keys and Bars().slantedBarDirection)
    for i = 1, #SLANTED_DIRECTION_VALUES do
        if SLANTED_DIRECTION_VALUES[i].value == value then return value end
    end
    return keys and "DEFAULT" or "RIGHT_DOWN"
end
local function SetSlantedDirectionForScope(value)
    local keys = ScopeDBKeys(CurrentBarsScope())
    local allowed = keys and value == "DEFAULT"
    for i = 1, #SLANTED_DIRECTION_VALUES do
        if SLANTED_DIRECTION_VALUES[i].value == value then
            allowed = true
            break
        end
    end
    if not allowed then return false end
    if value == "DEFAULT" then value = nil end
    if not keys then
        if Bars().slantedBarDirection == value then return false end
        Bars().slantedBarDirection = value
        return true
    end
    local db, changed = DB(), false
    for i = 1, #keys do
        local entry = db[keys[i]]
        if not entry and value ~= nil then
            entry = {}
            db[keys[i]] = entry
        end
        if entry and entry.slantedBarDirection ~= value then
            entry.slantedBarDirection, changed = value, true
        end
    end
    return changed
end

-- The slanted writes below run for the editor rows (Specs/MSUF_Menu2_Specs_BarsGlobal.lua): `ctx` is the row's context.
local function ApplySlantedToScope(keys)
    local db, changed = DB(), false
    for _, key in ipairs(keys) do
        db[key] = db[key] or {}
        if db[key].frameBarShape ~= "SLANTED" then db[key].frameBarShape, changed = "SLANTED", true end
    end
    return changed
end
local function ApplySlantedToAll()
    local units = ApplySlantedToScope(SLANTED_PRESET_UNITS)
    return ApplySlantedToScope(SLANTED_PRESET_GROUPS) or units
end
local function RefreshSlanted(ctx, reason)
    if Parts.ApplyRoundedRuntime then Parts.ApplyRoundedRuntime() end
    if M.RequestRefresh then M.RequestRefresh(ctx, reason) end
end
-- Turning the switch on restyles every enabled unit and group family, and replaces the rounded style.
-- If every slanted target was turned off earlier, restore the default unit and group targets so the
-- master switch never turns on as a silent no-op.
local function SetSlantedEnabled(ctx, value)
    value = value == true
    local bars = Bars()
    local switchStyle = value and bars.roundedFramesEnabled == true
    local restoreTargets = value and bars.slantedUnitFrames == false and bars.slantedGroupFrames == false
        and bars.slantedCastbars ~= true and bars.slantedClassResources ~= true
    local needsApply = value and not SlantedStylesSelected()
    if bars.slantedBarsEnabled == value and not switchStyle and not needsApply and not restoreTargets then return end
    bars.slantedBarsEnabled = value
    if switchStyle then bars.roundedFramesEnabled = false end
    if restoreTargets then
        bars.slantedUnitFrames = true
        bars.slantedGroupFrames = true
    end
    if value then
        if bars.slantedUnitFrames ~= false then ApplySlantedToScope(SLANTED_PRESET_UNITS) end
        if bars.slantedGroupFrames ~= false then ApplySlantedToScope(SLANTED_PRESET_GROUPS) end
    end
    RefreshSlanted(ctx, "slanted-bar-enabled")
end
-- A frame family's switch: turning it on applies the shape to every frame in that family.
local function SlantedChoiceChanged(ctx, row, value)
    if value and row.presetKeys then ApplySlantedToScope(row.presetKeys) end
    RefreshSlanted(ctx, "slanted-" .. row.id)
end
-- One click turns slanted bars on for every unit and group frame, and for the Suite's registered targets: one undo step.
local function ApplySlantedPreset(ctx)
    local function Write()
        local bars = Bars()
        local changed = ApplySlantedToAll()
        if bars.slantedBarsEnabled ~= true then bars.slantedBarsEnabled, changed = true, true end
        if bars.slantedUnitFrames ~= true then bars.slantedUnitFrames, changed = true, true end
        if bars.slantedGroupFrames ~= true then bars.slantedGroupFrames, changed = true, true end
        for _, target in pairs(slantedPresetTargets) do
            if not target.getEnabled() and target.setEnabled(true) then changed = true end
        end
        if not changed then return false end
        RefreshSlanted(ctx, "slanted-bar-preset")
        return true
    end
    if type(M.RunWithHistory) == "function" then
        M.RunWithHistory("Apply slanted bars to all frames", "bars:slanted-preset", Write)
    else
        Write()
    end
end

-- The Cut direction row of the editor spec (Specs/MSUF_Menu2_Specs_Health.lua) reads and writes through these, and the Frame
-- shape rows (Specs/MSUF_Menu2_Specs_BarsGlobal.lua) through the rest.
Parts.SlantedDirectionForScope = SlantedDirectionForScope
Parts.SetSlantedDirectionForScope = SetSlantedDirectionForScope
Parts.SlantedSwitchOn = SlantedSwitchOn
Parts.SetSlantedEnabled = SetSlantedEnabled
Parts.SlantedChoiceChanged = SlantedChoiceChanged
Parts.ApplySlantedPreset = ApplySlantedPreset
