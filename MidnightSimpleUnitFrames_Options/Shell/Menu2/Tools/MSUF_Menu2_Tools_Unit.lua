-- Unit editor tools with UI: the search registration of unit controls. The Boss and Arena page
-- previews are MSUF_Menu2_PagePreviews.lua's.
local _, MSUF = ...
local M = MSUF.MSUF2
local UnitPage = M.UnitPage
local UnitControlMeta = UnitPage.ControlMeta
local function RegisterUnitControl(widget, ctx, semanticPath, label, kind, classification, extra)
    if not widget then return widget end
    local meta = UnitControlMeta(ctx, semanticPath, classification)
    meta.label, meta.kind = label, kind
    if type(extra) == "table" then
        for key, value in pairs(extra) do meta[key] = value end
    end
    if type(M.RegisterSearchWidget) == "function" then M.RegisterSearchWidget(widget, meta) end
    return widget
end
-- New editor rows also need to be findable before their unit tab has been opened.
M.RegisterSearchProvider("unit-health-textures", function()
    local rows = {}
    for page, data in pairs(UnitPage.UNIT_PAGES) do
        local section, frame = M.Tr("Health bar"), M.Tr(UnitPage.UnitTopLabelKey(data.unit))
        rows[#rows + 1] = { pageKey = page, kind = "dropdown", label = M.Tr("Health bar texture"), section = section,
            hint = frame .. " > " .. section, keywords = { data.unit, "Health bar texture" },
            settingKey = data.unit .. ".healthBarTexture", controlId = "menu2." .. page .. ".unit.basics.health_texture" }
        rows[#rows + 1] = { pageKey = page, kind = "color", label = M.Tr("Health bar color"), section = section,
            hint = frame .. " > " .. section, keywords = { data.unit, "Health bar color", "One color" },
            settingKey = data.unit .. ".healthBarColorR", controlId = "menu2." .. page .. ".unit.basics.health_color" }
    end
    return rows
end)
M.Assign(UnitPage, {
    RegisterControl = RegisterUnitControl,
})
