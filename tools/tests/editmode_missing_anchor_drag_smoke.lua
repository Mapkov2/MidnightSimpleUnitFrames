-- Dragging a unit frame whose anchor window is away saves only the way it was dragged, as the arrow keys do.
--   lua5.1 tools/tests/editmode_missing_anchor_drag_smoke.lua <repoRoot> <flavor>
-- Another add-on's window holds the target. Logins with and without it, real mover scripts and the real drag ticker.
local root, client = (arg[1] or "."):gsub("/$", ""), arg[2] or "Mainline"
local UISCALE, FSCALE, PT, RPT
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local P = { CENTER={.5,.5}, TOP={.5,1}, BOTTOM={.5,0}, LEFT={0,.5}, RIGHT={1,.5},
  TOPLEFT={0,1}, TOPRIGHT={1,1}, BOTTOMLEFT={0,0}, BOTTOMRIGHT={1,0} }
local function Copy(t) if type(t)~="table" then return t end local o={} for k,v in pairs(t) do o[k]=Copy(v) end return o end

-- one "session" (login): saved = SavedVariables of the previous one
local function Login(saved, windowExists, setup)
  local w = World.New(root, client)
  local env, core = w.env, w.core
  for _, n in ipairs({ "SetNumeric","SetTextInsets","SetMaxLetters","SetCursorPosition","HighlightText","SetAutoFocus" }) do
    w.widgets.Methods[n] = w.widgets.Methods[n] or function() end end
  w.widgets.Methods.HasFocus = w.widgets.Methods.HasFocus or function(s) return s.focused == true end
  env.TotemFrame = false; env.MAX_BOSS_FRAMES = 5
  env.UnitExists = function() return true end
  env.UnitIsConnected = function() return true end
  env.UnitHealth = function() return 800 end
  env.UnitHealthMax = function() return 1000 end
  env.UnitHealthPercent = function() return 80 end
  env.UnitPower = function() return 50 end
  env.UnitPowerMax = function() return 100 end
  env.UnitPowerPercent = function() return 50 end
  env.GetPhysicalScreenSize = function() return 2560, 1440 end
  env.C_PetInfo = { GetPetHappiness = function() return 3, 1.25, 0 end }
  env.IsShiftKeyDown = function() return false end
  env.IsControlKeyDown = function() return false end
  env.IsAltKeyDown = function() return false end
  env.IsModifierKeyDown = function() return false end
  env.OtherAddonWindow = false              -- false = global does not exist
  -- MSUF captures CreateFrame at load: wrap it before Boot, real geometry is switched on after it
  local create, nativeHook = env.CreateFrame, nil
  env.CreateFrame = function(...) local fr = create(...); if nativeHook then nativeHook(fr) end; return fr end
  w:Boot()
  local f = w:FirstFailure(); assert(not f, f and (f.file..": "..f.message))
  for _, u in ipairs(core.UF.unitOrder) do env[core.UF.FrameName(u)] = false end
  if saved then env.MSUF_DB, env.MSUF_GlobalDB = Copy(saved.MSUF_DB), Copy(saved.MSUF_GlobalDB) end
  local function Public(n) return core.PublicGlobals and core.PublicGlobals[n] or env[n] end
  Public("MSUF_InitProfiles")()
  local db = env.MSUF_DB
  local ui = env.UIParent
  ui.GetWidth=function(s) return 1366/UISCALE end
  ui.GetHeight=function(s) return 768/UISCALE end
  ui.scale = UISCALE
  ui.GetLeft=function() return 0 end; ui.GetBottom=function() return 0 end
  ui.GetRight=function(s) return s:GetWidth() end; ui.GetTop=function(s) return s:GetHeight() end
  ui.GetCenter=function(s) return s:GetWidth()/2, s:GetHeight()/2 end
  ui.GetRect=function(s) return 0,0,s:GetWidth(),s:GetHeight() end
  -- native geometry: rect follows from the anchor, in the region's own scale
  local function Center(s)
    if type(s.allPoints)=="table" then
      local x,y=s.allPoints:GetCenter(); if not x then return end
      local k=s.allPoints:GetEffectiveScale()/s:GetEffectiveScale(); return x*k,y*k end
    local p,a,rp,x,y=s:GetPoint(); if not p then return end
    a=a or s:GetParent()
    local own,rel,sc,as=P[p],P[rp],s:GetEffectiveScale(),a:GetEffectiveScale()
    local l,b=a:GetLeft(),a:GetBottom(); if not l or not b then return end
    return (l+a:GetWidth()*rel[1])*as/sc+x+(.5-own[1])*s:GetWidth(), (b+a:GetHeight()*rel[2])*as/sc+y+(.5-own[2])*s:GetHeight()
  end
  local function Native(r)
    r.GetCenter=Center
    r.GetWidth=function(s) local t=s.allPoints if type(t)=="table" then return t:GetWidth()*t:GetEffectiveScale()/s:GetEffectiveScale() end return s.width end
    r.GetHeight=function(s) local t=s.allPoints if type(t)=="table" then return t:GetHeight()*t:GetEffectiveScale()/s:GetEffectiveScale() end return s.height end
    r.GetLeft=function(s) local x=s:GetCenter() return x and x-s:GetWidth()/2 end
    r.GetRight=function(s) local x=s:GetCenter() return x and x+s:GetWidth()/2 end
    r.GetBottom=function(s) local _,y=s:GetCenter() return y and y-s:GetHeight()/2 end
    r.GetTop=function(s) local _,y=s:GetCenter() return y and y+s:GetHeight()/2 end
    r.GetRect=function(s) local l=s:GetLeft() if not l then return end return l,s:GetBottom(),s:GetWidth(),s:GetHeight() end
  end
  -- every frame created from here on, including MSUF's anchor proxies, has real geometry
  nativeHook = Native
  local S = { w=w, env=env, core=core, db=db, Native=Native, Public=Public }
  function S.Window()
    local x = env.CreateFrame("Frame","OtherAddonWindow",ui); x:SetSize(300,100)
    x:SetPoint("CENTER",ui,"CENTER",220,40); env.OtherAddonWindow = x
  end
  if windowExists then S.Window() end
  if setup then setup(db) end
  core.UF.Factory.SpawnAll()
  S.frame = core.UF.frames.target
  Native(S.frame)
  core.UF.Config.Refresh(); core.UF.Factory.ForceReanchor("target"); w.widgets:RunTimers()
  function S.Pos() -- centre of Target relative to screen centre, in UIParent units
    local x,y=S.frame:GetCenter(); local k=S.frame:GetEffectiveScale()/ui:GetEffectiveScale(); local ux,uy=ui:GetCenter()
    return x*k-ux, y*k-uy end
  function S.EnterEdit()
    S.EM2 = core.EditModeController or Public("MSUF_EM2")
    S.EM2.Registry.Get("target").getMoverBounds=function()
      local x,y=S.frame:GetCenter(); local k=S.frame:GetEffectiveScale()/ui:GetEffectiveScale(); x,y=x*k,y*k
      local hw,hh=S.frame:GetWidth()*k/2,S.frame:GetHeight()*k/2; return x-hw,x+hw,y+hh,y-hh end
    assert(S.EM2.State.Enter("target")); w.widgets:RunTimers()
    S.EM2.Movers.SyncKey("target"); return S.EM2.Movers.Get("target")
  end
  function S.Drag(dx,dy) -- real mover scripts + real ticker OnUpdate; dx/dy in UIParent units
    local m=S.EnterEdit(); Native(m); S.EM2.Movers.SyncKey("target")
    local cx,cy=m:GetCenter(); local k=m:GetEffectiveScale(); cx,cy=cx*k,cy*k
    local down=true
    env.GetCursorPosition=function() return cx,cy end
    env.IsMouseButtonDown=function() return down end
    m:GetScript("OnMouseDown")(m,"LeftButton"); m:GetScript("OnDragStart")(m,"LeftButton")
    assert(S.EM2.Ticker.IsDragging(),"drag not started")
    local t; for _,c in ipairs(w.widgets.frames) do if c.frameName=="MSUF_EM2_TickerFrame" then t=c end end
    for _=1,5 do cx,cy=cx+dx*UISCALE/5,cy+dy*UISCALE/5; t:GetScript("OnUpdate")(t,.016) end
    down=false; m:GetScript("OnMouseUp")(m,"LeftButton")
    if S.EM2.Ticker.IsDragging() then t:GetScript("OnUpdate")(t,.016) end
    w.widgets:RunTimers()
  end
  function S.Arrows(dx,dy) -- the click buttons behind the arrow keys
    S.EnterEdit(); S.EM2.State.SetUnitKey("target")
    local function B(n) for _,c in ipairs(w.widgets.frames) do if c.frameName==n then return c end end end
    for _=1,dx do local b=B("MSUF_EM2_NudgeRIGHT"); b:GetScript("OnClick")(b) end
    for _=1,dy do local b=B("MSUF_EM2_NudgeUP"); b:GetScript("OnClick")(b) end
    w.widgets:RunTimers()
  end
  function S.Exit() S.EM2.State.Exit(); w.widgets:RunTimers() end
  function S.Saved() return { MSUF_DB=env.MSUF_DB, MSUF_GlobalDB=env.MSUF_GlobalDB } end
  return S
end
local function Setup(db)
  db.general.anchorToCooldown, db.general.anchorName = false, "UIParent"
  db.general.msufUiScale, db.general.editModeSnapEnabled = FSCALE, false
  db.general.UIScale = { Enabled=false, Scale=1 }
  local t=db.target
  t.enabled,t.width,t.height=true,220,30
  t.anchorFrameName,t.anchorToUnitframe="OtherAddonWindow","GLOBAL"   -- what Attach to > Pick stores
  t.point,t.relativePoint,t.offsetX,t.offsetY,t.screenPositionMode=PT,RPT,10,-60,nil
end
local function Run(what, move, missing, sameSession)
  local s = Login(nil, true, Setup)
  local x0, y0 = s.Pos()
  if missing then
    s = Login(s.Saved(), false)
    local x, y = s.Pos()
    assert(s.frame._msufMissingAnchorName and math.abs(x - x0) < 0.1 and math.abs(y - y0) < 0.1, "the fixture lost the cached place")
  end
  s[move](25, 15)
  local mx, my = s.Pos()
  s.Exit()
  if sameSession then
    s.Window()
    s.env.IsAddOnLoaded = function() return true end
    s.w:FireEvent("ADDON_LOADED", "OtherAddon", false)
    s.w.widgets:RunTimers()
  else
    s = Login(s.Saved(), true)
  end
  local x, y = s.Pos()
  local where = ("%s, %s, UI scale %s, frame scale %s, %s to %s: "):format(client, what, UISCALE, FSCALE, PT, RPT)
  -- Offsets are whole units of the scaled frame.
  local tolerance = 0.5 * FSCALE / UISCALE + 0.6
  assert(math.abs(mx - x0 - 25) <= tolerance and math.abs(my - y0 - 15) <= tolerance, where .. "the frame did not follow the pointer")
  assert(math.abs(x - x0 - 25) <= tolerance and math.abs(y - y0 - 15) <= tolerance,
    ("%sback with the window it moved %.1f / %.1f instead of 25 / 15"):format(where, x - x0, y - y0))
end
for _, case in ipairs({ { 1, 1, "CENTER", "CENTER" }, { 0.8, 1.3, "TOPLEFT", "BOTTOMRIGHT" } }) do
  UISCALE, FSCALE, PT, RPT = case[1], case[2], case[3], case[4]
  Run("dragged with the window", "Drag", false)
  Run("dragged without the window, next login", "Drag", true)
  Run("dragged without the window, same session", "Drag", true, true)
  Run("arrow keys without the window", "Arrows", true)
end
print("PASS " .. client .. ": a drag without its anchor window keeps the offset")
