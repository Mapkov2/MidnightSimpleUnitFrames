-- Menu navigation through the real world, including NavRail -> ButtonClickProxy.
-- <root> [flavor] [report] [optional Options-only source overlay]
-- Reuse native setter storage as in menu_preview_repaint_budget_smoke; count all
-- widget method calls. Full first builds include fixture allocations. No Suite
-- skin is loaded here, and these VM counts include the simulated native methods.
local root = assert(arg[1]):gsub('\\', '/'):gsub('/$', '')
local overlay = arg[4]
local flavor, report = arg[2] or 'Mainline', arg[3] == 'report'
local MW = assert(loadfile(root .. '/tools/tests/menu_core_world.lua'))()
local natives, ticks, frames = 0, 0, 0
-- Stubs only expose a widget's own shown bit. Native visibility includes parents.
local function Visible(widget)
    while widget do
        if not widget:IsShown() then return false end
        widget = widget:GetParent()
    end
    return true
end
local coldLoad, coldSpinner
local function Tick() ticks = ticks + 1 end
local function Measure(label, fn, n)
    collectgarbage('collect'); collectgarbage('stop')
    local kb, beforeNative, beforeFrames = collectgarbage('count'), natives, frames
    ticks = 0
    debug.sethook(Tick, '', 100)
    for i = 1, n or 1 do fn() end
    debug.sethook()
    local delta = collectgarbage('count') - kb
    collectgarbage('restart')
    return { vm = ticks * 100 / (n or 1), kb = delta / (n or 1),
        native = (natives-beforeNative)/(n or 1), frames = (frames-beforeFrames)/(n or 1) }
end
local function Reuse(self, field, a,b,c,d)
    local t = rawget(self,field)
    if not t then t={}; rawset(self,field,t) end
    t[1],t[2],t[3],t[4]=a,b,c,d
end
local function Install(world)
    world.env.IsControlKeyDown = function() return false end
    world.env.IsShiftKeyDown = function() return false end
    if overlay and overlay ~= '-' then
        local load = world.LoadFile
        function world:LoadFile(path, addon, ns)
            local suffix = path:sub(#root+1)
            if suffix:find('/MidnightSimpleUnitFrames_Options/',1,true) == 1 then path = overlay .. suffix end
            return load(self,path,addon,ns)
        end
    end
    local create=world.env.CreateFrame
    world.env.CreateFrame=function(kind,name,parent,template)
        frames=frames+1
        local frame=create(kind,name,parent,template)
        if template == "SpinnerTemplate" then coldSpinner = frame end
        if name then world.env[name]=frame end
        if name == "MSUF2_Window" or name == "MSUF2_MinimizedWindow" then MW.FireVisibilityScripts(frame) end
        return frame
    end
end
local function NativeMethods(world)
    local methods=world.widgets.Methods
    for name,field in pairs({SetVertexColor='vertexColor',SetTexCoord='texCoord',SetBackdropColor='backdropColor',
        SetBackdropBorderColor='backdropBorderColor',SetStatusBarColor='statusBarColor',SetTextColor='textColor',
        SetShadowColor='shadowColor'}) do
        methods[name]=function(self,a,b,c,d) Reuse(self,field,a,b,c,d) end
    end
    methods.SetColorTexture=function(self,a,b,c,d)
        self.texture=nil; Reuse(self,'colorTexture',a,b,c,d); Reuse(self,'vertexColor',a,b,c,d)
    end
    methods.SetShadowOffset=function(self,x,y) Reuse(self,'shadowOffset',x,y) end
    methods.SetGradient=function(self,o,a,b)
        local t=rawget(self,'gradient'); if not t then t={}; self.gradient=t end
        t.orientation,t.from,t.to=o,a,b
    end
    methods.SetPoint=function(self,point,relativeTo,relativePoint,x,y)
        if type(relativeTo)=='number' then
            relativeTo,relativePoint,x,y=self.parent,point,relativeTo,relativePoint
        elseif type(relativeTo)=='string' then
            relativeTo=assert(world.env[relativeTo], 'unknown named anchor '..relativeTo)
        end
        local pool=rawget(self,'_pp'); if not pool then pool={}; self._pp=pool end
        local n=#self.points+1
        for i=1,#self.points do if self.points[i].point==point then n=i; break end end
        local e=pool[n]; if not e then e={}; pool[n]=e end
        e.point,e.relativeTo,e.relativePoint,e.x,e.y=point,relativeTo or self.parent,relativePoint or point,x or 0,y or 0
        self.points[n]=e
    end
    for name,fn in pairs(methods) do
        if type(fn)=='function' then methods[name]=function(...) natives=natives+1; return fn(...) end end
    end
    local loaded = false
    local loadGraph = world.LoadGraph
    world.env.C_AddOns.IsAddOnLoaded = function(addon)
        local ready = addon == "MidnightSimpleUnitFrames_Options" and loaded
        return ready, ready
    end
    world.core.FinalizeLocale()
    local loadCompanion = world.env.C_AddOns.LoadAddOn
    world.env.C_AddOns.LoadAddOn = function(addon)
        if addon == "MidnightSimpleUnitFrames_Locales" then return loadCompanion(addon) end
        assert(addon == "MidnightSimpleUnitFrames_Options", "unexpected demand load " .. tostring(addon))
        assert(not loaded, "Options loaded twice")
        loadGraph(world, addon, world.optionsPaths, world.options)
        local failure = world:FirstFailure()
        assert(not failure, failure and failure.message)
        loaded = true
        world.core.MSUF2.ApplyService.Flush = function() return true end
        return true
    end
    world.core.Require("MSUF_EnsureDB", "menu_navigation_cost_smoke")(true)
    assert(loadfile(root .. "/tools/tests/unit_scene_region_fixture.lua"))().Install(world.core)
    coldLoad = Measure("cold-keybind-load", function()
        world.env.MSUF_Keybind_ToggleOptions()
        assert(not loaded and coldSpinner and Visible(coldSpinner), "first keybind did not paint before loading")
        assert(coldSpinner:GetScript("OnUpdate") == nil, "the native spinner must not poll")
        for _ = 1, 1000 do
            if loaded or world.widgets:RunTimers(1) == 0 then break end
        end
        assert(Visible(coldSpinner), "feedback ended before the shell was built")
    end)
    assert(loaded and world.core.OptionsLODReady, "keybind did not demand-load Options")
    assert(world.core.LocaleAddonLoaded, "cold keybind skipped menu translations")
    assert(not world.core.MSUF2.frame, "cold keybind built the window before its deferred open")
    -- MenuWorld's following automatic Options load is already satisfied by the
    -- real keybind -> OptionsLoader -> LoadAddOn boundary just measured.
    function world:LoadGraph(addon, paths, ns)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return loadGraph(self, addon, paths, ns) end
    end
end

local mw=MW.Open(root,flavor,{open=false,clientScriptBindings=true,beforeCore=Install,beforeOptions=NativeMethods})
local M=mw.M
-- Keep the compact preview preference measured by the original navigation receipt.
-- Expanded preview layout and reuse are checked by menu_sticky_header_width_smoke.
M.SetFixedPreviewExpandedPreference(false)
-- The fixture defaults to no addons loaded; this world has just loaded Options.
mw.env.C_AddOns.IsAddOnLoaded=function() return true,true end
local function Settle() mw:RunTimers(); M.Theme.StopAllMenuAnimations() end
local function Record(label, result)
    if report then
        print(string.format('%s VM=%.0f KB=%.3f native=%.0f frames=%.0f', label,
            result.vm, result.kb, result.native, result.frames))
    end
    return result
end
Record('cold-keybind-load',coldLoad)
-- A launch publishes only the complete shell. The first page must not
-- share the callback that takes the live history baseline.
local function WaitForShell(world)
    for i=1,1000 do
        if world.M.frame or world:RunTimers(1)==0 then break end
    end
    assert(world.M.frame and not world.M.frame:IsShown() and not world.M.activeKey,
        "first window build and OnShow history shared a single timer")
end
local captures=0
assert(mw.core.History.RegisterHistoryProvider("launch-test",function()
    captures=captures+1
    return { color={0.85,0.81,0.71,0.8} }
end,function() return true end))
local function WaitForVisit(world)
    local menu = world.M
    for _=1,1000 do
        if menu.frame:IsShown() or world:RunTimers(1)==0 then break end
    end
    assert(menu.frame:IsShown() and not menu.activeKey and not menu.cache.home and Visible(coldSpinner),
        "first page built in the same turn as OnShow history")
end
local function CountRows(menu)
    local n=0
    for _ in pairs(menu.navButtons or {}) do n=n+1 end
    return n
end
local function CheckColdBuild()
    local scope, decoded, turn = M.EditorCatalog.Scope, {}, 0
    M.EditorCatalog.Scope = function(editor, tab, ...)
        assert(not M.frame and not decoded[tab], "duplicate landing scope during launch")
        decoded[tab] = turn
        return scope(editor, tab, ...)
    end
    local waves, previous, busy = 0, 0, 0
    for _=1,1000 do
        if M.frame then break end
        local before=frames
        turn = turn + 1
        assert(mw:RunTimers(1)==1 and Visible(coldSpinner), "lost queue or loading feedback during build")
        if frames>before then busy=busy+1 end
        local count=CountRows(M)
        if count>previous then
            assert(count-previous<=6, "entire navigation built in one turn")
            waves=waves+1
        end
        previous=count
        if not M.frame then
            assert(not mw.core.PublicGlobals.MSUF_StandaloneOptionsWindow, "published an incomplete window")
        end
    end
    M.EditorCatalog.Scope = scope
    assert(decoded.player and decoded.party and decoded.player ~= decoded.party, "editor scopes must use separate loading turns")
    assert(waves>=2 and busy>=4 and busy<=12, "first window did not use bounded build turns")
    assert(M.frame==mw.core.PublicGlobals.MSUF_StandaloneOptionsWindow and not M.frame:IsShown())
    for _,button in pairs(M.navButtons) do
        assert(button._msuf2VisualRev==1,"navigation button was painted repeatedly before show")
    end
end
Record('cold-keybind-shell',Measure('cold-keybind-shell',CheckColdBuild))
assert(captures==0,"a hidden shell must not start a history session")
assert(Visible(coldSpinner), "feedback ended at the hidden shell")
local paints,refresh=0,M.frame.RefreshStatus
M.frame.RefreshStatus=function(...)
    paints=paints+1
    return refresh(...)
end
Record('first-show',Measure('first-show',function() WaitForVisit(mw) end))
M.frame.RefreshStatus=refresh
assert(paints==1, "history and OnShow painted the same status twice")
assert(captures==1, "the baseline must still be taken at Show")
Record('first-open',Measure('first-open',Settle))
assert(M.frame and M.frame:IsShown(), 'deferred first open did not show the window')
assert(captures==1,"the first show needs exactly one history baseline")
assert(not Visible(coldSpinner), "feedback survived first open")
mw.core.History.UnregisterHistoryProvider("launch-test")
assert(not M.Search.StaticIndex.IsDecoded(), 'opening decoded the hidden search index')
for key in pairs(M.cache) do assert(key=='home','opening built hidden page '..key) end
mw.win=M.frame; MW.FireVisibilityScripts(mw.win)
if M.minimizedBar then MW.FireVisibilityScripts(M.minimizedBar) end
local pages={'opt_colors','opt_bars','opt_misc','uf_player','gf_layout','gf_auras','classpower',
    'opt_fonts','opt_castbar','gf_bars','gf_indicators','auras3_styling'}
-- Colors and Fonts are public pages again (owner D5 reversal), so they open themselves.
local editorDestinations = {
    opt_bars = "frame_defaults", opt_castbar = "frame_defaults", auras3_styling = "frame_defaults",
    uf_player = "uf_editor", classpower = "uf_editor",
    gf_layout = "gf_editor", gf_auras = "gf_editor", gf_bars = "gf_editor", gf_indicators = "gf_editor",
}
local defaultsPart = { opt_bars = "Health", opt_castbar = "Castbar", auras3_styling = "Auras" }
local function Click(key)
    M.navLastPageForPrimary[key]=key
    local b=M.navButtons[key]
    if b then b:Click() else M.SelectPage(key) end
    local expected = M.editorSources and editorDestinations[key] or key
    assert(M.activeKey==expected, 'wrong page '..key..' got '..tostring(M.activeKey))
    if defaultsPart[key] then
        local editor = M.cache[expected].editorUI
        assert(editor.scope == "all frames" and editor.inspectedKey == defaultsPart[key], "wrong Frame Defaults part for " .. key)
    end
end
for _,key in ipairs(pages) do
    Record('first-'..key,Measure(key,function() Click(key); Settle() end))
    Click('home'); Settle()
end
-- Two allocation windows, minimum: collecting may shrink Lua's string table.
local function WarmMeasure(label, fn)
    for i=1,3 do fn() end
    local a,b=Measure(label,fn,10),Measure(label,fn,10)
    assert(a.frames==0 and b.frames==0,label..' created frames after warm-up')
    if b.kb<a.kb then a=b end
    return Record(label,a)
end
-- Preparation is outside the sampled interval, so each row is one direction.
local function PreparedMeasure(fn, prepare)
    collectgarbage('collect'); collectgarbage('stop')
    local vm, kb, nc, fc = 0, 0, 0, 0
    for i = 1, 10 do
        prepare()
        local beforeKB, beforeNative, beforeFrames = collectgarbage('count'), natives, frames
        ticks = 0
        debug.sethook(Tick, '', 100)
        fn()
        debug.sethook()
        vm, kb = vm + ticks * 100, kb + collectgarbage('count') - beforeKB
        nc, fc = nc + natives - beforeNative, fc + frames - beforeFrames
    end
    collectgarbage('restart')
    return { vm = vm / 10, kb = kb / 10, native = nc / 10, frames = fc / 10 }
end
local function WarmPrepared(label, fn, prepare)
    for i = 1, 3 do prepare(); fn() end
    local a, b = PreparedMeasure(fn, prepare), PreparedMeasure(fn, prepare)
    assert(a.frames == 0 and b.frames == 0, label .. ' created frames after warm-up')
    if b.kb < a.kb then a = b end
    return Record(label, a)
end
local results={}
for _,key in ipairs(pages) do
    results[key]=WarmMeasure('warm-'..key..'-home',function() Click(key); Settle(); Click('home'); Settle() end)
end
local function Reopen()
    mw.env.MSUF_Keybind_ToggleOptions(); Settle()
    mw.env.MSUF_Keybind_ToggleOptions(); Settle()
    assert(mw.win:IsShown())
end
WarmMeasure('close-open-home',Reopen)
for _, key in ipairs(pages) do
    WarmPrepared('switch-home-to-' .. key, function() Click(key); Settle() end, function() Click('home'); Settle() end)
end
Click('home'); Settle()
WarmPrepared('warm-open-home', function() mw.env.MSUF_Keybind_ToggleOptions(); Settle() end,
    function() mw.env.MSUF_Keybind_ToggleOptions(); Settle() end)
-- Suite editor tabs change the visible workspace only. A setting still owns its undo step.
do
    local holder = mw.env.CreateFrame("Frame", nil, mw.win)
    local tabs = { { value = "a", text = "A" }, { value = "b", text = "B" } }
    local current, writes, captures, prepares = "a", 0, 0, 0
    local ctx = { key = "home", refreshers = {}, prepareNativeHistory = function() prepares = prepares + 1 end }
    local function Bind(class, extra)
        local bar = M.Widgets.Segment(holder, "View", tabs, 200)
        M.BindSegment(ctx, bar, function() return current end, function(v) current, writes = v, writes + 1 end,
            M.ControlMeta("home", "suite", "fixture." .. class, class, extra))
        return bar
    end
    local view = Bind("ephemeral", { historyMode = "none" })
    local setting = Bind("setting", { historyScope = false })
    local capture = M.CaptureHistory
    M.CaptureHistory = function(...) captures = captures + 1; return capture(...) end
    Record("view-tab", Measure("view-tab", function() MW.FireScript(view.buttons[2], "OnClick", "LeftButton") end))
    MW.FireScript(view.buttons[2], "OnClick", "LeftButton")
    assert(current == "b" and writes == 1 and prepares == 1, "view switch lost selection or edit finalization")
    assert(captures == 0, "view-only tabs must not capture the profile")
    MW.FireScript(setting.buttons[1], "OnClick", "LeftButton")
    assert(current == "a" and captures == 1 and prepares == 2, "a real segment lost its undo capture")
    M.CaptureHistory = capture
    Settle()
end
-- These are round trips, with real deferred preview work and simulated
-- widget-method calls included. They do not establish a client millisecond target.
-- 343bd63d4, native same-point replacement: Misc 68,430 VM / 14.626 KB /
-- 1,231 widget calls; Colors 782,880 VM / 186.837 KB / 10,928 widget calls. Guard the removed repeated work. The remaining
-- preview/history allocations are explicitly not a zero-allocation claim.
if flavor=='Mainline' then
    assert(results.opt_misc.vm<68000 and results.opt_misc.kb<14,'cached Misc navigation regressed')
    assert(results.opt_colors.kb<80,'cached Colors target rebinding regressed')
end
-- A partial build can be suspended in combat. A direct visit then finishes
-- the very same shell, without a second named window or a stale callback.
do
    local other=MW.Open(root,flavor,{open=false,clientScriptBindings=true,beforeCore=Install})
    local core,menu=other.core,other.M
    other.env.C_AddOns.IsAddOnLoaded=function() return true,true end
    local completed=0
    assert(core.OpenOptionsFromLauncher("search",function() completed=completed+1 end))
    for _=1,1000 do
        if CountRows(menu)>0 or other:RunTimers(1)==0 then break end
    end
    local partial,rows=other.env.MSUF2_Window,CountRows(menu)
    assert(partial and not partial:IsShown() and not menu.frame and rows>0 and Visible(coldSpinner))
    assert(core.Util.InCombat("PLAYER_REGEN_DISABLED"))
    other:RunTimers()
    assert(not Visible(coldSpinner) and CountRows(menu)==rows and not menu.frame and completed==0)
    core.Util.InCombat("PLAYER_REGEN_ENABLED")
    assert(menu.Open("home") and menu.frame==partial and menu.activeKey=="home")
    other:RunTimers()
    assert(completed==0 and menu.navButtons.home and menu.navButtons.profiles)
end
-- Navigation or close while the first page is queued belongs to the player.
for _,action in ipairs({"close","direct","combat","minimize","refused"}) do
    local other=MW.Open(root,flavor,{open=false,clientScriptBindings=true,beforeCore=Install})
    local core,menu=other.core,other.M
    other.env.C_AddOns.IsAddOnLoaded=function() return true,true end
    local completed=0
    assert(core.OpenOptionsFromLauncher("home",function() completed=completed+1 end))
    if action=="direct" then menu.IsMSUFEditModeActive=function() return true end end
    local off, scope = menu.LooksPage.Off, menu.EditorCatalog.Scope
    if action == "refused" then
        menu.LooksPage.Off = function() return true end
        menu.EditorCatalog.Scope = function() error("launcher decoded a disabled editor") end
    end
    WaitForShell(other)
    menu.LooksPage.Off, menu.EditorCatalog.Scope = off, scope
    WaitForVisit(other)
    if action=="direct" then
        local panel=coldSpinner:GetParent()
        assert(panel:GetFrameStrata()==menu.frame:GetFrameStrata() and panel:GetFrameLevel()>menu.frame:GetFrameLevel(),
            "Edit Mode covered the loading indicator before the page opened")
    end
    assert(core.OpenOptionsFromLauncher("home",function() completed=completed+1 end))
    if action=="direct" then assert(menu.Open("search"))
    elseif action=="minimize" then menu.WindowParts.MinimizeSlashMenuWindow(menu.frame,true)
    elseif action=="refused" then core.PublicGlobals.MSUF_OpenStandaloneOptionsWindow=function() return false end
    elseif action=="combat" then assert(core.Util.InCombat("PLAYER_REGEN_DISABLED"))
    else other.env.MSUF_Keybind_ToggleOptions() end
    other:RunTimers()
    assert(completed==0 and not Visible(coldSpinner), "stale launcher took over an interrupted visit")
    if action=="direct" then assert(menu.frame:IsShown() and menu.activeKey=="search")
    elseif action=="minimize" then
        assert(menu.minimizedBar:IsShown() and not menu.frame:IsShown())
        menu.RestoreMinimizedSlashMenu()
        other:RunTimers()
        assert(menu.frame:IsShown() and menu.activeKey=="home" and not menu.minimizedBar:IsShown())
    else assert(not menu.frame:IsShown() and not menu.activeKey) end
end
-- Options may already be loaded when the launcher builds its first
-- window. Combat in the gap cancels the link and its completion callback.
do
    local other=MW.Open(root,flavor,{open=false,clientScriptBindings=true,beforeCore=Install})
    local core,menu=other.core,other.M
    other.env.C_AddOns.IsAddOnLoaded=function() return true,true end
    local completed=0
    local function Done() completed=completed+1 end
    core.ExportPublic("MSUF_EM2_MenuFocusRequest",{explicit=true,pageKey="home"})
    assert(core.OpenOptionsFromLauncher("home",Done))
    assert(not menu.frame and Visible(coldSpinner), "preloaded first open built inside the click")
    WaitForShell(other)
    assert(core.Util.InCombat("PLAYER_REGEN_DISABLED"))
    other:RunTimers()
    assert(not Visible(coldSpinner), "combat left the native spinner running")
    assert(not menu.frame:IsShown() and not menu.activeKey and completed==0
        and not core.PublicGlobals.MSUF_EM2_MenuFocusRequest,"combat leaked an open, page, callback or focus request")
    core.Util.InCombat("PLAYER_REGEN_ENABLED")
    core.OpenOptionsFromLauncher("home",Done)
    assert(menu.frame:IsShown() and menu.activeKey=="home" and completed==1,"a prepared window must open immediately on retry")
    other:RunTimers()
    assert(completed==1,"a cancelled callback survived the retry")
end
-- A newer direct menu visit can arrive between shell creation and Show.
-- Even if it closed again, the old launcher must not reopen over it.
do
    local other=MW.Open(root,flavor,{open=false,clientScriptBindings=true,beforeCore=Install})
    local core,menu=other.core,other.M
    other.env.C_AddOns.IsAddOnLoaded=function() return true,true end
    local completed=0
    local function Done() completed=completed+1 end
    assert(core.OpenOptionsFromLauncher("home",Done))
    WaitForShell(other)
    assert(menu.Open("home"))
    menu.HideSlashMenuAndMinibar(menu.frame)
    other:RunTimers()
    assert(not menu.frame:IsShown() and completed==0,"pending launcher revived a closed menu visit")
end
-- An explicit replacement after a direct visit belongs to the new session.
do
    local other=MW.Open(root,flavor,{open=false,clientScriptBindings=true,beforeCore=Install})
    local core,menu=other.core,other.M
    other.env.C_AddOns.IsAddOnLoaded=function() return true,true end
    local completed=0
    assert(core.OpenOptionsFromLauncher("home",function() error("stale callback ran") end))
    WaitForShell(other)
    assert(menu.Open("home"))
    menu.HideSlashMenuAndMinibar(menu.frame)
    assert(core.OpenOptionsFromLauncher("search",function() completed=completed+1 end))
    other:RunTimers()
    assert(completed==1 and menu.frame:IsShown() and menu.activeKey=="search", "new visit inherited a stale session")
end
-- A raised client callback ends its turn. The next click must be usable.
do
    local other=MW.Open(root,flavor,{open=false,clientScriptBindings=true,beforeCore=Install})
    local core,menu=other.core,other.M
    local ready,errors=false,0
    other.env.C_AddOns.IsAddOnLoaded=function() return ready,ready end
    local function Raise() error("injected first-open error") end
    other.env.C_AddOns.LoadAddOn=Raise
    core.PublicGlobals.MSUF_EnsureAddonLoaded=Raise
    local runEach=core.RunEach
    core.RunEach=function(list,fn,...)
        local ok,why=pcall(runEach,list,fn,...)
        if not ok then
            assert(why:find("injected first-open error",1,true),why)
            errors=errors+1
        end
    end
    local function Failed(count)
        assert(core.OpenOptionsFromLauncher("home"))
        other:RunTimers()
        assert(errors==count and not Visible(coldSpinner), "error left a stuck spinner or blocked retry")
    end
    Failed(1)
    Failed(2)
    ready=true
    local prepare=menu.PrepareLauncherWindow
    menu.PrepareLauncherWindow=Raise
    Failed(3)
    menu.PrepareLauncherWindow=prepare
    local register,rows=menu.RegisterMenuChromeControl,0
    menu.RegisterMenuChromeControl=function(button,id,...)
        if errors==3 and id=="toolbar.page-back" then Raise() end
        if id:match("^navigation%.") then
            rows=rows+1
            if rows==3 then Raise() end
        end
        return register(button,id,...)
    end
    Failed(4)
    Failed(5)
    menu.RegisterMenuChromeControl=register
    local open=core.PublicGlobals.MSUF_OpenStandaloneOptionsWindow
    core.PublicGlobals.MSUF_OpenStandaloneOptionsWindow=Raise
    Failed(6)
    core.PublicGlobals.MSUF_OpenStandaloneOptionsWindow=open
    assert(not menu.frame:IsShown())
    core.OpenOptionsFromLauncher("home")
    assert(menu.frame:IsShown() and #menu.nav._msuf2NavCreated==#menu.navItems)
end
-- First slash search with Options preloaded shares the pending launcher.
do
    local other=MW.Open(root,flavor,{open=false,clientScriptBindings=true,beforeCore=Install})
    local core,menu=other.core,other.M
    other.env.C_AddOns.IsAddOnLoaded=function() return true,true end
    local slash=other.env.SlashCmdList
    slash.MSUF2OPTIONS("search player")
    assert(not menu.frame and Visible(coldSpinner), "first search built before the indicator")
    local spinner=coldSpinner
    slash.MSUFOPTIONS("")
    slash.MSUF2OPTIONS("find player")
    WaitForShell(other)
    assert(spinner==coldSpinner and Visible(spinner), "slash requests replaced or lost the spinner")
    other:RunTimers()
    assert(menu.frame:IsShown() and menu.activeKey=="search" and not Visible(spinner), "latest slash search did not settle")
end
-- Suite consumers can also build a standalone rail and use its buttons immediately.
do
    local rail = mw.env.CreateFrame("Frame", nil, mw.env.UIParent)
    rail:SetSize(240, 800)
    M.BuildNavRail(rail)
    assert(rail._msuf2NavCreated and M.navButtons.home and M.navButtons.opt_colors,
        "a direct navigation build returned before its buttons were ready")
    M.UpdateNav("opt_colors")
    assert(M.navButtons.opt_colors._msuf2SelectionMotion.driver, "standalone selection motion was not installed")
end
print('menu_navigation_cost_smoke: ok '..flavor)
