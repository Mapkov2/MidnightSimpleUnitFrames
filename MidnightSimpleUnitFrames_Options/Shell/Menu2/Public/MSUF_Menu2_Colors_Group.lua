-- Colors page: Group Frame color sections over the group color model (Model/MSUF_Menu2_Model_Colors_Group.lua).
local _, MSUF = ...
local M = MSUF.MSUF2
local Schema = M.ControlSchema
local max = math.max
local MoveWidget = M.AdvancedPage.MoveWidget
local CP = M.ColorsPage
local GroupRowSpec, GroupColorRows, PercentLabel = CP.GroupRowSpec, CP.GroupColorRows, CP.GroupPercentLabel
local GroupHealthColorEditable, GroupDeadBgOn = CP.GroupHealthColorEditable, CP.GroupDeadBgOn
-- Rows keep the first-present/all-three group policy. The shared typed binders
-- still own input, history, combat refusal and metadata; color completion stays
-- with the canonical Colors owner instead of duplicating its reset/layout path.
local GroupRows = { bind = function(ctx, control, row, kind)
    local spec, get = GroupRowSpec(row, kind)
    local default = row[3]
    Schema.Bind(ctx, control, spec)
    local p, parent = row.position, control:GetParent()
    if kind == "color" then
        CP.AttachColorState(ctx, control, function() return CP.GroupRowState(row) end)
        CP.FinishColorRow(ctx, control, parent, p[1], p[2], p[3], p[4], default)
    elseif p then MoveWidget(control, parent, p[1], p[2]) end
    if kind == "slider" and M.BindSliderLiveLabel then
        M.BindSliderLiveLabel(ctx, control, get, function(value) return PercentLabel(row.label, value) end, true)
    end
end }
local function BuildGroupFrameColors(ctx, b)
    local health = Schema.Section(b:CollapsibleSection("colors_group_frames", "Health Bars", 184, true), "colors")
    local background = Schema.Section(b:CollapsibleSection("colors_group_frames_background", "Bar Background", 220, false), "colors")
    local state = Schema.Section(b:CollapsibleSection("colors_group_frames_state", "State Tints", 242, false), "colors")
    local highlights = Schema.Section(b:CollapsibleSection("colors_group_frames_highlights", "Group Highlights", 220, false), "colors")
    local healerMana = Schema.Section(b:CollapsibleSection("colors_group_frames_healer_mana", "Healer mana bars", 80, false), "colors")
    -- A wide page keeps its sections at the form's width.
    local cardW = max(320, health._msuf2Width)
    local RefreshStateTintControls = M.RefreshProxy()
    local rows = GroupColorRows(ctx, cardW, RefreshStateTintControls)
    Schema.Build(ctx, healerMana, rows.healerMana, GroupRows)
    local controls = Schema.Build(ctx, health, rows.health, GroupRows)
    M.Widgets.LabelAt(health, "Health gradient stops", 12, -104, cardW - 24, "GameFontNormalSmall", M.Theme.colors.muted)
    local stops = Schema.Build(ctx, health, rows.gradient, GroupRows)
    ctx:AddResizeCallback(function()
        for i, row in ipairs(rows.gradient) do
            M.AdvancedColorsParts.PlaceColorRow(stops[row[2]], health, CP.GroupGradientPlace(i, health._msuf2Width))
        end
    end)
    Schema.Build(ctx, background, rows.background, GroupRows)
    Schema.Build(ctx, state, rows.state, GroupRows, controls)
    Schema.Build(ctx, highlights, rows.highlights, GroupRows)
    RefreshStateTintControls(M.BindGateGroup(ctx, nil, {
        { controls = controls.health, on = GroupHealthColorEditable },
        { controls = { controls.deadBg, controls.deadBgA, controls.deadBgOffline }, on = GroupDeadBgOn },
    }))
end
CP.BuildGroupFrameColors = BuildGroupFrameColors
