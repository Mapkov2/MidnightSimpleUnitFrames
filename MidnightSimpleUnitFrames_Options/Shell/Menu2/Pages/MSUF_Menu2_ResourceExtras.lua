local _,MSUF=...
local M=MSUF.MSUF2
local AP=M.AdvancedPage
local Schema=M.ControlSchema
local ResourceExtras={}
M.ResourceExtrasPage=ResourceExtras
local function Meta(path,key,kind)
    return M.ControlMeta("classpower","advanced","resource_extras."..path,kind or "setting",
        M.ClassPowerWorkspace.Decorate(key and {settingKey="bars."..key} or {searchSettingKeys={"bars.resourceMarks"}},
            "resource_extras."..path))
end
-- Client gates for the extras: the native duration bars (Ignore Pain, the Arcane

-- Surge window) and their size sliders run on Midnight only (MSUF_CP_ExtraAuras.lua).
-- Regeneration pause and return pulse run where the runtime draws them: Classic Era,
-- TBC and WoW Forever with the native duration API (MSUF_CP_ManaExtras.lua).
local CLIENT=MSUF.Client
local EXTRA_AURAS=CLIENT.IsRetail==true and not CLIENT.IsForever
local function ExtraAuras() return EXTRA_AURAS end
local function RegenTimers()
    local supported=MSUF.CPBuilders and MSUF.CPBuilders.ManaRegenTimersSupported
    return type(supported)=="function" and supported()==true
end
-- Mark power types the client can have. Class resources and the Midnight-only powers
-- follow MSUF.Client.SupportsClassResource (Runic Power: Runes
-- Astral Power: ASTRAL_POWER).
local POWER_TYPES={{"MANA","Mana"},{"ENERGY","Energy"},{"RAGE","Rage"},{"FOCUS","Focus"},
    {"RUNIC_POWER","Runic Power","RUNES"},{"COMBO_POINTS","Combo Points","COMBO_POINTS"},
    {"HOLY_POWER","Holy Power","HOLY_POWER"},{"CHI","Chi","CHI"},{"SOUL_SHARDS","Soul Shards","SOUL_SHARDS"},
    {"ARCANE_CHARGES","Arcane Charges","ARCANE_CHARGES"},{"ESSENCE","Essence","ESSENCE"},
    {"INSANITY","Insanity","INSANITY"},{"MAELSTROM","Maelstrom","MAELSTROM"},{"LUNAR_POWER","Astral Power","ASTRAL_POWER"}}
local function PowerTypeValues()
    local out,supports={{value="ALL",text="Any power type"}},CLIENT.SupportsClassResource
    for _,item in ipairs(POWER_TYPES) do
        if not item[3] or type(supports)~="function" or supports(item[3]) then out[#out+1]={value=item[1],text=item[2]} end
    end
    return out
end
-- Resource extras only some clients have, each list with the gate of the runtime
-- that draws it. The page builds the lists the running client wants and search
-- drops the static rows of the others (R.ClientOnlySettings in
-- StaticRowsWithoutClientSupport), so no other file repeats this client split.
local CLIENT_EXTRAS={
    {wanted=ExtraAuras,specs=function() return {
        {key="showIgnorePain",kind="toggle",labelKey="Ignore Pain duration"},
        {key="ignorePainTimeMarker",kind="toggle",labelKey="Ignore Pain time marker"},
        {key="showArcaneWindow",kind="toggle",labelKey="Arcane Surge window timer"},
        {key="arcaneWindowText",kind="dropdown",labelKey="Arcane window text",values={{value="seconds",text="Seconds left"},
            {value="gcds",text="Global cooldowns you can still start"},{value="both",text="Seconds and global cooldowns"}},
            },
        {key="arcaneWindowTextFrom",kind="slider",labelKey="Show the time from (seconds left, 0 = always)",range={0,15,1}},
        {key="arcaneWindowWarnSeconds",kind="slider",labelKey="Arcane window warning (seconds)",range={0,10,1}},
        {key="arcaneWindowWarnLastGCD",kind="toggle",labelKey="Warn during the last global cooldown"},
    } end,colors={"ignorePainColor","arcaneWindowColor","arcaneWindowSoulColor","arcaneWindowWarnColor"}},
    {wanted=RegenTimers,specs=function() return {
        {key="manaRegenPause",kind="toggle",labelKey="Regeneration pause after spending"},
        {key="manaGainPulse",kind="toggle",labelKey="Mana return pulse"},
        {key="manaRegenStyle",kind="dropdown",labelKey="Mana regeneration display",
            values={{value="spark",text="Glowing tick"},{value="bars",text="Separate timer bars"}}},
        {key="manaRegenSparkWidth",kind="slider",labelKey="Mana tick width",range={1,8,1}},
        {key="manaRegenSparkAlpha",kind="slider",labelKey="Mana tick glow",range={0,1,.05}},
    } end,colors={"manaRegenPauseColor","manaGainPulseColor"}},
    {wanted=ExtraAuras,specs=function() return {
        {key="resourceExtraWidth",kind="slider",labelKey="Resource bar width",range={40,1000,1}},
        {key="resourceExtraHeight",kind="slider",labelKey="Resource bar height",range={2,30,1}},
        {key="resourceExtraOffsetX",kind="slider",labelKey="Resource bar X offset",range={-1000,1000,1}},
        {key="resourceExtraOffsetY",kind="slider",labelKey="Resource bar Y offset",range={-1000,1000,1}},
    } end,colors={}},
}
-- Setting keys of every client-only extra and of its color (Colors page,
-- BuildColors), and those this client builds.
function ResourceExtras.ClientOnlySettings()
    local all,built={},{}
    for _,group in ipairs(CLIENT_EXTRAS) do
        local wanted=group.wanted()
        for _,spec in ipairs(group.specs()) do
            all["bars."..spec.key]=true
            if wanted then built["bars."..spec.key]=true end
        end
        for _,key in ipairs(group.colors) do
            all["bars."..key]=true
            if wanted then built["bars."..key]=true end
        end
    end
    return all,built
end
function ResourceExtras.Specs()
    local specs={}
    for _,group in ipairs(CLIENT_EXTRAS) do
        if group.wanted() then
            for _,spec in ipairs(group.specs()) do specs[#specs+1]=spec end
        end
    end
    specs[#specs+1]={key="manaUpcomingCost",kind="toggle",labelKey="Mana spend preview"}
    return specs
end
local GROUPS = {
    { key="pain", id="classpower_resource_pain", title="Ignore Pain", wanted=ExtraAuras,
        master="showIgnorePain", keys={"showIgnorePain","ignorePainTimeMarker"} },
    { key="arcane", id="classpower_resource_arcane", title="Arcane Window", wanted=ExtraAuras, master="showArcaneWindow",
        keys={"showArcaneWindow","arcaneWindowText","arcaneWindowTextFrom","arcaneWindowWarnSeconds","arcaneWindowWarnLastGCD"} },
    { key="mana", id="classpower_resource_extras", title="Mana", keys={"manaUpcomingCost","manaRegenPause","manaGainPulse",
            "manaRegenStyle","manaRegenSparkWidth","manaRegenSparkAlpha"} },
    { key="layout", id="classpower_resource_layout", title="Size and position", wanted=ExtraAuras,
        keys={"resourceExtraWidth","resourceExtraHeight","resourceExtraOffsetX","resourceExtraOffsetY"} },
}
local COLOR_SPECS = {
    {"ignorePainColor","Ignore Pain",.45,.7,1,"pain",ExtraAuras},
    {"arcaneWindowColor","Arcane window bar",.66,.42,1,"arcane",ExtraAuras},
    {"arcaneWindowSoulColor","Arcane Soul phase bar",.92,.4,.86,"arcane",ExtraAuras},
    {"arcaneWindowWarnColor","Arcane window warning text",1,.78,.25,"arcane",ExtraAuras},
    {"manaRegenPauseColor","Regeneration pause after spending",1,.65,.2,"mana",RegenTimers},
    {"manaGainPulseColor","Mana return pulse",.3,1,.7,"mana",RegenTimers},
    {"manaCostColor","Mana spend preview",.7,.7,1,"mana"},
}
local function ColorSpecs(group)
    local specs={}
    for _,spec in ipairs(COLOR_SPECS) do
        if (not group or spec[6]==group) and (not spec[7] or spec[7]()) then specs[#specs+1]=spec end
    end
    return specs
end
-- Cold metadata shared by lazy-page resets and the Colors page. Reading these
-- keys must never materialize controls or allocate preview frames.
function ResourceExtras.ColorKeys()
    local keys={}
    for _,spec in ipairs(ColorSpecs()) do keys[spec[1]]=true end
    return keys
end
function ResourceExtras.SettingKeys()
    local keys={ ["bars.resourceMarks"]=true }
    for _,spec in ipairs(ResourceExtras.Specs()) do keys["bars."..spec.key]=true end
    for key in pairs(ResourceExtras.ColorKeys()) do keys["bars."..key]=true end
    return keys
end

local function ColorRGB(Bars,spec)
    local color=Bars()[spec[1]]
    if color then return color[1],color[2],color[3] end
    return spec[3],spec[4],spec[5]
end
local function GroupSpecs(group)
    local byKey,specs={},{}
    for _,spec in ipairs(ResourceExtras.Specs()) do byKey[spec.key]=spec end
    for _,key in ipairs(group.keys) do if byKey[key] and key~=group.master then specs[#specs+1]=byKey[key] end end
    return specs,byKey[group.master]
end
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
local MARK_DEFAULTS=Schema.MarkDefaults
local selectedMark=1
local EMPTY_MARKS={}
function ResourceExtras.MarkRules(Bars) return Bars().resourceMarks or EMPTY_MARKS end
local function MarkIndex(Bars)
    selectedMark=math.max(1,math.min(selectedMark,#ResourceExtras.MarkRules(Bars)))
    return selectedMark
end
function ResourceExtras.MarkRule(Bars) return ResourceExtras.MarkRules(Bars)[MarkIndex(Bars)] end
-- The editor's Add and Remove actions for the marks list change the rules and the selection through these.
function ResourceExtras.AddMark(Bars)
    local b=Bars()
    b.resourceMarks=b.resourceMarks or {}
    local rules=b.resourceMarks
    rules[#rules+1]=AP.DeepCopyTable(MARK_DEFAULTS)
    selectedMark=#rules
end
function ResourceExtras.RemoveMark(Bars)
    local rules=ResourceExtras.MarkRules(Bars)
    table.remove(rules,selectedMark)
    selectedMark=math.max(1,math.min(selectedMark,#rules))
end
local function MarkValues(Bars)
    local values={}
    for i=1,#ResourceExtras.MarkRules(Bars) do values[i]={value=i,text=tostring(i)} end
    if #values==0 then values[1]={value=1,text="No resource marks"} end
    return values
end

-- Percent marks span 0-100; absolute marks retain the wide raw-power range.
local function ValueMax(rule)
    return rule and (rule.mode=="ABSOLUTE" or rule.mode=="SPELL") and 10000000 or 100
end
-- A readable player power maximum, or 0 while it is restricted or unavailable.
local function PowerMax(power)
    if type(power)=="string" then power=Enum.PowerType[(power:lower():gsub("^%l",string.upper):gsub("_(%l)",string.upper))] end
    local maximum=type(power)=="number" and UnitPowerMax("player",power)
    if (issecretvalue and issecretvalue(maximum)) or type(maximum)~="number" then return 0 end
    return maximum
end
-- The value slider's range. The runtime places an absolute mark at value /
-- UnitPowerMax of the power it sits on and shows it only up to that maximum,
-- so the slider spans this character's maximum of that power: the named one,
-- else what the chosen bar shows (the Player bar's power, mana, the class
-- resource the runtime resolves). 0-100 when it cannot be read. A saved
-- value above the maximum widens the range and is never cut.
local function SliderMax(rule)
    if not (rule and rule.mode=="ABSOLUTE") then return 100 end
    local maximum=0
    if rule.resource and rule.resource~="ALL" then
        maximum=PowerMax(rule.resource)
    elseif rule.target=="ALTMANA" then
        maximum=PowerMax("MANA")
    elseif rule.target=="CLASS" then
        -- The class resource bar's own resolver (MSUF_CP_Controller.lua):
        -- a Death Knight's bar shows runes, not Runic Power. Marks never sit
        -- on an aura-driven resource (MSUF_CP_ResourceMarks Target).
        local resolve=MSUF.CPBuilders and MSUF.CPBuilders.ClassPowerType
        if resolve then
            local power,_,aura=resolve()
            if not aura and type(power)=="number" then maximum=PowerMax(power) end
        end
    else
        -- What the Player bar shows (MSUF_CP_ResourceMarks DisplayedPower).
        local helpers,power=M.PreviewHelpers,UnitPowerType("player")
        if helpers and helpers.PlayerManaSourceActive and helpers.PlayerManaSourceActive(M.EnsureDB().player) then
            power="MANA"
        elseif issecretvalue and issecretvalue(power) then
            power=nil
        end
        maximum=PowerMax(power)
    end
    if maximum<=0 then maximum=100 end
    local stored=tonumber(rule.value)
    return stored and stored>maximum and math.min(ValueMax(rule),stored) or maximum
end
local function MarkModes()
    local values={{value="PERCENT",text="Percent"},{value="ABSOLUTE",text="Absolute value"}}
    if CLIENT.IsRetail then
        values[#values+1]={value="SPELL",text="Spell minimum cost (out of combat)"}
    end
    return values
end
local function MarkRows()
    local rows={
        {"dropdown","target","PLAYER",{"Resource bar",{{value="PLAYER",text="Player power"},
            {value="CLASS",text="Class resource"},{value="ALTMANA",text="Alternative mana"}},280}},
        {"dropdown","resource","ALL",{"Power type",PowerTypeValues(),280}},
        {"dropdown","mode","PERCENT",{"Value mode",MarkModes(),280}},
        {"slider","value",MARK_DEFAULTS.value,{"Resource value",0,10000000,1,280}},
        {"slider","width",MARK_DEFAULTS.width,{"Mark width",1,20,1,280}},
        {"flowToggle","mark",MARK_DEFAULTS.mark,{"Show resource mark"}},
        {"flowToggle","threshold",MARK_DEFAULTS.threshold,{"Change color at threshold"}},
        {"dropdown","direction","ABOVE",{"Threshold direction",{{value="ABOVE",text="At or above"},
            {value="BELOW",text="Below"}},280}},
    }
    if CLIENT.IsRetail then
        table.insert(rows,4,{"textinput","spellID",0,{"Spell ID, link or name",280},commitOnBlur=true,
            tip={"Spell minimum cost (out of combat)",
                "Uses the learned spell's minimum cost for the selected bar. Updates outside combat after spell or talent changes and after combat. "
                .. "Temporary cost changes during combat are not tracked. Unavailable costs hide the mark."}})
    end
    return rows
end
-- The Colors page rows below and the editor's row specs (Specs_ColorsGlobal.lua) read, write and name them through these.
local function MarkColorMeta(path,kind)
    return M.ControlMeta("colors","advanced","resource_extras.marks."..path,kind or "setting",{searchSettingKeys={"bars.resourceMarks"}})
end
local function ReadMarkColor(Bars)
    local rule=ResourceExtras.MarkRule(Bars)
    local c=rule and rule.color or MARK_DEFAULTS.color
    return unpack(c)
end
local function WriteMarkColor(Bars,Apply,r,g,blue)
    local rule=ResourceExtras.MarkRule(Bars)
    if rule then
        rule.color={r,g,blue}
        Apply()
    end
end
local function ColorMeta(key) return M.ControlMeta("colors","advanced","resource_extras."..key,"setting",{settingKey="bars."..key}) end
local function WriteColor(Bars,key,Apply,r,g,blue)
    Bars()[key]={r,g,blue}
    Apply()
end
local function BuildMarkColors(ctx,b,Bars,ColorValueAt,Apply)
    local section=b:CollapsibleSection("colors_resource_marks","Resource marks and thresholds",154,false)
    Schema.Section(section,"resourceMarks")
    Schema.Build(ctx,section,{
        {"dropdown","select",nil,{"Resource mark",function() return MarkValues(Bars) end,260},{24,-42,260,"LEFT"},
            meta=MarkColorMeta("select","ephemeral"),scope="resourceMarks",domain="navigation",
            get=function() return MarkIndex(Bars) end,
                customSetReason = "Changes editor selection or input state rather than a fixed profile field.", set=function(value)
                selectedMark=value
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
-- The editor row specs (Shell/Menu2/Specs/MSUF_Menu2_Specs_Power.lua) list the same rows without building this page.
ResourceExtras.Meta=Meta
ResourceExtras.ColorSpecs=ColorSpecs
ResourceExtras.ColorMeta=ColorMeta
ResourceExtras.ReadColor=ColorRGB
ResourceExtras.WriteColor=WriteColor
ResourceExtras.MarkColorMeta=MarkColorMeta
ResourceExtras.ReadMarkColor=ReadMarkColor
ResourceExtras.WriteMarkColor=WriteMarkColor
ResourceExtras.Groups=GROUPS
ResourceExtras.GroupSpecs=GroupSpecs
ResourceExtras.MarkRows=MarkRows
ResourceExtras.MarkIndex=MarkIndex
ResourceExtras.ValueMax=ValueMax
ResourceExtras.SliderMax=SliderMax