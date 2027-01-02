local _,MSUF=...
local M=MSUF.MSUF2
local W,T,AP=M.Widgets,M.Theme,M.AdvancedPage
local Fields,Variants=MSUF.ProfileFields,MSUF.ProfileVariants
local FILE="Shell/Menu2/Public/MSUF_Menu2_Profiles_Variants.lua"
local P={}
M.ProfileVariantPage=P
local selected,editorBar
-- Counts replaced profile data, and per draft owner ("sync", "variants") what its editor saved or chose.
local editorRevisions={all=0,sync=0,variants=0}
-- A saved schema that fails validation (a newer import, too many variants, a
-- tightened rule) must never look empty: the page names the error and every write
-- refuses with it, so the next Create or Delete cannot replace the saved variants.
local function Schema(edit)
    local db=M.EnsureDB()
    if edit then Variants.BaseJournal(db) end -- a live edit of an overridden setting reaches its variant before the copy
    local saved=db.profileVariants
    local clean,err=Variants.Validate(saved)
    if clean then return clean end
    if saved==nil then return {version=1,entries={}} end
    return nil,err or "invalid profile variants"
end
P.ReadSchema=Schema
local function Entry(schema,name)
    for _,entry in ipairs(schema.entries) do if entry.name==name then return entry end end
end
function P.Meta(section,path)
    return M.ProfileSearch.Meta(path, AP.ControlMeta("profiles",section,path,"ephemeral"))
end
-- Editor refreshers are replaced as a selection changes; the page and each
-- semantic row survive. Unsaved drafts survive ordinary value refreshes.
-- readStamp(editor,drawn) names what else a drawing shows; a new stamp alone draws again with keepDraft set, false draws nothing.
-- draftOwner names the saved table an unsaved draft belongs to: only its own changes may replace the draft.
function P.Editor(state,draw,readStamp,draftOwner)
    local ctx=setmetatable({refreshers={},_msuf2RefresherFns={},_msuf2RefresherKeys={},draftOwner=draftOwner}, {__index=state.ctx})
    local editor=setmetatable({ctx=ctx}, {__index=state})
    function ctx:AddRefresher(fn) M.AddRefresher(self,fn) end
    local revision,db,schema,groups,profile,recording,stamp
    local function Refresh()
        local current=M.EnsureDB()
        local sync=MSUF_GlobalDB and MSUF_GlobalDB.global
        local currentGroups=draftOwner~="variants" and sync and sync.profileSyncGroups or nil
        local currentSchema=draftOwner~="sync" and current.profileVariants or nil
        local currentRecording=draftOwner~="sync" and Variants.RecordingName() or nil
        local editorRevision=editorRevisions.all
        for owner,count in pairs(editorRevisions) do
            if owner~="all" and (not draftOwner or owner==draftOwner) then editorRevision=editorRevision+count end
        end
        local currentStamp=readStamp and readStamp(editor,stamp)
        if currentStamp==false then return end
        local replaced=revision~=editorRevision or db~=current or schema~=currentSchema or groups~=currentGroups
            or profile~=MSUF_ActiveProfile or recording~=currentRecording
        if replaced or stamp~=currentStamp then
            editor.keepDraft,stamp=not replaced,currentStamp
            editor.profileChanged=db~=current or profile~=MSUF_ActiveProfile
            revision,db,schema,groups=editorRevision,current,currentSchema,currentGroups
            profile,recording=MSUF_ActiveProfile,currentRecording
            wipe(ctx.refreshers)
            wipe(ctx._msuf2RefresherFns)
            wipe(ctx._msuf2RefresherKeys)
            if editor.section then
                for _,row in pairs(editor.section._msuf2ProfileRows) do row.used=false end
            end
            draw(editor)
            for _,row in pairs(editor.section._msuf2ProfileRows) do
                if not row.used then
                    row.widget:Hide()
                    if row.widget._msuf2Title then row.widget._msuf2Title:Hide() end
                    if row.widget._msuf2Label then row.widget._msuf2Label:Hide() end
                    if row.widget._msuf2LabelHit then row.widget._msuf2LabelHit:Hide() end
                    M.UnregisterSearchWidget(row.widget)
                end
            end
        end
        for i=1,#ctx.refreshers do ctx.refreshers[i]() end
    end
    M.TrackCollapsibleRefresh(state.ctx,state.section,Refresh)
    Refresh()
end
function P.Section(state,id,title,height,open)
    local section=state.section
    if not section then
        section=state.b:CollapsibleSection(id,title,height,open~=false)
        section._msuf2ProfileRows={}
        state.section=section
    else
        local entry=section._msuf2CollapsibleEntry
        if entry.contentHeight~=height then
            entry.contentHeight=height
            section:SetHeight(height)
            entry.outer:SetHeight((entry.headerHeight or 28)+(entry.open and height or 0))
            entry.builder:RelayoutCollapsibles()
        end
    end
    return section
end
function P.Row(ctx,section,row)
    local pool=section._msuf2ProfileRows
    if not pool then return AP.Row(ctx,section,row) end
    local key=row.poolKey or row[2]
    local item=pool[key]
    if not item then
        item={widget=AP.Row(ctx,section,row)}
        pool[key]=item
    else
        local widget,args=item.widget,row[4]
        if row[1]=="text" then
            M.UnregisterSearchWidget(widget)
            widget._msuf2SearchText=args[1]
            W.RegisterSearchObject(widget,args[1],"text")
            T.SetTranslatedText(widget,M.Tr(args[1]))
            widget:ClearAllPoints()
            widget:SetPoint("TOPLEFT",section,"TOPLEFT",args[2],args[3])
            widget:SetWidth(args[4])
        elseif row[1]=="dropdown" then
            T.SetTranslatedText(widget._msuf2Title,M.Tr(args[1]))
            widget.values=args[2]
        elseif row[1]=="switch" then
            widget._msuf2SearchText=args[1]
            T.SetTranslatedText(widget._msuf2Label,args[6] and args[1] or M.Tr(args[1]))
            widget._msuf2Label:SetWidth(math.max(20,args[4]-22))
            widget:_msuf2UpdateToggleProxyBounds()
            widget:ClearAllPoints()
            widget:SetPoint("TOPLEFT",section,"TOPLEFT",args[2],args[3])
        elseif row[1]=="textinput" and not row.preserveInput then
            widget:SetText("")
        end
        if row.bind and row.bind~=AP.NativeInput then
            row.bind(widget)
        end
        if widget._msuf2ControlSchema then widget._msuf2ControlSchema.id=row[2] end
        if row.bind and row.bind~=AP.NativeInput then M.ControlSchema.Owned(widget,"profiles","menuState") end
    end
    item.used=true
    local widget=item.widget
    widget:Show()
    if widget._msuf2Title then widget._msuf2Title:Show() end
    if widget._msuf2Label then widget._msuf2Label:Show() end
    if widget._msuf2LabelHit then widget._msuf2LabelHit:Show() end
    return widget
end
function P.Dirty(draftOwner)
    draftOwner=draftOwner or "all"
    editorRevisions[draftOwner]=editorRevisions[draftOwner]+1
    local entry=M.cache.profiles
    if entry then entry._msuf2RefreshRevision=nil end
end
function P.Refresh(ctx)
    P.Dirty(ctx and ctx.draftOwner)
    M.ProfileSearch.Refresh()
    P.EditorBar(ctx)
    if M.RebuildPageKeepingScroll("profiles") then return end
    if ctx then M.RequestRefresh(ctx,"profile-variants") end
end
-- The bar outlives the menu window, and a refusal in the header of a closed window reaches nobody: the chat says it then.
local function BarResult(ok,err)
    if ok or M.frame:IsShown() then return P.Result(editorBar.ctx,ok,err) end
    MSUF.Chat("error",tostring(err or "Action unavailable"))
end
function P.EditorBar(ctx)
    if not Variants.IsRecording() then
        if editorBar then
            editorBar:Hide()
        end
        return
    end
    if not editorBar then
        editorBar=T.Panel(UIParent)
        editorBar:SetSize(460,86)
        editorBar:SetPoint("BOTTOM",UIParent,"BOTTOM",0,140)
        editorBar:SetFrameStrata("DIALOG")
        editorBar.title=AP.Row(nil, editorBar, { "text", "profilevariants.title.1", nil, { "",16,-14,428,T.colors.text } })
        local save=AP.Row(nil, editorBar, { "button", "profilevariants.save.2", nil, { "Save variant values",206,26 } })
        save:SetPoint("TOPLEFT",editorBar,"TOPLEFT",16,-46)
        save:SetScript("OnClick",function() BarResult(Variants.SaveRecording()) end)
        local cancel=AP.Row(nil, editorBar, { "button", "profilevariants.cancel.3", nil, { "Cancel variant editing",206,26 } })
        cancel:SetPoint("TOPRIGHT",editorBar,"TOPRIGHT",-16,-46)
        cancel:SetScript("OnClick",function()
            if InCombatLockdown() then return BarResult(false,MSUF.COMBAT_REFUSAL) end
            BarResult(Variants.CancelRecording())
        end)
    end
    editorBar.ctx=ctx
    T.SetTranslatedText(editorBar.title,M.Format("Editing profile variant: %s",Variants.RecordingName()))
    editorBar:Show()
end
function P.Result(ctx,ok,err)
    if not ok then
        if M.ShowStatusFeedback then M.ShowStatusFeedback(tostring(err or "Action unavailable"),"danger",4) end
        return false
    end
    if M.ClearHistory then M.ClearHistory() end
    P.Refresh(ctx)
    return true
end
function P.FieldLabel(path)
    local parts={}
    for i,key in ipairs(path) do
        local text=tostring(key):gsub("(%l)(%u)","%1 %2"):gsub("_"," ")
        parts[i]=M.Tr(text:sub(1,1):upper()..text:sub(2))
    end
    return table.concat(parts," / ")
end
local function Put(ctx,schema) return P.Result(ctx,Variants.Replace(M.EnsureDB(),schema)) end
-- Deletes and copies here cannot be undone, so they ask first; the answer still respects the config lock
-- and counts for the profile it was asked about only.
function P.Confirm(state,key,text,accept,fn)
    local asked=M.EnsureDB()
    M.ShowPrompt(key,{text=text,accept=accept,cancel=CANCEL or M.Tr("Cancel"),
        onAccept=function()
            if state.ConfigLocked() then return end
            if M.EnsureDB()~=asked then return P.Result(state.ctx,false,"The active profile changed. Review again.") end
            fn()
        end})
end
local function SectionKey(path) return path:match("^sync%.") and "profiles_sync" or "profiles_variants" end
-- Removes the first row match accepts; the editors delete one named row at a time.
function P.RemoveFirst(list,match)
    for i,item in ipairs(list) do
        if match(item) then
            table.remove(list,i)
            return true
        end
    end
end
function P.Button(state,section,label,path,x,y,fn,width)
    local action=function()
        if state.ConfigLocked() then return end
        return fn()
    end
    local pool=section._msuf2ProfileRows
    local key="button:"..path
    local item=pool and pool[key]
    if not item then
        item={widget=state.ProfileButton(section,label,action,false,path,false,nil,nil,nil,width or 180)}
        if pool then pool[key]=item end
    end
    item.used=true
    local button=item.widget
    button:SetScript("OnClick",action)
    button:Show()
    if button._msuf2Label then button._msuf2Label:Show() end
    button:SetPoint("TOPLEFT",section,"TOPLEFT",x,y)
    AP.RegisterControl(button,P.Meta(SectionKey(path),path),label,"button")
    M.ControlSchema.Owned(button,"profiles","menuState")
    return button
end
-- Pickers whose selected value is a name the user typed: search keeps the control name.
local NAME_PICKERS={["variant.select"]=true,["sync.group.select"]=true}
function P.Input(section,label,path,x,y,width,keep)
    local meta=P.Meta(SectionKey(path),path)
    local input=P.Row(nil, section, { "textinput", meta.controlId, nil, { label,width }, bind = AP.NativeInput, poolKey=path, preserveInput=keep })
    W.MoveWidget(input,section,x,y,width)
    AP.RegisterControl(input,meta,label,"editbox")
    return input
end
local SEARCHABLE_PICKERS={["variant.select"]=true,["sync.group.select"]=true,["sync.exclude.field"]=true,["variant.field.select"]=true}
function P.Drop(state,section,label,path,values,get,set,x,y,width)
    local meta=P.Meta(SectionKey(path),path)
    return P.Row(state.ctx, section, { "dropdown", meta.controlId, nil,
        { label,values,width or 250,SEARCHABLE_PICKERS[path] and { searchable = true } or nil }, poolKey=path,
        bind=function(drop)
            if NAME_PICKERS[path] then drop._msuf2StableSearchLabel=label end
            W.MoveWidget(drop,section,x,y,width or 250)
            M.BindDropdownWidget(state.ctx,drop,get,set,meta)
            AP.RegisterControl(drop,meta,label,"dropdown",values)
        end,
    })
end
function P.BindBool(ctx,widget,get,set,meta)
    M.BindBoolWidget(ctx,widget,get,set,meta)
    AP.RegisterControl(widget,meta,widget._msuf2SearchText or widget._msuf2SearchTitle,"toggle")
    M.ControlSchema.Owned(widget,"profiles","menuState")
    return widget
end
-- The selection belongs to this editor drawing. Never reuse a field from another group or variant.
function P.RemovalRow(state,section,y,width,choice,action,remove)
    local id,button
    P.Drop(state,section,choice.label,choice.path,choice.values,function() return id or "" end,function(value)
        id=value~="" and value or nil
        W.SetControlEnabled(button,id~=nil)
    end,20,y,width)
    button=P.Button(state,section,action.label,action.path,30+width,y-24,function()
        if id then return remove(id) end
    end,width)
    W.SetControlDisabledReason(button,choice.hint)
    W.SetControlEnabled(button,false)
end
local function VariantValues()
    local out,schema={{value="",text="Choose a variant"}},Schema()
    for _,entry in ipairs(schema and schema.entries or {}) do out[#out+1]={value=entry.name,text=entry.name,translate=false} end
    return out
end
-- Saves what Conditions edits; values, display rule and other variants can be newer than the drawn page.
local function SaveConditions(ctx,drawn)
    local schema,err=Schema(true)
    if not schema then return P.Result(ctx,false,err) end
    local entry=Entry(schema,drawn.name)
    if not entry then return P.Result(ctx,false,"unknown profile variant") end
    local from,to=drawn.conditions,entry.conditions
    entry.enabled,entry.hotkey=drawn.enabled,drawn.hotkey
    to.context,to.dark,to.manual,to.inputMode,to.specs=from.context,from.dark,from.manual,from.inputMode,from.specs
    return Put(ctx,schema)
end
local function Conditions(state,section,entry,schema,width,specs)
    local c=entry.conditions
    local left,right=20,30+width
    P.Drop(state,section,"Where","variant.condition.context",{
        {value="any",text="Anywhere"},{value="party",text="Dungeon"},{value="raid",text="Raid"},
        {value="arena",text="Arena"},{value="pvp",text="Battleground"},{value="solo",text="Solo outdoors"},
        {value="world",text="Grouped outdoors"},
    },function() return c.context or "any" end,function(value) c.context=value~="any" and value or nil end,left,-270,width)
    P.Drop(state,section,"Dark Mode condition","variant.condition.dark",{
        {value="any",text="Any state"},{value="on",text="Dark Mode on"},{value="off",text="Dark Mode off"},
    },function() return c.dark==nil and "any" or c.dark and "on" or "off" end,function(value)
        if value=="any" then c.dark=nil else c.dark=value=="on" end
    end,right,-270,width)
    local hotkeys={{value=0,text="Automatic"}}
    for i=1,8 do hotkeys[#hotkeys+1]={value=i,text=M.Format("Hotkey slot %d",i)} end
    P.Drop(state,section,"Activation","variant.condition.hotkey",hotkeys,
        function() return entry.hotkey or 0 end,function(value)
            entry.hotkey=value~=0 and value or nil
            c.manual=value~=0
        end,left,-350,width)
    local enabled=P.Row(nil, section, { "switch", "profilevariants.enabled.5", nil,
        { "Enable variant",right,-350,width }, bind = function(enabled)
        P.BindBool(state.ctx,enabled,function() return entry.enabled~=false end,
            function(value) entry.enabled=value==true end,P.Meta("profiles_variants","variant.enabled"))
    end })
    local inputRow = MSUF.Client.IsForever and 72 or 0
    if inputRow > 0 then
        P.Drop(state,section,"Input mode","variant.condition.inputMode",{
            {value="any",text="Any state"},{value="gamepad",text="Gamepad"},
            {value="keyboard",text="Mouse and keyboard"},
        },function() return c.inputMode or "any" end,
            function(value) c.inputMode=value~="any" and value or nil end,left,-414,width)
    end
    P.Row(nil, section, { "text", "profilevariants.text.6", nil,
        { "Specializations: none selected means all. Matching conditions are combined; later variants take priority.",
        20,-414-inputRow,state.contentW-40,T.colors.muted } })
    c.specs=c.specs or {}
    for i,spec in ipairs(specs) do
        local id=tostring(spec.id)
        local toggle=P.Row(nil, section, { "switch", "profilevariants.toggle.7", nil, poolKey="variant.spec."..i,
            { spec.name,20+((i-1)%2)*(width+10),-454-inputRow-math.floor((i-1)/2)*32,width },
            bind = function(toggle)
                P.BindBool(state.ctx,toggle,function() return c.specs[id]==true end,
                    function(value) c.specs[id]=value and true or nil end,P.Meta("profiles_variants","variant.spec."..i))
            end })
    end
    return -464-inputRow-math.ceil(#specs/2)*32
end
local function DrawVariants(state,specs)
    if not Variants then return end
    local ctx=state.ctx
    P.EditorBar(ctx)
    local schema,schemaError=Schema()
    local entry=schema and Entry(schema,selected)
    if schema and not entry and schema.entries[1] then
        selected=schema.entries[1].name
        entry=schema.entries[1]
    end
    if not entry then selected=nil end
    M.ProfileSearch.Selecting("variant",selected)
    local width=math.max(180,math.floor((state.contentW-50)/2))
    local section=P.Section(state,"profiles_variants","Profile variants",entry and (850+math.ceil(#specs/2)*32+(MSUF.Client.IsForever and 72 or 0)) or 250,true)
    M.ControlSchema.Section(section, "profiles")
    P.Row(nil, section, { "text", "profilevariants.text.8", nil,
        { "Override individual settings or layouts for several specializations, a location or a hotkey. The base profile stays intact.",
        20,-40,state.contentW-40,T.colors.muted } })
    if schemaError then
        P.Row(nil, section, { "text", "profilevariants.text.9", nil,
            { M.Format("The saved profile variants cannot be read (%s). They are kept unchanged, and editing them here is blocked.",
            M.Tr(schemaError)),20,-62,state.contentW-40,T.colors.danger or T.colors.muted } })
    end
    local picker=P.Drop(state,section,"Variant","variant.select",VariantValues,function() return selected or "" end,
        function(value)
            selected=value
            P.Refresh(ctx)
        end,20,-98,width)
    W.SetControlDisabledReason(picker,schemaError or "Create variant")
    W.SetControlEnabled(picker,entry~=nil)
    local input=P.Input(section,"New variant name","variant.name",30+width,-98,width)
    P.Button(state,section,"Create variant","variant.create",30+width,-168,function()
        local name=tostring(input:GetText() or ""):match("^%s*(.-)%s*$")
        local current,err=Schema(true)
        if not current then return P.Result(ctx,false,err) end
        current.entries[#current.entries+1]={name=name,conditions={},patch={}}
        local ok,err=Variants.Replace(M.EnsureDB(),current)
        if ok then selected=name end
        return P.Result(ctx,ok,err)
    end,width)
    if not entry then return end
    P.Row(nil, section, { "text", "profilevariants.text.11", nil,
        { M.Format("Change conditions below, then save them. Assign hotkey slots in %s.", M.NavPath("opt_misc", "Key bindings")),
        20,-218,state.contentW-40,T.colors.muted } })
    local y=Conditions(state,section,entry,schema,width,specs)
    P.Button(state,section,"Save conditions","variant.conditions.save",20,y,function() return SaveConditions(ctx,entry) end,width)
    P.Button(state,section,"Delete variant","variant.delete",30+width,y,function()
        local name=selected
        P.Confirm(state,"MSUF2_CONFIRM_DELETE_VARIANT",M.Format("Delete variant \"%s\"?\n\nIts overridden settings are lost.",name),
            DELETE or M.Tr("Delete"),function()
                local current,err=Schema(true)
                if not current then return P.Result(ctx,false,err) end
                P.RemoveFirst(current.entries,function(v) return v.name==name end)
                selected=nil
                return Put(ctx,current)
            end)
    end,width)
    y=y-64
    local editing=Variants.IsRecording()
    local note=P.Row(nil, section, { "text", "profilevariants.note.12", nil, { not editing
        and "Edit values records only changed settings. Removing an overridden value returns that setting to the base profile."
        or "",20,y,state.contentW-40,T.colors.muted } })
    -- The line names the variant as typed, so the composed text is not looked up again.
    if editing then
        T.SetTranslatedText(note,M.Format("Editing %s: use the normal settings pages or Edit Mode, then return here to save or cancel.",
            Variants.RecordingName()))
    end
    y=y-64
    if editing then
        P.Button(state,section,"Save variant values","variant.values.save",20,y,function() return P.Result(ctx,Variants.SaveRecording()) end,width)
        P.Button(state,section,"Cancel variant editing","variant.values.cancel",30+width,y,function() return P.Result(ctx,Variants.CancelRecording()) end,width)
    else
        P.Button(state,section,"Edit variant values","variant.values.edit",20,y,function() return P.Result(ctx,Variants.BeginRecording(selected)) end,width)
        P.Button(state,section,"Use hotkey variant","variant.activate",30+width,y,function()
            -- The saved entry decides, not this page's unsaved copy of the conditions.
            local saved=Variants.Find(M.EnsureDB(),selected)
            if not (saved and type(saved.conditions)=="table" and saved.conditions.manual) then
                return P.Result(ctx,false,"Choose a hotkey slot and save the conditions first.")
            end
            Variants.SetManual(selected)
            Variants.RequestApply("PROFILE_VARIANT_PREVIEW",true)
            P.Refresh(ctx)
        end,width)
    end
    y=y-56
    local fields={{value="",text="Choose an overridden setting"}}
    for _,field in ipairs(entry.patch) do fields[#fields+1]={value=Fields.ID(field.path),text=P.FieldLabel(field.path)} end
    P.RemovalRow(state,section,y,width,
        { label=M.Format("Overridden settings (%d)",#entry.patch),path="variant.field.select",values=fields,hint="Choose an overridden setting" },
        { label="Return setting to base",path="variant.field.remove" },function(id)
            local current,err=Schema(true)
            if not current then return P.Result(ctx,false,err) end
            local owner=Entry(current,entry.name)
            if owner and P.RemoveFirst(owner.patch,function(field) return Fields.ID(field.path)==id end) then
                return Put(ctx,current)
            end
        end)
end
function P.Build(state,specs)
    if not Variants then return end
    P.Editor(state,function(editor) DrawVariants(editor,specs) end,nil,"variants")
end
local function TransportShell(section) M.ControlSchema.Section(section,"profiles") end
function P.Transport(state)
    state.b:LazyCollapsibleSection("profiles_variant_transport","Variant import and export",192,false,function(section)
        AP.Row(nil, section, { "text", "profilevariants.text.13", nil,
            { "Full-profile strings can include the base settings and their variants. Partial exports contain base settings only."
                .. " Excluding variants on import keeps your existing variants.",
            20,-42,state.contentW-40,T.colors.muted } })
        for i,spec in ipairs({{"Export profile variants","profileExportVariants","MSUF_Profiles_SetExportVariants"},
            {"Import profile variants","profileImportVariants","MSUF_Profiles_SetImportVariants"}}) do
            AP.Row(nil, section, { "switch", "profilevariants.toggle.14", nil,
                { spec[1],20,-104-(i-1)*36,state.contentW-40 }, bind = function(toggle)
                P.BindBool(state.ctx,toggle,function() return M[spec[2]]~=false end,function(value)
                    M[spec[2]]=value==true
                    MSUF.Require(spec[3],FILE)(value)
                end,P.Meta("profiles_variant_transport",spec[2]))
            end })
        end
    end,{shell=TransportShell,deferOpen=true})
end

M.ProfileSearch.RegisterSelector("variant",function(name)
    selected=name
    P.Dirty("variants")
end)
