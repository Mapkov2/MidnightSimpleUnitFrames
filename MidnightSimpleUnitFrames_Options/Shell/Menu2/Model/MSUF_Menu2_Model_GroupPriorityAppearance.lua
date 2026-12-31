-- Group and Priority Frames appearance model: the appearance rows, their value lists and the Schema row each
-- control binds.
local _, MSUF = ...
local M = MSUF.MSUF2
local GP = M.GroupPage
local Appearance = {}
M.GroupFrameAppearance = Appearance
local INHERIT = "__MSUF_INHERIT_GROUP__"
local function MediaValues(emptyLabel)
    return function() return M.GlobalPage.TextureValues(emptyLabel) end
end
local function CountValues(max, zeroLabel)
    local values = {}
    for value = 0, max do values[#values+1] = { value = value, text = value == 0 and zeroLabel or tostring(value) } end
    return values
end
local boolValues = { { value = "ON", text = "On" }, { value = "OFF", text = "Off" } }
local alphaValues = {}
for i = 0, 100 do alphaValues[#alphaValues+1] = { value = i/100, text = i .. "%" } end
local strataValues = { { value = "AUTO", text = "Auto (Frame)" } }
for _, name in ipairs({ "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }) do
    strataValues[#strataValues+1] = { value = name, text = name }
end
local rows = {
    { "barTexture", "Foreground texture", MediaValues(nil), "Textures" },
    { "barBackgroundTexture", "Background texture", MediaValues("Same as foreground texture"), "Textures" },
    { "powerBarTexture", "Power bar texture", MediaValues("Same as bar texture"), "Textures", group = true },
    { "powerBarBgTexture", "Power background texture", MediaValues("Use bar background texture"), "Textures", group = true },
    { "barOutlineThickness", "Bar outline thickness", CountValues(8), "Frame Outline" },
    { "barOutlineTexture", "Outline style", function() return MSUF.BorderStyles.FrameList("None (solid color)") end, "Frame Outline" },
    { "barOutlineInside", "Keep outline on frame", boolValues, "Frame Outline" },
    { "barOutlineClassColor", "Class Color Outline", boolValues, "Frame Outline" },
    { "barOutlineColor", "Frame outline color", nil, "Frame Outline" },
    { "barOutlineColorA", "Opacity", alphaValues, "Frame Outline" },
    { "barOutlineLayer", "Frame outline layer (1-30)", CountValues(30, "Auto"), "Frame Outline" },
    { "barOutlineStrata", "Frame strata", strataValues, "Frame Outline" },
}
local function Values(row)
    local result = { { value = INHERIT, text = "Use group settings" } }
    local options = type(row[3]) == "function" and row[3]() or row[3]
    for _, item in ipairs(options or {}) do result[#result+1] = item end
    return result
end
local function ToProfile(value)
    if value == INHERIT then return nil end
    if value == "ON" then return true end
    if value == "OFF" then return false end
    return value
end
local function Color(r,g,b)
    return { r,g,b }
end
local function ControlPath(scope, key)
    return "appearance." .. (scope == "priority" and "" or scope .. ".") .. key:lower()
end
-- The Schema row of one appearance control, without its card position: the page and the editor spec bind the same row.
function Appearance.Line(ctx, owner, row, priority, setPriorityOption)
    local key, label = row[1], row[2]
    local isColor = key == "barOutlineColor"
    local function Read()
        local conf = priority and MSUF.GF.GetPriorityConf() or GP.Conf(owner)
        local value = conf[key]
        if isColor then
            if type(value) == "table" then return unpack(value) end
            local gf = MSUF.GF
            if gf.GetPriorityBaseKind and gf.GetCompiledSpec then
                local spec = gf.GetCompiledSpec(gf.GetPriorityBaseKind() or "party")
                local border = spec and spec.border
                -- The color only: its opacity is the Opacity row's (barOutlineColorA), which this swatch does not write.
                if border then return border.r, border.g, border.b end
            end
            return 0, 0, 0
        end
        if value == nil then return INHERIT end
        if row[3] == boolValues then return value and "ON" or "OFF" end
        return value
    end
    local write
    if priority then
        write = { call = setPriorityOption, context = ctx, convert = isColor and Color or ToProfile, args = { label } }
    else
        write = { call = GP.Set, group = true, convert = ToProfile, args = { "visual" } }
    end
    local target = "gf_" .. owner .. "." .. key
    local meta = GP.ControlMeta(ctx, ControlPath(owner, key))
    meta.setting, meta.settingKey = target, target
    return { isColor and "color" or "dropdown", key, nil, isColor and { label } or { label, function() return Values(row) end, 280 },
        setting = target, get = Read, write = write,
        previewChoice = function(conf, value) conf[key] = ToProfile(value) end,
        meta = meta, domain = priority and "priority" or "visual", scope = priority and "profile" or "group" }
end
Appearance.rows = rows
function Appearance.Add(scope, add)
    local priority = scope == "priority"
    local page = priority and "gf_priority" or "gf_layout"
    for _, row in ipairs(rows) do
        if priority or row.group then
            local isColor = row[1] == "barOutlineColor"
            add(row[4], { control = "menu2." .. page .. ".group." .. ControlPath(scope, row[1]), key = "gf_" .. scope .. "." .. row[1],
                page = page, section = "appearance", kind = isColor and "color" or "dropdown", label = row[2],
                group = isColor and "colors" or "look" })
        end
    end
end
