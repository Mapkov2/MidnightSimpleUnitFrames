local _,MSUF=...
local M=MSUF.MSUF2
local FILE="Shell/Menu2/Public/MSUF_Menu2_Profiles_Sync.lua"
local T=M.Theme
local AP=M.AdvancedPage
local VariantPage,Fields,Sync= M.ProfileVariantPage,MSUF.ProfileFields,MSUF.ProfileSync
local selected,selectedField
local labels={unitframes="Unit frames",groupframes="Group frames",castbars="Castbars",colors="Colors",
    auras="Auras",resources="Class resources",gameplay="Gameplay"}
function M.ProfileSyncModuleLabel(id)
    return labels[id] or (Sync.Labels and Sync.Labels[id]) or id
end
local function Entry(groups)
    for _,group in ipairs(groups) do if group.name==selected then return group end end
end
local function GroupValues()
    local out={{value="",text="Choose a sync group"}}
    for _,group in ipairs(Sync.GetGroups() or {}) do out[#out+1]={value=group.name,text=group.name,translate=false} end
    return out
end
-- The exclusion catalog walks every leaf of the profile's base snapshot. It is
-- built on first use and kept while the profile and the menu's data revision
-- (bumped by every recorded menu change) stay the same, so a page rebuild after a
-- variant or sync action reuses it and a new setting still appears.
local catalogCache
local function FieldCatalog()
    local db,profile,revision=M.EnsureDB(),MSUF_ActiveProfile,M._msuf2MenuDataRevision
    local cached=catalogCache
    if cached and cached.db==db and cached.profile==profile and cached.revision==revision then return cached.list end
    local out,path={},{}
    local function Visit(value,depth)
        if depth>12 then return end
        if type(value)=="table" then
            for key,child in pairs(value) do
                if not (type(key)=="string" and key:match("^_")) then
                    path[depth+1]=key
                    Visit(child,depth+1)
                    path[depth+1]=nil
                end
            end
        elseif depth>=2 and Fields.Path(path) and Sync.Owner(path) then
            out[#out+1]={path=Fields.Copy(path),id=Fields.ID(path),label=VariantPage.FieldLabel(path),module=Sync.Owner(path)}
        end
    end
    Visit(MSUF.ProfileVariants.BaseSnapshot(db,true) or {},0)
    table.sort(out,function(a,b) return a.label<b.label end)
    catalogCache={db=db,profile=profile,revision=revision,list=out}
    return out
end
local function Save(ctx,groups) return VariantPage.Result(ctx,Sync.Replace(groups)) end
local function Exclusions(state,section,group,groups,y,width,query)
    local input=VariantPage.Input(section,"Find a setting to exclude","sync.field.search",20,y,width,state.keepDraft)
    -- Only submit a changed list. A refused write must leave the current draft intact.
    local function ChangeExclusion(id,add)
        local old,list,found=group.exclude,{},false
        for _,path in ipairs(old) do
            if not found and Fields.ID(path)==id then
                if add then return end
                found=true
            else
                list[#list+1]=path
            end
        end
        if add then list[#list+1]=Fields.Copy(add)
        elseif not found then return end
        group.exclude=list
        if not Save(state.ctx,groups) then group.exclude=old end
    end
    if query then input:SetText(query) end
    local function Values()
        local normalize=M.Search.Text.FoldSearchCase
        local query=normalize(input:GetText())
        local out={{value="",text="Choose a setting"}}
        for _,field in ipairs(FieldCatalog()) do
            if group.modules[field.module] and (query=="" or normalize(field.label):find(query,1,true)) then
                out[#out+1]={value=field.id,text=field.label}
                if #out>=101 then break end
            end
        end
        return out
    end
    VariantPage.Drop(state,section,"Setting","sync.field.select",Values,function() return selectedField or "" end,
        function(value) selectedField=value end,30+width,y,width)
    y=y-78
    VariantPage.Button(state,section,"Exclude this setting","sync.field.exclude",20,y,function()
        for _,field in ipairs(FieldCatalog()) do
            if field.id==selectedField and group.modules[field.module] then return ChangeExclusion(field.id,field.path) end
        end
    end,width)
    local function Excluded()
        local out={{value="",text="Choose an excluded setting"}}
        for _,path in ipairs(group.exclude) do out[#out+1]={value=Fields.ID(path),text=VariantPage.FieldLabel(path)} end
        return out
    end
    y=y-56
    VariantPage.RemovalRow(state,section,y,width,
        { label="Excluded settings",path="sync.exclusion.select",values=Excluded,hint="Choose an excluded setting" },
        { label="Remove exclusion",path="sync.exclusion.remove" },function(id)
            ChangeExclusion(id)
        end)
end

-- Sync.Flush always reads the saved groups, never the editor's draft.
local function SyncActions(state,section,group,groups,y,width)
    local ctx=state.ctx
    local function MatchesSaved()
        local global=MSUF_GlobalDB.global
        local saved=global and global.profileSyncGroups
        return state.draft==groups and selected==group.name and saved and Fields.Equal(group,Entry(saved))
    end
    local flush=VariantPage.Button(state,section,"Synchronize changes now","sync.flush",20,y,function()
        if MatchesSaved() then return VariantPage.Result(ctx,Sync.Flush()) end
    end,width)
    local copy=VariantPage.Button(state,section,"Copy shared modules now","sync.initialize",30+width,y,function()
        if not MatchesSaved() then return end
        local source=MSUF_ActiveProfile
        VariantPage.Confirm(state,"MSUF2_CONFIRM_COPY_SYNC_MODULES",
            M.Format("Copy the shared modules of \"%s\" to the other profiles in its sync groups?\n\n"
                .."Their settings for these modules are replaced. Excluded settings and variant values are kept.",source),
            M.Tr("Copy"),function()
                if source==MSUF_ActiveProfile and MatchesSaved() and Fields.Equal(groups,(Sync.GetGroups())) then
                    return VariantPage.Result(ctx,Sync.Flush(true))
                end
            end)
    end,width)
    local W=M.Widgets
    W.SetControlDisabledReason(flush,"Save the sync group first.")
    W.SetControlDisabledReason(copy,"Save the sync group first.")
    local function Update()
        local enabled=MatchesSaved()==true
        W.SetControlEnabled(flush,enabled)
        W.SetControlEnabled(copy,enabled)
    end
    Update()
    return Update
end

-- Opening the import review rebuilds the page. Carry this editor only across that rebuild.
local reviewDraft
local function DrawSync(state)
    if not Sync then return end
    local carry=reviewDraft
    reviewDraft=nil
    if carry then
        state.keepDraft,state.draft,state.drawnNames=true,carry.groups,carry.names
    end
    local ctx=state.ctx
    -- A profile that came or went changes the member rows only: unsaved choices for the others stay,
    -- and a renamed profile shows the membership saved for its new name.
    local groups,draft=Sync.GetGroups() or {},state.keepDraft and state.draft or {}
    for i,group in ipairs(groups) do
        if draft[i] then
            for _,name in ipairs(state.drawnNames) do
                if MSUF_GlobalDB.profiles[name] then group.members[name]=draft[i].members[name] end
            end
            group.modules,group.exclude=draft[i].modules,draft[i].exclude
        end
    end
    state.draft,state.drawnNames=groups,state.names
    local group=Entry(groups)
    if not group and groups[1] then
        selected=groups[1].name
        group=groups[1]
    end
    M.ProfileSearch.Selecting("sync",selected)
    local names=state.names
    local rows=math.ceil(#names/2)
    local width=math.max(180,math.floor((state.contentW-50)/2))
    local section=VariantPage.Section(state,"profiles_sync","Profile synchronization",group
        and (950+rows*32+math.max(0,math.ceil(#Sync.Modules/2)-4)*32) or 250,false)
    section._msuf2SyncEditor=state
    state.savedGroups=MSUF_GlobalDB.global and MSUF_GlobalDB.global.profileSyncGroups
    state.profile,state.db=MSUF_ActiveProfile,M.EnsureDB()
    M.ControlSchema.Section(section, "profiles")
    VariantPage.Row(nil, section, { "text", "profilesync.text.2", nil,
        { "Share selected modules between profiles. Changes sync when switching profiles or logging out."
            .. " Local variant settings and excluded fields stay independent.",
        20,-40,state.contentW-40,T.colors.muted } })
    VariantPage.Drop(state,section,"Sync group","sync.group.select",GroupValues,function() return selected or "" end,
        function(value)
            selected=value
            selectedField=nil
            VariantPage.Refresh(ctx)
        end,20,-108,width)
    local input=VariantPage.Input(section,"New sync group name","sync.group.name",30+width,-108,width,state.keepDraft)
    if carry then input:SetText(carry.name) end
    VariantPage.Button(state,section,"Create sync group","sync.group.create",30+width,-178,function()
        local current=Sync.GetGroups() or {}
        local name=tostring(input:GetText() or ""):match("^%s*(.-)%s*$")
        local defaults={unitframes=true}
        for _,saved in ipairs(current) do
            if saved.members[MSUF_ActiveProfile] and saved.modules.unitframes then
                defaults.unitframes=nil
                break
            end
        end
        current[#current+1]={name=name,members={[MSUF_ActiveProfile]=true},modules=defaults,exclude={}}
        local ok,why=Sync.Replace(current)
        if ok then selected,selectedField=name,nil end
        return VariantPage.Result(ctx,ok,why)
    end,width)
    if not group then return end
    local updateActions
    VariantPage.Row(nil, section, { "text", "profilesync.text.4", nil,
        { "Member profiles",20,-234,state.contentW-40,T.colors.text } })
    for i,name in ipairs(names) do
        local toggle=VariantPage.Row(nil, section, { "switch", VariantPage.Meta("profiles_sync","sync.member."..i).controlId, nil, poolKey="sync.member."..i,
            { name,20+((i-1)%2)*(width+10),-266-math.floor((i-1)/2)*32,width,"RIGHT",true },
            bind = AP.NativeInput }) -- a profile name, shown as typed
        VariantPage.BindBool(ctx,toggle,function() return group.members[name]==true end,
            function(value)
                group.members[name]=value and true or nil
                updateActions()
            end,VariantPage.Meta("profiles_sync","sync.member."..i))
    end
    local y=-282-rows*32
    VariantPage.Row(nil, section, { "text", "profilesync.text.6", nil,
        { "Shared modules",20,y,state.contentW-40,T.colors.text } })
    y=y-34
    for i,id in ipairs(Sync.Modules) do
        local toggle=VariantPage.Row(nil, section, { "switch", "profilesync.toggle.7", nil, poolKey="sync.module."..id,
            { M.ProfileSyncModuleLabel(id),20+((i-1)%2)*(width+10),y-math.floor((i-1)/2)*32,width },
            bind = function(toggle)
                VariantPage.BindBool(ctx,toggle,function() return group.modules[id]==true end,
                    function(value)
                        group.modules[id]=value and true or nil
                        updateActions()
                    end,VariantPage.Meta("profiles_sync","sync.module."..id))
            end })
    end
    y=y-20-math.ceil(#Sync.Modules/2)*32
    VariantPage.Button(state,section,"Save sync group","sync.group.save",20,y,function() return Save(ctx,groups) end,width)
    VariantPage.Button(state,section,"Delete sync group","sync.group.delete",30+width,y,function()
        local name=selected
        VariantPage.Confirm(state,"MSUF2_CONFIRM_DELETE_SYNC_GROUP",
            M.Format("Delete sync group \"%s\"?\n\nIts profiles keep their current settings and stop syncing.",name),
            DELETE or M.Tr("Delete"),function()
                local current=Sync.GetGroups() or {}
                if not VariantPage.RemoveFirst(current,function(g) return g.name==name end) then return end
                local ok,why=Sync.Replace(current)
                if ok then selected,selectedField=nil,nil end
                return VariantPage.Result(ctx,ok,why)
            end)
    end,width)
    y=y-44
    updateActions=SyncActions(state,section,group,groups,y,width)
    y=y-42
    VariantPage.Row(nil, section, { "text", "profilesync.text.8", nil,
        { "Copy shared modules now uses the active profile as the starting point for its groups."
            .. " Existing local exclusions and variant values are preserved. Save the group first.",
        20,y,state.contentW-40,T.colors.muted } })
    Exclusions(state,section,group,groups,y-62,width,carry and carry.query)
end
local function ProfileSyncPageBuild(state)
    if not Sync then return end
    VariantPage.Editor(state,DrawSync,function(editor)
        editor.names=MSUF.Require("MSUF_GetAllProfiles",FILE)()
        return table.concat(editor.names,"\n")
    end,"sync")
end
M.ProfileSyncPage={Build=ProfileSyncPageBuild}
function M.ProfileSyncPage.RebuildKeepingDraft()
    local page=M.cache.profiles
    local section=page and page.sections.profiles_sync
    local editor=section and section._msuf2SyncEditor
    if editor and editor.profile==MSUF_ActiveProfile and editor.db==M.EnsureDB()
        and editor.savedGroups==(MSUF_GlobalDB.global and MSUF_GlobalDB.global.profileSyncGroups) then
        local rows=section._msuf2ProfileRows
        local field=rows["sync.field.search"]
        reviewDraft={groups=editor.draft,names=editor.drawnNames,name=rows["sync.group.name"].widget:GetText(),
            query=field and field.used and field.widget:GetText()}
    end
    M.InvalidatePage("profiles")
    M.RebuildPageKeepingScroll("profiles")
    reviewDraft=nil
end

M.ProfileSearch.RegisterSelector("sync",function(name)
    selected=name
    selectedField=nil
    VariantPage.Dirty("sync")
end)
