local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, W = M.EditorSpecs, M.Widgets

-- The Priority Frames rows (7.0 page: Pages/MSUF_Menu2_GroupPriority.lua and GroupPriorityAppearance.lua). The strip keeps its own
-- record: every row reads GetPriorityConf and writes through SetPriorityOption, each as the Schema row the page binds minus its
-- card position. The page has no frame switch to wait for, so Specs.Resolve leaves the rows editable. Registered on the first
-- lookup, when the pages the rows borrow from are loaded.
local ID = "menu2.gf_priority.group."

-- The value lists of the dropdown and segment rows: the placement, the growth direction and the number of visible slots.
local VALUES = {
    place = M.ValueTextList("RAID_RIGHT", "Right of group frames", "RAID_LEFT", "Left of group frames", "RAID_TOP", "Above group frames",
        "RAID_BOTTOM", "Below group frames", "FREE", "Free position"),
    growth = M.ValueTextList("DOWN", "Down", "UP", "Up", "RIGHT", "Right", "LEFT", "Left"),
    slots = { { value = 1, text = "1" }, { value = 2, text = "2" }, { value = 3, text = "3" }, { value = 4, text = "4" }, { value = 5, text = "5" } },
}

-- key: the page row's key; field: the saved key below gf_priority; fallback: what a text value reads when unset; count: the
-- same for a number segment; default and round: a slider's row default and whether a write stores the nearest whole number;
-- free: the page greys the row while the strip is placed freely; tip: the row's hover help.
local ZERO_SAME = Specs.Tip("Priority frame size", "0 = same size as the group frames.")
local ROWS = {
    { path = "overview.enabled", kind = "toggle", key = "enable", field = "enabled", label = "Enable Priority Frames" },
    { path = "selection.auto_tanks", kind = "toggle", key = "autoTanks", field = "autoTanks", label = "Include tanks automatically",
        history = "Priority Frames automatic tanks" },
    { path = "placement.mode", kind = "dropdown", key = "place", field = "anchorMode", label = "Placement", values = "place",
        fallback = "RAID_RIGHT", history = "Priority Frames placement" },
    { path = "placement.growth", kind = "segment", key = "growth", field = "growth", label = "Growth", values = "growth",
        fallback = "DOWN", history = "Priority Frames growth" },
    { path = "selection.max_frames", kind = "segment", key = "slots", field = "maxFrames", label = "Visible slots", values = "slots",
        count = 5, history = "Priority Frames visible slots" },
    { path = "placement.spacing", kind = "slider", key = "spacing", field = "spacing", label = "Frame spacing", low = 0, high = 40,
        default = 2, round = true, history = "Priority Frames spacing" },
    { path = "placement.attach_gap", kind = "slider", key = "attachGap", field = "attachGap", label = "Attachment gap", low = 0,
        high = 100, default = 8, round = true, free = true, history = "Priority Frames attachment gap" },
    { path = "placement.attach_offset", kind = "slider", key = "attachOffset", field = "attachOffset", label = "Alignment shift",
        low = -200, high = 200, default = 0, round = true, free = true, history = "Priority Frames alignment shift" },
    { path = "placement.width", kind = "slider", key = "width", field = "width", label = "Priority frame width", tip = ZERO_SAME,
        low = 0, high = 500, default = 0 },
    { path = "placement.height", kind = "slider", key = "height", field = "height", label = "Priority frame height", tip = ZERO_SAME,
        low = 0, high = 200, default = 0 },
    { path = "placement.unitsPerColumn", kind = "slider", key = "unitsPerColumn", field = "unitsPerColumn",
        label = "Frames per row or column", low = 1, high = 5, default = 5 },
}

local function Conf() return M.GroupPage.GF().GetPriorityConf() end

local function ValueRow(ctx, def)
    local field, kind = def.field, def.kind
    local meta = M.GroupPage.ControlMeta(ctx, def.path, "setting")
    meta.settingKey = "gf_priority." .. field
    local write = { call = M.GroupFrameAppearance.SetPriorityOption, context = ctx, args = { def.history or def.label } }
    --[[schema setter: GroupPriority.2, GroupPriority.3, GroupPriority.4, GroupPriority.5, GroupPriority.6, GroupPriority.Sliders]]
    local row = { kind, def.key, def.default, { def.label }, write = write, meta = meta, domain = "priority", scope = "profile", tip = def.tip }
    if kind == "toggle" then
        write.strictBoolean = true
        function row.get() return Conf()[field] == true end
    elseif kind == "slider" then
        local default = def.default
        row[4] = { def.label, def.low, def.high, 1, 300 }
        meta.step, meta.roundStep = 1, true
        write.numberDefault, write.round = def.round and default or nil, def.round
        function row.get() return tonumber(Conf()[field]) or default end
    else
        row[4] = { def.label, VALUES[def.values] }
        if def.count then
            write.numberDefault = def.count
            function row.get() return math.floor((tonumber(Conf()[field]) or def.count) + 0.5) end
        else
            write.fallback = def.fallback
            function row.get() return Conf()[field] or def.fallback end
        end
    end
    return row
end

-- A pin button of the strip is a tool row: it points at the live button in the strip's own column.
local function OpenPin(ui, setting) return M.EditorPilot.Flash(M.GroupEditor.PriorityTarget(ui, setting.control)) end
-- The undo state of a Priority color (the outline): a Cancel puts back what was saved, an inherited color as no value of its own.
local function SavedColorState(key)
    local function Copy(color) return type(color) == "table" and { color[1], color[2], color[3] } or nil end
    return {
        captureState = function() return { Copy(MSUF.GF.GetPriorityConf()[key]) } end,
        restoreState = function(state)
            local gf, value = MSUF.GF, Copy(state[1])
            if gf.SetPriorityOption then gf.SetPriorityOption(key, value) else gf.GetPriorityConf()[key] = value end
        end,
    }
end

Specs.Late(function()
    -- A row that sizes the gap to the group frames waits for an attached placement and names the default one.
    local function Attached() return Conf().anchorMode ~= "FREE" end
    local attachedReason = W.SetValueReason("Placement", "Right of group frames", Attached)
    for _, def in ipairs(ROWS) do
        Specs.AddRow(ID .. def.path:lower(), function(env)
            return { kind = def.kind, switch = def.kind == "toggle", row = ValueRow(env.ctx, def),
                enabled = def.free and Attached or nil, reason = def.free and attachedReason or nil }
        end)
    end
    for _, row in ipairs(M.GroupFrameAppearance.rows) do
        Specs.AddRow(ID .. "appearance." .. row[1]:lower(), function(env)
            local line = M.GroupFrameAppearance.Line(env.ctx, "priority", row, true, M.GroupFrameAppearance.SetPriorityOption)
            return { kind = line[1], row = line, state = line[1] == "color" and function() return SavedColorState(row[1]) end or nil }
        end)
    end
    local function AddPin(tail) Specs.AddRow(ID .. "pins." .. tail, function() return { kind = "tool", open = OpenPin } end) end
    AddPin("clear_all")
    for slot = 1, 5 do
        for _, action in ipairs({ "up", "down", "remove" }) do AddPin(("row.%d.%s"):format(slot, action)) end
    end
end, { rows = { "menu2.gf_priority.group" } })
