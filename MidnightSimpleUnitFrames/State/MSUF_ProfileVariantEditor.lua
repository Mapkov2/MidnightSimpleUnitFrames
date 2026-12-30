-- Explicit recording reuses every existing options page and Edit Mode control.
-- It is an in-memory transaction: logout/cancel restores its untouched base.
local _, MSUF = ...
local Fields,Variants=MSUF.ProfileFields,MSUF.ProfileVariants
local recording
-- msufFirst (logout): MSUF settings are restored before provider code runs,
-- so a provider error cannot leave the recording's edits as the base.
-- The rows of the source are copies: the sync knows them only by the saved order, so that comes back with them.
local function ReplaceContents(target,source,markOrder,msufFirst)
    local function Own()
        for key in pairs(target) do target[key]=nil end
        for key,value in pairs(source) do
            if not Fields.IsExternal or not Fields.IsExternal(key) then target[key]=value end
        end
        MSUF.ProfileSync.RestoreMarkOrder(markOrder,target)
    end
    if msufFirst then Own() end
    if Fields.RestoreExternal then
        local ok,why=Fields.RestoreExternal(target,source)
        if not ok then return false,why end
    end
    if not msufFirst then Own() end
    return true
end
function Variants.IsRecording() return recording~=nil end
function Variants.RecordingName() return recording and recording.name end
function Variants.BeginRecording(name)
    if recording then return false,"finish editing the variant first" end
    if InCombatLockdown() then return false,"profile variants cannot be edited in combat" end
    -- Fill the profile's lazy defaults before the base is taken, so a module
    -- that completes its settings during the recording records nothing.
    if MSUF.ProfileIOEnsureCompleteProfileDB then MSUF.ProfileIOEnsureCompleteProfileDB() end
    Variants.SeparateSavedMarks(MSUF_DB)
    local schema,why=Variants.ValidateForProfile(MSUF_DB,MSUF_DB.profileVariants)
    if not schema then return false,why end
    local entry
    for _,candidate in ipairs(schema.entries) do if candidate.name==name then entry=candidate
        break end end
    if not entry then return false,"unknown profile variant" end
    local base,err=Variants.BaseSnapshot(MSUF_DB,true)
    if not base then return false,err end
    -- The end of the recording brings the base back, but not a status preview the menu has ended by then.
    MSUF.ProfileNormalize.ClearStatusTest(base)
    for _,field in ipairs(entry.patch) do
        local owner=base
        for i=1,#field.path-1 do
            owner=type(owner)=="table" and owner[field.path[i]] or nil
            if owner~=nil and type(owner)~="table" then return false,"setting parent is not a table" end
        end
    end
    local ok,why=MSUF.ProfileSync.Flush()
    if not ok then return false,why end
    Variants.Restore()
    recording={name=name,db=MSUF_DB,base=base,entry=entry,markOrder=MSUF.ProfileSync.CaptureMarkOrder()}
    for _,field in ipairs(entry.patch) do
        local value=Fields.Copy(field.value)
        if Fields.CheckExternal then value=Fields.CheckExternal(field.path,value,field.remove) end
        Fields.Write(MSUF_DB,field.path,value)
    end
    MSUF.ProfileRuntime.Apply("PROFILE_VARIANT_EDIT_BEGIN",false)
    return true
end
function Variants.DeferSpecSwitch()
    if recording then recording.routeSpec=true end
end
local function ApplyAfterRecording(session,reason)
    if session.routeSpec then
        -- Re-read the mapping and active spec. A successful switch already refreshed the runtime.
        MSUF.PublicGlobals.MSUF_ApplySpecProfileIfEnabled(reason)
        if MSUF_DB~=session.db then return end
    end
    MSUF.ProfileRuntime.Apply(reason,false)
end
function Variants.CancelRecording(apply,msufFirst)
    if not recording then return false end
    local current=recording
    if msufFirst then recording=nil end
    local ok,why=ReplaceContents(current.db,current.base,current.markOrder,msufFirst)
    if not ok then return false,why end
    recording=nil
    if apply~=false then ApplyAfterRecording(current,"PROFILE_VARIANT_EDIT_CANCEL") end
    return true
end
local function Untouched(field,current)
    -- Without the provider, this recording has no base for the external settings.
    local root=field.path[1]
    if recording.base[root]==nil and Fields.IsExternal(root) then return true end
    -- A provider can apply a reset as its current default instead of nil.
    local expected=field.value
    if field.remove and Fields.CheckExternal then expected=Fields.CheckExternal(field.path,nil,true) end
    return Fields.Equal(Fields.Read(current,field.path),expected)
end
function Variants.SaveRecording()
    if not recording then return false,"no profile variant is being edited" end
    if InCombatLockdown() then return false,"profile variants cannot be edited in combat" end
    local current,why=Variants.BaseSnapshot(recording.db,true)
    if not current then return false,why end
    local patch,err,skipped=Fields.Diff(recording.base,current)
    if not patch then return false,err end
    -- The first marks of a profile come as a whole list, which would cover every later base mark.
    local recordedMarks={patch=patch}
    Variants.SeparateMarks({recordedMarks},recording.base.bars and recording.base.bars.resourceMarks)
    patch=recordedMarks.patch
    -- A field of the entry the recording left untouched stays, even when it
    -- equals the base right now; a field set back to its base is dropped.
    local recorded={}
    for i,field in ipairs(patch) do recorded[Fields.ID(field.path)]=i end
    for _,field in ipairs(recording.entry.patch) do
        local index=recorded[Fields.ID(field.path)]
        if (not index or field.remove) and Untouched(field,current) then
            -- Keep the reset even if Diff recorded its resolved value. ValidatePatch copies the entry.
            patch[index or #patch+1]=field
        end
    end
    patch,err=Fields.ValidatePatch(patch)
    if not patch then return false,err end
    local schema=Fields.Copy(recording.base.profileVariants,0,nil,{count=0,limit=131072,maxDepth=32})
    for _,entry in ipairs(schema.entries) do if entry.name==recording.name then entry.patch=patch end end
    local clean,why=Variants.ValidateForProfile(recording.base,schema)
    if not clean then return false,why end
    local session=recording
    local ok,reason=Variants.CancelRecording(false)
    if not ok then return false,reason end
    session.db.profileVariants=clean
    if skipped and skipped>0 then
        MSUF.Chat("warn","%d change(s) could not be stored in the variant and were left out.",skipped)
    end
    ApplyAfterRecording(session,"PROFILE_VARIANT_EDIT_SAVE")
    return true
end
function Variants.CanMutateProfile()
    if not recording then return true end
    MSUF.Chat("warn","Save or cancel the profile variant before changing profiles.")
    return false
end
function _G.MSUF_ToggleProfileVariant(slot)
    if recording then return end
    local entries=MSUF_DB and MSUF_DB.profileVariants and MSUF_DB.profileVariants.entries or {}
    for _,entry in ipairs(entries) do
        if entry.hotkey==slot and entry.enabled~=false then
            Variants.SetManual(entry.name)
            Variants.RequestApply("PROFILE_VARIANT_HOTKEY",true)
            return
        end
    end
end
