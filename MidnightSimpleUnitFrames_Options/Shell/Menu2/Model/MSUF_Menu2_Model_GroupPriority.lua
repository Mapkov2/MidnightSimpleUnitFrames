--- Menu2 Priority Frames model.
---
--- Priority Frames are profile-wide and inherit the active Party/Raid
--- visual spec. This model owns the value lists and the option write and calls the dedicated
--- Priority runtime API; it never rebuilds the normal group headers.
local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local GP = M.GroupPage or {}
local GF = GP.GF

local PLACEMENT_VALUES = M.ValueTextList(
    "RAID_RIGHT", "Right of group frames",
    "RAID_LEFT", "Left of group frames",
    "RAID_TOP", "Above group frames",
    "RAID_BOTTOM", "Below group frames",
    "FREE", "Free position"
)
local GROWTH_VALUES = M.ValueTextList(
    "DOWN", "Down",
    "UP", "Up",
    "RIGHT", "Right",
    "LEFT", "Left"
)
local SLOT_VALUES = {
    { value = 1, text = "1" }, { value = 2, text = "2" }, { value = 3, text = "3" },
    { value = 4, text = "4" }, { value = 5, text = "5" },
}
GP.PRIORITY_VALUES = { place = PLACEMENT_VALUES, growth = GROWTH_VALUES, slots = SLOT_VALUES }

local Tr = M.Tr

local function PriorityConf()
    local gf = GF()
    if gf and type(gf.GetPriorityConf) == "function" then return gf.GetPriorityConf() end
    local db = type(M.EnsureDB) == "function" and M.EnsureDB() or MSUF_DB
    if type(db) ~= "table" then return {} end
    if type(db.gf_priority) ~= "table" then db.gf_priority = {} end
    return db.gf_priority
end

local function RequestPageRefresh(ctx, reason)
    if type(M.RequestRefresh) == "function" then return M.RequestRefresh(ctx, reason or "priority-ui") end
    if type(M.Refresh) == "function" then return M.Refresh(ctx) end
end

local function SetPriorityOption(ctx, key, value, label)
    local conf = PriorityConf()
    if conf[key] == value then return false end
    local gf = GF()
    local changed = false
    local function Write()
        if gf and type(gf.SetPriorityOption) == "function" then
            changed = gf.SetPriorityOption(key, value) ~= false
        else
            conf[key] = value
            changed = true
            if gf and type(gf.RequestPriorityApply) == "function" then
                gf.RequestPriorityApply(key, "menu-option-" .. tostring(key))
            end
        end
        return changed
    end
    if type(M.RunWithHistory) == "function" then
        M.RunWithHistory(M.TranslatedHistoryLabel(label and Tr(label) or M.Format("Priority Frames %s", tostring(key))),
            "group:priority:" .. tostring(key), Write)
    else
        Write()
    end
    if changed then RequestPageRefresh(ctx, "priority-option-" .. tostring(key)) end
    return changed
end

M.GroupFrameAppearance.SetPriorityOption = SetPriorityOption

-- The reads the priority tools (Tools/MSUF_Menu2_Tools_GroupPriority.lua) share with the option write.
M.GroupPriorityParts = { PriorityConf = PriorityConf, RequestPageRefresh = RequestPageRefresh }
