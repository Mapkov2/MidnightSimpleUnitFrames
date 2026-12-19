-- Bars model: the corner rounding and slanted bar shape writes. The saved-key writes are the core's
-- (Runtime/MSUF_FrameShapes.lua), shared with the host API; the rows' refreshes and the Suite targets stay here.
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.GlobalBarsParts
local Bars = Parts.Bars
local CurrentBarsScope = Parts.CurrentBarsScope
local DB = Parts.DB
local FrameShapes = MSUF.FrameShapes
local SLANTED_DIRECTION_VALUES = Parts.SLANTED_DIRECTION_VALUES
local ScopeDBKeys = Parts.ScopeDBKeys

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
    if FrameShapes.AnySlanted(DB()) then return true end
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
local function RefreshSlanted(ctx, reason)
    if Parts.ApplyRoundedRuntime then Parts.ApplyRoundedRuntime() end
    if M.RequestRefresh then M.RequestRefresh(ctx, reason) end
end
local function SetSlantedEnabled(ctx, value)
    if FrameShapes.WriteSlanted(DB(), value == true) then RefreshSlanted(ctx, "slanted-bar-enabled") end
end
-- A frame family's switch: turning it on applies the shape to every frame in that family.
local function SlantedChoiceChanged(ctx, row, value)
    if value and row.presetKeys then FrameShapes.SlantScopes(DB(), row.presetKeys) end
    RefreshSlanted(ctx, "slanted-" .. row.id)
end
-- One click turns slanted bars on for every unit and group frame, and for the Suite's registered targets: one undo step.
local function ApplySlantedPreset(ctx)
    local function Write()
        local bars = Bars()
        local changed = FrameShapes.SlantScopes(DB(), FrameShapes.ALL_KEYS)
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
