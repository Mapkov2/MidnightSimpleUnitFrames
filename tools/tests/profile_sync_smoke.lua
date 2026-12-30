-- profile_sync_smoke.lua <repoRoot> [--write]
-- Sync contracts on plain profiles, and the Class Resources ownership of
-- profile.bars: the keys the Class Resources page writes there (and the class
-- resource colours of the Colors page) are derived from the page sources (the
-- Menu2 search index rows and the page files' bars writes) and must be exactly
-- the list State/MSUF_ProfileSync.lua keeps; keys a Unit Frames page also
-- writes stay with Unit Frames. --write rewrites that list from the sources.
local root=assert(arg[1])
-- DefaultsSchema owns quarantine and precedes sync in every real client graph.
local C = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local NS = { DefaultsSchema = C.NewWorld(root, "Mainline", "Tester-Realm").core.DefaultsSchema }
assert(NS.DefaultsSchema.IsQuarantinedProfile and NS.DefaultsSchema.QuarantineProfile)
function InCombatLockdown() return false end
function CreateFrame() return {SetScript=function() end,RegisterEvent=function() end,UnregisterAllEvents=function() end} end
for _,name in ipairs({"ProfileFields","ProfileVariants","ProfileSync","ProfileVariantEditor"}) do
    assert(loadfile(root.."/MidnightSimpleUnitFrames/State/MSUF_"..name..".lua"))("MSUF",NS)
end
local S,V=NS.ProfileSync,NS.ProfileVariants
NS.ProfileMigrations = { Apply = function(profile) return profile end, PrepareBinding = function(profile) return profile end }
-- The Class Resources keys of profile.bars, from the page sources.
local OPTIONS="MidnightSimpleUnitFrames_Options/Shell/Menu2/"
local SYNC_FILE="MidnightSimpleUnitFrames/State/MSUF_ProfileSync.lua"
local function Read(rel)
    local handle=assert(io.open(root.."/"..rel,"rb"),"missing "..rel)
    local text=handle:read("*a")
    handle:close()
    return text
end
local function Plain(rel) return (Read(rel):gsub("\r\n","\n")) end
local StaticRows = assert(loadfile(root.."/tools/tests/search_static_rows.lua"))()
local classResources,unitFrames,origin={},{},{}
local function Add(set,key,where) if not set[key] then set[key]=true; origin[key]=origin[key] or where end end
-- a. The search index (generated from the pages): the Class Resources page and
-- the class resource colours of the Colors page; the unit pages and the Bars page.
for _,rel in ipairs({OPTIONS.."Search/MSUF_Menu2_Search_StaticIndex_Data.lua",
    OPTIONS.."Search/MSUF_Menu2_Search_StaticIndex_Data_Classic.lua"}) do
    local rows = StaticRows.Load(root, rel)
    for _, cols in ipairs(rows) do
        local key=cols[4] and cols[4]:match("^bars%.([%a_][%w_]*)")
        if key then
            if cols[1]=="classpower" or (cols[1]=="opt_colors" and cols[9]=="colors_resource_extras") then
                Add(classResources,key,"index "..cols[1])
            end
            if cols[1]:match("^uf_") or cols[1]=="opt_bars" then Add(unitFrames,key,"index "..cols[1]) end
        end
    end
end
-- b. The page files: their bars setting keys ("bars.x") and their direct bars writes.
local function Scan(set,files,dir)
    for _,name in ipairs(files) do
        local text=Plain(OPTIONS..(name:find("/",1,true) and "" or dir or "Pages/")..name)
        for key in text:gmatch('"bars%.([%a_][%w_]*)') do Add(set,key,name) end
        for key in text:gmatch("%f[%w_]bars%.([%a_][%w_]*)%s*[=,][^=]") do Add(set,key,name) end
    end
end
Scan(classResources,{"Model/MSUF_Menu2_Model_ClassPower.lua","Tools/MSUF_Menu2_Tools_ClassPowerQuickSetup.lua",
    "Model/MSUF_Menu2_Model_ResourceExtras.lua","Model/MSUF_Menu2_Model_Colors_Resources.lua",
    "Public/MSUF_Menu2_Colors_Resources.lua"})
-- Player HP label keys are built by the Power spec, outside the static search rows.
do
    local name = "Specs/MSUF_Menu2_Specs_Power.lua"
    local spec = Plain(OPTIONS .. name)
    local builder = assert(spec:match("K%.Controls%s*=%s*function%b()(.-)\n    end"))
    local prefix, values, suffix = builder:match('prefix%s*==%s*"([^"]+)"%s+and%s+row%[4%]%[2%]%s*==%s*A%.(%w[%w_]*)%)%s*then'
        .. '%s+local%s+custom%s*=%s*def%.field%s*%.%.%s*"([^"]+)"')
    assert(suffix and builder:match("row%.writeLabel%s*=.-A%.SetValue%(%s*source%(%s*%)%s*,%s*custom%s*,"), "missing dynamic label setter")
    local found = 0
    for page, rows in spec:gmatch('K%.Controls%(%s*"([^"]+)"%s*,%s*"bars"%s*,%s*[%w_.]+%s*,%s*(%b{})') do
        if page == prefix then
            for row in rows:sub(2, -2):gmatch("%b{}") do
                if row:match(",%s*A%." .. values .. "%s*}") then
                    local field = assert(row:match('field%s*=%s*"([%a_][%w_]*)"'), "missing label field")
                    Add(classResources, field .. suffix, name)
                    found = found + 1
                end
            end
        end
    end
    assert(found > 0, "missing Player HP label rows")
end
local unitModules={}
do
    -- The validated manifest includes newly split modules before git staging. PORT7 moved the unit page code to Model/
    -- and Tools/ (as Model_<page>, Tools_<page>) and two files to Preview/: the scan follows the code (not UnitPreview_*).
    local seen={}
    for path in Plain("tools/module-manifest.json"):gmatch('"path"%s*:%s*"([^"\n]+)"') do
        local name=path:match("^"..OPTIONS.."(%a+/MSUF_Menu2_[%w_]+%.lua)$")
        local page=name and name:match("/MSUF_Menu2_(.+)$"):gsub("^Model_",""):gsub("^Tools_","")
        if page and page:match("^Unit.+%.lua$") and not page:match("^UnitPreview_") and not seen[name] then
            seen[name]=true
            unitModules[#unitModules+1]=name
        end
    end
end
assert(#unitModules>=10,"the Unit Frames page files were not found")
Scan(unitFrames,unitModules,"")
Scan(unitFrames,{"MSUF_Menu2_Model_Bars.lua"},"Model/")
Scan(unitFrames,{"MSUF_Menu2_Model_Global.lua"},"Model/")
-- A detached width slider no longer changes the mode. The shared selector
-- inserted into each unit's Power part still writes the same bars key.
for key in Plain(OPTIONS.."MSUF_Menu2_UnitEditor.lua"):gmatch('savedKey%s*=%s*"bars%.([%a_][%w_]*)"') do
    Add(unitFrames,key,"MSUF_Menu2_UnitEditor.lua")
end
-- Also count direct writes in the Power bar specs.
for key in Plain(OPTIONS.."Specs/MSUF_Menu2_Specs_PowerBar.lua"):gmatch("%f[%w_]bars%.([%a_][%w_]*)%s*=[^=]") do
    Add(unitFrames,key,"Specs_PowerBar.lua")
end
assert(unitFrames.detachedPowerBarWidthMode, "shared width selector missing from Unit Frames")
local derived,overlaps={},{}
for key in pairs(classResources) do
    if unitFrames[key] then overlaps[#overlaps+1]=key else derived[#derived+1]=key end
end
table.sort(derived); table.sort(overlaps)
assert(#derived>=90,"the Class Resources page derivation found only "..#derived.." keys")
-- The list State/MSUF_ProfileSync.lua keeps.
local syncSource=Read(SYNC_FILE)
local newline=syncSource:find("\r\n",1,true) and "\r\n" or "\n"
local head,listText,tail=syncSource:match("^(.-local RESOURCE_BAR_KEYS = {}\r?\nfor key in %(%[%[\r?\n)(.-)(%]%]%):gmatch.*)$")
assert(head,SYNC_FILE..": the RESOURCE_BAR_KEYS list moved")
local function Wrapped(keys)
    local lines,line={},""
    for _,key in ipairs(keys) do
        if #line+#key+1>110 then lines[#lines+1]=line; line="" end
        line=line=="" and key or (line.." "..key)
    end
    if line~="" then lines[#lines+1]=line end
    return table.concat(lines,newline)..newline
end
if arg[2]=="--write" then
    local handle=assert(io.open(root.."/"..SYNC_FILE,"wb"))
    handle:write(head..Wrapped(derived)..tail)
    handle:close()
    print("profile_sync_smoke: wrote "..#derived.." Class Resources bar keys to "..SYNC_FILE)
    return
end
local kept={}
for key in listText:gmatch("%S+") do kept[#kept+1]=key end
table.sort(kept)
local stale={}
local keptSet,derivedSet={},{}
for _,key in ipairs(kept) do keptSet[key]=true end
for _,key in ipairs(derived) do derivedSet[key]=true end
for _,key in ipairs(derived) do if not keptSet[key] then stale[#stale+1]="+"..key.." ("..origin[key]..")" end end
for _,key in ipairs(kept) do if not derivedSet[key] then stale[#stale+1]="-"..key end end
assert(#stale==0,SYNC_FILE.." keeps a stale Class Resources key list (rerun `lua tools/tests/profile_sync_smoke.lua"
    .." <repoRoot> --write`): "..table.concat(stale,", "))
local a={player={width=100,height=30},general={darkMode=true}}
local b={player={width=150,height=40},general={darkMode=false}}
MSUF_GlobalDB={profiles={A=a,B=b},global={}}
MSUF_ActiveProfile,MSUF_DB="A",a
local group={name="Shared frames",members={A=true,B=true},modules={unitframes=true},exclude={{"player","height"}}}
assert(S.Replace({group}))
a.player.width=220; a.player.height=50
assert(S.Flush()); assert(b.player.width==220 and b.player.height==40,"delta sync and field exclusion")
MSUF_ActiveProfile,MSUF_DB="B",b; S.Activate()
b.player.width=333; assert(S.Flush()); assert(a.player.width==333,"changes flow from either member")
a.player.new={allowed=1,kept=9}; b.player.new=nil
group.exclude[#group.exclude+1]={"player","new","kept"}
assert(S.Replace({group})); b.player.new={allowed=2,kept=3}; assert(S.Flush())
assert(a.player.new.allowed==2 and a.player.new.kept==9,"inserted parent respects nested exclusion")
b.profileVariants={version=1,entries={{name="Local",patch={{path={"player","width"},value=666}}}}}
a.profileVariants={version=1,entries={{name="Own",patch={{path={"player","height"},value=777}}}}}
V.Resolve(b,{})
b.player.width=888; b.player.height=60; assert(S.Flush(true))
assert(a.player.width==333 and a.player.height==50,"both source and target overrides stay local")
assert(b.player.width==888,"sync never flickers active overlay")
V.Restore(); assert(b.player.width==333 and b.profileVariants.entries[1].patch[1].value==888)
assert(not S.Validate({group,{name="Duplicate owner",members={A=true},modules={unitframes=true}}}))
-- MSUF_RenameProfile moves the profile table right after RenameOrDelete.
S.RenameOrDelete("A","Renamed")
MSUF_GlobalDB.profiles.Renamed,MSUF_GlobalDB.profiles.A=MSUF_GlobalDB.profiles.A,nil
assert(S.GetGroups()[1].members.Renamed)
S.RenameOrDelete("B"); assert(not S.GetGroups()[1].members.B)
-- A group saved before exclusions existed has no exclude list. Loading it must
-- complete the list instead of aborting the next sync with ipairs over nil.
local f,g={player={width=10}},{player={width=20}}
MSUF_GlobalDB={profiles={F=f,G=g},global={profileSyncGroups={
    {name="Old",members={F=true,G=true},modules={unitframes=true}}}}}
MSUF_ActiveProfile,MSUF_DB="F",f
S.Activate()
f.player.width=55
assert(S.Flush(),"a saved group without exclusions aborted the sync")
assert(g.player.width==55,"a saved group without exclusions stopped syncing")
local stored=MSUF_GlobalDB.global.profileSyncGroups[1]
assert(type(stored.exclude)=="table" and #stored.exclude==0,"the missing exclusion list was not completed")
-- profile.bars holds the class resource settings next to the unit frame bar
-- settings. The Class Resources module syncs the Class Resources page's keys;
-- the Unit Frames module keeps the other bar keys and no longer carries those.
local function Bars() return {classPowerHeight=10,arcaneWindowText=true,manaGainPulse=true,resourceMarks={},powerBarHeight=5,
    showClassPower=true,altManaHeight=4,staggerHeight=4} end
local c,d,e={bars=Bars(),general={}},{bars=Bars(),general={}},{bars=Bars(),general={}}
MSUF_GlobalDB={profiles={C=c,D=d,E=e},global={}}
MSUF_ActiveProfile,MSUF_DB="C",c
assert(S.Replace({{name="Resources",members={C=true,D=true},modules={resources=true}},
    {name="Frames",members={C=true,E=true},modules={unitframes=true}}}))
c.bars.classPowerHeight=22; c.bars.arcaneWindowText=false; c.bars.manaGainPulse=false
c.bars.resourceMarks[1]={value=3}; c.bars.powerBarHeight=9
c.bars.showClassPower=false; c.bars.altManaHeight=8
-- These five settings are written by Unit Frames > Target. The shared
-- class resource appearance and the Player switch keep their own owner.
local targetResource = { showTargetClassPower=true, targetClassPowerWidth=137, targetClassPowerHeight=6,
    targetClassPowerOffsetX=11, targetClassPowerOffsetY=-16 }
for key,value in pairs(targetResource) do
    assert(unitFrames[key] and S.Owner({"bars",key})=="unitframes","missing Target setting: "..key)
    c.bars[key]=value
end
assert(S.Flush())
for key,value in pairs(targetResource) do
    assert(e.bars[key]==value and d.bars[key]==nil,"wrong sync group for bars."..key)
end
assert(d.bars.classPowerHeight==22 and d.bars.arcaneWindowText==false and d.bars.manaGainPulse==false
    and type(d.bars.resourceMarks[1])=="table" and d.bars.resourceMarks[1].value==3,
    "the Class Resources module syncs the class resource keys in profile.bars")
assert(d.bars.showClassPower==false and d.bars.altManaHeight==8,
    "the Class Resources module does not sync the page's switches and alternative mana")
assert(d.bars.powerBarHeight==5,"the Class Resources module carries a unit frame bar key")
assert(e.bars.powerBarHeight==9,"the Unit Frames module stopped syncing its bar keys")
assert(e.bars.classPowerHeight==10 and e.bars.arcaneWindowText==true and e.bars.manaGainPulse==true
    and e.bars.resourceMarks[1]==nil and e.bars.showClassPower==true and e.bars.altManaHeight==4,
    "the Unit Frames module still carries class resource keys")
assert(S.Owner({"bars","classPowerShape"})=="resources" and S.Owner({"bars","roundedClassResources"})=="unitframes"
    and S.Owner({"player","width"})=="unitframes","profile sync owners of profile.bars")

-- Both GCD settings belong to Castbars. A Colors-only link must leave them alone.
assert(S.Replace({{name="Castbars",members={C=true,D=true},modules={castbars=true}},
    {name="Colors",members={C=true,E=true},modules={colors=true}}}))
c.general.gcdBarColorEnabled=true
c.general.gcdBarColor={0.125,0.5,0.75}
assert(S.Flush())
assert(d.general.gcdBarColorEnabled and d.general.gcdBarColor[2]==0.5 and d.general.gcdBarColor~=c.general.gcdBarColor,
    "GCD color did not sync with Castbars")
assert(e.general.gcdBarColorEnabled==nil and e.general.gcdBarColor==nil,"GCD color leaked to a Colors-only profile")

assert(loadfile(root.."/MidnightSimpleUnitFrames/State/MSUF_ProfileExternal.lua"))("MSUF",NS)

-- Opening an inactive provider can migrate the variant that owns the very first edit.
do
    local patch = { { path = { "suiteModules", "xpBar", "hideBlizzardTracking" }, value = true } }
    local first, second = {}, { profileVariants = { version = 1, entries = { { name = "Raid", patch = patch } } } }
    MSUF_GlobalDB = { profiles = { First = first, Second = second }, global = {} }
    MSUF_ActiveProfile, MSUF_DB = "First", first
    local source, target = { xpBar = { hideBlizzard = false } }, { xpBar = { hideBlizzard = false } }
    local opens = 0
    NS.ProfileFields.RegisterExternal("suiteModules", {
        Owner = function(path) return "suite:" .. path[2] end,
        Resolve = function(name)
            if name == "First" then return source end
            opens = opens + 1
            if #patch == 1 then patch[2] = { path = { "suiteModules", "xpBar", "hideBlizzard" }, value = true } end
            return target
        end,
    })
    local link = { name = "XP", members = { First = true, Second = true }, modules = { ["suite:xpBar"] = true } }
    assert(S.Replace({ link }))
    source.xpBar.hideBlizzardTracking = true
    assert(S.Flush() and opens == 0, "an excluded edit opened the inactive provider")
    source.xpBar.hideBlizzard = true
    assert(S.Flush() and #patch == 2 and target.xpBar.hideBlizzard == false, "the first edit escaped a migrated variant")
    source.xpBar.width = 475
    assert(S.Flush() and target.xpBar.width == 475 and opens == 2, "an unrelated edit was blocked or opened the provider twice")
end

-- The Suite keeps its settings in its own store. A long text there (mail templates) is a valid setting:
-- it never stops the sync of another module and reaches a member that shares its own module whole.
local suite={}
NS.ProfileFields.RegisterExternal("suiteModules",{Resolve=function(name) return suite[name] end,
    Owner=function(path) return "suite:"..path[2] end})
S.RegisterModule("suite:mail","Suite: Mail")
for _,size in ipairs({8192,8193,24000}) do
    for _,shared in ipairs({false,true}) do
        local first,second={player={width=10}},{player={width=20}}
        local case=size.." bytes, "..(shared and "shared" or "not shared")..": "
        suite.First,suite.Second={mail={templates="old"}},{mail={templates="own"}}
        MSUF_GlobalDB={profiles={First=first,Second=second},global={}}
        MSUF_ActiveProfile,MSUF_DB="First",first
        assert(S.Replace({{name="Long",members={First=true,Second=true},
            modules={unitframes=true,["suite:mail"]=shared or nil}}}))
        local text=("x"):rep(size)
        suite.First.mail.templates=text
        first.player.width=55
        local ok,why=S.Flush()
        assert(ok and second.player.width==55,case.."a long add-on text stopped the sync: "..tostring(why))
        assert(suite.Second.mail.templates==(shared and text or "own"),case.."wrong text in the member")
        first.player.width=66
        assert(S.Flush(true) and second.player.width==66,case.."a long add-on text stopped the full copy")
    end
end

-- An add-on finishes a profile after the core took its baseline: the defaults it fills then are no edits, a change of
-- the core settings in between is one.
do
    local first,second={player={width=10}},{player={width=20}}
    suite.First,suite.Second={mail={}},{mail={templates="own"}}
    MSUF_GlobalDB={profiles={First=first,Second=second},global={}}
    MSUF_ActiveProfile,MSUF_DB="First",first
    assert(S.Replace({{name="Fill",members={First=true,Second=true},modules={unitframes=true,["suite:mail"]=true}}}))
    first.player.width=55
    suite.First.mail.templates="default"
    S.RebaseExternal("suiteModules",true)
    assert(S.Flush() and suite.Second.mail.templates=="own" and second.player.width==55,
        "defaults of an add-on profile reached the linked profile")
    suite.First.mail.templates="edit"
    S.RebaseExternal("suiteModules")
    assert(S.Flush() and suite.Second.mail.templates=="edit","an edit of an add-on setting did not sync")
end

-- Profile-local Class Resources preview preferences never sync with linked Class Resources.
do
    assert(S.Owner({"general","classPowerPreviewGuidesEnabled"})==nil,"classPowerPreviewGuidesEnabled synced to a module")
    assert(S.Owner({"general","classPowerPreviewAnimate"})==nil,"classPowerPreviewAnimate synced to a module")
    local first,second={general={classPowerPreviewGuidesEnabled=false,classPowerPreviewAnimate=false},bars={classPowerHeight=18}},
        {general={classPowerPreviewGuidesEnabled=false,classPowerPreviewAnimate=false},bars={classPowerHeight=18}}
    MSUF_GlobalDB={profiles={First=first,Second=second},global={}}
    MSUF_ActiveProfile,MSUF_DB="First",first
    assert(S.Replace({{name="Res",members={First=true,Second=true},modules={resources=true}}}))
    first.general.classPowerPreviewGuidesEnabled=true
    first.general.classPowerPreviewAnimate=true
    first.bars.classPowerHeight=22
    assert(S.Flush() and second.bars.classPowerHeight==22,"Class Resources height did not sync")
    assert(second.general.classPowerPreviewGuidesEnabled==false,"Class Resources sync overwrote preview guides")
    assert(second.general.classPowerPreviewAnimate==false,"Class Resources sync overwrote preview animation")
    first.bars.classPowerHeight=26
    assert(S.Flush(true) and second.bars.classPowerHeight==26,"Class Resources full copy missed height")
    assert(second.general.classPowerPreviewGuidesEnabled==false and second.general.classPowerPreviewAnimate==false,
        "Class Resources full copy overwrote profile-local preview preferences")
end

-- Explicit copy replaces shared overrides and list tails, while delta sync only carries edits.
do
    local first={player={width=330},bars={resourceMarks={{value=4}}},target={}}
    local second={player={width=230,healthBarColorR=.31,healthBarColorG=.66,healthBarColorB=.47},
        target={rangeFadeAlpha=.2},bars={resourceMarks={{value=3},{value=5},{value=8},{}}},
        general={classPowerPreviewAnimate=true},gf_party={width=85}}
    first.profileVariants={version=1,entries={{name="Local",patch={{path={"player","healthBarColorG"},value=.1}}}}}
    second.profileVariants={version=1,entries={{name="Own",patch={{path={"player","healthBarColorB"},value=.2}}}}}
    MSUF_GlobalDB={profiles={First=first,Second=second},global={}}
    MSUF_ActiveProfile,MSUF_DB="First",first
    local link={name="Copy",members={First=true,Second=true},modules={unitframes=true,resources=true},
        exclude={{"player","healthBarColorR"}}}
    assert(S.Replace({link}))
    assert(S.Flush() and second.target.rangeFadeAlpha==.2 and #second.bars.resourceMarks==4)
    assert(S.Flush(true) and second.player.width==330)
    assert(second.target.rangeFadeAlpha==nil,"full copy kept a member-only range override")
    assert(#second.bars.resourceMarks==1 and second.bars.resourceMarks[1].value==4 and not second.bars.resourceMarks[4],
        "full copy merged the member list tail")
    assert(second.player.healthBarColorR==.31 and second.player.healthBarColorG==.66 and second.player.healthBarColorB==.47,
        "full copy removed an exclusion or a variant-owned value")
    assert(second.general.classPowerPreviewAnimate and second.gf_party.width==85,"full copy cleared local or unshared data")
    suite.First,suite.Second={mail={templates="new"}},{mail={templates="old",stale=true,device="own"}}
    NS.ProfileFields.RegisterExternal("suiteModules",{Resolve=function(name) return suite[name] end,
        Owner=function(path) return "suite:"..path[2] end,
        Snapshot=function(modules)
            return {mail={templates=modules.mail.templates,stale=modules.mail.stale}},true
        end})
    link.modules["suite:mail"]=true
    assert(S.Replace({link}) and S.Flush(true))
    assert(suite.Second.mail.templates=="new" and suite.Second.mail.stale==nil and suite.Second.mail.device=="own",
        "full copy must compare the filtered add-on settings on both sides")
    local third={target={rangeFadeAlpha=.4},player={width=221}}
    MSUF_GlobalDB.profiles.Third=third
    suite.Third={mail={templates="third"}}
    link.members.Third=true
    assert(S.Replace({link}))
    second.player.width=190
    third.invalid=function() end
    assert(not S.Flush(true) and second.player.width==190 and third.player.width==221,"refused member partially copied a group")
end

-- What the player removes in the active profile is gone in every linked one, without an empty table in its place. An
-- excluded or variant-owned value inside it stays, and so does a list the active profile still has.
do
    local function Mark(value) return { target = "PLAYER", resource = "MANA", mode = "PERCENT", value = value, color = { 1, 1, 1 } } end
    local first = { bars = { resourceMarks = { Mark(10), Mark(20), Mark(30) } } }
    local second = { bars = { resourceMarks = { Mark(10), Mark(20), Mark(30) } } }
    local third = { bars = { resourceMarks = { Mark(10), Mark(20), Mark(30) } }, profileVariants = {
        version = 1, entries = { { name = "Raid", patch = {
            { path = { "bars", "resourceMarks", 1, "color", 1 }, value = 0.2 },
            { path = { "bars", "resourceMarks", 2, "color", 1 }, value = 1 },
            { path = { "bars", "resourceMarks", 3, "color", 1 }, value = 0.4 },
        } } },
    } }
    MSUF_GlobalDB = { profiles = { First = first, Second = second, Third = third }, global = {} }
    MSUF_ActiveProfile, MSUF_DB = "First", first
    assert(S.Replace({ { name = "Marks", members = { First = true, Second = true, Third = true }, modules = { resources = true } } }))
    table.remove(first.bars.resourceMarks, 1)
    assert(S.Flush())
    local patch = third.profileVariants.entries[1].patch
    assert(#patch == 2 and patch[1].path[3] == 1 and patch[2].path[3] == 2,
        ("linked variant paths after removal: %s (%d)"):format(tostring(patch[1] and patch[1].path[3]), #patch))
    assert(third.bars.resourceMarks[1].value == 20 and third.bars.resourceMarks[2].value == 30,
        "linked resource marks did not compact before variant remapping")
    V.Resolve(third, {})
    assert(third.bars.resourceMarks[1].color[1] == 1 and third.bars.resourceMarks[2].color[1] == 0.4,
        "linked variant did not recolor the surviving marks after remapping")
end

do
    local function Mark(value) return { target = "PLAYER", resource = "MANA", mode = "PERCENT", value = value, color = { 1, 1, 1 } } end
    local first = { bars = { resourceMarks = { Mark(10), Mark(20) } } }
    local second = { bars = { resourceMarks = { Mark(10), Mark(20) } }, profileVariants = {
        version = 1, entries = { { name = "Raid", patch = { { path = { "bars", "resourceMarks", 2, "color", 1 }, value = 1 } } } },
    } }
    MSUF_GlobalDB = { profiles = { First = first, Second = second }, global = {} }
    MSUF_ActiveProfile, MSUF_DB = "First", first
    assert(S.Replace({ { name = "Marks", members = { First = true, Second = true }, modules = { resources = true } } }))
    first.bars.resourceMarks[2].value = 22
    assert(S.Flush())
    local path = second.profileVariants.entries[1].patch[1].path
    assert(path[3] == 2, "same-count resource edit deleted or shifted a variant path")
    V.Resolve(second, {})
    assert(second.bars.resourceMarks[2].value == 22 and second.bars.resourceMarks[2].color[1] == 1,
        "same-count resource edit lost the variant's intended mark color")
end

-- A saved override belongs to a mark, even when another mark takes its old slot.
do
    local function Profile()
        return { bars = { resourceMarks = {
            { value = 10, color = { 1, 0, 0 } },
            { value = 20, color = { 0, 1, 0 } },
            { value = 30, color = { 0, 0, 1 } },
        } } }
    end
    local function Remove(full, index, owner)
        local first, second = Profile(), Profile()
        if owner == "sameColors" then
            first.bars.resourceMarks[3].color[2], second.bars.resourceMarks[3].color[2] = 1, 1
        end
        local entry = { name = "Raid", enabled = owner ~= "disabled", conditions = { context = "raid" }, patch = {
            { path = { "bars", "resourceMarks", 2, "value" }, value = 25 },
            { path = { "bars", "resourceMarks", 2, "color", 2 }, value = .5 },
            { path = { "bars", "resourceMarks", 3, "width" }, value = 7 },
        } }
        second.profileVariants = { version = 1, entries = { entry } }
        local marks = second.bars.resourceMarks
        marks[2].color[2], marks[3].width = .8, 4
        MSUF_GlobalDB = { profiles = { First = first, Second = second }, global = {} }
        MSUF_ActiveProfile, MSUF_DB = "First", first
        local link = { name = "Marks", members = { First = true, Second = true }, modules = { resources = true } }
        if owner == "excluded" then link.exclude = { { "bars", "resourceMarks" } } end
        assert(S.Replace({ link }))
        table.remove(first.bars.resourceMarks, index)
        assert(S.Flush(full))
        marks = second.bars.resourceMarks
        if owner == "excluded" then
            assert(#marks == 3 and marks[2].value == 20 and entry.patch[1].path[3] == 2, "excluded list changed")
            return
        end
        local label = (full and "full" or "delta") .. " remove " .. index .. " " .. owner
        local left, right = index == 1 and 20 or 10, index == 3 and 20 or 30
        assert(#marks == 2 and marks[1].value == left and marks[2].value == right,
            ("%s base %s,%s"):format(label, tostring(marks[1].value), tostring(marks[2].value)))
        if index ~= 3 then
            assert(marks[2].color[2] == first.bars.resourceMarks[2].color[2] and marks[2].width == 4, label .. " lost the third mark's base")
        end
        local slot = index == 1 and 1 or 2
        if index ~= 2 then assert(marks[slot].color[2] == .8, label .. " overwrote a local color") end
        assert(#entry.patch == (index == 1 and 3 or index == 2 and 1 or 2), label .. " wrong surviving patches")
        assert(entry.patch[1].path[3] == slot, label .. " wrong surviving slot")
        local applied = V.Resolve(second, { location = "raid" })
        assert(applied == (owner ~= "disabled"), label)
        if owner == "disabled" then
            assert(marks[1].value == left and marks[2].width == 4, label .. " applied a disabled variant")
        else
            if index ~= 2 then assert(marks[slot].value == 25 and marks[slot].color[2] == .5, label) end
            if index ~= 3 then assert(marks[2].value == 30 and marks[2].width == 7, label) end
        end
        V.Restore()
        assert(marks[1].value == left and marks[2].value == right, label .. " failed to restore base")
    end
    for _, full in ipairs({ false, true }) do
        Remove(full, 3, "target")
        Remove(full, 1, "target")
        Remove(full, 2, "target")
        Remove(full, 1, "sameColors")
        Remove(full, 1, "disabled")
        Remove(full, 1, "excluded")
    end
end

-- A delta compares surviving rows even when the new value equals the previous occupant's.
do
    local recording = { ProfileVariants = V, ProfileSync = S, ProfileFields = NS.ProfileFields,
        ProfileNormalize = { ClearStatusTest = function() end }, ProfileRuntime = { Apply = function() end } }
    assert(loadfile(root .. "/MidnightSimpleUnitFrames/State/MSUF_ProfileVariantEditor.lua"))("MSUF", recording)
    local function Linked(mode)
        local a = { bars = { resourceMarks = {
            { value = 10, width = 3 }, { value = 20, width = 6 }, { value = 30, width = 4 },
        } } }
        local b = NS.ProfileFields.CopySnapshot(a)
        local field = { path = { "bars", "resourceMarks", 2, "value" }, value = 25 }
        if mode == "color" then field.path[4], field.value = "color", { .5, 1, 1 } end
        local owner = mode == "extra" and a or b
        owner.profileVariants = { version = 1, entries = { { name = "Raid", patch = { field } } } }
        if mode == "extra" then table.remove(a.bars.resourceMarks) end
        MSUF_GlobalDB = { profiles = { A = a, B = b }, global = {} }
        MSUF_DB, MSUF_ActiveProfile = a, "A"
        assert(S.Replace({ { name = "Marks", members = { A = true, B = true }, modules = { resources = true } } }))
        return a.bars.resourceMarks, b
    end
    local function Check(b, slot, expected)
        local marks, patch = b.bars.resourceMarks, b.profileVariants.entries[1].patch
        assert(#patch == 1 and patch[1].path[3] == slot, "lost or displaced raid patch")
        assert(#marks == #expected)
        for i, value in ipairs(expected) do assert(marks[i].value == value, "wrong base at mark " .. i) end
        assert(V.Resolve(b, { location = "raid" }) and marks[slot].value == 25)
        V.Restore()
        assert(marks[slot].value == expected[slot])
    end
    for _, full in ipairs({ false, true }) do
        for _, width in ipairs({ 3, 6 }) do
            local a, b = Linked("color")
            table.remove(a, 1)
            a[1].width = width
            assert(S.Flush(full) and S.Flush())
            assert(b.bars.resourceMarks[1].width == width and b.bars.resourceMarks[2].width == 4, "shifted width")
            assert(b.profileVariants.entries[1].patch[1].path[3] == 1)
        end
        for _, interim in ipairs({ false, true }) do
            for _, index in ipairs({ 1, 3 }) do
                local a, b = Linked()
                a[2].value = 22
                if interim then assert(S.Flush() and b.bars.resourceMarks[2].value == 20) end
                table.remove(a, index)
                assert(S.Flush(full))
                if index == 1 then Check(b, 1, { 20, 30 }) else Check(b, 2, { 10, 20 }) end
            end
        end
        local a, b = Linked("extra")
        a[1].width = 7
        assert(S.Flush(full) and b.bars.resourceMarks[1].width == 7)
        assert(#b.bars.resourceMarks == (full and 2 or 3), "width edit changed list length")
        a, b = Linked()
        table.remove(a, 1)
        a[3] = { value = 50, width = 2 }
        assert(S.Flush(full))
        Check(b, 1, { 20, 30, 50 })
        a, b = Linked()
        a[1].value, a[2].value, a[3].value = 20, 30, 40
        assert(S.Flush(full))
        Check(b, 2, { 20, 20, 40 })
        a, b = Linked()
        local order = S.CaptureMarkOrder()
        table.remove(a, 1)
        -- Undo restores contents into the surviving tables, then creates the missing last row.
        a[1].value, a[1].width, a[2].value, a[2].width = 10, 3, 20, 6
        a[3] = { value = 30, width = 4 }
        S.RestoreMarkOrder(order, MSUF_DB)
        a[1].width = 7
        assert(S.Flush(full) and b.bars.resourceMarks[1].width == 7)
        Check(b, 2, { 10, 20, 30 })
        a, b = Linked()
        MSUF_DB.profileVariants = { version = 1, entries = { { name = "Edit", patch = {} } } }
        assert(V.BeginRecording("Edit") and V.SaveRecording())
        assert(a[2] ~= MSUF_DB.bars.resourceMarks[2])
        table.remove(MSUF_DB.bars.resourceMarks, 1)
        assert(S.Flush(full))
        Check(b, 1, { 20, 30 })
    end
    for _, plain in ipairs({ true, false }) do
        local a, b = Linked()
        if plain then b.profileVariants = nil end
        table.remove(b.bars.resourceMarks)
        table.remove(a, 1)
        assert(S.Flush() and #b.bars.resourceMarks == 2 and b.bars.resourceMarks[2].value == 30, "short member lost incoming mark")
        if not plain then Check(b, 1, { 20, 30 }) end
    end
    local a, b = Linked()
    b.bars.resourceMarks[4] = { value = 40 }
    local patch = b.profileVariants.entries[1].patch
    patch[2] = { path = { "bars", "resourceMarks", 4, "width" }, value = 9 }
    table.remove(a, 1)
    assert(S.Flush() and b.bars.resourceMarks[3].value == 40 and patch[2].path[3] == 3, "local tail did not follow removal")
end

-- Identical final values may come from different edits. Exercise the real history cursor.
do
    local world = C.NewWorld(root, "Mainline", "Tester-Realm")
    local core, env = world.core, world.env
    local H, sync, variants = core.History, core.ProfileSync, core.ProfileVariants
    env.InCombatLockdown = function() return false end
    env.UnitAffectingCombat = function() return false end
    local options = "MidnightSimpleUnitFrames_Options/Shell/Menu2/"
    local schema = assert(io.open(root .. "/" .. options .. "MSUF_Menu2_ControlSchema.lua", "rb"))
    local defaults = assert(schema:read("*a"):match("Schema%.MarkDefaults%s*=%s*(%b{})"))
    schema:close()
    local menu = { AdvancedColorsParts = {}, AdvancedPage = { DeepCopyTable = core.ProfileFields.CopySnapshot },
        ControlSchema = { MarkDefaults = assert(loadstring("return " .. defaults))() } }
    local model = assert(loadfile(root .. "/" .. options .. "Model/MSUF_Menu2_Model_ResourceExtras.lua"))
    setfenv(model, env)("MSUF", setmetatable({ MSUF2 = menu }, { __index = core }))
    local edit = menu.ResourceExtrasPage
    -- As earlier versions added a mark: at the end of the list on screen, so a raid-only row leaves a gap in the base.
    local function Add(list, value, width)
        local mark = core.ProfileFields.CopySnapshot(menu.ControlSchema.MarkDefaults)
        mark.value, mark.width = value, width or mark.width
        list[#list + 1] = mark
    end
    local function Marks(values)
        local list = {}
        for _, value in ipairs(values) do Add(list, value) end
        return list
    end
    local function Start(values, target, slot, widths)
        local a = { general = {}, bars = { resourceMarks = Marks(values) } }
        if widths then a.bars.resourceMarks[1].width, a.bars.resourceMarks[2].width = 3, 6 end
        local b = core.ProfileFields.CopySnapshot(a)
        if target then b.bars.resourceMarks = Marks(target) end
        b.profileVariants = { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
            patch = { { path = { "bars", "resourceMarks", slot or 2, "value" }, value = 25 } } } } }
        env.MSUF_GlobalDB = { profiles = { Default = a, B = b }, global = {} }
        env.MSUF_DB, env.MSUF_ActiveProfile = a, "Default"
        H.EnsureDB()
        assert(sync.Replace({ { name = "Marks", members = { Default = true, B = true }, modules = { resources = true } } }))
        H.ClearHistory()
        assert(H.StartHistorySession("menu"))
        return a.bars.resourceMarks, b
    end
    local function Remove(marks, index, scope)
        assert(H.CaptureHistory("Remove mark", "test:marks", function()
            edit.SelectMark(index)
            edit.RemoveMark(function() return { resourceMarks = marks } end)
            return true
        end, scope))
    end
    local function Verify(b, full, expected, slot, label)
        assert(sync.Flush(full))
        local marks, patch = b.bars.resourceMarks, b.profileVariants.entries[1].patch
        local function Check(raid)
            assert(#marks == #expected, label .. " count")
            for i, value in ipairs(expected) do
                assert(marks[i].value == (raid and slot == i and 25 or value), label .. " value " .. i)
            end
        end
        assert(#patch == (slot and 1 or 0) and (not slot or patch[1].path[3] == slot), label .. " raid patch")
        Check(false)
        variants.Resolve(b, { location = "raid" })
        Check(true)
        variants.Restore()
        Check(false)
        H.EndHistorySession("menu")
    end
    for _, full in ipairs({ false, true }) do
        for _, undo in ipairs({ true, false }) do
            local a, b = Start({ 10, 20, 30 })
            Remove(a, 2, "bars.resourceMarks")
            if undo then
                assert(H.Undo() and H.Redo() and H.Undo())
            else
                Add(a, 30)
            end
            a[2].value = 22
            Verify(b, full, undo and { 10, 20, 30 } or { 10, 22, 30 }, undo and 2 or nil, "middle")
            a, b = Start({ 10, 20 }, nil, nil, true)
            Remove(a, 1)
            if undo then assert(H.Undo()) else Add(a, 20, 6) end
            a[1].value, a[1].width = 10, 6
            Verify(b, full, undo and { 10, 20 } or { 20, 20 }, undo and 2 or 1, "same widths")
            a, b = Start({ 10, 20 }, nil, nil, true)
            Remove(a, 1, "bars")
            if undo then
                assert(H.Undo())
                Remove(a, 2)
            end
            a[1].value, a[1].width = 22, 3
            Verify(b, full, undo and { 22 } or { 20 }, not undo and 1 or nil, "single survivor")
            a, b = Start({ 10, 20, 30 }, { 10, 20, 30, 40 })
            a[2].value = 22
            if undo then assert(sync.Flush()) end
            table.remove(a, 1)
            Verify(b, full, full and { 20, 30 } or { 20, 30, 40 }, 1, "longer member")
        end
        local a, b = Start({ 10, 20, 30 })
        Remove(a, 1)
        assert(H.Undo())
        Remove(a, 3)
        Verify(b, full, { 10, 20 }, 2, "undo then delete last")
        a, b = Start({ 10, 20, 30 })
        Remove(a, 1)
        assert(H.Undo() and H.Redo())
        Verify(b, full, { 20, 30 }, 1, "redo")
        a, b = Start({ 10, 20 })
        Remove(a, 2)
        Add(a, 20)
        Verify(b, full, { 10, 20 }, nil, "replace identical last")
        a, b = Start({ 10, 20, 30 })
        Remove(a, 1)
        assert(H.ResetHistorySession())
        a[2].value = 22
        Verify(b, full, { 10, 20, 30 }, 2, "reset session")
        a, b = Start({ 10, 20, 30 })
        Remove(a, 1)
        assert(H.CancelHistorySurface("menu", true))
        a[1].width = 7
        Verify(b, full, { 10, 20, 30 }, 2, "cancel")
        assert(b.bars.resourceMarks[1].width == 7)
        a, b = Start({ 10, 20, 30 })
        Remove(a, 1, "bars")
        assert(sync.Flush() and b.profileVariants.entries[1].patch[1].path[3] == 1)
        assert(H.Undo())
        Verify(b, full, { 10, 20, 30 }, 2, "undo after sync")
    end
    for _, target in ipairs({ { 40, 10, 20, 30 }, { 20, 10, 30 }, { 10, 20 } }) do
        local slot = #target == 4 and 3 or #target == 3 and 1 or 2
        local a, b = Start({ 10, 20, 30 }, target, slot)
        table.remove(a, 1)
        Verify(b, true, { 20, 30 }, 1, "full member " .. #target)
    end
    -- Members can already have a different order when the group is created.
    local function RecordGroup(target, fields, source)
        local a = { general = {}, bars = { resourceMarks = Marks(source or { 10, 20, 30 }) } }
        local b = { general = {}, bars = { resourceMarks = Marks(target) } }
        env.MSUF_GlobalDB = { profiles = { Default = a, B = b }, global = {} }
        env.MSUF_DB, env.MSUF_ActiveProfile = b, "B"
        sync.Activate()
        assert(variants.Replace(b, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" }, patch = {} } } }))
        assert(variants.BeginRecording("Raid"))
        for _, field in ipairs(fields) do b.bars.resourceMarks[field[1]][field[2]] = field[3] end
        assert(variants.SaveRecording())
        local patch = b.profileVariants.entries[1].patch
        assert(#patch == #fields)
        variants.Restore()
        env.MSUF_DB, env.MSUF_ActiveProfile = a, "Default"
        sync.Activate()
        assert(sync.Replace({ { name = "Marks", members = { Default = true, B = true }, modules = { resources = true } } }))
        return a, b, patch
    end
    -- A field edit must not leave a partial row or a hole when a member has no marks yet.
    local function MissingMarks(shape, full, mode)
        local a, b = RecordGroup({ 10, 20 }, {}, { 10, 20 })
        b.profileVariants = nil
        if shape == "missing" then b.bars.resourceMarks = nil
        elseif shape == "bars" then b.bars = nil
        elseif shape == "empty" then b.bars.resourceMarks = {}
        elseif shape == "short" then b.bars.resourceMarks[2] = nil end
        local bars, rows = b.bars, a.bars.resourceMarks
        local before = bars and bars.resourceMarks and core.ProfileFields.CopySnapshot(bars.resourceMarks)
        local width = { "bars", "resourceMarks", 2, "width" }
        if mode == "group" or mode == "mixed" then
            local groups = sync.GetGroups()
            groups[1].exclude = { width }
            assert(sync.Replace(groups))
        elseif mode == "source" or mode == "target" then
            local owner = mode == "source" and a or b
            owner.profileVariants = assert(variants.Validate({ version = 1, entries = { {
                name = "Raid", conditions = { context = "raid" }, patch = { { path = width, value = 8 } }
            } } }))
        end
        if mode == "delete" then table.remove(rows, 1)
        elseif mode == "remove" then rows[2].width = nil
        else rows[2].width = 7 end
        if mode == "mixed" then rows[1].width, a.bars.resourceExtraWidth = 5, 177 end
        local fields, writes = core.ProfileFields, 0
        local write = fields.Write
        fields.Write = function(db, path, value)
            if db == b and path[1] == "bars" and path[2] == "resourceMarks" then writes = writes + 1 end
            return write(db, path, value)
        end
        local ok, why = sync.Flush(full)
        fields.Write = write
        assert(ok, why)
        local label = shape .. " " .. (mode or (full and "full" or "delta"))
        local got = b.bars and b.bars.resourceMarks
        if mode == "mixed" then
            assert(fields.Equal(got, { rows[1] }) and b.bars.resourceExtraWidth == 177, label)
        elseif mode then
            assert(b.bars == bars and fields.Equal(got, before) and writes == 0, label .. " changed an excluded or missing field")
        else
            assert(fields.Equal(got, rows), label .. " incomplete rows")
            assert(got ~= rows and got[2] ~= rows[2] and got[2].color ~= rows[2].color, label .. " shared source")
        end
    end
    for _, shape in ipairs({ "missing", "bars", "empty", "short", "same" }) do
        MissingMarks(shape, false)
        MissingMarks(shape, true)
    end
    for _, shape in ipairs({ "missing", "bars", "empty", "short" }) do
        for _, mode in ipairs({ "source", "target", "group", "remove", "mixed" }) do
            MissingMarks(shape, false, mode)
        end
        if shape == "missing" or shape == "bars" then MissingMarks(shape, false, "delete") end
    end
    -- A private extra row follows only the base rows actually received.
    for _, mode in ipairs({ "blocked", "remove", "mixed", "width" }) do
        local a, b = RecordGroup({ 10 }, {}, { 10, 20 })
        local extra = Marks({ 45 })[1]
        assert(variants.Replace(b, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
            patch = { { path = { "bars", "resourceMarks", 2 }, value = extra } } } } }))
        if mode == "blocked" or mode == "mixed" then
            a.profileVariants = assert(variants.Validate({ version = 1, entries = { { name = "Raid",
                conditions = { context = "raid" }, patch = { { path = { "bars", "resourceMarks", 2, "width" }, value = 8 } } } } }))
        end
        sync.Activate(true)
        local rows = a.bars.resourceMarks
        if mode == "remove" then rows[2].width = nil else rows[2].width = 7 end
        if mode == "mixed" then rows[1].width = 5 end
        a.bars.resourceExtraWidth = 177
        assert(sync.Flush())
        local slot = mode == "width" and 3 or 2
        local expected = slot == 3 and rows or { rows[1] }
        local patch = b.profileVariants.entries[1].patch
        assert(#patch == 1 and patch[1].path[3] == slot and b.bars.resourceExtraWidth == 177, mode)
        assert(core.ProfileFields.Equal(b.bars.resourceMarks, expected), mode)
        assert(variants.Resolve(b, { location = "raid" }) and b.bars.resourceMarks[slot].value == 45)
        variants.Restore()
        assert(core.ProfileFields.Equal(b.bars.resourceMarks, expected), mode)
    end
    -- Exclusions belong to the planned row. A skipped edit cannot establish a positional binding.
    for _, remove in ipairs({ false, true }) do
        local a, b = RecordGroup({ 20, 10 }, { { 1, "width", 8 } }, { 10, 20 })
        local first, second = b.bars.resourceMarks[1], b.bars.resourceMarks[2]
        if remove then a.bars.resourceMarks[2].width = nil else a.bars.resourceMarks[2].width = 7 end
        assert(sync.Flush())
        local patch = b.profileVariants.entries[1].patch
        assert(b.bars.resourceMarks[1] == first and b.bars.resourceMarks[2] == second and patch[1].path[3] == 1)
        a.bars.resourceMarks[1].width = 5
        assert(sync.Flush())
        assert(b.bars.resourceMarks[1] == second and second.width == 5 and b.bars.resourceMarks[2] == first)
        assert(first.width == menu.ControlSchema.MarkDefaults.width and patch[1].path[3] == 2)
        assert(variants.Resolve(b, { location = "raid" }) and first.width == 8)
        variants.Restore()
        assert(first.width == menu.ControlSchema.MarkDefaults.width)
    end
    do
        local a, b = RecordGroup({ 20 }, {}, { 10, 20 })
        b.profileVariants = nil
        local row = b.bars.resourceMarks[1]
        row.width, a.bars.resourceMarks[2].width = nil, nil
        assert(sync.Flush() and #b.bars.resourceMarks == 1 and b.bars.resourceMarks[1] == row)
        a.bars.resourceMarks[2].width = 6
        assert(sync.Flush() and core.ProfileFields.Equal(b.bars.resourceMarks, a.bars.resourceMarks))
        a.bars.resourceMarks[2].width = nil
        assert(sync.Flush() and b.bars.resourceMarks[2] == row and row.width == nil)
    end
    local function Recorded(full, key, target, slot, remove, expected, dest, mode)
        local override = key == "width" and 7 or target[slot] + 5
        local fields = { { slot, key, override } }
        if mode == "both" then fields[2] = { 2, key, key == "width" and 8 or 15 } end
        local a, b, patch = RecordGroup(target, fields, mode == "duplicate" and { 10, 20, 20 })
        if mode == "edit" then
            a.bars.resourceMarks[2].value = 22
            assert(sync.Flush())
        end
        if remove then
            assert(H.StartHistorySession("menu"))
            Remove(a.bars.resourceMarks, remove, "bars.resourceMarks")
            assert(H.Undo() and H.Redo())
            H.EndHistorySession("menu")
        end
        assert(sync.Flush(full))
        local label = (full and "full " or "delta ") .. table.concat(target, ",") .. " " .. key .. " remove " .. tostring(remove)
        local function Check(raid)
            local marks = b.bars.resourceMarks
            assert(#marks == #expected, label .. " count")
            for i, value in ipairs(expected) do
                local active = raid and i == dest
                assert(marks[i].value == (active and key == "value" and override or value), label .. " value " .. i)
                assert(marks[i].width == (active and key == "width" and override or menu.ControlSchema.MarkDefaults.width), label .. " width " .. i)
            end
        end
        Check(false)
        assert(#patch == (dest and 1 or 0), label .. " saved patch count")
        if dest then assert(patch[1].path[3] == dest and patch[1].path[4] == key and patch[1].value == override, label .. " path") end
        variants.Resolve(b, { location = "raid" })
        Check(true)
        variants.Restore()
        Check(false)
    end
    for _, full in ipairs({ false, true }) do
        for _, key in ipairs({ "value", "width" }) do
            Recorded(full, key, { 10, 30 }, 2, 2, { 10, 30 }, 2)
            Recorded(full, key, { 30 }, 1, 1, { 20, 30 }, 2)
            Recorded(full, key, { 20 }, 1, 1, { 20, 30 }, 1)
            Recorded(full, key, { 20 }, 1, 3, { 10, 20 }, 2)
            Recorded(full, key, { 30, 10, 20 }, 1, 1, { 20, 30 }, 2)
            Recorded(full, key, { 20, 10, 30 }, 1, 1, { 20, 30 }, 1)
            Recorded(full, key, { 20, 10, 30 }, 1, 1, { 20, 30 }, 1, "both")
            Recorded(full, key, { 20, 10, 30, 40 }, 1, 1, full and { 20, 30 } or { 20, 30, 40 }, 1, "both")
            Recorded(full, key, { 20 }, 1, 2, { 10, 20 }, 2, "duplicate")
            Recorded(full, key, { 10, 20, 30 }, 2, 2, { 10, 30 })
            for _, target in ipairs({ { 20, 10, 30 }, { 20, 10 } }) do
                Recorded(full, key, target, 1, nil, full and { 10, 20, 30 } or target, full and 2 or 1)
            end
        end
        Recorded(full, "value", { 10, 30, 30 }, 2, 3, { 10, 30 }, 2)
        Recorded(full, "value", { 40 }, 1, 1, { 40, 30 }, 1)
        Recorded(full, "value", { 10, 40, 30 }, 2, 2, full and { 10, 30 } or { 10, 30, 40 }, not full and 3)
        Recorded(full, "value", { 10, 20, 30 }, 2, 2, full and { 10, 30 } or { 10, 30, 20 }, not full and 3, "edit")
    end
    local function CheckMember(b, label, base, paths, raid)
        local function Check(expected)
            local values = {}
            for i, row in ipairs(b.bars.resourceMarks) do
                values[i] = row.value .. (row.width == menu.ControlSchema.MarkDefaults.width and "" or "/" .. row.width)
            end
            local actual = table.concat(values, ",")
            assert(actual == expected, label .. " got " .. actual .. " expected " .. expected)
        end
        Check(base)
        local saved = {}
        for i, field in ipairs(b.profileVariants and b.profileVariants.entries[1].patch or {}) do
            assert(field.path[1] == "bars" and field.path[2] == "resourceMarks")
            saved[i] = field.path[3] .. "." .. field.path[4] .. "=" .. field.value
        end
        table.sort(saved)
        assert(table.concat(saved, ",") == paths, label .. " saved " .. table.concat(saved, ","))
        local resolved = variants.Resolve(b, { location = "raid" })
        assert((not not resolved) == (#saved > 0), label .. " raid")
        Check(raid)
        variants.Restore()
        Check(base)
    end
    local function Switch(name)
        assert(env.MSUF_SwitchProfile(name))
        assert(env.MSUF_ActiveProfile == name and env.MSUF_DB == env.MSUF_GlobalDB.profiles[name])
    end
    local function RemoveFirst(a)
        edit.SelectMark(1)
        edit.RemoveMark(function() return a.bars end)
    end
    -- Adding a shared row must not bind a reversed member to positions it never received.
    do
        local function AfterAdd(mode, action)
            local direct = mode == "direct"
            local source = direct and { 10, 20, 30 } or { 10, 20 }
            local target = direct and { 20, 10, 30 } or mode == "ordered" and { 10, 20 } or { 20, 10 }
            local a, b = RecordGroup(target, {}, source)
            a.profileVariants = nil
            if mode == "schema" then
                assert(variants.Replace(b, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
                    patch = { { path = { "bars", "resourceExtraWidth" }, value = 137 } } } } }))
            else b.profileVariants = nil end
            local fields = core.ProfileFields
            local localRow
            if mode == "private" or mode == "ordered" then
                local row = b.bars.resourceMarks[mode == "ordered" and 2 or 1]
                row.width, row.color[1] = 4, .25
                localRow = fields.CopySnapshot(row)
            end
            sync.Activate(true)
            local label = mode .. " " .. action
            if not direct then
                Add(a.bars.resourceMarks, 30)
                assert(sync.Flush())
                local got = b.bars.resourceMarks
                assert(#got == 3 and fields.Equal(got[3], a.bars.resourceMarks[3]), label .. " append")
            end
            if action == "raid" then
                assert(variants.Replace(a, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
                    patch = { { path = { "bars", "resourceMarks", 3, "width" }, value = 7 } } } } }))
            end
            if action == "width" then a.bars.resourceMarks[1].width = 5 else RemoveFirst(a) end
            local expected = fields.CopySnapshot(a.bars.resourceMarks)
            assert(expected[1].value == (action == "width" and 10 or 20) and expected[#expected].value == 30, label)
            if localRow then expected[action == "width" and 2 or 1] = localRow end
            for pass = 1, 2 do
                assert(sync.Flush())
                assert(fields.Equal(b.bars.resourceMarks, expected), label .. " wrong member row on pass " .. pass)
                if mode == "schema" then
                    local patch = b.profileVariants.entries[1].patch
                    assert(#patch == 1 and patch[1].path[2] == "resourceExtraWidth" and patch[1].value == 137)
                end
                if action == "raid" then
                    CheckMember(a, label, "20,30", "2.width=7", "20,30/7")
                end
            end
        end
        for _, mode in ipairs({ "direct", "plain", "schema", "private", "ordered" }) do
            AfterAdd(mode, "raid")
            AfterAdd(mode, "width")
            AfterAdd(mode, "delete")
        end
        -- A growing list can also have lost its first row before the flush.
        local first, member = RecordGroup({ 10, 20 }, {}, { 10, 20 })
        member.profileVariants = nil
        member.bars.resourceMarks[2].width = 4
        RemoveFirst(first)
        Add(first.bars.resourceMarks, 30)
        Add(first.bars.resourceMarks, 40)
        assert(sync.Flush())
        CheckMember(member, "delete and add twice", "20/4,30,40", "", "20/4,30,40")

        -- A previous protected swap establishes the opposite binding despite the same visible values.
        local a, b = RecordGroup({ 10, 20 }, { { 1, "value", 15 }, { 2, "value", 25 }, { 2, "width", 7 } }, { 10, 20 })
        local rows = a.bars.resourceMarks
        rows[1].value, rows[2].value = 20, 10
        assert(sync.Flush())
        Add(rows, 30)
        assert(sync.Flush())
        rows[1].width = 5
        assert(sync.Flush())
        CheckMember(b, "bound add width", "10/5,20,30", "1.value=15,2.value=25,2.width=7", "15/5,25/7,30")
        RemoveFirst(a)
        assert(sync.Flush() and sync.Flush())
        CheckMember(b, "bound add delete", "20,30", "1.value=25,1.width=7", "25/7,30")
    end
    -- A structural delta must create whole missing rows even without any variants.
    local function ShortPlain(append, mode, schema)
        local target = { 10 }
        if mode == "local" then target = { 20 }
        elseif mode == "same-size" then target = { 10, 20 } end
        local a, b = RecordGroup(target, {}, append and { 10, 20 } or { 10, 20, 30 })
        a.profileVariants, b.profileVariants = nil, nil
        local rows, member = a.bars.resourceMarks, b.bars.resourceMarks
        local function Class(row)
            row.target, row.mode = "CLASS", "ABSOLUTE"
        end
        for _, row in ipairs(rows) do Class(row) end
        for _, row in ipairs(member) do Class(row) end
        local subject, saved
        if schema then
            subject = schema == "source" and a or b
            local entries = {}
            if schema ~= "empty" then
                local mark = schema == "mark"
                local path = mark and { "bars", "resourceMarks", 1, "width" } or { "player", "width" }
                if not mark then subject.player = { width = 241 } end
                entries[1] = { name = "Raid", conditions = { context = "raid" },
                    patch = { { path = path, value = mark and 7 or 305 } } }
            end
            subject.profileVariants = assert(variants.ValidateForProfile(subject, { version = 1, entries = entries }))
            saved = core.ProfileFields.CopySnapshot(subject.profileVariants)
        end
        sync.Activate(true)
        if mode == "local" or mode == "same-size" then
            member[#member].width, member[#member].color[1] = 7, .25
        elseif mode == "list" or mode == "field" or mode == "blocked" then
            local groups = sync.GetGroups()
            local path = { "bars", "resourceMarks" }
            if mode == "field" then path[3], path[4] = 1, "width" end
            if mode == "blocked" then path[3] = 3 end
            groups[1].exclude = { path }
            assert(sync.Replace(groups))
            member[1].width = 7
        end
        local fields = core.ProfileFields
        local before = fields.CopySnapshot(member)
        if append then
            Add(rows, 30)
            Class(rows[3])
        elseif mode == "blocked" then
            edit.SelectMark(3)
            edit.RemoveMark(function() return a.bars end)
        else
            RemoveFirst(a)
        end
        if mode == "field" then rows[1].width = 5 end
        a.bars.resourceExtraWidth = 177
        local expected = fields.CopySnapshot(rows)
        if mode == "list" or mode == "blocked" then expected = before
        elseif mode == "field" then expected[1].width = 7
        elseif mode == "local" or mode == "same-size" then
            expected[append and 2 or 1] = before[#before]
        end
        local label = (append and "short append " or "short delete ") .. mode .. (schema and " " .. schema or "")
        local function Check()
            if subject then
                assert(fields.Equal(subject.profileVariants, saved), label .. " changed variant")
                if schema == "source" or schema == "member" then assert(subject.player.width == 241, label) end
            end
            local got = b.bars.resourceMarks
            assert(b.bars.resourceExtraWidth == 177, label .. " unrelated edit")
            assert(fields.Equal(got, expected), label .. " incomplete or overwritten row")
            for i, row in ipairs(got) do
                assert(row ~= rows[i] and row.color ~= rows[i].color, label .. " shared source")
            end
        end
        assert(sync.Flush(mode == "full"))
        Check()
        assert(sync.Flush())
        Check()
    end
    for _, mode in ipairs({ "full", "list", "blocked", "plain", "local", "same-size", "field" }) do
        ShortPlain(true, mode)
        ShortPlain(false, mode)
    end
    for _, schema in ipairs({ "empty", "member", "source", "mark" }) do
        for _, mode in ipairs({ "field", "list", "blocked" }) do
            ShortPlain(true, mode, schema)
            ShortPlain(false, mode, schema)
        end
    end
    -- Resetting the page keeps the recorded widths. Rebuild only one base row.
    do
        local function DisplacedWidth(full, bound, chain)
            local widths = { { 1, "width", 7 }, { 2, "width", 8 } }
            if chain then widths[3] = { 3, "width", 9 } end
            local a, b = RecordGroup({ 10, 30, 40 }, widths, { 20, 10 })
            b.bars.resourceMarks = Marks({ bound and 20 or 10 })
            assert(variants.Replace(b, b.profileVariants))
            local original = b.bars.resourceMarks[1]
            if bound then
                a.bars.resourceMarks[1].color[1] = .25
                assert(sync.Flush() and original.color[1] == .25)
                original.value = 10
            end
            a.bars.resourceMarks[1].value = 22
            assert(sync.Flush(full))
            for pass = 1, 2 do
                local rows = b.bars.resourceMarks
                local slot = bound and 1 or 2
                assert(rows[slot] == original and rows[1].value == 22 and rows[slot + 1] == nil)
                assert(original.value == (bound and 22 or 10))
                assert(variants.Resolve(b, { location = "raid" }))
                local active = b.bars.resourceMarks
                assert(active[slot].width == 7 and active[slot + 1].width == 8)
                if chain then assert(active[slot + 2].width == 9) end
                variants.Restore()
                assert(rows[slot] == original and original.width == 2 and rows[slot + 1] == nil)
                if pass == 1 then assert(sync.Flush()) end
            end
        end
        DisplacedWidth(false, false, false)
        DisplacedWidth(true, false, false)
        DisplacedWidth(false, false, true)
        DisplacedWidth(false, true, false)
    end
    -- After a reset, only the width on the skipped slot lacks a row in a field delta.
    for _, mode in ipairs({ "pair", "single", "full", "tail" }) do
        local fields, full = core.ProfileFields, mode == "full"
        local widths = { { 2, "width", 7 } }
        if mode ~= "single" then widths[2] = { 3, "width", 8 } end
        if mode == "tail" then widths[3] = { 4, "width", 9 } end
        local a, b = RecordGroup(mode == "tail" and { 10, 20, 30, 40 } or { 10, 20, 30 }, widths)
        b.bars.resourceMarks = Marks({ 10 })
        assert(variants.Replace(b, b.profileVariants))
        a.profileVariants = assert(variants.ValidateForProfile(a, { version = 1, entries = { {
            name = "Hide", conditions = { context = "raid" },
            patch = { { path = { "bars", "resourceMarks", 2 }, remove = true } },
        } } }))
        sync.Activate(true)
        local expected = fields.CopySnapshot(b.profileVariants)
        local slots = { [7] = 3, [8] = full and 4 or 2, [9] = 4 }
        for _, field in ipairs(expected.entries[1].patch) do field.path[3] = slots[field.value] end
        local base, raid = Marks({ 10, 31 }), Marks({ 10, 31 })
        raid[3] = { width = 7 }
        if full then raid[4] = { width = 8 }
        elseif mode ~= "single" then raid[2].width = 8 end
        if mode == "tail" then raid[4] = { width = 9 } end
        a.bars.resourceMarks[3].value = 31
        for pass = 1, 3 do
            if pass == 3 then a.bars.resourceMarks[3].value, base[2].value, raid[2].value = 32, 32, 32 end
            local label = mode .. " skipped width " .. pass
            assert(sync.Flush(full and pass == 1))
            assert(variants.Validate(b.profileVariants))
            assert(fields.Equal(b.profileVariants, expected) and fields.Equal(b.bars.resourceMarks, base), label)
            assert(variants.Resolve(b, { location = "raid" }))
            -- Resolve installs a path-sorted copy. Only the slot varies among these width paths.
            if pass == 1 then
                table.sort(expected.entries[1].patch, function(a, b) return a.path[3] < b.path[3] end)
            end
            assert(fields.Equal(b.profileVariants, expected), label .. " resolved patch")
            assert(fields.Equal(b.bars.resourceMarks, raid), label .. " raid")
            variants.Restore()
            assert(fields.Equal(b.bars.resourceMarks, base), label .. " restored base")
            assert(fields.Equal(b.profileVariants, expected), label .. " restored patch")
        end
    end
    -- A whole extra row moves even on a free slot. Later fields share its order across variants.
    for _, split in ipairs({ false, true }) do
        local a, b = RecordGroup({ 10 }, {}, split and { 20, 10 } or { 10, 20 })
        local extra = Marks({ 45 })[1]
        local row = { path = { "bars", "resourceMarks", 2 }, value = extra }
        local width = { path = { "bars", "resourceMarks", 3, "width" }, value = 9 }
        local entries = { { name = "One", conditions = { context = "raid" }, patch = { row } } }
        if split then entries[2] = { name = "Two", conditions = { context = "raid" }, patch = { width } }
        else entries[1].patch[2] = width end
        assert(variants.Replace(b, { version = 1, entries = entries }))
        local fields = core.ProfileFields
        local expected = fields.CopySnapshot(b.profileVariants)
        expected.entries[1].patch[1].path[3] = 3
        expected.entries[split and 2 or 1].patch[split and 1 or 2].path[3] = 4
        local base = Marks(split and { 22, 10 } or { 10, 22 })
        a.bars.resourceMarks[split and 1 or 2].value = 22
        for pass = 1, 2 do
            assert(sync.Flush())
            assert(variants.Validate(b.profileVariants))
            assert(fields.Equal(b.profileVariants, expected), "displaced row and width")
            assert(fields.Equal(b.bars.resourceMarks, base))
            assert(variants.Resolve(b, { location = "raid" }))
            assert(fields.Equal(b.bars.resourceMarks, { base[1], base[2], extra, { width = 9 } }))
            variants.Restore()
            assert(fields.Equal(b.bars.resourceMarks, base) and fields.Equal(b.profileVariants, expected))
        end
    end
    -- Equal old identities take the no-plan shortcut. A blocked full copy cannot bind them.
    do
        local a, b = RecordGroup({ 10, 20 }, { { 1, "width", 7 } }, { 10, 20 })
        local ten, twenty = b.bars.resourceMarks[1], b.bars.resourceMarks[2]
        assert(variants.Replace(a, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
            patch = { { path = { "bars", "resourceMarks" }, value = Marks({ 55 }) } } } } }))
        a.bars.resourceMarks[1].value, a.bars.resourceMarks[2].value = 20, 10
        assert(sync.Flush(true))
        CheckMember(b, "blocked equal prefix", "10,20", "1.width=7", "10/7,20")
        assert(variants.Replace(a, nil))
        a.bars.resourceMarks[1].width = 6
        assert(sync.Flush())
        assert(b.bars.resourceMarks[1] == twenty and b.bars.resourceMarks[2] == ten, "blocked full bound equal rows")
        CheckMember(b, "released equal prefix", "20/6,10", "2.width=7", "20/6,10/7")
    end
    -- A whole-list exclusion must not establish an order the member never received.
    local function BlockedOrder(before, full)
        local a, b = RecordGroup({ 20, 10, 30 }, { { 1, "value", 25 } })
        local groups = sync.GetGroups()
        groups[2] = { name = "Frames", members = { Default = true, B = true }, modules = { unitframes = true } }
        assert(sync.Replace(groups))
        assert(variants.Replace(a, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
            patch = { { path = { "bars", "resourceMarks" }, value = Marks({ 55 }) } } } } }))
        a.bars.resourceMarks[1].width = 5
        a.player = a.player or {}
        a.player.width = 271
        if before ~= "direct" then
            assert(sync.Flush(before == "full"))
            assert(b.player.width == 271)
            CheckMember(b, before .. " blocked", "20,10,30", "1.value=25", "25,10,30")
        end
        assert(variants.Replace(a, nil))
        RemoveFirst(a)
        assert(sync.Flush(full))
        assert(b.player.width == 271)
        CheckMember(b, before .. " released", "20,30", "1.value=25", "25,30")
    end
    -- A saved group can receive its first marks via Copy shared modules now, before any delta.
    -- Earlier versions let the raid-only row cover the first mark, which then never reached the member.
    for case = 1, 4 do
        local full, covered = case % 2 == 0, case > 2
        local a, b = RecordGroup({}, {}, {})
        local function Bars() return a.bars end
        assert(variants.Replace(b, nil))
        assert(variants.Replace(a, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" }, patch = {} } } }))
        assert(variants.BeginRecording("Raid"))
        edit.AddMark(Bars)
        assert(variants.SaveRecording())
        variants.Restore()
        local patch = a.profileVariants.entries[1].patch
        assert(#patch == 1 and core.ProfileFields.Equal(patch[1].path, { "bars", "resourceMarks", 1 }))
        for _ = 1, 2 do
            if covered then Add(a.bars.resourceMarks, 50) else edit.AddMark(Bars) end
        end
        assert(core.ProfileFields.Equal(a.bars.resourceMarks, Marks({ 50, 50 })) and patch[1].path[3] == (covered and 1 or 3))
        assert(sync.Flush(full))
        local last = covered and 1 or 2
        local original = b.bars.resourceMarks[last]
        assert(core.ProfileFields.Equal(b.bars.resourceMarks, Marks(covered and { 50 } or { 50, 50 })))
        edit.SelectMark(2)
        edit.MarkRule(Bars).value = 70
        assert(sync.Flush())
        assert(b.bars.resourceMarks[last] == original
            and core.ProfileFields.Equal(b.bars.resourceMarks, Marks(covered and { 70 } or { 50, 70 })),
            "lost compact order on first " .. (full and "full" or "delta"))
        edit.MarkRule(Bars).width = 6
        assert(sync.Flush())
        assert(core.ProfileFields.Equal(b.bars.resourceMarks, covered and { a.bars.resourceMarks[2] } or a.bars.resourceMarks))
    end
    -- Insert before a private row, then cross the empty boundary again after removing the last base row.
    local function FirstWithExtra(full, missing)
        local a, b = RecordGroup({}, {}, {})
        local extra = Marks({ 45 })[1]
        assert(variants.Replace(b, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
            patch = { { path = { "bars", "resourceMarks", 1 }, value = extra } } } } }))
        if missing then a.bars.resourceMarks = nil end
        sync.Activate(true)
        local function Bars() return a.bars end
        local function Check(value)
            local label = (full and "full" or "delta") .. (missing and " missing" or " empty") .. " first " .. tostring(value)
            local rows = a.bars.resourceMarks
            local equal = core.ProfileFields.Equal
            assert(#rows == (value and 1 or 0) and (not value or rows[1].value == value), label .. " source")
            assert(equal(b.bars.resourceMarks, rows), label .. " base")
            local patch = b.profileVariants.entries[1].patch
            assert(#patch == 1 and equal(patch[1].path, { "bars", "resourceMarks", #rows + 1 })
                and equal(patch[1].value, extra), label .. " private row")
            assert(variants.Resolve(b, { location = "raid" }))
            assert(equal(b.bars.resourceMarks, value and { rows[1], extra } or { extra }), label .. " raid")
            variants.Restore()
            assert(equal(b.bars.resourceMarks, rows), label .. " restore")
        end
        for _, value in ipairs({ 10, 20 }) do
            edit.AddMark(Bars)
            edit.MarkRule(Bars).value = value
            assert(sync.Flush(full))
            Check(value)
            assert(sync.Flush())
            Check(value)
            RemoveFirst(a)
            assert(sync.Flush())
            Check(nil)
        end
    end
    FirstWithExtra(true, false)
    FirstWithExtra(false, false)
    FirstWithExtra(false, true)
    -- A variant-only row is outside the base even if a reset removed the list itself.
    local function EmptyWithExtra(shape, full, blocked)
        local a, b = RecordGroup({ 10 }, {}, { 10, 20 })
        if shape == "bars" then b.bars = nil
        elseif shape == "missing" then b.bars.resourceMarks = nil
        else b.bars.resourceMarks = {} end
        local extra = Marks({ 45 })[1]
        assert(variants.Replace(b, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
            patch = { { path = { "bars", "resourceMarks", 1 }, value = extra } } } } }))
        if blocked == "protected" then
            assert(variants.Replace(a, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
                patch = { { path = { "bars", "resourceMarks", 2, "width" }, value = 8 } } } } }))
        end
        sync.Activate(true)
        local bars, original = b.bars, b.bars and b.bars.resourceMarks
        local rows = a.bars.resourceMarks
        if blocked == "remove" then rows[2].width = nil
        elseif blocked == "delete" then RemoveFirst(a)
        else rows[2].width = 7 end
        if blocked ~= "remove" then a.bars.resourceExtraWidth = 177 end
        assert(sync.Flush(full))
        local patch = b.profileVariants.entries[1].patch
        assert(#patch == 1 and #patch[1].path == 3 and core.ProfileFields.Equal(patch[1].value, extra))
        if blocked == "remove" then assert(b.bars == bars) else assert(b.bars.resourceExtraWidth == 177) end
        if blocked then
            local actual = b.bars and b.bars.resourceMarks
            assert(actual == original and (not original or not next(original)), shape .. " " .. blocked)
            assert(patch[1].path[3] == 1, shape .. " moved private row")
            return
        end
        assert(patch[1].path[3] == 3 and core.ProfileFields.Equal(b.bars.resourceMarks, rows), shape)
        assert(variants.Resolve(b, { location = "raid" }))
        assert(core.ProfileFields.Equal(b.bars.resourceMarks, { rows[1], rows[2], extra }), shape .. " raid")
        variants.Restore()
        assert(core.ProfileFields.Equal(b.bars.resourceMarks, rows), shape .. " restore")
    end
    for _, full in ipairs({ false, true }) do
        for _, before in ipairs({ "direct", "delta", "full" }) do BlockedOrder(before, full) end
        for _, shape in ipairs({ "missing", "empty", "bars" }) do EmptyWithExtra(shape, full) end
    end
    for _, shape in ipairs({ "missing", "empty", "bars" }) do
        for _, reason in ipairs({ "protected", "remove", "delete" }) do EmptyWithExtra(shape, false, reason) end
    end
    -- All three rows already exist. After losing the binding, delete directly after
    -- a blocked width delta, without a shared edit that could repair a stale order.
    do
        local P, F = core.PublicGlobals, core.ProfileFields
        local harness = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
        local function Stored(name)
            return core.ProfileNormalize.ResolveStoredProfile(env.MSUF_GlobalDB.profiles[name], true)
        end
        local function Invalidate(mode, a, b)
            local g = env.MSUF_GlobalDB
            local fresh = F.CopySnapshot(b)
            if mode == "writer" then
                local groups = sync.GetGroups()
                groups[1].members.C = true
                assert(sync.Replace(groups))
            end
            if mode == "failed" then
                local snapshot, report, refused = variants.BaseSnapshot, sync.Report
                variants.BaseSnapshot = function(db, ...)
                    if db == a then return nil, "deliberate refusal" end
                    return snapshot(db, ...)
                end
                sync.Report = function(_, why) refused = why end
                Switch("C")
                variants.BaseSnapshot, sync.Report = snapshot, report
                assert(refused == "deliberate refusal")
            elseif mode == "member-edit" then
                Switch("B")
                env.MSUF_DB.bars.resourceExtraWidth = 77
            else
                Switch("C")
            end
            if mode == "source-change" then
                Stored("Default").bars.resourceMarks[3].color[2] = .25
            elseif mode == "writer" then
                -- Only B receives C's edit and the subsequent reversal.
                Stored("Default").profileVariants = assert(variants.Validate({ version = 1, entries = { {
                    name = "Local", conditions = { context = "raid" },
                    patch = { { path = { "bars", "resourceMarks" }, remove = true } },
                } } }))
                for _, width in ipairs({ 6, 2 }) do
                    env.MSUF_DB.bars.resourceMarks[3].width = width
                    assert(sync.Flush())
                    assert(Stored("B").bars.resourceMarks[3].width == width)
                    assert(Stored("Default").bars.resourceMarks[3].width == 2)
                end
                Stored("Default").profileVariants = nil
            elseif mode == "reset" then
                assert(P.MSUF_ResetProfile("B"))
                local new = Stored("B")
                new.bars.resourceMarks, new.profileVariants = fresh.bars.resourceMarks, fresh.profileVariants
            elseif mode == "import" then
                local wire = harness.Literal({ addon = "MSUF", fmt = 2, schema = 600, kind = "all", payload = fresh })
                assert(P.MSUF_ImportExternal(wire, "B"))
            elseif mode == "backup" then
                g._newerRevisionBackups = { B = { revision = 18, data = fresh } }
                assert(core.DefaultsSchema.RestoreProfileBackup("B"))
            elseif mode == "delete" then
                assert(P.MSUF_DeleteProfile("B"))
                g.profiles.B = fresh
                local groups = sync.GetGroups()
                groups[1].members.B = true
                assert(sync.Replace(groups))
            elseif mode == "store" or mode == "pool" then
                local old, new = mode == "store" and g or g.profiles, {}
                for key, value in pairs(old) do new[key] = value end
                if mode == "store" then env.MSUF_GlobalDB = new else g.profiles = new end
            elseif mode == "exclude" or mode == "module" then
                local saved, changed = sync.GetGroups(), sync.GetGroups()
                if mode == "exclude" then changed[1].exclude = { { "bars", "resourceMarks" } }
                else changed[1].modules = { unitframes = true } end
                assert(sync.Replace(changed) and sync.Replace(saved))
            end
            Switch("Default")
        end
        local function DeleteAfterSwitch(mode, index, full)
            local a, b = RecordGroup({ 10, 20, 30 }, { { 1, "value", 15 }, { 2, "value", 25 }, { 2, "width", 7 } })
            local g = env.MSUF_GlobalDB
            g.char = { ["Tester-Realm"] = { activeProfile = "Default" } }
            g.profiles.C = { general = {}, bars = { resourceMarks = Marks({ 10, 20, 30 }) } }
            -- Keep the first case at defaults. In the others 20 survives with its own base width.
            if index ~= 1 then
                b.bars.resourceMarks[2].width = 4
                b.bars.resourceMarks[2].color[1] = .5
            end
            local rows = a.bars.resourceMarks
            rows[1].value, rows[2].value = 20, 10
            assert(sync.Flush())
            local label = mode .. " blocked delta then remove " .. index .. (full and " full" or " delta")
            CheckMember(b, label, index == 1 and "10,20,30" or "10,20/4,30", "1.value=15,2.value=25,2.width=7", "15,25/7,30")
            Invalidate(mode, a, b)
            a, b = env.MSUF_DB, Stored("B")
            local before = F.CopySnapshot(b.bars.resourceMarks)
            a.bars.resourceMarks[1].width = 5
            assert(sync.Flush())
            -- Check ownership without resolving a variant or imposing an intermediate order.
            local current = Stored("B")
            local expected = { [10] = { value = 15 }, [20] = { value = 25, width = 7 } }
            local marks = current.bars.resourceMarks
            assert(#marks == 3, label)
            for _, row in ipairs(before) do
                local found
                for _, other in ipairs(marks) do
                    if F.Equal(row, other) then found = true end
                end
                assert(found, label .. " changed base " .. row.value)
            end
            for _, field in ipairs(current.profileVariants.entries[1].patch) do
                local owner = expected[marks[field.path[3]].value]
                assert(owner and owner[field.path[4]] == field.value, label .. " wrong owner")
                owner[field.path[4]] = nil
            end
            assert(not next(expected[10]) and not next(expected[20]), label .. " missing override")
            edit.SelectMark(index)
            edit.RemoveMark(function() return a.bars end)
            assert(sync.Flush(full))
            b = Stored("B")
            if index == 1 then
                CheckMember(b, label, "10,30", "1.value=15", "15,30")
            elseif index == 2 then
                CheckMember(b, label, "20/4,30", "1.value=25,1.width=7", "25/7,30")
            else
                CheckMember(b, label, "20/4,10", "1.value=25,1.width=7,2.value=15", "25/7,15")
            end
            if index ~= 1 then assert(a.bars.resourceMarks[1].width == 5, label) end
            if mode == "member-edit" then assert(b.bars.resourceExtraWidth == 77, label) end
            if not full then
                local kept = { before[2], before[1], before[3] }
                table.remove(kept, index)
                assert(F.Equal(b.bars.resourceMarks, kept), label .. " local fields")
            end
        end
        for _, mode in ipairs({ "member-edit", "source-change", "failed", "writer", "reset", "import",
            "backup", "delete", "store", "pool", "exclude", "module" }) do
            for index = 1, 3 do
                DeleteAfterSwitch(mode, index, false)
                DeleteAfterSwitch(mode, index, true)
            end
        end
    end
    -- After a genuine relink the first width edit targets a protected member field.
    -- Only a later shared edit may commit the new row order.
    local function CheckFreshDelta(a, b, label, tail)
        CheckMember(b, label .. " protected", "10,20," .. tail, "1.value=15,2.value=25,2.width=7", "15,25/7," .. tail)
        local row = a.bars.resourceMarks[3]
        local width = row.width
        row.width = 6
        assert(sync.Flush())
        CheckMember(b, label .. " shared", "20,10," .. tail .. "/6", "1.value=25,1.width=7,2.value=15", "25/7,15," .. tail .. "/6")
        row.width = width
        assert(sync.Flush())
    end
    -- A swap followed by a switch must preserve the same bindings as uninterrupted editing.
    local function AfterSwitch(full, mode, remove)
        local a, b = RecordGroup({ 10, 20, 30 }, { { 1, "value", 15 }, { 2, "value", 25 }, { 2, "width", 7 } })
        local profiles = env.MSUF_GlobalDB.profiles
        local paths = "1.value=15,2.value=25,2.width=7"
        local rows = a.bars.resourceMarks
        rows[1].value, rows[2].value = 20, 10
        assert(sync.Flush())
        CheckMember(b, "before " .. mode, "10,20,30", paths, "15,25/7,30")
        if mode ~= "direct" then
            profiles.C = { general = {}, bars = { resourceMarks = Marks({ 60 }) } }
            Switch(mode == "member" and "B" or "C")
            if mode == "two" then
                profiles.D = { general = {}, bars = { resourceMarks = Marks({ 70 }) } }
                Switch("D")
            elseif mode == "relink" then
                local groups = sync.GetGroups()
                assert(sync.Replace({}) and sync.Replace(groups))
            end
            Switch("Default")
            a, b = env.MSUF_DB, profiles.B
        end
        local fresh = mode == "relink" or mode == "member"
        local label = mode .. (full and " full" or " delta") .. (remove and " remove" or " width")
        if remove then RemoveFirst(a) else a.bars.resourceMarks[1].width = 5 end
        assert(sync.Flush(full))
        b = core.ProfileNormalize.ResolveStoredProfile(b, true)
        if fresh and not remove and not full then CheckFreshDelta(a, b, label, "30") end
        if remove and fresh then CheckMember(b, label, "10,30", "1.value=15", "15,30")
        elseif remove then CheckMember(b, label, "20,30", "1.value=25,1.width=7", "25/7,30")
        elseif fresh then CheckMember(b, label, "20,10,30", "1.value=25,1.width=7,2.value=15", "25/7,15,30")
        else CheckMember(b, label, "10/5,20,30", paths, "15/5,25/7,30") end
    end
    for _, full in ipairs({ false, true }) do
        for _, mode in ipairs({ "direct", "switch", "two", "member", "relink" }) do
            AfterSwitch(full, mode, false)
            AfterSwitch(full, mode, true)
        end
    end
    -- The model moves source paths once. Both the local colour and the protected width must survive.
    local function SourceRemoval(full)
        local a = { general = {}, bars = { resourceMarks = Marks({ 10, 20, 30 }) } }
        local b = core.ProfileFields.CopySnapshot(a)
        b.bars.resourceMarks[2].color[2], b.bars.resourceMarks[3].width = .8, 4
        env.MSUF_GlobalDB = { profiles = { Default = a, B = b }, global = {} }
        env.MSUF_DB, env.MSUF_ActiveProfile = a, "Default"
        a.profileVariants = assert(variants.Validate({ version = 1, entries = { {
            name = "Raid", conditions = { context = "raid" }, patch = {
                { path = { "bars", "resourceMarks", 2, "value" }, value = 25 },
                { path = { "bars", "resourceMarks", 2, "color", 2 }, value = .5 },
                { path = { "bars", "resourceMarks", 3, "width" }, value = 7 },
            } } } }))
        sync.Activate(true)
        assert(sync.Replace({ { name = "Marks", members = { Default = true, B = true }, modules = { resources = true } } }))
        RemoveFirst(a)
        local rows = a.bars.resourceMarks
        rows[1].width, rows[2].width, rows[1].color[2] = 5, 6, .3
        assert(sync.Flush(full))
        local target = b.bars.resourceMarks
        assert(not b.profileVariants and #target == 2 and target[1].value == 20 and target[2].value == 30)
        assert(target[1].color[2] == .8 and target[1].width == 5 and target[2].width == 4)
        local patch = a.profileVariants.entries[1].patch
        assert(#patch == 3)
        for _, field in ipairs(patch) do assert(field.path[3] == (field.path[4] == "width" and 2 or 1)) end
        assert(variants.Resolve(a, { location = "raid" }))
        rows = a.bars.resourceMarks
        assert(rows[1].value == 25 and rows[1].color[2] == .5 and rows[1].width == 5 and rows[2].width == 7)
        variants.Restore()
        rows = a.bars.resourceMarks
        assert(rows[1].value == 20 and rows[1].color[2] == .3 and rows[1].width == 5 and rows[2].width == 6)
    end
    local function HiddenSource(full, target, mixed)
        local last = #target
        local fields = mixed and { { 2, "value", 25 }, { 3, "width", 7 } }
            or { { last, "value", 35 }, { last, "width", 7 } }
        local a, b = RecordGroup(target, fields)
        assert(variants.Replace(a, { version = 1, entries = { { name = "Hide", conditions = { context = "raid" }, patch = {} } } }))
        assert(variants.BeginRecording("Hide"))
        edit.SelectMark(3)
        edit.RemoveMark(function() return a.bars end)
        assert(variants.SaveRecording())
        variants.Restore()
        if mixed then
            a.bars.resourceMarks[1].width = 5
            assert(sync.Flush())
        end
        assert(variants.Resolve(a, { location = "raid" }) and #a.bars.resourceMarks == 2)
        RemoveFirst(a)
        assert(variants.IsMaterialized(a))
        local rows = assert(variants.BaseSnapshot(a, true)).bars.resourceMarks
        assert(rows[1].value == 20 and rows[2].value == 30 and rows[3] == nil)
        assert(sync.Flush(full))
        variants.Restore()
        rows = a.bars.resourceMarks
        assert(rows[1].value == 20 and rows[2].value == 30 and rows[3] == nil)
        local patch = a.profileVariants.entries[1].patch
        assert(#patch == 1 and patch[1].remove and patch[1].path[3] == 2)
        assert(variants.Resolve(a, { location = "raid" }))
        assert(#a.bars.resourceMarks == 1 and a.bars.resourceMarks[1].value == 20)
        variants.Restore()
        assert(b.bars.resourceMarks[3] == nil)
        if mixed then CheckMember(b, "protected pair", "20,30", "1.value=25,2.width=7", "25,30/7")
        else CheckMember(b, "hidden tail " .. last, "20,30", "2.value=35,2.width=7", "20,35/7") end
    end
    for _, full in ipairs({ false, true }) do
        SourceRemoval(full)
        HiddenSource(full, { 30 })
        HiddenSource(full, { 20, 30 })
        HiddenSource(full, { 10, 20, 30 })
        HiddenSource(full, { 10, 20, 30 }, true)
    end
    -- A duplicate can keep its own slot only if the displaced row can still be placed.
    local function IndexCases(full)
        for _, duplicate in ipairs({ false, true }) do
            local a, b = RecordGroup({ 30, duplicate and 30 or 20, 10 }, { { 1, "width", 7 } }, { 10, 30, 20 })
            local first, extra = b.bars.resourceMarks[1], b.bars.resourceMarks[2]
            edit.SelectMark(3)
            edit.RemoveMark(function() return a.bars end)
            assert(sync.Flush(full))
            local tail = duplicate and not full and ",30" or ""
            assert(b.bars.resourceMarks[2] == first)
            if tail ~= "" then assert(b.bars.resourceMarks[3] == extra) end
            CheckMember(b, "first matched 30", "10,30" .. tail, "2.width=7", "10,30/7" .. tail)
        end
        for _, value in ipairs({ 10, 20 }) do
            local a, b = RecordGroup({ value }, {})
            local added = Marks({ 45 })[1]
            assert(variants.Replace(b, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
                patch = { { path = { "bars", "resourceMarks", 2 }, value = added } } } } }))
            sync.Activate(true)
            a.bars.resourceMarks[3].width = 8
            for pass = 1, 2 do
                assert(sync.Flush(full))
                local patch = b.profileVariants.entries[1].patch
                assert(#patch == 1 and #patch[1].path == 3 and patch[1].path[3] == 4)
                assert(core.ProfileFields.Equal(b.bars.resourceMarks, a.bars.resourceMarks))
                assert(variants.Resolve(b, { location = "raid" }))
                local rows = b.bars.resourceMarks
                assert(rows[1].value == 10 and rows[2].value == 20 and rows[3].width == 8 and rows[4].value == 45)
                variants.Restore()
                assert(core.ProfileFields.Equal(b.bars.resourceMarks, a.bars.resourceMarks))
            end
        end
        for _, mode in ipairs({ "short", "protected", "absent", "empty" }) do
            local protected = mode == "protected"
            local a, b = RecordGroup({ 10, 40 }, protected and { { 2, "value", 45 } } or {}, { 10, 20, 30, 40 })
            if not protected then b.profileVariants = nil end
            if mode == "absent" then b.bars.resourceMarks = nil
            elseif mode == "empty" then b.bars.resourceMarks = {} end
            a.profileVariants = assert(variants.ValidateForProfile(a, { version = 1, entries = { {
                name = "Hide", conditions = { context = "raid" },
                patch = { { path = { "bars", "resourceMarks", 3 }, remove = true } },
            } } }))
            sync.Activate(true)
            for _, width in ipairs({ 8, 6 }) do
                a.bars.resourceMarks[4].width = width
                assert(sync.Flush(full))
                local base = "10,20,40/" .. width
                CheckMember(b, "missing excluded row", base, protected and "3.value=45" or "",
                    protected and "10,20,45/" .. width or base)
                assert(b.bars.resourceMarks[4] == nil and a.profileVariants.entries[1].patch[1].path[3] == 3)
            end
        end
    end
    IndexCases(false)
    IndexCases(true)
    -- Record removal while 30 is last. A later addition leaves the saved exclusion on slot 3.
    do
        local fields = core.ProfileFields
        local original = RecordGroup({}, {}, { 10, 20, 30 })
        assert(variants.Replace(original, { version = 1, entries = { {
            name = "Hide", conditions = { context = "raid" }, patch = {},
        } } }))
        assert(variants.BeginRecording("Hide"))
        edit.SelectMark(3)
        edit.RemoveMark(function() return original.bars end)
        assert(variants.SaveRecording())
        variants.Restore()
        local hide = original.profileVariants
        local patch = hide.entries[1].patch
        assert(#patch == 1 and patch[1].remove and fields.Equal(patch[1].path, { "bars", "resourceMarks", 3 }))
        Add(original.bars.resourceMarks, 40)
        local source = fields.CopySnapshot(original.bars.resourceMarks)
        assert(fields.Equal(source, Marks({ 10, 20, 30, 40 })))

        local function FixedGap(shape, active, firstFull, secondFull)
            local a = { general = {}, bars = { resourceMarks = fields.CopySnapshot(source) },
                profileVariants = fields.CopySnapshot(hide) }
            local b = { general = {}, bars = {} }
            if shape == "empty" then b.bars.resourceMarks = {}
            elseif shape == "occupied" then b.bars.resourceMarks = Marks({ 10, 20, 35, 40 })
            elseif shape ~= "missing" then b.bars.resourceMarks = Marks({ 10 }) end
            if shape == "local" or shape == "extra" then b.bars.resourceMarks[1].width = 7 end
            env.MSUF_GlobalDB = { profiles = { Default = a, B = b }, global = {} }
            env.MSUF_DB, env.MSUF_ActiveProfile = a, "Default"
            local extra = shape == "extra" and Marks({ 45 })[1]
            if extra then
                assert(variants.Replace(b, { version = 1, entries = { {
                    name = "Extra", conditions = { context = "raid" },
                    patch = { { path = { "bars", "resourceMarks", 2 }, value = extra } },
                } } }))
            end
            local before = b.bars.resourceMarks and b.bars.resourceMarks[1]
            local localWidth = before and before.width
            sync.Activate(true)
            local excluded = { { "bars", "resourceMarks", 1, "width" } }
            assert(sync.Replace({ { name = "Marks", members = { Default = true, B = true },
                modules = { resources = true }, exclude = excluded } }))
            if active then assert(variants.Resolve(a, { location = "raid" })) end
            local label = shape .. (active and " raid" or " base") .. (firstFull and " full" or " delta")
                .. (secondFull and " full" or " delta")
            local base = fields.CopySnapshot(source)
            local want = b.bars.resourceMarks and fields.CopySnapshot(b.bars.resourceMarks)
            for pass, full in ipairs({ firstFull, secondFull, false }) do
                local width = pass == 1 and 8 or 6
                if pass < 3 then
                    edit.SelectMark(4)
                    local row = edit.MarkRule(function() return a.bars end)
                    assert(row == a.bars.resourceMarks[4] and row.value == 40 and row.width ~= width, label .. " edit")
                    row.width = width
                end
                base[4].width = width
                -- A blocked edit alone cannot create a prefix. Full can copy the open slots.
                if shape == "occupied" then
                    want[4].width = width
                elseif full and not extra then
                    want = fields.CopySnapshot({ source[1], source[2] })
                    want[1].width = localWidth
                end
                assert(sync.Flush(full))
                local live = fields.CopySnapshot(base)
                if active then live[3] = nil end
                assert(fields.Equal(a.bars.resourceMarks, live) and fields.Equal(a.profileVariants, hide), label .. " source")
                assert(fields.Equal(assert(variants.BaseSnapshot(a, true)).bars.resourceMarks, base), label .. " snapshot")
                assert(fields.Equal(sync.GetGroups()[1].exclude, excluded), label .. " exclusion")
                assert(fields.Equal(b.bars.resourceMarks, want), label .. " wrong rows on pass " .. pass)
                if extra then
                    local saved = b.profileVariants.entries[1].patch
                    assert(#saved == 1 and fields.Equal(saved[1].path, { "bars", "resourceMarks", 2 })
                        and fields.Equal(saved[1].value, extra), label .. " private row")
                end
            end
            variants.Restore()
            assert(fields.Equal(a.bars.resourceMarks, base), label .. " restore source")
            if extra then
                assert(variants.Resolve(b, { location = "raid" }))
                assert(fields.Equal(b.bars.resourceMarks, { want[1], extra }), label .. " private raid")
                variants.Restore()
                assert(fields.Equal(b.bars.resourceMarks, want), label .. " restore member")
            elseif shape ~= "occupied" then
                if shape == "missing" and not firstFull and not secondFull then
                    a.bars.resourceMarks[1].value, a.bars.resourceMarks[4].width = 11, 10
                    base[1].value = 11
                    local first = fields.CopySnapshot(base[1])
                    first.width = nil
                    assert(sync.Flush())
                    assert(fields.Equal(b.bars.resourceMarks, { first }), label .. " last writable edit")
                end
                assert(variants.Replace(a, nil))
                a.bars.resourceMarks[4].width = 9
                local released = fields.CopySnapshot(base)
                released[1].width, released[4].width = localWidth, 9
                assert(sync.Flush(secondFull))
                assert(fields.Equal(b.bars.resourceMarks, released), label .. " released")
            end
        end
        for _, shape in ipairs({ "missing", "empty", "short", "local", "extra", "occupied" }) do
            for _, active in ipairs({ false, true }) do
                for _, full in ipairs({ false, true }) do
                    FixedGap(shape, active, full, false)
                    FixedGap(shape, active, full, true)
                end
            end
        end
        -- An append to a complete prefix uses the raw delta, without the short-list expansion.
        local a, b = RecordGroup({ 10, 20 }, {}, { 10, 20 })
        b.profileVariants = nil
        local prefix = fields.CopySnapshot(b.bars.resourceMarks)
        assert(variants.Replace(a, { version = 1, entries = { {
            name = "Extra", conditions = { context = "raid" },
            patch = { { path = { "bars", "resourceMarks", 3 }, value = Marks({ 35 })[1] } },
        } } }))
        assert(sync.Replace({ { name = "Marks", members = { Default = true, B = true },
            modules = { resources = true }, exclude = { { "bars", "resourceMarks", 1, "width" } } } }))
        Add(a.bars.resourceMarks, 30)
        Add(a.bars.resourceMarks, 40)
        assert(sync.Flush())
        assert(fields.Equal(b.bars.resourceMarks, prefix), "append beyond fixed gap")

        -- A single excluded color channel still leaves two writable leaves.
        local excluded = { { "bars", "resourceMarks", 1, "color", 1 } }
        for key in pairs(prefix[1]) do
            if key ~= "color" then excluded[#excluded + 1] = { "bars", "resourceMarks", 1, key } end
        end
        b.bars.resourceMarks = nil
        assert(sync.Replace({ { name = "Marks", members = { Default = true, B = true },
            modules = { resources = true }, exclude = excluded } }))
        assert(sync.Flush(true))
        assert(fields.Equal(b.bars.resourceMarks, { { color = { [2] = 1, [3] = 1 } }, prefix[2] }), "open color fields")
    end
    -- A protected local difference must not discard matches for the other rows.
    local function Mixed(full, target, fields, remove, base, paths, raid, interim, readd)
        local a, b = RecordGroup(target, fields)
        local rows = a.bars.resourceMarks
        if interim ~= nil then
            rows[1].value = 11
            if interim then assert(sync.Flush()) end
        end
        if remove then
            assert(H.StartHistorySession("menu"))
            Remove(rows, remove, "bars.resourceMarks")
            assert(H.Undo() and H.Redo())
            if readd then Add(rows, 10) end
            H.EndHistorySession("menu")
        end
        local label = (full and "full " or "delta ") .. table.concat(target, ",") .. " remove " .. tostring(remove)
        for pass = 1, 2 do
            assert(sync.Flush(full))
            CheckMember(b, label, base, paths, raid)
        end
    end
    for _, full in ipairs({ false, true }) do
        local three = { { 1, "value", 25 }, { 2, "value", 15 }, { 3, "value", 45 } }
        Mixed(full, { 20, 10, 30 }, three, 1, "20,30", "1.value=25,2.value=45", "25,45")
        Mixed(full, { 20, 10, 40 }, three, 1, "20,40", "1.value=25,2.value=45", "25,45")
        Mixed(full, { 20, 10, 40 }, three, nil, full and "10,20,40" or "20,10,40",
            full and "1.value=15,2.value=25,3.value=45" or "1.value=25,2.value=15,3.value=45", full and "15,25,45" or "25,15,45")
        local middle = { { 2, "value", 35 } }
        Mixed(full, { 15, 30, 30 }, middle, 3, full and "10,30" or "15,30", "2.value=35", full and "10,35" or "15,35")
        Mixed(full, { 10, 30, 30 }, middle, 1, "30,30", "1.value=35", "35,30")
        Mixed(full, { 10, 30, 30 }, middle, 2, full and "10,30" or "10,30,30", "2.value=35", full and "10,35" or "10,35,30")
        Mixed(full, { 10, 30, 30 }, middle, 3, "10,30", "2.value=35", "10,35")
        Mixed(full, { 20, 40, 30 }, { { 1, "value", 25 }, { 2, "value", 15 } }, 1,
            full and "20,30" or "20,30,40", full and "1.value=25" or "1.value=25,3.value=15", full and "25,30" or "25,30,15")
        Mixed(full, { 20, 40, 30 }, { { 1, "value", 25 }, { 2, "value", 45 } }, 1,
            full and "20,30" or "20,30,40", full and "1.value=25" or "1.value=25,3.value=45", full and "25,30" or "25,30,45")
        Mixed(full, { 10, 40, 30, 20 }, { { 2, "value", 45 } }, nil,
            full and "10,40,30" or "10,40,30,20", "2.value=45", full and "10,45,30" or "10,45,30,20")
        local reverse = { { 1, "value", 35 }, { 1, "width", 7 }, { 3, "value", 15 } }
        for _, interim in ipairs({ false, true }) do
            local tail = interim and not full
            Mixed(full, { 30, 20, 10 }, reverse, 1, tail and "20,30,10" or "20,30",
                "2.value=35,2.width=7" .. (tail and ",3.value=15" or ""), tail and "20,35/7,15" or "20,35/7", interim)
            Mixed(full, { 30, 20, 10 }, reverse, 1, tail and "20,30,10,10" or "20,30,10",
                "2.value=35,2.width=7" .. (tail and ",4.value=15" or ""), tail and "20,35/7,10,15" or "20,35/7,10", interim, true)
        end
    end
    -- A field edit must reach the right member row before the next deletion.
    local function FieldEdit(full, target, key, slot, interim, path, raid, history)
        local value = key == "value"
        local fields = slot and { { slot, key, value and 25 or 7 } } or {}
        local a, b = RecordGroup(target, fields)
        if not slot then b.profileVariants = nil end
        local label = (full and "full " or "delta ") .. table.concat(target, ",") .. " " .. key
        local rows = a.bars.resourceMarks
        rows[value and 2 or 1].value = value and 22 or 15
        assert(sync.Flush())
        CheckMember(b, label, interim, path, raid)
        if history then
            assert(H.StartHistorySession("menu"))
            Remove(rows, 1, "bars.resourceMarks")
            assert(H.Undo() and sync.Flush(full))
            CheckMember(b, label, interim, path, raid)
            assert(H.Redo())
        else
            edit.SelectMark(1)
            edit.RemoveMark(function() return a.bars end)
        end
        local kept = slot and (value or target[slot] == 20)
        local base = value and not slot and "22,30" or "20,30"
        local saved = kept and (value and "1.value=25" or "1.width=7") or ""
        local active = kept and (value and "25,30" or "20/7,30") or base
        for pass = 1, 2 do
            assert(sync.Flush(full))
            CheckMember(b, label, base, saved, active)
        end
        if history then
            assert(H.Undo() and sync.Flush(full))
            CheckMember(b, label, interim, path, raid)
            assert(H.Redo() and sync.Flush(full))
            CheckMember(b, label, base, saved, active)
            H.EndHistorySession("menu")
        end
        if value and slot then
            rows[1].value, rows[2].value = 23, 31
            assert(sync.Flush())
            CheckMember(b, label, "20,31", "1.value=25", "25,31")
        end
    end
    for _, full in ipairs({ false, true }) do
        for _, history in ipairs({ false, true }) do
            FieldEdit(full, { 20, 10, 30 }, "value", 1, "10,20,30", "2.value=25", "10,25,30", history)
            FieldEdit(full, { 20, 30 }, "width", 1, "15,20,30", "2.width=7", "15,20/7,30", history)
        end
        FieldEdit(full, { 10, 30 }, "width", 1, "15,20,30", "1.width=7", "15/7,20,30")
        FieldEdit(full, { 20, 10, 30 }, "width", 1, "15,20,30", "2.width=7", "15,20/7,30")
        FieldEdit(full, { 30, 20, 10 }, "width", 2, "15,20,30", "2.width=7", "15,20/7,30")
        FieldEdit(full, { 20, 10, 30 }, "value", nil, "10,22,30", "", "10,22,30")
        FieldEdit(full, { 10, 20 }, "width", nil, "15,20", "", "15,20")
        local a, b = RecordGroup({ 10, 20 }, {})
        a.bars.resourceMarks[3].value = 31
        assert(sync.Flush() and core.ProfileFields.Equal(a.bars.resourceMarks[3], b.bars.resourceMarks[3]))
        CheckMember(b, "missing last", "10,20,31", "", "10,20,31")
        table.remove(a.bars.resourceMarks, 1)
        assert(sync.Flush(full))
        CheckMember(b, "missing last", "20,31", "", "20,31")
        a, b = RecordGroup({ 10, 20, 30 }, { { 1, "value", 15 }, { 3, "value", 35 } })
        for _, change in ipairs({ { 1, 30 }, { 3, 31 }, { 1, 35 } }) do
            a.bars.resourceMarks[change[1]].value = change[2]
            assert(sync.Flush())
            CheckMember(b, "protected", "10,20,30", "1.value=15,3.value=35", "15,20,35")
        end
        table.remove(a.bars.resourceMarks, 1)
        assert(sync.Flush(full))
        CheckMember(b, "protected", full and "20,30" or "20,30,10",
            full and "2.value=35" or "2.value=35,3.value=15", full and "20,35" or "20,35,15")
        a, b = RecordGroup({ 50, 60, 30 }, { { 1, "value", 55 } })
        for _, number in ipairs({ 30, 35 }) do
            a.bars.resourceMarks[1].value = number
            assert(sync.Flush())
            CheckMember(b, "duplicate", "50,60,30", "1.value=55", "55,60,30")
        end
    end
    do
        local a, b = RecordGroup({ 20, 30 }, { { 1, "width", 7 } })
        assert(H.StartHistorySession("menu"))
        assert(H.CaptureHistory("Edit first", "test:edit", function()
            a.bars.resourceMarks[1].value = 15
            return true
        end, "bars.resourceMarks"))
        assert(sync.Flush() and H.Undo() and sync.Flush())
        CheckMember(b, "undo edit", "10,20,30", "2.width=7", "10,20/7,30")
        assert(H.Redo() and sync.Flush())
        CheckMember(b, "redo edit", "15,20,30", "2.width=7", "15,20/7,30")
        H.EndHistorySession("menu")
    end
    -- A protected permutation is still identifiable before the first field write.
    local function OrderedEdit(full, target, source, width, swap, remove, base, paths, raid)
        local fields = {}
        local cycle = target[3] ~= 30
        for i, value in ipairs(target) do
            if cycle or i < 3 then fields[i] = { i, "value", value + 5 } end
        end
        if width then fields[#fields + 1] = { width, "width", 7 } end
        local a, b = RecordGroup(target, fields, source)
        local rows = a.bars.resourceMarks
        if swap then
            rows[remove].value, rows[swap].value = rows[swap].value, rows[remove].value
        elseif not source then
            rows[1].width = 5
        end
        assert(sync.Flush())
        local label = (full and "full " or "delta ") .. table.concat(target, ",") .. " remove " .. remove
        if not source then
            local intermediate = swap and "10,20,30" or "10/5,20,30"
            local saved = "1.value=15,2.value=25" .. (width and ",2.width=7" or "") .. (cycle and ",3.value=35" or "")
            local active = (swap and "15," or "15/5,") .. (width and "25/7," or "25,") .. (cycle and "35" or "30")
            CheckMember(b, label, intermediate, saved, active)
        end
        assert(H.StartHistorySession("menu"))
        Remove(rows, remove, "bars.resourceMarks")
        assert(H.Undo() and sync.Flush() and H.Redo())
        H.EndHistorySession("menu")
        for pass = 1, 2 do
            assert(sync.Flush(full))
            CheckMember(b, label, base, paths, raid)
        end
    end
    for _, full in ipairs({ false, true }) do
        OrderedEdit(full, { 20, 10, 30 }, nil, 1, 2, 1, "20,30", "1.value=25,1.width=7", "25/7,30")
        OrderedEdit(full, { 20, 10, 30 }, { 20, 10, 30 }, 1, nil, 1, "10,30", "1.value=15", "15,30")
        OrderedEdit(full, { 10, 20, 30 }, { 20, 10, 30 }, 2, 2, 1, "10,30", "1.value=15", "15,30")
        OrderedEdit(full, { 20, 10, 30 }, nil, nil, nil, 1, "20,30", "1.value=25", "25,30")
        for _, target in ipairs({ { 20, 30, 10 }, { 30, 10, 20 } }) do
            OrderedEdit(full, target, nil, nil, 2, 1, "20,30", "1.value=25,2.value=35", "25,35")
            OrderedEdit(full, target, nil, nil, 3, 1, "20,30", "1.value=25,2.value=35", "25,35")
            OrderedEdit(full, target, nil, nil, 3, 2, "10,30", "1.value=15,2.value=35", "15,35")
        end
        for _, target in ipairs({ { 10, 20 }, { 10, 20, 30 } }) do
            local a, b = RecordGroup(target, { { 1, "value", 11 }, { 2, "value", 21 } })
            local rows = a.bars.resourceMarks
            for _, editValue in ipairs({ { 1, 15 }, { 2, 10 }, { 1, 20 } }) do
                rows[editValue[1]].value = editValue[2]
                assert(sync.Flush())
                CheckMember(b, "protected edits", table.concat(target, ","), "1.value=11,2.value=21", #target == 2 and "11,21" or "11,21,30")
            end
            assert(H.StartHistorySession("menu"))
            Remove(rows, 3, "bars.resourceMarks")
            assert(H.Undo() and H.Redo())
            for pass = 1, 2 do
                assert(sync.Flush(full))
                CheckMember(b, "first removal", "10,20", "1.value=11,2.value=21", "11,21")
            end
            Remove(rows, 2, "bars.resourceMarks")
            assert(H.Undo() and H.Redo() and sync.Flush(full))
            CheckMember(b, "second removal", "10", "1.value=11", "11")
            rows[1].width = 6
            assert(sync.Flush())
            CheckMember(b, "survivor", "10/6", "1.value=11", "11/6")
            H.EndHistorySession("menu")
        end
        for _, widthOnly in ipairs({ true, false }) do
            local a, b = RecordGroup({ 20, 10, 40 }, { { 1, "value", 25 }, { 2, "value", 15 }, { 3, "value", 45 } })
            local rows = a.bars.resourceMarks
            if widthOnly then rows[1].width = 5 else rows[1].value, rows[2].value = 20, 10 end
            assert(sync.Flush())
            CheckMember(b, "local third", widthOnly and "10/5,20,40" or "10,20,40",
                "1.value=15,2.value=25,3.value=45", widthOnly and "15/5,25,45" or "15,25,45")
            edit.SelectMark(1)
            edit.RemoveMark(function() return a.bars end)
            assert(sync.Flush(full))
            CheckMember(b, "local third survivor", "20,40", "1.value=25,2.value=45", "25,45")
        end
        local a, b = RecordGroup({ 40, 20, 30 }, { { 1, "value", 45 }, { 2, "value", 25 } })
        a.bars.resourceMarks[1].value, a.bars.resourceMarks[2].value = 20, 10
        assert(sync.Flush())
        CheckMember(b, "partial", "40,20,30", "1.value=45,2.value=25", "45,25,30")
        edit.SelectMark(1)
        edit.RemoveMark(function() return a.bars end)
        assert(sync.Flush(full))
        CheckMember(b, "partial deletion", full and "20,30" or "20,30,40",
            full and "1.value=25" or "1.value=25,3.value=45", full and "25,30" or "25,30,45")
    end
    -- A local, unprotected third value must not undo the first two bindings.
    for _, full in ipairs({ false, true }) do
        local active, localEnd = RecordGroup({ 20, 10, 40 }, { { 1, "value", 25 }, { 1, "width", 7 }, { 2, "value", 15 } })
        local matching = core.ProfileFields.CopySnapshot(localEnd)
        matching.bars.resourceMarks[3].value = 30
        env.MSUF_GlobalDB.profiles.C = matching
        assert(sync.Replace({ { name = "Marks", members = { Default = true, B = true, C = true }, modules = { resources = true } } }))
        local marks = active.bars.resourceMarks
        marks[1].value, marks[2].value = 20, 10
        assert(sync.Flush())
        edit.SelectMark(1)
        edit.RemoveMark(function() return active.bars end)
        assert(sync.Flush(full))
        CheckMember(localEnd, "local third survivor", full and "20,30" or "20,40", "1.value=25,1.width=7", full and "25/7,30" or "25/7,40")
        CheckMember(matching, "matching third survivor", "20,30", "1.value=25,1.width=7", "25/7,30")
        for _, reverse in ipairs({ false, true }) do
            local slot = reverse and 1 or 2
            local a, b = RecordGroup(reverse and { 20, 10, 40 } or { 10, 20, 40 },
                { { slot, "value", 25 }, { slot, "width", 7 }, { 3 - slot, "value", 15 } })
            local rows = a.bars.resourceMarks
            rows[1].value, rows[2].value = 20, 10
            assert(sync.Flush())
            local paths = "1.value=15,2.value=25,2.width=7"
            CheckMember(b, "bound", "10,20,40", paths, "15,25/7,40")
            rows[1].width = 5
            assert(sync.Flush())
            CheckMember(b, "bound width", "10/5,20,40", paths, "15/5,25/7,40")
            assert(H.StartHistorySession("menu"))
            for _, index in ipairs({ 3, slot }) do
                Remove(rows, index, "bars.resourceMarks")
                assert(H.Undo() and sync.Flush() and H.Redo() and sync.Flush(full))
            end
            H.EndHistorySession("menu")
            rows[1].width = 6
            assert(sync.Flush())
            local tail = full and "" or ",40"
            CheckMember(b, "bound survivor", (reverse and "20" or "10/6") .. tail,
                reverse and "1.value=25,1.width=7" or "1.value=15", (reverse and "25/7" or "15/6") .. tail)
        end
        local a, b = RecordGroup({ 10, 20, 40 }, { { 3, "width", 7 } })
        a.bars.resourceMarks[1].value = 30
        assert(sync.Flush())
        CheckMember(b, "coincident value", "30,20,40", "3.width=7", "30,20,40/7")
        edit.SelectMark(1)
        edit.RemoveMark(function() return a.bars end)
        assert(sync.Flush(full))
        CheckMember(b, "local width survives", full and "20,30" or "20,40", "2.width=7", full and "20,30/7" or "20,40/7")
    end
    -- Saving an existing link keeps its rows. Newly shared marks still need a first match.
    for _, full in ipairs({ false, true }) do
        for _, mode in ipairs({ "save", "unrelated", "join", "other exclusion", "exclude", "disable" }) do
            local a, b = RecordGroup({ 10, 20, 40 }, { { 1, "value", 15 }, { 2, "value", 25 }, { 2, "width", 7 } })
            local groups = sync.GetGroups()
            local disconnected = mode == "exclude" or mode == "disable"
            if disconnected then
                if mode == "exclude" then groups[1].exclude = { { "bars", "resourceMarks" } }
                else groups[1].modules = { unitframes = true } end
                assert(sync.Replace(groups))
            end
            local rows = a.bars.resourceMarks
            rows[1].value, rows[2].value = 20, 10
            assert(sync.Flush())
            local c
            if mode == "join" then
                c = core.ProfileFields.CopySnapshot(b)
                env.MSUF_GlobalDB.profiles.C = c
                groups[1].members.C = true
            elseif mode == "unrelated" then
                groups[2] = { name = "Other", members = { Default = true }, modules = { unitframes = true } }
            elseif mode == "other exclusion" then
                groups[1].exclude = { { "bars", "resourceExtraWidth" } }
            elseif disconnected then
                groups[1].exclude, groups[1].modules = {}, { resources = true }
            end
            assert(sync.Replace(groups))
            rows[1].width = 5
            assert(sync.Flush())
            local fresh = disconnected and b or c
            if not disconnected then CheckMember(b, mode, "10/5,20,40", "1.value=15,2.value=25,2.width=7", "15/5,25/7,40") end
            if fresh then CheckFreshDelta(a, fresh, mode, "40") end
            if fresh then CheckMember(fresh, mode, "20,10,40", "1.value=25,1.width=7,2.value=15", "25/7,15,40") end
            edit.SelectMark(1)
            edit.RemoveMark(function() return a.bars end)
            assert(sync.Flush(full))
            local tail = full and ",30" or ",40"
            if not disconnected then CheckMember(b, mode, "20" .. tail, "1.value=25,1.width=7", "25/7" .. tail) end
            if fresh then CheckMember(fresh, mode, "10" .. tail, "1.value=15", "15" .. tail) end
        end
        for _, mode in ipairs({ "inactive", "active", "restored" }) do
            local a, b = RecordGroup({ 10, 20, 30 }, { { 3, "width", 7 } })
            assert(variants.Replace(a, { version = 1, entries = { { name = "Hide last", conditions = { context = "raid" }, patch = {} } } }))
            assert(variants.BeginRecording("Hide last"))
            edit.SelectMark(3)
            edit.RemoveMark(function() return a.bars end)
            assert(variants.SaveRecording())
            variants.Restore()
            local patch = a.profileVariants.entries[1].patch
            assert(#patch == 1 and patch[1].remove and #patch[1].path == 3 and patch[1].path[3] == 3)
            a.bars.resourceMarks[1].width = 5
            assert(sync.Flush())
            CheckMember(b, "before overlay", "10/5,20,30", "3.width=7", "10/5,20,30/7")
            local order = sync.CaptureMarkOrder()
            if mode ~= "inactive" then
                assert(variants.Resolve(a, { location = "raid" }) and #a.bars.resourceMarks == 2)
                if mode == "restored" then variants.Restore() end
            end
            assert(sync.Flush(full))
            assert(core.ProfileFields.Equal(order, sync.CaptureMarkOrder()))
            CheckMember(b, mode, "10/5,20,30", "3.width=7", "10/5,20,30/7")
            assert(core.ProfileFields.Equal(order, sync.CaptureMarkOrder()))
        end
    end
    -- At logout an open recording ends even if the add-on provider fails. Linked profiles must not notice.
    for _, failure in ipairs({ "none", "refuse", "raise" }) do
        local fields = core.ProfileFields
        local a, b = RecordGroup({ 10, 20 }, { { 2, "value", 35 } }, { 10, 20 })
        b.bars.resourceMarks[1].width, b.bars.resourceMarks[2].width = 11, 12
        assert(variants.Replace(a, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" }, patch = {} } } }))
        local before = fields.CopySnapshot(b)
        assert(variants.BeginRecording("Raid"))
        a.bars.resourceMarks[1].width = 9
        local restore = fields.RestoreExternal
        fields.RestoreExternal = function()
            if failure == "raise" then error("provider error") end
            return failure == "none", "provider refused"
        end
        local ended = pcall(variants.CancelRecording, false, true)
        fields.RestoreExternal = restore
        assert(ended == (failure ~= "raise") and not variants.IsRecording())
        assert(sync.Flush() and a.bars.resourceMarks[1].width == menu.ControlSchema.MarkDefaults.width)
        assert(fields.Equal(b.bars, before.bars) and fields.Equal(b.profileVariants, before.profileVariants),
            "logout with provider result " .. failure .. " changed the linked profile")
    end
    -- Earlier versions left a gap in the source base when a mark was added after a raid-only row. It never reaches the member.
    do
        local fields = core.ProfileFields
        local function SparsePair(prefix, target, exclude)
            local a, b = RecordGroup(target, {}, prefix)
            b.profileVariants = nil
            if exclude then
                local groups = sync.GetGroups()
                groups[1].exclude = exclude
                assert(sync.Replace(groups))
            end
            assert(variants.Replace(a, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" }, patch = {} } } }))
            assert(variants.BeginRecording("Raid"))
            local gap = #prefix + 1
            Add(a.bars.resourceMarks, gap * 10)
            assert(variants.SaveRecording())
            local patch = a.profileVariants.entries[1].patch
            assert(#patch == 1 and #patch[1].path == 3 and patch[1].path[3] == gap)
            assert(variants.Resolve(a, { location = "raid" }))
            local slot, value = gap + 1, (gap + 1) * 10
            Add(a.bars.resourceMarks, value)
            local base = assert(variants.BaseSnapshot(a, true))
            local rows = base.bars.resourceMarks
            assert(not rows[gap] and rows[slot].value == value)
            return a, b, rows, gap, slot
        end
        local function SparseSource(prefix, changeValue, reverse)
            local a, b, rows, gap, slot = SparsePair(prefix, prefix)
            assert(sync.Flush())
            local expected = Marks(prefix)
            Add(expected, rows[slot].value)
            assert(fields.Equal(b.bars.resourceMarks, expected), "initial transfer through gap " .. gap)
            -- A local difference tests an idle source. Switching back also sends a real reverse delta.
            if reverse then Switch("B") else variants.Restore() end
            local member = (reverse and env.MSUF_DB or b).bars.resourceMarks[gap]
            if changeValue then member.value, expected[gap].value = 45, 45
            else member.width, expected[gap].width = 9, 9 end
            if reverse then
                Switch("Default")
                a = env.MSUF_DB
                b = core.ProfileNormalize.ResolveStoredProfile(env.MSUF_GlobalDB.profiles.B, true)
                local patch = a.profileVariants.entries[1].patch
                assert(#patch == 1 and patch[1].path[3] == slot and patch[1].value.value == gap * 10, "private row after switch")
                assert(fields.Equal(a.bars.resourceMarks, expected), "reverse delta changed the wrong base row")
                assert(fields.Equal(b.bars.resourceMarks, expected), "member edit lost on switch")
            else
                assert(fields.Equal(a.bars.resourceMarks, rows), "initial sparse source")
            end
            local write, writes = fields.Write, 0
            fields.Write = function(db, path, ...)
                if db == b and path[1] == "bars" and path[2] == "resourceMarks" then writes = writes + 1 end
                return write(db, path, ...)
            end
            for pass = 1, 2 do
                local tail = b.bars.resourceMarks[gap]
                assert(sync.Flush())
                assert(fields.Equal(b.bars.resourceMarks, expected) and b.bars.resourceMarks[gap] == tail and writes == 0,
                    "unchanged source rewrote member after gap " .. gap .. " pass " .. pass)
            end
            fields.Write = write
            local order = sync.CaptureMarkOrder()
            if reverse then
                assert(order[gap] and not order[slot], "wrong order after reverse delta")
                assert(variants.Resolve(a, { location = "raid" }))
                local raid = fields.CopySnapshot(expected)
                Add(raid, gap * 10)
                assert(fields.Equal(a.bars.resourceMarks, raid), "private row displaced a base row")
                variants.Restore()
                assert(fields.Equal(a.bars.resourceMarks, expected), "reverse delta restore")
                return
            end
            assert(order[slot] and not order[gap], "history lost row after gap")
            if changeValue then
                assert(variants.BeginRecording("Raid"))
                assert(variants.CancelRecording())
                assert(fields.Equal(sync.CaptureMarkOrder(), order), "cancel lost row identity after gap")
                return
            end
            assert(variants.Resolve(a, { location = "raid" }))
            a.bars.resourceMarks[slot].width, expected[gap].width = 6, 6
            assert(sync.Flush())
            assert(fields.Equal(b.bars.resourceMarks, expected), "width after gap")
            RemoveFirst(a)
            table.remove(expected, 1)
            assert(sync.Flush())
            assert(fields.Equal(b.bars.resourceMarks, expected), "remove before gap")
            variants.Restore()
            assert(a.bars.resourceMarks[slot - 1].width == 6 and not a.bars.resourceMarks[gap - 1])
        end
        for _, prefix in ipairs({ { 10, 20 }, { 10 } }) do
            for _, reverse in ipairs({ false, true }) do
                SparseSource(prefix, false, reverse)
                SparseSource(prefix, true, reverse)
            end
        end

        -- Add fills such a gap and selects the mark it added, so the next edit cannot hit the mark behind it.
        do
            local a = SparsePair({ 10 }, { 10 })
            variants.Restore()
            local function Bars() return a.bars end
            edit.AddMark(Bars)
            edit.MarkRule(Bars).value = 25
            assert(fields.Equal(a.bars.resourceMarks, Marks({ 10, 25, 30 })), "Add selected the mark behind the gap")
        end

        -- A new base mark stands in front of raid-only marks. It shows outside and in the raid and reaches the linked profile.
        local function AddBaseMark(label, setup, place, full, base, raid)
            local a, b = RecordGroup(setup.base, {}, setup.base)
            if #setup.base == 0 then a.bars.resourceMarks, b.bars.resourceMarks = nil, nil end
            sync.Activate(true)
            local function Bars() return a.bars end
            local entries = { { name = "Raid", conditions = { context = "raid" }, patch = setup.patch or {} },
                { name = "Arena", conditions = { context = "arena" }, patch = {} } }
            assert(variants.Replace(a, { version = 1, entries = entries }))
            local bVariants = fields.CopySnapshot(entries)
            for _, entry in ipairs(bVariants) do entry.patch = {} end
            assert(variants.Replace(b, { version = 1, entries = bVariants }))
            if setup.recorded then
                assert(variants.BeginRecording("Raid"))
                for _, value in ipairs(setup.recorded) do
                    edit.AddMark(Bars)
                    edit.MarkRule(Bars).value = value
                end
                assert(variants.SaveRecording())
            end
            if setup.covered then a.bars.resourceMarks[2] = Marks({ setup.covered })[1] end
            variants.Resolve(a, { location = place })
            assert(H.StartHistorySession("menu"))
            local before = assert(variants.BaseSnapshot(a, true))
            assert(H.CaptureHistory("Add mark", "test:marks", function() edit.AddMark(Bars) return true end))
            local added = edit.MarkRule(Bars)
            assert(fields.Equal(added, Marks({ 50 })[1]), label .. " selected another mark")
            assert(H.Undo())
            local undone = assert(variants.BaseSnapshot(a, true))
            assert(fields.Equal(undone.bars, before.bars) and fields.Equal(undone.profileVariants, before.profileVariants), label .. " undo")
            assert(H.Redo())
            H.EndHistorySession("menu")
            assert(sync.Flush(full))
            variants.Restore()
            local function Check(db, location, expected)
                if location then variants.Resolve(db, { location = location }) end
                local got = {}
                for slot, row in ipairs(db.bars.resourceMarks) do got[slot] = tostring(row.value) end
                if location then variants.Restore() end
                got = table.concat(got, ",")
                assert(got == expected, label .. " " .. (db == a and "source " or "member ") .. (location or "outside") .. " " .. got)
            end
            assert(variants.ValidateForProfile(a, a.profileVariants))
            Check(a, nil, base)
            Check(a, "raid", raid)
            Check(b, nil, base)
            Check(b, "raid", base)
            if setup.single then return end
            -- The variant can be recorded again: the row on a slot and its base row are the same mark.
            assert(variants.BeginRecording("Raid") and variants.SaveRecording(), label .. " refused a new recording")
            variants.Restore()
            Check(a, "raid", raid)
        end
        local function Own(slot, value) return { path = { "bars", "resourceMarks", slot }, value = Marks({ value })[1] } end
        for _, full in ipairs({ false, true }) do
            for _, place in ipairs({ "none", "raid" }) do
                local where = (full and "full " or "delta ") .. place
                AddBaseMark("beside " .. where, { base = { 10 }, recorded = { 20 } }, place, full, "10,50", "10,50,20")
                AddBaseMark("beside two " .. where, { base = { 10 }, recorded = { 20, 25 } }, place, full, "10,50", "10,50,20,25")
                AddBaseMark("first mark " .. where, { base = {}, recorded = { 20 } }, place, full, "50", "50,20")
                AddBaseMark("whole list " .. where, { base = {}, patch = { { path = { "bars", "resourceMarks" }, value = Marks({ 20, 25 }) } } },
                    place, full, "50", "50,20,25")
                AddBaseMark("single fields " .. where, { base = { 10 }, single = true, patch = {
                    { path = { "bars", "resourceMarks", 2, "value" }, value = 20 } } }, place, full, "10,50", "10,50,20")
                AddBaseMark("hidden mark " .. where, { base = { 10, 30 }, patch = {
                    { path = { "bars", "resourceMarks", 2 }, remove = true } } }, place, full, "10,50,30", "10,50")
                -- Earlier versions saved a base mark under a raid-only one. The next Add brings it out, too.
                AddBaseMark("covered " .. where, { base = { 10 }, patch = { Own(2, 20) }, covered = 30 }, place, full, "10,30,50", "10,30,50,20")
            end
        end
        -- A covered mark comes out when a variant is recorded. Saving that recording was refused before.
        do
            local a = RecordGroup({ 10 }, {}, { 10, 30 })
            assert(variants.Replace(a, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" }, patch = { Own(2, 20) } } } }))
            assert(variants.Resolve(a, { location = "raid" }) and a.bars.resourceMarks[2].value == 20)
            assert(variants.BeginRecording("Raid"))
            assert(fields.Equal(a.bars.resourceMarks, Marks({ 10, 30, 20 })))
            assert(variants.SaveRecording())
            variants.Restore()
            assert(fields.Equal(a.bars.resourceMarks, Marks({ 10, 30 })) and a.profileVariants.entries[1].patch[1].path[3] == 3)
        end

        -- Link two independent copies before the first transfer. No earlier transfer established a binding.
        local function FreshPair(shape, compactSource)
            local a = SparsePair({ 10 }, { 10 })
            variants.Restore()
            if shape == "dense" then a.bars.resourceMarks[2] = Marks({ 20 })[1] end
            local b = fields.CopySnapshot(a)
            if shape == "array" then
                local rows = b.bars.resourceMarks
                b.bars.resourceMarks = { rows[1], nil, rows[3] }
            elseif shape == "local" then
                b.bars.resourceMarks[3].value = 35
            end
            if compactSource then
                a.bars.resourceMarks = Marks({ 10, 30 })
                a.profileVariants = nil
            end
            local saved = fields.CopySnapshot(b.profileVariants)
            env.MSUF_GlobalDB = { profiles = { Default = a, B = b }, global = {} }
            sync.Activate(true)
            assert(sync.Replace({ { name = "Marks", members = { Default = true, B = true }, modules = { resources = true } } }))
            return a, b, saved
        end
        -- Rejection keeps the stored list and its private slot intact. Only the working copy may move.
        for _, full in ipairs({ false, true }) do
            local a, stored = FreshPair("snapshot")
            stored._msufDefaultsRevision, stored._msufSparseDefaultsV2 = 17.5, "invalid"
            local original = fields.CopySnapshot(stored)
            local working, _, status = core.ProfileNormalize.TranslateProfileToCurrent(stored)
            assert(status == "rejected" and working ~= stored and core.DefaultsSchema.IsQuarantinedProfile(stored))
            a.bars.resourceMarks[1].width = 6
            assert(sync.Flush(full))
            assert(fields.Equal(stored, original), "sync changed quarantined storage")
            local expected = Marks({ 10, 30 })
            expected[1].width = 6
            assert(fields.Equal(working.bars.resourceMarks, expected), "gap in quarantine working copy")
            assert(working.profileVariants.entries[1].patch[1].path[3] == 3)
        end
        -- Delete the only variant before linking. No earlier transfer can have saved a compact order.
        local function LinkAfterDelete(mode)
            local private = mode == "private"
            local full = mode ~= "width" and mode ~= "append"
            local a = { general = {}, bars = { resourceMarks = Marks({ 10 }) } }
            local b = { general = {}, bars = { resourceMarks = Marks(private and { 10 } or { 10, 30 }) } }
            env.MSUF_GlobalDB = { profiles = { Default = a, B = b }, global = {} }
            local function Record(db, name, value)
                env.MSUF_DB, env.MSUF_ActiveProfile = db, name
                sync.Activate()
                assert(variants.Replace(db, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" }, patch = {} } } }))
                assert(variants.BeginRecording("Raid"))
                Add(db.bars.resourceMarks, value)
                assert(variants.SaveRecording())
                variants.Restore()
            end
            if private then Record(b, "B", 45) end
            Record(a, "Default", 20)
            assert(variants.Resolve(a, { location = "raid" }))
            Add(a.bars.resourceMarks, 30)
            assert(variants.Replace(a, { version = 1, entries = {} }))
            if mode == "plain" then assert(variants.Replace(a, nil)) end
            assert(not a.bars.resourceMarks[2] and a.bars.resourceMarks[3].value == 30)
            local tail = b.bars.resourceMarks[2]
            if mode == "append" or mode == "plain" then tail.width = 9 end
            if mode == "plain" then Add(b.bars.resourceMarks, 80) end
            assert(sync.Replace({ { name = "Marks", members = { Default = true, B = true }, modules = { resources = true } } }))
            local expected = Marks({ 10, 30 })
            if mode == "width" then
                edit.SelectMark(1)
                edit.MarkRule(function() return a.bars end).width = 6
                expected[1].width = 6
            elseif mode == "append" then
                -- The source has a hole, so its Lua length cannot select the slot.
                a.bars.resourceMarks[4] = Marks({ 40 })[1]
                expected[2].width = 9
                Add(expected, 40)
            end
            local function CheckMemberRows(label)
                local rows = b.bars.resourceMarks
                assert(fields.Equal(rows, expected) and (private or rows[2] == tail), mode .. label)
                if private then
                    local patch = b.profileVariants.entries[1].patch
                    assert(#patch == 1 and fields.Equal(patch[1].path, { "bars", "resourceMarks", 3 }))
                    assert(variants.Resolve(b, { location = "raid" }))
                    local raid = fields.CopySnapshot(expected)
                    Add(raid, 45)
                    assert(fields.Equal(rows, raid), "private mark displaced a shared row" .. label)
                    variants.Restore()
                    assert(fields.Equal(rows, expected))
                end
            end
            assert(sync.Flush(full))
            CheckMemberRows(" first transfer after deletion")
            a.bars.resourceMarks[3].width, expected[2].width = 7, 7
            assert(sync.Flush())
            CheckMemberRows(" shared width after compaction")
        end
        for _, mode in ipairs({ "width", "append", "private", "emptySchema", "plain" }) do LinkAfterDelete(mode) end
        -- Link a saved sparse source to a dense peer. Delete variant saves the remaining entries, even if empty.
        for _, full in ipairs({ false, true }) do
            local a, b = SparsePair({ 10 }, { 10, 30 })
            variants.Restore()
            sync.Rebase()
            local expected = Marks({ 10, 30 })
            a.bars.resourceMarks[1].width, expected[1].width = 5, 5
            assert(sync.Flush() and fields.Equal(b.bars.resourceMarks, expected))
            local tail = b.bars.resourceMarks[2]
            assert(variants.Replace(a, { version = 1, entries = {} }))
            assert(not a.bars.resourceMarks[2] and a.bars.resourceMarks[3].value == 30)
            edit.SelectMark(1)
            edit.MarkRule(function() return a.bars end).width = 6
            expected[1].width = 6
            assert(sync.Flush(full))
            assert(fields.Equal(b.bars.resourceMarks, expected) and b.bars.resourceMarks[2] == tail,
                "deleting the source variant reopened the member gap")
            -- A new value override can leave a real base width in the former gap.
            assert(variants.Replace(a, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
                patch = { { path = { "bars", "resourceMarks", 2, "value" }, value = 25 } } } } }))
            assert(variants.Resolve(a, { location = "raid" }))
            a.bars.resourceMarks[2].width = 7
            table.insert(expected, 2, { width = 7 })
            assert(sync.Flush() and fields.Equal(b.bars.resourceMarks, expected), "lost base width in former gap")
            variants.Restore()
        end
        local function FirstCopy(shape, mode)
            local compactSource = mode == "compact"
            local a, b, saved = FreshPair(shape, compactSource)
            if mode == "extra" then b.bars.resourceMarks[4] = Marks({ 40 })[1] end
            local source = fields.CopySnapshot(a.bars.resourceMarks)
            local base, raid = Marks({ 10, 30 }), Marks({ 10, 30, 20 })
            if mode == "privateField" then
                local field = saved.entries[1].patch[1]
                field.path[4], field.value = "value", 20
                assert(variants.Replace(b, saved))
                raid[3] = { value = 20 }
            end
            saved.entries[1].patch[1].path[3] = 3
            local label = shape .. " " .. mode
            local function Check(pass)
                assert(fields.Equal(a.bars.resourceMarks, source), label .. " source " .. pass)
                assert(fields.Equal(b.bars.resourceMarks, base) and fields.Equal(b.profileVariants, saved), label .. " copy " .. pass)
                assert(variants.Resolve(b, { location = "raid" }))
                assert(fields.Equal(b.bars.resourceMarks, raid), label .. " raid " .. pass)
                variants.Restore()
                assert(fields.Equal(b.bars.resourceMarks, base) and fields.Equal(b.profileVariants, saved), label .. " restore " .. pass)
            end
            local original = fields.CopySnapshot(b.bars.resourceMarks)
            assert(sync.Flush())
            assert(fields.Equal(b.bars.resourceMarks, original) and b.profileVariants.entries[1].patch[1].path[3] == 2, label .. " empty delta")
            local delta = mode == "field" or mode == "privateField"
            if delta then
                a.bars.resourceMarks[1].width, source[1].width, base[1].width, raid[1].width = 5, 5, 5, 5
            end
            for pass = 1, 2 do
                assert(sync.Flush(not delta))
                Check(pass)
            end
            local slot = compactSource and 2 or 3
            a.bars.resourceMarks[slot].width, source[slot].width, base[2].width, raid[2].width = 6, 6, 6, 6
            assert(sync.Flush())
            Check("bound delta")
            local groups = sync.GetGroups()
            assert(sync.Replace({}) and sync.Replace(groups) and sync.Flush(true))
            Check("relinked")
        end
        for _, shape in ipairs({ "array", "snapshot" }) do
            for _, mode in ipairs({ "full", "extra", "compact", "field", "privateField" }) do FirstCopy(shape, mode) end
        end
        local function FirstRemoval(shape, full)
            local a, b, saved = FreshPair(shape)
            assert(variants.Resolve(a, { location = "raid" }))
            assert(fields.Equal(a.bars.resourceMarks, Marks({ 10, 20, 30 })))
            edit.SelectMark(3)
            edit.RemoveMark(function() return a.bars end)
            local expected = Marks(shape == "dense" and { 10, 20 } or { 10 })
            assert(fields.Equal(assert(variants.BaseSnapshot(a, true)).bars.resourceMarks, expected))
            local raid = Marks({ 10, 20 })
            if shape == "local" then
                Add(expected, 35)
                raid = Marks({ 10, 35, 20 })
                saved.entries[1].patch[1].path[3] = 3
            end
            for pass = 1, 2 do
                assert(sync.Flush(pass == 1 and full))
                assert(fields.Equal(b.bars.resourceMarks, expected), shape .. " first removal " .. pass)
                assert(fields.Equal(b.profileVariants, saved), shape .. " private row " .. pass)
            end
            assert(variants.Resolve(b, { location = "raid" }))
            assert(fields.Equal(b.bars.resourceMarks, raid), shape .. " raid")
            variants.Restore()
            assert(fields.Equal(b.bars.resourceMarks, expected) and fields.Equal(b.profileVariants, saved), shape .. " restore")
        end
        FirstRemoval("dense", false)
        FirstRemoval("snapshot", false)
        FirstRemoval("array", false)
        FirstRemoval("snapshot", true)
        FirstRemoval("local", false)

        -- With pinned positions the open edit before the gap can still complete a short member.
        local a, b = SparsePair({ 10, 20 }, { 10 }, { { "bars", "resourceMarks", 1, "width" } })
        assert(sync.Flush())
        assert(fields.Equal(b.bars.resourceMarks, Marks({ 10 })), "blocked append filled a pinned prefix")
        b.bars.resourceMarks[1].width = 9
        local live = a.bars.resourceMarks
        live[1].width, live[2].width = 7, 6
        Add(live, 50)
        local expected = Marks({ 10, 20 })
        expected[1].width, expected[2].width = 9, 6
        assert(sync.Flush())
        assert(fields.Equal(b.bars.resourceMarks, expected), "short member before pinned gap")
        assert(sync.Flush(true))
        assert(fields.Equal(b.bars.resourceMarks, expected), "full copy crossed pinned gap")
        local groups = sync.GetGroups()
        groups[1].exclude = {}
        assert(sync.Replace(groups))
        assert(sync.Flush(true))
        assert(fields.Equal(b.bars.resourceMarks, { live[1], live[2], live[4], live[5] }), "released sparse source")
        variants.Restore()
    end
    -- Only the base snapshot decides whether a row created by a variant belongs in history.
    do
        local fields = core.ProfileFields
        local function RaidValue(a, slot)
            a.profileVariants = assert(variants.ValidateForProfile(a, { version = 1, entries = { {
                name = "Raid", conditions = { context = "raid" },
                patch = { { path = { "bars", "resourceMarks", slot, "value" }, value = 25 } },
            } } }))
            sync.Activate(true)
        end
        -- Adding after a field-only raid row leaves the same base gap as a whole override.
        local function FieldGap(mode, full)
            local inactive = mode == "inactive"
            local prefix = inactive and { 10, 20 } or { 10 }
            local protected = mode == "protected"
            local a, b = RecordGroup(prefix, {}, protected and { 10, 20 } or prefix)
            local extra = Marks({ 45 })[1]
            assert(variants.Replace(b, { version = 1, entries = { { name = "Private", conditions = { context = "raid" },
                patch = { { path = { "bars", "resourceMarks", #prefix + 1 }, value = extra } } } } }))
            if protected then
                -- Record before linking. Otherwise BeginRecording flushes the open width into B.
                local groups = sync.GetGroups()
                assert(sync.Replace({}))
                local function Bars() return a.bars end
                assert(variants.Replace(a, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" }, patch = {} } } }))
                assert(variants.BeginRecording("Raid"))
                edit.SelectMark(2)
                edit.MarkRule(Bars).value = 25
                assert(variants.SaveRecording())
                variants.Restore()
                a.bars.resourceMarks = nil -- Class Resources page reset retains the recorded value.
                edit.AddMark(Bars)
                edit.MarkRule(Bars).value = 10
                assert(variants.Resolve(a, { location = "raid" }))
                edit.SelectMark(2)
                edit.MarkRule(Bars).width = 5
                assert(variants.BeginRecording("Raid"))
                edit.SelectMark(2)
                edit.MarkRule(Bars).width = 8
                assert(variants.SaveRecording())
                variants.Restore()
                assert(sync.Replace(groups) and fields.Equal(b.bars.resourceMarks, Marks({ 10 })))
            elseif mode == "whole" then
                assert(variants.Replace(a, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
                    patch = { { path = { "bars", "resourceMarks", 2 }, value = Marks({ 25 })[1] } } } } }))
                sync.Activate(true)
            else RaidValue(a, 2) end
            if not inactive then
                assert(variants.Resolve(a, { location = "raid" }) and a.bars.resourceMarks[2].value == 25)
            end
            if mode == "width" then a.bars.resourceMarks[2].width = 5 end
            Add(a.bars.resourceMarks, 30)
            local base = assert(variants.BaseSnapshot(a, true)).bars.resourceMarks
            local want = Marks(prefix)
            if mode == "width" then want[2] = { width = 5 } end
            if protected then assert(a.bars.resourceMarks[2].width == 8) end
            assert(fields.Equal(base[2], protected and { width = 5 } or want[2]) and base[3].value == 30)
            Add(want, 30)
            local label = mode .. (full and " full" or " delta")
            for pass = 1, 2 do
                if pass == 2 then a.bars.resourceMarks[3].width, want[#want].width = 6, 6 end
                assert(sync.Flush(full))
                assert(fields.Equal(b.bars.resourceMarks, want), label .. " base " .. pass)
                local patch = b.profileVariants.entries[1].patch
                assert(#patch == 1 and fields.Equal(patch[1].path, { "bars", "resourceMarks", #want + 1 })
                    and fields.Equal(patch[1].value, extra), label .. " private row")
                assert(variants.Resolve(b, { location = "raid" }))
                local visible = {}
                for i, row in ipairs(b.bars.resourceMarks) do visible[i] = row end
                local raid = fields.CopySnapshot(want)
                raid[#raid + 1] = extra
                assert(fields.Equal(visible, raid), label .. " raid " .. pass)
                variants.Restore()
                assert(fields.Equal(b.bars.resourceMarks, want), label .. " restore")
            end
        end
        for _, full in ipairs({ false, true }) do
            for _, mode in ipairs({ "field", "whole", "width", "protected", "inactive" }) do FieldGap(mode, full) end
        end
        -- Both lists start empty. Copy directly after deleting the source variant, before any delta.
        local function FirstPrivateCopy()
            local a = { general = {}, bars = { resourceMarks = {} } }
            local b = { general = {}, bars = { resourceMarks = {} } }
            env.MSUF_GlobalDB = { profiles = { Default = a, B = b }, global = {} }
            local function Record(db, name, value)
                env.MSUF_DB, env.MSUF_ActiveProfile = db, name
                sync.Activate()
                if db == a then
                    assert(sync.Replace({ { name = "Marks", members = { Default = true, B = true }, modules = { resources = true } } }))
                end
                assert(variants.Replace(db, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" }, patch = {} } } }))
                assert(variants.BeginRecording("Raid"))
                Add(db.bars.resourceMarks, value)
                assert(variants.SaveRecording())
                variants.Restore()
            end
            Record(b, "B", 45)
            Record(a, "Default", 10)
            assert(variants.Resolve(a, { location = "raid" }))
            Add(a.bars.resourceMarks, 20)
            assert(variants.Replace(a, { version = 1, entries = {} }))
            assert(not a.bars.resourceMarks[1] and a.bars.resourceMarks[2].value == 20)
            assert(sync.Flush(true))
            assert(fields.Equal(b.bars.resourceMarks, Marks({ 20 })), "first full copy hid the shared mark")
            assert(variants.Resolve(b, { location = "raid" }))
            assert(fields.Equal(b.bars.resourceMarks, Marks({ 20, 45 })), "first full copy lost the private mark")
            variants.Restore()
            assert(fields.Equal(b.bars.resourceMarks, Marks({ 20 })))
        end
        -- A saved private width on a free slot must follow a real row only if that row is written.
        local function PrivateWidthGap(dense)
            local a = { general = {}, bars = { resourceMarks = Marks({ 10, 20, 30 }) } }
            if not dense then a.bars.resourceMarks[2] = { width = 7 } end
            local b = { general = {}, bars = { resourceMarks = Marks({ 30 }) } }
            local tail = b.bars.resourceMarks[1]
            env.MSUF_GlobalDB = { profiles = { Default = a, B = b }, global = {} }
            env.MSUF_DB, env.MSUF_ActiveProfile = a, "Default"
            b.profileVariants = assert(variants.ValidateForProfile(b, { version = 1, entries = { {
                name = "Raid", conditions = { context = "raid" },
                patch = { { path = { "bars", "resourceMarks", 2, "width" }, value = 8 } },
            } } }))
            sync.Activate()
            assert(sync.Replace({ { name = "Marks", members = { Default = true, B = true }, modules = { resources = true } } }))
            a.bars.resourceMarks[1].width = 6
            -- The dense control also shares the middle row's value in this delta.
            if dense then a.bars.resourceMarks[2].value = 21 end
            assert(sync.Flush())
            local expected = Marks(dense and { 10, 21, 30 } or { 10, 30 })
            expected[1].width = 6
            assert(fields.Equal(b.bars.resourceMarks, expected) and b.bars.resourceMarks[#expected] == tail,
                "private width hid the existing 30")
            local slot = dense and 2 or 3
            assert(b.profileVariants.entries[1].patch[1].path[3] == slot, "wrong private width slot")
            assert(variants.Resolve(b, { location = "raid" }))
            local raid = fields.CopySnapshot(expected)
            if dense then raid[2].width = 8 else raid[3] = { width = 8 } end
            assert(fields.Equal(b.bars.resourceMarks, raid), "private width attached to the wrong mark")
            variants.Restore()
            assert(fields.Equal(b.bars.resourceMarks, expected))
        end
        FirstPrivateCopy()
        PrivateWidthGap(false)
        PrivateWidthGap(true)
        -- The only override in this saved profile protects the entire middle row with one width field.
        local function CoveredWidth(remove, full)
            local a = { general = {}, bars = { resourceMarks = Marks({ 10, 30 }) } }
            table.insert(a.bars.resourceMarks, 2, { width = 5 })
            local b = { general = {}, bars = { resourceMarks = Marks({ 10, 30 }) } }
            env.MSUF_GlobalDB = { profiles = { Default = a, B = b }, global = {} }
            env.MSUF_DB, env.MSUF_ActiveProfile = a, "Default"
            sync.Activate()
            local field = { path = { "bars", "resourceMarks", 2, "width" } }
            if remove then field.remove = true else field.value = 8 end
            assert(variants.Replace(a, { version = 1, entries = { {
                name = "Raid", conditions = { context = "raid" }, patch = { field },
            } } }))
            variants.Restore()
            assert(sync.Replace({ { name = "Marks", members = { Default = true, B = true }, modules = { resources = true } } }))
            local expected, tail = Marks({ 10, 30 }), b.bars.resourceMarks[2]
            local label = (remove and "width reset" or "width override") .. (full and " full" or " delta")
            a.bars.resourceMarks[1].width, expected[1].width = 6, 6
            assert(sync.Flush(full))
            assert(fields.Equal(b.bars.resourceMarks, expected) and b.bars.resourceMarks[2] == tail, label .. " first edit")
            a.bars.resourceMarks[3].width, expected[2].width = 7, 7
            assert(sync.Flush())
            assert(fields.Equal(b.bars.resourceMarks, expected) and b.bars.resourceMarks[2] == tail, label .. " bound edit")
        end
        for _, full in ipairs({ false, true }) do
            CoveredWidth(true, full)
            CoveredWidth(false, full)
        end
        -- Return only the third raid row to base before linking. The second gap has no saved owner.
        local function InterruptedGap(legacy, full)
            local a = { general = {}, bars = { resourceMarks = Marks({ 10 }) } }
            local b = { general = {}, bars = { resourceMarks = Marks({ 10, 40 }) } }
            env.MSUF_GlobalDB = { profiles = { Default = a, B = b }, global = {} }
            local function Begin(db, name)
                env.MSUF_DB, env.MSUF_ActiveProfile = db, name
                sync.Activate()
                assert(variants.Replace(db, { version = 1, entries = { { name = "Raid", conditions = { context = "raid" }, patch = {} } } }))
                assert(variants.BeginRecording("Raid"))
            end
            Begin(b, "B")
            b.bars.resourceMarks[2].value = 45
            Add(b.bars.resourceMarks, 50)
            assert(variants.SaveRecording())
            variants.Restore()
            local saved = fields.CopySnapshot(b.profileVariants)
            Begin(a, "Default")
            Add(a.bars.resourceMarks, 20)
            Add(a.bars.resourceMarks, 30)
            assert(variants.SaveRecording())
            assert(variants.Resolve(a, { location = "raid" }))
            Add(a.bars.resourceMarks, 40)
            variants.BaseJournal(a)
            local schema = assert(variants.Validate(a.profileVariants))
            local patch = schema.entries[1].patch
            assert(#patch == 2 and fields.Equal(table.remove(patch, 2).path, { "bars", "resourceMarks", 3 }))
            assert(variants.Replace(a, schema))
            variants.Restore()
            assert(not a.bars.resourceMarks[2] and not a.bars.resourceMarks[3] and a.bars.resourceMarks[4].value == 40)
            if legacy then
                -- Older profiles can retain a base width under a recorded removal.
                a.bars.resourceMarks[3] = { width = 5 }
                patch[2] = { path = { "bars", "resourceMarks", 3, "width" }, remove = true }
                assert(variants.Replace(a, schema))
            end
            assert(sync.Replace({ { name = "Marks", members = { Default = true, B = true }, modules = { resources = true } } }))
            local base, raid = Marks({ 10, 40 }), Marks({ 10, 45, 50 })
            if not full then a.bars.resourceMarks[4].width, base[2].width, raid[2].width = 6, 6, 6 end
            for pass = 1, 2 do
                local label = (legacy and "removed width" or "released row") .. (full and " full " or " delta ") .. pass
                assert(sync.Flush(full and pass == 1))
                assert(variants.ValidateForProfile(b, b.profileVariants))
                assert(fields.Equal(b.profileVariants, saved) and fields.Equal(b.bars.resourceMarks, base), label)
                assert(variants.Resolve(b, { location = "raid" }))
                assert(fields.Equal(b.bars.resourceMarks, raid), label .. " private suffix")
                variants.Restore()
                assert(fields.Equal(b.bars.resourceMarks, base) and fields.Equal(b.profileVariants, saved), label .. " restore")
            end
        end
        for _, full in ipairs({ false, true }) do
            InterruptedGap(false, full)
            InterruptedGap(true, full)
        end
        local function OverlayHistory(shape)
            local a = RecordGroup({}, {}, shape == "prefix" and { 10, 20 } or {})
            H.EnsureDB()
            H.ClearHistory()
            if shape == "missing" then a.bars.resourceMarks = nil end
            -- The first general Undo also compiles the player aura preset. Settle its lazy
            -- style migration before the session so the empty drag measures only the overlay.
            local a3 = core.MSUF_Auras3
            if a3 and a3.Runtime and a3.Runtime.CustomConfig then
                local index = a3.PRESET_CUSTOM_CONTAINER_INDEX
                local item = a.auras3.customContainers.perUnit.player.items[index]
                a3.Runtime.CustomConfig.ResolveSpecialCustomStyle(a.auras3, "player", index, item)
            end
            local slot = shape == "prefix" and 3 or 1
            a.bars.resourceExtraWidth = 151
            RaidValue(a, slot)
            assert(H.StartHistorySession("menu"))
            assert(H.CaptureHistory("Width", "test:width", function()
                a.bars.resourceExtraWidth = 177
                return true
            end))
            assert(H.Undo())
            a = env.MSUF_DB
            local base = fields.CopySnapshot(a.bars.resourceMarks)
            local order = sync.CaptureMarkOrder()
            local before = H.GetHistoryState()
            assert(before.undoCount == 0 and before.redoCount == 1 and a.bars.resourceExtraWidth == 151)
            for pass = 1, 2 do
                local label = shape .. " resolve " .. pass
                assert(variants.Resolve(a, { location = "raid" }))
                assert(a.bars.resourceMarks[slot].value == 25, label)
                assert(H.BeginHistoryTransaction("Drag", "edit_mode:marks"))
                local pushed = H.CommitHistoryTransaction()
                local state = H.GetHistoryState()
                assert(not pushed and state.undoCount == 0 and state.redoCount == 1, label .. " changed history")
                local snapshot = assert(variants.BaseSnapshot(a, true))
                assert(fields.Equal(snapshot.bars.resourceMarks, base), label .. " base")
                assert(fields.Equal(sync.CaptureMarkOrder(snapshot), order), label .. " order")
            end
            variants.Restore()
            assert(fields.Equal(a.bars.resourceMarks, base) and fields.Equal(sync.CaptureMarkOrder(), order))
            assert(H.Redo() and env.MSUF_DB.bars.resourceExtraWidth == 177, shape .. " redo")
            H.EndHistorySession("menu")
        end
        for _, shape in ipairs({ "prefix", "empty", "missing" }) do OverlayHistory(shape) end

        -- A real width added while the raid value is visible makes the third row part of the base.
        for _, protected in ipairs({ false, true }) do
            local a, b = RecordGroup({ 10, 20 }, {}, { 10, 20 })
            b.profileVariants = nil
            RaidValue(a, 3)
            assert(variants.Resolve(a, { location = "raid" }))
            a.bars.resourceMarks[3].width = 5
            assert(sync.Flush())
            local row = b.bars.resourceMarks[3]
            assert(row and row.width == 5 and row.value == nil)
            row.color = { .25, .5, .75 }
            if protected then
                assert(variants.Replace(b, { version = 1, entries = { { name = "Local", conditions = { context = "raid" },
                    patch = { { path = { "bars", "resourceMarks", 3, "width" }, value = 8 } } } } }))
            end
            local expected = fields.CopySnapshot(b.bars.resourceMarks)
            local saved = b.profileVariants and fields.CopySnapshot(b.profileVariants)
            local order = sync.CaptureMarkOrder(assert(variants.BaseSnapshot(a, true)))
            assert(order and order[3])
            for pass = 1, 2 do
                assert(sync.Flush())
                assert(fields.Equal(b.bars.resourceMarks, expected), "lost local color " .. pass)
                assert(fields.Equal(b.profileVariants, saved), "lost local variant " .. pass)
                assert(fields.Equal(sync.CaptureMarkOrder(assert(variants.BaseSnapshot(a, true))), order))
            end
            variants.Restore()
            assert(a.bars.resourceMarks[3].width == 5 and a.bars.resourceMarks[3].value == nil)
        end
    end
    -- A protected permutation can be distinguished before the original baseline is replaced.
    for _, full in ipairs({ false, true }) do
        for _, split in ipairs({ false, true }) do
            local a, b = RecordGroup({ 20, 10, 30 }, { { 1, "value", 25 }, { 2, "value", 15 } })
            a.bars.resourceMarks[1].value = 15
            if split then assert(sync.Flush()) end
            a.bars.resourceMarks[2].value = 22
            assert(sync.Flush())
            CheckMember(b, "two protected values", "10,20,30", "1.value=15,2.value=25", "15,25,30")
            if split then
                a.bars.resourceMarks[3].value = 31
                assert(sync.Flush())
            end
            table.remove(a.bars.resourceMarks, 1)
            assert(sync.Flush(full))
            local last = split and "31" or "30"
            CheckMember(b, "two protected edits", "20," .. last .. (full and "" or ",10"),
                full and "1.value=25" or "1.value=25,3.value=15", "25," .. last .. (full and "" or ",15"))
        end
        local a, b = RecordGroup({ 10, 20, 30 }, { { 1, "value", 15 }, { 3, "value", 35 }, { 3, "width", 7 } })
        a.bars.resourceMarks[1].value, a.bars.resourceMarks[3].value = 30, 10
        assert(sync.Flush())
        assert(sync.Flush(true) and sync.Flush(true))
        CheckMember(b, "swap interim", "10,20,30", "1.value=15,3.value=35,3.width=7", "15,20,35/7")
        table.remove(a.bars.resourceMarks, 1)
        assert(sync.Flush(full))
        CheckMember(b, "swap", "20,30", "2.value=35,2.width=7", "20,35/7")
    end
end

-- Removing the last of three identical marks must retire only its own patch.
do
    local function Mark() return { target = "PLAYER", resource = "MANA", mode = "PERCENT", value = 10, color = { 1, 1, 1 } } end
    local first = { bars = { resourceMarks = { Mark(), Mark(), Mark() } } }
    local second = { bars = { resourceMarks = { Mark(), Mark(), Mark() } }, profileVariants = {
        version = 1, entries = { { name = "Raid", patch = {
            { path = { "bars", "resourceMarks", 3, "color", 1 }, value = 0.4 },
        } } },
    } }
    MSUF_GlobalDB = { profiles = { First = first, Second = second }, global = {} }
    MSUF_ActiveProfile, MSUF_DB = "First", first
    assert(S.Replace({ { name = "Identical marks", members = { First = true, Second = true }, modules = { resources = true } } }))
    table.remove(first.bars.resourceMarks, 3)
    assert(S.Flush())
    local patch = second.profileVariants.entries[1].patch
    assert(#patch == 0, "an unidentifiable removed duplicate kept a stale variant path")
    V.Resolve(second, {})
    assert(#second.bars.resourceMarks == 2, "variant resolution recreated a removed duplicate mark")
end

-- A mark the linked profile does not have yet arrives with every base value, also with those a variant edits.
do
    local function Row(value, extra)
        local row = { target = "PLAYER", resource = "MANA", mode = "PERCENT", value = value, width = 2, enabled = false, color = { 1, .5, .25 } }
        for key, item in pairs(extra or {}) do row[key] = item end
        return row
    end
    local function Edit(value, ...) return { path = { "bars", "resourceMarks", 2, ... }, value = value } end
    local edits = {
        { Edit(.1, "color", 2), Edit(.2, "color", 3) },
        { Edit(.1, "color", 1), Edit(.1, "color", 2), Edit(.2, "color", 3) },
        { Edit("ABSOLUTE", "mode"), Edit(50000, "value") },
        { Edit(true, "enabled"), Edit(7, "width") },
    }
    for number, edit in ipairs(edits) do
        for _, owner in ipairs({ "source", "member" }) do
            for _, action in ipairs({ "copy", "edit", "exclude" }) do
                local label = "missing mark " .. number .. " " .. owner .. " " .. action
                local first = { bars = { resourceMarks = { Row(10), Row(40) } } }
                local second = { bars = { resourceMarks = { Row(10) } } }
                local db = owner == "source" and first or second
                db.profileVariants = assert(V.Validate({ version = 1, entries = { { name = "Raid", patch = edit } } }))
                local saved = NS.ProfileFields.CopySnapshot(db.profileVariants)
                MSUF_GlobalDB = { profiles = { First = first, Second = second }, global = {} }
                MSUF_ActiveProfile, MSUF_DB = "First", first
                local key = action == "exclude" and edit[1].path[4]
                assert(S.Replace({ { name = "Marks", members = { First = true, Second = true }, modules = { resources = true },
                    exclude = key and { { "bars", "resourceMarks", 2, key } } or {} } }))
                -- resource stays free of every edit, so the row itself is shared.
                if action == "edit" then first.bars.resourceMarks[2].resource = "RAGE" end
                assert(S.Flush(action ~= "edit"))
                local expected = NS.ProfileFields.CopySnapshot(first.bars.resourceMarks)
                if key then expected[2][key] = nil end
                assert(NS.ProfileFields.Equal(second.bars.resourceMarks, expected), label)
                -- A full copy moves edits of a mark the member never had behind the copied ones.
                if owner == "source" or action == "edit" then
                    assert(NS.ProfileFields.Equal(db.profileVariants, saved), label .. " variant")
                end
                -- From now on the member's own value stays private again.
                first.bars.resourceMarks[2].enabled = nil
                if number == 4 and (owner == "source" or action == "edit") then
                    assert(S.Flush() and second.bars.resourceMarks[2].enabled == expected[2].enabled, label .. " later edit")
                end
            end
        end
    end
end

-- A base mark removed under a variant's own mark takes only itself along, in the edited and in the linked profile.
do
    local function Row(value) return { target = "PLAYER", resource = "MANA", mode = "PERCENT", value = value, color = { 1, 1, 1 } } end
    local function Rows(values)
        local rows = {}
        for slot, value in ipairs(values) do rows[slot] = Row(value) end
        return rows
    end
    local function Own(slot, value) return { path = { "bars", "resourceMarks", slot }, value = Row(value) } end
    local function Edit(slot, value) return { path = { "bars", "resourceMarks", slot, "value" }, value = value } end
    local function Hide(slot) return { path = { "bars", "resourceMarks", slot }, remove = true } end
    local function Profile(base, raid, arena)
        local db = { bars = { resourceMarks = Rows(base) } }
        db.profileVariants = assert(V.ValidateForProfile(db, { version = 1, entries = {
            { name = "Raid", conditions = { context = "raid" }, patch = raid },
            { name = "Arena", conditions = { context = "arena" }, patch = arena or {} } } }))
        return db
    end
    local function Values(rows)
        local values = {}
        for slot, row in ipairs(rows) do values[slot] = tostring(row.value) end
        return table.concat(values, ",")
    end
    -- base, own marks and edits, removed slots, then what stands outside, in the raid and in the arena.
    local cases = {
        { { 10, 30 }, { Own(2, 20) }, nil, 2, "10", "10,20", "10" },
        { { 10, 30 }, { Own(2, 20), Own(3, 25) }, nil, 2, "10", "10,20,25", "10" },
        { { 10, 30, 50 }, { Own(2, 20) }, nil, 2, "10,50", "10,50,20", "10,50" },
        { { 10, 30, 50 }, { Own(2, 20), Own(4, 25) }, nil, 2, "10,50", "10,50,20,25", "10,50" },
        { { 10, 30, 50 }, { Own(2, 20) }, { Edit(3, 55) }, 2, "10,50", "10,50,20", "10,55" },
        { { 10, 30 }, { Own(2, 20) }, { Own(2, 21), Own(3, 22) }, 2, "10", "10,20", "10,21,22" },
        { { 10, 30, 50 }, { Hide(2) }, { Edit(1, 15) }, 2, "10,50", "10,50", "15,50" },
        { { 10 }, { Own(1, 20) }, nil, 1, "", "20", "" },
        -- Several removals reach the linked profile in one flush.
        { { 10, 30, 50 }, { Own(2, 20), Own(3, 25) }, nil, { 3, 2 }, "10", "10,20,25", "10" },
        { { 10, 30, 50, 70 }, { Own(2, 20), Own(3, 21), Own(4, 22), Own(5, 23), Own(6, 24) }, { Own(2, 40), Own(3, 41) },
            { 4, 3, 2, 1 }, "", "20,21,22,23,24", "40,41" },
    }
    for number, case in ipairs(cases) do
        local base, raid, arena = case[1], case[2], case[3]
        local removed = type(case[4]) == "table" and case[4] or { case[4] }
        for _, linked in ipairs({ false, true }) do
            local label = "removed base mark, case " .. number .. (linked and " linked" or "")
            local active, member = Profile(base, raid, arena), Profile(base, raid, arena)
            if linked then active.profileVariants = nil end
            MSUF_GlobalDB = { profiles = { Active = active, Member = member }, global = {} }
            MSUF_ActiveProfile, MSUF_DB = "Active", active
            assert(S.Replace(linked and { { name = "Marks", members = { Active = true, Member = true }, modules = { resources = true } } } or {}))
            for _, slot in ipairs(removed) do V.RemoveResourceMark(active.bars.resourceMarks, slot) end
            assert(S.Flush())
            local db = linked and member or active
            assert(V.ValidateForProfile(db, db.profileVariants), label .. " rejected the variants")
            assert(Values(db.bars.resourceMarks) == case[5], label .. " base " .. Values(db.bars.resourceMarks))
            for index, place in ipairs({ "raid", "arena" }) do
                V.Resolve(db, { location = place })
                local got = Values(db.bars.resourceMarks)
                V.Restore()
                assert(got == case[5 + index], label .. " " .. place .. " " .. got)
            end
        end
    end
end

do
    local function Linked()
        local function Mark(value) return {target="PLAYER",value=value,color={1,1,1}} end
        local function Color() return {r=.1,g=.2,b=.3} end
        return {bars={resourceMarks={Mark(30),Mark(60)}},classColors={MAGE=Color(),ROGUE=Color()},npcColors={enemy=Color()},
            gf_party={spellIndicators={specs={AllSpecs={["1966"]={custom=true,placed={type="icon",x=1}}}}}}}
    end
    local first,second,third=Linked(),Linked(),Linked()
    third.profileVariants={version=1,entries={{name="Own",patch={{path={"npcColors","enemy","g"},value=.9}}}}}
    MSUF_GlobalDB={profiles={First=first,Second=second,Third=third},global={}}
    MSUF_ActiveProfile,MSUF_DB="First",first
    assert(S.Replace({{name="Removed",members={First=true,Second=true,Third=true},
        modules={resources=true,colors=true,groupframes=true},exclude={{"classColors","ROGUE","g"}}}}))
    local members={Second=second,Third=third}
    table.remove(first.bars.resourceMarks)
    assert(S.Flush())
    for name,member in pairs(members) do
        assert(#member.bars.resourceMarks==1 and member.bars.resourceMarks[1].color[3]==1,
            name.." keeps an empty entry for the removed resource mark")
    end
    table.remove(first.bars.resourceMarks)
    first.classColors,first.npcColors,first.gf_party.spellIndicators.specs.AllSpecs["1966"]=nil,nil,nil
    assert(S.Flush())
    for name,member in pairs(members) do
        assert(next(member.bars.resourceMarks)==nil,name.." keeps an empty entry for the last resource mark")
        assert(member.classColors.MAGE==nil,name.." keeps an empty entry for the reset class color")
        assert(member.gf_party.spellIndicators.specs.AllSpecs["1966"]==nil,name.." keeps an empty entry for the removed buff")
        assert(member.classColors.ROGUE.g==.2 and member.classColors.ROGUE.r==nil,name.." lost an excluded color value")
    end
    assert(second.npcColors.enemy==nil and third.npcColors.enemy.g==.2 and third.npcColors.enemy.r==nil,
        "the reset reaction color left an empty entry or took a variant-owned value along")
end

-- Owners: every page key syncs with Class Resources, an overlap with Unit Frames.
for _,key in ipairs(derived) do
    assert(S.Owner({"bars",key})=="resources","bars."..key.." ("..origin[key]..") does not sync with Class Resources")
end
for _,key in ipairs(overlaps) do
    assert(S.Owner({"bars",key})=="unitframes","bars."..key.." is also a Unit Frames page key but syncs with "
        ..tostring(S.Owner({"bars",key})))
end
for key in pairs(unitFrames) do
    assert(S.Owner({"bars",key})=="unitframes","the Unit Frames bar key bars."..key.." left the Unit Frames module")
end
-- A moved frame's coordinates and their screen-height reference form one
-- value. A linked profile must not retain the old reference height.
do
    local first = { player = { offsetX = 0, offsetY = 0, screenPositionMode = "relativeHeight", screenPositionHeight = 1200 } }
    local second = { player = { offsetX = 17, offsetY = 0, screenPositionMode = "relativeHeight", screenPositionHeight = 800 } }
    local third = { player = { offsetX = 23, offsetY = 8, screenPositionMode = "relativeHeight", screenPositionHeight = 600 },
        profileVariants = { version = 1, entries = { { name = "Own place", patch = {
            { path = { "player", "offsetY" }, value = 19 },
        } } } } }
    MSUF_GlobalDB = { profiles = { First = first, Second = second, Third = third }, global = {} }
    MSUF_ActiveProfile, MSUF_DB = "First", first
    assert(S.Replace({ { name = "Frames", members = { First = true, Second = true, Third = true }, modules = { unitframes = true } } }))
    first.player.offsetY = -0.298
    assert(S.Flush())
    assert(math.abs(second.player.offsetY - (-0.298 * 800 / 1200)) < 1e-8
        and second.player.offsetX == 17 and second.player.screenPositionHeight == 800,
        "sync changed the untouched axis or lost the target's screen-height reference")
    assert(third.player.offsetY == 8 and third.player.offsetX == 23 and third.player.screenPositionHeight == 600,
        "sync crossed a variant-owned place value or mixed another member's screen reference")
    assert(S.Flush(true))
    assert(second.player.offsetY == -0.298 and second.player.screenPositionHeight == 1200,
        ("full sync did not copy the complete active screen place: %s/%s"):format(
            tostring(second.player.offsetY), tostring(second.player.screenPositionHeight)))
    assert(third.player.offsetY == 8 and third.player.offsetX == 23 and third.player.screenPositionHeight == 600,
        "full sync changed a variant-owned place instead of leaving it local")
end
-- A variant can own a place coordinate that already equals the source. Its
-- place root must still stay local even though that leaf is absent from Changes.
do
    local first = { player = { offsetX = 0, offsetY = -0.298, screenPositionMode = "relativeHeight", screenPositionHeight = 1200 } }
    local third = { player = { offsetX = 23, offsetY = -0.298, screenPositionMode = "relativeHeight", screenPositionHeight = 600 },
        profileVariants = { version = 1, entries = { { name = "Equal place", patch = {
            { path = { "player", "offsetY" }, value = -0.298 },
        } } } } }
    MSUF_GlobalDB = { profiles = { First = first, Third = third }, global = {} }
    MSUF_ActiveProfile, MSUF_DB = "First", first
    assert(S.Replace({ { name = "Frames", members = { First = true, Third = true }, modules = { unitframes = true } } }))
    assert(S.Flush(true))
    assert(third.player.offsetX == 23 and third.player.offsetY == -0.298 and third.player.screenPositionHeight == 600,
        "full sync changed a variant-owned place whose variant value equalled the source")
end
-- A group can exclude an axis whose stored value already equals the source;
-- the exclusion still retains the target reference for scaling its sibling.
do
    local first = { player = { offsetX = 81, offsetY = 60, screenPositionMode = "relativeHeight", screenPositionHeight = 1200 } }
    local second = { player = { offsetX = 81, offsetY = 4, screenPositionMode = "relativeHeight", screenPositionHeight = 600 } }
    MSUF_GlobalDB = { profiles = { First = first, Second = second }, global = {} }
    MSUF_ActiveProfile, MSUF_DB = "First", first
    assert(S.Replace({
        { name = "Frames", members = { First = true, Second = true }, modules = { unitframes = true },
            exclude = { { "player", "offsetX" } } },
    }))
    assert(S.Flush(true))
    assert(second.player.offsetX == 81 and second.player.offsetY == 30 and second.player.screenPositionHeight == 600,
        "an unchanged excluded X failed to retain the target reference for Y scaling")
end
-- An older stored member must run the same one-time migration as a profile
-- switch before current settings are written into it.
do
    local schema = NS.DefaultsSchema
    local oldCurrent = schema.IsCurrentProfile
    local oldMigrations = NS.ProfileMigrations
    local first = { general = { bossCastbarOffsetY = -2, current = true } }
    local second = { general = { bossCastbarOffsetY = -46, current = false } }
    local third = { general = { bossCastbarOffsetY = -2, _testBossMigration = true, current = false } }
    schema.IsCurrentProfile = function(profile) return profile.general and profile.general.current == true end
    local function Migrate(profile)
        local general = profile.general
        if general._testBossMigration ~= true then
            general.bossCastbarOffsetY = (general.bossCastbarOffsetY or -46) + 44
            general._testBossMigration = true
        end
        general.current = true
        return profile
    end
    NS.ProfileMigrations = { Apply = Migrate, PrepareBinding = Migrate }
    MSUF_GlobalDB = { profiles = { First = first, Second = second, Third = third }, global = {} }
    MSUF_ActiveProfile, MSUF_DB = "First", first
    assert(S.Replace({ { name = "Castbars", members = { First = true, Second = true, Third = true }, modules = { castbars = true } } }))
    first.general.bossCastbarOffsetY = -2
    assert(S.Flush())
    assert(second.general.bossCastbarOffsetY == -2 and second.general._testBossMigration == true,
        "sync wrote into an old profile before its castbar position migration")
    assert(third.general.bossCastbarOffsetY == -2, "sync repeated an already stamped castbar migration")
    schema.IsCurrentProfile, NS.ProfileMigrations = oldCurrent, oldMigrations
end
do
    local schema, migrations = NS.DefaultsSchema, NS.ProfileMigrations
    local oldCurrent, calls = schema.IsCurrentProfile, 0
    local first, second = { player = { width = 10 } }, { player = { width = 20 } }
    schema.IsCurrentProfile = function() return false end
    NS.ProfileMigrations = { PrepareBinding = function(profile) calls = calls + 1 return profile end }
    MSUF_GlobalDB = { profiles = { First = first, Second = second }, global = {} }
    MSUF_ActiveProfile, MSUF_DB = "First", first
    assert(S.Replace({ { name = "Frames", members = { First = true, Second = true }, modules = { unitframes = true } } }))
    first.player.width = 30
    assert(S.Flush() and calls == 0, "an unrelated sync module ran the castbar migration")
    schema.IsCurrentProfile, NS.ProfileMigrations = oldCurrent, migrations
end
do
    local first = { player = { statusIcons = { raidMarker = { offsetY = 0 } } }, bars = { screenPositionMode = "relativeHeight",
        screenPositionHeight = 1200, detachedPowerBarOriginX = 0, detachedPowerBarOriginY = 0,
        detachedPowerBarOffsetX = 5, detachedPowerBarOffsetY = 6, detachedPowerBarAnchorToClassPower = false } }
    local second = { player = { statusIcons = { raidMarker = { offsetY = 0 } } }, bars = { screenPositionMode = "relativeHeight",
        screenPositionHeight = 800, detachedPowerBarOriginX = 30, detachedPowerBarOriginY = 9,
        detachedPowerBarOffsetX = 5, detachedPowerBarOffsetY = 6, detachedPowerBarAnchorToClassPower = false } }
    MSUF_GlobalDB = { profiles = { First = first, Second = second }, global = {} }
    MSUF_ActiveProfile, MSUF_DB = "First", first
    assert(S.Replace({ { name = "Frames", members = { First = true, Second = true }, modules = { unitframes = true, resources = true } } }))
    first.bars.detachedPowerBarOriginX = 99
    first.player.statusIcons.raidMarker.offsetY = 13
    assert(S.Flush())
    assert(math.abs(second.bars.detachedPowerBarOriginX - 66) < 1e-8
        and second.bars.detachedPowerBarOffsetX == 5,
        "sync scaled a detached bar origin incorrectly or changed its unedited offset")
    assert(second.player.statusIcons.raidMarker.offsetY == 13,
        "sync height-scaled a nested status icon offset")
end
do
    local first = { bars = { screenPositionMode = "relativeHeight", screenPositionHeight = 1200,
        detachedPowerBarOriginX = 0, detachedPowerBarAnchorToClassPower = false } }
    local second = { bars = { screenPositionMode = "relativeHeight", screenPositionHeight = 600,
        detachedPowerBarOriginX = 90, detachedPowerBarAnchorToClassPower = false } }
    MSUF_GlobalDB = { profiles = { First = first, Second = second }, global = {} }
    MSUF_ActiveProfile, MSUF_DB = "First", first
    assert(S.Replace({ { name = "Frames", members = { First = true, Second = true }, modules = { unitframes = true, resources = true },
        exclude = { { "bars", "screenPositionHeight" } } } }))
    first.bars.detachedPowerBarOriginX = 300
    assert(S.Flush(true))
    assert(second.bars.detachedPowerBarOriginX == 150 and second.bars.screenPositionHeight == 600,
        "full sync failed to scale a detached origin when its shared reference was excluded")
end
-- "Only show my casts" of a custom group spell counts only together with its marker: sync and profile variants carry
-- both. Every other private key stays behind.
do
    local function Party(on)
        return { gf_party = { spellIndicators = { specs = { AllSpecs = { ["1966"] = {
            custom = true, onlyOwn = on == true, _msufCustomOnlyOwnExplicit = on, _msufSeen = on } } } } } }
    end
    local function Check(what, db)
        local spell = db.gf_party.spellIndicators.specs.AllSpecs["1966"]
        assert(spell.onlyOwn == true and spell._msufCustomOnlyOwnExplicit == true, what .. " lost Only show my casts")
        assert(spell._msufSeen == nil, what .. " carried a private key")
    end
    local h, i = Party(), Party()
    MSUF_GlobalDB = { profiles = { H = h, I = i }, global = {} }
    MSUF_ActiveProfile, MSUF_DB = "H", h
    assert(S.Replace({ { name = "Groups", members = { H = true, I = true }, modules = { groupframes = true } } }))
    h.gf_party = Party(true).gf_party
    assert(S.Flush())
    Check("Profile sync", i)
    local patch = assert(NS.ProfileFields.Diff(Party(), Party(true)))
    assert(#patch == 2, "the change list names " .. #patch .. " fields, expected the switch and its marker")
    local base = Party()
    base.profileVariants = { version = 1, entries = { { name = "Mine", patch = patch } } }
    V.Resolve(base, {})
    Check("A profile variant", base)
    V.Restore()
end
print("profile_sync_smoke: OK ("..#derived.." Class Resources bar keys; also written by a Unit Frames page: "
    ..(#overlaps>0 and table.concat(overlaps,", ") or "none")..")")
