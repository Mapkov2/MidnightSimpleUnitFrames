-- The Colors page's Additional resource colors section and its Resource marks picker.
local _,MSUF=...
local M=MSUF.MSUF2
local AP=M.AdvancedPage
local Schema=M.ControlSchema
local ResourceExtras=M.ResourceExtrasPage
local ColorSpecs,ColorMeta,ColorRGB,WriteColor=ResourceExtras.ColorSpecs,ResourceExtras.ColorMeta,ResourceExtras.ReadColor,
    ResourceExtras.WriteColor
local MarkColorMeta,ReadMarkColor,WriteMarkColor=ResourceExtras.MarkColorMeta,ResourceExtras.ReadMarkColor,
    ResourceExtras.WriteMarkColor
local MarkIndex=ResourceExtras.MarkIndex
-- Resource controls retain the workspace binder's current selection and refresh policy.
local ROW_OPTIONS = { bind = function(ctx, widget, row, kind)
    local spec = { id=row.meta.controlId, kind=kind, key=row[2], labelKey=row[4][1], meta=row.meta,
        settingPath=row.meta.settingKey, scope=row.scope or "bars", applyDomain=row.domain or "resourceExtras",
        setting=row.setting, source=row.source, apply=row.apply, get=row.get, set = row.set, write = row.write,
            customSetReason = row.customSetReason or "Resolves a resource mark and updates its dependent mode or threshold fields.", workspace="classpower",
        defaultSource=function() return row[3] end }
    if kind=="slider" then spec.range={row[4][2],row[4][3],row[4][4]} end
    if kind=="dropdown" then spec.values=row[4][2] end
    Schema.Bind(ctx,widget,spec)
end }
local function MarkValues(Bars)
    local values={}
    for i=1,#ResourceExtras.MarkRules(Bars) do values[i]={value=i,text=tostring(i)} end
    if #values==0 then values[1]={value=1,text="No resource marks"} end
    return values
end
local function BuildMarkColors(ctx,b,Bars,ColorValueAt,Apply)
    local section=b:CollapsibleSection("colors_resource_marks","Resource marks and thresholds",154,false)
    Schema.Section(section,"resourceMarks")
    Schema.Build(ctx,section,{
        {"dropdown","select",nil,{"Resource mark",function() return MarkValues(Bars) end,260},{24,-42,260,"LEFT"},
            meta=MarkColorMeta("select","ephemeral"),scope="resourceMarks",domain="navigation",
            get=function() return MarkIndex(Bars) end,
                customSetReason = "Changes editor selection or input state rather than a fixed profile field.", set=function(value)
                ResourceExtras.SelectMark(value)
                M.RequestRefresh(ctx,"resource-mark-color-selection")
            end},
    },ROW_OPTIONS)
    local color=ColorValueAt(ctx,section,"Mark and threshold color",24,-100,
        function() return ReadMarkColor(Bars) end,
        function(r,g,blue) WriteMarkColor(Bars,Apply,r,g,blue) end,
        200,44,MarkColorMeta("color"))
    Schema.Owned(color,"resourceMarks","resourceExtras")
    M.TrackRefresh(ctx,function() AP.SetControlEnabled(color,ResourceExtras.MarkRule(Bars)~=nil) end)
end
function ResourceExtras.BuildColors(ctx,b,Bars,ColorValueAt,Apply)
    local specs=ColorSpecs()
    local section=b:CollapsibleSection("colors_resource_extras","Additional resource colors",64+#specs*38,false)
    Schema.Section(section,"bars")
    for i,spec in ipairs(specs) do
        local key=spec[1]
        local color=ColorValueAt(ctx,section,spec[2],24,-40-(i-1)*38,
            function() return ColorRGB(Bars,spec) end,
            function(r,g,blue) WriteColor(Bars,key,Apply,r,g,blue) end,200,44,
            ColorMeta(key))
        Schema.Owned(color,"bars","resourceExtras")
    end
    BuildMarkColors(ctx,b,Bars,ColorValueAt,Apply)
end
