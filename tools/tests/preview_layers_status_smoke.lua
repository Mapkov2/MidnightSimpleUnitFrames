-- Standalone layer clicks and smart editor gestures on the real status samples.
local root, flavor, mode = assert(arg[1]):gsub('\\','/'), arg[2] or 'Mainline', arg[3] or 'unit_layers'
local MenuWorld = assert(loadfile(root .. '/tools/tests/menu_core_world.lua'))()
local Secrets = dofile(root .. '/tools/tests/classpower_secrets.lua')
local mw = MenuWorld.Open(root, flavor, { page = 'uf_player', clientScriptBindings = true,
    nativeButtonLifecycle = true, tocMetadata = true, beforeCore = function(world)
        MenuWorld.InstallNativeUnitInputs(world)
        world.env.issecretvalue = Secrets.IsSecret
        local methods = world.widgets.Methods
        methods.GetLeft = function(r) return r.left or 0 end
        methods.GetBottom = function(r) return r.bottom or 0 end
        methods.GetRect = function(r) return r:GetLeft(), r:GetBottom(), math.max(1, r:GetWidth()), math.max(1, r:GetHeight()) end
        world.env.IsShiftKeyDown = function() return false end
        world.env.IsControlKeyDown = function() return false end
        world.env.GetCurrentKeyBoardFocus = function() return nil end
        if arg[4] then
            local load = world.LoadFile
            function world:LoadFile(path, addon, ns)
                if path:match('/MSUF_Menu2_Preview_Dock%.lua$') then path = arg[4] end
                return load(self, path, addon, ns)
            end
        end
    end })
local M, U = mw.M, mw.core.UFPreview
local failures, checks = {}, 0
local function check(condition, label)
    checks = checks + 1
    if not condition then failures[#failures + 1] = label; print('FAIL ' .. label) end
end
-- The cases write saved settings directly, so each settle announces a write to the preview (a menu control does it through the history).
local function settle() mw.core.ApplyService.NoteWrite(); mw:RunTimers(20000); M.Theme.StopAllMenuAnimations() end
local function gray(color) return color and color[1] == color[2] and color[2] == color[3] end
local function exerciseDisabledPaint()
    local H, T = M.PreviewHelpers, M.Theme
    local parent = mw.env.CreateFrame('Frame', nil, mw.env.UIParent)
    local owner = { layerAvailable = { clock = false }, layerVisibility = { clock = true } }
    local opened = 0
    local opts = H.LayerChipButtonOpts(M.Tr, T.colors, H.PreviewChromePalette(T), {
        IsOn = function() return owner.layerVisibility.clock end,
        OnEnter = function() end,
        OnClick = function()
            if not owner.layerAvailable.clock then opened = opened + 1 end
        end,
    })
    local button = H.CreateLayerButton(parent, owner, { key = 'clock', label = 'Clock', color = { .2, .6, 1 } }, 1, 95, opts)
    owner.layerButtons = { button }
    local function checkGray(label)
        check(gray(button.bg.vertexColor) and gray(button.bar.vertexColor) and gray(button.fs.textColor), label)
    end
    checkGray('disabled preview layer removes all accent colors even with a visible sample')
    button:GetScript('OnEnter')(button)
    H.RefreshSelectedLayerButtons(owner, { _previewLayerKey = 'clock' })
    checkGray('hover on a disabled layer does not restore the accent')
    button:Click('LeftButton')
    check(opened == 1, 'disabled preview layer keeps its settings action')
    owner.layerAvailable.clock, owner.layerVisibility.clock = true, false
    button:Refresh(); settle()
    checkGray('a preview-only hidden layer remains gray while hovered')
    owner.layerVisibility.clock = true
    button:Refresh(); settle()
    check(not gray(button.bar.vertexColor), 'enabled preview layer restores its accent')
    local action = T.Button(parent, 'Open settings', 120, 24)
    action:SetActive(true)
    action:SetEnabled(false)
    check(gray(action._msuf2Label.textColor), 'disabled action uses the neutral label color')
    local switch = M.Widgets.SwitchAt(parent, 'Enable', 16, -40, 100)
    switch:SetChecked(true)
    M.Widgets.SetControlEnabled(switch, false)
    check(switch:GetChecked() and gray(switch._msuf2SwitchFill.vertexColor) and gray(switch._msuf2SwitchEdge.vertexColor),
        'a disabled checked switch keeps its value and loses the accent')
    check(M.OnOffBadge(false).kind == 'disabled' and M.OnOffBadge(true).kind == 'ok', 'off status uses the disabled badge style')
end
local function shown(region)
    if not region or region:IsShown() ~= true then return false end
    if region.GetAlpha and region:GetAlpha() <= 0 then return false end
    if region.GetObjectType and region:GetObjectType() == 'FontString' then
        local text = region:GetText()
        if text == nil or text == '' then return false end
    end
    return true
end
local function unitSetup()
    local db = M.EnsureDB()
    for _, key in ipairs({ 'showName', 'showRaidMarker', 'showLeaderIcon', 'showLevelIndicator',
        'showCombatStateIndicator', 'showRestingIndicator', 'showIncomingResIndicator' }) do db.player[key] = true end
    db.player.portraitMode, db.player.texLayerEnabled = 'LEFT', true
    db.bars.showClassPower = true
    U.active:RequestRefresh('SETTINGS'); settle()
    return U.active, db.player
end
local function checkTargetAuraPadding()
    local model = mw.core.MSUF_Auras3.MenuModel
    local db = M.EnsureDB()
    db.target.hlOverride = false
    model.SetUnitEnabled('target', true)
    for _, kind in ipairs({ 'buff', 'debuff' }) do
        model.SetGroupShown('target', kind, true)
        model.WriteNumber('target', kind .. 'GroupOffsetX', -4, -4096, 4096)
        model.WriteNumber('target', kind .. 'GroupOffsetY', 29, -4096, 4096)
        model.WriteValue('target', kind .. 'Anchor', kind == 'buff' and 'TOPLEFT' or 'TOPRIGHT')
    end
    assert(mw:Select('uf_target') ~= false)
    settle()
    local box = assert(U.active)
    box._manualZoom = 4
    box.layerVisibility.buff, box.layerVisibility.debuff = true, true
    for _, case in ipairs({ {0, 0}, {2, 0}, {0, 3}, {2, 3} }) do
        local thickness, padding = case[1], case[2]
        db.bars.showBarBorder, db.bars.barOutlineThickness = true, thickness
        model.WriteNumber('target', 'buffStylePadding', padding, 0, 16)
        model.WriteNumber('target', 'debuffStylePadding', padding, 0, 16)
        mw.core.UF.Config.RefreshUnit('target')
        U.Refresh(box, 'SETTINGS')
        local body = box.mock._body
        local outline = body.MSUFSpec.border
        local label = ' at outline ' .. thickness .. ', padding ' .. padding
        check((outline.enabled == true) == (thickness > 0) and (thickness == 0 or outline.thickness == thickness),
            'preview uses the requested outline' .. label)
        local seen = {}
        for _, icon in ipairs(body._msufGFFrameAuraPreviews or {}) do
            local kind = icon._sceneAuraKind
            local host = body._msufGFFrameAuraPreviewHosts and body._msufGFFrameAuraPreviewHosts[kind]
            if shown(icon) and host == icon._sceneAuraLayoutHost and icon._sceneAuraIndex == 1 then
                local lane = icon._sceneAuraLane
                local padX, padY = mw.core.MSUF_Auras3.PaddingInset(lane.initialAnchor, padding)
                local _, relative, _, x, y = icon:GetPoint(1)
                local _, owner, _, anchorX, anchorY = host:GetPoint(1)
                local reflow = icon._msufPreviewAuraReflow
                check(lane.padding == padding and relative == host and x == padX and y == padY,
                    kind .. ' preview applies padding once' .. label)
                check(reflow and reflow.x == padX and reflow.y == padY,
                    kind .. ' reflow uses the same inset' .. label)
                check(owner == body and anchorX == -4 and anchorY == 29,
                    kind .. ' preview retains profile offsets' .. label)
                seen[kind] = true
            end
        end
        check(seen.buff and seen.debuff, 'target buff and debuff samples exist' .. label)
    end
end
local function groupSetup()
    assert(mw:Select('gf_layout') ~= false); settle()
    M.gfScope = 'party'; mw.core.GF.EnsureDB()
    local conf = mw.core.GF.GetConf('party')
    conf.enabled, conf.portraitMode, conf.portraitRender = true, 'LEFT', 'CLASS'
    for _, key in ipairs({ 'showName', 'showHPText', 'showPowerText', 'showPower', 'roleIcon', 'leaderIcon',
        'raidMarker', 'readyCheckIcon', 'summonIcon' }) do conf[key] = true end
    -- Without a name format the dots of a cut name are a region of their own.
    conf.fontOverride, conf.nameFormat, conf.nameShortenEnabled, conf.nameMaxChars, conf.nameNoEllipsis = true, nil, true, 6, false
    mw.core.GF.InvalidateCompiledSpecs('party')
    local box = M.GroupPreview.CreateNative(mw.env.UIParent, { width = 760, key = 'gf_layout' })
    box:Show(); box._stage:SetSize(600,220); box:Refresh('SETTINGS'); settle()
    return box, conf
end
local function unitRegions(box, key)
    local body, result = box.mock._body, {}
    local fields = {
        nameText = { 'nameText', 'totInlineSep', 'totInlineText' },
        hpText = { 'hpTextLeft', 'hpTextCenter', 'hpText' },
        powerText = { 'powerTextLeft', 'powerTextCenter', 'powerText' },
        power = { 'targetPowerBar', 'powerBarBG' }, portrait = { 'MSUFPortraitHolder' },
        dispelOverlay = { '_msufSceneDispelOverlay' }, dispelSymbol = { '_msufSceneDispelSymbol' },
    }
    for _, field in ipairs(fields[key] or {}) do if body[field] then result[#result + 1] = body[field] end end
    if key == 'status' then for _, region in pairs(box.mock.icons) do if region then result[#result + 1] = region end end end
    if key == 'texLayer' then for _, region in pairs(body._msufTexLayers or {}) do result[#result + 1] = region end end
    if key == 'classPower' then result[#result + 1] = box.mock.classPower end
    if key == 'castbar' then result[#result + 1] = box.mock.cast end
    if key == 'bounds' then result[#result + 1] = box.mock.bounds end
    if key == 'buff' or key == 'debuff' or key == 'auras' then
        for lane, region in pairs(body._msufGFFrameAuraPreviewHosts or {}) do
            if lane == key or (key == 'auras' and lane ~= 'buff' and lane ~= 'debuff') then result[#result + 1] = region end
        end
    end
    return result
end
local function groupRegions(box, key)
    local body, result = box._msufGFRenderState.mock._cell, {}
    local fields = { text = { 'nameText', '_msufNameDotsFS', 'hpText', 'hpTextLeft', 'hpTextCenter', 'powerText', 'powerTextLeft', 'powerTextCenter' },
        power = { 'targetPowerBar' }, portrait = { 'MSUFPortraitHolder' },
        status = { 'roleIcon', 'leaderIcon', 'assistIcon', 'raidTargetIcon', 'readyCheckIcon', 'summonIcon',
            'incomingResIndicatorIcon', 'pvpIndicatorIcon', 'phaseIcon', 'raidGroupNameText', 'levelText',
            '_msufScene_statusText', '_msufScene_statusGhostText', '_msufScene_statusAFKText', '_msufScene_statusDNDText', 'statusAFKTimerText' } }
    for _, field in ipairs(fields[key] or {}) do if body[field] then result[#result + 1] = body[field] end end
    return result
end
local function animate(box, refresh, tick)
    box._animationEnabled = true
    refresh('SETTINGS'); settle()
    for _, elapsed in ipairs({ 0.5, 1.7, 4.1 }) do
        box._animationElapsed = elapsed
        check(tick(box) ~= false, 'animation tick accepted')
    end
    box._animationEnabled = nil
    refresh('SETTINGS'); settle()
end
-- The editors manage contrast during a move. Legacy visibility preferences belong
-- to standalone preview boxes and must not change which guides the editor offers.
local menuPath = root .. '/MidnightSimpleUnitFrames_Options/Shell/Menu2/'
local function watchAlpha(run)
    local stop = Secrets.Watch({
        menuPath .. 'MSUF_Menu2_Preview_Scenes.lua',
        menuPath .. 'Preview/MSUF_Menu2_UnitPreview_Render.lua',
        menuPath .. 'Preview/MSUF_Menu2_UnitPreview_Selection.lua',
        menuPath .. 'Preview/MSUF_Menu2_GroupPreview_Frame.lua',
        menuPath .. 'Preview/MSUF_Menu2_GroupPreview_Presentation.lua',
        menuPath .. 'Preview/MSUF_Menu2_GroupPreview_Selection.lua',
    }, { strict = true })
    run()
    local violations = stop()
    assert(#violations == 0, table.concat(violations, '\n'))
end
local private = Secrets.New('number')
local function unreadable() return private end
local function exerciseSmartStatus(box, stage, active, handles, key, landmark)
    local H, smart = M.PreviewHelpers, M.PreviewHelpers.SmartPreview
    check(box._msuf2SmartEditor and not box._msuf2LayersButton, 'editor still offers manual preview layers')
    local preferences = M.GetPersistentMenuStateTable('smartPreview')
    local previous, oldAlt = preferences.off, mw.env.IsAltKeyDown
    preferences.off = true
    local alt = false
    mw.env.IsAltKeyDown = function() return alt end
    H.BeginPreviewSnap(box, active, stage, nil, handles)
    check(box._msufPreviewSnap and box._msufPreviewSnap.text, 'old layer preference disables text alignment')
    H.EndPreviewSnap(box)
    local dimmed, fixed
    smart.Begin(box, stage, active, handles)
    local state = assert(box._smartPreview, 'editor skipped smart preview')
    for i = 1, state.count do
        local row = state.rows[i]
        if row.handle and row.handle._key == key then dimmed = row end
        if row.handle and row.handle._key == landmark then fixed = row end
    end
    local icon = assert(dimmed and dimmed.region, 'missing temporary icon ' .. key)
    local leader = assert(fixed and fixed.region, 'missing permanent icon ' .. landmark)
    local alpha, leaderAlpha = icon:GetAlpha(), leader:GetAlpha()
    smart.Update(box, 1000, 0)
    check(icon:GetAlpha() > 0 and icon:GetAlpha() < alpha, 'temporary icon did not dim away from the name')
    check(leader:GetAlpha() == leaderAlpha, 'leader dimmed while moving the name')
    alt = true
    smart.Update(box, 1000, 0)
    check(icon:GetAlpha() == alpha, 'Alt did not restore the icon at a stationary cursor')
    alt = false
    smart.Update(box, dimmed.l - state.l, dimmed.b - state.b)
    check(dimmed.hit and state.shown > 0 and state.markers[1]:IsShown(), 'matching bounds did not reveal a collision')
    smart.Update(box, 1000, 0)
    check(icon:GetAlpha() < alpha and not state.markers[1]:IsShown(), 'leaving the collision kept its marker')
    local get = icon.GetAlpha
    icon.GetAlpha = unreadable
    watchAlpha(function() smart.End(box) end)
    icon.GetAlpha = get
    check(not state.active and icon:GetAlpha() == alpha and leader:GetAlpha() == leaderAlpha,
        'status contrast did not recover after the move')
    local marker = state.markers[1]
    local width, height = stage:GetSize()
    stage:SetSize(260, 145)
    smart.Begin(box, stage, active, handles)
    smart.Update(box, 0, 0)
    check(state.markers[1] == marker and not state.hint:IsShown(), 'compact drag rebuilt markers or covered the frame')
    smart.End(box)
    stage:SetSize(width, height)
    preferences.off, mw.env.IsAltKeyDown = previous, oldAlt
end
local function exerciseLayers(box, buttons, visible, available, keyOf, refresh, regionList, tick)
    local statusRegions = 0
    check(#buttons > 0, 'standalone preview has no layer buttons')
    for _, button in ipairs(buttons) do
        local key = keyOf(button)
        if available[key] == false then print('UNAVAILABLE ' .. key)
        else
            if visible[key] == false then button:Click('LeftButton'); settle() end
            check(visible[key] ~= false, key .. ' initial ON')
            local before = {}
            for _, region in ipairs(regionList(box, key)) do if shown(region) then before[#before + 1] = region end end
            if key == 'status' then statusRegions = #before end
            local function expectVisual(on, phase)
                for i, region in ipairs(before) do check(shown(region) == on, key .. ' visual ' .. i .. ' ' .. phase) end
            end
            for pass = 1, 2 do
                button:Click('LeftButton'); settle()
                check(visible[key] == false, key .. ' OFF click ' .. pass)
                refresh('SETTINGS'); settle()
                check(visible[key] == false, key .. ' stays OFF after refresh ' .. pass)
                check(available[key] ~= false, key .. ' stays available while preview-hidden ' .. pass)
                expectVisual(false, 'OFF after refresh ' .. pass)
                animate(box, refresh, tick)
                expectVisual(false, 'OFF after animation ' .. pass)
                button:Click('LeftButton'); settle()
                check(visible[key] ~= false, key .. ' ON click ' .. pass)
                refresh('SETTINGS'); settle()
                check(visible[key] ~= false, key .. ' stays ON after refresh ' .. pass)
                expectVisual(true, 'ON after refresh ' .. pass)
                animate(box, refresh, tick)
                expectVisual(true, 'ON after animation ' .. pass)
                -- Restore this in-memory fixture to avoid cascading failures from disabled-chip navigation.
                visible[key] = true; refresh('SETTINGS'); settle()
            end
        end
    end
    check(statusRegions > 0, 'standalone preview must exercise visible status regions')
end
settle()
if mode == 'unit_layers' then
    exerciseDisabledPaint()
    unitSetup()
    U.SetStatusPreviewMode('all'); settle()
    local panel = { _msufLastApplyKey = 'player', _msufAPI = {} }
    function panel._msufGetCurrentKey() return 'player' end
    function panel._msufIsFramesTab() return true end
    local box = mw.core.MSUF_Menu2_CreateUnitPreviewBox(mw.env.UIParent, panel, 760, 330)
    panel.unitPreviewBox = box
    box:Show(); box.canvas:SetSize(600, 220); box:RequestRefresh('SETTINGS'); settle()
    exerciseLayers(box, box.layerButtons, box.layerVisibility, box.layerAvailable,
        function(b) return b.key end, function(reason) box:RequestRefresh(reason) end, unitRegions, U.RefreshAnimation)
    if mw.core.Client.IsRetail then checkTargetAuraPadding() end
elseif mode == 'group_layers' then
    local box = groupSetup()
    M.SetMenuStateValue('gfStatusPreviewMode', 'all'); box:Refresh('SETTINGS'); settle()
    exerciseLayers(box, box._layerButtons, M.gfPreviewLayerVisible, box._layerAvailable,
        function(b) return b._layerKey end, function(reason) box:Refresh(reason) end, groupRegions, function(b) return b:RefreshAnimation() end)
elseif mode == 'unit_status' then
    local box, conf = unitSetup()
    local body = box.mock._body
    watchAlpha(function()
        local h = M.PreviewHelpers
        local region = mw.env.CreateFrame('Frame', nil, mw.env.UIParent)
        region:SetSize(30, 20)
        region:SetAlpha(0.6)
        local sample = { mock = { icons = { statusText = region } } }
        region._previewLayerKey = 'hpText'
        region.GetCenter = function() return 20, 10 end
        local get = region.GetAlpha
        region.GetAlpha = unreadable
        h.SmartPreview.FocusSamples(sample, region)
        h.ApplyGroupSceneLayerAlpha(sample, region, 0.5)
        check(not sample._msufMenuAlphaRegions and get(region) == 0.6, 'unreadable sample was changed or cached')
        region.GetAlpha = get
        h.ApplyGroupSceneLayerAlpha(sample, region, 0.5)
        check(get(region) == 0.3, 'readable sample did not dim')
        h.RestoreGroupSceneHandles(sample)
        check(get(region) == 0.6, 'sample did not restore')
        h.ApplyGroupSceneLayerAlpha(sample, region, 0.5)
        region:SetAlpha(0)
        h.RestoreGroupSceneHandles(sample)
        check(get(region) == 0, 'stale layer snapshot overwrote zero')
        region:SetAlpha(0.6)
        h.SmartPreview.FocusSamples(sample, region)
        check(get(region) == 0.12, 'focus did not dim the sample')
        region.GetAlpha = unreadable
        h.SmartPreview.FocusSamples(sample, nil)
        region.GetAlpha = get
        check(get(region) == 0.6, 'restricted readback stranded the dimmed sample')
    end)
    local fields = { 'raidTargetIcon', 'leaderIcon', 'levelText', 'combatStateIndicatorIcon', 'restingIndicatorIcon', 'incomingResIndicatorIcon' }
    check(U.GetStatusPreviewMode() == 'all', 'unit default status mode is all')
    local selectHandle, handles = mw.core.UFPreviewSelection.SelectHandle, box.statusHandles
    check(shown(body.leaderIcon) and not shown(body.assistIcon) and handles.assist:IsVisible(),
        'leader and assist share one position, with both handles available')
    watchAlpha(function()
        local leader, assist = body.leaderIcon, body.assistIcon
        local getLeader, getAssist = leader.GetAlpha, assist.GetAlpha
        local original = assert(box._msuf2CoveredStatus[assist])
        leader.GetAlpha, assist.GetAlpha = unreadable, unreadable
        selectHandle(handles.assist, true)
        check(getLeader(leader) > 0, 'covered a sample with unknown opacity')
        check(getAssist(assist) == original, 'restricted readback stranded the covered sample')
        leader.GetAlpha, assist.GetAlpha = getLeader, getAssist
    end)
    box:RequestRefresh('SETTINGS'); settle()
    selectHandle(nil, true)
    selectHandle(handles.assist, true)
    check(shown(body.assistIcon) and not shown(body.leaderIcon), 'select assist immediately at the shared leader position')
    selectHandle(nil, true)
    check(shown(body.leaderIcon) and not shown(body.assistIcon), 'deselect restores the leader sample')
    for _, field in ipairs(fields) do check(shown(body[field]), 'unit default enabled status visible: ' .. field) end
    U.SelectStatusIcon('leader'); U.SetStatusPreviewMode('current'); settle()
    check(shown(body.leaderIcon), 'unit explicit current keeps selected leader')
    check(not shown(body.raidTargetIcon), 'unit explicit current hides other status')
    U.SetStatusPreviewMode('all'); settle()
    for _, field in ipairs(fields) do check(shown(body[field]), 'unit explicit all visible: ' .. field) end
    animate(box, function(reason) box:RequestRefresh(reason) end, function(b)
        local ok = U.RefreshAnimation(b)
        for _, field in ipairs(fields) do check(shown(body[field]), 'unit all persists through animation: ' .. field) end
        check(not shown(body.assistIcon) and handles.assist:IsVisible(), 'animated leader keeps the assist choice available')
        return ok
    end)
    conf.showIncomingResIndicator = false; box:RequestRefresh('SETTINGS'); settle()
    check(not shown(body.incomingResIndicatorIcon), 'unit all respects disabled status configuration')
    animate(box, function(reason) box:RequestRefresh(reason) end, function(b)
        local ok = U.RefreshAnimation(b)
        check(not shown(body.incomingResIndicatorIcon), 'unit disabled status stays hidden through animation')
        return ok
    end)
    exerciseSmartStatus(box, box.canvas, box.handleName, box.handles, 'raidmarker', 'leader')
    for _, field in ipairs(fields) do
        check(shown(body[field]) == (field ~= 'incomingResIndicatorIcon'), 'unit smart restore: ' .. field)
    end
    -- Modern Raid UI enables both player states at CENTER (0,0). Keep the
    -- real picker and its selection callback, intercept only the dropdown UI.
    conf.statusDeadTextEnabled, conf.statusGhostTextEnabled = true, true
    conf.statusTextAnchor, conf.statusGhostTextAnchor = 'CENTER', 'CENTER'
    conf.statusTextOffsetX, conf.statusTextOffsetY = 0, 0
    conf.statusGhostTextOffsetX, conf.statusGhostTextOffsetY = 0, 0
    box:RequestRefresh('SETTINGS'); settle()
    local dead, ghost = body._msufScene_statusText, body._msufScene_statusGhostText
    check(shown(dead) and not shown(ghost), 'one example at the shared dead and ghost position')
    local cursor, modifier, dropdown = mw.env.GetCursorPosition, mw.env.IsModifierKeyDown, M.Widgets.OpenDropdown
    mw.env.GetCursorPosition = function() return 1, 1 end
    mw.env.IsModifierKeyDown = function() return false end
    local choices = {}
    M.Widgets.OpenDropdown = function(_, rows, _, pick)
        for _, row in ipairs(rows) do choices[row.value] = true end
        return pick(handles.statusGhostText)
    end
    local texture, cast = box.texLayerHandles[1], box.handleCastbar
    texture:GetScript('OnMouseDown')(texture, 'LeftButton')
    texture:GetScript('OnMouseUp')(texture, 'LeftButton')
    mw.env.GetCursorPosition, mw.env.IsModifierKeyDown, M.Widgets.OpenDropdown = cursor, modifier, dropdown
    check(choices[handles.statusText] and choices[handles.statusGhostText], 'picker offers both overlapping status texts')
    check(choices[texture] and choices[cast], 'picker retains the texture and castbar hit targets')
    check(box._selectedHandle == handles.statusGhostText and shown(ghost) and not shown(dead),
        'picker changes the visible sample before a full repaint')
    box._animationEnabled = true
    box:RequestRefresh('SETTINGS'); settle()
    local getDead = dead.GetAlpha
    dead.GetAlpha = unreadable
    watchAlpha(function() check(U.RefreshAnimation(box) ~= false, 'restricted animation tick failed') end)
    dead.GetAlpha = getDead
    box._animationEnabled = nil
    animate(box, function(reason) box:RequestRefresh(reason) end, function(b)
        local ok = U.RefreshAnimation(b)
        check(shown(ghost) and not shown(dead), 'animation preserves the selected ghost')
        return ok
    end)
    local read = mw.core.UFPreviewSelection.ReadOffsets
    local textureX, textureY = read(texture)
    local castX, castY = read(cast)
    check(U.NudgeHandle('player', 'statusGhostText', 25, 0), 'nudge chosen ghost')
    settle()
    check(shown(dead) and shown(ghost) and conf.statusGhostTextOffsetX == 25 and conf.statusTextOffsetX == 0,
        'separating the selected ghost restores both samples')
    local tx, ty = read(texture)
    local cx, cy = read(cast)
    check(tx == textureX and ty == textureY and cx == castX and cy == castY, 'ghost nudge leaves texture and castbar offsets alone')
    check(U.NudgeHandle('player', 'statusGhostText', -25, 0), 'return ghost to shared position')
    settle()
    check(shown(ghost) and not shown(dead), 'selected ghost wins when the samples meet again')
    selectHandle(nil, true)
    check(shown(dead) and not shown(ghost), 'deselect returns to one default sample')
    conf.stateIconsAlpha, conf.statusAFKTextEnabled = 0.45, true
    conf.statusAFKTextAnchor, conf.statusAFKTextOffsetX, conf.statusAFKTextOffsetY = 'CENTER', 0, 0
    box:RequestRefresh('SETTINGS'); settle()
    selectHandle(handles.statusAFKText, true)
    check(not shown(dead) and not shown(ghost) and body._msufScene_statusAFKText:GetAlpha() == 0.45,
        'a third alternative keeps the configured opacity')
    conf.statusDeadTextEnabled, conf.statusAFKTextEnabled = false, false
    box:RequestRefresh('SETTINGS'); settle()
    check(shown(ghost) and not handles.statusText:IsShown(), 'disabling the first status reveals the remaining sample')
elseif mode == 'group_status' then
    local box, conf = groupSetup()
    local body = box._msufGFRenderState.mock._cell
    local fields = { 'roleIcon', 'leaderIcon', 'raidTargetIcon', 'readyCheckIcon', 'summonIcon' }
    check(M.gfStatusPreviewMode == 'all', 'group default status mode is all')
    for _, field in ipairs(fields) do check(shown(body[field]), 'group default enabled status visible: ' .. field) end
    M.SetMenuStateValue('gfStatusPreviewMode', 'current'); M.gfStatusIconSelection = 'leaderIcon'; box:Refresh('SETTINGS'); settle()
    check(shown(body.leaderIcon), 'group explicit current keeps selected leader')
    check(not shown(body.raidTargetIcon), 'group explicit current hides other status')
    M.SetMenuStateValue('gfStatusPreviewMode', 'all'); box:Refresh('SETTINGS'); settle()
    for _, field in ipairs(fields) do check(shown(body[field]), 'group explicit all visible: ' .. field) end
    animate(box, function(reason) box:Refresh(reason) end, function(b)
        local ok = b:RefreshAnimation()
        for _, field in ipairs(fields) do check(shown(body[field]), 'group all persists through animation: ' .. field) end
        return ok
    end)
    conf.summonIcon = false; mw.core.GF.InvalidateCompiledSpecs('party'); box:Refresh('SETTINGS'); settle()
    check(not shown(body.summonIcon), 'group all respects disabled status configuration')
    animate(box, function(reason) box:Refresh(reason) end, function(b)
        local ok = b:RefreshAnimation()
        check(not shown(body.summonIcon), 'group disabled status stays hidden through animation')
        return ok
    end)
    local statusChip
    for _, button in ipairs(box._layerButtons) do if button._layerKey == 'status' then statusChip = button end end
    statusChip:Click('LeftButton'); settle()
    for _, field in ipairs(fields) do check(not shown(body[field]), 'group status chip OFF hides: ' .. field) end
    statusChip:Click('LeftButton'); settle()
    check(shown(body.leaderIcon), 'group status chip ON restores configured status')
    -- Keep both icons visible before and after the gesture. The selection test
    -- exercises the shared placement separately, including switching and separating it.
    conf.readyCheckX = 44
    mw.core.GF.InvalidateCompiledSpecs('party')
    local ui = M.GroupEditor.Open('party', 'Name and texts')
    settle()
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout(); settle()
    local editor = assert(ui.groupBox)
    editor._stage:SetSize(600, 220)
    editor:Refresh('SETTINGS'); settle()
    exerciseSmartStatus(editor, editor._stage, editor._textHandles.name, editor._handleList, 'status_raidMarker', 'status_leaderIcon')
    local cell = editor._msufGFRenderState.mock._cell
    local getCell, getIcon = cell.GetAlpha, cell.leaderIcon.GetAlpha
    cell.GetAlpha, cell.leaderIcon.GetAlpha = unreadable, unreadable
    editor._msuf2RangeFadePreviewAlpha = 0.6
    watchAlpha(function() editor:Refresh('SETTINGS') end)
    editor._msuf2RangeFadePreviewAlpha = nil
    cell.GetAlpha, cell.leaderIcon.GetAlpha = getCell, getIcon
    editor:Refresh('SETTINGS'); settle()
    local function FirstBuff()
        for _, icon in ipairs(cell._msufGFFrameAuraPreviews or {}) do
            if shown(icon) and icon._sceneAuraLayoutHost == cell._msufGFFrameAuraPreviewHosts.buff then return icon end
        end
    end
    local tiny = assert(FirstBuff())
    check(tiny._timer:GetText():match('^%d$') and tiny._stack:GetText() == '', 'tiny group timer and stack read as a single number')
    local lane = conf.auras.buff
    local function Paint(size, timer)
        lane.size, lane.showCooldown = size, timer
        mw.core.GF.InvalidateCompiledSpecs('party')
        editor:Refresh('SETTINGS'); settle()
        return assert(FirstBuff())
    end
    local stack = Paint(14, false)
    check(stack._stack:GetText() ~= '' and not shown(stack._timer), 'stack-only example missing on a small icon')
    Paint(20, true)
    local compact
    for _, icon in ipairs(cell._msufGFFrameAuraPreviews or {}) do
        if shown(icon) and icon._sceneAuraLayoutHost == cell._msufGFFrameAuraPreviewHosts.buff then
            local timer, count = icon._timer:GetText(), icon._stack:GetText()
            check(timer:match('^%d$') and count ~= '', 'small group example uses a short timer alongside its stack')
            mw.core.GF.AnimateUnitFrameAuras(cell, 0.5)
            mw.core.GF.AnimateUnitFrameAuras(cell, nil)
            check(timer == icon._timer:GetText() and count == icon._stack:GetText(), 'animation restores short group example')
            compact = true
            break
        end
    end
    check(compact, 'group editor shows its default buff example')
    for _, field in ipairs(fields) do
        check(shown(cell[field]) == (field ~= 'summonIcon'), 'group smart restore: ' .. field)
    end
    ui:SelectPart('Whole group')
    mw:RunTimers()
    local buff, reads = editor._handles.buff, 0
    function cell.leaderIcon:GetAlpha()
        reads = reads + 1
        return getIcon(self)
    end
    buff:Click('LeftButton')
    mw:RunTimers()
    check(buff:IsShown() and editor._selectedHandle == buff, 'buff click missed the preview handle')
    ui:SelectPart('Whole group')
    mw:RunTimers()
    cell.leaderIcon.GetAlpha = getIcon
    check(not editor._selectedHandle and reads == 0, 'buff selection and return reread the leader opacity ' .. reads .. ' times')
else error('unknown mode ' .. tostring(mode)) end
print(string.format('preview layers/status %s %s: %d checks, %d failures', flavor, mode, checks, #failures))
assert(#failures == 0, table.concat(failures, '\n'))
