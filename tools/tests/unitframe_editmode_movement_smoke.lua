-- Unit-frame drags preserve the visible cursor contract across anchor resolution,
-- runtime refresh, snapping and UI/frame scale changes. Real Mainline/Forever load graphs.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, arg[2] or "Forever")
local env, core = world.env, world.core
local inRaid, raidSize = false, 10
env.IsInRaid = function() return inRaid end
env.IsInGroup = function() return inRaid end
env.GetNumGroupMembers = function() return inRaid and raidSize or 0 end
env.GetRaidRosterInfo = function(index)
    if not inRaid or index > raidSize then return nil end
    return "Member" .. index, 0, math.floor((index - 1) / 5) + 1, 60, "WARRIOR", "WARRIOR", "zone", true, false, nil, nil, "DAMAGER"
end
-- Native EditBoxes fire focus loss synchronously when ClearFocus is called.
for _, name in ipairs({ "EnableKeyboard", "SetPropagateKeyboardInput", "SetNumeric", "SetTextInsets",
    "SetMaxLetters", "SetCursorPosition", "HighlightText", "SetAutoFocus" }) do
    world.widgets.Methods[name] = function() end
end
world.widgets.Methods.HasFocus = function(self) return self.focused == true end
world.widgets.Methods.ClearFocus = function(self)
    local focused = self.focused
    self.focused = false
    local callback = self:GetScript("OnEditFocusLost")
    if focused and callback then callback(self) end
end
env.MAX_BOSS_FRAMES = 5
env.TotemFrame = false
env.UnitClass = function() return "Hunter", "HUNTER", 3 end
env.UnitExists = function() return true end
env.UnitIsConnected = function() return true end
env.UnitHealth = function() return 800 end
env.UnitHealthMax = function() return 1000 end
env.UnitHealthPercent = function() return 80 end
env.UnitPower = function() return 50 end
env.UnitPowerMax = function() return 100 end
env.UnitPowerPercent = function() return 50 end
env.UnitLevel = function() return 60 end
env.AbbreviateLargeNumbers = tostring
env.AbbreviateNumbers = tostring
env.BreakUpLargeNumbers = tostring
local physicalHeight = 1440
env.GetPhysicalScreenSize = function() return 2560, physicalHeight end
env.C_PetInfo = { GetPetHappiness = function() return 3, 1.25, 0 end }
local focusCreations = 0
local createFrame = env.CreateFrame
env.CreateFrame = function(kind, name, ...)
    if name == "MSUF_FocusCastbarPreview" then focusCreations = focusCreations + 1 end
    local frame = createFrame(kind, name, ...)
    if name == "MSUF_ClassPowerContainer" then env[name] = frame end
    return frame
end
if arg[2] == "Mists" then
    env.UnitClass = function() return "Druid", "DRUID", 11 end
    env.GetSpecialization = function() return 2 end
    env.GetShapeshiftFormID = function() return nil end
    env.UnitHasVehicleUI = function() return false end
    env.UnitInVehicle = function() return false end
    env.PlayerVehicleHasComboPoints = function() return false end
    env.UnitPowerType = function() return 0, "MANA" end
end
world:Boot()
local failure = world:FirstFailure()
assert(not failure, failure and failure.message)
local function Public(name)
    return core.PublicGlobals and core.PublicGlobals[name] or env[name]
end
-- The generic boot fixture treats unknown native globals as callable tables.
-- Unit-frame names use the full addon prefix, so mark their absence explicitly.
for _, unit in ipairs(core.UF.unitOrder) do env[core.UF.FrameName(unit)] = false end
Public("MSUF_InitProfiles")()
local db = env.MSUF_DB
db.general.anchorToCooldown, db.general.anchorName = false, "UIParent"
db.general.msufUiScale, db.general.editModeSnapEnabled = 1, false
db.general.UIScale = { Enabled = false, Scale = 1 }
local ui = env.UIParent
ui.width, ui.height, ui.scale = 1366, 768, 1
ui.left, ui.bottom = 0, 0
ui.GetWidth=function(self) return 1366/self:GetScale() end
ui.GetHeight=function(self) return 768/self:GetScale() end
ui.GetLeft=function() return 0 end
ui.GetBottom=function() return 0 end
ui.GetRight=function(self) return self:GetWidth() end
ui.GetTop=function(self) return self:GetHeight() end
ui.GetCenter=function(self) return self:GetWidth()/2,self:GetHeight()/2 end
local UNIT_KEYS = {}
local hasBoss, hasFocus = core.Client.SupportsUnit("boss1"), core.Client.SupportsUnit("focus")
for _, key in ipairs({ "player", "target", "focus", "pet", "pettarget", "targettarget", "focustarget", "boss" }) do
    if core.Client.SupportsUnit(key == "boss" and "boss1" or key) then UNIT_KEYS[#UNIT_KEYS + 1] = key end
end
local expected = ({ Vanilla = 5, TBC = 7 })[arg[2]] or 8
assert(#UNIT_KEYS == expected, "unexpected supported unit count")
local focusCase = hasFocus and "focus" or "target"
for _,key in ipairs(UNIT_KEYS) do
 local settings=db[key]
 settings.enabled,settings.width,settings.height=true,220,30
 settings.offsetX,settings.offsetY=-200,-80
 settings.anchorToUnitframe,settings.anchorFrameName='GLOBAL',nil
 settings.screenPositionMode=nil
end
local conf = db.pet
core.UF.Factory.SpawnAll()
local frame = assert(core.UF.frames.pet)
local EM2 = core.EditModeController or Public("MSUF_EM2")
local POINTS = { CENTER = { .5, .5 }, TOP = { .5, 1 }, BOTTOM = { .5, 0 }, LEFT = { 0, .5 }, RIGHT = { 1, .5 },
    TOPLEFT = { 0, 1 }, TOPRIGHT = { 1, 1 }, BOTTOMLEFT = { 0, 0 }, BOTTOMRIGHT = { 1, 0 } }

-- Model the native distinction: raw anchor points remain unchanged while a
-- clamped frame reports its actual visible rectangle in its own scale units.
local function NativeCenter(self)
    if type(self.allPoints) == "table" then
        local target = self.allPoints
        local x, y = target:GetCenter()
        if x==nil or y==nil then return nil,nil end
        local factor = target:GetEffectiveScale() / self:GetEffectiveScale()
        return x * factor, y * factor
    end
    local point, anchor, relativePoint, x, y = self:GetPoint()
    if not point then return 0, 0 end
    anchor = anchor or self:GetParent()
    local own, relative = assert(POINTS[point]), assert(POINTS[relativePoint])
    local scale, anchorScale = self:GetEffectiveScale(), anchor:GetEffectiveScale()
    local left,bottom=anchor:GetLeft(),anchor:GetBottom()
    if left==nil or bottom==nil then return nil,nil end
    local ax = left + anchor:GetWidth() * relative[1]
    local ay = bottom + anchor:GetHeight() * relative[2]
    local cx = ax * anchorScale / scale + (x or 0) + (.5 - own[1]) * self:GetWidth()
    local cy = ay * anchorScale / scale + (y or 0) + (.5 - own[2]) * self:GetHeight()
    if self.clampedToScreen then
        local halfW, halfH = self:GetWidth() / 2, self:GetHeight() / 2
        local screenW, screenH = ui:GetWidth() * ui:GetEffectiveScale() / scale, ui:GetHeight() * ui:GetEffectiveScale() / scale
        cx = math.max(halfW, math.min(screenW - halfW, cx))
        cy = math.max(halfH, math.min(screenH - halfH, cy))
    end
    return cx, cy
end
local function NativeGeometry(region)
    region.GetCenter = NativeCenter
    region.GetWidth = function(self)
        local target = self.allPoints
        if type(target) == "table" then return target:GetWidth() * target:GetEffectiveScale() / self:GetEffectiveScale() end
        return self.width
    end
    region.GetHeight = function(self)
        local target = self.allPoints
        if type(target) == "table" then return target:GetHeight() * target:GetEffectiveScale() / self:GetEffectiveScale() end
        return self.height
    end
    region.GetLeft = function(self) local x=self:GetCenter(); return x and x-self:GetWidth()/2 end
    region.GetRight = function(self) local x=self:GetCenter(); return x and x+self:GetWidth()/2 end
    region.GetBottom = function(self) local _,y=self:GetCenter(); return y and y-self:GetHeight()/2 end
    region.GetTop = function(self) local _,y=self:GetCenter(); return y and y+self:GetHeight()/2 end
    region.GetRect = function(self) return self:GetLeft(),self:GetBottom(),self:GetWidth(),self:GetHeight() end
end
NativeGeometry(frame)
local function CenterUI(region)
    local x, y = region:GetCenter()
    if x==nil or y==nil then return nil,nil end
    local factor = region:GetEffectiveScale() / ui:GetEffectiveScale()
    return x * factor, y * factor
end
local function RootBounds()
    local x, y = CenterUI(frame)
    local factor = frame:GetEffectiveScale() / ui:GetEffectiveScale()
    local halfW, halfH = frame:GetWidth() * factor / 2, frame:GetHeight() * factor / 2
    return x - halfW, x + halfW, y + halfH, y - halfH
end

local function UnitToken(key) return key == "boss" and "boss1" or key end
for _,key in ipairs(UNIT_KEYS) do
    local button=assert(core.UF.frames[UnitToken(key)], key .. " frame missing")
    NativeGeometry(button)
    local registry=assert(EM2.Registry.Get(key), key .. " mover registry missing")
    registry.getMoverBounds=function()
        local x,y=CenterUI(button)
        if x==nil or y==nil then return nil end
        local factor=button:GetEffectiveScale()/ui:GetEffectiveScale()
        return x-button:GetWidth()*factor/2,x+button:GetWidth()*factor/2,
            y+button:GetHeight()*factor/2,y-button:GetHeight()*factor/2
    end
end
if hasBoss then for index=2,5 do NativeGeometry(assert(core.UF.frames["boss"..index])) end end
assert(EM2.State.Enter("player"))
world.widgets:RunTimers()
for _,key in ipairs(UNIT_KEYS) do NativeGeometry(assert(EM2.Movers.Get(key), key .. " mover missing")) end
local cursorX,cursorY,mouseDown=0,0,true
env.GetCursorPosition=function() return cursorX,cursorY end
env.IsMouseButtonDown=function() return mouseDown end
local ticker
for _,candidate in ipairs(world.widgets.frames) do
    if candidate.frameName=="MSUF_EM2_TickerFrame" then ticker=candidate end
end
assert(ticker,"ticker missing")
local failures,checks={},0
local function Check(ok,message)
    checks=checks+1
    if not ok then failures[#failures+1]=message end
end
-- Measure the target, independent of popup zoom and the readout's pixel helper.
local function CheckScreenSize(popup, region, label)
    local scale = region:GetEffectiveScale() * physicalHeight / 768
    local width = math.floor(region:GetWidth() * scale + 0.5)
    local height = math.floor(region:GetHeight() * scale + 0.5)
    local text = popup.screenSizeText
    if width == tonumber(popup.wBox:GetText()) and height == tonumber(popup.hBox:GetText()) then
        Check(text and not text:IsShown(), label .. ": redundant pixel size duplicates the two input fields")
        return
    end
    local expected = ("%d × %d px"):format(width, height)
    Check(text and text:IsShown() and text:GetText():find(expected, 1, true),
        label .. ": expected " .. expected .. ", got " .. tostring(text and text:GetText()))
end
local function Near(a,b) return math.abs(a-b)<=1.2 end
local function Physical(region)
    local x,y=region:GetCenter()
    local scale=region:GetEffectiveScale()
    return x and x*scale or math.huge,y and y*scale or math.huge
end
local external=env.CreateFrame("Frame","MovementGlobalAnchor",ui)
external:SetSize(300,100)
external:SetPoint("CENTER",ui,"CENTER",280,120)
NativeGeometry(external)
env.MovementGlobalAnchor=external
local rectless=env.CreateFrame("Frame","MovementRectlessAnchor",ui)
for _,method in ipairs({"GetCenter","GetLeft","GetRight","GetTop","GetBottom"}) do
    rectless[method]=function() return nil,nil end
end
local replacement=env.CreateFrame("Frame","MovementReplacementAnchor",ui)
replacement:SetSize(300,100)
replacement:SetPoint("CENTER",ui,"CENTER",280,330)
NativeGeometry(replacement)
local cases={}
for _,key in ipairs(UNIT_KEYS) do
    cases[#cases+1]={name=key.." provider returns after release",key=key,movingAnchor=true,vanishAtRelease=true,returnAfterRelease=true}
    for _,transition in ipairs({"recoverAtRelease","replaceAtRelease","moveAtRelease","loseAtRelease"}) do
        local case={name=key.." held stop "..transition,key=key,stopHeld=true}
        case[transition]=true
        case.missingAnchor=transition=="recoverAtRelease"
        case.movingAnchor=not case.missingAnchor
        cases[#cases+1]=case
    end
end
for _,key in ipairs(UNIT_KEYS) do
    cases[#cases+1]={name=key.." missing anchor recovers at release",key=key,missingAnchor=true,recoverAtRelease=true}
    cases[#cases+1]={name=key.." anchor replaced at release",key=key,movingAnchor=true,replaceAtRelease=true}
    cases[#cases+1]={name=key.." anchor moves after last tick",key=key,movingAnchor=true,moveAtRelease=true}
    cases[#cases+1]={name=key.." anchor loses rect after last tick",key=key,movingAnchor=true,loseAtRelease=true}
end
for _,key in ipairs(UNIT_KEYS) do
    for _,transition in ipairs({"recoverAtRelease","replaceAtRelease","moveAtRelease","loseAtRelease"}) do
        local case={name=key.." external shell "..transition,key=key,externalShell=true}
        case[transition]=true
        case.missingAnchor=transition=="recoverAtRelease"
        case.movingAnchor=not case.missingAnchor
        cases[#cases+1]=case
    end
end
for index,key in ipairs(UNIT_KEYS) do
    cases[#cases+1]={name=key .. " preset snap/runtime refresh",key=key,snap=true,
        uiScale=index%2==0 and .8 or 1,frameScale=index%3==0 and 1.25 or (index%3==1 and .8 or 1)}
end
for _,key in ipairs(UNIT_KEYS) do
    if key ~= "boss" then
        cases[#cases+1]={name=key .. " explicit UIParent under global custom anchor",key=key,explicitUI=true}
    end
end
cases[#cases+1]={name="UI scale changes during ordinary drag",key="pet",changeUI=.8}
cases[#cases+1]={name="frame scale changes during ordinary drag",key="player",changeFrame=1.25}
cases[#cases+1]={name="both scales change with non-center points",key="target",changeUI=.8,changeFrame=1.25,
    point="RIGHT",relativePoint="CENTER"}
if hasBoss then
    cases[#cases+1]={name="boss stack changes scale during drag",key="boss",changeUI=.8,changeFrame=1.25}
end
cases[#cases+1]={name="moving custom anchor during drag",key="pet",movingAnchor=true}
cases[#cases+1]={name="legacy UI_Parent alias",key=focusCase,explicitUI=true,alias=true}
cases[#cases+1]={name="hidden geometric custom provider",key="pet",hiddenAnchor=true}
cases[#cases+1]={name="missing provider cached position",key="pet",missingAnchor=true}
cases[#cases+1]={name="Essential cooldown edge margins",key="player",cooldown=true}
cases[#cases+1]={name="rectless replacement provider",key="pet",rectlessAnchor=true}
cases[#cases+1]={name="sparse legacy x/y offsets",key=focusCase,sparse=true}
cases[#cases+1]={name="provider disappears mid-drag",key="pet",movingAnchor=true,disappears=true}
cases[#cases+1]={name="provider loses geometry mid-drag",key="pet",movingAnchor=true,losesGeometry=true}
cases[#cases+1]={name="provider recovers geometry mid-drag",key="pet",movingAnchor=true,losesGeometry=true,recovers=true}
cases[#cases+1]={name="held missing-anchor drag Stop(true)",key="pet",missingAnchor=true,stopHeld=true}
for _,key in ipairs(UNIT_KEYS) do
    cases[#cases+1]={name=key.." cooldown provider replaced at release",key=key,cooldown=true,replaceAtRelease=true}
end
cases[#cases+1]={name="scaled corner anchor replaced",key="player",movingAnchor=true,replaceAtRelease=true,
    uiScale=.8,frameScale=1.25,point="BOTTOMRIGHT",relativePoint="TOPLEFT"}
cases[#cases+1]={name="scaled rectless anchor at release",key="pet",movingAnchor=true,loseAtRelease=true,
    uiScale=.8,frameScale=.8,point="RIGHT",relativePoint="BOTTOMLEFT"}
cases[#cases+1]={name="compiled anchor points change at release",key=focusCase,movingAnchor=true,pointsAtRelease=true}
for _,case in ipairs(cases) do
    local key=case.key
    NativeGeometry(external)
    env.MovementGlobalAnchor=external
    env.EssentialCooldownViewer=case.cooldown and external or false
    external:ClearAllPoints()
    external:SetPoint("CENTER",ui,"CENTER",280,120)
    external:SetShown(not case.hiddenAnchor)
    conf=db[key]
    frame=core.UF.frames[UnitToken(key)]
    ui:SetScale(case.uiScale or 1)
    for _,token in ipairs(key=="boss" and {"boss1","boss2","boss3","boss4","boss5"} or {key}) do
        core.UF.frames[token]:SetScale(case.frameScale or 1)
    end
    db.general.anchorToCooldown=false
    db.general.anchorName=case.explicitUI and "MovementGlobalAnchor" or "UIParent"
    db.general.editModeSnapEnabled=case.snap==true
    db.general.editModeGridEnabled=true
    db.general.editModeGridStep=36
    db.general.editModeSnapModeGrid=true
    db.general.editModeSnapMode="grid"
    db.general.editModeSnapToGrid=false
    conf.point,conf.relativePoint=case.point or "CENTER",case.relativePoint or "CENTER"
    conf.anchorFrameName=case.explicitUI and (case.alias and "UI_Parent" or "UIParent")
        or (case.cooldown and "EssentialCooldownViewer")
        or ((case.movingAnchor or case.hiddenAnchor or case.missingAnchor or case.rectlessAnchor) and "MovementGlobalAnchor" or nil)
    conf.anchorToUnitframe="GLOBAL"
    conf.offsetX,conf.offsetY=-200,-80
    conf.x,conf.y=nil,nil
    if case.sparse then conf.x,conf.y=-200,-80; conf.offsetX,conf.offsetY=nil,nil end
    conf.screenPositionMode=nil
    for _,token in ipairs(core.UF.UnitsForConfigKey(key)) do core.UF.Config.RefreshUnit(token) end
    core.UF.Factory.ForceReanchor(key)
    local _,nativeAnchor=frame:GetPoint()
    if nativeAnchor and nativeAnchor._msufUnitExternalAnchorProxy==true then
        NativeGeometry(nativeAnchor)
        core.UF.Factory.ForceReanchor(key)
    end
    if case.rectlessAnchor then
        env.MovementGlobalAnchor=rectless
        core.UF.Factory.ForceReanchor(key)
    end
    if case.missingAnchor then
        env.MovementGlobalAnchor=false
        core.UF.Factory.ForceReanchor(key)
        Check(frame._msufLoadedFromScreenCache==true,case.name .. ": missing provider did not restore its saved screen position")
    end
    EM2.Movers.SyncKey(key)
    local mover=EM2.Movers.Get(key)
    cursorX,cursorY=Physical(mover)
    mouseDown=true
    local externalDrag
    if case.externalShell then
        externalDrag=EM2.Ticker.BeginExternalDrag(mover,key,EM2.Registry.Get(key))
        Check(externalDrag~=nil,case.name .. ": external drag rejected")
    else
        Check(mover:GetScript("OnMouseDown")(mover,"LeftButton")==true,case.name .. ": drag rejected")
        mover:GetScript("OnDragStart")(mover,"LeftButton")
    end
    local firstX,firstY=Physical(frame)
    local stack={}
    if key=="boss" then
        for index=1,5 do local x,y=Physical(core.UF.frames["boss"..index]);stack[index]={x,y} end
    end
    for step=1,3 do
        if step==3 and case.recovers then NativeGeometry(external) end
        if step==2 then
            if case.disappears then env.MovementGlobalAnchor=false end
            if case.losesGeometry then
                for _,method in ipairs({"GetCenter","GetLeft","GetRight","GetTop","GetBottom"}) do
                    external[method]=rectless[method]
                end
            end
            if case.movingAnchor then
                external:ClearAllPoints()
                external:SetPoint("CENTER",ui,"CENTER",330,120)
            end
            if case.changeUI then ui:SetScale(case.changeUI) end
            if case.changeFrame then
                for _,token in ipairs(core.UF.UnitsForConfigKey(key)) do core.UF.frames[token]:SetScale(case.changeFrame) end
            end
        end
        cursorX,cursorY=cursorX+(case.movingAnchor and step==2 and 10 or 40),cursorY+20
        local expectedX,expectedY=cursorX/ui:GetEffectiveScale(),cursorY/ui:GetEffectiveScale()
        if case.snap then
            local factor=mover:GetEffectiveScale()/ui:GetEffectiveScale()
            expectedX,expectedY=EM2.Snap.Apply(expectedX,expectedY,mover:GetWidth()*factor/2,mover:GetHeight()*factor/2,key)
        end
        expectedX,expectedY=expectedX*ui:GetEffectiveScale(),expectedY*ui:GetEffectiveScale()
        local update=ticker:GetScript("OnUpdate")
        if externalDrag then
            mover:ClearAllPoints()
            mover:SetPoint("CENTER",ui,"BOTTOMLEFT",expectedX/ui:GetEffectiveScale(),expectedY/ui:GetEffectiveScale())
            Check(EM2.Ticker.ApplyExternalDrag(externalDrag),case.name .. ": external tick rejected")
        elseif update then update(ticker,.016) end
        local actualX,actualY=Physical(frame)
        Check(Near(actualX,expectedX) and Near(actualY,expectedY),case.name .. ": tick "..step.." lost cursor placement")
        for _,token in ipairs(core.UF.UnitsForConfigKey(key)) do core.UF.Config.RefreshUnit(token) end
        core.UF.Factory.Apply(key)
        local refreshedX,refreshedY=Physical(frame)
        Check(Near(actualX,refreshedX) and Near(actualY,refreshedY),case.name .. ": runtime refresh moved the active drag")
        if key=="boss" and not (case.changeUI or case.changeFrame) then
            for index=2,5 do
                local member = core.UF.frames["boss"..index]
                local x,y = Physical(member)
                local expectedY = stack[index][2] + actualY - firstY
                -- At 768p the Mists default spacing (-96) puts boss5 below
                -- the screen. Verify its raw motion AND the native clamp.
                local half = member:GetHeight() * member:GetEffectiveScale() / 2
                if member.clampedToScreen and Near(stack[index][2], half) then
                    local _, _, _, _, rawY = member:GetPoint()
                    local _, _, _, _, firstRawY = frame:GetPoint()
                    Check(Near(rawY - firstRawY, (index - 1) * conf.spacing), case.name .. ": clamped boss lost saved spacing")
                    expectedY = math.max(half, actualY + (index - 1) * conf.spacing * member:GetEffectiveScale())
                end
                Check(Near(x-stack[index][1],actualX-firstX) and Near(y,expectedY),
                    case.name .. ": boss "..index.." did not move with its stack")
            end
        end
    end
    local lastX,lastY=Physical(frame)
    if case.vanishAtRelease then env.MovementGlobalAnchor=false end
    if case.recoverAtRelease then env.MovementGlobalAnchor=external end
    if case.replaceAtRelease then
        if case.cooldown then env.EssentialCooldownViewer=replacement else env.MovementGlobalAnchor=replacement end
    end
    if case.pointsAtRelease then conf.point,conf.relativePoint="TOPRIGHT","BOTTOMLEFT" end
    if case.moveAtRelease then
        external:ClearAllPoints()
        external:SetPoint("CENTER",ui,"CENTER",330,330)
    end
    if case.loseAtRelease then
        for _,method in ipairs({"GetCenter","GetLeft","GetRight","GetTop","GetBottom"}) do
            external[method]=rectless[method]
        end
    end
    -- Release outside the mover: the driver owns the fallback mouse-up.
    if externalDrag then
        EM2.Ticker.EndExternalDrag(externalDrag,true)
        for _,token in ipairs(core.UF.UnitsForConfigKey(key)) do core.UF.Config.RefreshUnit(token) end
        core.UF.Factory.Apply(key)
        EM2.Movers.SyncKey(key)
    end
    if case.stopHeld then
        EM2.Ticker.Stop(true)
        for _,token in ipairs(core.UF.UnitsForConfigKey(key)) do core.UF.Config.RefreshUnit(token) end
        core.UF.Factory.Apply(key)
        EM2.Movers.SyncKey(key)
    end
    mouseDown=false
    local update=ticker:GetScript("OnUpdate")
    if update then update(ticker,.016) end
    Check(not EM2.Ticker.IsDragging() and (case.stopHeld or mover._dragging==false),case.name .. ": outside release left drag active")
    world.widgets:RunTimers()
    local finalX,finalY=Physical(frame)
    Check(Near(lastX,finalX) and Near(lastY,finalY),case.name .. ": release snapped the frame back "
        ..string.format("(%.1f, %.1f -> %.1f, %.1f)",lastX,lastY,finalX,finalY))
    local mx,my=Physical(mover)
    Check(Near(mx,finalX) and Near(my,finalY),case.name .. ": final mover detached from frame")
    core.UF.Factory.ForceReanchor(key)
    local replayX,replayY=Physical(frame)
    Check(Near(lastX,replayX) and Near(lastY,replayY),case.name .. ": later runtime apply lost the saved drag position")
    if case.returnAfterRelease then
        env.MovementGlobalAnchor=external
        core.UF.Factory.ForceReanchor(key)
        local returnedX,returnedY=Physical(frame)
        Check(Near(lastX,returnedX) and Near(lastY,returnedY),case.name .. ": provider return reinterpreted saved offsets")
    end
    for _,token in ipairs(core.UF.UnitsForConfigKey(key)) do
        Check(core.UF.frames[token]._msufDragActive~=true,case.name .. ": final apply left drag ownership active")
    end
    if case.stopHeld then
        mover:GetScript("OnMouseUp")(mover,"LeftButton")
        EM2.Ticker.Start()
    end
end

-- A mouse-down starts the ticker before native OnDragStart. Snapping must not
-- move a frame for an ordinary stationary click merely near another mover.
ui:SetScale(1)
frame,conf=core.UF.frames.pet,db.pet
frame:SetScale(1)
db.general.anchorName="UIParent"
db.general.editModeSnapEnabled=true
db.general.editModeGridEnabled,db.general.editModeGridStep=true,36
db.general.editModeSnapMode,db.general.editModeSnapModeGrid="grid",true
db.general.editModeSnapToGrid=false
conf.point,conf.relativePoint,conf.anchorToUnitframe="CENTER","CENTER","GLOBAL"
conf.anchorFrameName,conf.screenPositionMode=nil,nil
conf.offsetX,conf.offsetY=-200,-80
core.UF.Config.RefreshUnit("pet")
core.UF.Factory.ForceReanchor("pet")
EM2.Movers.SyncKey("pet")
local neighbour=db.target
neighbour.point,neighbour.relativePoint,neighbour.anchorToUnitframe="CENTER","CENTER","GLOBAL"
neighbour.anchorFrameName,neighbour.screenPositionMode=nil,nil
neighbour.offsetX,neighbour.offsetY=-195,-80
core.UF.frames.target:SetScale(1)
core.UF.Config.RefreshUnit("target")
core.UF.Factory.ForceReanchor("target")
EM2.Movers.SyncKey("target")
local mover=EM2.Movers.Get("pet")
local stationaryX,stationaryY=Physical(frame)
local offsetX,offsetY=conf.offsetX,conf.offsetY
cursorX,cursorY=Physical(mover)
mouseDown=true
Check(mover:GetScript("OnMouseDown")(mover,"LeftButton")==true,"stationary snapped click rejected")
ticker:GetScript("OnUpdate")(ticker,.016)
local clickedX,clickedY=Physical(frame)
Check(Near(clickedX,stationaryX) and Near(clickedY,stationaryY),"stationary click snapped the visible frame without cursor movement")
Check(conf.offsetX==offsetX and conf.offsetY==offsetY,"stationary click rewrote the saved position while snapping")
local moved=mover:GetScript("OnMouseUp")(mover,"LeftButton")
Check(moved==false,"stationary click committed a drag")
world.widgets:RunTimers()
local afterX,afterY=Physical(frame)
Check(Near(afterX,stationaryX) and Near(afterY,stationaryY),"stationary click retained an unsolicited position change")
-- A stationary external-shell click has no final position to persist.
local stationaryDrag=assert(EM2.Ticker.BeginExternalDrag(mover,"pet",EM2.Registry.Get("pet")))
Check(EM2.Ticker.EndExternalDrag(stationaryDrag,true)==false,"stationary external click committed a drag")
Check(conf.offsetX==offsetX and conf.offsetY==offsetY,"stationary external click rewrote saved offsets")
-- The event-derived combat edge precedes native lockdown. No close path may
-- perform the new final SetPoint while that configuration guard is active.
db.general.editModeSnapEnabled=false
for _,method in ipairs({"mouse","stop","external"}) do
    EM2.Movers.SyncKey("pet")
    cursorX,cursorY=Physical(mover)
    mouseDown=true
    local drag
    if method=="external" then
        drag=assert(EM2.Ticker.BeginExternalDrag(mover,"pet",EM2.Registry.Get("pet")))
        mover:ClearAllPoints()
        mover:SetPoint("CENTER",ui,"BOTTOMLEFT",cursorX+40,cursorY+20)
        Check(EM2.Ticker.ApplyExternalDrag(drag),"combat external preview refused")
    else
        Check(mover:GetScript("OnMouseDown")(mover,"LeftButton")==true,"combat drag refused")
        cursorX,cursorY=cursorX+40,cursorY+20
        ticker:GetScript("OnUpdate")(ticker,.016)
    end
    local savedX,savedY=conf.offsetX,conf.offsetY
    local writes,oldSetPoint=0,frame.SetPoint
    frame.SetPoint=function(self,...) writes=writes+1; return oldSetPoint(self,...) end
    Check(Public("MSUF_IsConfigCombatLocked")("PLAYER_REGEN_DISABLED"),"combat edge not locked")
    Check(not env.InCombatLockdown(),"combat edge fixture entered native lockdown too early")
    if method=="stop" then EM2.Ticker.Stop(true)
    elseif method=="external" then EM2.Ticker.EndExternalDrag(drag,true)
    else mover:GetScript("OnMouseUp")(mover,"LeftButton") end
    Check(writes==0,method..": combat completion wrote protected position")
    Check(conf.offsetX==savedX and conf.offsetY==savedY,method..": combat completion changed saved offsets")
    frame.SetPoint=oldSetPoint
    Public("MSUF_IsConfigCombatLocked")("PLAYER_REGEN_ENABLED")
    mover:GetScript("OnMouseUp")(mover,"LeftButton")
    EM2.Ticker.Start()
    world.widgets:RunTimers()
end
-- A pending numeric edit must settle before a new mouse gesture captures its
-- position. Otherwise a later native blur overwrites the completed drag.
db.general.editModeSnapEnabled=false
for _, key in ipairs(UNIT_KEYS) do
    for _, axis in ipairs({ "xBox", "yBox" }) do
        frame,conf=core.UF.frames[UnitToken(key)],db[key]
        frame:SetScale(1)
        conf.point,conf.relativePoint,conf.anchorToUnitframe="CENTER","CENTER","GLOBAL"
        conf.anchorFrameName,conf.screenPositionMode=nil,nil
        conf.offsetX,conf.offsetY=-200,-80
        core.UF.Config.RefreshUnit(UnitToken(key))
        core.UF.Factory.ForceReanchor(key)
        EM2.Movers.SyncKey(key)
        mover=EM2.Movers.Get(key)
        EM2.UnitPopup.Open(key,mover)
        local popup
        for _, candidate in ipairs(world.widgets.frames) do
            if candidate.frameName=="MSUF_EM2_UnitPopup" then popup=candidate end
        end
        local box=assert(popup and popup[axis])
        EM2.Undo.Clear()
        local initialX,initialY=conf.offsetX,conf.offsetY
        box.focused=true
        box:SetText(tostring(tonumber(box:GetText())+50))
        cursorX,cursorY=Physical(mover)
        mouseDown=true
        Check(mover:GetScript("OnMouseDown")(mover,"LeftButton")==true,key.." "..axis..": focused drag rejected")
        Check(not box:HasFocus(),key.." "..axis..": pending input survived drag start")
        local typedX,typedY=conf.offsetX,conf.offsetY
        local startX,startY=Physical(frame)
        cursorX,cursorY=cursorX+100,cursorY+40
        ticker:GetScript("OnUpdate")(ticker,.06)
        world.widgets:RunTimers()
        local dragX,dragY=Physical(frame)
        Check(Near(dragX,startX+100) and Near(dragY,startY+40),key.." "..axis..": drag lost settled starting position")
        mouseDown=false
        mover:GetScript("OnMouseUp")(mover,"LeftButton")
        mover:GetScript("OnDragStop")(mover,"LeftButton")
        world.widgets:RunTimers()
        local savedX,savedY=conf.offsetX,conf.offsetY
        box:ClearFocus()
        world.widgets:RunTimers()
        core.UF.Factory.ForceReanchor(key)
        local replayX,replayY=Physical(frame)
        Check(Near(dragX,replayX) and Near(dragY,replayY),key.." "..axis..": native blur snapped back the drag")
        Check(conf.offsetX==savedX and conf.offsetY==savedY,key.." "..axis..": native blur rewrote saved X/Y")
        Check(EM2.Undo.DoUndo() and conf.offsetX==typedX and conf.offsetY==typedY,key.." "..axis..": Undo did not preserve typed edit")
        Check(EM2.Undo.DoUndo() and conf.offsetX==initialX and conf.offsetY==initialY,key.." "..axis..": typed edit lacked its own Undo")
        Check(EM2.Undo.DoRedo() and conf.offsetX==typedX and conf.offsetY==typedY,key.." "..axis..": typed edit Redo failed")
        Check(EM2.Undo.DoRedo() and conf.offsetX==savedX and conf.offsetY==savedY,key.." "..axis..": drag Redo failed")
        EM2.UnitPopup.Close()
    end
end

-- Native drag completion can omit OnClick. The next click on the same mover
-- still opens the single-frame popup, including when Ctrl is held.
do
    env.IsControlKeyDown = function() return true end
    EM2.State.SetUnitKey("player")
    cursorX,cursorY=Physical(mover)
    mouseDown=true
    Check(mover:GetScript("OnMouseDown")(mover,"LeftButton")==true,"Ctrl click rejected by mover")
    mouseDown=false
    Check(mover:GetScript("OnMouseUp")(mover,"LeftButton")==false,"stationary Ctrl click persisted movement")
    mover:GetScript("OnClick")(mover,"LeftButton")
    Check(EM2.State.GetUnitKey()==UNIT_KEYS[#UNIT_KEYS] and EM2.UnitPopup.IsOpen(),"first click after drag did not open the single-frame popup")
    EM2.UnitPopup.Close()
end

local function FlushGroupPreview()
    local frame = core.Require("MSUF_Scheduler", "movement").frame
    for i = 1, 128 do
        local update = frame:GetScript("OnUpdate")
        if not update then break end
        update(frame, 0.016)
    end
end

-- A wide raid block must move by one unit across X = 0, even while its
-- bounds still span the screen center. Drive the real popup's +/- callbacks.
do
    env.IsShiftKeyDown = function() return false end
    env.IsControlKeyDown = function() return false end
    env.IsAltKeyDown = function() return false end
    ui:SetScale(0.8)
    local GF = core.GF
    GF.EnsureDB()
    -- The base stub only flips a boolean. Deliver actual popup visibility transitions.
    local methods = world.widgets.Methods
    local show, hide = methods.Show, methods.Hide
    local setScript = methods.SetScript
    methods.SetScript = function(frame, event, handler)
        setScript(frame, event, handler)
        -- Binding mouse scripts enables input even on a previously passive Frame.
        if handler and (((frame.frameName == "MSUF_GF_Container_raid" or frame.frameName == "MSUF_GF_Container_mythicraid") and (event == "OnMouseDown" or event == "OnMouseUp"))
            or (frame._msufOutlineOnly and event == "OnDoubleClick")) then
            frame:EnableMouse(true)
        end
    end
    local function DispatchPopup(frame, wasShown)
        if wasShown == frame:IsShown() then return end
        if frame.frameName ~= "MSUF_EM2_GFPopup_raid" and frame.frameName ~= "MSUF_EM2_GFPopup_mythicraid" then return end
        local handler = frame:GetScript(wasShown and "OnHide" or "OnShow")
        if handler then handler(frame) end
    end
    methods.Show = function(frame) local was = frame:IsShown() show(frame) DispatchPopup(frame, was) end
    methods.Hide = function(frame) local was = frame:IsShown() hide(frame) DispatchPopup(frame, was) end
    local raid = GF.GetConf("raid")
    raid.enabled, raid.width, raid.height, raid.spacing = true, 150, 50, 4
    raid.unitsPerColumn, raid.maxColumns = 5, 2
    raid.preserveRaidGroups, raid.layoutTiersEnabled = false, false
    raid.point, raid.relativePoint, raid.growth = "CENTER", "CENTER", "DOWN"
    raid.anchorFrameName, raid.screenPositionMode = nil, nil
    raid.offsetX, raid.offsetY, raid.positionMode = 0, -220, "GRID_BOUNDS_V2"

    for _, candidate in ipairs(world.widgets.frames) do
        local handler = candidate:GetScript("OnEvent")
        if candidate:IsEventRegistered("PLAYER_LOGIN") and handler
            and debug.getinfo(handler, "S").source:find("Group_EM2", 1, true) then
            handler(candidate, "PLAYER_LOGIN")
        end
    end
    world.widgets:RunTimers()
    Public("MSUF_GF_EM2_ShowPreview")()
    world.widgets:RunTimers()
    local registry = assert(EM2.Registry.Get("gf_raid"), "raid mover missing")
    -- Open for the first time while a live header owns the raid.
    do
        inRaid = true
        GF.InvalidateLayoutRoster()
        assert(GF.SetupHeader("raid", "raid"))
        Public("MSUF_GF_EM2_ShowPreview")()
        Public("MSUF_EM2_ShowGFPopup")("raid")
        local slider
        for _, f in ipairs(world.widgets.frames) do
            if f.frameName == "MSUF_EM2_GFPopup_raid" then slider = f.previewSlider end
        end
        assert(slider)
        local visible = GF.GetVisibleLayoutCount("raid", 40)
        local text = visible < 40 and (visible .. "/40") or "40"
        Check(not GF._previewActive.raid and not slider:IsMouseEnabled() and slider:GetAlpha() == 0.45
            and slider:GetValue() == 40 and tostring(slider.valueText:GetText()) == text, "first live raid slider was not initialized")
        Public("MSUF_EM2_HideGFPopup")("raid")
        inRaid = false
        GF.InvalidateLayoutRoster()
        GF.UpdateGroupVisibility()
        Public("MSUF_GF_EM2_ShowPreview")()
        world.widgets:RunTimers()
    end
    -- The toolbar still offers Size and position with group samples off.
    -- Change capacity while closed so an old disabled readout cannot pass.
    do
        EM2.State.SetUnitKey("gf_raid")
        EM2.Focus.SetSelection("gf_raid", nil, nil, { source = "mover" })
        local size = assert(EM2.HUDDock.inspectorSize)
        local function OpenDisabled(label)
            size:GetScript("OnClick")(size, "LeftButton")
            local popup
            for _, f in ipairs(world.widgets.frames) do
                if f.frameName == "MSUF_EM2_GFPopup_raid" then popup = f end
            end
            assert(popup and popup:IsShown(), label .. " toolbar did not open raid size")
            local slider = popup.previewSlider
            Check(not slider:IsMouseEnabled() and slider:GetAlpha() == 0.45, label .. " slider accepted input")
            Check(slider:GetValue() == 40 and tostring(slider.valueText:GetText()) == "40",
                label .. " stale or missing slider count " .. tostring(slider.valueText:GetText()))
            slider:GetScript("OnValueChanged")(slider, 15)
            Check(not GF._previewActive.raid, label .. " showed raid samples")
            return slider
        end
        Public("MSUF_GF_EM2_HidePreview")()
        raid.maxColumns = 8
        local slider = OpenDisabled("hidden group preview")
        Public("MSUF_GF_EM2_ShowPreview")()
        Check(slider:IsMouseEnabled() and slider:GetAlpha() == 1 and slider:GetValue() == 40
            and GF._previewActive.raid, "restored group preview did not enable raid size")
        EM2.Popups.CloseAll()
        raid.enabled, raid.maxColumns = false, 2
        Public("MSUF_GF_EM2_ShowPreview")()
        raid.maxColumns = 8
        OpenDisabled("disabled raid")
        EM2.Popups.CloseAll()
        raid.enabled, raid.maxColumns = true, 2
        Public("MSUF_GF_EM2_ShowPreview")()
        world.widgets:RunTimers()
    end
    local function CheckRaidShade(handle, peer)
        EM2.Movers.SetSelectionOnly(true)
        local panes
        for _, f in ipairs(world.widgets.frames) do
            if f.panes and f:IsVisible() then panes = f.panes end
        end
        local _, lead, _, _, top = assert(panes)[1]:GetPoint(1)
        local _, _, _, _, bottom = panes[2]:GetPoint(1)
        local left, right = select(4, panes[3]:GetPoint(1)), select(4, panes[4]:GetPoint(1))
        local l, r, t, b = 2, 2, 2, 2
        if peer then
            local bounds = Public("MSUF_UF_FrameRectToUI")
            local x1, x2, y1, y2 = bounds(lead)
            local a, c, u, v = bounds(lead == handle and peer or handle)
            l, r, t, b = 2 + math.max(0, x1-a), 2 + math.max(0, c-x2), 2 + math.max(0, u-y1), 2 + math.max(0, y2-v)
        end
        Check(handle._msufOutlineOnly and handle:IsVisible() and (lead == handle or peer and lead == peer)
            and Near(left, -l) and Near(right, r) and Near(top, t) and Near(bottom, -b),
            ("%s %s shade: left %g right %g top %g bottom %g"):format(handle._barKey, peer and "group" or "solo", left, right, top, bottom))
        EM2.Movers.SetSelectionOnly(false)
    end
    local function ReadyRaidMember()
        FlushGroupPreview()
        world.widgets:RunTimers()
        local sample = assert(GF._previewFrames.raid[1])
        NativeGeometry(GF._previewContainer.raid)
        NativeGeometry(GF._previewLayoutFrame.raid)
        NativeGeometry(sample)
        cursorX, cursorY = Physical(sample)
        local scale = sample:GetEffectiveScale()
        Check(sample:IsVisible() and sample:IsMouseEnabled() and cursorX > sample:GetLeft()*scale and cursorX < sample:GetRight()*scale
            and cursorY > sample:GetBottom()*scale and cursorY < sample:GetTop()*scale, "raid member was not an active mouse target")
        return sample
    end
    local function CheckRaidIsolation(kind)
        local key = "gf_" .. kind
        local handle = assert(EM2.Movers.Get(key))
        EM2.Movers.SetSelectionOnly(true)
        EM2.State.SetUnitKey("player")
        Check(not handle:IsShown(), kind .. " mover stayed visible in player isolation")
        Public("MSUF_EM2_HideGFPopup")(kind)
        world.widgets:RunTimers()
        local edges = assert(handle._msufSupplementalRegions)
        for _, edge in ipairs(edges) do
            Check(not edge:IsShown(), kind .. " hidden mover resurrected an input strip")
        end
        EM2.Movers.SetSelectionOnly(false)
        Check(handle:IsShown() and edges[1]:IsVisible() and not handle:IsMouseEnabled(),
            kind .. " Show all did not restore the hollow outline")
        NativeGeometry(handle)
        EM2.State.SetUnitKey(key)
        CheckRaidShade(handle)
        EM2.State.SetUnitKey("player")
        local function CheckPad()
            if not core.Client.IsForever then return end
            local function upvalue(fn, name)
                for i = 1, 100 do
                    local n, v = debug.getupvalue(fn, i)
                    if n == name then return v end
                    if not n then break end
                end
                error("Missing pad helper " .. name)
            end
            local pad = assert(core.PadNavigation)
            local reachable = upvalue(upvalue(pad.SelectControl, "Usable"), "Reachable")
            local stops = 0
            local function stop(f)
                local alpha, rect = f.GetEffectiveAlpha, f.GetRect
                f.GetEffectiveAlpha = function() return 1 end
                f.GetRect = function(self) return 0, 0, self:GetWidth(), self:GetHeight() end
                local ok = reachable(f)
                f.GetEffectiveAlpha, f.GetRect = alpha, rect
                return ok
            end
            for _, edge in ipairs(edges) do if stop(edge) then stops = stops + 1 end end
            Check(stop(handle) and handle._barKey == key and stops == 0,
                kind .. " pad lost full mover or retained edge stops " .. stops)
            Check(stop(EM2.Movers.Get("player")), "pad lost normal player mover")
        end
        CheckPad()
        if core.Client.IsForever then
            local pad, input, poll = core.PadNavigation
            local before, playerX = raid.offsetX, db.player.offsetX
            local oldUI, oldTip, oldTicker = env.InputUtil, env.GameTooltip, env.C_Timer.NewTicker
            local oldButton, oldStick = methods.EnableGamePadButton, methods.EnableGamePadStick
            local parent, popup = handle:GetParent()
            for _, f in ipairs(world.widgets.frames) do
                if f.frameName == "MSUF_EM2_GFPopup_raid" then popup = f end
            end
            local oldParent, oldPopup = env.MSUF_EM2_MoverParent, env.MSUF_EM2_GFPopup_raid
            env.MSUF_EM2_MoverParent, env.MSUF_EM2_GFPopup_raid = parent, assert(popup)
            -- The shared widget stub exposes AnimationGroup:Finish on ordinary frames too.
            local oldFinish = rawget(popup, "Finish")
            popup.Finish = false
            env.InputUtil = { IsGamepadUIEnabled = function() return true end }
            env.GameTooltip = false
            local oldRect, oldAlpha, oldClick = handle.GetRect, handle.GetEffectiveAlpha, handle.Click
            function handle:GetRect() return self:GetLeft(), self:GetBottom(), self:GetWidth(), self:GetHeight() end
            function handle:GetEffectiveAlpha() return 1 end
            function handle:Click(button) self:GetScript("OnClick")(self, button) end
            methods.EnableGamePadButton = function(self, on) if on then input = self end end
            methods.EnableGamePadStick = function() end
            env.C_Timer.NewTicker = function(_, fn) poll = fn return { Cancel = function() end } end
            for _, f in ipairs(world.widgets.frames) do
                local fn = f:GetScript("OnEvent")
                if fn and f:IsEventRegistered("INPUT_DEVICE_INTERFACE_TRANSITION") and debug.getinfo(fn, "S").source:find("PadNavigation", 1, true) then
                    fn(f, "INPUT_DEVICE_INTERFACE_TRANSITION")
                end
            end
            env.C_Timer.NewTicker = oldTicker
            assert(poll, "missing Forever input watcher")()
            assert(input and pad.IsCapturing() and pad.SelectControl(handle), "pad could not select the raid outline")
            local function Press(button, trigger)
                world.widgets:AdvanceTime(.2)
                local down, up = input:GetScript("OnGamePadButtonDown"), input:GetScript("OnGamePadButtonUp")
                if trigger then down(input, trigger) end
                down(input, button)
                up(input, button)
                if trigger then up(input, trigger) end
            end
            EM2.Undo.Clear()
            Press("PAD4")
            Press("PADDRIGHT")
            Press("PAD4")
            Check(raid.offsetX == before+1 and db.player.offsetX == playerX and not popup:IsShown(), "Y nudge missed the closed raid")
            Press("PADLSHOULDER", "PADLTRIGGER")
            Check(raid.offsetX == before, "pad raid undo")
            Press("PADRSHOULDER", "PADLTRIGGER")
            Check(raid.offsetX == before+1, "pad raid redo")
            Press("PADLSHOULDER", "PADLTRIGGER")
            Check(raid.offsetX == before and pad.GetSelection() == handle, "pad lost the outlined raid")
            Press("PAD1")
            Check(popup:IsShown() and GF._previewActive.raid, "pad did not open raid")
            Press("PAD2")
            Check(not popup:IsShown() and handle._msufOutlineOnly, ("pad close: shown %s active %s outline %s edit %s"):format(
                tostring(popup:IsShown()), tostring(GF._previewActive.raid), tostring(handle._msufOutlineOnly), tostring(EM2.State.IsActive())))
            popup.Finish = oldFinish
            pad.Release(parent)
            env.InputUtil, env.GameTooltip = oldUI, oldTip
            poll()
            methods.EnableGamePadButton, methods.EnableGamePadStick = oldButton, oldStick
            handle.GetRect, handle.GetEffectiveAlpha, handle.Click = oldRect, oldAlpha, oldClick
            env.MSUF_EM2_MoverParent, env.MSUF_EM2_GFPopup_raid = oldParent, oldPopup
            EM2.Undo.Clear()
            world.widgets:RunTimers()
        end
        edges[1]:GetScript("OnClick")(edges[1], "LeftButton")
        Check(GF._previewActive[kind] and EM2.State.GetUnitKey() == key,
            kind .. " edge did not reopen its popup after Show all")
        CheckPad()
        local player = assert(EM2.Movers.Get("player"))
        local popup
        for _, f in ipairs(world.widgets.frames) do
            if f.frameName == "MSUF_EM2_GFPopup_" .. kind then popup = f end
        end
        world.widgets:AdvanceTime(1)
        cursorX, cursorY = Physical(player)
        mouseDown = true
        player:GetScript("OnMouseDown")(player, "LeftButton")
        Check(EM2.Ticker.IsDragging(), kind .. " player press did not arm")
        popup:GetScript("OnKeyDown")(popup, "ESCAPE")
        Check(not GF._previewActive[kind] and EM2.State.IsActive(), kind .. " Escape left popup open")
        mouseDown = false
        player:GetScript("OnMouseUp")(player, "LeftButton")
        local oldMenu, oldMod = env.MenuUtil, env.IsModifierKeyDown
        local oldAlpha, oldHandleAlpha = player.GetEffectiveAlpha, handle.GetEffectiveAlpha
        local oldCenter = player.GetCenter
        NativeGeometry(handle)
        player.GetEffectiveAlpha = function() return 1 end
        handle.GetEffectiveAlpha = player.GetEffectiveAlpha
        player.GetCenter = function() return handle:GetCenter() end
        env.IsModifierKeyDown = function() return false end
        local staleRow
        env.MenuUtil = { CreateContextMenu = function(_, _, rows)
            for _, row in ipairs(rows) do if row.frame == handle then staleRow = true end end
        end }
        cursorX, cursorY = Physical(handle)
        player:GetScript("OnClick")(player, "LeftButton")
        Check(not staleRow and EM2.UnitPopup.IsOpen(), kind .. " stale overlap intercepted Player click before timers")
        EM2.Popups.CloseAll()
        player.GetCenter, player.GetEffectiveAlpha, handle.GetEffectiveAlpha = oldCenter, oldAlpha, oldHandleAlpha
        env.MenuUtil, env.IsModifierKeyDown = oldMenu, oldMod
        world.widgets:RunTimers()
        Check(not EM2.Ticker.IsDragging() and handle:IsShown() and not handle:IsMouseEnabled()
            and edges[1]:IsVisible(), kind .. " Escape during held player press left full hit area")
        Public("MSUF_EM2_ShowGFPopup")(kind)
        world.widgets:AdvanceTime(1)
        local before = db.player.offsetX
        cursorX, cursorY = Physical(player)
        mouseDown = true
        player:GetScript("OnMouseDown")(player, "LeftButton")
        popup:GetScript("OnKeyDown")(popup, "ESCAPE")
        cursorX, mouseDown = cursorX + 41, false
        player:GetScript("OnMouseUp")(player, "LeftButton")
        world.widgets:RunTimers()
        Check(not handle:IsMouseEnabled() and edges[1]:IsVisible() and db.player.offsetX ~= before,
            kind .. " moved player release lost the outline or drag")
        EM2.Undo.DoUndo()
        world.widgets:RunTimers()
        Check(db.player.offsetX == before, kind .. " moved player could not undo")
        EM2.Popups.Open(key, handle)
        -- The original button may still receive a click after its body turns passive on release.
        world.widgets:AdvanceTime(1)
        cursorX, cursorY = Physical(handle)
        mouseDown = true
        handle:GetScript("OnMouseDown")(handle, "LeftButton")
        Check(EM2.Ticker.IsDragging(), kind .. " direct mover press did not arm")
        popup:GetScript("OnKeyDown")(popup, "ESCAPE")
        mouseDown = false
        handle:GetScript("OnMouseUp")(handle, "LeftButton")
        handle:GetScript("OnClick")(handle, "LeftButton")
        Check(not popup:IsShown() and handle._msufOutlineOnly, kind .. " direct click reopened the dismissed popup")
        EM2.Popups.Open(key, handle)
        local container = assert(EM2.Registry.Get(key).getFrame())
        NativeGeometry(container)
        local function press()
            world.widgets:AdvanceTime(1)
            cursorX, cursorY = Physical(container)
            mouseDown = true
            container:GetScript("OnMouseDown")(container, "LeftButton")
            Check(EM2.Ticker.IsDragging(), kind .. " container did not arm")
        end
        local function release()
            mouseDown = false
            container:GetScript("OnMouseUp")(container, "LeftButton")
            world.widgets:RunTimers()
        end
        press()
        release()
        Check(popup:IsShown() and GF._previewActive[kind], kind .. " normal click closed popup")
        press()
        popup:GetScript("OnKeyDown")(popup, "ESCAPE")
        release()
        Check(not popup:IsShown() and not GF._previewActive[kind] and not handle:IsMouseEnabled(),
            kind .. " container release reopened dismissed popup")
        EM2.Popups.Open(key, handle)
        popup._onlyThisBtn:GetScript("OnClick")(popup._onlyThisBtn, "LeftButton")
        Check(not player:IsShown() and EM2.Movers.SelectionOnly(), kind .. " isolation was not active")
        press()
        popup:GetScript("OnKeyDown")(popup, "ESCAPE")
        world.widgets:RunTimers()
        mouseDown = false
        ticker:GetScript("OnUpdate")(ticker, .016)
        world.widgets:RunTimers()
        Check(not EM2.Ticker.IsDragging() and not popup:IsShown() and player:IsShown()
            and not EM2.Movers.SelectionOnly() and edges[1]:IsVisible(), kind .. " stale isolation after lost release")
        release()
        Check(not popup:IsShown(), kind .. " late mouse-up reopened popup")
        EM2.Movers.SetSelectionOnly(false)
        EM2.Popups.Open(key, handle)
        local conf = GF.GetConf(kind)
        local oldX = conf.offsetX
        press()
        cursorX = cursorX + 40
        release()
        Check(conf.offsetX ~= oldX and EM2.Undo.CanUndo(), kind .. " container drag could not move")
        EM2.Undo.DoUndo()
        world.widgets:RunTimers()
        Check(conf.offsetX == oldX, kind .. " container drag could not undo")
        local hides, shows = 0, 0
        local hidePreview, showPreview = GF.HidePreview, GF.ShowPreview
        GF.HidePreview = function(mode, ...)
            if mode == kind then hides = hides + 1 end
            return hidePreview(mode, ...)
        end
        GF.ShowPreview = function(mode, ...)
            if mode == kind then shows = shows + 1 end
            return showPreview(mode, ...)
        end
        EM2.Popups.Open(key, handle)
        GF.HidePreview, GF.ShowPreview = hidePreview, showPreview
        Check(hides == 0 and shows == 0, kind .. " reopen rebuilt samples " .. hides .. "/" .. shows)
        popup._onlyThisBtn:GetScript("OnClick")(popup._onlyThisBtn, "LeftButton")
        Check(EM2.Movers.SelectionOnly() and not player:IsShown(), kind .. " footer missed isolation")
        popup._doneBtn:GetScript("OnClick")(popup._doneBtn, "LeftButton")
        world.widgets:RunTimers()
        Check(not GF._previewActive[kind] and not EM2.Movers.SelectionOnly() and player:IsShown()
            and not handle:IsMouseEnabled() and edges[1]:IsVisible(), kind .. " footer Close lost outline")
        EM2.Movers.SetSelectionOnly(false)
        EM2.Popups.Open(key, handle)
    end
    local savedPets = raid.petsEnabled
    raid.petsEnabled = true
    Public("MSUF_GF_EM2_ShowPreview")()
    world.widgets:RunTimers()
    local groupMover = assert(registry.getFrame(), "raid mover has no frame")
    local logical = assert(groupMover._msufGFLogicalAnchor, "standalone raid preview anchor missing")
    NativeGeometry(logical)
    NativeGeometry(groupMover)
    do
        EM2.Movers.SyncKey("gf_raid")
        local handle = assert(EM2.Movers.Get("gf_raid"))
        local function CheckOutline()
            Check(not GF._previewActive.raid and #(GF._previewFrames.raid or {}) == 0, "closed raid popup kept dummy members")
            Check(groupMover:IsShown() and groupMover._msufGFEditEdge:IsShown() and not groupMover._msufGFEditBg:IsShown(),
                "raid outline missing or filled")
            Check(GF.GetAdditionalEditPreviewFrame and GF.GetAdditionalEditPreviewFrame("raid", "pets"),
                "closed raid popup removed independent pets")
            Check(not groupMover:IsMouseEnabled() and not handle:IsMouseEnabled(), "raid interior blocked other movers")
            local edges = assert(handle._msufSupplementalRegions, "missing raid edge targets")
            Check(#edges == 4 and edges[1]:IsShown() and edges[1]:GetHeight() < groupMover:GetHeight() / 2,
                "raid edges not interactive or too large")
        end
        CheckOutline()
        local top = handle._msufSupplementalRegions[1]
        cursorX, cursorY = Physical(top)
        mouseDown = true
        top:GetScript("OnMouseDown")(top, "LeftButton")
        Check(not handle:IsMouseEnabled(), "edge press reactivated the raid interior")
        mouseDown = false
        top:GetScript("OnMouseUp")(top, "LeftButton")
        world.widgets:AdvanceTime(1)
        top:GetScript("OnMouseDown")(top, "LeftButton")
        top:GetScript("OnMouseUp")(top, "LeftButton")
        Check(not handle:IsMouseEnabled(), "follow-up press reactivated the raid interior")
        local edges = registry.getSupplementalMoverBounds()
        local l, r, t, b = Public("MSUF_UF_FrameRectToUI")(groupMover)
        for _, edge in ipairs(edges) do
            Check(edge.l >= l and edge.r <= r and edge.t <= t and edge.b >= b,
                "raid hit area distorted snap distances")
        end
        local picker, clicked, rightClick = EM2.OverlapPicker, nil, true
        local tryOpen = picker.TryOpen
        picker.TryOpen = function(frame, anchor)
            clicked = frame == handle and anchor == top and anchor:IsMouseEnabled()
            return rightClick
        end
        top:GetScript("OnDoubleClick")(top, "RightButton")
        Check(clicked, "right double click lost the raid edge")
        clicked = nil
        rightClick = false
        top:GetScript("OnClick")(top, "LeftButton")
        picker.TryOpen = tryOpen
        Check(clicked, "raid overlap picker did not receive the interactive edge")
        CheckRaidIsolation("raid")
        Check(GF._previewActive.raid and #GF._previewFrames.raid == 10 and handle:IsMouseEnabled(), "opening raid did not restore members")
        -- Picking another mover closes the raid popup before the native menu
        -- dispatches its button. The same raid is still available at its edges.
        do
            local player = EM2.Movers.Get("player")
            local oldMenu, oldMod = env.MenuUtil, env.IsModifierKeyDown
            local callback, row, close, owner, hover, leave
            env.IsModifierKeyDown = function() return false end
            env.MenuUtil = { CreateContextMenu = function(anchor, build, rows)
                owner = anchor
                build(anchor, {
                    SetScrollMode = function() end,
                    CreateButton = function(_, _, onPick, data)
                        if data.frame == handle then
                            callback, row = onPick, data
                            return { SetOnEnter = function(_, f) hover = f end, SetOnLeave = function(_, f) leave = f end }
                        end
                        return { SetOnEnter = function() end, SetOnLeave = function() end }
                    end,
                }, rows)
                return { SetClosedCallback = function(_, done) close = done end }
            end }
            NativeGeometry(handle)
            cursorX, cursorY = Physical(handle)
            local oldAlpha, oldHandleAlpha = player.GetEffectiveAlpha, handle.GetEffectiveAlpha
            player.GetEffectiveAlpha = function() return 1 end
            handle.GetEffectiveAlpha = player.GetEffectiveAlpha
            for _, edge in ipairs(handle._msufSupplementalRegions) do edge.GetEffectiveAlpha = player.GetEffectiveAlpha end
            EM2.State.SetUnitKey("player")
            Check(EM2.OverlapPicker.TryOpen(player) and callback and handle._msufOutlineOnly,
                "overlap: closing the raid popup did not retain the raid row")
            local function CheckHover()
                assert(hover)()
                local border
                for _, f in ipairs(world.widgets.frames) do
                    if f:IsShown() and f:GetFrameStrata() == "FULLSCREEN_DIALOG" and f.allPoints == handle then border = f end
                end
                Check(border, "overlap: hover did not outline the full raid")
                leave()
                Check(not border or not border:IsShown(), "overlap: hover highlight leaked")
            end
            CheckHover()
            if callback then callback(row) end
            if close then close() end
            Check(GF._previewActive.raid and EM2.State.GetUnitKey() == "gf_raid",
                "overlap: selecting the raid after closing its popup did nothing")
            local sample = ReadyRaidMember()
            local oldSampleAlpha = sample.GetEffectiveAlpha
            sample.GetEffectiveAlpha = player.GetEffectiveAlpha
            local oldPoint = player.GetCenter
            player.GetCenter = function() return sample:GetCenter() end
            EM2.State.SetUnitKey("player")
            owner, callback, close = nil, nil, nil
            cursorX, cursorY = Physical(sample)
            sample:GetScript("OnClick")(sample, "LeftButton")
            Check(owner == handle and callback and row.anchor == handle,
                "overlap: released member retained as native menu owner or anchor")
            if callback then callback(row) end
            if close then close() end
            Check(GF._previewActive.raid and EM2.State.GetUnitKey() == "gf_raid", "member did not select raid")
            Public("MSUF_EM2_HideGFPopup")("raid")
            NativeGeometry(top)
            cursorX, cursorY = Physical(top)
            player.GetCenter = function() return top:GetCenter() end
            callback, hover, leave = nil, nil, nil
            Check(EM2.OverlapPicker.TryOpen(handle, top) and callback, "overlap: missing raid edge row")
            if hover then CheckHover() end
            if callback then callback(row) end
            if close then close() end
            player.GetCenter, sample.GetEffectiveAlpha = oldPoint, oldSampleAlpha
            player.GetEffectiveAlpha, handle.GetEffectiveAlpha = oldAlpha, oldHandleAlpha
            for _, edge in ipairs(handle._msufSupplementalRegions) do edge.GetEffectiveAlpha = nil end
            env.MenuUtil, env.IsModifierKeyDown = oldMenu, oldMod
            if not GF._previewActive.raid then Public("MSUF_EM2_ShowGFPopup")("raid") end
        end
        -- Members paint in batches. The first painted member must never define the hit area.
        local members = GF._previewFrames.raid
        members[1]:Show()
        for i = 2, #members do members[i]:Hide() end
        local layout = GF._previewLayoutFrame.raid
        local mover = registry.getFrame()
        Check(math.abs(mover:GetWidth() - layout:GetWidth()) < 1 and math.abs(mover:GetHeight() - layout:GetHeight()) < 1,
            "partially painted raid shrank its mover")
        local partyExtra = GF.GetConf("party")
        local wasPets, wasEnabled = partyExtra.petsEnabled, partyExtra.enabled
        partyExtra.petsEnabled, partyExtra.enabled = true, true
        GF.ShowAdditionalGroupPreview("party", 5)
        local partyPets = assert(GF.GetAdditionalEditPreviewFrame("party", "pets"))
        local pets = assert(GF.GetAdditionalEditPreviewFrame("raid", "pets"))
        local hidePets, resizePet = pets.Hide, pets.buttons[1].SetSize
        local render, hides, sizes, other = GF.RenderAdditionalPreview, 0, 0, 0
        pets.Hide = function(self, ...) hides = hides + 1 return hidePets(self, ...) end
        pets.buttons[1].SetSize = function(self, ...) sizes = sizes + 1 return resizePet(self, ...) end
        GF.RenderAdditionalPreview = function(parent, mode, ...)
            if mode ~= "raid" then other = other + 1 end
            return render(parent, mode, ...)
        end
        Public("MSUF_EM2_HideGFPopup")("raid")
        Check(hides == 0 and sizes == 0 and other == 0, ("raid close rewrote extras: hides %d sizes %d unrelated %d"):format(hides,sizes,other))
        Check(GF.GetAdditionalEditPreviewFrame("party", "pets") == partyPets and partyPets:IsVisible(),
            "raid close lost party pet preview")
        hides, sizes, other = 0, 0, 0
        Public("MSUF_EM2_ShowGFPopup")("raid")
        Check(hides == 0 and sizes == 0 and other == 0, ("raid open rewrote extras: hides %d sizes %d unrelated %d"):format(hides,sizes,other))
        Public("MSUF_EM2_HideGFPopup")("raid")
        GF.HideAdditionalGroupPreview("raid")
        Public("MSUF_EM2_ShowGFPopup")("raid")
        Check(GF.GetAdditionalEditPreviewFrame("raid", "pets") == pets and sizes > 0, "raid open skipped missing pets")
        Public("MSUF_EM2_HideGFPopup")("raid")
        pets.Hide, pets.buttons[1].SetSize, GF.RenderAdditionalPreview = hidePets, resizePet, render
        partyExtra.petsEnabled, partyExtra.enabled = wasPets, wasEnabled
        GF.HideAdditionalGroupPreview("party")
        world.widgets:RunTimers()
        CheckOutline()
        Public("MSUF_EM2_ShowGFPopup")("raid")
        GF.HideAdditionalGroupPreview("raid")
        Check(not GF.GetAdditionalEditPreviewFrame("raid", "pets"), "missing extras setup")
        Public("MSUF_EM2_HideGFPopup")("raid")
        world.widgets:RunTimers()
        CheckOutline()
        local setHover, clearHover, mouseOver = EM2.Focus.SetHover, EM2.Focus.ClearHover, handle.IsMouseOver
        local hovered
        EM2.Focus.SetHover = function(k, ...) hovered = k return setHover(k, ...) end
        EM2.Focus.ClearHover = function(...) hovered = nil return clearHover(...) end
        local function UnderCursor(f)
            local sc = f:GetEffectiveScale()
            return f:IsVisible() and cursorX >= f:GetLeft()*sc and cursorX <= f:GetRight()*sc
                and cursorY >= f:GetBottom()*sc and cursorY <= f:GetTop()*sc
        end
        handle.IsMouseOver = UnderCursor
        for _, strip in ipairs(handle._msufSupplementalRegions) do
            NativeGeometry(strip)
            strip.IsMouseOver = UnderCursor
        end
        local oldX, oldY = raid.offsetX, raid.offsetY
        local oldApply, oldEnabled = EM2.Snap.Apply, EM2.Snap.IsEnabled
        EM2.Snap.IsEnabled = function() return true end
        EM2.Snap.Apply = function(x, y) return x, y + 16 end
        mouseDown = true
        cursorX, cursorY = Physical(top)
        local originX, originY = cursorX, cursorY
        top:GetScript("OnMouseDown")(top, "LeftButton")
        cursorX, cursorY = cursorX + 36, cursorY + 25
        ticker:GetScript("OnUpdate")(ticker, .016)
        local function CheckEdgeGeometry(phase)
            local strips = handle._msufSupplementalRegions
            Check(Near(strips[1]:GetTop(),handle:GetTop()) and Near(strips[2]:GetBottom(),handle:GetBottom())
                and Near(strips[3]:GetLeft(),handle:GetLeft()) and Near(strips[4]:GetRight(),handle:GetRight()),
                phase .. " raid strips stayed at former position")
        end
        CheckEdgeGeometry("drag")
        mouseDown = false
        top:GetScript("OnMouseUp")(top, "LeftButton")
        CheckEdgeGeometry("release")
        Check(handle:IsMouseOver() and not top:IsMouseOver(), "snap did not put mouse inside outline")
        Check(hovered ~= "gf_raid", "raid interior retained hover after border moved away")
        cursorX, cursorY = originX, originY
        Check(not top:IsMouseOver(), "former edge still hit before timers")
        cursorX, cursorY = Physical(top)
        Check(top:IsMouseOver(), "new top edge missed before timers")
        EM2.Snap.Apply, EM2.Snap.IsEnabled = oldApply, oldEnabled
        world.widgets:RunTimers()
        top:GetScript("OnEnter")(top)
        Check(hovered == "gf_raid", "raid edge lost hover")
        top:GetScript("OnLeave")(top)
        Check(not hovered, "raid edge lost leave")
        EM2.Undo.DoUndo()
        world.widgets:RunTimers()
        Check(raid.offsetX == oldX and raid.offsetY == oldY, "snapped raid drag could not undo")
        world.widgets:AdvanceTime(1)
        cursorX, cursorY = Physical(top)
        mouseDown = true
        top:GetScript("OnMouseDown")(top, "LeftButton")
        cursorX, cursorY = ui:GetWidth()*ui:GetEffectiveScale() - 1, cursorY + 27
        ticker:GetScript("OnUpdate")(ticker, .016)
        CheckEdgeGeometry("clamp")
        Check(Near(handle:GetRight(), ui:GetWidth()), "raid did not clamp at the right edge")
        mouseDown = false
        top:GetScript("OnMouseUp")(top, "LeftButton")
        CheckEdgeGeometry("clamped release")
        for _, strip in ipairs(handle._msufSupplementalRegions) do strip.IsMouseOver = nil end
        EM2.Focus.SetHover, EM2.Focus.ClearHover, handle.IsMouseOver = setHover, clearHover, mouseOver
        Check(raid.offsetX ~= oldX and raid.offsetY ~= oldY, "raid border drag did not move the group")
        EM2.Undo.DoUndo()
        world.widgets:RunTimers()
        Check(raid.offsetX == oldX and raid.offsetY == oldY, "raid border drag undo")
        CheckOutline()
        raid.petsEnabled = savedPets
        Public("MSUF_EM2_ShowGFPopup")("raid")
    end
    NativeGeometry(GF._previewContainer.raid)
    NativeGeometry(GF._previewLayoutFrame.raid)
    for _, sample in ipairs(GF._previewFrames.raid) do NativeGeometry(sample) end

    -- External shells may report a completed drag before the proxy moved.
    -- The priority group's attachment must survive those no-op callbacks.
    do
        local cfg = assert(EM2.Registry.Get("gf_priority"))
        local priority = GF.GetPriorityConf()
        local anchor = GF.PRIORITY_ANCHOR_MODES
        local saved = {}
        for k, v in pairs(priority) do saved[k] = v end
        priority.enabled, priority.anchorMode = true, anchor.RIGHT
        priority.offsetX, priority.offsetY = -187, 39
        local source = assert(cfg.getFrame())
        NativeGeometry(source)
        if source._msufGFLogicalAnchor then NativeGeometry(source._msufGFLogicalAnchor) end
        local proxy = env.CreateFrame("Frame", nil, ui)
        NativeGeometry(proxy)
        proxy:SetSize(source:GetWidth(), source:GetHeight())
        local x, y = CenterUI(source)
        local function Position(dx)
            proxy:ClearAllPoints()
            proxy:SetPoint("CENTER", ui, "BOTTOMLEFT", x + dx, y)
        end
        Position(0)
        local drag = assert(EM2.Ticker.BeginExternalDrag(proxy, "gf_priority", cfg))
        Check(not EM2.Ticker.ApplyExternalDrag(drag) and priority.anchorMode == anchor.RIGHT, "stationary priority preview detached")
        Check(not EM2.Ticker.EndExternalDrag(drag, true) and priority.anchorMode == anchor.RIGHT
            and priority.offsetX == -187 and priority.offsetY == 39, "stationary priority release detached")
        priority.anchorMode = anchor.RIGHT
        drag = assert(EM2.Ticker.BeginExternalDrag(proxy, "gf_priority", cfg))
        Position(20)
        Check(EM2.Ticker.ApplyExternalDrag(drag) and priority.anchorMode == anchor.FREE, "moving priority proxy kept raid attachment")
        Position(0)
        Check(EM2.Ticker.EndExternalDrag(drag, true) and priority.offsetX == -187 and priority.offsetY == 39
            and priority.anchorMode == anchor.RIGHT, "returning to the drag origin lost the priority attachment")
        drag = assert(EM2.Ticker.BeginExternalDrag(proxy, "gf_priority", cfg))
        Position(20)
        Check(EM2.Ticker.ApplyExternalDrag(drag) and priority.anchorMode == anchor.FREE, "second priority drag did not detach")
        local movedX = priority.offsetX
        Position(0)
        Check(EM2.Ticker.ApplyExternalDrag(drag) and priority.anchorMode == anchor.RIGHT, "priority preview missed its origin")
        Position(30)
        Check(EM2.Ticker.EndExternalDrag(drag, true) and priority.anchorMode == anchor.FREE and priority.offsetX == movedX + 10,
            "crossing the origin prevented a subsequent priority move")
        for k in pairs(priority) do priority[k] = nil end
        for k, v in pairs(saved) do priority[k] = v end
    end

    -- Real preview buttons start the native ticker on press. A nearby grid
    -- line attracted a stationary party click by two units during selection.
    do
        EM2.Movers.SyncKey("gf_raid")
        local handle = assert(EM2.Movers.Get("gf_raid"), "raid handle absent")
        NativeGeometry(handle)
        EM2.Movers.SyncKey("gf_raid")
        local sample = GF._previewFrames.raid[2]
        local savedX, savedY = raid.offsetX, raid.offsetY
        local oldApply, oldEnabled = EM2.Snap.Apply, EM2.Snap.IsEnabled
        local snaps = 0
        EM2.Snap.IsEnabled = function() return true end
        EM2.Snap.Apply = function(x, y)
            snaps = snaps + 1
            return x - 2, y
        end
        EM2.Undo.Clear()
        local starts, begin = 0, EM2.Undo.BeginChange
        EM2.Undo.BeginChange = function(...) starts = starts + 1 return begin(...) end
        for _, motion in ipairs({ 0, 1, 4 }) do
            mouseDown = true
            cursorX, cursorY = Physical(sample)
            sample:GetScript("OnMouseDown")(sample, "LeftButton")
            Check(EM2.Ticker.IsDragging(), "raid preview did not arm a drag")
            Check(starts == 0, "a press without pointer motion opened a group undo transaction")
            cursorX, cursorY = cursorX + motion, cursorY - motion
            ticker:GetScript("OnUpdate")(ticker, .016)
            sample:GetScript("OnMouseUp")(sample, "LeftButton")
            Check(raid.offsetX == savedX and raid.offsetY == savedY and snaps == 0,
                "selection snapped the raid preview without a drag")
            Check(not EM2.Ticker.IsDragging() and not EM2.Undo.CanUndo(), "selection recorded a move")
        end
        mouseDown = true
        cursorX, cursorY = Physical(sample)
        sample:GetScript("OnMouseDown")(sample, "LeftButton")
        cursorX, cursorY = cursorX + 40, cursorY + 16
        ticker:GetScript("OnUpdate")(ticker, .016)
        Check(snaps == 1 and raid.offsetX ~= savedX and starts == 1, "real raid drag never snapped, moved or started history")
        EM2.Undo.BeginChange = begin
        mouseDown = false
        ticker:GetScript("OnUpdate")(ticker, .016)
        Check(not EM2.Ticker.IsDragging() and EM2.Undo.CanUndo(), "lost release left a pending raid move")
        sample:GetScript("OnMouseUp")(sample, "LeftButton")
        EM2.Undo.DoUndo()
        world.widgets:RunTimers()
        Check(raid.offsetX == savedX and raid.offsetY == savedY, "undo failed after a preview drag")
        -- A low frame rate can put the entire gesture between ticks.
        mouseDown = true
        cursorX, cursorY = Physical(sample)
        sample:GetScript("OnMouseDown")(sample, "LeftButton")
        cursorX, cursorY = cursorX + 40, cursorY + 16
        sample:GetScript("OnMouseUp")(sample, "LeftButton")
        Check(snaps == 2 and raid.offsetX ~= savedX and EM2.Undo.CanUndo(), "fast raid drag was lost")
        EM2.Undo.DoUndo()
        world.widgets:RunTimers()
        Check(raid.offsetX == savedX and raid.offsetY == savedY, "fast raid drag did not undo")
        EM2.Snap.Apply, EM2.Snap.IsEnabled = oldApply, oldEnabled
        mouseDown = true

        -- A drag selects the raid group like a mover drag does: the arrow keys
        -- and the toolbar's Reset leave the element selected before alone.
        for _, popup in ipairs({ "castbar_player", "player" }) do
            local saved, right = {}, nil
            for k, v in pairs(raid) do saved[k] = v end
            for _, candidate in ipairs(world.widgets.frames) do
                if candidate.frameName == "MSUF_EM2_NudgeRIGHT" then right = candidate end
            end
            local playerX, playerY, castX = db.player.offsetX, db.player.offsetY, db.general.castbarPlayerOffsetX
            EM2.State.SetUnitKey("player")
            EM2.Popups.Open(popup)
            Check(EM2.Popups.IsAnyOpen(), "the popup did not open: " .. popup)
            local edge = assert(handle._msufSupplementalRegions[1])
            Check(edge:IsVisible() and edge:IsMouseEnabled() and not sample:IsVisible(), "drag source must be a live edge")
            world.widgets:AdvanceTime(1)
            cursorX, cursorY = Physical(edge)
            edge:GetScript("OnMouseDown")(edge, "LeftButton")
            cursorX, cursorY = cursorX + 40, cursorY + 16
            edge:GetScript("OnMouseUp")(edge, "LeftButton")
            world.widgets:RunTimers()
            Check(raid.offsetX ~= savedX, "the raid drag did not move the group")
            Check(EM2.State.GetUnitKey() == "gf_raid" and not EM2.CastPopup.IsOpen(), "a raid drag did not select the raid group")
            local priority = GF.GetPriorityConf()
            local priorityOn = priority.enabled
            priority.enabled = true
            Check(EM2.Registry.Get("gf_priority").getFrame() ~= nil, "selecting the raid group hid the priority group")
            priority.enabled = priorityOn
            local draggedX = raid.offsetX
            right:GetScript("OnClick")(right, "LeftButton")
            world.widgets:RunTimers()
            Check(raid.offsetX == draggedX + 1, "the arrow key missed the dragged raid group")
            EM2.HUD.ResetCurrentPosition()
            world.widgets:RunTimers()
            Check(raid.offsetX ~= draggedX + 1, "the toolbar's Reset missed the dragged raid group")
            Check(db.player.offsetX == playerX and db.player.offsetY == playerY and db.general.castbarPlayerOffsetX == castX,
                "the arrow key or Reset changed the element whose popup was open before the raid drag: " .. popup)
            EM2.Popups.CloseAll()
            for k in pairs(raid) do raid[k] = nil end
            for k, v in pairs(saved) do raid[k] = v end
            Public("MSUF_GF_EM2_ShowPreview")()
            world.widgets:RunTimers()
            EM2.Undo.Clear()
        end

        Public("MSUF_EM2_ShowGFPopup")("raid")
        sample = assert(GF._previewFrames.raid[2])
        world.widgets:RunTimers()
        -- A different mouse button and a hidden source are not LeftButton releases.
        cursorX, cursorY = Physical(sample)
        sample:GetScript("OnMouseDown")(sample, "LeftButton")
        cursorX, cursorY = cursorX + 43, cursorY + 19
        sample:GetScript("OnMouseUp")(sample, "RightButton")
        Check(EM2.Ticker.IsDragging() and raid.offsetX == savedX and raid.offsetY == savedY,
            "right release finalized a held raid drag")
        sample:GetScript("OnHide")(sample)
        Check(not EM2.Ticker.IsDragging() and not EM2.Undo.CanUndo(), "hiding an unmoved raid source recorded a move")
        if EM2.Undo.CanUndo() then EM2.Undo.DoUndo() world.widgets:RunTimers() end
        cursorX, cursorY = Physical(sample)
        sample:GetScript("OnMouseDown")(sample, "LeftButton")
        cursorX, cursorY = cursorX + 43, cursorY + 19
        sample:GetScript("OnHide")(sample)
        Check(raid.offsetX == savedX and raid.offsetY == savedY and not EM2.Ticker.IsDragging(),
            "a hidden raid source saved an extra cursor sample")
        if EM2.Undo.CanUndo() then EM2.Undo.DoUndo() world.widgets:RunTimers() end

        -- Stop owns a held move. A recycled member must not finish the next transaction.
        cursorX, cursorY = Physical(sample)
        sample:GetScript("OnMouseDown")(sample, "LeftButton")
        cursorX = cursorX + 36
        ticker:GetScript("OnUpdate")(ticker, .016)
        local heldX = raid.offsetX
        cursorX = cursorX + 40
        EM2.Ticker.Stop(true)
        Check(not EM2.Ticker.IsDragging() and raid.offsetX == heldX and heldX ~= savedX and EM2.Undo.CanUndo(),
            "Stop failed to keep exactly the last previewed raid position and its undo")
        EM2.Ticker.Start()
        EM2.Undo.DoUndo()
        world.widgets:RunTimers()
        Check(raid.offsetX == savedX and raid.offsetY == savedY and EM2.Undo.CanRedo(), "held raid move did not undo")
        local commits, commit = 0, EM2.Undo.CommitChange
        EM2.Undo.CommitChange = function() commits = commits + 1 return commit() end
        cursorX, cursorY = Physical(sample)
        sample:GetScript("OnMouseDown")(sample, "LeftButton")
        sample:GetScript("OnMouseUp")(sample, "LeftButton")
        EM2.Undo.CommitChange = commit
        Check(commits == 0 and EM2.Undo.CanRedo(), "reused raid member committed a stale history transaction")

        -- Held Stop(true) while dragging a riding group-frame lead must commit its opened group history transaction.
        do
            local pCfg = assert(EM2.Registry.Get("gf_priority"))
            local priority = GF.GetPriorityConf()
            local savedPrio = {}
            for k, v in pairs(priority) do savedPrio[k] = v end
            local playerName = core.UF.FrameName("player")
            local oldPlayerGlobal = env[playerName]
            env[playerName] = core.UF.frames.player
            priority.enabled, priority.anchorMode = true, GF.PRIORITY_ANCHOR_MODES.FREE
            priority.anchorToFrame = playerName
            Public("MSUF_GF_EM2_ShowPreview")()
            world.widgets:RunTimers()
            local pBar = assert(pCfg.getFrame())
            NativeGeometry(pBar)
            if pBar._msufGFLogicalAnchor then NativeGeometry(pBar._msufGFLogicalAnchor) end
            EM2.Movers.SyncKey("gf_priority")
            local pHandle = assert(EM2.Movers.Get("gf_priority"))
            NativeGeometry(pHandle)
            local uMover = EM2.Movers.Get("player")
            EM2.Movers.ClearGroup()
            local function ClickMover(m)
                cursorX, cursorY = Physical(m)
                mouseDown = true
                m:GetScript("OnMouseDown")(m, "LeftButton")
                mouseDown = false
                m:GetScript("OnMouseUp")(m, "LeftButton")
                m:GetScript("OnClick")(m, "LeftButton")
            end
            env.IsShiftKeyDown = function() return false end
            ClickMover(uMover)
            env.IsShiftKeyDown = function() return true end
            ClickMover(pHandle)
            env.IsShiftKeyDown = function() return false end
            Check(EM2.Movers.GroupCount() == 2, "Stop(true) riding test did not form a 2-member group")
            local begins, oldBegin = 0, EM2.Undo.BeginChange
            EM2.Undo.BeginChange = function(...) begins = begins + 1 return oldBegin(...) end
            commits = 0
            EM2.Undo.CommitChange = function() commits = commits + 1 return commit() end
            cursorX, cursorY = Physical(pBar)
            mouseDown = true
            pBar:GetScript("OnMouseDown")(pBar, "LeftButton")
            local oldOffsetX = priority.offsetX
            cursorX = cursorX + 40
            ticker:GetScript("OnUpdate")(ticker, .016)
            Check(priority.offsetX == oldOffsetX, "riding group-frame lead moved its own offsetX instead of riding")
            EM2.Ticker.Stop(true)
            EM2.Undo.BeginChange, EM2.Undo.CommitChange = oldBegin, commit
            Check(begins == 1 and commits == 1, "Stop(true) leaked a riding group-frame lead's history transaction (" .. begins .. "/" .. commits .. ")")
            EM2.Ticker.Start()
            mouseDown = false
            pBar:GetScript("OnMouseUp")(pBar, "LeftButton")
            EM2.Movers.ClearGroup()
            env[playerName] = oldPlayerGlobal
            for k in pairs(priority) do priority[k] = nil end
            for k, v in pairs(savedPrio) do priority[k] = v end
            Public("MSUF_GF_EM2_ShowPreview")()
            world.widgets:RunTimers()
            EM2.Movers.SyncKey("gf_raid")
            if EM2.Undo.CanUndo() then EM2.Undo.DoUndo() end
            world.widgets:RunTimers()
            EM2.Popups.CloseAll()
            mouseDown = true
        end
    end

    -- The toolbar picker hands the arrow keys to the picked frame, also when a
    -- group popup had given them to its preview.
    do
        local methods = world.widgets.Methods
        local getText = methods.GetText
        methods.GetText = function(self) return getText(self) or "" end
        methods.SetFocus = function(self) self.focused = true end
        local right
        for _, candidate in ipairs(world.widgets.frames) do
            if candidate.frameName == "MSUF_EM2_NudgeRIGHT" then right = candidate end
        end
        local player, playerX, raidX = db.player, db.player.offsetX, raid.offsetX
        local function PickAndPressRight(key)
            EM2.HUD.ToggleFramePicker()
            for _, row in ipairs(EM2.HUDDock.framePicker._rows) do
                if row:IsShown() and row._msufKey == key then row:GetScript("OnClick")(row, "LeftButton") break end
            end
            Check(EM2.State.GetUnitKey() == key, "the toolbar picker did not select " .. key)
            right:GetScript("OnClick")(right, "LeftButton")
            world.widgets:RunTimers()
        end
        PickAndPressRight("gf_raid")
        Check(raid.offsetX == raidX + 1 and player.offsetX == playerX, "the arrow key missed the picked raid group")
        PickAndPressRight("player")
        Check(raid.offsetX == raidX + 1, "the arrow key moved the raid group picked before Player")
        Check(player.offsetX == playerX + 1, "the arrow key did not move the picked Player frame")
        PickAndPressRight("gf_raid")
        Check(raid.offsetX == raidX + 2 and player.offsetX == playerX + 1, "the raid group picked again lost the arrow keys")
        EM2.Popups.CloseAll()
        player.offsetX, raid.offsetX = playerX, raidX
        core.UF.Config.RefreshUnit("player")
        core.UF.Factory.ForceReanchor("player")
        Public("MSUF_GF_EM2_ShowPreview")()
        world.widgets:RunTimers()
        EM2.Undo.Clear()
    end

    Public("MSUF_EM2_ShowGFPopup")("raid")
    local popup
    for _, candidate in ipairs(world.widgets.frames) do
        if candidate.frameName == "MSUF_EM2_GFPopup_raid" then popup = candidate end
    end
    assert(popup and popup.xBox and popup.yBox, "raid position boxes missing")
    do
        local slider = assert(popup.previewSlider)
        local low, high = slider:GetMinMaxValues()
        Check(low == 10 and high == 40 and slider.valueStep == 1 and slider:GetValue() == 40, "raid preview slider range")
        Check(slider.valueText:GetText() == "10/40", "raid sample count ignored the layout cap")
        raid.maxColumns = 8
        local change = slider:GetScript("OnValueChanged")
        local original, calls = GF.ShowPreview, 0
        GF.ShowPreview = function(kind, ...)
            Check(kind == "raid", "raid slider repainted another group")
            calls = calls + 1
            return original(kind, ...)
        end
        change(slider, 25)
        change(slider, 17)
        FlushGroupPreview()
        world.widgets:RunTimers()
        GF.ShowPreview = original
        Check(calls == 1 and GF._previewShownCounts.raid == 17, "raid preview did not coalesce to 17")
        Check(#GF._previewFrames.raid == 17 and GF._previewFrames.raid[17]:IsShown(), "raid preview retained extra dummies")
        popup:Hide()
        Check(not GF._previewActive.raid and #GF._previewFrames.raid == 0, "direct hide left raid members visible")
        Public("MSUF_EM2_ShowGFPopup")("raid")
        Check(slider:GetValue() == 17, "popup lost raid sample count")
        CheckScreenSize(popup, GF._previewFrames.raid[1], "reopened raid")
        do
            local sample = ReadyRaidMember()
            EM2.Movers.SelectDragged("player", EM2.Registry.Get("player"))
            env.IsShiftKeyDown = function() return true end
            cursorX, cursorY = Physical(sample)
            mouseDown = true
            sample:GetScript("OnMouseDown")(sample, "LeftButton")
            Check(EM2.Movers.GroupCount() == 2 and not popup:IsShown(), "shift press did not join the group")
            Check(not sample._msufGFEM2Dragging, "released sample still owns shift drag")
            mouseDown = false
            ticker:GetScript("OnUpdate")(ticker, .016)
            Check(not EM2.Ticker.IsDragging(), "shift press kept the ticker active")
            env.IsShiftKeyDown = function() return false end
            CheckRaidShade(EM2.Movers.Get("gf_raid"), EM2.Movers.Get("player"))
            EM2.Movers.ClearGroup()
            Public("MSUF_EM2_ShowGFPopup")("raid")
        end
        for _, count in ipairs({ 10, 40 }) do
            change(slider, count)
            FlushGroupPreview()
            world.widgets:RunTimers()
            Check(GF._previewShownCounts.raid == count and tonumber(slider.valueText:GetText()) == count, "raid sample count mismatch")
        end
        -- By group size scaling applies to the Edit Mode raid sample without touching the solo live scale cache.
        do
            local savedMode, savedW, savedH, savedS10, savedS26 = raid.frameScaleMode, raid.width, raid.height, raid.scaleAt10, raid.scaleOver25
            local savedTiers = raid.layoutTiersEnabled
            raid.frameScaleMode, raid.layoutTiersEnabled = "auto", false
            raid.width, raid.height, raid.scaleAt10, raid.scaleOver25 = 100, 40, 100, 70
            change(slider, 10)
            FlushGroupPreview()
            world.widgets:RunTimers()
            local f10 = GF._previewFrames.raid[1]
            CheckScreenSize(popup, f10, "10-player raid member")
            local s10 = f10:GetEffectiveScale() / world.widgets.UIParent:GetEffectiveScale()
            Check(math.abs(f10:GetWidth() * s10 - 100) < 0.5 and math.abs(f10:GetHeight() * s10 - 40) < 0.5,
                "auto-scaled 10-player raid sample had the wrong effective size")
            change(slider, 40)
            FlushGroupPreview()
            world.widgets:RunTimers()
            local f40 = GF._previewFrames.raid[1]
            local s40 = f40:GetEffectiveScale() / world.widgets.UIParent:GetEffectiveScale()
            Check(math.abs(f40:GetWidth() * s40 - 70) < 0.5 and math.abs(f40:GetHeight() * s40 - 28) < 0.5,
                "auto-scaled 40-player raid sample ignored By group size scaling")
            local savedTW, savedTH = raid.tier40Width, raid.tier40Height
            local function CheckGrid(w, h)
                local frames, layout = GF._previewFrames.raid, GF._previewLayoutFrame.raid
                local first = frames[1]
                local scale = first:GetEffectiveScale() / ui:GetEffectiveScale()
                local label = ("raid sample %dx%d: "):format(w, h)
                CheckScreenSize(popup, first, "raid member " .. w .. "x" .. h)
                local _, _, _, _, y = frames[2]:GetPoint()
                Check(first:GetWidth() * scale == w and first:GetHeight() * scale == h, label .. "wrong effective size")
                Check(first.MSUFSpec.width == w and first.MSUFSpec.height == h, label .. "button spec differs from its grid")
                Check((math.abs(y) - first:GetHeight()) * scale == 3, label .. "expected a rounded 3 px gap")
                local width, height = 8 * w + 7 * 3, 5 * h + 4 * 3
                Check(layout:GetWidth() == width and layout:GetHeight() == height, label .. "wrong sample block")
                Check(logical:GetWidth() == width and logical:GetHeight() == height, label .. "wrong mover anchor")
                Check(raid._resolvedFrameScale == nil and GF.ScaleFrameValue("raid", 100) == 100 and GF.ResolveFrameScale("raid") == 1,
                    label .. "overwrote the solo scale")
            end
            CheckGrid(70, 28)
            popup:Hide()
            Public("MSUF_EM2_ShowGFPopup")("raid")
            CheckScreenSize(popup, GF._previewFrames.raid[1], "reopened 40-player raid")
            raid.layoutTiersEnabled = true
            for _, sizes in ipairs({ { 123, 0, 123, 28 }, { 0, 29, 70, 29 }, { 123, 29, 123, 29 } }) do
                raid.tier40Width, raid.tier40Height = sizes[1], sizes[2]
                raid.preserveRaidGroups = sizes[2] > 0
                change(slider, 10)
                FlushGroupPreview()
                change(slider, 40)
                FlushGroupPreview()
                world.widgets:RunTimers()
                CheckGrid(sizes[3], sizes[4])
            end
            raid.tier40Width, raid.tier40Height, raid.preserveRaidGroups = savedTW, savedTH, false
            raid.frameScaleMode, raid.layoutTiersEnabled = savedMode, savedTiers
            raid.width, raid.height, raid.scaleAt10, raid.scaleOver25 = savedW, savedH, savedS10, savedS26
            Public("MSUF_GF_EM2_ShowPreview")()
            world.widgets:RunTimers()
        end
        change(slider, 23)
        FlushGroupPreview()
        registry.onExit()
        registry.onEnter()
        Public("MSUF_EM2_ShowGFPopup")("raid")
        Check(slider:GetValue() == 40 and GF._previewShownCounts.raid == 40, "new Edit Mode retained the sample size")
        -- A size tier allows smaller and wider frames than the base size, also with the ratio locked.
        do
            local saved = {}
            for _, tier in ipairs({ "tier10", "tier20", "tier25", "tier40" }) do
                saved[tier .. "Width"], saved[tier .. "Height"] = raid[tier .. "Width"] or false, raid[tier .. "Height"] or false
                raid[tier .. "Width"], raid[tier .. "Height"] = 60, 20
            end
            saved.layoutTiersEnabled = raid.layoutTiersEnabled or false
            raid.layoutTiersEnabled = true
            local function Lock() popup.ratioBtn:GetScript("OnClick")(popup.ratioBtn, "LeftButton") end
            local function Type(box, value)
                box:SetText(tostring(value))
                box:GetScript("OnEnterPressed")(box)
                world.widgets:RunTimers()
            end
            popup.Sync()
            Lock()
            Type(popup.wBox, 36)
            Check(raid.tier40Width == 36 and raid.tier40Height == 12, "locked ratio stopped a tier's height at the base minimum")
            Type(popup.hBox, 10)
            Check(raid.tier40Width == 30 and raid.tier40Height == 10, "locked ratio stopped a tier's width at the base minimum")
            Type(popup.hBox, 160)
            Check(raid.tier40Width == 480 and raid.tier40Height == 160, "locked ratio stopped a tier's width at the base maximum")
            Lock()
            for key, value in pairs(saved) do raid[key] = value or nil end
            Public("MSUF_GF_EM2_ShowPreview")()
            world.widgets:RunTimers()
            popup.Sync()
        end
        raid.maxColumns = 2
        Public("MSUF_GF_EM2_ShowPreview")()
        world.widgets:RunTimers()
    end
    local xBox, yBox = popup.xBox, popup.yBox
    -- A pending coordinate is a separate edit, just like it is for a unit mover.
    do
        EM2.Undo.Clear()
        local sample = GF._previewFrames.raid[2]
        local savedX, savedY = raid.offsetX, raid.offsetY
        xBox.focused = true
        xBox:SetText("77")
        cursorX, cursorY = Physical(sample)
        sample:GetScript("OnMouseDown")(sample, "LeftButton")
        Check(not xBox:HasFocus() and raid.offsetX == 77, "raid drag began before committing its focused input")
        cursorX, cursorY = cursorX + 43, cursorY + 19
        sample:GetScript("OnMouseUp")(sample, "LeftButton")
        world.widgets:RunTimers()
        local movedX, movedY = raid.offsetX, raid.offsetY
        xBox:ClearFocus()
        world.widgets:RunTimers()
        Check(movedX ~= 77 and raid.offsetX == movedX and raid.offsetY == movedY, "delayed blur overwrote the raid drag")
        EM2.Undo.DoUndo()
        world.widgets:RunTimers()
        Check(raid.offsetX == 77 and raid.offsetY == savedY, "raid drag undo lost the typed value")
        EM2.Undo.DoUndo()
        world.widgets:RunTimers()
        Check(raid.offsetX == savedX and raid.offsetY == savedY, "typed raid coordinate lacked its own undo")
    end
    local function FindSteps(box)
        local _, plus = box:GetPoint()
        local minus
        for _, candidate in ipairs(world.widgets.frames) do
            local _, relative = candidate:GetPoint()
            if relative == box and candidate:GetScript("OnClick") then minus = candidate end
        end
        assert(minus and plus and plus:GetScript("OnClick"), "raid step buttons missing")
        return minus, plus
    end
    local xMinus, xPlus = FindSteps(xBox)
    local yMinus, yPlus = FindSteps(yBox)
    local function Click(button)
        button:GetScript("OnClick")(button)
    end
    local function Enter(box, value)
        box:SetText(tostring(value))
        box:GetScript("OnEnterPressed")(box)
        world.widgets:RunTimers()
    end
    local function CheckRaidSteps(label, anchor, sample)
        popup.Sync()
        local savedX, savedY = raid.offsetX, raid.offsetY
        local startX, startY = CenterUI(anchor)
        Check(tonumber(xBox:GetText()) == savedX and tonumber(yBox:GetText()) == savedY,
            label .. ": displayed position is not the saved anchor offset")
        Public("MSUF_EM2_HideGFPopup")("raid")
        Public("MSUF_EM2_ShowGFPopup")("raid")
        Enter(popup.wBox, 155)
        local unchangedX, unchangedY = CenterUI(anchor)
        Check(raid.offsetX == savedX and raid.offsetY == savedY and unchangedX == startX and unchangedY == startY,
            label .. ": opening, reopening or resizing moved a saved position")
        Enter(popup.wBox, 150)

        for _, offsets in ipairs({ { -240, 110 }, { 260, -160 }, { 0, 0 } }) do
            local oldY = raid.offsetY
            Enter(xBox, offsets[1])
            Check(raid.offsetX == offsets[1] and raid.offsetY == oldY, label .. ": typed X changed the wrong offset")
            Enter(yBox, offsets[2])
            local x, y = CenterUI(anchor)
            local screenX, screenY = ui:GetCenter()
            Check(raid.offsetX == offsets[1] and raid.offsetY == offsets[2],
                label .. ": typed Y changed the wrong offset")
            Check(math.abs(x - screenX - offsets[1]) < 0.001 and math.abs(y - screenY - offsets[2]) < 0.001,
                label .. ": typed offsets missed their target on screen")
            Check(tonumber(xBox:GetText()) == offsets[1] and tonumber(yBox:GetText()) == offsets[2],
                label .. ": the readout differs from the typed offsets")
        end

        local centerX, centerY = CenterUI(anchor)
        local sampleX, sampleY
        if sample then sampleX, sampleY = CenterUI(sample) end
        for _, step in ipairs({ { xMinus, -1, 0 }, { yPlus, -1, 1 }, { xPlus, 0, 1 },
            { xPlus, 1, 1 }, { yMinus, 1, 0 }, { xMinus, 0, 0 } }) do
            Click(step[1])
            Check(tonumber(xBox:GetText()) == step[2] and tonumber(yBox:GetText()) == step[3],
                label .. ": the readout did not advance immediately")
            world.widgets:RunTimers()
            local _, hudX, hudY = EM2.HUDSelection.SelectionValues("gf_raid")
            Check(hudX == step[2] and hudY == step[3], label .. ": the HUD still shows edge coordinates")
            local x, y = CenterUI(anchor)
            Check(raid.offsetX == step[2] and raid.offsetY == step[3]
                and math.abs(x - centerX - step[2]) < 0.001 and math.abs(y - centerY - step[3]) < 0.001,
                label .. ": a step did not move the requested axis by one")
            if sample then
                local sx, sy = CenterUI(sample)
                Check(math.abs(sx - sampleX - step[2]) < 0.001 and math.abs(sy - sampleY - step[3]) < 0.001,
                    label .. ": visible preview did not follow the new position")
            end
        end

        xBox.focused = true
        xBox:SetText("-55")
        Click(xPlus)
        Click(xPlus)
        Check(xBox:GetText() == "-53", label .. ": focused readout failed to show two steps")
        xBox:ClearFocus()
        world.widgets:RunTimers()
        Check(raid.offsetX == -53 and raid.offsetY == 0, label .. ": blur replayed a pending position")

        EM2.Undo.Clear()
        xBox.focused = true
        Click(xPlus)
        world.widgets:RunTimers(300)
        EM2.Undo.DoUndo()
        world.widgets:RunTimers(300)
        Check(raid.offsetX == -53 and xBox:GetText() == "-53" and xBox:HasFocus(),
            label .. ": focused X did not reflect Undo")
        EM2.Undo.DoRedo()
        world.widgets:RunTimers(300)
        Check(raid.offsetX == -52 and xBox:GetText() == "-52" and xBox:HasFocus(),
            label .. ": focused X did not reflect Redo")
        xBox:SetText("-60")
        EM2.Undo.DoUndo()
        world.widgets:RunTimers(300)
        Check(raid.offsetX == -53 and xBox:GetText() == "-60", label .. ": history discarded an active draft")
        EM2.QuickPopup.DiscardFocusedEdits()
        popup.Sync()
        Enter(xBox, "1e300")
        Check(raid.offsetX == -53 and xBox:GetText() == "-53", label .. ": invalid offset replaced the saved position")

        world.widgets:SetCombat(true)
        xBox.focused = true
        xBox:SetText("-123")
        xBox:ClearFocus()
        Check(raid.offsetX == -53 and xBox._msufShownText == "-53", label .. ": combat acknowledged an uncommitted draft")
        world.widgets:SetCombat(false)
        popup.Sync()

        local tier = sample and "tier40" or "tier10"
        raid.layoutTiersEnabled = true
        raid[tier .. "Position"] = false
        popup.Sync()
        xBox.focused = true
        xBox:SetText("777")
        raid[tier .. "Position"], raid[tier .. "X"], raid[tier .. "Y"] = true, 22.25, -15.25
        popup.Sync()
        xBox:ClearFocus()
        Check(xBox:GetText() == "22.25" and yBox:GetText() == "-15.25"
            and raid[tier .. "X"] == 22.25 and raid.offsetX == -53,
            label .. ": a focused base-layout draft was replayed into a different tier")
        Enter(xBox, 18)
        Check(raid[tier .. "X"] == 18 and raid[tier .. "Y"] == -15.25 and raid.offsetX == -53 and raid.offsetY == 0,
            label .. ": typed tier X wrote into the base layout or the other axis")
        EM2.Undo.Clear()
        xBox.focused = true
        xBox:SetText("777")
        raid.layoutTiersEnabled = false
        xBox:ClearFocus()
        world.widgets:RunTimers(300)
        Check(raid.offsetX == -53 and raid[tier .. "X"] == 18 and not EM2.Undo.CanUndo(),
            label .. ": stale draft changed a tier or added Undo")
        popup.Sync()

        raid.offsetX, raid.offsetY = -2000.25, 0.25
        popup.Sync()
        Check(xBox:GetText() == "-2000.25" and yBox:GetText() == "0.25", label .. ": saved fractions were hidden")
        Click(xMinus)
        Click(xMinus)
        world.widgets:RunTimers()
        Check(raid.offsetX == -2002.25 and raid.offsetY == 0.25,
            label .. ": stepping rounded or reset a saved offset")
    end
    CheckRaidSteps("raid preview", logical, GF._previewFrames.raid[1])
    -- Relative-height scaling leaves more digits than the idle position boxes can show.
    do
        local x, y = -193.5 * 768 / 1097.142822265625, 205.5 * 768 / 1097.142822265625
        local function Focus(box)
            box.focused = true
            box:GetScript("OnEditFocusGained")(box)
        end
        raid.offsetX, raid.offsetY = x, y
        EM2.Undo.Clear()
        popup.Sync()
        Check(xBox:GetText() == "-135.45" and yBox:GetText() == "143.85", "scaled offsets overflow the idle boxes")
        Focus(xBox)
        Check(xBox:GetText() == tostring(x), "X did not expose the full offset for editing")
        -- During a mouse transfer HasFocus can still be true inside OnEditFocusLost.
        xBox:GetScript("OnEditFocusLost")(xBox)
        xBox.focused = false
        Check(xBox:GetText() == "-135.45", "X remained expanded after focus transfer")
        Focus(yBox)
        Check(yBox:GetText() == tostring(y), "Y did not expose the full offset for editing")
        Enter(yBox, "1e300")
        Check(raid.offsetY == y and yBox:GetText() == "143.85", "invalid Y failed to restore the idle readout")
        Public("MSUF_EM2_HideGFPopup")("raid")
        Public("MSUF_EM2_ShowGFPopup")("raid")
        Check(raid.offsetX == x and raid.offsetY == y and not EM2.Undo.CanUndo()
            and xBox:GetText() == "-135.45" and yBox:GetText() == "143.85",
            "focus, invalid input or reopening committed the compact position")
        Click(xPlus)
        Check(raid.offsetX == x + 1 and xBox:GetText() == "-134.45", "idle step used the rounded X")
        Focus(xBox)
        Click(xMinus)
        Check(raid.offsetX == x and xBox:GetText() == tostring(x), "focused step used the rounded X")
        xBox:SetText("7.125")
        popup.Sync()
        Check(xBox:GetText() == "7.125", "position sync lost a focused draft")
        xBox:GetScript("OnEscapePressed")(xBox)
        world.widgets:RunTimers()
        Check(raid.offsetX == x and raid.offsetY == y and xBox:GetText() == "-135.45", "escape replayed a draft")
        Focus(xBox)
        Enter(xBox, "-135.4501")
        Check(raid.offsetX == -135.4501 and xBox:GetText() == "-135.45", "typed offset lost precision")
        Focus(xBox)
        Check(xBox:GetText() == "-135.4501", "same idle text kept a stale edit value")
        xBox:ClearFocus()
        raid.offsetX = 12
        popup.Sync()
        Focus(xBox)
        raid.offsetX = x
        popup.Sync()
        Check(xBox:GetText() == tostring(x), "focused short offset did not expand on a long update")
        xBox:SetText("42.125")
        raid.offsetX = x + 1
        popup.Sync()
        Check(xBox:GetText() == "42.125", "changed position replaced a focused draft")
        xBox:GetScript("OnEscapePressed")(xBox)
        Check(xBox:GetText() == "-134.45" and raid.offsetX == x + 1, "escape restored an obsolete offset")
        raid.offsetX = 12
        popup.Sync()
        Focus(xBox)
        xBox:SetText("-135.4501")
        Click(xPlus)
        Check(raid.offsetX == -135.4501 + 1 and xBox:GetText() == "-134.4501",
            "step after a short-to-long edit lost the full committed value")
        xBox:ClearFocus()
        world.widgets:RunTimers()
        Check(raid.offsetX == -135.4501 + 1 and xBox:GetText() == "-134.45", "blur replayed a compact step")
        EM2.Undo.Clear()
    end
    raid.offsetX, raid.offsetY = 0, -220
    -- A group attached to a frame of another scale moves by the drag's distance.
    do
        local sample, anchorPoint = GF._previewFrames.raid[2], raid.anchorPoint
        local scaled = env.CreateFrame("Frame", "MovementScaledAnchor", ui)
        env.MovementScaledAnchor = scaled
        NativeGeometry(scaled)
        scaled:SetSize(100, 40)
        raid.anchorToFrame = "MovementScaledAnchor"
        for _, case in ipairs({ { 1.25, "CENTER" }, { 0.8, "TOPLEFT" }, { 1, "CENTER" } }) do
            local scale, label = case[1], "raid on an anchor of scale " .. case[1]
            raid.anchorPoint, raid.offsetX, raid.offsetY = case[2], 0, -100
            scaled:SetScale(scale)
            scaled:ClearAllPoints()
            scaled:SetPoint("CENTER", ui, "BOTTOMLEFT", 600 / scale, 400 / scale)
            Public("MSUF_GF_EM2_ShowPreview")()
            world.widgets:RunTimers()
            local startX, startY = CenterUI(logical)
            mouseDown = true
            cursorX, cursorY = Physical(sample)
            sample:GetScript("OnMouseDown")(sample, "LeftButton")
            cursorX, cursorY = cursorX + 40 * ui:GetScale(), cursorY + 20 * ui:GetScale()
            sample:GetScript("OnMouseUp")(sample, "LeftButton")
            world.widgets:RunTimers()
            local endX, endY = CenterUI(logical)
            Check(raid.offsetX == 40 and raid.offsetY == -80, label .. ": the drag saved other offsets than its distance")
            Check(Near(endX - startX, 40) and Near(endY - startY, 20), label .. ": the group jumped away from the cursor on release")
        end
        raid.anchorToFrame, raid.anchorPoint, raid.offsetX, raid.offsetY = nil, anchorPoint, 0, -220
        env.MovementScaledAnchor = false
        EM2.Undo.Clear()
    end
    -- The raid sizes share one Anchor, one Attach to and one screen height. A size with its own place stays where the player put it when
    -- the place of the other sizes is reset, and that one goes where the reset puts it without such a size: to a fresh profile's place.
    local function CheckReset(label, kind, block, tier, ShowCount)
        local groupConf, saved = GF.GetConf(kind), {}
        for key, value in pairs(groupConf) do saved[key] = value end
        groupConf.layoutTiersEnabled, groupConf.frameScaleMode = true, "auto"
        for _, other in ipairs({ "tier10", "tier20", "tier25", "tier40" }) do groupConf[other .. "Position"] = false end
        local anchor = env.CreateFrame("Frame", "MovementResetAnchor", ui)
        env.MovementResetAnchor = anchor
        NativeGeometry(anchor)
        anchor:SetSize(100, 40)
        anchor:SetScale(0.8)
        anchor:SetPoint("CENTER", ui, "BOTTOMLEFT", 900 / 0.8, 300 / 0.8)
        local function Reset()
            Public("MSUF_GF_EM2_ResetPosition")(kind) -- the toolbar's Reset and the popup's Reset position
            world.widgets:RunTimers()
        end
        local function Place()
            local x, y = CenterUI(block)
            return ("%.0f, %.0f"):format(x, y), x, y
        end
        Reset()
        local freshText, freshX, freshY = Place()
        groupConf[tier .. "Position"], groupConf.screenPositionMode = true, "relativeHeight"
        for _, case in ipairs({ { "TOPLEFT" }, { "LEFT", olderScreen = true }, { "BOTTOMRIGHT", "MovementResetAnchor" },
            { "TOPRIGHT", "MovementResetAnchor", hidden = true } }) do
            local where = ("%s, Anchor %s, Attach to %s%s: "):format(label, case[1], case[2] and "a frame" or "Screen",
                case.hidden and " that is hidden" or "")
            local height = case[2] and 1200 or ui:GetHeight()
            groupConf.anchorPoint, groupConf.point, groupConf.anchorToFrame, groupConf.relativePoint = case[1], case[1], case[2], nil
            groupConf.offsetX, groupConf.offsetY, groupConf.screenPositionHeight = 37, 41, height
            groupConf[tier .. "X"], groupConf[tier .. "Y"] = 14, 4
            anchor:SetShown(not case.hidden)
            local own
            if ShowCount then
                ShowCount(10)
                own = Place()
                ShowCount(40)
            end
            -- A raid that was not on screen since the UI scale changed still carries the numbers of the other screen height.
            if case.olderScreen then
                groupConf.screenPositionHeight, groupConf[tier .. "X"], groupConf[tier .. "Y"] = height * 2, 28, 8
            end
            Reset()
            local text, x, y = Place()
            Check(math.abs(x - freshX) <= 1 and math.abs(y - freshY) <= 1, where .. "the reset block stands at " .. text
                .. ", a fresh profile has it at " .. freshText)
            Check(GF.GetAnchorPoint(groupConf) == case[1] and groupConf.anchorToFrame == case[2] and groupConf.screenPositionHeight == height
                and groupConf[tier .. "X"] == 14 and groupConf[tier .. "Y"] == 4,
                where .. "the reset changed what the own place of another raid size counts from")
            if ShowCount then
                ShowCount(10)
                local after = Place()
                Check(after == own, where .. "the 10 player layout with its own place jumped from " .. own .. " to " .. after)
                ShowCount(40)
            end
        end
        env.MovementResetAnchor = false
        for key in pairs(groupConf) do if saved[key] == nil then groupConf[key] = nil end end
        for key, value in pairs(saved) do groupConf[key] = value end
        Public("MSUF_GF_EM2_ShowPreview")()
        world.widgets:RunTimers()
        EM2.Undo.Clear()
    end
    CheckReset("raid preview", "raid", logical, "tier10", function(count)
        popup.previewSlider:GetScript("OnValueChanged")(popup.previewSlider, count)
        FlushGroupPreview()
        world.widgets:RunTimers()
    end)
    if core.Client.SupportsGroupKind("mythicraid") then
        local mythic = GF.GetConf("mythicraid")
        local enabled = mythic.enabled
        mythic.enabled = true
        Public("MSUF_GF_EM2_ShowPreview")()
        world.widgets:RunTimers()
        local block = assert(EM2.Registry.Get("gf_mythicraid").getFrame()._msufGFLogicalAnchor, "mythic raid preview anchor missing")
        NativeGeometry(block)
        local mythicMover = EM2.Registry.Get("gf_mythicraid").getFrame()
        Check(mythicMover._msufOutlineOnly and not GF._previewActive.mythicraid, "mythic raid started with names")
        Public("MSUF_EM2_ShowGFPopup")("mythicraid")
        Check(GF._previewActive.mythicraid and #GF._previewFrames.mythicraid == 20, "mythic raid popup missing members")
        CheckRaidIsolation("mythicraid")
        Public("MSUF_EM2_HideGFPopup")("mythicraid")
        world.widgets:RunTimers()
        Check(mythicMover._msufOutlineOnly and not GF._previewActive.mythicraid, "mythic raid did not close")
        local oldWidth = mythic.width
        mythic.width = (oldWidth or 80) + 32
        CheckReset("mythic raid preview", "mythicraid", block, "tier10")
        mythic.width = oldWidth
        mythic.enabled = enabled
    end
    inRaid = true
    GF.InvalidateLayoutRoster()
    assert(GF.SetupHeader("raid", "raid"), "live raid header missing")
    local live = assert(GF.anchors.raid, "live raid anchor missing")
    NativeGeometry(live)
    Public("MSUF_GF_EM2_ShowPreview")()
    world.widgets:RunTimers()
    Check(registry.getFrame()._msufGFLiveAnchor == live, "raid popup did not switch to live bounds")
    popup.previewSlider:GetScript("OnValueChanged")(popup.previewSlider, 15)
    popup.Sync()
    Check(popup.previewSlider:GetValue() == 40 and popup.previewSlider:GetAlpha() < 1, "live raid accepted a dummy count")
    CheckRaidSteps("live raid", live)
    -- The position is saved again on every step of a drag, so a step that ends between two units must not shift the result.
    do
        local mover = EM2.Movers.Get("gf_raid")
        raid.offsetX, raid.offsetY = 0, -220
        for _, case in ipairs({ { 7, 13 }, { -25, -9 }, { 41, 5 } }) do
            GF.RefreshGeometry("raid")
            EM2.Movers.SyncAll()
            local startX, startY, scale = raid.offsetX, raid.offsetY, ui:GetEffectiveScale()
            local liveX, liveY = CenterUI(live)
            mouseDown = true
            cursorX, cursorY = Physical(mover)
            mover:GetScript("OnMouseDown")(mover, "LeftButton")
            for _ = 1, 2 do
                cursorX, cursorY = cursorX + case[1] * scale / 2, cursorY + case[2] * scale / 2
                for _ = 1, 3 do ticker:GetScript("OnUpdate")(ticker, .06) end
            end
            mouseDown = false
            mover:GetScript("OnMouseUp")(mover, "LeftButton")
            world.widgets:RunTimers()
            local x, y = CenterUI(live)
            Check(raid.offsetX - startX == case[1] and raid.offsetY - startY == case[2]
                and math.abs(x - liveX - case[1]) < 0.001 and math.abs(y - liveY - case[2]) < 0.001,
                ("live raid: the mouse moved by %d/%d, the saved position by %g/%g and the frames by %g/%g"):format(case[1], case[2],
                    raid.offsetX - startX, raid.offsetY - startY, x - liveX, y - liveY))
        end
        raid.offsetX, raid.offsetY = -53, 0
        GF.RefreshGeometry("raid")
        EM2.Undo.Clear()
    end
    CheckReset("live raid", "raid", live, "tier40")
    -- The screen clamp of a live group anchor measures a scaled parent in UIParent units.
    do
        local clamp = Public("MSUF_UF_ClampAnchorOffsetOnScreen")
        local scaled = env.CreateFrame("Frame", nil, ui)
        NativeGeometry(scaled)
        scaled:SetSize(100, 40)
        local limit = ui:GetWidth() - 150 - 1500
        for _, scale in ipairs({ 1.25, 0.8, 1 }) do
            scaled:SetScale(scale)
            scaled:ClearAllPoints()
            scaled:SetPoint("CENTER", ui, "BOTTOMLEFT", 1500 / scale, 400 / scale)
            local x, y, moved = clamp("CENTER", "CENTER", scaled, 0, 0, 300, 100)
            Check(x == 0 and y == 0 and moved == false, "a box inside the screen was moved at parent scale " .. scale)
            x, y, moved = clamp("CENTER", "CENTER", scaled, 100, 0, 300, 100)
            Check(math.abs(x - limit) < 0.001 and y == 0 and moved == true, "a box past the screen edge was not kept inside at parent scale " .. scale)
        end
    end
    Public("MSUF_EM2_HideGFPopup")("raid")
end

-- Drive the real popup button handlers. The frame spans screen center in both
-- directions, so its X readout must move through zero with the frame.
do
    env.IsControlKeyDown, env.IsShiftKeyDown, env.IsAltKeyDown = function() return false end,
        function() return false end, function() return false end
    local function SetScale(uiScale, unitScale)
        db.general.msufUiScale = unitScale
        db.general.UIScale = { Enabled = true, Scale = uiScale }
        ui:SetScale(uiScale)
    end
    SetScale(768 / physicalHeight, 1)

    local function Popup(name)
        for _, widget in ipairs(world.widgets.frames) do
            if widget.frameName == name then return widget end
        end
        error("missing popup: " .. name)
    end

    local function Click(box, amount)
        local point, adjacent = box:GetPoint()
        local button = adjacent
        if (point == "RIGHT") ~= (amount > 0) then
            button = nil
            for _, widget in ipairs({ box:GetParent():GetChildren() }) do
                local _, relative = widget:GetPoint()
                if relative == box and widget:GetScript("OnClick") then button = widget end
            end
        end
        assert(button and button:GetScript("OnClick"), "missing X step button")(button)
        world.widgets:RunTimers()
    end

    local function CrossZero(label, popup, region)
        Check(tonumber(popup.xBox:GetText()) == -1, label .. ": initial X is not the frame center")
        for _, step in ipairs({ { 1, 0 }, { 1, 1 }, { -1, 0 }, { -1, -1 } }) do
            local x, y = CenterUI(region)
            Click(popup.xBox, step[1])
            local nextX, nextY = CenterUI(region)
            Check(math.abs(nextX - x - step[1]) < 0.001 and nextY == y
                and tonumber(popup.xBox:GetText()) == step[2], label .. ": X step did not move smoothly through zero")
        end
    end

    local unit = core.UF.frames.player
    local settings = db.player
    local function ResetUnit(unitScale, point, x, y)
        unit:SetScale(unitScale)
        settings.point, settings.relativePoint, settings.anchorToUnitframe = point, "CENTER", "GLOBAL"
        settings.anchorFrameName, settings.screenPositionMode = nil, nil
        settings.width, settings.height, settings.offsetX, settings.offsetY = 275, 40, x, y
        core.UF.Config.RefreshUnit("player")
        assert(core.UF.Apply("player"))
        EM2.Movers.SyncKey("player")
        assert(EM2.UnitPopup.Open("player", EM2.Movers.Get("player")))
        world.widgets:RunTimers()
        EM2.UnitPopup.Sync()
        return Popup("MSUF_EM2_UnitPopup")
    end
    -- At non-unit scale the popup stores fractional offsets. Each arrow changes just its axis,
    -- using the same displayed step as the corresponding popup button.
    do
        local popup = ResetUnit(.8, "CENTER", -100, -86.25)
        Click(popup.xBox, 1)
        local steppedX = settings.offsetX
        Click(popup.yBox, 1)
        local steppedY = settings.offsetY
        EM2.UnitPopup.Close()
        ResetUnit(.8, "CENTER", -100, -86.25)
        EM2.State.SetUnitKey("player")
        assert(EM2.Nudge.By(1, 0))
        world.widgets:RunTimers()
        Check(settings.offsetY == -86.25, "horizontal nudge rounded the untouched Y offset")
        Check(settings.offsetX == steppedX, "horizontal nudge disagrees with the scaled X step")
        EM2.UnitPopup.Close()
        ResetUnit(.8, "CENTER", steppedX, -86.25)
        assert(EM2.Nudge.By(0, 1))
        world.widgets:RunTimers()
        Check(settings.offsetX == steppedX, "vertical nudge rounded the untouched X offset")
        Check(settings.offsetY == steppedY, "vertical nudge disagrees with the scaled Y step")
        EM2.UnitPopup.Close()
        local position = EM2.Util.FramePositionValues
        EM2.Util.FramePositionValues = function(frame)
            if frame ~= unit then return position(frame) end
        end
        for _, sign in ipairs({ 1, -1 }) do
            settings.offsetY = sign * 4095.5
            assert(EM2.Nudge.By(0, sign))
            Check(settings.offsetY == sign * 4096 and settings.offsetX == steppedX, "missing rectangle lost the Y nudge limit")
        end
        EM2.Util.FramePositionValues = position
    end
    local p = ResetUnit(1, "CENTER", -1, -86)
    CrossZero("player frame", p, unit)
    p.xBox.focused = true
    p.xBox:SetText("7")
    Click(p.xBox, 1)
    Check(tonumber(p.xBox:GetText()) == 8 and settings.offsetX == 8,
        "player frame: +/- failed to commit a pending X draft before stepping")
    p.xBox:ClearFocus()
    EM2.UnitPopup.Close()

    p = ResetUnit(1, "CENTER", -326, -180)
    local function Commit(box, value)
        box:SetText(tostring(value))
        box:GetScript("OnEnterPressed")(box)
        world.widgets:RunTimers()
    end
    Commit(p.xBox, -140)
    Check(tonumber(p.xBox:GetText()) == -140, "typed X did not settle")
    Commit(p.wBox, 210)
    Commit(p.hBox, 34)
    CheckScreenSize(p, unit, "committed player size")
    Check(tonumber(p.xBox:GetText()) == -140 and settings.width == 210 and settings.height == 34,
        "resizing lost the center X just entered in this popup")
    EM2.UnitPopup.Close()
    p = ResetUnit(1, "CENTER", -326, -180)
    -- The edge conversion rounds both the displayed edge and the saved offset.
    local inward = unit:GetRight()
    Commit(p.wBox, 211)
    Check(math.abs(unit:GetRight() - inward) <= 1, "an earlier X edit leaked into a new size-only edit")
    EM2.UnitPopup.Close()

    p = ResetUnit(1, "LEFT", -250, -86)
    local oldLeft, oldY = unit:GetLeft(), settings.offsetY
    p.wBox:SetText("301")
    p.wBox:GetScript("OnEnterPressed")(p.wBox)
    world.widgets:RunTimers()
    Check(settings.width == 301 and settings.height == 40 and settings.offsetY == oldY
        and unit:GetLeft() == oldLeft, "legacy left anchor shifted on resize")
    EM2.UnitPopup.Close()

    physicalHeight = 900
    SetScale(0.3, 0.8)
    p = ResetUnit(0.8, "RIGHT", -53, -103)
    CheckScreenSize(p, unit, "scaled player")
    local scalePixel = 768 / physicalHeight / 0.3
    local x, y = CenterUI(unit)
    Click(p.xBox, 1)
    local newX, newY = CenterUI(unit)
    Check(math.abs(newX - x - scalePixel) < 0.001 and newY == y, "scaled player: plus was swallowed")
    Click(p.xBox, -1)
    newX, newY = CenterUI(unit)
    Check(math.abs(newX - x) < 0.001 and newY == y, "scaled player: minus was swallowed")
    EM2.UnitPopup.Close()

    -- Where a unit is no whole pixel, every size step rounds the place of the frame. That must not add up over many
    -- steps: the edge that faces the middle of the screen and the top edge stay.
    local function CheckSizeSteps(label, box, region)
        local size, right, top = tonumber(box:GetText()), region:GetRight(), region:GetTop()
        for _, direction in ipairs({ 1, -1 }) do
            for _ = 1, 20 do Click(box, direction) end
            local movedX, movedY = region:GetRight() - right, region:GetTop() - top
            Check(math.abs(movedX) < 1.5 and math.abs(movedY) < 1.5, ("%s: 20 steps %s moved the inner edge by %.1f and the top by %.1f")
                :format(label, direction < 0 and "down" or "up", movedX, movedY))
        end
        Check(tonumber(box:GetText()) == size, label .. ": the steps did not bring the size back")
    end
    physicalHeight = 1080
    SetScale(1, 1)
    p = ResetUnit(1, "CENTER", -326, -180)
    CheckScreenSize(p, unit, "1080p player")
    local popupScale = p:GetScale()
    p:SetScale(0.75)
    EM2.UnitPopup.Sync()
    CheckScreenSize(p, unit, "smaller popup")
    p:SetScale(popupScale)
    local readout = p.screenSizeText
    if readout then
        local paint, writes = readout.SetText, 0
        readout.SetText = function(self, value)
            writes = writes + 1
            paint(self, value)
        end
        EM2.UnitPopup.Sync()
        readout.SetText = paint
        Check(writes == 0, "sync repainted an unchanged screen size")
    end
    Click(p.wBox, 1)
    CheckScreenSize(p, unit, "width step")
    Click(p.wBox, -1)
    CheckSizeSteps("player width", p.wBox, unit)
    CheckSizeSteps("player height", p.hBox, unit)
    -- A move between two size steps is no rounding error: the next size step does not take it back.
    for _, box in ipairs({ p.xBox, p.yBox }) do
        for _ = 1, 3 do
            Click(p.wBox, -1)
            Click(p.hBox, -1)
            Click(box, 1)
            local right, top = unit:GetRight(), unit:GetTop()
            Click(p.wBox, -1)
            Click(p.hBox, -1)
            Check(math.abs(unit:GetRight() - right) <= 1 and math.abs(unit:GetTop() - top) <= 1,
                "a size step took back the move made before it")
        end
    end
    Commit(p.xBox, -140)
    CheckSizeSteps("player height after a typed X", p.hBox, unit)
    EM2.UnitPopup.Close()
    physicalHeight = 1440
    SetScale(768 / physicalHeight, 1)

    -- A preview may exist with no live target castbar. Its reanchor must
    -- still apply the same saved X as the normal live path.
    db.general.castbarTargetDetached, db.general.showTargetCastbar = true, true
    db.general.castbarTargetOffsetX, db.general.castbarTargetOffsetY = -1, -100
    assert(EM2.CastPopup.Open("target"))
    local cast = core.Castbars
    local bar = assert(cast.Frames and cast.Frames.Get("targetPreview") or env.MSUF_TargetCastbarPreview)
    NativeGeometry(bar)
    EM2.CastPopup.Sync()
    CheckScreenSize(Popup("MSUF_EM2_CastPopup"), bar, "target castbar preview")
    CrossZero("target castbar preview", Popup("MSUF_EM2_CastPopup"), bar)
    SetScale(0.64, 1)
    CheckSizeSteps("target castbar height", Popup("MSUF_EM2_CastPopup").hBox, bar)
    CheckScreenSize(Popup("MSUF_EM2_CastPopup"), bar, "rescaled castbar preview")
    SetScale(768 / physicalHeight, 1)
    EM2.CastPopup.Close()

    -- Supply a lane rect and a synchronous renderer. The popup and layout
    -- mutations still use the real aura owner and undo route.
    local auras = core.MSUF_Auras3
    local lane = env.CreateFrame("Frame", nil, ui)
    NativeGeometry(lane)
    lane:SetSize(200, 26)
    local profile = db.auras3
    profile.perUnit = profile.perUnit or {}
    local layout = { buffGroupOffsetX = -1, buffGroupOffsetY = 25 }
    profile.perUnit.player = { overrideLayout = true, layout = layout }
    auras.EditMode.groups = auras.EditMode.groups or {}
    auras.EditMode.groups.player = { buff = lane }
    core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "buff")
    local function PaintLane()
        lane:ClearAllPoints()
        lane:SetPoint("CENTER", ui, "CENTER", layout.buffGroupOffsetX, layout.buffGroupOffsetY)
    end
    local origRequestScope, origRefreshEditPreview = auras.RequestScope, auras.RefreshEditPreview
    auras.RequestScope, auras.RefreshEditPreview = PaintLane, PaintLane
    PaintLane()
    assert(EM2.AuraPopup.Open("player", lane))
    do
        local selection, L = EM2.HUDSelection, EM2.HUDKit.L
        local pattern = rawget(L, "%s: %s")
        local player, aurasLabel, buffs = rawget(L, "Player"), rawget(L, "Auras"), rawget(L, "Buffs")
        L.Player, L.Auras, L.Buffs, L["%s: %s"] = "Spieler", "Auren", "Stärkungen", "%s : %s"
        local function CheckInspector()
            local key, component, slot = selection.CurrentFocusSelection()
            local text = selection.SelectionValues(key, component, slot)
            Check(slot == "buff" and text == "Spieler / Auren : Stärkungen", "aura inspector: " .. tostring(text))
        end
        CheckInspector()
        CrossZero("buff lane", Popup("MSUF_EM2_AuraPopup"), lane)
        EM2.AuraPopup.Close()
        CheckInspector()
        Check(selection.SelectionValues("player", "auras") == "Spieler / Auren", "aura inspector: no lane")
        Check(selection.SelectionValues("player") == "Spieler", "inspector: no component")
        Check(selection.SelectionValues("player", "frame") == "Spieler / Frame", "inspector: frame")
        Check(selection.SelectionValues("player", "frame", 2) == "Spieler / Frame 2", "inspector: frame slot")
        local saved, customLabel = profile.customContainers, rawget(L, "Custom 1")
        local item = {}
        profile.customContainers = { perUnit = { player = { items = { item } } } }
        L["Custom 1"] = "Benutzerdefiniert 1"
        local function CheckCustomName(name, expected)
            item.name = name
            local text = selection.SelectionValues("player", "auras", "custom1")
            Check(text == "Spieler / Auren : " .. expected, "aura inspector: name '" .. tostring(name) .. "' gave " .. tostring(text))
        end
        CheckCustomName(nil, "Benutzerdefiniert 1")
        CheckCustomName("", "Benutzerdefiniert 1")
        CheckCustomName("Custom 1", "Benutzerdefiniert 1")
        CheckCustomName("Player", "Player")
        profile.customContainers, L["Custom 1"] = saved, customLabel
        L.Player, L.Auras, L.Buffs, L["%s: %s"] = nil, nil, nil, nil
        Check(selection.SelectionValues("player", "auras", "buff") == "Player / Auras: Buffs", "aura inspector: English fallback")
        L.Player, L.Auras, L.Buffs, L["%s: %s"] = player, aurasLabel, buffs, pattern
    end
    do
        local saved = profile.customContainers
        profile.customContainers = { perUnit = {
            boss = { items = { { name = "Raid marks" } } },
            arena = { items = { { name = "Enemy cooldowns" } } },
        } }
        local function CheckNamedLane(unit, scope, title, expected)
            if not core.Client.SupportsUnit(unit) then return end
            core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "custom1")
            assert(EM2.AuraPopup.Open(unit, lane))
            Check(Popup("MSUF_EM2_AuraPopup")._titleFS:GetText() == title, "aura popup: wrong name for " .. unit)
            local function CheckSelection()
                local key, component, slot = EM2.HUDSelection.CurrentFocusSelection()
                local text = EM2.HUDSelection.SelectionValues(key, component, slot)
                Check(key == scope and slot == "custom1" and text == expected, "aura inspector: " .. unit .. " " .. tostring(text))
            end
            CheckSelection()
            EM2.AuraPopup.Close()
            CheckSelection()
        end
        CheckNamedLane("boss2", "boss", "Boss 2: Raid marks", "Boss / Auras: Raid marks")
        CheckNamedLane("arena2", "arena", "Arena 2: Enemy cooldowns", "Arena / Auras: Enemy cooldowns")
        profile.customContainers = saved
        core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "buff")
    end
    auras.RequestScope, auras.RefreshEditPreview = origRequestScope, origRefreshEditPreview

    -- A lane switch without an edit keeps a Shared Layout scope shared.
    profile.shared = profile.shared or {}
    profile.shared.buffGroupOffsetX, profile.shared.buffGroupOffsetY = layout.buffGroupOffsetX, layout.buffGroupOffsetY
    local dormant = { buffGroupIconSize = 40 }
    profile.perUnit.player = { overrideLayout = false, layout = dormant }
    EM2.Undo.Clear()
    assert(EM2.AuraPopup.Open("player", lane))
    local auraPopup = Popup("MSUF_EM2_AuraPopup")
    auraPopup.debuffLaneBtn:GetScript("OnClick")(auraPopup.debuffLaneBtn, "LeftButton")
    Check(core.PublicGlobals.MSUF_EM2_ActiveAuraGroup == "debuff", "aura popup: Debuffs click did not switch the lane")
    Check(profile.perUnit.player.overrideLayout == false and profile.perUnit.player.layout == dormant
        and dormant.buffGroupIconSize == 40 and next(dormant, next(dormant)) == nil and not EM2.Undo.CanUndo(),
        "aura popup: an unedited lane switch wrote the unit layout or opened an undo entry")
    EM2.AuraPopup.Close()
    core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "buff")

    -- Bosses edited together: looking at the other lane or opening settings leaves each boss's own size alone,
    -- a typed size still reaches every boss.
    if hasBoss then
        local savedTogether, saved = profile.shared.bossEditTogether, {}
        for i = 1, 5 do saved[i] = profile.perUnit["boss" .. i] end
        local first, second = { buffGroupIconSize = 31 }, { buffGroupIconSize = 41 }
        profile.shared.bossEditTogether = true
        profile.perUnit.boss1 = { overrideLayout = true, layout = first }
        profile.perUnit.boss2 = { overrideLayout = true, layout = second }
        EM2.Undo.Clear()
        local function ClickBossPopup(button, size)
            core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "buff")
            assert(EM2.AuraPopup.Open("boss1", lane))
            if size then auraPopup.sizeBox:SetText(size) end
            auraPopup[button]:GetScript("OnClick")(auraPopup[button], "LeftButton")
            EM2.AuraPopup.Close()
        end
        for _, button in ipairs({ "debuffLaneBtn", "unitAurasBtn", "generalAurasBtn" }) do
            ClickBossPopup(button)
            Check(first.buffGroupIconSize == 31 and second.buffGroupIconSize == 41 and not EM2.Undo.CanUndo(),
                "aura popup: " .. button .. " without an edit changed Boss 2 to " .. tostring(second.buffGroupIconSize))
        end
        ClickBossPopup("debuffLaneBtn", "36")
        Check(first.buffGroupIconSize == 36 and second.buffGroupIconSize == 36,
            "aura popup: a lane switch dropped the size typed for every boss")
        profile.shared.bossEditTogether = savedTogether
        for i = 1, 5 do profile.perUnit["boss" .. i] = saved[i] end
        core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "buff")
    end

    local target = env.CreateFrame("Frame", nil, ui)
    NativeGeometry(target)
    target:SetSize(150, 40)
    local state, holder = { x = -1, y = 120 }, ui
    local function PlaceTarget(x, y)
        target:ClearAllPoints()
        target:SetPoint("CENTER", holder, "CENTER", x, y)
    end
    PlaceTarget(state.x, state.y)
    assert(core.EditModeAPI.RegisterElement("StepTest", {
        id = "generic", label = "External position test", getFrame = function() return target end,
        captureState = function() return { x = state.x, y = state.y } end,
        restoreState = function(saved)
            state.x, state.y = saved.x, saved.y
            PlaceTarget(state.x, state.y)
            return true
        end,
        movePosition = function(request)
            local x, y = request.state.x + request.deltaX, request.state.y + request.deltaY
            PlaceTarget(x, y)
            if request.phase == "commit" then state.x, state.y = x, y end
            return true
        end,
    }))
    EM2.Movers.SyncAll()
    NativeGeometry(assert(EM2.Movers.Get("external:steptest:generic")))
    assert(EM2.ExternalPopup.Open("external:steptest:generic"))
    local external = Popup("MSUF_EM2_ExternalPopup")
    CrossZero("generic Suite mover", external, target)
    external.xBox:SetText("9")
    external.xBox:GetScript("OnEnterPressed")(external.xBox)
    Check(state.x == 9 and state.y == 120, "generic Suite mover: typed X target changed")
    EM2.ExternalPopup.Close()

    -- The toolbar's Anchor and Cooldown Manager buttons move every unit frame and what hangs on it. The open popup shows
    -- the new place, and one step on Y starts from there, also with the cursor still in the box.
    local function ToolbarButton(text)
        for _, widget in ipairs(world.widgets.frames) do
            local label, parent = widget._label, widget
            if label and label:GetText() == text and widget:GetScript("OnClick") then
                while parent and parent.frameName ~= "MSUF_EM2_HUD" do parent = parent:GetParent() end
                if parent then return function(mouse) widget:GetScript("OnClick")(widget, mouse or "LeftButton") end end
            end
        end
    end
    local clickAnchor, clickCooldown = assert(ToolbarButton("Anchor"), "no Anchor button"), ToolbarButton("Cooldown Manager")
    local moves = { function()
        clickAnchor()
        local picker = Public("MSUF_EnsureAnchorPicker")()
        picker._onPick("MovementGlobalAnchor")
        picker:Hide()
    end, function() clickAnchor("RightButton") end, clickCooldown, clickCooldown }
    env.EssentialCooldownViewer = replacement
    local function CheckFollows(label, popup, region)
        for index, move in ipairs(moves) do
            local _, before = CenterUI(region)
            popup.yBox.focused = index % 2 == 0
            move()
            local _, native = unit:GetPoint()
            if native._msufUnitExternalAnchorProxy then NativeGeometry(native) end
            world.widgets:RunTimers()
            local x, y = CenterUI(region)
            Check(not Near(y, before), label .. ": the toolbar button did not move it")
            Check(Near(tonumber(popup.xBox:GetText()), x - ui:GetWidth() / 2)
                and Near(tonumber(popup.yBox:GetText()), y + region:GetHeight() / 2 - ui:GetHeight() / 2),
                label .. ": the open popup shows the place before the toolbar moved it")
            Click(popup.yBox, 1)
            local _, nextY = CenterUI(region)
            Check(math.abs(nextY - y - 1) < 0.001, label .. ": one step on Y after the toolbar moved it went " .. nextY - y)
        end
    end
    CheckFollows("player frame", ResetUnit(1, "CENTER", -326, -180), unit)
    EM2.UnitPopup.Close()
    local function HangLane()
        lane:ClearAllPoints()
        lane:SetPoint("CENTER", unit, "CENTER", layout.buffGroupOffsetX, layout.buffGroupOffsetY)
    end
    profile.perUnit.player = { overrideLayout = true, layout = layout }
    auras.EditMode.groups.player = { buff = lane }
    auras.RequestScope, auras.RefreshEditPreview = HangLane, HangLane
    HangLane()
    assert(EM2.AuraPopup.Open("player", lane))
    CheckFollows("buff lane", auraPopup, lane)
    EM2.AuraPopup.Close()
    -- An arrow key on the unit frame carries along what hangs on it. That is no rounding error either: the next size
    -- step starts from the new place.
    local function CheckRides(label, popup, boxes, region, open)
        local function SizeSteps()
            assert(open())
            world.widgets:RunTimers()
            for _, box in ipairs(boxes) do for _ = 1, 2 do Click(popup[box], 1) end end
            EM2.Popups.CloseAll()
        end
        local function Place() return region:GetRight() - unit:GetRight(), region:GetTop() - unit:GetTop() end
        for _, arrow in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            SizeSteps()
            local right, top = Place()
            local startX, startY = CenterUI(unit)
            EM2.State.SetUnitKey("player")
            EM2.Focus.SetSelection("player", "frame", nil, { menu = false })
            assert(EM2.Nudge.By(arrow[1], arrow[2]))
            world.widgets:RunTimers()
            local endX, endY = CenterUI(unit)
            Check(Near(endX - startX, arrow[1]) and Near(endY - startY, arrow[2]), label .. ": the arrow key did not move the player frame")
            SizeSteps()
            local nextRight, nextTop = Place()
            Check(math.abs(nextRight - right) < 0.75 and math.abs(nextTop - top) < 0.75,
                ("%s: size steps after an arrow key (%d/%d) on its unit frame moved it on that frame by %.1f/%.1f"):format(label,
                    arrow[1], arrow[2], nextRight - right, nextTop - top))
        end
    end
    -- The lane as Edit Mode builds it: the popup measures its Body, and the group around the Body grows and moves with
    -- every step. That is no move of the lane either.
    auras.RequestScope, auras.RefreshEditPreview = origRequestScope, origRefreshEditPreview
    SetScale(0.8, 1)
    ResetUnit(1, "CENTER", -326, -180)
    -- Edit Mode shows no Buffs for a unit whose auras are off, and the Player of a new profile has them off.
    local aurasOn, playerOn = profile.enabled, profile.showPlayer
    profile.enabled, profile.showPlayer = true, true
    auras.EditMode.groups.player = nil
    auras.EditMode.RefreshUnit("player")
    local group = auras.EditMode.groups.player.buff
    NativeGeometry(group)
    NativeGeometry(group.Body)
    local function OpenLane() return EM2.AuraPopup.Open("player", group) end
    assert(OpenLane())
    CheckSizeSteps("buff lane size", auraPopup.sizeBox, group.Body)
    CheckSizeSteps("buff lane spacing", auraPopup.spacingBox, group.Body)
    SetScale(768 / physicalHeight, 1)
    ResetUnit(1, "CENTER", -326, -180)
    CheckRides("buff lane", auraPopup, { "sizeBox", "spacingBox" }, group.Body, OpenLane)
    assert(EM2.CastPopup.Open("player"))
    local playerBar = cast.Frames.Get("playerPreview")
    NativeGeometry(playerBar)
    CheckRides("player castbar", Popup("MSUF_EM2_CastPopup"), { "wBox", "hBox" }, playerBar, function() return EM2.CastPopup.Open("player") end)
    holder = unit
    PlaceTarget(state.x, state.y)
    assert(EM2.ExternalPopup.Open("external:steptest:generic"))
    CheckFollows("another addon's element on the player frame", external, target)
    EM2.ExternalPopup.Close()
    holder, state.y = ui, 120
    PlaceTarget(state.x, state.y)
    env.EssentialCooldownViewer = false
    profile.enabled, profile.showPlayer = aurasOn, playerOn
end

-- Shift-click group: a drag of any member moves every member by its delta as one
-- undo step, the arrows move them all, a member anchored to another rides along,
-- and a plain click, a click on empty space or Escape drops the group.
do
    local shift = false
    env.IsShiftKeyDown = function() return shift end
    env.IsControlKeyDown, env.IsAltKeyDown = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = function() return nil end
    core.ExportPublic("MSUF_EM2_ActiveAuraGroup", nil)
    ui:SetScale(1)
    db.general.UIScale, db.general.msufUiScale, db.general.editModeSnapEnabled = { Enabled = false, Scale = 1 }, 1, false
    for key, x in pairs({ player = -100, target = 100 }) do
        local settings = db[key]
        core.UF.frames[key]:SetScale(1)
        settings.point, settings.relativePoint, settings.anchorToUnitframe = "CENTER", "CENTER", "GLOBAL"
        settings.anchorFrameName, settings.screenPositionMode, settings.offsetX, settings.offsetY = nil, nil, x, -100
        core.UF.Config.RefreshUnit(key)
        core.UF.Factory.ForceReanchor(key)
        EM2.Movers.SyncKey(key)
    end
    -- A Suite-style element whose position is an offset from the player frame.
    local player, targetFrame, playerConf, targetConf = core.UF.frames.player, core.UF.frames.target, db.player, db.target
    local rider, riderAt = env.CreateFrame("Frame", nil, ui), { x = 0, y = 60 }
    NativeGeometry(rider)
    rider:SetSize(80, 20)
    local function PlaceRider(x, y)
        rider:ClearAllPoints()
        rider:SetPoint("CENTER", player, "CENTER", x, y)
    end
    PlaceRider(riderAt.x, riderAt.y)
    assert(core.EditModeAPI.RegisterElement("GroupTest", {
        id = "rider", label = "Group rider", getFrame = function() return rider end,
        captureState = function() return { x = riderAt.x, y = riderAt.y } end,
        restoreState = function(saved)
            riderAt.x, riderAt.y = saved.x, saved.y
            PlaceRider(saved.x, saved.y)
            return true
        end,
        movePosition = function(request)
            local x, y = request.state.x + request.deltaX, request.state.y + request.deltaY
            PlaceRider(x, y)
            if request.phase == "commit" then riderAt.x, riderAt.y = x, y end
            return true
        end,
    }))
    local riderKey = "external:grouptest:rider"
    EM2.Movers.SyncAll()
    NativeGeometry(assert(EM2.Movers.Get(riderKey), "group rider mover missing"))
    Check(EM2.HUD.IsShown(), "group: the toolbar is not shown")
    local function Mover(key) return EM2.Movers.Get(key) end
    -- slip: how far up the hand still moves between the last frame and the release.
    local function Press(key, dx, dy, slip)
        local m = Mover(key)
        world.widgets:AdvanceTime(1)
        cursorX, cursorY = Physical(m)
        mouseDown = true
        m:GetScript("OnMouseDown")(m, "LeftButton")
        if dx then
            cursorX, cursorY = cursorX + dx, cursorY + dy
            ticker:GetScript("OnUpdate")(ticker, .016)
            cursorY = cursorY + (slip or 0)
        end
        mouseDown = false
        m:GetScript("OnMouseUp")(m, "LeftButton")
        m:GetScript("OnClick")(m, "LeftButton")
        world.widgets:RunTimers()
        EM2.Popups.CloseAll()
    end
    local function Named(name)
        for _, widget in ipairs(world.widgets.frames) do
            if widget.frameName == name then return widget end
        end
    end
    local function HintShown(text)
        for _, region in ipairs({ Named("MSUF_EM2_HUD_Row2"):GetRegions() }) do
            if region.GetText and region:GetText() == text then return true end
        end
        return false
    end
    local function Selected(key) return Mover(key)._brd:GetFrameLevel() == 511 end
    local function Follows(key)
        local dashes = Mover(key)._msufFollower
        return dashes and dashes:IsShown()
    end
    local shiftHint = "Shift-click to select multiple frames, then drag them together."

    Press("player")
    Check(EM2.State.GetUnitKey() == "player" and EM2.Movers.GroupCount() == 0, "group: plain click did not select alone")
    Check(HintShown(shiftHint), "group: the permanent multi-select hint is missing")
    shift = true
    Press("target")
    Press(riderKey)
    Check(EM2.Movers.GroupCount() == 3 and EM2.Movers.GroupOf("player") == EM2.Movers.GroupOf(riderKey),
        "group: Shift-click did not add the frames: " .. EM2.Movers.GroupCount())
    Check(EM2.State.GetUnitKey() == riderKey, "group: the last Shift-click is not the lead")
    Check(Selected("player") and Selected("target") and Selected(riderKey), "group: a member lacks the selected look")
    Check(Follows("player") and Follows("target") and not Follows(riderKey), "group: lead and follower outlines")
    Check(not Mover("player")._brd:IsShown() and Mover(riderKey)._brd:IsShown(), "group: overlapping outlines")
    do
        local overlay = Mover("player")._msufFollower
        Check(overlay and not overlay:IsMouseEnabled() and not overlay:GetScript("OnUpdate"), "group: passive follower")
        if overlay then
            local resize = overlay:GetScript("OnSizeChanged")
            resize(overlay, 164, 40)
            local count, first = #overlay.lines, overlay.lines[1]
            resize(overlay, 20, 12)
            Check(count > 8 and not overlay.lines[count]:IsShown(), "group: stale dash after shrinking")
            resize(overlay, 164, 40)
            Check(#overlay.lines == count and overlay.lines[1] == first and overlay.lines[count]:IsShown(), "group: dash reuse")
        end
    end
    Check(HintShown("3 selected. Drag or use arrows to move them all, Esc clears."), "group: the hint lacks the count")
    shift = false

    -- The fourth selection opens a passive list. Its lifetime follows the set,
    -- including when the lead changes and the toolbar is temporarily hidden.
    do
        local function HasText(frame, text)
            for _, region in ipairs({ frame:GetRegions() }) do
                if region.GetText and region:IsShown() and region:GetText() == text then return true end
            end
        end
        Check(not EM2.HUDDock.groupList, "group list: created for just three members")
        shift = true
        local fourth = "external:steptest:generic"
        Press(fourth)
        local list = assert(EM2.HUDDock.groupList, "group list: missing on fourth selection")
        Check(list:IsShown() and not list:IsMouseEnabled() and not list:GetScript("OnUpdate"), "group list: input or polling")
        Check(HasText(list, "4") and HasText(list, "Player") and HasText(list, "Target")
            and HasText(list, "Group rider") and HasText(list, "External position test"), "group list: wrong members")
        EM2.HUD.SetMenuVisible(true)
        Check(not list:IsShown(), "group list: covers the options menu")
        EM2.HUD.SetMenuVisible(false)
        Check(list:IsShown(), "group list: did not resume")
        Press(fourth)
        Check(not list:IsShown() and EM2.Movers.GroupCount() == 3, "group list: still visible after deselection")
        Press(fourth)
        Check(list:IsShown() and EM2.HUDDock.groupList == list, "group list: did not reuse the panel")
        Press(fourth)
        shift = false
    end

    -- Drag a member that is not the lead.
    local history = core.History
    local depth = history.GetHistoryState().undoCount
    local px, py = Physical(player)
    local tx, ty = Physical(core.UF.frames.target)
    local rx, ry = Physical(rider)
    local playerX, targetX = playerConf.offsetX, targetConf.offsetX
    Press("player", 40, 20)
    Check(not Follows("player") and Follows("target") and Follows(riderKey), "group: grabbed member did not become lead")
    Check(Mover("player")._brd:IsShown() and not Mover(riderKey)._brd:IsShown(), "group: lead outline not restored")
    local nx, ny = Physical(core.UF.frames.target)
    Check(Near(nx, tx + 40) and Near(ny, ty + 20), "group: the other unit frame did not follow the drag")
    local mx, my = Physical(player)
    Check(Near(mx, px + 40) and Near(my, py + 20), "group: the dragged frame did not move")
    local ax, ay = Physical(rider)
    Check(Near(ax, rx + 40) and Near(ay, ry + 20) and riderAt.x == 0 and riderAt.y == 60,
        "group: the anchored member moved twice or lost its offset: " .. riderAt.x .. "," .. riderAt.y)
    Check(playerConf.offsetX == playerX + 40 and targetConf.offsetX == targetX + 40 and targetConf.offsetY == -80,
        "group: the drag did not save every member")
    Check(history.GetHistoryState().undoCount == depth + 1, "group: the drag was not one undo step")
    Check(EM2.Movers.GroupCount() == 3 and EM2.State.GetUnitKey() == "player", "group: the drag dropped the group or kept the old lead")
    Check(EM2.Undo.DoUndo() and playerConf.offsetX == playerX and targetConf.offsetX == targetX and riderAt.x == 0,
        "group: one undo did not restore every member")
    Check(EM2.Undo.DoRedo() and playerConf.offsetX == playerX + 40 and targetConf.offsetX == targetX + 40,
        "group: redo did not move every member again")

    -- The arrows move the group, as one undo step.
    depth = history.GetHistoryState().undoCount
    Check(EM2.Nudge.By(1, 0), "group: nudge refused")
    world.widgets:RunTimers()
    Check(playerConf.offsetX == playerX + 41 and targetConf.offsetX == targetX + 41 and riderAt.x == 0,
        "group: the arrows did not move every member once")
    Check(history.GetHistoryState().undoCount == depth + 1, "group: the nudge was not one undo step")
    Check(EM2.Undo.DoUndo() and playerConf.offsetX == playerX + 40 and targetConf.offsetX == targetX + 40,
        "group: nudge undo did not restore every member")
    player:SetScale(2)
    targetFrame:SetScale(2)
    EM2.Movers.SyncAll()
    local playerBeforeScaledNudge, targetBeforeScaledNudge = playerConf.offsetX, targetConf.offsetX
    depth = history.GetHistoryState().undoCount
    Check(EM2.Nudge.By(1, 0), "group: a 200% member rejected the nudge")
    world.widgets:RunTimers()
    Check(playerConf.offsetX > playerBeforeScaledNudge and targetConf.offsetX > targetBeforeScaledNudge,
        "group: a one-pixel step rounded to zero at 200% scale")
    Check(history.GetHistoryState().undoCount == depth + 1 and EM2.Undo.DoUndo()
        and playerConf.offsetX == playerBeforeScaledNudge and targetConf.offsetX == targetBeforeScaledNudge,
        "group: 200% nudge history did not restore every member")
    player:SetScale(1)
    targetFrame:SetScale(1)
    EM2.Movers.SyncAll()

    -- A raid block takes the same steps, also when its odd size puts its edges on half a pixel.
    do
        local raid, saved, wasInRaid = core.GF.GetConf("raid"), {}, inRaid
        for _, key in ipairs({ "enabled", "width", "height", "spacing", "offsetX", "offsetY" }) do saved[key] = raid[key] end
        raid.enabled, raid.width, raid.height, raid.spacing, raid.offsetX, raid.offsetY = true, 80, 33, 5, 0, 120
        inRaid = false
        Public("MSUF_GF_EM2_ShowPreview")()
        world.widgets:RunTimers()
        local block = assert(EM2.Registry.Get("gf_raid").getFrame()._msufGFLogicalAnchor, "group: no raid samples")
        assert(block:GetLeft() % 1 == 0.5 and block:GetTop() % 1 == 0.5, "group: the raid block does not stand on half a pixel")
        shift = true
        Press("gf_raid")
        shift = false
        assert(EM2.Movers.GroupCount() == 4, "group: Shift-click did not add the raid")
        for _, arrow in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local playerX, playerY = Physical(player)
            local startX, startY = Physical(block)
            for _ = 1, 5 do
                Check(EM2.Nudge.By(arrow[1], arrow[2]), "group: the arrows were refused with a raid in it")
                world.widgets:RunTimers()
            end
            local x, y = Physical(player)
            local raidX, raidY = Physical(block)
            local dx, dy = 5 * arrow[1], 5 * arrow[2]
            Check(Near(x - playerX, dx) and Near(y - playerY, dy) and Near(raidX - startX, dx) and Near(raidY - startY, dy),
                ("group: 5 arrow key presses (%d/%d) moved Player by %g/%g and the raid by %g/%g"):format(arrow[1], arrow[2],
                    x - playerX, y - playerY, raidX - startX, raidY - startY))
        end
        -- At the 4K scale one step is smaller than the jitter a mouse release may leave.
        ui:SetScale(768 / 2160)
        EM2.Movers.SyncAll()
        for _, step in ipairs({ 1, -1 }) do
            local playerX, raidX = playerConf.offsetX, raid.offsetX
            for _ = 1, 5 do
                Check(EM2.Nudge.By(step, 0), "group: the arrows were refused at the 4K scale")
                world.widgets:RunTimers()
            end
            Check(playerConf.offsetX == playerX + 5 * step and raid.offsetX == raidX + 5 * step,
                ("group: 5 arrow key presses at the 4K scale moved Player by %g and the raid by %g"):format(
                    playerConf.offsetX - playerX, raid.offsetX - raidX))
        end
        ui:SetScale(1)
        EM2.Movers.SyncAll()
        shift = true
        for _, key in ipairs({ "gf_raid", riderKey, riderKey }) do Press(key) end
        shift, inRaid = false, wasInRaid
        for key, value in pairs(saved) do raid[key] = value end
        Public("MSUF_GF_EM2_ShowPreview")()
        world.widgets:RunTimers()
    end

    -- A Suite bar stands on the screen at its frame's measured spot and names that frame.
    local anchorRider = PlaceRider
    PlaceRider = function(x, y)
        local cx, cy = Physical(player)
        rider:ClearAllPoints()
        rider:SetPoint("CENTER", ui, "BOTTOMLEFT", cx + x, cy + y)
    end
    PlaceRider(riderAt.x, riderAt.y)
    rider._msufFollows = player
    Check(EM2.Nudge.By(2, 0) and playerConf.offsetX == playerX + 42 and riderAt.x == 0,
        "group: a measured follower took the step twice: " .. riderAt.x)
    Press(riderKey, 10, 0)
    Check(playerConf.offsetX == playerX + 52 and riderAt.x == 0,
        "group: a leading measured follower took the drag twice: " .. riderAt.x)
    Press("target")
    Press(riderKey)
    Check(EM2.Nudge.By(2, 0) and riderAt.x == 2 and playerConf.offsetX == playerX + 52, "group: a follower alone did not move")
    riderAt.x, playerConf.offsetX, targetConf.offsetX = 0, playerX + 40, targetX + 40
    PlaceRider, rider._msufFollows = anchorRider, nil
    PlaceRider(riderAt.x, riderAt.y)
    for _, key in ipairs({ "player", "target" }) do
        core.UF.Config.RefreshUnit(key)
        core.UF.Factory.ForceReanchor(key)
    end

    -- A plain click drops the group and selects that frame alone.
    Press("target")
    Check(EM2.Movers.GroupCount() == 0 and EM2.State.GetUnitKey() == "target", "group: plain click kept the group")
    Check(Selected("target") and not Selected("player") and not Selected(riderKey), "group: a dropped member kept the selected look")
    -- Selecting a member in the toolbar opens the single-frame popup, just like a plain click.
    do
        shift = true
        Press("player")
        shift = false
        Check(EM2.Movers.GroupCount() == 2, "picker: could not form the group")
        local oldPlayer, oldTarget = playerConf.offsetX, targetConf.offsetX
        EM2.HUD.ToggleFramePicker()
        for _, row in ipairs(EM2.HUDDock.framePicker._rows) do
            if row:IsShown() and row._msufKey == "player" then row:GetScript("OnClick")(row, "LeftButton") break end
        end
        Check(EM2.UnitPopup.IsOpen() and EM2.Movers.GroupCount() == 0, "picker: opening Player kept a hidden group")
        assert(EM2.Nudge.By(1, 0))
        world.widgets:RunTimers()
        Check(playerConf.offsetX > oldPlayer and targetConf.offsetX == oldTarget, "picker: nudging Player moved its old group")
        EM2.Popups.CloseAll()
        Press("target")
    end
    -- The inspector's size popup edits the lead alone. Arrow keys must use that same target.
    do
        shift = true
        Press("player")
        shift = false
        local size = EM2.HUDDock.inspectorSize
        Check(size:IsShown() and EM2.Movers.GroupCount() == 2, "inspector: no size action for the group lead")
        local before, other = playerConf.offsetX, targetConf.offsetX
        size:GetScript("OnClick")(size, "LeftButton")
        Check(EM2.UnitPopup.IsOpen() and EM2.Movers.GroupCount() == 0, "inspector: size popup kept multiple targets")
        assert(EM2.Nudge.By(1, 0))
        world.widgets:RunTimers()
        Check(playerConf.offsetX > before and targetConf.offsetX == other, "inspector: the size popup nudged another frame")
        EM2.Popups.CloseAll()
        Press("target")
    end
    -- Shift-clicking a member again takes it out; one left is no group.
    shift = true
    Press("player")
    Check(EM2.Movers.GroupCount() == 2, "group: Shift-click after a plain click did not start a group")
    Press("player")
    Check(EM2.Movers.GroupCount() == 0 and EM2.State.GetUnitKey() == "target" and not Selected("player"),
        "group: Shift-clicking a member did not take it out")
    -- A click on empty space drops the group; a click on a frame does not.
    Press("player")
    env.GetMouseFoci = function() return { Mover("target") } end
    world.widgets:FireEvent("GLOBAL_MOUSE_DOWN", "LeftButton")
    Check(EM2.Movers.GroupCount() == 2, "group: a click on a frame dropped the group")
    env.GetMouseFoci = function() return { env.WorldFrame } end
    world.widgets:FireEvent("GLOBAL_MOUSE_DOWN", "LeftButton")
    Check(EM2.Movers.GroupCount() == 0, "group: a click on empty space kept the group")
    Check(not Follows("player") and not Follows("target"), "group: stale follower after deselection")
    -- With the options menu open the toolbar is hidden, the movers are not.
    shift = false
    Press("player")
    EM2.HUD.SetMenuVisible(true)
    Press("target")
    Check(Selected("target") and not Selected("player"), "group: a click beside the menu kept the old selection mark")
    shift = true
    Press("player")
    Check(EM2.Movers.GroupCount() == 2 and EM2.Movers.GroupOf("target"), "group: Shift-click beside the menu used an old lead")
    shift = false
    Press("target")
    Press(riderKey)
    Check(EM2.Movers.GroupCount() == 0 and Selected(riderKey), "group: a click beside the menu kept the group")
    EM2.HUD.SetMenuVisible(false)
    -- Snap ignores riders that move with the dragged frame instead of holding it on their old place.
    do
        local prevSnap = db.general.editModeSnapEnabled
        local oldPX, oldPY = playerConf.offsetX, playerConf.offsetY
        local oldTX, oldTY = targetConf.offsetX, targetConf.offsetY
        playerConf.offsetX, playerConf.offsetY = 340, -180
        targetConf.offsetX, targetConf.offsetY = -100, -80
        core.UF.Config.RefreshUnit("player")
        core.UF.Config.RefreshUnit("target")
        core.UF.Factory.ForceReanchor("player")
        core.UF.Factory.ForceReanchor("target")
        EM2.Movers.SyncAll()
        db.general.editModeSnapEnabled = true
        shift = false
        Press("player", 6, 0)
        Check(playerConf.offsetX == 346, "snap rider: attached rider held player at " .. tostring(playerConf.offsetX))
        for _, step in ipairs({ -6, 6 }) do
            local shown = playerConf.offsetX + step
            Press("player", step, 0, 1)
            Check(playerConf.offsetX == shown, "snap rider: a release in motion dropped player on its rider's old place, "
                .. tostring(playerConf.offsetX) .. " instead of " .. shown)
        end
        -- An independent mover still snaps to the former rider after the drag ends.
        Mover("player"):Hide()
        targetConf.offsetX, targetConf.offsetY = 346, -80
        core.UF.Config.RefreshUnit("target")
        core.UF.Factory.ForceReanchor("target")
        EM2.Movers.SyncKey("target")
        Press("target", 6, 0)
        Check(targetConf.offsetX == 346, "snap rider: former rider stayed excluded after drag end: " .. tostring(targetConf.offsetX))
        Mover("player"):Show()
        db.general.editModeSnapEnabled = prevSnap
        playerConf.offsetX, playerConf.offsetY = oldPX, oldPY
        targetConf.offsetX, targetConf.offsetY = oldTX, oldTY
        core.UF.Config.RefreshUnit("player")
        core.UF.Config.RefreshUnit("target")
        core.UF.Factory.ForceReanchor("player")
        core.UF.Factory.ForceReanchor("target")
        EM2.Movers.SyncAll()
    end
    Press("player")
    shift = true
    -- Escape drops the group first and leaves Edit Mode only on the next press.
    Press("target")
    Check(EM2.Movers.GroupCount() == 2, "group: Shift-click after empty-space drop did not rebuild the group")
    local hud = Named("MSUF_EM2_HUD")
    local prevFocus = env.GetCurrentKeyBoardFocus
    env.GetCurrentKeyBoardFocus = function() return nil end
    hud:GetScript("OnKeyDown")(hud, "ESCAPE")
    Check(EM2.Movers.GroupCount() == 0 and EM2.State.IsActive(), "group: Escape did not drop the group alone")
    -- The list of overlapping frames takes an Escape of its own.
    do
        shift = false
        local closed, consumed
        env.IsModifierKeyDown = function() return false end
        env.MenuUtil = { CreateContextMenu = function()
            return { SetClosedCallback = function(_, callback) closed = callback end }
        end }
        env.Menu = { GetManager = function()
            return { CloseMenu = function() local callback = closed closed = nil callback() end }
        end }
        hud.SetPropagateKeyboardInput = function(_, passes) consumed = not passes end
        playerConf.offsetX, playerConf.offsetY = targetConf.offsetX, targetConf.offsetY
        core.UF.Config.RefreshUnit("player")
        core.UF.Factory.ForceReanchor("player")
        EM2.Movers.SyncKey("player")
        for _, key in ipairs({ "player", "target" }) do
            Mover(key).IsMouseEnabled = function() return true end
            Mover(key).GetEffectiveAlpha = function() return 1 end
        end
        local m = Mover("target")
        cursorX, cursorY = Physical(m)
        m:GetScript("OnClick")(m, "LeftButton")
        Check(closed, "overlap: a click on two frames opened no list")
        hud:GetScript("OnKeyDown")(hud, "ESCAPE")
        Check(EM2.State.IsActive() and not closed and consumed, "overlap: Escape did not close the list alone")
        if closed then EM2.OverlapPicker.Close() end
        env.MenuUtil, env.Menu = nil, nil
    end
    hud:GetScript("OnKeyDown")(hud, "ESCAPE")
    env.GetCurrentKeyBoardFocus = prevFocus
    Check(not EM2.State.IsActive(), "group: second Escape did not leave Edit Mode")
    shift = false
end

-- Auras3 Edit Mode Shift-click multi-select: mixing castbar + aura groups
-- (dragged from either lead), boss buff+debuff editTogether canonicalization,
-- anchored unit-frame rider protection, arrow-key nudge, undo/redo, and hide drop.
do
    local shift = false
    env.IsShiftKeyDown = function() return shift end
    env.IsControlKeyDown, env.IsAltKeyDown = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = function() return nil end
    ui:SetScale(1)
    db.general.UIScale, db.general.msufUiScale, db.general.editModeSnapEnabled = { Enabled = false, Scale = 1 }, 1, false
    db.general.castbarTargetDetached, db.general.showTargetCastbar = true, true
    db.general.enableTargetCastbar, db.general.castbarPlayerPreviewEnabled = true, true
    db.general.castbarTargetOffsetX, db.general.castbarTargetOffsetY = 0, -140
    db.target.point, db.target.relativePoint, db.target.anchorToUnitframe = "CENTER", "CENTER", "GLOBAL"
    db.target.anchorFrameName, db.target.screenPositionMode = nil, nil
    db.target.offsetX, db.target.offsetY = 180, -80
    core.UF.frames.target:SetScale(1)
    core.UF.Config.RefreshUnit("target")
    core.UF.Factory.ForceReanchor("target")

    local auras = core.MSUF_Auras3
    local profile = db.auras3
    profile.enabled = true
    profile.shared = profile.shared or {}
    profile.shared.showInEditMode = true
    profile.shared.bossEditTogether = true
    profile.perUnit = profile.perUnit or {}
    profile.perUnit.target = {
        enabled = true,
        overrideLayout = true,
        layout = {
            showBuffs = true, showDebuffs = true,
            buffGroupOffsetX = 0, buffGroupOffsetY = 24,
            debuffGroupOffsetX = 0, debuffGroupOffsetY = -24,
        },
    }
    if hasBoss then
        db.boss.point, db.boss.relativePoint, db.boss.anchorToUnitframe = "CENTER", "CENTER", "GLOBAL"
        db.boss.anchorFrameName, db.boss.screenPositionMode = nil, nil
        db.boss.offsetX, db.boss.offsetY = -260, 80
        for i = 1, 5 do
            local u = "boss" .. i
            core.UF.frames[u]:SetScale(1)
            core.UF.Config.RefreshUnit(u)
            profile.perUnit[u] = {
                enabled = true,
                overrideLayout = true,
                layout = {
                    showBuffs = true, showDebuffs = true,
                    buffGroupOffsetX = 4, buffGroupOffsetY = 20,
                    debuffGroupOffsetX = 4, debuffGroupOffsetY = -20,
                },
            }
        end
        core.UF.Factory.ForceReanchor("boss")
    end

    assert(EM2.State.Enter("target"))
    world.widgets:RunTimers()
    Public("MSUF_SetTargetCastbarTestMode")(true)
    Public("MSUF_ReanchorTargetCastBar")()
    EM2.Movers.SyncAll()
    local castbarMover = assert(EM2.Movers.Get("castbar_target"), "a3 group: target castbar mover missing")
    local castbarFrame = assert(EM2.Registry.Get("castbar_target").getFrame(), "a3 group: target castbar frame missing")
    NativeGeometry(castbarMover)
    NativeGeometry(castbarFrame)
    EM2.Movers.SyncKey("castbar_target")
    EM2.Movers.SyncKey("target")

    auras.EditMode.RefreshUnit("target")
    local tBuff = assert(auras.EditMode.groups.target and auras.EditMode.groups.target.buff, "a3 group: target buff group missing")
    local tDebuff = assert(auras.EditMode.groups.target and auras.EditMode.groups.target.debuff, "a3 group: target debuff group missing")
    NativeGeometry(tBuff)
    NativeGeometry(tDebuff)
    Check(tBuff:IsShown() and tDebuff:IsShown(), "a3 group: target aura groups not shown in Edit Mode")

    local function ClickMover(key, dx, dy)
        local m = assert(EM2.Movers.Get(key))
        world.widgets:AdvanceTime(1)
        cursorX, cursorY = Physical(m)
        mouseDown = true
        m:GetScript("OnMouseDown")(m, "LeftButton")
        if dx then
            cursorX, cursorY = cursorX + dx, cursorY + dy
            ticker:GetScript("OnUpdate")(ticker, .016)
        end
        mouseDown = false
        m:GetScript("OnMouseUp")(m, "LeftButton")
        m:GetScript("OnClick")(m, "LeftButton")
        world.widgets:RunTimers()
    end

    local function ClickAura(group, dx, dy, slip)
        world.widgets:AdvanceTime(1)
        cursorX, cursorY = Physical(group)
        mouseDown = true
        group:GetScript("OnMouseDown")(group, "LeftButton")
        if dx then
            cursorX, cursorY = cursorX + dx, cursorY + dy
            group:GetScript("OnDragStart")(group, "LeftButton")
            if group._msufA3TickerGroupDrag then
                Check(group._msufA3SelectionRole == "lead", "a3 group: grabbed aura needs a solid border")
            end
            ticker:GetScript("OnUpdate")(ticker, .016)
            cursorY = cursorY + (slip or 0)
        end
        mouseDown = false
        group:GetScript("OnMouseUp")(group, "LeftButton")
        world.widgets:RunTimers()
    end

    -- Real mixed selections use aura titles, never their internal adapter keys.
    ClickMover("target")
    shift = true
    ClickMover("castbar_target")
    ClickAura(tBuff)
    ClickAura(tDebuff)
    shift = false
    do
        local list = EM2.HUDDock.groupList
        local names = {}
        for _, region in ipairs({ list:GetRegions() }) do
            if region:IsShown() and region.GetText and region:GetText() then names[region:GetText()] = true end
        end
        Check(list:IsShown() and names[tBuff.Label:GetText()] and names[tDebuff.Label:GetText()], "group list: missing aura titles")
        local corner, _, _, x, y = list:GetPoint()
        local cx, cy = Physical(castbarMover)
        local dest = corner == "TOPLEFT" and x + 12 or ui:GetWidth() + x - 12
        ClickMover("castbar_target", dest - cx, ui:GetHeight() + y - 10 - cy)
        Check(list:IsShown() and list:GetPoint() ~= corner, "group list: did not dodge the drag")
        Check(EM2.Undo.DoUndo(), "group list: grouped drag did not undo")
        EM2.Movers.ClearGroup()
        Check(not list:IsShown(), "group list: survived clear")
    end

    -- An aura group that was dragged, or whose popup was closed, is what the arrows
    -- and the toolbar's Reset act on, not the frame selected before it.
    do
        local layout, playerConf = profile.perUnit.target.layout, db.player
        ClickMover("player")
        EM2.Popups.CloseAll()
        ClickAura(tBuff, 12, 0)
        Check(EM2.State.GetUnitKey() == "player" and not EM2.Popups.IsAnyOpen(), "a3 selection: the aura drag is not the case under test")
        local x, y, playerX, playerY = layout.buffGroupOffsetX, layout.buffGroupOffsetY, playerConf.offsetX, playerConf.offsetY
        local function Moved(message, up, playerUp)
            Check(layout.buffGroupOffsetX == x and layout.buffGroupOffsetY == y + up
                and playerConf.offsetX == playerX and playerConf.offsetY == playerY + playerUp, "a3 selection: " .. message)
        end
        EM2.Nudge.By(0, 1)
        Moved("the arrows left the dragged aura group for the player frame", 1, 0)
        ClickAura(tBuff)
        Check(EM2.AuraPopup.IsOpen(), "a3 selection: a click opened no aura popup")
        EM2.Popups.CloseAll()
        local kind, _, reason = EM2.HUDSelection.ResetTarget()
        Check(kind == nil and reason == "Reset this part in its popup.", "a3 selection: Reset names another frame: " .. tostring(kind))
        EM2.HUD.ResetCurrentPosition()
        Moved("the toolbar's Reset moved the player frame", 1, 0)
        EM2.Nudge.By(0, 1)
        Moved("the arrows forgot the group with its popup closed", 2, 0)
        local function CheckLane(group, button, expected)
            Public("MSUF_OpenAuras3PositionPopup")("target", group)
            Check(EM2.AuraPopup.IsOpen(), "a3 selection: picker did not open the aura popup")
            if button then
                for _, widget in ipairs(world.widgets.frames) do
                    if widget.frameName == "MSUF_EM2_AuraPopup" then
                        widget[button]:GetScript("OnClick")(widget[button], "LeftButton")
                    end
                end
            end
            EM2.Popups.CloseAll()
            world.widgets:RunTimers()
            local unit, lane = EM2.HUDSelection.AuraGroup()
            Check(unit == "target" and lane == expected, "a3 selection: lost " .. expected .. " after " .. (button or "picker"))
            local reset, _, why = EM2.HUDSelection.ResetTarget()
            Check(not reset and why == "Reset this part in its popup.", "a3 selection: Reset targets the previous frame")
            local field = expected .. "GroupOffsetY"
            local before = layout[field]
            EM2.Nudge.By(0, 1)
            Check(layout[field] == before + 1 and playerConf.offsetY == playerY, "a3 selection: arrows missed " .. expected)
            Check(EM2.Undo.DoUndo(), "a3 selection: lane nudge did not undo")
            Check(layout[field] == before, "a3 selection: Undo did not restore " .. expected .. " Y")
        end
        CheckLane(tBuff, "debuffLaneBtn", "debuff")
        CheckLane(tDebuff, "buffLaneBtn", "buff")
        CheckLane(tDebuff, nil, "debuff")
        local debuffX, debuffY = layout.debuffGroupOffsetX, layout.debuffGroupOffsetY
        local steps, SetTarget = 0, Public("MSUF_EM2_SetPreviewNudgeTarget")
        SetTarget({ Nudge = function() steps = steps + 1 end })
        EM2.Nudge.By(0, 1)
        SetTarget(nil)
        Check(steps == 1, "a3 selection: the menu preview lost its arrows")
        Moved("the menu preview's step moved the group too", 2, 0)
        Check(layout.debuffGroupOffsetX == debuffX and layout.debuffGroupOffsetY == debuffY,
            "a3 selection: the menu preview also moved the debuff group")
        ClickMover("player")
        EM2.Popups.CloseAll()
        EM2.Nudge.By(0, 1)
        Moved("a frame selected afterwards did not take the arrows", 2, 1)
        if hasBoss then
            auras.EditMode.RefreshUnit("boss2")
            local group = assert(auras.EditMode.groups.boss2.buff, "a3 selection: boss buffs missing")
            NativeGeometry(group)
            ClickAura(group, 12, 0)
            local boss = profile.perUnit.boss2.layout
            local bossY = boss.buffGroupOffsetY
            EM2.Nudge.By(0, 1)
            Check(boss.buffGroupOffsetY == bossY + 1, "a3 selection: the arrows missed the boss buffs")
            Moved("the boss buffs' step moved another element", 2, 1)
            Check(EM2.Undo.DoUndo() and EM2.Undo.DoUndo() and boss.buffGroupOffsetY == 20, "a3 selection: undo lost the boss buffs' place")
        end
        -- The pet's auras have no saved place until they are moved: the first step starts where they are shown.
        profile.showPet, profile.perUnit.pet = true, nil
        profile.shared.buffGroupOffsetX, profile.shared.buffGroupOffsetY = 0, 34
        profile.shared.debuffGroupOffsetX, profile.shared.debuffGroupOffsetY = 330, 34
        profile.shared.buffGroupIconSize, profile.shared.debuffGroupIconSize = 28, 28
        local function PetLane(kind)
            auras.InvalidateUnitRuntimeConfig("pet")
            local lane = auras.ResolveUnitFrameConfig("pet").lanes[kind]
            return lane.x, lane.y, lane.size
        end
        -- With a modifier held a click means the lane itself, not the list of everything under the pointer.
        local modifier = env.IsModifierKeyDown
        env.IsModifierKeyDown = function() return true end
        for _, kind in ipairs({ "debuff", "buff" }) do
            auras.EditMode.RefreshUnit("pet")
            local group = assert(auras.EditMode.groups.pet[kind], "a3 selection: pet auras missing")
            NativeGeometry(group)
            NativeGeometry(group.Body)
            ClickAura(group)
            -- The popup shows the lane as it stands in the game, and a typed Y moves it by that much and changes nothing else.
            local popup
            for _, widget in ipairs(world.widgets.frames) do
                if widget.frameName == "MSUF_EM2_AuraPopup" then popup = widget end
            end
            local shown = EM2.AuraPopup.IsOpen() and popup._titleFS:GetText()
            Check(shown == "Pet Auras", "a3 selection: a click on the pet's " .. kind .. "s opened " .. tostring(shown or "no popup"))
            if shown == "Pet Auras" then
                local x, y, size = PetLane(kind)
                Check(tonumber(popup.sizeBox:GetText()) == size and tonumber(popup.spacingBox:GetText()) == 2,
                    ("a3 selection: the pet's %ss have size %d and spacing 2, the popup shows %s and %s"):format(kind, size,
                        popup.sizeBox:GetText(), popup.spacingBox:GetText()))
                popup.yBox:SetText(tostring(tonumber(popup.yBox:GetText()) + 1))
                popup.yBox:GetScript("OnEnterPressed")(popup.yBox)
                local nextX, nextY, nextSize = PetLane(kind)
                Check(nextX == x and nextY == y + 1 and nextSize == size,
                    ("a3 selection: 1 px up in the popup took the pet's %ss from %d,%d at size %d to %d,%d at size %d")
                        :format(kind, x, y, size, nextX, nextY, nextSize))
                Check(EM2.Undo.DoUndo(), "a3 selection: the pet's popup step cannot be undone")
                nextX, nextY = PetLane(kind)
                Check(nextX == x and nextY == y, "a3 selection: undo lost the place of the pet's " .. kind .. "s")
            end
            EM2.Popups.CloseAll()
            local laneX, laneY = PetLane(kind)
            EM2.Nudge.By(1, 0)
            local nextX, nextY = PetLane(kind)
            Check(nextX == laneX + 1 and nextY == laneY, ("a3 selection: one step right moved the pet's %ss from %d,%d to %d,%d")
                :format(kind, laneX, laneY, nextX, nextY))
        end
        env.IsModifierKeyDown = modifier
        -- So does the first drag, also when only the other lane has a saved place.
        profile.perUnit.pet = nil
        for _, kind in ipairs({ "debuff", "buff" }) do
            local laneX, laneY = PetLane(kind)
            auras.EditMode.RefreshUnit("pet")
            ClickAura(auras.EditMode.groups.pet[kind], 12, 0)
            local nextX, nextY = PetLane(kind)
            Check(nextX == laneX + 12 and nextY == laneY, ("a3 selection: a drag to the right moved the pet's %ss from %d,%d to %d,%d")
                :format(kind, laneX, laneY, nextX, nextY))
        end
    end

    -- 1. Castbar + Target Buffs + Target Debuffs (both castbar lead and aura lead).
    ClickAura(tBuff)
    Check(EM2.Movers.GroupCount() == 0 and not tBuff._msufA3Grouped,
        "a3 group: plain click on aura should stay single without gold group highlight")
    shift = true
    ClickAura(tDebuff)
    Check(EM2.Movers.GroupCount() == 2 and tBuff._msufA3Grouped and tDebuff._msufA3Grouped,
        "a3 group: Shift-click did not group Target Buffs + Target Debuffs: " .. EM2.Movers.GroupCount())
    Check(not (EM2.AuraPopup and EM2.AuraPopup.IsOpen()), "a3 group: Shift-click left AuraPopup open")
    Check(tBuff._msufA3SelectionRole == "follower" and tDebuff._msufA3SelectionRole == "lead", "a3 group: role after Shift")
    ClickMover("castbar_target")
    Check(EM2.Movers.GroupCount() == 3, "a3 group: Shift-click did not add castbar_target: " .. EM2.Movers.GroupCount())
    shift = false

    local history = core.History
    local depth = history.GetHistoryState().undoCount
    local tLay = profile.perUnit.target.layout
    local cbX, cbY = db.general.castbarTargetOffsetX, db.general.castbarTargetOffsetY
    local bX, bY = tLay.buffGroupOffsetX, tLay.buffGroupOffsetY
    local dX, dY = tLay.debuffGroupOffsetX, tLay.debuffGroupOffsetY

    -- Drag with castbar_target as lead.
    ClickMover("castbar_target", 30, 15)
    Check(db.general.castbarTargetOffsetX == cbX + 30 and db.general.castbarTargetOffsetY == cbY + 15,
        "a3 group: castbar lead did not move by +30,+15")
    Check(tLay.buffGroupOffsetX == bX + 30 and tLay.buffGroupOffsetY == bY + 15,
        "a3 group: target buffs did not follow castbar drag: " .. tostring(tLay.buffGroupOffsetX) .. "," .. tostring(tLay.buffGroupOffsetY))
    Check(tLay.debuffGroupOffsetX == dX + 30 and tLay.debuffGroupOffsetY == dY + 15,
        "a3 group: target debuffs did not follow castbar drag: " .. tostring(tLay.debuffGroupOffsetX) .. "," .. tostring(tLay.debuffGroupOffsetY))
    local _, buffAnchor = tBuff:GetPoint(1)
    local _, debuffAnchor = tDebuff:GetPoint(1)
    Check(buffAnchor == core.UF.frames.target and debuffAnchor == core.UF.frames.target,
        "a3 group: aura follower lost its anchor to MSUF_target")
    Check(history.GetHistoryState().undoCount == depth + 1, "a3 group: castbar+auras drag was not one undo step")
    Check(EM2.Undo.DoUndo()
        and db.general.castbarTargetOffsetX == cbX and tLay.buffGroupOffsetX == bX and tLay.debuffGroupOffsetX == dX,
        "a3 group: single undo did not restore castbar and both aura lanes")
    Check(EM2.Undo.DoRedo()
        and db.general.castbarTargetOffsetX == cbX + 30 and tLay.buffGroupOffsetX == bX + 30 and tLay.debuffGroupOffsetX == dX + 30,
        "a3 group: redo did not reapply castbar and both aura lanes")

    -- Drag with Target Buffs aura group as lead.
    depth = history.GetHistoryState().undoCount
    ClickAura(tBuff, -20, 10)
    Check(tLay.buffGroupOffsetX == bX + 10 and tLay.buffGroupOffsetY == bY + 25,
        "a3 group: aura lead did not move by -20,+10: " .. tostring(tLay.buffGroupOffsetX) .. "," .. tostring(tLay.buffGroupOffsetY))
    Check(tLay.debuffGroupOffsetX == dX + 10 and tLay.debuffGroupOffsetY == dY + 25,
        "a3 group: debuff follower did not follow aura lead")
    Check(db.general.castbarTargetOffsetX == cbX + 10 and db.general.castbarTargetOffsetY == cbY + 25,
        "a3 group: castbar follower did not follow aura lead: " .. tostring(db.general.castbarTargetOffsetX) .. "," .. tostring(db.general.castbarTargetOffsetY))
    local _, leadAnchor = tBuff:GetPoint(1)
    Check(leadAnchor == core.UF.frames.target, "a3 group: aura lead lost its anchor to MSUF_target")
    Check(history.GetHistoryState().undoCount == depth + 1, "a3 group: aura-led drag was not one undo step")
    Check(EM2.Undo.DoUndo()
        and db.general.castbarTargetOffsetX == cbX + 30 and tLay.buffGroupOffsetX == bX + 30 and tLay.debuffGroupOffsetX == dX + 30,
        "a3 group: undo of aura-led drag did not restore all three")

    -- Arrow-key nudge moves castbar + buffs + debuffs as one undo step.
    depth = history.GetHistoryState().undoCount
    Check(EM2.Nudge.By(5, -3), "a3 group: arrow nudge refused")
    world.widgets:RunTimers()
    Check(db.general.castbarTargetOffsetX == cbX + 35 and db.general.castbarTargetOffsetY == cbY + 12
        and tLay.buffGroupOffsetX == bX + 35 and tLay.buffGroupOffsetY == bY + 12
        and tLay.debuffGroupOffsetX == dX + 35 and tLay.debuffGroupOffsetY == dY + 12,
        "a3 group: arrow nudge did not move castbar + buffs + debuffs together")
    Check(history.GetHistoryState().undoCount == depth + 1, "a3 group: arrow nudge was not one undo step")
    Check(EM2.Undo.DoUndo()
        and db.general.castbarTargetOffsetX == cbX + 30 and tLay.buffGroupOffsetX == bX + 30 and tLay.debuffGroupOffsetX == dX + 30,
        "a3 group: nudge undo did not restore all three")

    -- 2. Boss Buffs + Boss Debuffs with bossEditTogether canonicalization.
    if hasBoss then
        auras.EditMode.RefreshUnit("boss")
        for i = 1, 5 do
            local bg = auras.EditMode.groups["boss" .. i]
            NativeGeometry(assert(bg and bg.buff))
            NativeGeometry(assert(bg and bg.debuff))
        end
        local b1Buff = auras.EditMode.groups.boss1.buff
        local b2Buff = auras.EditMode.groups.boss2.buff
        local b1Debuff = auras.EditMode.groups.boss1.debuff
        local b5Debuff = auras.EditMode.groups.boss5.debuff
        ClickAura(b1Buff)
        EM2.Popups.CloseAll()
        shift = true
        ClickAura(b2Buff)
        Check(EM2.Movers.GroupCount() == 0,
            "a3 group: bossEditTogether created duplicate group for boss1+boss2 buffs")
        ClickAura(b1Debuff)
        Check(EM2.Movers.GroupCount() == 2 and b1Buff._msufA3Grouped and b2Buff._msufA3Grouped
            and b1Debuff._msufA3Grouped and b5Debuff._msufA3Grouped,
            "a3 group: boss Buffs+Debuffs did not highlight all 5 boss previews")
        shift = false
        ClickAura(b1Buff, 25, -10)
        for i = 1, 5 do
            local lay = profile.perUnit["boss" .. i].layout
            Check(lay.buffGroupOffsetX == 29 and lay.buffGroupOffsetY == 10
                and lay.debuffGroupOffsetX == 29 and lay.debuffGroupOffsetY == -30,
                "a3 group: boss" .. i .. " buffs/debuffs did not move together: "
                    .. tostring(lay.buffGroupOffsetX) .. "," .. tostring(lay.debuffGroupOffsetX))
        end
        Check(EM2.Nudge.By(2, 4), "a3 group: boss aura nudge refused")
        world.widgets:RunTimers()
        Check(profile.perUnit.boss1.layout.buffGroupOffsetX == 31 and profile.perUnit.boss5.layout.debuffGroupOffsetY == -26,
            "a3 group: boss aura nudge did not update boss1..5 buffs & debuffs")
        local custom1, custom2 = auras.MenuModel.CustomContainer("boss1", 1, true),
            auras.MenuModel.CustomContainer("boss2", 1, true)
        custom1.enabled, custom1.spellIDs = true, "774"
        custom2.enabled, custom2.spellIDs = true, "774"
        auras.EditMode.RefreshUnit("boss")
        local c1, c2 = auras.EditMode.groups.boss1.custom1, auras.EditMode.groups.boss2.custom1
        Check(c1 and c2, "a3 group: enabled custom containers were not added to both boss previews")
        if c1 and c2 then
            NativeGeometry(c1)
            NativeGeometry(c2)
            profile.shared.bossEditTogether = false
            EM2.Movers.ClearGroup()
            local c1X, c2X = custom1.placed.x, custom2.placed.x
            local c2ScreenX, c2ScreenY = Physical(c2)
            ClickAura(c1, 17, -9)
            Check(custom1.placed.x == c1X + 17 and custom1.placed.y == -9
                and custom2.placed.x == c2X + 17 and custom2.placed.y == -9,
                "a3 group: custom-container move did not retain the shared Boss 1-5 placement")
            local c2AfterX, c2AfterY = Physical(c2)
            Check(math.abs(c2AfterX - c2ScreenX - 17) < 0.1 and math.abs(c2AfterY - c2ScreenY + 9) < 0.1,
                "a3 group: Boss 2 preview stayed behind the shared custom-container placement")
            ClickAura(c2, 5, -2)
            Check(custom1.placed.x == c1X + 22 and custom1.placed.y == -11
                and custom2.placed.x == c2X + 22 and custom2.placed.y == -11,
                "a3 group: second boss custom-container drag jumped from stale placement")
            Check(EM2.Nudge.By(3, -1), "a3 group: custom-container nudge refused")
            world.widgets:RunTimers()
            Check(custom1.placed.x == c1X + 25 and custom1.placed.y == -12
                and custom2.placed.x == c2X + 25 and custom2.placed.y == -12,
                "a3 group: custom-container nudge did not update the shared boss placement once")
            local boss1BuffX = profile.perUnit.boss1.layout.buffGroupOffsetX
            local boss2BuffX = profile.perUnit.boss2.layout.buffGroupOffsetX
            ClickAura(b1Buff, 7, 0)
            Check(profile.perUnit.boss1.layout.buffGroupOffsetX == boss1BuffX + 7
                and profile.perUnit.boss2.layout.buffGroupOffsetX == boss2BuffX,
                "a3 group: independent normal boss lane ignored bossEditTogether=false")
            EM2.Popups.CloseAll()
        end
        profile.shared.bossEditTogether = true
    end

    -- 3. Anchored rider protection: target unit frame + target Buffs/Debuffs must NEVER double-move.
    ClickMover("target")
    EM2.Popups.CloseAll()
    shift = true
    ClickAura(tBuff)
    ClickAura(tDebuff)
    Check(EM2.Movers.GroupCount() == 3, "a3 group: target + auras did not form 3-member group")
    shift = false
    EM2.Movers.SetSelectionOnly(true)
    Check(EM2.Movers.Get("target"):IsShown() and tBuff:IsShown() and tDebuff:IsShown() and EM2.Movers.GroupCount() == 3,
        "a3 group: Selected only lost a selected frame or lane")
    Check(not EM2.Movers.Get("player"):IsShown(), "a3 group: unselected player remains in the selection")
    EM2.Movers.SetSelectionOnly(false)
    Check(EM2.Movers.GroupCount() == 3 and EM2.Movers.Get("player"):IsShown(), "a3 group: Show all lost the group or hid Player")
    local uX, uY = db.target.offsetX, db.target.offsetY
    local rbX, rbY = tLay.buffGroupOffsetX, tLay.buffGroupOffsetY
    local rdX, rdY = tLay.debuffGroupOffsetX, tLay.debuffGroupOffsetY
    local bPX, bPY = Physical(tBuff)
    ClickMover("target", 35, 12)
    local nbPX, nbPY = Physical(tBuff)
    Check(db.target.offsetX == uX + 35 and db.target.offsetY == uY + 12,
        "a3 group: target unit frame did not move by +35,+12")
    Check(tLay.buffGroupOffsetX == rbX and tLay.buffGroupOffsetY == rbY
        and tLay.debuffGroupOffsetX == rdX and tLay.debuffGroupOffsetY == rdY,
        "a3 group: anchored auras double-moved their own offsets when target frame led")
    Check(Near(nbPX, bPX + 35) and Near(nbPY, bPY + 12),
        "a3 group: anchored aura did not physically ride with target frame")

    -- Dragging the riding aura group as LEAD moves the target unit frame without double-moving the aura!
    ClickAura(tBuff, 15, -5)
    Check(db.target.offsetX == uX + 50 and db.target.offsetY == uY + 7,
        "a3 group: target unit frame did not follow when riding aura led")
    Check(tLay.buffGroupOffsetX == rbX and tLay.buffGroupOffsetY == rbY
        and tLay.debuffGroupOffsetX == rdX and tLay.debuffGroupOffsetY == rdY,
        "a3 group: riding aura double-moved when dragged as lead")

    -- With Snap on, an element that rides along does not pull the group back at the release.
    do
        local rider = EM2.Registry.Get("external:grouptest:rider").getFrame()
        rider:ClearAllPoints()
        rider:SetPoint("CENTER", tBuff, "CENTER", 0, 60)
        EM2.Movers.SyncAll()
        db.general.editModeSnapEnabled = true
        ClickAura(tBuff, 6, 0, 1)
        Check(db.target.offsetX == uX + 56, "a3 group: a release in motion dropped the group on its rider's old place, "
            .. tostring(db.target.offsetX) .. " instead of " .. uX + 56)
        db.general.editModeSnapEnabled = false
    end

    -- 4. Shift-click toggle-out, hide drop, and clean Edit Mode exit (zero lingering drivers).
    shift = true
    ClickAura(tDebuff)
    Check(EM2.Movers.GroupCount() == 2 and not tDebuff._msufA3Grouped and not (EM2.AuraPopup and EM2.AuraPopup.IsOpen()),
        "a3 group: Shift-click toggle-out failed")
    shift = false
    tBuff:Hide()
    if tBuff:GetScript("OnHide") then tBuff:GetScript("OnHide")(tBuff) end
    Check(EM2.Movers.GroupCount() == 0, "a3 group: hiding a grouped aura did not drop the group")

    -- 5. A drag shows how far the next element is, per direction; what rides
    -- along is no neighbour, and nothing stays behind after the release.
    tBuff:Show()
    for key, x in pairs({ player = -200, target = 180 }) do
        db[key].point, db[key].relativePoint, db[key].anchorToUnitframe = "CENTER", "CENTER", "GLOBAL"
        db[key].anchorFrameName, db[key].screenPositionMode, db[key].offsetX, db[key].offsetY = nil, nil, x, -80
        core.UF.frames[key]:SetScale(1)
        core.UF.Config.RefreshUnit(key)
        core.UF.Factory.ForceReanchor(key)
    end
    EM2.Movers.SyncAll()
    local function OnlyMovers(...)
        for _, m in pairs(EM2.Movers.All()) do
            m:Hide()
            for _, region in ipairs(m._msufSupplementalRegions or {}) do region:Hide() end
        end
        for _, byUnit in pairs(auras.EditMode.groups) do
            for _, group in pairs(byUnit) do if group ~= tBuff and group ~= tDebuff then group:Hide() end end
        end
        for i = 1, select("#", ...) do
            local m = EM2.Movers.Get((select(i, ...)))
            NativeGeometry(m)
            m:Show()
        end
    end
    local function Gaps()
        local text, axes = {}, 0
        for _, widget in ipairs(world.widgets.frames) do
            if widget._gapLabel then
                axes = axes + 1
                if widget:IsShown() then text[#text + 1] = widget._gapLabel:GetText() end
            end
        end
        return table.concat(text, " "), axes
    end
    local function Hold(region, script, dx, dy)
        world.widgets:AdvanceTime(1)
        cursorX, cursorY = Physical(region)
        mouseDown = true
        region:GetScript("OnMouseDown")(region, "LeftButton")
        if script then region:GetScript(script)(region, "LeftButton") end
        cursorX, cursorY = cursorX + dx, cursorY + dy
        ticker:GetScript("OnUpdate")(ticker, .016)
    end
    local function Release(region)
        mouseDown = false
        region:GetScript("OnMouseUp")(region, "LeftButton")
        world.widgets:RunTimers()
        Check(Gaps() == "", "distance: stayed on screen after the release: " .. Gaps())
        EM2.Popups.CloseAll()
    end
    -- Input strips lie inside the grid. They are never additional visible bars.
    do
        OnlyMovers()
        local function Box(x, y, w, h)
            local f = env.CreateFrame("Frame", nil, ui)
            NativeGeometry(f)
            f:SetSize(w, h)
            f:SetPoint("BOTTOMLEFT", ui, "BOTTOMLEFT", x, y)
            f:Show()
            return f
        end
        local outer, inside = Box(0, 0, 400, 200), Box(50, 50, 30, 30)
        local strips = { Box(0, 0, 8, 200), Box(392, 0, 8, 200), Box(0, 0, 400, 8), Box(0, 192, 400, 8) }
        outer._msufSupplementalRegions = strips
        local all, adapter = EM2.Movers.All, EM2.Movers.GetAuraGroupAdapter
        EM2.Movers.All = function() return { player = outer } end
        EM2.Movers.GetAuraGroupAdapter = function() end
        local function Measure(outline)
            outer._msufOutlineOnly = outline
            EM2.Snap.BeginGaps({ key = "target", bar = inside, mover = inside })
            EM2.Snap.ShowGaps(0, 0)
            local text = Gaps()
            EM2.Snap.HideGuides(true)
            return text
        end
        Check(Measure(false) == "42 px 42 px", "distance: additional visible frames were ignored")
        local text = Measure(true)
        Check(text == "", "distance: hollow raid input strips reported " .. text)
        EM2.Movers.All, EM2.Movers.GetAuraGroupAdapter = all, adapter
        outer:Hide()
        inside:Hide()
        for _, strip in ipairs(strips) do strip:Hide() end
    end
    local targetMover, playerMover = EM2.Movers.Get("target"), EM2.Movers.Get("player")
    OnlyMovers("player", "target")
    Hold(targetMover, nil, -40, 0)
    local text, axes = Gaps()
    Check(text == "92 px" and axes == 2, "distance: Player is 92 px away, shown: " .. text)
    local writes = 0
    for _, widget in ipairs(world.widgets.frames) do
        local label = widget._gapLabel
        if label then
            local SetText = label.SetFormattedText
            label.SetFormattedText = function(...) writes = writes + 1 return SetText(...) end
        end
    end
    cursorY = cursorY + 5
    ticker:GetScript("OnUpdate")(ticker, .016)
    Check(Gaps() == "92 px" and writes == 0, "distance: an unchanged number was written again")
    cursorY = cursorY + 100
    ticker:GetScript("OnUpdate")(ticker, .016)
    Check(Gaps() == "", "distance: Player is in neither direction, shown: " .. Gaps())
    cursorX, cursorY = cursorX - 340, cursorY
    ticker:GetScript("OnUpdate")(ticker, .016)
    Check(Gaps() == "70 px", "distance: Player is 70 px below, shown: " .. Gaps())
    Release(targetMover)
    -- Snapped edge to edge: 0 px, not an overlap.
    db.target.offsetX, db.target.offsetY = 180, -80
    core.UF.Config.RefreshUnit("target")
    core.UF.Factory.ForceReanchor("target")
    EM2.Movers.SyncKey("target")
    OnlyMovers("player", "target")
    db.general.editModeSnapEnabled = true
    Hold(targetMover, nil, -129, 0)
    Check(Gaps() == "0 px", "distance: snapped frames are 0 px apart, shown: " .. Gaps())
    Release(targetMover)
    db.general.editModeSnapEnabled = false
    -- Boss 2-5 have no mover of their own but take up room like Boss 1.
    if hasBoss then
        db.boss.offsetX, db.boss.offsetY = -260, 280
        for i = 1, 5 do core.UF.Config.RefreshUnit("boss" .. i) end
        core.UF.Factory.ForceReanchor("boss")
        EM2.Movers.SyncAll()
        OnlyMovers("target", "boss")
        -- Isolate the frame gap from Target's independently positioned aura lanes.
        tBuff:Hide()
        tDebuff:Hide()
        local third = EM2.Movers.Get("boss")._msufSupplementalRegions[2]
        NativeGeometry(third)
        third:Show()
        local _, _, right, _, row = EM2.Snap.GetFrameEdgesUI(third)
        local left, _, _, _, middle = EM2.Snap.GetFrameEdgesUI(targetMover)
        Hold(targetMover, nil, 0, row - middle)
        Check(left > right and Gaps() == ("%d px"):format(left - right + .5), "distance: Boss 3 was overlooked: " .. Gaps())
        Release(targetMover)
        -- Boss 1 leads, Boss 3 meets Target first.
        local bossMover = EM2.Movers.Get("boss")
        EM2.Movers.SyncKey("target")
        OnlyMovers("target", "boss")
        third:Show()
        Hold(bossMover, nil, 20, 0)
        Check(Gaps() == ("%d px"):format(left - right - 20 + .5), "distance: the drag measured Boss 1 alone: " .. Gaps())
        Release(bossMover)
        -- The auras of Boss 2-5 ride along on frames that are not anchored to Boss 1.
        auras.BumpRuntimeConfig()
        auras.EditMode.RefreshUnit("boss")
        OnlyMovers("boss")
        for i = 1, 5 do auras.EditMode.groups["boss" .. i].buff:Show() end
        Hold(bossMover, nil, 20, 0)
        Check(Gaps() == "", "distance: the stack's own auras count as neighbours: " .. Gaps())
        Release(bossMover)
        tBuff:Show()
        tDebuff:Show()
    end
    -- Aura previews have a drag loop of their own.
    auras.BumpRuntimeConfig()
    auras.EditMode.RefreshUnit("target")
    OnlyMovers("target")
    tDebuff:Hide()
    Hold(tBuff, "OnDragStart", 0, 90)
    local _, _, _, bottom = EM2.Snap.GetFrameEdgesUI(tBuff)
    local _, _, _, _, _, top = EM2.Snap.GetFrameEdgesUI(targetMover)
    Check(bottom > top and Gaps() == ("%d px"):format(bottom - top + .5), "distance: aura group shows " .. Gaps())
    Release(tBuff)
    -- So does a castbar preview dragged by itself.
    OnlyMovers("target")
    tBuff:Hide()
    tDebuff:Hide()
    Hold(castbarFrame, nil, 0, -70)
    Check(castbarFrame.dragMoved, "distance: the castbar preview did not start its own drag")
    local _, _, _, below = EM2.Snap.GetFrameEdgesUI(targetMover)
    local _, _, _, _, _, cast = EM2.Snap.GetFrameEdgesUI(castbarFrame)
    Check(below > cast and Gaps() == ("%d px"):format(below - cast + .5), "distance: castbar preview shows " .. Gaps())
    Release(castbarFrame)
    EM2.Movers.SyncAll()
    ClickMover("target")
    local view = EM2.HUDDock.inspectorView
    view:GetScript("OnClick")(view, "LeftButton")
    world.widgets:RunTimers()
    Check(EM2.Movers.SelectionOnly() and not castbarMover:IsVisible() and castbarFrame:IsVisible(),
        "Selected only did not expose the castbar preview beneath its mover")
    Hold(castbarFrame, nil, 15, -12)
    local general = db.general
    local midX, midY = general.castbarTargetOffsetX, general.castbarTargetOffsetY
    cursorX, cursorY = cursorX + 11, cursorY - 6
    Release(castbarFrame)
    Check(general.castbarTargetOffsetX == midX + 11 and general.castbarTargetOffsetY == midY - 6,
        "castbar: release discarded the last move")
    Hold(castbarFrame, nil, 12, 0)
    midX = general.castbarTargetOffsetX
    cursorX, mouseDown = cursorX + 9, false
    ticker:GetScript("OnUpdate")(ticker, .016)
    Check(not castbarFrame.isDragging and not history.IsHistoryCapturing() and general.castbarTargetOffsetX == midX + 9,
        "castbar: a missed MouseUp did not finish on the next tick")
    cursorX = cursorX + 31
    local nextTick = ticker:GetScript("OnUpdate")
    if nextTick then nextTick(ticker, .016) end
    Release(castbarFrame)
    Check(general.castbarTargetOffsetX == midX + 9, "castbar: later motion or a late MouseUp changed the endpoint")
    view:GetScript("OnClick")(view, "LeftButton")
    -- SIZE has no current switch. Exercise its shared handler before the first tick.
    local sizing = env.MSUF_EditModeSizing
    env.MSUF_EditModeSizing = true
    local undoCount = history.GetHistoryState().undoCount
    mouseDown = true
    castbarFrame:GetScript("OnMouseDown")(castbarFrame, "LeftButton")
    cursorX, cursorY = cursorX + 13, cursorY + 9
    Release(castbarFrame)
    env.MSUF_EditModeSizing = sizing
    Check(general.castbarTargetBarWidth == castbarFrame.dragStartWidth + 13
        and general.castbarTargetBarHeight == castbarFrame.dragStartHeight + 9,
        "castbar: release discarded a resize before the first tick")
    Check(history.GetHistoryState().undoCount == undoCount + 1 and not castbarFrame.isDragging
        and not castbarFrame._msufCastbarHistoryDrag, "castbar: release did not commit exactly one resize")
    undoCount = history.GetHistoryState().undoCount
    Hold(castbarFrame, nil, 0, 0)
    cursorX = cursorX + 2
    Release(castbarFrame)
    Check(not castbarFrame.dragMoved and history.GetHistoryState().undoCount == undoCount,
        "castbar: a shaky click created a move")
    Hold(castbarFrame, nil, 12, 0)
    local last = general.castbarTargetOffsetX
    castbarFrame:Hide()
    castbarFrame:GetScript("OnHide")(castbarFrame)
    Check(not castbarFrame.isDragging and not history.IsHistoryCapturing(), "castbar: hiding left a drag open")
    castbarFrame:Show()
    castbarFrame:GetScript("OnShow")(castbarFrame)
    cursorX = cursorX + 44
    Release(castbarFrame)
    Check(general.castbarTargetOffsetX == last, "castbar: stale release after re-show moved the bar")
    for _, stop in ipairs({ "OnMouseUp", "OnUpdate" }) do
        Hold(castbarFrame, nil, 12, 0)
        last = general.castbarTargetOffsetX
        cursorX = cursorX + 22
        local lock = Public("MSUF_IsConfigCombatLocked")
        Check(lock("PLAYER_REGEN_DISABLED") and not env.InCombatLockdown(), "castbar: combat edge setup failed")
        if stop == "OnMouseUp" then castbarFrame:GetScript(stop)(castbarFrame, "LeftButton")
        else ticker:GetScript(stop)(ticker, .016) end
        Check(not castbarFrame.isDragging and not history.IsHistoryCapturing() and general.castbarTargetOffsetX == last,
            "castbar: " .. stop .. " crossed the combat edge or left a drag open")
        lock("PLAYER_REGEN_ENABLED")
        Release(castbarFrame)
    end
    tBuff:Show()
    -- Two selected frames move together: neither is the other's neighbour.
    OnlyMovers("player", "target")
    ClickMover("player")
    EM2.Popups.CloseAll()
    shift = true
    ClickMover("target")
    shift = false
    Check(EM2.Movers.GroupCount() == 2, "distance: no group of two")
    Hold(playerMover, nil, 10, 0)
    Check(Gaps() == "", "distance: a frame that moves along counts as neighbour: " .. Gaps())
    Release(playerMover)
    EM2.Movers.ClearGroup()
    -- 6. An aura group dragged alone. It snaps where it is drawn at every frame scale.
    local function PlaceLane(scale)
        core.UF.frames.target:SetScale(scale)
        tLay.buffGroupOffsetX, tLay.buffGroupOffsetY = 0, 24
        auras.BumpRuntimeConfig()
        auras.EditMode.RefreshUnit("target")
        OnlyMovers()
        tDebuff:Hide()
    end
    local function ToScreenCenter()
        local _, x, _, _, y = EM2.Snap.GetFrameEdgesUI(tBuff)
        return ui:GetWidth() / 2 - x, ui:GetHeight() / 2 - y
    end
    db.general.editModeSnapEnabled = true
    for _, scale in ipairs({ 1, 1.25, .8 }) do
        PlaceLane(scale)
        local dx, dy = ToScreenCenter()
        Hold(tBuff, "OnDragStart", dx - 5, dy + 5)
        dx, dy = ToScreenCenter()
        Check(math.abs(dx) <= scale and math.abs(dy) <= scale,
            ("aura lane: 5 px from the screen centre it stays %.1f, %.1f px off at frame scale %s"):format(dx, dy, scale))
        Release(tBuff)
    end
    db.general.editModeSnapEnabled = false
    PlaceLane(1)
    db.general.editModeSnapEnabled = true
    Hold(tBuff, "OnDragStart", 18, 12)
    local readCursor, all = env.GetCursorPosition, EM2.Movers.All
    local reads, scans = 0, 0
    env.GetCursorPosition = function() reads = reads + 1 return readCursor() end
    EM2.Movers.All = function(...) scans = scans + 1 return all(...) end
    ticker:GetScript("OnUpdate")(ticker, .016)
    env.GetCursorPosition, EM2.Movers.All = readCursor, all
    Check(reads == 1 and scans == 1, ("aura lane: %d cursor reads and %d mover scans per held tick"):format(reads, scans))
    Release(tBuff)
    db.general.editModeSnapEnabled = false
    -- The widget stub only flips shown. Fire native visibility scripts on the drag owners.
    local attach = core.EditModeKinds.Attach
    core.EditModeKinds.Attach = function(kind, owner, callback)
        if kind == "aura" and not owner:IsShown() then
            owner.Show = function(self)
                local hidden = not self:IsShown()
                world.widgets.Methods.Show(self)
                if hidden then self:GetScript("OnShow")(self) end
            end
        end
        return attach(kind, owner, callback)
    end
    local function Flick(first, held, last, start, stop)
        PlaceLane(1)
        world.widgets:AdvanceTime(1)
        cursorX, cursorY = Physical(tBuff)
        mouseDown = true
        tBuff:GetScript("OnMouseDown")(tBuff, "LeftButton")
        cursorX = cursorX + first
        if start then tBuff:GetScript(start)(tBuff, "LeftButton") end
        if held then
            ticker:GetScript("OnUpdate")(ticker, .016)
            cursorX = cursorX + held
            ticker:GetScript("OnUpdate")(ticker, .016)
        end
        cursorX, mouseDown = cursorX + last, false
        if stop then
            tBuff:GetScript(stop)(tBuff, "LeftButton")
        else
            tBuff:Hide()
            tBuff:GetScript("OnHide")(tBuff)
        end
        world.widgets:RunTimers()
        return tLay.buffGroupOffsetX
    end
    for _, distance in ipairs({ 1, 3, 5, 24 }) do
        local moved = Flick(distance, nil, 0, nil, "OnMouseUp")
        Check(moved == (distance < 3 and 0 or distance), "aura lane: same-frame drag of " .. distance .. " moved it by " .. moved)
        Check(not tBuff._dragging and not ticker:GetScript("OnUpdate"), "same-frame release kept the drag alive")
        EM2.Popups.CloseAll()
    end
    local moved = Flick(12, 20, 18, nil, "OnMouseUp")
    Check(moved == 50, "aura lane: a 50 px flick moved it by " .. moved)
    moved = Flick(12, 20, 18, "OnDragStart", "OnDragStop")
    Check(moved == 50, "aura lane: a 50 px flick through the client's drag moved it by " .. moved)
    moved = Flick(5, 0, 0, nil, "OnMouseUp")
    Check(moved == 5, "aura lane: a 5 px correction moved it by " .. moved)
    moved = Flick(12, 20, 18, nil, nil)
    Check(moved == 32, "aura lane: hidden while held it left its last shown place: " .. moved)
    EM2.Popups.CloseAll()
    PlaceLane(1)
    ClickAura(tBuff)
    core.EditModeKinds.Attach = attach
    Check(tLay.buffGroupOffsetX == 0 and EM2.AuraPopup.IsOpen(), "aura lane: a plain click moved it or opened no popup")
    EM2.Popups.CloseAll()
    -- 7. A move changes the place of a lane and nothing else, also on a unit that got its Aura Style from another one.
    do
        profile.showPet = true
        auras.MenuModel.WriteLaneStyleNumber("target", "buff", "cooldownTextSize", 24, 6, 40)
        auras.MenuModel.WriteLaneStyleNumber("target", "buff", "iconZoom", 140, 100, 200)
        local function CheckStyleStays(label, source, unit, category, move)
            local function Lane()
                auras.InvalidateUnitRuntimeConfig(unit)
                local lane = auras.ResolveUnitFrameConfig(unit).lanes.buff
                return lane.x + lane.y, lane.cooldownSize, lane.iconZoom
            end
            profile.perUnit.pet = nil
            assert(core.MSUF2.UnitPage.CopyUnitSettings(source, unit, { [category] = true }))
            world.widgets:RunTimers()
            local place, size, zoom = Lane()
            Check(size == 24 and zoom == 140, "aura style: the copy did not reach the " .. unit)
            auras.EditMode.RefreshUnit(unit)
            local group = assert(auras.EditMode.groups[unit].buff, "aura style: buffs missing")
            NativeGeometry(group)
            move(group)
            EM2.Popups.CloseAll()
            local nextPlace, nextSize, nextZoom = Lane()
            Check(nextPlace ~= place, "aura style: " .. label .. " did not move the " .. unit .. "'s Buffs")
            Check(nextSize == size and nextZoom == zoom, ("aura style: %s changed the %s's copied Buffs, timer text %d to %d, icon zoom %d to %d")
                :format(label, unit, size, nextSize, zoom, nextZoom))
        end
        CheckStyleStays("a drag", "target", "pet", "aurastyle", function(group) ClickAura(group, 12, 0) end)
        CheckStyleStays("an arrow key", "target", "pet", "aurastyle", function(group)
            ClickAura(group)
            EM2.Popups.CloseAll()
            EM2.Nudge.By(1, 0)
        end)
        CheckStyleStays("a new Y in the popup", "pet", "target", "auras", function(group)
            ClickAura(group)
            local popup
            for _, widget in ipairs(world.widgets.frames) do
                if widget.frameName == "MSUF_EM2_AuraPopup" then popup = widget end
            end
            popup.yBox:SetText(tostring(tonumber(popup.yBox:GetText()) + 7))
            popup.yBox:GetScript("OnEnterPressed")(popup.yBox)
            world.widgets:RunTimers()
        end)
    end

    -- The popup of a frame stays open while another element is dragged. Reset follows what the toolbar names.
    do
        local layout, playerConf, targetConf = profile.perUnit.target.layout, db.player, db.target
        local function Place(conf) return conf.offsetX .. "," .. conf.offsetY end
        for _, dragged in ipairs({ "target", "castbar_target", "aura" }) do
            OnlyMovers("player") -- a click where movers overlap asks which one is meant
            ClickMover("player")
            EM2.Movers.SyncAll()
            local kind, popup = EM2.HUDSelection.ResetTarget()
            Check(EM2.UnitPopup.IsOpen() and kind == "popup" and popup:IsShown(), "Reset ignores the popup of the selected frame")
            if dragged == "aura" then
                auras.EditMode.RefreshUnit("target")
                ClickAura(tBuff, 12, 0)
            else
                ClickMover(dragged, 40, 16)
            end
            local player, target, castX, buffX = Place(playerConf), Place(targetConf), db.general.castbarTargetOffsetX, layout.buffGroupOffsetX
            EM2.HUD.ResetCurrentPosition()
            world.widgets:RunTimers()
            Check(Place(playerConf) == player, "Reset after a drag of " .. dragged .. " moved the Player, whose popup was still open")
            Check((Place(targetConf) ~= target) == (dragged == "target")
                and (db.general.castbarTargetOffsetX ~= castX) == (dragged == "castbar_target") and layout.buffGroupOffsetX == buffX,
                "Reset did not put back the dragged element: " .. dragged)
        end
        -- The PvP trinket edits in the arena frame's popup: Reset puts back its own offset, not the arena frames.
        if EM2.Registry.Get("arena_trinket") then
            local factory = core.ArenaTrinkets.DEFAULTS
            for _, popupOpen in ipairs({ true, false }) do
                local arena = db.arena
                EM2.Undo.BeforeChange("unit", "arena")
                arena.offsetX, arena.offsetY, arena.trinketOffsetX, arena.trinketOffsetY = 57, 43, 31, -17
                world.widgets:RunTimers()
                EM2.State.SetUnitKey("arena_trinket")
                EM2.Popups.Open("arena_trinket")
                if not popupOpen then EM2.Popups.CloseAll() end
                Check(EM2.UnitPopup.IsOpen() == popupOpen and EM2.HUDSelection.ResetTarget() ~= nil, "Reset is greyed for the PvP trinket")
                EM2.HUD.ResetCurrentPosition()
                world.widgets:RunTimers()
                Check(Place(arena) == "57,43", "Reset of the PvP trinket moved the arena frames to " .. Place(arena))
                Check(arena.trinketOffsetX == factory.x and arena.trinketOffsetY == factory.y,
                    ("Reset left the PvP trinket at %s,%s"):format(tostring(arena.trinketOffsetX), tostring(arena.trinketOffsetY)))
                EM2.Undo.DoUndo()
                arena = db.arena
                Check(arena.trinketOffsetX == 31 and arena.trinketOffsetY == -17, "Undo did not bring the PvP trinket's place back")
            end
        else
            Check(not core.Client.SupportsUnit("arena1"), "the PvP trinket has no mover on a client with arena frames")
        end
        EM2.Popups.CloseAll()
    end
    EM2.State.Exit()
    Check(not EM2.State.IsActive() and EM2.Movers.GroupCount() == 0 and ticker:GetScript("OnUpdate") == nil,
        "a3 group: Edit Mode exit left group or ticker OnUpdate active")
end
-- A castbar drag moves only the preview. When Edit Mode closes with the button still held, the live bar takes the saved place too.
-- The preview takes the mouse itself where the castbar has no mover ("only this" view of its unit frame).
do
    local general, controller = db.general, EM2.ExternalProviders.Get("ellesmere")
    local ways = {
        escape = function() EM2.State.Exit("hud_escape") end,
        combat = function() world:FireEvent("PLAYER_REGEN_DISABLED") end,
    }
    ways["escape on the preview"], ways["combat on the preview"] = ways.escape, ways.combat
    if controller then
        ways.shell = function(mover, cfg)
            EM2.Ticker.Stop()
            local drag = assert(EM2.Ticker.BeginExternalDrag(mover, "castbar_target", cfg))
            local x, y = CenterUI(mover)
            mover:ClearAllPoints()
            mover:SetPoint("CENTER", ui, "BOTTOMLEFT", x + 40, y + 20)
            controller:ClearBindingMoveState({ key = "castbar_target", externalKey = "held-castbar", cfg = cfg,
                externalDrag = drag, externalApplied = EM2.Ticker.ApplyExternalDrag(drag) })
        end
    end
    general.editModeSnapEnabled = false
    for how, close in pairs(ways) do
        assert(EM2.State.Enter("target"))
        general.enableTargetCastbar, general.castbarPlayerPreviewEnabled = true, true
        Public("MSUF_UpdatePlayerCastbarPreview")()
        Public("MSUF_ApplyCastbarUnitAndSync")("target")
        world.widgets:RunTimers()
        EM2.Movers.SyncAll()
        local live = assert(core.Castbars.Frames.Get("target"), "live target castbar missing")
        local mover, cfg = assert(EM2.Movers.Get("castbar_target")), EM2.Registry.Get("castbar_target")
        local preview = core.Castbars.Frames.Get("targetPreview")
        NativeGeometry(preview)
        NativeGeometry(mover)
        EM2.Movers.SyncKey("castbar_target")
        world.widgets:AdvanceTime(1)
        local held = how:find("preview", 1, true) and preview or mover
        local _, _, _, liveX, liveY = live:GetPoint(1)
        local savedX, savedY = general.castbarTargetOffsetX, general.castbarTargetOffsetY
        if how ~= "shell" then
            cursorX, cursorY = Physical(mover)
            mouseDown = true
            held:GetScript("OnMouseDown")(held, "LeftButton")
            assert(held._dragging or held.isDragging, how .. ": castbar drag rejected")
            cursorX, cursorY = cursorX + 40, cursorY + 20
            ticker:GetScript("OnUpdate")(ticker, .06)
        end
        close(mover, cfg)
        held:GetScript("OnHide")(held) -- the fixture hides without the script
        local _, _, _, x, y = live:GetPoint(1)
        local dx, dy = general.castbarTargetOffsetX - savedX, general.castbarTargetOffsetY - savedY
        Check(dx ~= 0 and dy ~= 0 and x - liveX == dx and y - liveY == dy,
            ("held castbar, %s: saved %+d,%+d but the live bar moved %+d,%+d"):format(how, dx, dy, x - liveX, y - liveY))
        mouseDown = false
        if how:find("combat", 1, true) then world:FireEvent("PLAYER_REGEN_ENABLED") end
        world.widgets:RunTimers()
        Check(not preview:IsShown() or how == "shell", "held castbar, " .. how .. ": the preview came back after Edit Mode closed")
        EM2.State.Exit()
    end
end
-- An inactive Mists Druid resource keeps its editor anchor even while hidden.
if arg[2] == "Mists" then
    EM2.State.Exit()
    db.general.editModeSnapEnabled = false
    db.bars.showClassPower = true
    Public("MSUF_ClassPower_Apply")()
    assert(EM2.State.Enter("player"))
    world.widgets:RunTimers()
    local resource = assert(Public("MSUF_ClassPowerContainer"), "Mists Druid resource missing")
    NativeGeometry(resource)
    Check(resource._msufAnchorOnly == true and not resource:IsShown(), "Mists Druid: expected inactive resource anchor")
    local cfg = assert(EM2.Registry.Get("classpower"))
    local mover = assert(EM2.Movers.Get("classpower"))
    NativeGeometry(mover)
    EM2.Movers.SyncKey("classpower")
    local x, y = CenterUI(resource)
    local mx, my = CenterUI(mover)
    Check(cfg.getFrame() == resource and mover:IsShown() and Near(mx, x) and math.abs(my-y) <= 8,
        "Mists Druid: mover does not cover inactive resource anchor")
    world.widgets:AdvanceTime(1)
    cursorX, cursorY = Physical(mover)
    mouseDown = true
    local started = mover:GetScript("OnMouseDown")(mover, "LeftButton")
    Check(started == true, "Mists Druid: resource drag rejected")
    if started then
        cursorX, cursorY = cursorX + 31, cursorY + 17
        local update = ticker:GetScript("OnUpdate")
        if update then update(ticker, .016) end
        mouseDown = false
        mover:GetScript("OnMouseUp")(mover, "LeftButton")
        world.widgets:RunTimers()
        local fx, fy = CenterUI(resource)
        Check(Near(fx, x + 31) and Near(fy, y + 17), "Mists Druid: inactive resource did not move by +31/+17")
    end
    mouseDown = false
    EM2.State.Exit()
end

-- Every preview entry point must respect the client's focus support.
if arg[2] == "Vanilla" or arg[2] == "TBC" then
    EM2.State.Exit()
    db.general.editModeSnapEnabled = false
    db.general.castbarPlayerPreviewEnabled = true
    db.general.castbarFocusOffsetX, db.general.castbarFocusOffsetY = 120, 100
    assert(EM2.State.Enter("player"))
    local function CheckFocus(label)
        world.widgets:RunTimers()
        local f = core.Castbars.Frames.Get("focusPreview")
        local m = EM2.Movers.Get("castbar_focus")
        if arg[2] == "Vanilla" then
            Check(not f and focusCreations == 0 and not (m and m:IsShown()),
                "Vanilla focus: " .. label .. " created a preview or shown mover")
        else
            Check(f and f:IsShown() and m and m:IsShown(), "TBC focus: " .. label .. " missing preview or mover")
        end
    end
    for _, detached in ipairs({ false, true }) do
        db.general.castbarFocusDetached = detached
        Public("MSUF_UpdatePlayerCastbarPreview")()
        EM2.Movers.SyncAll()
        CheckFocus("update")
        local page = Public("MSUF_ApplyCastbarPagePreviewState")
        local result = page("focus")
        Check((result == "focus") == (arg[2] == "TBC"), "focus page preview returned wrong result")
        EM2.Movers.SyncAll()
        CheckFocus("page")
        page(nil)
        Public("MSUF_SetFocusCastbarTestMode")(true)
        EM2.Movers.SyncAll()
        CheckFocus("test mode")
        local positioned = Public("MSUF_PositionCastbarPreviewUnit")("focus")
        Check((positioned == true) == (arg[2] == "TBC"), "focus positioning returned wrong result")
        CheckFocus("position")
        core.Castbars.Previews.PositionFocusCastbarPreview()
        CheckFocus("focus position")
        Public("MSUF_SetFocusCastbarTestMode")(false)
    end
    -- The supported Vanilla target and TBC focus still respond to a real drag.
    local unit = arg[2] == "Vanilla" and "target" or "focus"
    local cap = unit == "target" and "Target" or "Focus"
    db.general["castbar" .. cap .. "Detached"] = true
    db.general["castbar" .. cap .. "OffsetX"], db.general["castbar" .. cap .. "OffsetY"] = 120, 100
    Public("MSUF_Set" .. cap .. "CastbarTestMode")(true)
    world.widgets:RunTimers()
    EM2.Movers.SyncAll()
    local f = assert(core.Castbars.Frames.Get(unit .. "Preview"))
    local m = assert(EM2.Movers.Get("castbar_" .. unit))
    NativeGeometry(f)
    NativeGeometry(m)
    local x, y = CenterUI(f)
    world.widgets:AdvanceTime(1)
    cursorX, cursorY = Physical(m)
    mouseDown = true
    local started = m:GetScript("OnMouseDown")(m, "LeftButton")
    Check(started == true, unit .. ": supported castbar drag rejected")
    if started then
        cursorX, cursorY = cursorX + 31, cursorY + 17
        local update = ticker:GetScript("OnUpdate")
        if update then update(ticker, .016) end
        mouseDown = false
        m:GetScript("OnMouseUp")(m, "LeftButton")
        world.widgets:RunTimers()
        local fx, fy = CenterUI(f)
        Check(Near(fx, x + 31) and Near(fy, y + 17), unit .. ": supported castbar did not follow drag")
    end
    mouseDown = false
    Public("MSUF_Set" .. cap .. "CastbarTestMode")(false)
    EM2.State.Exit()
end

-- The toolbar accepts input after the group listener, one frame before the movers.
do
    local GF = core.GF
    inRaid = false
    GF.InvalidateLayoutRoster()
    GF.GetConf("raid").enabled = true
    local show, entered = EM2.Movers.Show, false
    EM2.Movers.Show = function()
        EM2.Movers.Show = show
        entered = true
        Check(GF._groupEditActive and not EM2.Movers.IsShown() and not GF._previewActive.raid,
            "raid entry test missed the frame before the movers")
        local size = assert(EM2.HUDDock.inspectorSize)
        size:GetScript("OnClick")(size, "LeftButton")
        Check(EM2.Popups.IsAnyOpen() and GF._previewActive.raid, "raid entry popup opened without members")
        return show()
    end
    assert(EM2.State.Enter("gf_raid"))
    world.widgets:RunTimers()
    local handle = EM2.Movers.Get("gf_raid")
    Check(entered and GF._previewActive.raid and handle and handle:IsShown() and not handle._msufOutlineOnly,
        "raid entry lost popup members or the full mover")
    local sync, syncs = GF.ShowAdditionalGroupPreview, 0
    GF.ShowAdditionalGroupPreview = function(...)
        syncs = syncs + 1
        return sync(...)
    end
    EM2.State.Exit()
    GF.ShowAdditionalGroupPreview = sync
    Check(syncs == 0 and not GF._previewActive.raid and not EM2.Movers.IsShown(), "exit repainted or retained raid samples")
    local raid, partyExtra = GF.GetConf("raid"), GF.GetConf("party")
    raid.petsEnabled, partyExtra.enabled = true, true
    assert(EM2.State.Enter("gf_party"))
    world.widgets:RunTimers()
    local pets = assert(GF.GetAdditionalEditPreviewFrame("raid", "pets"))
    local hidePets, resizePet = pets.Hide, pets.buttons[1].SetSize
    local hides, sizes = 0, 0
    pets.Hide = function(self, ...) hides = hides + 1 return hidePets(self, ...) end
    pets.buttons[1].SetSize = function(self, ...) sizes = sizes + 1 return resizePet(self, ...) end
    -- Moving Party through its actual offset editor must not release or repaint Raid pets.
    do
        EM2.Popups.Open("gf_party")
        local box
        for _, f in ipairs(world.widgets.frames) do
            if f.frameName == "MSUF_EM2_GFPopup_party" then box = f.xBox end
        end
        world.widgets:RunTimers()
        local start = assert(tonumber(box:GetText()))
        local function MoveParty(x)
            hides, sizes = 0, 0
            box:SetText(tostring(x))
            box:GetScript("OnEnterPressed")(box)
            world.widgets:RunTimers()
            Check(partyExtra.offsetX == x, "party offset test did not move Party")
            Check(hides == 0 and sizes == 0 and GF.GetAdditionalEditPreviewFrame("raid", "pets") == pets,
                ("party offset rewrote raid pets: hides %d sizes %d"):format(hides, sizes))
        end
        MoveParty(start + 1)
        MoveParty(start)
        EM2.Popups.CloseAll()
        world.widgets:RunTimers()
    end
    pets.Hide, pets.buttons[1].SetSize = hidePets, resizePet
    EM2.State.Exit()
end

-- X edits move the member block only. Count writes to every independent
-- pet button, then prove a real settings refresh still updates the same pets.
for _, kind in ipairs(core.Client.SupportsGroupKind("mythicraid")
    and { "party", "raid", "mythicraid" } or { "party", "raid" }) do
    local GF = core.GF
    local conf = GF.GetConf(kind)
    local enabled, petsEnabled, cap, width = conf.enabled, conf.petsEnabled, conf.petsMaxCount, conf.petsWidth
    conf.enabled, conf.petsEnabled, conf.petsMaxCount, conf.petsWidth = true, true, 40, 100
    assert(EM2.State.Enter("gf_" .. kind))
    world.widgets:RunTimers()
    EM2.Popups.Open("gf_" .. kind)
    FlushGroupPreview()
    world.widgets:RunTimers()
    local box, slider
    for _, f in ipairs(world.widgets.frames) do
        if f.frameName == "MSUF_EM2_GFPopup_" .. kind then box, slider = f.xBox, f.previewSlider end
    end
    local _, plus = assert(box):GetPoint()
    local key = assert(box._msufGFOffsetKey)
    local saved = conf[key]
    local start = tonumber(saved) or assert(tonumber(box:GetText()))
    local pets = assert(GF.GetAdditionalEditPreviewFrame(kind, "pets"))
    local n = kind == "raid" and 40 or kind == "mythicraid" and 20 or 5
    local methods, sizes, clears, points = {}, 0, 0, 0
    for i = 1, n do
        local b = assert(pets.buttons[i])
        local size, clear, place = b.SetSize, b.ClearAllPoints, b.SetPoint
        methods[i] = { size, clear, place }
        b.SetSize = function(...) sizes = sizes + 1 return size(...) end
        b.ClearAllPoints = function(...) clears = clears + 1 return clear(...) end
        b.SetPoint = function(...) points = points + 1 return place(...) end
    end
    plus:GetScript("OnClick")(plus)
    FlushGroupPreview()
    world.widgets:RunTimers()
    Check(conf[key] == start + 1 and GF._previewActive[kind] and pets:IsVisible(),
        kind .. " X +1 did not move the shown group with visible pets")
    Check(sizes == 0 and clears == 0 and points == 0,
        ("%s X +1 repainted pets: sizes %d clears %d points %d"):format(kind, sizes, clears, points))
    sizes, clears, points = 0, 0, 0
    conf.petsWidth = 111
    Public("MSUF_GF_EM2_ShowPreview")()
    world.widgets:RunTimers()
    Check(sizes >= n and clears >= n and points >= n and pets.buttons[n]:GetWidth() == 111,
        kind .. " full refresh skipped a changed pet width")
    if kind == "raid" then
        local function VisiblePets()
            local visible = 0
            for i = 1, n do
                if pets.buttons[i]:IsVisible() then visible = visible + 1 end
            end
            return visible
        end
        local function Resize(requested, visible, writes)
            sizes, clears, points = 0, 0, 0
            slider:GetScript("OnValueChanged")(slider, requested)
            FlushGroupPreview()
            world.widgets:RunTimers()
            Check(GF._previewShownCounts.raid == requested and VisiblePets() == visible,
                ("raid size %d expected %d pets, got %d"):format(requested, visible, VisiblePets()))
            Check(sizes == writes and clears == writes and points == writes,
                ("raid size %d cap %d: sizes %d clears %d points %d, expected %d each"):format(
                    requested, conf.petsMaxCount, sizes, clears, points, writes))
        end
        conf.petsMaxCount = 10
        GF.RefreshAdditionalGroups()
        Check(GF._previewShownCounts.raid == 40 and VisiblePets() == 10, "ten-pet cap setup failed")
        Resize(39, 10, 0)
        -- Refresh the independent block from its stored request, not the slider.
        conf.petsMaxCount = 40
        GF.RefreshAdditionalGroups()
        Check(VisiblePets() == 39, "uncapping restored the previous request instead of 39 pets")
        conf.petsMaxCount = 12
        GF.RefreshAdditionalGroups()
        Check(VisiblePets() == 12, "second cap did not take effect")
        Resize(12, 12, 0)
        Resize(10, 10, 10)
        Resize(11, 11, 11)
        Resize(39, 12, 12)
        Resize(40, 12, 0)
    end
    for i = 1, n do
        local b, m = pets.buttons[i], methods[i]
        b.SetSize, b.ClearAllPoints, b.SetPoint = m[1], m[2], m[3]
    end
    EM2.State.Exit()
    conf.enabled, conf.petsEnabled, conf.petsMaxCount, conf.petsWidth = enabled, petsEnabled, cap, width
    conf[key] = saved
end

-- A raid roster can exist without a visible header. Only subgroup 3 is
-- allowed, but all ten members are in the first two subgroups.
do
    local GF = core.GF
    local raid = GF.GetConf("raid")
    inRaid = true
    raid.enabled, raid.preserveRaidGroups, raid.sortMode = true, true, "GROUP"
    raid.collapseEmptyGroups, raid.maxColumns, raid.layoutTiersEnabled = false, 2, false
    raid.groupFilter = { false, false, true }
    GF.InvalidateLayoutRoster()
    local function HeaderShown(header) return header:IsShown() end
    local function RefreshRaid()
        GF.RefreshGeometry("raid")
        Public("MSUF_GF_EM2_ShowPreview")()
        world.widgets:RunTimers()
    end
    assert(EM2.State.Enter("gf_raid"))
    world.widgets:RunTimers()
    RefreshRaid()
    local first = assert(GF.headers.raid)
    local handle = assert(EM2.Movers.Get("gf_raid"))
    local popup
    for _, f in ipairs(world.widgets.frames) do
        if f.frameName == "MSUF_EM2_GFPopup_raid" then popup = f end
    end
    Check(GF.GetLiveGroupKind() == "raid" and first._msufRaidGroupCount == 2 and not GF.ForEachHeader("raid", HeaderShown),
        "raid filter setup did not hide both headers")
    local function CheckFiltered()
        Check(handle:IsShown() and handle._msufOutlineOnly and not handle:IsMouseEnabled()
            and not GF._previewActive.raid, "filtered raid showed members or blocked clicks with popup closed")
    end
    CheckFiltered()
    EM2.Popups.Open("gf_raid")
    world.widgets:RunTimers()
    Check(GF._previewActive.raid and not handle._msufOutlineOnly and popup.previewSlider:IsMouseEnabled(),
        "filtered raid popup did not own its samples and size")
    popup.previewSlider:GetScript("OnValueChanged")(popup.previewSlider, 15)
    FlushGroupPreview()
    world.widgets:RunTimers()
    Check(GF._previewShownCounts.raid == 15, "filtered raid ignored sample size")
    EM2.Popups.CloseAll()
    world.widgets:RunTimers()
    CheckFiltered()
    EM2.Popups.Open("gf_raid")
    world.widgets:RunTimers()
    Check(GF._previewShownCounts.raid == 15, "filtered raid lost sample size on reopen")
    raid.groupFilter[2] = true
    RefreshRaid()
    Check(not first:IsShown() and GF.raidGroupHeaders[2]:IsShown() and not GF._previewActive.raid
        and not handle._msufOutlineOnly and not popup.previewSlider:IsMouseEnabled(),
        "showing only the second header did not transfer ownership to the raid")
    -- Visibility and child bounds each need one walk. Tier selection, pixel
    -- fallback and the raid slider must use this same layout snapshot.
    local visit, size = GF.ForEachHeader, GF.GetLayoutGroupCount
    local walks, counts = 0, 0
    GF.ForEachHeader = function(key, ...)
        if key == "raid" then walks = walks + 1 end
        return visit(key, ...)
    end
    GF.GetLayoutGroupCount = function(key, ...)
        if key == "raid" then counts = counts + 1 end
        return size(key, ...)
    end
    popup.Sync()
    GF.ForEachHeader, GF.GetLayoutGroupCount = visit, size
    Check(walks == 2, "one live popup update walked raid headers " .. walks .. " times")
    Check(counts == 1, "one live popup update resolved raid size " .. counts .. " times")
    EM2.Popups.CloseAll()
    world.widgets:RunTimers()
    Check(GF.raidGroupHeaders[2]:IsShown() and not handle._msufOutlineOnly and not GF._previewActive.raid,
        "closing the popup hid the restored live raid")
    raid.groupFilter[2] = false
    RefreshRaid()
    CheckFiltered()
    EM2.State.Exit()
end

-- A held player mover must not lose a real roster handoff. Exercise
-- both Escape during the press and a popup that stays open at release.
do
    local GF = core.GF
    local party, raid = GF.GetConf("party"), GF.GetConf("raid")
    party.enabled, party.smallRaidAsParty, party.showPartyInRaid = true, true, false
    party.showPlayer, party.targetsEnabled, party.targetsAttach, party.targetsIncludePlayer = true, true, true, false
    raid.petsEnabled, raid.petsMaxCount, raid.petsColumns = true, 40, 4
    raid.maxColumns = 8
    raid.enabled, raid.preserveRaidGroups, raid.groupFilter = true, false, nil
    inRaid, raidSize = true, 5
    GF.InvalidateLayoutRoster()
    GF.RefreshGeometry()
    assert(EM2.State.Enter("gf_raid"))
    world.widgets:RunTimers()
    EM2.Popups.Open("gf_raid")
    world.widgets:RunTimers()
    local player = assert(EM2.Movers.Get("player"))
    local popup, runtime
    for _, f in ipairs(world.widgets.frames) do
        if f.frameName == "MSUF_EM2_GFPopup_raid" then popup = f end
        local handler = f:GetScript("OnEvent")
        if handler and f:IsEventRegistered("GROUP_ROSTER_UPDATE")
            and debug.getinfo(handler, "S").source:find("MSUF_UF_Group_Runtime", 1, true) then runtime = f end
    end
    assert(runtime and popup, "missing roster observer or raid popup")
    local pets = assert(GF.GetAdditionalEditPreviewFrame("raid", "pets"))
    local petMover = assert(EM2.Movers.Get("external:msuf_group_extras:raid_pets"))
    local function CheckPets(count, context)
        local spec = GF.GetAdditionalPreviewSpec("raid", "pets", count)
        local scale = pets:GetEffectiveScale() / ui:GetEffectiveScale()
        Check(pets:IsVisible() and pets:GetHeight() == spec.totalHeight and pets:GetWidth() == spec.totalWidth,
            context .. " wrong raid pet layout for " .. count .. " members")
        Check(petMover:IsShown() and math.abs(petMover:GetHeight() - pets:GetHeight() * scale) <= 0.51
            and math.abs(petMover:GetWidth() - pets:GetWidth() * scale) <= 0.51,
            context .. " raid pet click height " .. petMover:GetHeight() .. " expected " .. pets:GetHeight() * scale)
    end
    local function CheckPartyTargets(context)
        local members = GF._previewFrames.party
        local bars, playerBar = 0, false
        for i = 1, #members do
            local bar = members[i]._msufAttachedTargetSample
            if bar and bar:IsVisible() then
                if i == 1 then playerBar = true else bars = bars + 1 end
            end
        end
        Check(#members == 5 and not playerBar and bars == 4,
            context .. " attached party targets " .. bars .. " for " .. #members .. " members")
    end
    popup.previewSlider:GetScript("OnValueChanged")(popup.previewSlider, 40)
    FlushGroupPreview()
    CheckPets(40, "slider")
    world.widgets:RunTimers()
    local function HoldPlayer()
        cursorX, cursorY = Physical(player)
        mouseDown = true
        player:GetScript("OnMouseDown")(player, "LeftButton")
        Check(EM2.Ticker.IsDragging() and popup:IsShown(), "player press did not keep raid popup open")
    end
    local function ChangeWhileHeld(n)
        world.widgets:AdvanceTime(1)
        HoldPlayer()
        raidSize = n
        runtime:GetScript("OnEvent")(runtime, "GROUP_ROSTER_UPDATE")
        world.widgets:RunTimers()
        Check(EM2.Ticker.IsDragging() and GF.GetLiveGroupKind() == (n == 5 and "party" or "raid")
            and GF.headers[n == 5 and "party" or "raid"]:IsShown(), "live header did not change during press")
    end
    local function Release()
        mouseDown = false
        player:GetScript("OnMouseUp")(player, "LeftButton")
        Check(not EM2.Ticker.IsDragging(), "player release did not finish")
    end
    -- Read the existing hit regions without calling the layout getter, which
    -- would itself update the container. A click can precede the next frame.
    local raidMover = assert(EM2.Movers.Get("gf_raid"))
    local container = assert(EM2.Registry.Get("gf_raid").peekFrame())
    local slider = popup.previewSlider
    local resize = slider:GetScript("OnValueChanged")
    local scheduler = core.Require("MSUF_Scheduler", "movement").frame
    local function NextPreviewFrame()
        local update = scheduler:GetScript("OnUpdate")
        if update then update(scheduler, 0.016) end
    end
    local function CheckRaidHit(count, phase)
        local scale = container:GetEffectiveScale() / ui:GetEffectiveScale()
        local w, h = container:GetWidth() * scale, container:GetHeight() * scale
        Check(GF._previewShownCounts.raid == count and raidMover:IsVisible() and raidMover:IsMouseEnabled()
            and math.abs(raidMover:GetWidth() - w) <= 0.51 and math.abs(raidMover:GetHeight() - h) <= 0.51,
            ("%s raid hit %gx%g expected %gx%g"):format(phase, raidMover:GetWidth(), raidMover:GetHeight(), w, h))
    end
    Check(GF.GetLiveGroupKind() == "party" and GF.headers.party:IsShown()
        and GF._previewActive.raid and not GF._previewActive.party, "small raid did not begin with raid samples")
    CheckRaidHit(40, "before resize")
    resize(slider, 10)
    Check(GF._previewShownCounts.raid == 40, "slider did not defer the member resize")
    popup:GetScript("OnKeyDown")(popup, "ESCAPE")
    Check(not raidMover:IsMouseEnabled() and petMover:IsVisible() and petMover:IsMouseEnabled(),
        "Escape left the member area active or the independent pets inactive")
    CheckPets(10, "immediately after Escape")
    NextPreviewFrame()
    CheckPets(10, "first frame after Escape")
    world.widgets:RunTimers()
    CheckPets(10, "idle after Escape")
    EM2.Popups.Open("gf_raid")
    world.widgets:RunTimers()
    CheckRaidHit(10, "reopen")
    local smallWidth, smallHeight = container:GetWidth(), container:GetHeight()
    world.widgets:AdvanceTime(1)
    resize(slider, 40)
    HoldPlayer()
    NextPreviewFrame()
    Check(EM2.Ticker.IsDragging() and GF._previewShownCounts.raid == 40
        and (container:GetWidth() ~= smallWidth or container:GetHeight() ~= smallHeight),
        "pending size did not change the raid geometry during the press")
    Release()
    CheckRaidHit(40, "immediately after release")
    CheckPets(40, "immediately after release")
    NextPreviewFrame()
    CheckRaidHit(40, "first frame after release")
    world.widgets:RunTimers()
    CheckRaidHit(40, "idle after release")
    ChangeWhileHeld(6)
    popup:GetScript("OnKeyDown")(popup, "ESCAPE")
    Check(not popup:IsShown() and not GF._previewActive.raid and GF.headers.raid:IsShown(),
        "Escape retained samples after the live raid took over during a press")
    Release()
    Check(GF._previewActive.party and not GF._previewActive.raid and GF.headers.raid:IsShown(),
        "release lost the party-to-raid handoff after Escape")
    CheckPartyTargets("Escape to six")
    CheckPets(6, "Escape to six")
    world.widgets:RunTimers()
    EM2.Popups.Open("gf_raid")
    world.widgets:RunTimers()
    ChangeWhileHeld(5)
    Release()
    Check(popup:IsShown() and popup.previewSlider:IsMouseEnabled() and GF._previewActive.raid
        and not GF._previewActive.party, "release did not restore raid samples and slider for five members")
    CheckPets(40, "open to five")
    ChangeWhileHeld(6)
    Release()
    Check(popup:IsShown() and not popup.previewSlider:IsMouseEnabled() and not GF._previewActive.raid
        and GF._previewActive.party, "release did not retire raid samples for six members")
    CheckPartyTargets("open to six")
    CheckPets(6, "open to six")
    world.widgets:RunTimers()
    Check(GF._previewActive.party and not GF._previewActive.raid, "idle settlement reversed the roster handoff")
    ChangeWhileHeld(9)
    Release()
    CheckPets(9, "live to nine")
    ChangeWhileHeld(5)
    popup:GetScript("OnKeyDown")(popup, "ESCAPE")
    Release()
    Check(not popup:IsShown() and not GF._previewActive.party and not GF._previewActive.raid
        and GF.headers.party:IsShown(), "Escape on the return to five retained member samples")
    CheckPets(40, "Escape to five")
    -- After a small raid grows, the same click surface stays active. Escape
    -- cancels only this press, even when the real header replaces the samples.
    -- As with aura selection, use a modifier to address the pressed frame
    -- directly when the test layout puts several movers under the pointer.
    local modifier, control = env.IsModifierKeyDown, env.IsControlKeyDown
    env.IsModifierKeyDown = function() return true end
    env.IsControlKeyDown = env.IsModifierKeyDown
    local function RaidPress(frame, label)
        world.widgets:AdvanceTime(1)
        cursorX, cursorY = Physical(frame)
        Check(frame:IsVisible() and frame:IsMouseEnabled() and cursorX ~= math.huge and cursorY ~= math.huge,
            label .. " had no clickable surface")
        mouseDown = true
        frame:GetScript("OnMouseDown")(frame, "LeftButton")
        Check(EM2.Ticker.IsDragging(), label .. " did not start a raid press")
    end
    local function RaidRelease(frame)
        mouseDown = false
        frame:GetScript("OnMouseUp")(frame, "LeftButton")
        if frame == raidMover then frame:GetScript("OnClick")(frame, "LeftButton") end
    end
    local function DismissRaid(frame, label, join)
        RaidPress(frame, label)
        if join then
            raidSize = 6
            runtime:GetScript("OnEvent")(runtime, "GROUP_ROSTER_UPDATE")
            world.widgets:RunTimers()
        end
        Check(popup:IsShown() and EM2.Ticker.IsDragging() and GF.headers.raid:IsShown(),
            label .. " missing live raid or popup before Escape")
        popup:GetScript("OnKeyDown")(popup, "ESCAPE")
        Check(not popup:IsShown(), label .. " Escape did not dismiss popup")
        RaidRelease(frame)
        Check(not popup:IsShown() and not EM2.Ticker.IsDragging() and not GF._previewActive.raid
            and GF.headers.raid:IsShown() and raidMover:IsMouseEnabled(),
            label .. " release reopened dismissed popup or lost live raid")
        world.widgets:RunTimers()
        Check(not popup:IsShown(), label .. " popup open after idle")
        if popup:IsShown() then EM2.Popups.CloseAll() end
        RaidPress(frame, label)
        RaidRelease(frame)
        Check(popup:IsShown() and not GF._previewActive.raid, label .. " next deliberate click did not open popup")
    end
    EM2.Popups.Open("gf_raid")
    world.widgets:RunTimers()
    for _, frame in ipairs({ container, raidMover }) do
        local label = frame == container and "raid container" or "raid mover"
        Check(popup:IsShown() and GF._previewActive.raid and GF.headers.party:IsShown(),
            label .. " missing five-member starting state")
        DismissRaid(frame, label .. " five to six", true)
        DismissRaid(frame, label .. " live", false)
        ChangeWhileHeld(5)
        Release()
        world.widgets:RunTimers()
    end
    env.IsModifierKeyDown, env.IsControlKeyDown = modifier, control
    EM2.State.Exit()
end

assert(#failures==0,"unitframe_editmode_movement_smoke failed:\n"..table.concat(failures,"\n"))
print("unitframe_editmode_movement_smoke: PASS ("..checks.." checks)")
