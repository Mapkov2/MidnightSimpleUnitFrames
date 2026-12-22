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
for _,name in ipairs({"ProfileFields","ProfileVariants","ProfileSync"}) do
    assert(loadfile(root.."/MidnightSimpleUnitFrames/State/MSUF_"..name..".lua"))("MSUF",NS)
end
local S,V=NS.ProfileSync,NS.ProfileVariants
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

-- The Suite keeps its settings in its own store. A long text there (mail templates) is a valid setting:
-- it never stops the sync of another module and reaches a member that shares its own module whole.
assert(loadfile(root.."/MidnightSimpleUnitFrames/State/MSUF_ProfileExternal.lua"))("MSUF",NS)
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
