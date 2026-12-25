local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = assert(loadfile(root..'/tools/tests/menu_core_world.lua'))()
local Open = assert(loadfile(root..'/tools/tests/menu_l4_world.lua'))()
local mw = Open(root,flavor,{page='home',clientScriptBindings=true,tocMetadata=true,
    beforeCore=function(world) MW.InstallNativeUnitInputs(world) end})
local M, env = mw.M, mw.world.env
for _, key in ipairs({ "focusCastbarOverrideEnabled", "focusCastbarOverrideColor" }) do
    assert(mw.core.ProfileFields.GeneralOwner(key) == "castbarColors", "focus color must belong to castbar color exports: " .. key)
    assert(mw.core.ProfileFields.GeneralSyncOwner(key) == "castbars", "focus color lost castbar sync ownership")
end
local factory = assert(mw.core.ProfileFields.CopySnapshot(M.EnsureDB()))
mw.core.MSUF_CreateFactoryDefaultProfile = function() return assert(mw.core.ProfileFields.CopySnapshot(factory)) end
mw.core.PublicGlobals.MSUF_CreateFactoryDefaultProfile = mw.core.MSUF_CreateFactoryDefaultProfile
local function Settle()
    for i=1,30 do
        if #mw.world.widgets.timers==0 then break end
        mw:RunTimers(1000)
    end
    M.Theme.StopAllMenuAnimations()
end
local function Control(suffix)
    suffix=suffix:gsub('_','.')
    for _,w in ipairs(M.cache.opt_colors.searchWidgets) do
        local r=w._msuf2RuntimeControlRecord
        if r and r.controlId:sub(-#suffix)==suffix then return w end
    end
    for _,w in ipairs(M.cache.opt_colors.searchWidgets) do
        local r=w._msuf2RuntimeControlRecord
        if r and r.controlId:find('cast') then print('SEEN',r.controlId) end
    end
    error('missing control '..suffix..'\n'..table.concat(mw.world.reported,'\n'))
end
assert(mw:Select('opt_colors')~=false)
Settle()
M.ColorsSetPainterCategory('cast');Settle()
local enable=Control('castbar.focus_override.enabled')
local swatch=Control('castbar.focus_override.custom_color')
local reset=Control('castbar.reset')
local function General() return env.MSUF_DB.general end
assert(General().focusCastbarOverrideEnabled~=true,'new default unexpectedly enabled')
assert(swatch._msuf2DesiredEnabled==false and not swatch:IsEnabled(),'swatch enabled for absent toggle')
MW.FireScript(enable,'OnClick','LeftButton');Settle()
assert(General().focusCastbarOverrideEnabled==true,'menu toggle failed')
assert(swatch._msuf2DesiredEnabled==true and swatch:IsEnabled(),'swatch stays disabled after toggle')
assert(M.Undo());Settle()
assert(General().focusCastbarOverrideEnabled~=true,'toggle Undo failed')
assert(not swatch:IsEnabled(),'Undo failed to disable swatch')
assert(M.Redo());Settle()
assert(General().focusCastbarOverrideEnabled==true,'toggle Redo failed')
assert(swatch:IsEnabled(),'Redo failed to enable swatch')
swatch._msuf2OnColorChanged(.17,.29,.43);Settle()
local c=General().focusCastbarOverrideColor
assert(c and c[1]==.17 and c[2]==.29 and c[3]==.43,'swatch failed')
assert(M.Undo());Settle()
assert(General().focusCastbarOverrideColor==nil,'swatch Undo did not restore absent state')
assert(M.Redo());Settle()
assert(General().focusCastbarOverrideColor[1]==.17,'swatch Redo failed')
-- The latency zone has no reset of its own in the color API; the castbar repaint of the reset already reads its default.
Control('general.castbar.latency')._msuf2OnColorChanged(.16,.27,.39,.61);Settle()
assert(M.Undo());Settle()
assert(General().castbarLatencyR==nil,'latency swatch Undo failed')
assert(M.Redo());Settle()
assert(General().castbarLatencyR==.16 and General().castbarLatencyA==.61,'latency swatch failed')
local repaint,latencySeen=mw.core._colorsAPI.ResetCastbarTextColorToGlobal,'no repaint'
mw.core._colorsAPI.ResetCastbarTextColorToGlobal=function(...) latencySeen=General().castbarLatencyR return repaint(...) end
MW.FireScript(reset,'OnClick','LeftButton');Settle()
mw.core._colorsAPI.ResetCastbarTextColorToGlobal=repaint
assert(General().focusCastbarOverrideEnabled==false and General().focusCastbarOverrideColor==nil,'cast reset failed')
assert(latencySeen==nil,'cast reset repainted with the old latency color')
for _,channel in ipairs({'R','G','B','A'}) do assert(General()['castbarLatency'..channel]==nil,'cast reset kept latency '..channel) end
assert(M.Undo());Settle()
assert(General().castbarLatencyR==.16 and General().castbarLatencyA==.61,'reset Undo lost the latency color')
assert(General().focusCastbarOverrideEnabled==true and General().focusCastbarOverrideColor[2]==.29,'reset Undo failed')
assert(M.Redo());Settle()
assert(General().focusCastbarOverrideEnabled==false and General().focusCastbarOverrideColor==nil,'reset Redo failed')
assert(General().castbarLatencyR==nil and General().castbarLatencyA==nil,'reset Redo kept the latency color')
-- A new profile ships the player's castbar in the class color: the reset has to bring that back, not switch it off.
local mode,custom=Control('castbar.player_override.mode'),Control('castbar.player_override.custom_color')
local function BarColor()
    local frame=mw.core.Castbars.Frames.player
    mw.core.Castbars.Player.PlayerCastbar_UpdateColorForInterruptible(frame)
    return table.concat({frame.statusBar:GetStatusBarColor()},' ',1,3)
end
local class=env.RAID_CLASS_COLORS[select(2,env.UnitClass('player'))]
local classColor=table.concat({class.r,class.g,class.b},' ')
assert(BarColor()==classColor,'cast reset took the class color off the player castbar: '..BarColor())
mode._msuf2OnValueChanged('CUSTOM');Settle()
local shown=table.concat({custom._msuf2CommandAction.get()},' ',1,3)
assert(BarColor()==shown,'after the cast reset the Custom color swatch shows '..shown..' but the player castbar '..BarColor())
custom._msuf2OnColorChanged(.31,.42,.53);Settle()
assert(BarColor()=='0.31 0.42 0.53','the player castbar does not take its custom color: '..BarColor())
local castBackground = assert(M.ResolveContextColorReferences('cast.background')[1])
local castBorder = assert(M.ResolveContextColorReferences('cast.border')[1])
castBackground.setRGB(.13,.24,.35);Settle()
castBorder.setRGB(.27,.38,.49);Settle()
MW.FireScript(reset,'OnClick','LeftButton');Settle()
assert(BarColor()==classColor,'cast reset does not give the player castbar its class color back: '..BarColor())
for _,part in ipairs({'Enabled','Mode','R','G','B'}) do
    local key='playerCastbarOverride'..part
    assert(General()[key]==factory.general[key],'cast reset left '..key..' at '..tostring(General()[key]))
end
assert(M.Undo());Settle()
local br,bg,bb = castBackground.getRGB()
local rr,rg,rb = castBorder.getRGB()
assert(br==.13 and bg==.24 and bb==.35 and rr==.27 and rg==.38 and rb==.49,
    ('one Undo after Reset castbar colors did not restore both prior picks: bg=%s,%s,%s border=%s,%s,%s'):format(
        tostring(br), tostring(bg), tostring(bb), tostring(rr), tostring(rg), tostring(rb)))
assert(M.Redo());Settle()
br,bg,bb = castBackground.getRGB()
rr,rg,rb = castBorder.getRGB()
assert(br==.1 and bg==.1 and bb==.1 and rr==0 and rg==0 and rb==0,
    'Redo after the castbar reset did not restore API default colors')
local context=assert(M.ResolveContextColorReferences('cast.focus_override')[1])
local saved=context.captureState()
context.setRGB(.21,.32,.43);Settle()
assert(General().focusCastbarOverrideColor[1]==.21,'context swatch failed')
context.restoreState(saved);Settle()
assert(General().focusCastbarOverrideColor==nil,'context Cancel failed to remove originally absent table')
MW.FireScript(enable,'OnClick','LeftButton');Settle()
swatch._msuf2OnColorChanged(.17,.29,.43);Settle()
local r,green,b=mw.world.core.Castbars.Utils.ResolveCastbarColors('focus')
assert(r==.17 and green==.29 and b==.43,'menu apply did not invalidate the runtime color snapshot')
assert(M.ResetPageToDefaults('opt_colors'));Settle()
assert(General().focusCastbarOverrideEnabled~=true and General().focusCastbarOverrideColor==nil,'Colors page reset missed focus fields')
assert(M.Undo());Settle()
assert(General().focusCastbarOverrideEnabled==true and General().focusCastbarOverrideColor[1]==.17,'page reset Undo lost focus state')
-- The Colors page reset takes colors only: bar textures and opacity of the group frames belong to their own pages.
local GROUPS={'gf_party','gf_raid','gf_mythicraid'}
local LOOK={barTextureOverride=true,barTexture='Blizzard',barBackgroundTexture='Blizzard',barBgTexture='Blizzard',hpBarAlpha=.35,hpBgAlpha=.25,
    alphaExcludeTextPortrait=true,alphaExcludePredictionBars=true}
local function Group(key) return M.EnsureDB()[key] end
for _,key in ipairs(GROUPS) do
    for field,value in pairs(LOOK) do
        assert(factory[key][field]~=value,'the factory look is the test look: '..field)
        Group(key)[field]=value
    end
    Group(key).healthGradientLowR=.44
end
local GF=mw.core.GF
GF.InvalidateConfCache()
local texture=GF.ResolveBarTexture('party',Group('gf_party'))
assert(M.ResetPageToDefaults('opt_colors'));Settle()
for _,key in ipairs(GROUPS) do
    for field,value in pairs(LOOK) do
        assert(Group(key)[field]==value,'Colors page reset took '..key..'.'..field..': '..tostring(Group(key)[field]))
    end
    assert(Group(key).healthGradientLowR==factory[key].healthGradientLowR,'Colors page reset missed a color of '..key)
end
assert(GF.ResolveBarTexture('party',Group('gf_party'))==texture,'Colors page reset changed the party bar texture')
-- The global swatch and Reset cover every unit, including Arena. Undo restores per-unit edits.
local UNITS={'general','player','target','focus','targettarget','focustarget','pet','pettarget','boss','arena'}
local parts=M.AdvancedColorsParts
local function Unit(key) return M.EnsureDB()[key] end
local function CheckArena(action,red,green)
    for _,slot in ipairs(parts.TEXTURE_LAYER_SLOTS) do
        local arena=Unit('arena')
        assert(arena[slot[2]..'ColorR']==red and arena[slot[2]..'Gradient2G']==green,
            action..' missed Arena colors on '..slot[2])
    end
end
Unit('player').texLayerEnabled,Unit('player').texLayerColorMode,Unit('player').texLayerOffsetX=true,'CUSTOM',7
for _,slot in ipairs(parts.TEXTURE_LAYER_SLOTS) do
    local rows=parts.TextureLayerColorRows(slot)
    rows[1].set(.125,.25,.5) rows[2].set(.875,.75,.625)
end
Settle()
CheckArena('Colors page edits',.125,.75)
Unit('arena').texLayer3OffsetX=19
for _,slot in ipairs(parts.TEXTURE_LAYER_SLOTS) do
    Unit('arena')[slot[2]..'ColorR'],Unit('arena')[slot[2]..'Gradient2G']=.373,.563
end
local function Painted() return mw.core.UF.frames.player._msufTexLayers[1]._msufTexLayerSolidColor.r end
assert(Painted()==.125,'the picked texture layer color is not drawn: '..tostring(Painted()))
M.SyncExternalHistoryState()
assert(M.ResetPageToDefaults('opt_colors'));Settle()
for _,unit in ipairs(UNITS) do
    for _,slot in ipairs(parts.TEXTURE_LAYER_SLOTS) do
        for _,part in ipairs({'ColorR','ColorG','ColorB','Gradient2R','Gradient2G','Gradient2B'}) do
            local field=slot[2]..part
            assert(Unit(unit)[field]==factory[unit][field],'Colors page reset left '..unit..'.'..field..' at '..tostring(Unit(unit)[field]))
        end
    end
end
assert(Unit('arena').texLayer3OffsetX==19,'Colors page reset took the Arena layer offset')
assert(Painted()==factory.player.texLayerColorR,'the frame still draws the old texture layer color: '..tostring(Painted()))
assert(Unit('player').texLayerEnabled==true and Unit('player').texLayerOffsetX==7,'Colors page reset took more than the layer color')
assert(M.Undo());Settle()
CheckArena('Colors page reset Undo',.373,.563)
assert(Unit('pet').texLayer3Gradient2G==.75 and Painted()==.125,'page reset Undo lost the texture layer color: '..tostring(Painted()))
-- Reset both gradient swatches and their per-frame ownership in the same step, including the second raid size.
do
    M.ColorsSetPainterCategory('unit')
    M.ColorsEnsureCategoryBuilt('colors_bar_gradients')
    Settle()
    local selector=Control('bar_gradient.scope.selector')._msuf2ControlSchema
    for _,scope in ipairs({'target','gf_party','gf_raid'}) do
        selector.set(scope)
        Settle()
        Control('bar_gradient.health.color')._msuf2OnColorChanged(.9,.1,.2)
        Control('bar_gradient.power.color')._msuf2OnColorChanged(.1,.9,.2)
        Settle()
    end
    selector.set('shared')
    Settle()
    local function Gradients(reset)
        for _,scope in ipairs({'target','gf_party','gf_raid','gf_mythicraid'}) do
            local entry=Unit(scope)
            for prefix,rgb in pairs({healthBarGradientColor={.9,.1,.2},powerBarGradientColor={.1,.9,.2}}) do
                for i,channel in ipairs({'R','G','B'}) do
                    local key=prefix..channel
                    local own=entry.barStyle and entry.barStyle[key]
                    if reset then
                        assert(entry[key]==factory[scope][key] and own==nil,'Colors page reset left '..scope..'.'..key)
                    else
                        assert(entry[key]==rgb[i] and own==true,'missing scoped gradient '..scope..'.'..key)
                    end
                end
            end
        end
    end
    Gradients(false)
    assert(M.ResetPageToDefaults('opt_colors'))
    Settle()
    Gradients(true)
    assert(M.Undo())
    Settle()
    Gradients(false)
end
-- Status Text Colors store one color per frame and indicator. The picks below reach every frame and every indicator.
Unit('player').showLevelIndicator,Unit('player').levelIndicatorDifficultyColor=true,false
mw.core.UF.Config.Refresh()
assert(mw.core.UF.Apply('player'))
local function LevelRed() return mw.core.UF.frames.player.levelText.textColor[1] end
local fontRed,status,picks=LevelRed(),M._statusTextColor,{}
M.SyncExternalHistoryState()
M.ColorsSetPainterCategory('unit');Settle()
M.ColorsEnsureCategoryBuilt('colors_status_text');Settle()
do
    local player = Unit('player')
    player.showLevelIndicator, player.levelIndicatorDifficultyColor = true, true
    player.levelIndicatorColorR, player.levelIndicatorColorG, player.levelIndicatorColorB = .9, .1, .2
    mw.core.UF.Config.Refresh()
    assert(mw.core.UF.Apply('player'))
    Control('status_text.color.unit')._msuf2OnValueChanged('player');Settle()
    Control('status_text.color.indicator')._msuf2OnValueChanged('levelIndicator');Settle()
    MW.FireScript(Control('status_text.color.reset'),'OnClick','LeftButton');Settle()
    assert(player.levelIndicatorDifficultyColor == false and player.levelIndicatorColorR == nil,
        'Follow font color re-enabled difficulty colors for the level indicator')
    assert(LevelRed() == mw.core.UF.frames.player.MSUFSpec.textColor.r,
        'Follow font color left the level text painted with a difficulty band')
end
if mw.core.Client.SupportsThreatText then
    local target = Unit('target')
    target.showThreatIndicator, target.threatIndicatorColorCurve = true, nil
    target.threatIndicatorColorR, target.threatIndicatorColorG, target.threatIndicatorColorB = .9, .1, .2
    Control('status_text.color.unit')._msuf2OnValueChanged('target');Settle()
    Control('status_text.color.indicator')._msuf2OnValueChanged('threatIndicator');Settle()
    MW.FireScript(Control('status_text.color.reset'),'OnClick','LeftButton');Settle()
    mw.core.UF.Config.Refresh()
    local threat = mw.core.UF.Config.GetSpec('target').status.threat
    assert(threat.colorR == nil and threat.colorCurve ~= true, 'Follow font color switched the threat colors on')
end
for i=1,math.max(#status.units,#status.indicators) do
    local pick={unit=status.units[(i-1)%#status.units+1].value,prefix=status.indicators[(i-1)%#status.indicators+1].value,red=i/20}
    Control('status_text.color.unit')._msuf2OnValueChanged(pick.unit);Settle()
    Control('status_text.color.indicator')._msuf2OnValueChanged(pick.prefix);Settle()
    Control('status_text.color.value')._msuf2OnColorChanged(pick.red,.25,.5);Settle()
    picks[i]=pick
end
local function CheckPicks(action)
    for _,pick in ipairs(picks) do
        assert(Unit(pick.unit)[pick.prefix..'ColorR']==pick.red,action..' lost the '..pick.prefix..' color of '..pick.unit)
    end
    assert(LevelRed()==picks[1].red,action..': the player frame does not draw the picked level color but '..tostring(LevelRed()))
end
CheckPicks('Status Text Colors picks')
assert(M.ResetPageToDefaults('opt_colors'));Settle()
for _,pick in ipairs(picks) do
    for _,channel in ipairs({'R','G','B'}) do
        local field=pick.prefix..'Color'..channel
        assert(Unit(pick.unit)[field]==factory[pick.unit][field],
            'Colors page reset left '..pick.unit..'.'..field..' at '..tostring(Unit(pick.unit)[field]))
    end
end
assert(LevelRed()==fontRed,'the player frame still draws the old level color after the Colors page reset: '..tostring(LevelRed()))
assert(Unit('player').showLevelIndicator==true and Unit('player').levelIndicatorDifficultyColor==false,
    'Colors page reset took more than the level color')
assert(M.Undo());Settle()
CheckPicks('Colors page reset Undo')
-- Reset Colors resets each resource mark's color to a fresh default copy while keeping its threshold fields.
local bars=M.EnsureDB().bars
local rx=M.ResourceExtrasPage
rx.AddMark(function() return bars end)
bars.resourceMarks[1].value,bars.resourceMarks[1].color=42,{.33,.22,.11}
rx.AddMark(function() return bars end)
bars.resourceMarks[2].value,bars.resourceMarks[2].color=75,{.11,.44,.77}
M.SyncExternalHistoryState()
assert(M.ResetPageToDefaults('opt_colors'));Settle()
local def=M.ControlSchema.MarkDefaults.color
assert(bars.resourceMarks[1].value==42 and bars.resourceMarks[2].value==75,'Colors page reset lost resource mark thresholds')
for i=1,2 do
    local c=bars.resourceMarks[i].color
    assert(c[1]==def[1] and c[2]==def[2] and c[3]==def[3],'Colors page reset left resource mark '..i..' color at '..tostring(c[1]))
end
assert(bars.resourceMarks[1].color~=bars.resourceMarks[2].color,'Colors page reset shared one table between resource marks')
assert(M.Undo());Settle()
assert(bars.resourceMarks[1].color[1]==.33 and bars.resourceMarks[2].color[2]==.44,'page reset Undo lost resource mark colors')
bars.resourceMarks=nil
do
    local gameplay = M.EnsureDB().gameplay
    gameplay.enableCombatCrosshair = true
    gameplay.enableCombatCrosshairMeleeRangeColor = true
    gameplay.meleeSpellPerClass = true
    gameplay.meleeSpellID = 35395
    M.SyncExternalHistoryState()
    assert(M.ResetPageToDefaults('opt_colors'));Settle()
    assert(gameplay.enableCombatCrosshairMeleeRangeColor == true,
        'Colors page reset disabled Gameplay crosshair melee-range coloring')
end
-- The Target preview also builds the threat curve. Undo on Resources must work without that preview.
if mw.core.Client.SupportsThreatText then
    local live = MW.Open(root, flavor, { keepFlush = true, clientScriptBindings = true, tocMetadata = true, beforeCore = function(world)
        MW.InstallNativeUnitInputs(world)
        world.env.UnitDetailedThreatSituation = function() return false, 1, 100, 100, 1 end
        world.env.UnitExists = function() return true end
    end })
    local menu, uf = live.M, live.core.UF
    live.core.MSUF_CreateFactoryDefaultProfile = function() return live.core.ProfileFields.CopySnapshot(factory) end
    if not uf.frames.target then assert(uf.Factory.SpawnAll()) end
    local target = assert(uf.frames.target)
    local function Paint(red, action)
        live:RunTimers(20000)
        uf.elements.ThreatIndicator.Update(target, "UNIT_THREAT_LIST_UPDATE")
        live:RunTimers(20000)
        local text = assert(target.threatIndicatorText)
        assert(text:IsShown() and text.textColor[1] == red, action .. " left the wrong threat color")
    end
    assert(live:Select("opt_colors") ~= false)
    menu.ColorsSetPainterCategory("unit")
    menu.ColorsEnsureCategoryBuilt("colors_status_text")
    Paint(1, "default")
    local id = menu.ControlMeta("opt_colors", "advanced", "threat.curve.high").controlId
    menu.RuntimeControlCatalog.Get(id).widget._msuf2OnColorChanged(0, 0, 1)
    Paint(0, "pick")
    menu.ColorsSetPainterCategory("resources")
    live:RunTimers(20000)
    assert(menu.Undo())
    Paint(1, "Undo on Resources")
    assert(menu.Redo())
    Paint(0, "Redo on Resources")
    assert(menu.ResetPageToDefaults("opt_colors"))
    Paint(1, "Reset on Resources")
    for _, message in ipairs(live.world.reported) do
        assert(message == "MSUF Auras3: Blizzard_AuraContainer is not loaded: MISSING", message)
    end
    print("PASS threat color on Resources " .. flavor)
end
for _,message in ipairs(mw.world.reported) do
    assert(message=='MSUF Auras3: Blizzard_AuraContainer is not loaded: MISSING',message)
    print('Fixture limitation: native Blizzard_AuraContainer is not installed in MenuWorld')
end
print('PASS focus color menu: toggle/swatch/reset Undo+Redo and absent-state restoration')
