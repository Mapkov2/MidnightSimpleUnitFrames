-- Class-resource editor source: the descriptor and the row accessors the Power specs share. The page body lives in the specs.
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.ClassPowerPageParts
local floor = Parts.floor
local Bars = Parts.Bars
local BoolValue = Parts.BoolValue
local NumValue = Parts.NumValue
local SetValue = Parts.SetValue
local Player = Parts.Player
local PlayerFrameWidth = Parts.PlayerFrameWidth
local PlayerPowerOutline = Parts.PlayerPowerOutline
local SetPlayerPowerOutline = Parts.SetPlayerPowerOutline
local SetPlayerTextValue = Parts.SetPlayerTextValue
local NormalizeDetachedPowerTextPreset = Parts.NormalizeDetachedPowerTextPreset
local SetDetachedPowerTextPreset = Parts.SetDetachedPowerTextPreset
local Page = Parts.Page
function Page.RowAccessors(page, row, source, apply)
    local key, default, kind, policy = row.field, row[3], row[1], row.policy
    apply = row.apply or apply
    row.source, row.apply = source, apply
    row.roundStep = kind == "slider"
    if not policy then return end
    row.workspace = "classpower"
    if policy == "comboColorMode" then
        row.companionWrites = { "bars.classPowerSlotColorModes.COMBO_POINTS" }
        return function() return M.ColorsPage.GetClassPowerSlotMode("COMBO_POINTS") end,
            function(value) M.ColorsPage.SetClassPowerSlotMode("COMBO_POINTS", value) end
    elseif policy == "playerPowerOutline" then
        row.companionWrites = { "player.powerBarBorderEnabled", "player.powerBarBorderThickness" }
        row.roundStep = false
        return PlayerPowerOutline, function(value) SetPlayerPowerOutline(value, apply) end
    elseif policy == "alpha" then
        row[3] = (default or 0) * 100
        row.write = { call = SetValue, source = Bars, args = { apply },
            convert = function(value)
                value = tonumber(value) or ((default or 0) * 100)
                if value < 0 then value = 0 elseif value > 100 then value = 100 end
                return value / 100
            end } --[[schema setter: J5.ClassPower.Alpha]]
        return function()
            local value = NumValue(Bars(), key, default or 0)
            if value <= 1 then value = value * 100 end
            if value < 0 then value = 0 elseif value > 100 then value = 100 end
            return floor(value + 0.5)
        end
    elseif policy == "detachedPowerWidth" then
        row.companionWrites = { "player.detachedPowerBarSyncClassPower" }
        row[3] = nil
        return function() return tonumber(source()[key]) or PlayerFrameWidth() end,
            function(value)
                local player = source()
                player.detachedPowerBarSyncClassPower = false
                SetValue(player, key, value, apply)
            end
    elseif policy == "nilDefaultDropdown" then
        row.write = { source = source, convert = function(value) return value ~= default and value or nil end,
            after = apply } --[[schema setter: J5.ClassPower.NilDropdown]]
        return function() return source()[key] or default end
    elseif policy == "detachedTextOnBar" then
        local function WriteRecord(record, field, value)
            local function Write()
                local changed = record[field] ~= value
                if changed then record[field] = value apply() end
                return changed
            end
            return M.RunWithHistory(tostring(field), "classpower:detachedPowerText:" .. field, Write)
        end
        row.write = { source = source, call = WriteRecord, boolean = true, returns = true
        } --[[schema setter: J5.ClassPower.TextOnBar]]
        return function() return BoolValue(source(), key, default) end
    elseif policy == "detachedTextSize" then
        row.companionWrites = { "player.hpPowerTextOverride" }
        row.write = { call = SetPlayerTextValue, keyOnly = true, args = { apply },
            resolve = function() return "player." .. Page.DetachedTextSlots.SlotFontSizeKey("power") end }
        return Page.DetachedTextFontSize
    elseif policy == "detachedTextPreset" then
        return function() return NormalizeDetachedPowerTextPreset(Player()) end,
            function(value)
                SetDetachedPowerTextPreset(value)
                apply()
                page.refresh()
            end
    end
end
M.RegisterEditorSource("classpower", { title = "MSUF Class Resources", version = 23 })