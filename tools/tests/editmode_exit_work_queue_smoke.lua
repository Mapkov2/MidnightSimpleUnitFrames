-- Real State owner + real Scheduler: the exit call restores the runtime and cancels the session timers.
local root=assert(arg[1]):gsub("\\","/"):gsub("/$","")
local env=setmetatable({}, {__index=_G}); env._G=env
local frames,timers,combat={}, {},false
env.C_Timer={After=function(_,fn) timers[#timers+1]=fn end}
env.InCombatLockdown=function() return combat end
env.CreateFrame=function(_,name)
    local frame={name=name,scripts={},events={}}
    function frame:SetScript(kind,fn) self.scripts[kind]=fn end
    function frame:GetScript(kind) return self.scripts[kind] end
    function frame:RegisterEvent(event) self.events[event]=true end
    function frame:UnregisterEvent(event) self.events[event]=nil end
    frames[#frames+1]=frame
    return frame
end
local NS={PublicGlobals={},UF={Preview={}}}
NS.ExportPublic=function(name,value) NS.PublicGlobals[name]=value; env[name]=value end
NS.EventBus={DefineEvent=function() end,Publish=function() end}
NS.RunEach=function(list,fn,...) for key,value in next,list do fn(key,value,...) end end
env.MSUF_DB={general={}}
local flags=NS.UF.Preview
flags.Validate=function() end
flags.Bind=function(key,value) return function() flags[key]=value end end
local calls,onApply={},nil
local function Noop() end
NS.UF.ClearEditModeOpponents=function() assert(not flags.all and not flags.boss and not flags.arena) end
local history={StartHistorySession=function() return true end,EndHistorySession=Noop}
local EM={Util={
    IsConfigCombatLocked=function(event) if event=='PLAYER_REGEN_DISABLED' then combat=true end return combat end,
    ShowConfigCombatLockMessage=Noop,ProfileIdentity=function() return 1 end,IsCurrentProfile=function() return true end,
    SharedHistoryService=function() return history end,ApplyGroupSettingsForKeySafe=Noop,ApplySettingsForKeySafe=Noop,
    ApplyAllSettingsSafe=function() calls[#calls+1]='apply'; if onApply then onApply() end end,
    SyncMovers=Noop,
}}
local providers={MSUF=NS,MSUF_EM2=EM,MSUF_EnableArrowKeyNudge=Noop,
    MSUF_PlayEditModeLogoIntro=Noop,MSUF_StopEditModeLogoIntro=Noop,MSUF_HideAllCastbarPreviews=Noop,
    MSUF_GF_EM2_HidePreview=Noop,
    MSUF_RefreshAllUnitVisibilityDrivers=function(want) if want then calls[#calls+1]='enter' end end,
    MSUF_SyncAllUnitPreviewsAsync=Noop,MSUF_EM2_ReforcePreviewFrames=Noop,
    MSUF_SyncArenaUnitframePreviewWithUnitEdit=function() calls[#calls+1]='restore' end,
    MSUF_UpdateBossCastbarPreview=Noop,MSUF_ArenaMatch_SyncPrepDisplay=Noop}
NS.Require=function(name) return assert(providers[name] or NS.PublicGlobals[name],name) end
NS.Optional=function(name) return providers[name] or NS.PublicGlobals[name] end
local scheduler=assert(loadfile(root..'/MidnightSimpleUnitFrames/Kernel/MSUF_Scheduler.lua'))
setfenv(scheduler,env)('MidnightSimpleUnitFrames',NS)
providers.MSUF_Scheduler=NS.Scheduler
local state=assert(loadfile(root..'/MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_State.lua'))
setfenv(state,env)('MidnightSimpleUnitFrames',NS)
local S=EM.State
local function Tick()
    local callbacks=timers; timers={}
    local driver=NS.Scheduler.frame:GetScript('OnUpdate')
    for _,fn in ipairs(callbacks) do fn() end
    if driver then driver() end
end
local function Drain()
    for i=1,100 do
        if #timers==0 and not NS.Scheduler.frame:GetScript('OnUpdate') then return end
        Tick()
    end
    error('unbounded deferred work')
end
local function Event(event)
    for _,frame in ipairs(frames) do
        if frame.events[event] then frame.scripts.OnEvent(frame,event) end
    end
end
local function Count(kind)
    local n=0; for _,item in ipairs(calls) do if item==kind then n=n+1 end end
    return n
end
local function Enter()
    assert(S.Enter('player')); Drain(); calls={}
end
local function Session()
    Enter()
    S.Exit()
end
Session()
assert(Count('apply')==1 and Count('restore')==1,'exit did not restore the runtime in the exit call')
assert(#timers==0 and not NS.Scheduler.frame:GetScript('OnUpdate'),'exit left deferred work behind')
calls={}
assert(S.Enter('player'))
S.Exit()
Drain()
assert(Count('enter')==0,'entry work ran after an exit inside its deferral window')
Enter()
combat=true
S.Exit()
assert(Count('apply')==0 and Count('restore')==0,'exit in combat applied protected work')
combat=false; Event('PLAYER_REGEN_ENABLED'); Drain()
assert(Count('apply')==1 and Count('restore')==1,'combat-end replay lost complete restoration')
Enter(); S.Exit('combat')
assert(Count('apply')==0 and Count('restore')==0,'combat event edge applied protected work')
Event('PLAYER_REGEN_ENABLED'); Drain()
assert(Count('apply')==1 and Count('restore')==1,'combat-source exit lost restoration')
Enter(); onApply=function() onApply=nil; assert(S.Enter('target')) end
S.Exit(); Drain()
assert(S.IsActive() and Count('apply')==1 and Count('restore')==0,'reentrant entry lost to old continuation')
S.Exit(); Drain()
-- An EllesmereUI session suspends at combat start: typed text is dropped and no popup stays open.
local closed,discarded=0,0
EM.Popups={CloseAll=function() closed=closed+1 end}
EM.QuickPopup={DiscardFocusedEdits=function() discarded=discarded+1 end}
assert(S.Enter('player',{provider='ellesmere'})); Drain()
Event('PLAYER_REGEN_DISABLED')
assert(S.IsActive() and discarded==1 and closed==1,'combat suspend kept the edit popups open')
combat=false; Event('PLAYER_REGEN_ENABLED'); Drain()
S.Exit(); Drain()
EM.Popups,EM.QuickPopup,calls=nil,nil,{}
-- An adapter whose addon was not loaded at login activates at a later session start, without an addon-load event.
local loaded,activations={},0
env.C_AddOns={IsAddOnLoaded=function(name) return loaded[name]==true end}
NS.Castbars={UNIT_CASTBAR={}}
NS.Geometry={ExternalRect=Noop}
providers.MSUF_GetGeneralDB=function() return env.MSUF_DB.general end
local provider=assert(loadfile(root..'/MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_ExternalProvider.lua'))
setfenv(provider,env)('MidnightSimpleUnitFrames',NS)
EM.ExternalProviders.ActivateAtLogin(function() return true end,function()
    if not loaded.Late then return false end
    activations=activations+1
    return true
end,'Late')
Event('PLAYER_LOGIN')
for _,frame in ipairs(frames) do assert(not frame.events.ADDON_LOADED,'an adapter watches addon loads') end
Session()
assert(activations==0,'an adapter activated before its addon loaded')
loaded.Late=true
Session()
Session()
assert(activations==1,'a late-loaded addon did not activate exactly once at session start')
print('PASS editmode_exit_work_queue_smoke: exit-call restore, cancelled entry work, combat replay, reentrant apply,'
    ..' late adapter activation at session start')
