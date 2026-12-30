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
        {key="resourceExtraOffsetX",kind="slider",labelKey="Resource bar X",range={-1000,1000,1}},
        {key="resourceExtraOffsetY",kind="slider",labelKey="Resource bar Y",range={-1000,1000,1}},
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
    local rules,slot=b.resourceMarks,1
    -- A mark added in a variant can leave a hole. Once it is filled, the length counts the marks behind it, too.
    while rules[slot] do slot=slot+1 end
    rules[slot]=AP.DeepCopyTable(MARK_DEFAULTS)
    selectedMark=slot
end
function ResourceExtras.RemoveMark(Bars)
    MSUF.ProfileVariants.RemoveResourceMark(ResourceExtras.MarkRules(Bars),selectedMark)
    MarkIndex(Bars)
end
-- The Resource mark dropdown (MarkSelectRow) selects the rule the mark rows and the mark color edit.
function ResourceExtras.SelectMark(index) selectedMark=index end
-- The editor's Resource marks part leads with that dropdown. Its placeholder saved key is menu state: nothing reads or writes it.
function ResourceExtras.AddSelector(part)
    local id=Meta("marks.select",nil,"ephemeral").controlId
    local row={key=id,control=id,savedKey="menu.resourceMarks.select",page="classpower",section="resource_extras",
        kind="dropdown",label="Resource mark",group="shown"}
    part.settings[#part.settings+1],part.unplaced[#part.unplaced+1]=row,row
end

-- Percent marks span 0-100; absolute marks retain the wide raw-power range.
local function ValueMax(rule)
    return rule and (rule.mode=="ABSOLUTE" or rule.mode=="SPELL") and 10000000 or 100
end
-- A readable player power maximum, or 0 while it is restricted or unavailable.
local function PowerMax(power)
    if type(power)=="string" then power=Enum.PowerType[(power:lower():gsub("^%l",string.upper):gsub("_(%l)",string.upper))] end
    local maximum
    -- Stagger is no power: its bar runs to the maximum health (MSUF_CP_ResourceMarks).
    if power==MSUF.Require("MSUF_CP_CONST","Model_ResourceExtras").PT_STAGGER then maximum=UnitHealthMax("player")
    elseif type(power)=="number" then maximum=UnitPowerMax("player",power) end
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
-- The declaration a resource extras row binds: the Colors page's mark selector (Public/MSUF_Menu2_Colors_ResourceExtras.lua)
-- and the editor's extras and mark rows (Specs/MSUF_Menu2_Specs_Power.lua).
local EXTRAS_REASON="Resolves a resource mark and updates its dependent mode or threshold fields."
local function Declaration(row,kind)
    local spec={id=row.meta.controlId,kind=kind,key=row[2],labelKey=row[4][1],meta=row.meta,
        settingPath=row.meta.settingKey,scope=row.scope or "bars",applyDomain=row.domain or "resourceExtras",
        setting=row.setting,source=row.source,apply=row.apply,get=row.get,set=row.set,write=row.write,
        customSetReason=row.customSetReason or EXTRAS_REASON,workspace="classpower",
        defaultSource=function() return row[3] end}
    if kind=="slider" then spec.range={row[4][2],row[4][3],row[4][4]} end
    if kind=="dropdown" then spec.values=row[4][2] end
    return spec
end
local function MarkColorMeta(path,kind)
    return M.ControlMeta("colors","advanced","resource_extras.marks."..path,kind or "setting",{searchSettingKeys={"bars.resourceMarks"}})
end
local function MarkValues(Bars)
    local values={}
    for i=1,#ResourceExtras.MarkRules(Bars) do values[i]={value=i,text=tostring(i)} end
    if #values==0 then values[1]={value=1,text="No resource marks"} end
    return values
end
-- The rule selector as a dropdown row: the Colors page and the editor share one selection, each with its own meta.
local function MarkSelectRow(Bars,meta)
    return {"dropdown","select",nil,{"Resource mark",function() return MarkValues(Bars) end,260},
        meta=meta,scope="resourceMarks",domain="navigation",get=function() return MarkIndex(Bars) end,
        customSetReason="Changes editor selection or input state rather than a fixed profile field.",
        set=ResourceExtras.SelectMark}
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
-- The Additional resource colors (one COLOR_SPECS group, nil: all) and the mark color as color rows
-- (Model/MSUF_Menu2_Model_Colors.lua) with their own meta: the Colors page lays them out, the editor's specs
-- (Specs_ColorsGlobal.lua) list the Arcane window ones and the mark color. Apply follows every write.
local ColorRow=M.AdvancedColorsParts.ColorRow
local function ColorRows(Bars,Apply,group)
    local rows={}
    for i,spec in ipairs(ColorSpecs(group)) do
        local key=spec[1]
        local row=ColorRow(nil,spec[2],"resourceExtras",nil,function() return ColorRGB(Bars,spec) end,
            function(r,g,blue) WriteColor(Bars,key,Apply,r,g,blue) end)
        row.scope,row.meta="bars",function() return ColorMeta(key) end
        rows[i]=row
    end
    return rows
end
local function MarkColorRow(Bars,Apply)
    local row=ColorRow(nil,"Mark and threshold color","resourceExtras",nil,function() return ReadMarkColor(Bars) end,
        function(r,g,blue) WriteMarkColor(Bars,Apply,r,g,blue) end)
    row.scope,row.meta="resourceMarks",function() return MarkColorMeta("color") end
    row.enabled=function() return ResourceExtras.MarkRule(Bars)~=nil end
    row.reason=function() if not row.enabled() then return M.Tr("Add a resource mark first.") end end
    return row
end
-- The editor row specs (Shell/Menu2/Specs/MSUF_Menu2_Specs_Power.lua) list the same rows without building this page.
ResourceExtras.Meta=Meta
ResourceExtras.Declaration=Declaration
ResourceExtras.ColorRows=ColorRows
ResourceExtras.MarkSelectRow=MarkSelectRow
ResourceExtras.MarkColorRow=MarkColorRow
ResourceExtras.MarkColorMeta=MarkColorMeta
ResourceExtras.MarkIndex=MarkIndex
ResourceExtras.ValueMax=ValueMax
ResourceExtras.SliderMax=SliderMax