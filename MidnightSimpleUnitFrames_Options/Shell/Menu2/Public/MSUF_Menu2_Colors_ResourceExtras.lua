-- The Colors page's Additional resource colors section and its Resource marks picker.
local _,MSUF=...
local M=MSUF.MSUF2
local AP=M.AdvancedPage
local Schema=M.ControlSchema
local ResourceExtras=M.ResourceExtrasPage
local MarkColorMeta=ResourceExtras.MarkColorMeta
-- Resource controls retain the workspace binder's current selection and refresh policy.
local ROW_OPTIONS = { bind = function(ctx, widget, row, kind) Schema.Bind(ctx, widget, ResourceExtras.Declaration(row, kind)) end }
-- A color row (Model/MSUF_Menu2_Model_ResourceExtras.lua) at y, owned under its scope and apply domain.
local function ColorAt(ctx,section,row,y,ColorValueAt)
    return Schema.Owned(ColorValueAt(ctx,section,row.label,24,y,row.get,row.set,200,44,row.meta()),row.scope,row.domain)
end
local function BuildMarkColors(ctx,b,Bars,ColorValueAt,Apply)
    local section=b:CollapsibleSection("colors_resource_marks","Resource marks and thresholds",154,false)
    Schema.Section(section,"resourceMarks")
    local select=ResourceExtras.MarkSelectRow(Bars,MarkColorMeta("select","ephemeral"))
    select[5]={24,-42,260,"LEFT"}
    function select.set(value)
        ResourceExtras.SelectMark(value)
        M.RequestRefresh(ctx,"resource-mark-color-selection")
    end
    Schema.Build(ctx,section,{select},ROW_OPTIONS)
    local row=ResourceExtras.MarkColorRow(Bars,Apply)
    local color=ColorAt(ctx,section,row,-100,ColorValueAt)
    M.TrackRefresh(ctx,function() AP.SetControlEnabled(color,row.enabled()) end)
end
function ResourceExtras.BuildColors(ctx,b,Bars,ColorValueAt,Apply)
    local rows=ResourceExtras.ColorRows(Bars,Apply)
    local section=b:CollapsibleSection("colors_resource_extras","Additional resource colors",64+#rows*38,false)
    Schema.Section(section,"bars")
    for i,row in ipairs(rows) do ColorAt(ctx,section,row,-40-(i-1)*38,ColorValueAt) end
    BuildMarkColors(ctx,b,Bars,ColorValueAt,Apply)
end
