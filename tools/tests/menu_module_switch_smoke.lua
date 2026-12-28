-- The module switch of Unit Frames > All frames and Group Frames > All groups: the widget, its room in the head row at the
-- smallest window, the click (combat refusal, reload prompt), the off card that replaces the page, and every other tab,
-- search result and group preview of a system that is off.
--   lua tools/tests/menu_module_switch_smoke.lua <repo root> <Mainline|Forever|...>
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local client = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local w = World.Open(root, client, { open = false, beforeCore = World.InstallNativeUnitInputs,
    clientScriptBindings = true, nativeButtonLifecycle = true })
local env, core, M = w.env, w.core, w.M
local function Check(ok, message) if not ok then error(client .. ": " .. message, 2) end return ok end

-- The core's side (MSUF.Lifecycle), driven by the test: off this session (dead) and off after the next reload (wanted).
local dead, wanted, writes, refuse = {}, {}, {}, false
local ProfileWantsOff = core.Lifecycle.SystemWantedOff
function core.Lifecycle.SystemOff(system) return dead[system] == true end
function core.Lifecycle.SystemWantedOff(system) return wanted[system] == true end
function core.Lifecycle.SetSystemWantedOff(system, off)
    writes[#writes + 1] = system .. "=" .. tostring(off)
    if refuse then return false end
    wanted[system] = off
    if off then dead[system] = true end
    return true
end
local prompts, previews, pictures = {}, 0, 0
local showPrompt = M.ShowPrompt
M.ShowPrompt = function(key, spec) prompts[#prompts + 1] = { key = key, spec = spec } end
local CreatePreview, CreatePicture = M.LooksPreview.Create, M.FramePicture.Create
M.LooksPreview.Create = function(...) previews = previews + 1 return CreatePreview(...) end
M.FramePicture.Create = function(...) pictures = pictures + 1 return CreatePicture(...) end
M.Theme.ReducedMotionEnabled = function() return true end
Check(w:OpenNativePage("home") ~= false, "the menu did not open")
w:RunTimers()
local W, T, KINDS = M.Widgets, M.Theme, M.LooksPage.KINDS
local function Click(switch) World.FireScript(switch._msuf2LabelHit, "OnClick", "LeftButton") w:RunTimers() end

------------------------------------------------------------------ the widget
local host = env.CreateFrame("Frame", nil, env.UIParent)
local switch = W.ModuleSwitchAt(host, "Unit Frames")
local label, state, knob = switch._msuf2Label, switch._msuf2ModuleState, switch._msuf2SwitchKnob
Check(switch:GetWidth() == 64 and switch:GetHeight() == 26, "the track is not 64 x 26")
Check(switch._msuf2SwitchKnobSize == 20 and switch._msuf2SwitchKnobPad == 3 and knob:GetWidth() == 20, "the knob is not 20 with pad 3")
local point, relative, relativePoint, x = label:GetPoint(1)
Check(point == "RIGHT" and relative == switch and relativePoint == "LEFT" and x == -10, "the label is not 10 px left of the track")
local textW = math.ceil(label:GetStringWidth())
Check(label:GetWidth() >= textW and W.ModuleSwitchWidth("Unit Frames") == textW + 10 + 64, "the switch width does not count its label")
local function Expect(on, what)
    Check((switch:GetChecked() and true or false) == on and state:GetText() == (on and "On" or "Off"), what .. ": state text")
    local kp, _, krp, kx = knob:GetPoint(1)
    Check(kp == (on and "RIGHT" or "LEFT") and krp == kp and kx == (on and -3 or 3), what .. ": knob side")
    -- The state sits in the middle of the track's free side: away from the knob.
    local sp, _, srp, sx = state:GetPoint(1)
    Check(sp == "CENTER" and srp == (on and "RIGHT" or "LEFT") and sx == (on and -42 or 42), what .. ": state side")
end
Expect(false, "new switch")
switch:SetChecked(true)
Expect(true, "checked")
local hit = switch._msuf2LabelHit
local hp, hrel, hrp, hx = hit:GetPoint(1)
Check(hp == "RIGHT" and hrel == switch and hrp == "RIGHT" and hx == 4 and hit:GetWidth() == textW + 10 + 64 + 8,
    "the click area does not cover label and track")
World.FireScript(hit, "OnClick", "LeftButton")
Expect(false, "label click")

-- A translated word is shown whole or not at all: 34 of the 38 px beside the knob are its room.
local StringWidth = state.GetStringWidth
for px, shown in pairs({ [15.4] = true, [34] = true, [36.4] = false, [54.5] = false }) do
    state.GetStringWidth = function() return px end
    switch:SetChecked(px > 40)
    Check(state:IsShown() == shown, "a state word of " .. px .. " px is " .. (shown and "hidden" or "shown"))
end
state.GetStringWidth = StringWidth
switch:SetChecked(false)
Check(state:IsShown(), "the state word stayed hidden")

------------------------------------------------------------------ the head row at the smallest windows
-- Content width = window - rail - 32; a page section is 32 narrower. MIN_WINDOW_W 900: full rail 200, mini rail 48.
local function Build(page, contentW)
    M.GetContentMetrics = function() return contentW, 900 end
    Check(M.SelectPage("home"), "home did not open")
    M.InvalidatePage(page)
    Check(M.SelectPage(page), page .. " did not open")
    w:RunTimers()
    return M.cache[page].looksUI
end
local function CheckStacked(ui, label)
    local view, body = ui.preview, ui.body
    local host, scene, zoom = view.host, view.scene, view.zoom
    local caption, text = host.zoomFitButton.fs, view.hintText
    local bodyWidth, hostWidth, setSize = body.GetWidth, host.GetWidth, host.SetSize
    local setScale, update = scene.SetScale, zoom.UpdateControls
    local sceneW, sceneH, fitMetric, hintMetric = view.sceneW, view.sceneH, caption.GetStringWidth, text.GetStringWidth
    local scales, controls, natural = 0, 0, 400
    local hintReads, cropReads, otherReads = 0, 0, 0
    local hostHeight, scaleReads, cropHeights, otherHeights, heightErrors = host.GetHeight, 0, 0, 0, 0
    local Secrets = assert(loadfile(root .. "/tools/tests/classpower_secrets.lua"))()
    local secret, isSecret = Secrets.New("number"), core.Util.IsSecret
    local width = 636
    local section = body:GetParent()
    local setHeight, savedHeight = section.SetHeight, body:GetHeight()
    local defer, pending, feedback, duplicateLayouts = false, nil, 0, 0
    local hostSizes, resets, resetPair = 0, 0, ui.resetPair
    local function DeliverHeight()
        if not pending then return end
        local height = pending
        pending, feedback = nil, feedback + 1
        World.FireScript(body, "OnSizeChanged", width, height)
    end
    -- The stub does not resolve the body's two anchors when the section grows or shrinks.
    function section:SetHeight(height)
        local changed = self:GetHeight() ~= height
        setHeight(self, height)
        if changed then
            body:SetHeight(height - 24)
            pending = body:GetHeight()
            if not defer then DeliverHeight() end
        end
    end
    function ui.resetPair() resets = resets + 1 return resetPair() end
    local cardResizes, sizeCards = 0, ui.looks.SetSize
    function ui.looks:SetSize(...) cardResizes = cardResizes + 1 sizeCards(self, ...) end
    function body:GetWidth() return width end
    function host:GetWidth()
        local caller = debug.getinfo(2, "Sf")
        if caller.func == self.zoomBar._msuf2LayoutHint then
            hintReads = hintReads + 1
        elseif caller.source:match("MSUF_Menu2_Preview_Backgrounds%.lua$") then
            cropReads = cropReads + 1
        else
            otherReads = otherReads + 1
        end
        return hostWidth(self)
    end
    function host:GetHeight()
        local caller = debug.getinfo(2, "Sf")
        if caller.func == self.Refresh then
            scaleReads = scaleReads + 1
        elseif caller.source:match("MSUF_Menu2_Preview_Backgrounds%.lua$") then
            cropHeights = cropHeights + 1
        else
            otherHeights = otherHeights + 1
        end
        return hostHeight(self)
    end
    local function CheckReads(expectedHint, expectedCrop, expectedScale)
        print("stacked heights", label, natural, hostHeight(host), "Rescale", scaleReads, "crop", cropHeights, "other", otherHeights)
        if scaleReads ~= expectedScale or cropHeights ~= expectedCrop or otherHeights ~= 0 then heightErrors = heightErrors + 1 end
        local counts = ("hint %d, background %d, other %d"):format(hintReads, cropReads, otherReads)
        print("stacked widths", label, natural, hostHeight(host), counts, "scales", scales, "controls", controls)
        Check(hintReads == expectedHint and cropReads == expectedCrop and otherReads == 0,
            label .. ": unexpected host width reads, " .. counts)
    end
    function host:SetSize(width, height)
        hostSizes = hostSizes + 1
        local changed = width ~= hostWidth(self) or height ~= hostHeight(self)
        setSize(self, width, height)
        if changed then World.FireScript(self, "OnSizeChanged", width, height) end
    end
    function scene:SetScale(value) scales = scales + 1 setScale(self, value) end
    function zoom.UpdateControls(box) controls = controls + 1 update(box) end
    function caption:GetStringWidth() return 58.2 end
    function text:GetStringWidth() return natural end
    local redundant = 0
    local function Change(value, height, scale)
        local changed = height ~= hostHeight(host)
        local expected = scene:GetScale() == scale and 0 or 1
        hintReads, cropReads, otherReads = 0, 0, 0
        scaleReads, cropHeights, otherHeights = 0, 0, 0
        natural, scales, controls, cardResizes = value, 0, 0, 0
        feedback, hostSizes, resets, defer = 0, 0, 0, value == 400
        local oldSection, oldHost = section:GetHeight(), hostHeight(host)
        T.RefreshTabLayouts(true)
        DeliverHeight()
        defer = false
        print("section feedback", label, value, height, feedback, "cards", cardResizes, "host sizes", hostSizes, "pair resets", resets)
        Check(feedback == (changed and 1 or 0) and section:GetHeight() - oldSection == height - oldHost,
            label .. ": section did not follow the preview height")
        Check(body:GetHeight() == section:GetHeight() - 24, label .. ": body did not follow its anchors")
        Check(ui.stacked and ui.previewH == height and hostHeight(host) == height, label .. ": stacked height")
        Check(scene:GetScale() == scale and host._mockAutoScale == scale and host._mockScale == scale,
            label .. ": wrong scale after heading change")
        if scales ~= expected or controls ~= expected then redundant = redundant + 1 end
        CheckReads(1, changed and 1 or 0, changed and 0 or 1)
        local placements = changed and 1 or 0
        if cardResizes ~= 0 or hostSizes ~= placements or resets ~= placements then duplicateLayouts = duplicateLayouts + 1 end
    end
    for _, height in ipairs({ 700, 100 }) do
        view.sceneW, view.sceneH = 500, height
        T.RefreshTabLayouts(true)
        World.FireScript(body, "OnSizeChanged", 636, body:GetHeight())
        Change(460, height == 700 and 798 or 300, height == 700 and 1 or 620 / 500)
        Change(400, height == 700 and 766 or 300, height == 700 and 1 or 620 / 500)
    end
    Check(duplicateLayouts == 0, label .. ": section feedback repeated the stacked layout")
    Check(redundant == 0, label .. ": heading repainted the same scale or controls")
    local function FitColor(red, green, blue)
        local r, g, b = caption:GetTextColor()
        Check(r == red and g == green and b == blue, label .. ": stale Fit colour")
    end
    local keepFit = host._msuf2KeepFit
    zoom.SetZoom(host, 620 / 500)
    FitColor(0.72, 0.78, 0.90)
    World.FireScript(host.zoomFitButton, "OnClick", "LeftButton")
    Check(not host._manualZoom and scene:GetScale() == 620 / 500, label .. ": Fit changed equal scale")
    FitColor(0.25, 0.95, 1)
    host._msuf2KeepFit = keepFit
    hintReads, cropReads, otherReads, scales, controls = 0, 0, 0, 0, 0
    scaleReads, cropHeights, otherHeights = 0, 0, 0
    host:SetSize(635, 300)
    CheckReads(0, 1, 0)
    Check(heightErrors == 0, label .. ": unexpected host height reads")
    Check(scales == 1 and controls == 1 and scene:GetScale() == 619 / 500 and host._mockAutoScale == 619 / 500,
        label .. ": wrong work on width change")
    zoom.SetZoom(host, 1)
    scales, controls = 0, 0
    host:SetSize(636, 300)
    Check(scales == 0 and controls == 0 and host._mockAutoScale == 620 / 500 and scene:GetScale() == 1,
        label .. ": manual zoom lost the new automatic scale")
    host:SetSize(635, 300)
    World.FireScript(host.zoomFitButton, "OnClick", "LeftButton")
    FitColor(0.25, 0.95, 1)
    host._msuf2KeepFit = keepFit
    local paint = view.paint
    local oldW, oldH = scene:GetSize()
    view.paint = function() return 500, 100 end
    scales, controls = 0, 0
    scaleReads = 0
    view.Refresh()
    Check(scaleReads == 1, label .. ": explicit refresh must read the current host height once")
    Check(scales == 1 and controls == 1 and scene:GetScale() == 619 / 500, label .. ": explicit refresh lost its scale")
    view.paint, scales, controls = paint, 0, 0
    scene:SetSize(oldW, oldH)
    local watcher = Secrets.Watch({ debug.getinfo(body:GetScript("OnSizeChanged"), "S").source:sub(2),
        debug.getinfo(host.Refresh, "S").source:sub(2) }, { strict = true })
    core.Util.IsSecret, width = Secrets.IsSecret, secret
    scaleReads = 0
    host.zoomBar._msuf2LayoutHint(host, 635, secret)
    Check(scaleReads == 0 and scales == 0 and controls == 0, label .. ": secret height fell back to the host")
    World.FireScript(body, "OnSizeChanged", secret, body:GetHeight())
    width = 636
    World.FireScript(body, "OnSizeChanged", width, secret)
    local sectionHeight, scrollHeight = section.GetHeight, M.scrollFrame.GetHeight
    function section:GetHeight() return secret end
    ui.fit(500)
    section.GetHeight = sectionHeight
    function M.scrollFrame:GetHeight() return secret end
    ui.fit(500)
    M.scrollFrame.GetHeight = scrollHeight
    core.Util.IsSecret = isSecret
    local violations = watcher()
    Check(#violations == 0 and hostWidth(host) == 635, label .. ": secret page width used in stacked layout")
    local titleHeight, lineHeight = ui.title.GetStringHeight, ui.line.GetStringHeight
    function ui.title:GetStringHeight()
        Check(self:GetWidth() == 652 and ui.line:GetWidth() == 652, label .. ": measured heading before setting both widths")
        return 42
    end
    function ui.line:GetStringHeight() return 60 end
    width, cardResizes = 660, 0
    World.FireScript(body, "OnSizeChanged", width, body:GetHeight())
    Check(ui.stacked and ui.looks:GetWidth() == width and hostWidth(host) == width and cardResizes == 1,
        label .. ": stacked width change lost its layout")
    local _, _, _, _, cardY = ui.cards[1]:GetPoint(1)
    Check(cardY == -124, label .. ": tall heading overlaps the first card")
    ui.title.GetStringHeight, ui.line.GetStringHeight = titleHeight, lineHeight
    local function ExternalHeight()
        cardResizes = 0
        setHeight(section, section:GetHeight() + 17)
        body:SetHeight(section:GetHeight() - 24)
        World.FireScript(body, "OnSizeChanged", width, body:GetHeight())
        Check(cardResizes > 0, label .. ": external height change lost its layout")
    end
    ExternalHeight()
    Check(cardResizes == 1, label .. ": repeated stacked layout after external resize")
    cardResizes, ui.previewFirst = 0, not ui.previewFirst
    World.FireScript(body, "OnShow")
    Check(cardResizes == 1 and ui.previewFirst == M.EditorShell.PreviewFirst(), label .. ": explicit show layout skipped")
    width, cardResizes = 1200, 0
    World.FireScript(body, "OnSizeChanged", width, body:GetHeight())
    Check(not ui.stacked and cardResizes > 0 and ui.looks:GetWidth() < width, label .. ": side-by-side layout skipped")
    ExternalHeight()
    width, cardResizes = 636, 0
    World.FireScript(body, "OnSizeChanged", width, body:GetHeight())
    Check(ui.stacked and ui.looks:GetWidth() == width and cardResizes == 1, label .. ": return to stacked layout")
    section.SetHeight, ui.resetPair = setHeight, resetPair
    body:SetHeight(savedHeight)
    ui.looks.SetSize = sizeCards
    body.GetWidth, host.GetWidth, host.SetSize = bodyWidth, hostWidth, setSize
    host.GetHeight = hostHeight
    scene.SetScale, zoom.UpdateControls = setScale, update
    view.sceneW, view.sceneH, caption.GetStringWidth, text.GetStringWidth = sceneW, sceneH, fitMetric, hintMetric
    World.FireScript(body, "OnSizeChanged", body:GetWidth(), body:GetHeight())
    T.RefreshTabLayouts()
end
local rooms = {}
for _, info in pairs(KINDS) do
    for _, contentW in ipairs({ 668, 820, 1400 }) do
        local ui = Build(info.page, contentW)
        local label = info.page .. " at " .. contentW
        Check(ui and ui.moduleSwitch and not ui.off, label .. ": no switch in the head")
        if contentW == 668 then
            CheckStacked(ui, label)
            local view = ui.preview
            local preview, hint, text = view.host, view.hint, view.hintText
            local fit, bar = preview.zoomFitButton, preview.zoomBar
            local caption = fit.fs
            local fw, tw = caption.GetStringWidth, text.GetStringWidth
            local hostWidth, hostHeight = preview:GetWidth(), preview:GetHeight()
            local sceneW, sceneH, onScene = view.sceneW, view.sceneH, view.OnScene
            view.OnScene = nil
            view.sceneW, view.sceneH = 500, 700
            local function CheckHead(width, fitText, hintText, settle)
                caption.GetStringWidth = function() return fitText end
                text.GetStringWidth = function() return hintText end
                preview:SetSize(width, 600)
                preview:Refresh()
                if settle then T.SettlePageFonts(M.cache[info.page]) else T.RefreshTabLayouts() end
                Check(fit:GetWidth() >= fitText + 8, label .. ": Fit overlaps adjacent tools")
                Check(bar:GetWidth() == 110 + fit:GetWidth() - 30, label .. ": zoom tools moved past the right edge")
                local _, _, _, x, y = hint:GetPoint(1)
                Check(hint:GetWidth() >= hintText + 20, label .. ": stale hint width")
                Check(x + hint:GetWidth() <= width - 8 - bar:GetWidth() or -y >= 8 + bar:GetHeight(),
                    label .. ": hint overlaps zoom tools")
                local _, relative, _, _, sceneY = view.scene:GetPoint(1)
                local centerY = 300
                if relative ~= preview then
                    local point, parent, target, _, offset = relative:GetPoint(1)
                    Check(point == "CENTER" and parent == preview and target == "CENTER", label .. ": scene centre detached")
                    centerY = centerY - offset
                end
                local scale = preview._mockAutoScale
                local tagTop = centerY - (sceneY + view.sceneH / 2 - 56) * scale
                Check(-y + hint:GetHeight() <= tagTop, label .. ": hint overlaps first tag at Fit")
                Check(centerY + (view.sceneH / 2 - sceneY) * scale <= 600.001, label .. ": Fit clipped the scene bottom")
                local stackedHeight = math.ceil(view.sceneH * math.min(1, (width - 16) / view.sceneW))
                Check(view.HeightFor(width) == stackedHeight + 16 + (width < hintText + 20 + bar:GetWidth() + 24 and 82 or 50),
                    label .. ": stacked preview height lost header space")
            end
            CheckHead(440, 43.494, 240)
            CheckHead(440, 58.2, 322)
            CheckHead(440, 58.2, 240)
            CheckHead(440, 58.2, 322, true)
            CheckHead(420, 58.2, 240)
            CheckHead(480, 58.2, 240)
            CheckHead(420, 58.2, 240)
            for _, size in ipairs({ { 1500, 1860 }, { 500, 1800 }, { 500, 4000 } }) do
                view.sceneW, view.sceneH = size[1], size[2]
                for _, width in ipairs({ 420, 430, 431, 432, 430 }) do
                    CheckHead(width, 58.2, 240)
                end
            end
            view.sceneW, view.sceneH = 500, 700
            CheckHead(440, 15, 240)
            Check(fit:GetWidth() == 30, label .. ": short Fit caption did not recover its original width")
            local fitReads, hintReads = 0, 0
            local visible, visibilityReads = fit.IsVisible, 0
            fit.IsVisible = function(self) visibilityReads = visibilityReads + 1 return visible(self) end
            T.RefreshTabLayouts(true)
            Check(visibilityReads == 1, label .. ": menu zoom queried Fit visibility twice")
            fit.IsVisible = visible
            caption.GetStringWidth = function() fitReads = fitReads + 1 return 58.2 end
            text.GetStringWidth = function() hintReads = hintReads + 1 return 322 end
            World.FireVisibilityScripts(fit)
            fit:Hide()
            T.RefreshTabLayouts(true)
            T.RefreshTabLayouts()
            Check(fitReads == 0 and hintReads == 0 and fit:GetWidth() == 30 and bar:GetWidth() == 110,
                label .. ": a hidden Fit button measured or resized its preview")
            fit:Show()
            Check(fitReads == 1 and hintReads == 1 and fit:GetWidth() == 67 and bar:GetWidth() == 147 and hint:GetWidth() == 342,
                label .. ": Fit did not catch up on first show")
            caption.GetStringWidth, text.GetStringWidth = fw, tw
            view.sceneW, view.sceneH, view.OnScene = sceneW, sceneH, onScene
            preview:SetSize(hostWidth, hostHeight)
            T.RefreshTabLayouts()
        end
        local layout = ui.selector._msuf2ScopeLayout
        local width, maxRight = layout.width, layout.width - layout.inset
        Check(width == contentW - 32, label .. ": head width " .. tostring(width))
        local switchRoom = W.ModuleSwitchWidth(info.module) + T.spacing.sm
        local layoutW = M.EditorShell.LayoutWidth()
        Check(layout.inset == layoutW + 3 * T.spacing.sm + 36 + switchRoom, label .. ": the tabs do not leave room for the switch")
        local tabsRight = 0
        for _, button in ipairs(ui.selector.buttons) do tabsRight = math.max(tabsRight, button._msuf2TabX + button:GetWidth()) end
        Check(tabsRight <= maxRight, label .. ": tabs reach " .. tabsRight .. " past " .. maxRight)
        local p, rel, rp, lx, ly = ui.layoutButton:GetPoint(1)
        Check(p == "TOPRIGHT" and rel == ui.head and rp == "TOPRIGHT" and lx == -T.spacing.md - switchRoom and ly == -T.spacing.lg,
            label .. ": the Layout button does not sit left of the switch")
        Check(width - T.spacing.md - switchRoom - layoutW > tabsRight, label .. ": the Layout button overlaps the tabs")
        p, rel, rp, lx, ly = ui.moduleSwitch:GetPoint(1)
        Check(p == "RIGHT" and rel == ui.head and rp == "TOPRIGHT" and lx == -12 and ly == -28, label .. ": switch not 12 px from the edge")
        Check(ui.head:GetHeight() >= 28 + 13 + 4, label .. ": the head clips the switch")
        Check(ui.moduleSwitch:GetChecked() == true, label .. ": switch shows off while on")
        -- The same tabs without the switch, for the report.
        local before = W.MeasureScopeOverrideBar(ui.selector.values, { width = width, maxRight = maxRight + switchRoom,
            startX = 12, gap = 4, compactWhenWrapped = true })
        rooms[#rooms + 1] = string.format("%s head %d: tabs end %d of %d, rows %d%s (without the switch %d%s), Layout %d-%d, switch %d-%d",
            info.page, width, tabsRight, maxRight, ui.selector._msuf2Rows, layout.compact and " compact" or "", before.rows,
            before.compact and " compact" or "", width - 12 - switchRoom - layoutW, width - 12 - switchRoom,
            width - 12 - (switchRoom - T.spacing.sm), width - 12)
    end
end
-- Icon Skins shares the head and gets no switch.
local made, ModuleSwitchAt = 0, W.ModuleSwitchAt
W.ModuleSwitchAt = function(...) made = made + 1 return ModuleSwitchAt(...) end
Check(M.SelectPage("home"), "home did not open")
M.InvalidatePage("icon_skins")
Check(M.SelectPage("icon_skins") ~= false, "icon_skins did not open")
w:RunTimers()
Check(made == 0, "Icon Skins got a module switch")
W.ModuleSwitchAt = ModuleSwitchAt

------------------------------------------------------------------ the click
M.GetContentMetrics = function() return 820, 900 end
local ui = Build("looks_units", 820)
local block = M.BlockCombatAction
M.BlockCombatAction = function() return true end
Click(ui.moduleSwitch)
M.BlockCombatAction = block
Check(#writes == 0 and #prompts == 0 and ui.moduleSwitch:GetChecked() == true, "a combat click was not refused")
refuse = true
Click(ui.moduleSwitch)
refuse = false
Check(#writes == 1 and #prompts == 0 and ui.moduleSwitch:GetChecked() == true and not M.cache.looks_units.looksUI.off,
    "a refused write did not keep the switch on")
Click(ui.moduleSwitch)
Check(writes[2] == "unitframes=true", "off wrote " .. tostring(writes[2]))
local prompt = prompts[1]
Check(prompt and prompt.spec.text == "Unit Frames are off. A reload unloads them completely. Reload now?"
    and prompt.spec.accept == "Reload" and prompt.spec.cancel == "Not now" and prompt.spec.reload == true, "no reload prompt after off")

------------------------------------------------------------------ the off card
local card = M.cache.looks_units.looksUI
Check(M.activeKey == "looks_units" and card.off and card ~= ui, "off did not rebuild the page as its off card")
Check(card.moduleSwitch:GetChecked() == false and card.moduleSwitch._msuf2ModuleState:GetText() == "Off", "card switch shows on")
Check(card.title:GetText() == "Unit Frames are off"
    and card.line:GetText() == "None of their code runs, so they cost nothing. Blizzard's frames are shown.", "card text")
previews, pictures = 0, 0
card = Build("looks_units", 668)
Check(card.off and not card.selector and not card.preview and not card.cards, "the off card built tabs, looks or a preview")
Check(previews == 0 and pictures == 0, "the off card made frame pictures")
local p, rel, rp, cx = card.moduleSwitch:GetPoint(1)
Check(p == "TOPRIGHT" and rel == card.line and rp == "BOTTOMLEFT" and cx == W.ModuleSwitchWidth("Unit Frames"),
    "the card switch does not start under the text")
for _, key in ipairs({ "uf_target", "uf_editor", "frame_defaults", "opt_bars", "opt_castbar", "classpower", "player", "boss" }) do
    Check(M.SelectPage("home"), "home did not open")
    Check(M.SelectPage(key) == false and M.activeKey == "looks_units", key .. " did not land on the off card")
end
Check(M.SelectPage("home") and not M.EditorPilot.Open("target") and M.activeKey == "looks_units", "the unit editor opened")
Check(M.SelectPage("home") and not M.EditorPilot.Open("all frames") and M.activeKey == "looks_units", "Frame Defaults opened")
Check(M.SelectPage("home"), "home did not open")
M.SearchBridge.OpenSearchTarget("uf_focus", "Focus")
w:RunTimers()
Check(M.activeKey == "looks_units", "a search result did not land on the off card")
Check(M.LooksPage.OffPage("party") == nil and M.LooksPage.OffPage("looks_units") == nil, "the wrong pages are redirected")
-- Switching to a profile where the session-stopped module is enabled refreshes the cached off card's switch.
Check(M.SelectPage("home"), "home did not open before profile switch")
wanted.unitframes = false
M.MarkMenuDataDirty("profile-switch")
Check(M.SelectPage("looks_units"), "looks_units did not reopen after profile switch")
card = M.cache.looks_units.looksUI
Check(card.off and card.moduleSwitch:GetChecked() == true, "off card kept the previous profile's Off choice")
Click(card.moduleSwitch)
Check(writes[#writes] == "unitframes=true", "first click on the switched profile wrote " .. tostring(writes[#writes]))
card = M.cache.looks_units.looksUI
Check(card.off and card.moduleSwitch:GetChecked() == false, "off card did not turn back off")
-- On again: written for the next reload; the system stays dead this session, so the card stays, its switch on.
Click(card.moduleSwitch)
Check(writes[#writes] == "unitframes=false", "on wrote " .. tostring(writes[#writes]))
Check(prompts[#prompts] and prompts[#prompts].spec.text == "Unit Frames start after a reload. Reload now?", "no reload prompt after on")
card = M.cache.looks_units.looksUI
Check(card.off and card.moduleSwitch:GetChecked() == true, "the card does not show the switch on")

------------------------------------------------------------------ Group Frames
dead.unitframes, wanted.unitframes = true, nil
Check(M.SelectPage("home") and M.SelectPage("looks_groups"), "group looks page did not open with Unit Frames off")
local groupLooks = M.cache.looks_groups.looksUI
Check(groupLooks and not groupLooks.off and groupLooks.customize, "group customize button was not built")
Check(not groupLooks.customize:IsEnabled(), "Unit Frames off did not disable Group Customize every detail")
dead.unitframes = nil
M.LooksPage.Paint(groupLooks)
Check(groupLooks.customize:IsEnabled(), "Group Customize every detail did not re-enable with Unit Frames")
World.FireScript(groupLooks.customize, "OnClick", "LeftButton")
Check(M.activeKey == "frame_defaults", "Group Customize every detail did not open Frame Defaults after Unit Frames returned")
dead.unitframes, wanted.unitframes = nil, nil
local gf, shown = core.GF, 0
local show = gf and gf.ShowPreview
if show then gf.ShowPreview = function(...) shown = shown + 1 return show(...) end end
M.SyncGFPagePreviewForKey("opt_bars", true)
local shownOn = shown
wanted.groupframes = true
Check(M.SelectPage("home"), "home did not open")
for _, key in ipairs({ "gf_layout", "party", "raid", "gf_auras", "gf_priority", "gf_editor" }) do
    Check(M.SelectPage("home"), "home did not open")
    Check(M.SelectPage(key) == false and M.activeKey == "looks_groups", key .. " did not land on the group off card")
end
Check(M.cache.looks_groups.looksUI.off and M.cache.looks_groups.looksUI.title:GetText() == "Group Frames are off", "group card")
Check(M.SelectPage("home") and not M.GroupEditor.Open("raid") and M.activeKey == "looks_groups", "the group editor opened")
shown = 0
M.SyncGFPagePreviewForKey("opt_bars", true)
Check(shown == 0, "group previews showed while group frames are off")
Check(M.LooksPage.OffPage("uf_target") == nil, "unit frames are redirected while only groups are off")

------------------------------------------------------------------ Back and Forward past a system switched off
M.ShowPrompt = showPrompt
local askGroup = core.Require("MSUF_ShowGroupFrameReloadRequiredPopup", "menu_module_switch_smoke")
local moduleKey = "MSUF2_MODULE_SWITCH_RELOAD"
local back, forward = M.pageHistoryBackButton, M.pageHistoryForwardButton
-- What the arrow's tooltip and the link beside the arrows name is the page the click opens.
local function Names(which, page, what)
    local history, arrow = M.GetPageHistoryState(), which == "previous" and back or forward
    local title = M.Tr(M.pages[page].title)
    Check(arrow:IsEnabled() and history[which .. "Page"] == page and history[which .. "Label"] == title,
        what .. ": the arrow names " .. tostring(history[which .. "Label"]) .. " and opens " .. title)
    Check(which ~= "previous" or back.returnLink.caption == title,
        what .. ": the link names " .. tostring(back.returnLink.caption) .. " and opens " .. title)
end
for _, case in ipairs({ { "looks_units", "uf_target", "unitframes" }, { "looks_groups", "raid", "groupframes" } }) do
    local page, editor, system = case[1], case[2], case[3]
    dead, wanted = {}, {}
    M.InvalidatePage(page)
    for _, key in ipairs({ "home", "opt_misc", editor, page, editor, page }) do
        Check(M.SelectPage(key), key .. " did not open")
        w:RunTimers()
    end
    local group = askGroup()
    Check(group:IsShown(), page .. ": missing group question before the switch")
    Click(M.cache[page].looksUI.moduleSwitch)
    Check(M.IsPromptShown(moduleKey) and not group:IsShown(), page .. ": the switch left two reload questions")
    Check(askGroup():IsShown() and not M.IsPromptShown(moduleKey), page .. ": a group change left the module question open")
    group._msufPromptButtons[2]:Click()
    Check(not group:IsShown() and not M.IsPromptShown(moduleKey), page .. ": one dismissal left a reload question")
    Check(dead[system] and M.activeKey == page and M.cache[page].looksUI.off, page .. ": the switch did not turn the system off")
    Names("previous", "opt_misc", "Back over the editor of " .. page)
    Check(M.GoBackPage() and M.activeKey == "opt_misc", "Back from the off card of " .. page .. " did not pass its editor: " .. M.activeKey)
    Check(M.GoForwardPage() and M.activeKey == page, "Forward did not return to the off card of " .. page)
    Check(M.GoBackPage() and M.activeKey == "opt_misc" and M.GoBackPage() and M.activeKey == "home", "Back stuck past " .. page)
    -- Forward skips the editor as well.
    dead, wanted = {}, {}
    M.InvalidatePage(page)
    Check(M.SelectPage(page) and M.SelectPage(editor) and M.SelectPage("opt_misc") and M.GoBackPage() and M.GoBackPage()
        and M.activeKey == page, "the visits before the switch")
    w:RunTimers()
    local key = system == "unitframes" and "MSUF2_PROFILE_SWITCH_RELOAD" or "MSUF2_IMPORT_RELOAD_PROMPT"
    local runtime = core.UI.ShowPrompt(moduleKey, { text = "Module", reload = true })
    Check(runtime:IsShown(), page .. ": a standalone runtime offer did not open")
    local receipt = M.ShowReloadPrompt(key, "Profile")
    Check(receipt:IsShown() and not runtime:IsShown(), page .. ": the profile left a runtime reload question open")
    Click(M.cache[page].looksUI.moduleSwitch)
    Check(receipt:IsShown() and not M.IsPromptShown(moduleKey), page .. ": the switch covered the profile question")
    receipt._msufPromptButtons[2]:Click()
    Names("next", "opt_misc", "Forward over the editor of " .. page)
    Check(M.GoForwardPage() and M.activeKey == "opt_misc", "Forward from the off card of " .. page .. " did not pass its editor")
    Check(not M.GetPageHistoryState().canForward, "Forward stayed on")
    -- The menu opened on the editor: it is the only visit.
    dead, wanted = {}, {}
    M.InvalidatePage(page)
    Check(M.SelectPage(editor), editor .. " did not open")
    M.pageBackStack = {}
    Check(M.SelectPage(page) and back:IsEnabled(), "the editor is no visit behind " .. page)
    w:RunTimers()
    Click(M.cache[page].looksUI.moduleSwitch)
    Check(not back:IsEnabled() and not M.GetPageHistoryState().canBack, "Back stayed on with only the editor of " .. page .. " behind it")
end

------------------------------------------------------------------ a profile that switches the systems off
-- The switches are the profile's own from here on, and the window opens and closes as in the client.
dead, wanted, core.Lifecycle.SystemWantedOff = {}, {}, ProfileWantsOff
World.FireVisibilityScripts(M.frame)
local first = env.MSUF_ActiveProfile
for name, off in pairs({ ["Systems off"] = true, ["Systems on"] = false }) do
    local db = assert(core.ProfileFields.CopySnapshot(M.EnsureDB()))
    db.general.unitFramesOff, db.general.groupFramesOff = off or nil, off or nil
    env.MSUF_GlobalDB.profiles[name] = db
end
local function SwitchProfile(name) Check(core.Require("MSUF_SwitchProfile", "test")(name), name .. " did not load") w:RunTimers() end
local function Visit(...)
    M.HideSlashMenuAndMinibar()
    M.pageBackStack, M.pageForwardStack = {}, {}
    for _, key in ipairs({ "home", ... }) do Check(M.Open(key), key .. " did not open") w:RunTimers() end
end
local function Nothing() end
-- The editor with its All tab as the last visit: both are the off card now, so Back names and opens the visit before them.
local function Editor(page, editor, state, Leave, Return)
    local what = editor .. " " .. state .. " while a profile switches its system off"
    Visit(page, editor)
    local shown = M.activeKey
    Leave() SwitchProfile("Systems on") Return() w:RunTimers()
    Check(M.activeKey == shown and M.cache[shown].editorUI, what .. ": a profile that keeps it on changed the page to " .. M.activeKey)
    Leave() SwitchProfile("Systems off") Return() w:RunTimers()
    Check(M.activeKey == page and M.cache[page].looksUI.off, what .. ": " .. M.activeKey .. " stays instead of the off card")
    Names("previous", "home", what)
    Check(M.GoBackPage() and M.activeKey == "home", what .. ": Back opened " .. M.activeKey)
    SwitchProfile(first)
end
for page, editor in pairs({ looks_units = "uf_target", looks_groups = "raid" }) do
    Editor(page, editor, "on screen", Nothing, Nothing)
    Visit("opt_misc", editor, page)
    Check(not M.cache[page].looksUI.off, page .. " kept its off card for a profile that has the system on")
    SwitchProfile("Systems off")
    Check(M.activeKey == page and M.cache[page].looksUI.off, page .. ": the looks stay on screen instead of the off card")
    Names("previous", "opt_misc", "Back from " .. page .. " after a profile switched it off")
    SwitchProfile(first)
    Visit("opt_misc", editor, "opt_colors")
    SwitchProfile("Systems off")
    Check(M.activeKey == "opt_colors", "a page of no system changed to " .. M.activeKey)
    Names("previous", "opt_misc", "Back over " .. editor .. " after a profile switched it off")
    SwitchProfile(first)
end
Editor("looks_units", "uf_target", "minimized", function() M.MinimizeSlashMenuWindow(nil, true) end,
    function() M.RestoreMinimizedSlashMenu(nil, true) end)
Editor("looks_units", "uf_target", "closed", function() M.HideSlashMenuAndMinibar() end, function() M.Open() end)
-- Back from a search opened on such a page did nothing: the page behind the results can no longer open.
Visit("uf_target", "search")
SwitchProfile("Systems off")
Check(M.GetPageHistoryState().previousPage == "looks_units", "the arrow on the search results names a page that can not open")
Check(M.GoBackPage() and M.activeKey == "looks_units" and M.cache.looks_units.looksUI.off, "Back from the search opened " .. M.activeKey)
SwitchProfile(first)

print(string.format("menu_module_switch_smoke %s: ok (group previews with groups on: %d)", client, shownOn))
for _, line in ipairs(rooms) do print("  " .. line) end
