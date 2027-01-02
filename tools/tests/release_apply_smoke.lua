-- Schema-bound setters, the real apply dispatcher, and engine-created frames.
local root, flavor = assert(arg[1]), assert(arg[2])
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local boundaryErrors = {}
local cursorX, cursorY = 300, 400
local altDown = false
local secretValue
local h = Harness.New(root, flavor, { nativeLayout = arg[3] == "edit" or arg[3] == "name-strip", beforeBoot = function(harness)
    MenuWorld.ApplyCoreTocMetadata(harness.world)
    MenuWorld.InstallNativeUnitInputs(harness.world)
    if arg[3] == "cc-portrait" then MenuWorld.InstallEmptyAuraContainer(harness.world) end
    if arg[3] == "edit" then
        -- Independent geometry checks: replacement preserves other anchors;
        -- TOP + LEFT constrains different axes and follows a moving parent.
        local parent = harness.env.CreateFrame("Frame", nil, harness.env.UIParent)
        parent:SetSize(100, 80)
        parent:SetPoint("BOTTOMLEFT", harness.env.UIParent, "BOTTOMLEFT", 20, 30)
        local child = harness.env.CreateFrame("Frame", nil, parent)
        child:SetSize(10, 8)
        child:SetPoint("TOP", parent, "TOP", 0, 0)
        child:SetPoint("LEFT", parent, "LEFT", 0, 0)
        assert(child:GetLeft() == 20 and child:GetTop() == 110, "native cross-axis anchor geometry")
        child:SetPoint("LEFT", parent, "LEFT", 5, 0)
        assert(child:GetNumPoints() == 2 and child:GetLeft() == 25, "native SetPoint must replace the same point")
        parent:SetPoint("BOTTOMLEFT", harness.env.UIParent, "BOTTOMLEFT", 40, 50)
        assert(child:GetLeft() == 45 and child:GetTop() == 130, "native child must follow its parent")
        child:Hide()
        parent:Hide()
    end
    if arg[3] == "factory-reset" then
        -- From the start: the factory profile is decoded once.
        local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
        harness.env.C_EncodingUtil = codec.New()
        harness.env.Enum = harness.env.Enum or {}
        harness.env.Enum.CompressionMethod, harness.env.Enum.CompressionLevel = codec.CompressionMethod, codec.CompressionLevel
    end
    if arg[3] == "name-strip" then harness.env.GetCurrentKeyBoardFocus = function() return nil end end
    harness.env.MAX_BOSS_FRAMES = 5
    -- A class with a class resource.
    harness.env.UnitClass = function() return "Rogue", "ROGUE", 4 end
    harness.env.GetCursorPosition = function() return cursorX, cursorY end
    harness.env.GetCurrentKeyBoardFocus = function() return nil end
    harness.env.IsAltKeyDown = function() return altDown end
    harness.env.issecretvalue = function(value) return secretValue ~= nil and value == secretValue end
    harness.env.IsControlKeyDown = function() return false end
    harness.env.IsShiftKeyDown = function() return false end
    -- Every unit stands at no health: a curve answers with its lowest point, a By health bar shows its Low color.
    local function NewCurve()
        local curve = { type = 0 }
        function curve:SetType(value) self.type = value end
        function curve:GetType() return self.type end
        function curve:AddPoint(x, y) if x == 0 then self.low = y end end
        function curve:Evaluate() return self.low end
        return curve
    end
    local unitPercentOverride
    local percent = harness.env.UnitHealthPercent
    local origUnitHealth, origUnitHealthMax = harness.env.UnitHealth, harness.env.UnitHealthMax
    harness.env.C_CurveUtil = setmetatable({ CreateCurve = NewCurve, CreateColorCurve = NewCurve }, { __index = harness.env.C_CurveUtil })
    harness.env.UnitHealthPercent = function(unit, predicted, curve)
        if unitPercentOverride and unit == unitPercentOverride.unit then
            if type(curve) == "table" and rawget(curve, "low") == 100 then return 100 - unitPercentOverride.pct end
            return unitPercentOverride.pct
        end
        if type(curve) == "table" and rawget(curve, "low") ~= nil then return curve.low end
        return percent(unit, predicted, curve)
    end
    harness.env.UnitHealth = function(unit)
        if unitPercentOverride and unit == unitPercentOverride.unit then return unitPercentOverride.pct end
        return origUnitHealth(unit)
    end
    harness.env.UnitHealthMax = function(unit)
        if unitPercentOverride and unit == unitPercentOverride.unit then return 100 end
        return origUnitHealthMax(unit)
    end
    harness.SetUnitPercentOverride = function(unit, pct)
        unitPercentOverride = unit and { unit = unit, pct = pct } or nil
    end
    if flavor == "Forever" then harness.env.GetUnitTotalModifiedMaxHealthPercent = function() return .25 end end
    harness.env.geterrorhandler = function()
        return function(message) boundaryErrors[#boundaryErrors + 1] = tostring(message) end
    end
end })
local ns, env, GF = h.core, h.env, h.GF
GF.GetConf("party").enabled, GF.GetConf("party").showPlayer = true, true
if arg[3] == "name-strip" and arg[4] == "raid" then
    GF.GetConf("raid").enabled, GF.GetConf("raid").showPlayer = true, true
    h:SetRaid(10, { 2, 3, 4, 5 })
else
    h:SetRoster({ "player", "party1", "party2" })
end
h:Event("GROUP_ROSTER_UPDATE")
GF.RefreshHeaderLayout()
h:RunTimers()
-- Prepare the native roster before the menu captures its history baseline.
local mw = MenuWorld.Open(root, flavor, { world = h.world, keepFlush = true, clientScriptBindings = true })
local M = mw.M
assert(ns.UF.Factory.SpawnAll(), "unit factory refused to spawn")
local player = assert(ns.UF.GetFrame("player"), "factory created no player")
local groupKind = arg[3] == "name-strip" and arg[4] or "party"
local group = assert(h:Children(assert(GF.headers[groupKind]))[1], "header created no group child")
assert(player.MSUFSpec and group.MSUFSpec, "live frames have no compiled spec")
local failures, passed = {}, 0
-- A case that raises stops the run there. One that only reported errors at a boundary fails, and the cases after it still run.
local function Case(name, callback)
    local firstError = #boundaryErrors + 1
    callback()
    if #boundaryErrors < firstError then passed = passed + 1 print("PASS apply:" .. name)
    else failures[#failures + 1] = name .. ": " .. table.concat(boundaryErrors, "\n", firstError) print("FAIL apply:" .. failures[#failures]) end
end
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
-- The editor row is the setter: Bars rows live in All frames, group rows in the party editor.
local function Widget(page, id)
    local scope = page:match("^uf_(.+)$") or page:match("^gf_") and "party" or "all frames"
    local widget = Rows.Show(mw, scope, function(row) return row.control == id end)
    assert(widget._msuf2ControlSchema, "setter has no schema declaration")
    return widget, assert(widget._msuf2CommandAction)
end
local function Settle()
    -- Flush is never stubbed. Run callbacks without swallowing apply errors.
    mw:RunTimers()
    M.ApplyService.Flush()
    mw:RunTimers()
end
if arg[3] == "cc-portrait" then
    local firstError = #boundaryErrors + 1
    local target, saved = assert(ns.UF.GetFrame("target")), env.MSUF_DB.target
    local function Config(frame)
        if ns.Client.IsClassic then return frame._msufA3State and frame._msufA3State.config end
        return frame.Auras and frame.Auras._msufA3Config
    end
    saved.portraitMode = "LEFT"
    local function Toggle(scope, setting, enabled)
        Rows.Show(mw, scope, setting)._msuf2CommandAction.set(enabled)
        Settle()
    end
    local db = ns.MSUF_Auras3.EnsureDB()
    local show, purge, dispel = db.showTarget, saved.purgeOutlineMode, saved.dispelOutlineMode
    db.showTarget, saved.purgeOutlineMode, saved.dispelOutlineMode = false, "OFF", "OFF"
    M.RequestUnitDomains("target", "TEST", { auras = true })
    Settle()
    for i = 1, 2 do
        if not ns.Client.IsClassic then
            assert(not ns.MSUF_Auras3._runtimeFrames.target, "CC test needs a target without active aura lanes")
        end
        Toggle("target", "target.portraitCrowdControl", true)
        assert(Config(target).lanes.crowdControlPortrait, "CC did not activate")
        Toggle("target", "target.portraitCrowdControl", false)
        local remaining = Config(target)
        assert(not (remaining and remaining.lanes.crowdControlPortrait), "CC portrait survived disable")
    end
    db.showTarget, saved.purgeOutlineMode, saved.dispelOutlineMode = show, purge, dispel
    M.RequestUnitDomains("target", "TEST", { auras = true })
    Settle()
    assert(not Config(target).lanes.crowdControlPortrait)
    local party = GF.GetConf("party")
    local partyMode = party.portraitMode
    M.GroupPageParts.Set("party", "portraitMode", "LEFT", "config")
    Settle()
    Toggle("party", "gf_party.portraitCrowdControl", true)
    local cc = assert(Config(group).lanes.crowdControlPortrait, "missing party CC portrait")
    assert(cc.unit == group.MSUFUnitKey and cc.max == 1 and cc.portraitOverlay, "party CC portrait owner")
    if not ns.Client.IsClassic then
        assert(group.Auras.CrowdControlPortrait and group.Auras.CrowdControlPortrait._msufA3ParentFrame == group.MSUFPortraitHolder,
            "party CC slot must follow the portrait holder")
    end
    Toggle("party", "gf_party.portraitCrowdControl", false)
    assert(not Config(group).lanes.crowdControlPortrait, "stale party CC portrait")
    M.GroupPageParts.Set("party", "portraitMode", partyMode, "config")
    Settle()
    assert(#boundaryErrors < firstError, table.concat(boundaryErrors, "\n", firstError))
    print("PASS apply:cc-portrait " .. flavor)
    return
end
local function Edit(page, id, value, observe, expected)
    local widget, command = Widget(page, id)
    local before = observe()
    assert(before ~= expected, "fixture already has requested state")
    M.ClearHistory()
    assert(M.BeginHistoryTransaction(id, "release", nil), "history refused")
    command.set(value)
    M.CommitHistoryTransaction()
    Settle()
    assert(observe() == expected, "live state " .. tostring(observe()) .. ", expected " .. tostring(expected))
    assert(M.Undo(), "history undo refused")
    Settle()
    assert(observe() == before, "undo did not restore live state")
end
local function Health(frame) return assert(frame.hpBar or frame.healthBar or frame.Health, "missing health bar") end
local function Power(frame) return assert(frame.powerBar or frame.Power, "missing power bar") end
if arg[3] == "edit" then
    local em = ns.EditModeController
    local function Pose(frame)
        local point, relative, to, x, y = frame:GetPoint()
        return table.concat({ tostring(point), tostring(relative), tostring(to), tostring(x), tostring(y) }, "/")
    end
    for _, key in ipairs({ "player", "gf_party" }) do
        Case("edit:" .. key, function()
            local surfaceCount = ns.History.GetHistoryState().activeSurfaces
            assert(ns.Require("MSUF_SetMSUFEditModeDirect", "release edit")(true, key), "unlock refused")
            Settle()
            local cfg = assert(em.Registry.Get(key), "element not registered")
            local frame = assert(cfg.getFrame(), "unlock built no frame/container")
            local conf = assert(cfg.getConf())
            local x, y, pose = conf.offsetX, conf.offsetY, Pose(frame)
            local centerX, centerY = frame:GetCenter()
            local strategy = ns.EditModeKinds[key == "player" and "unit" or "group"]
            assert(em.Undo.BeginChange(key == "player" and "unit" or "gf", key == "player" and key or "party"))
            local drag = assert(strategy:beginDrag(frame, key, cfg, { bar = frame }), "drag refused")
            assert(strategy:applyDrag(drag, drag.startCX + 17, drag.startCY + 7, 1), "move refused")
            assert(strategy:commit(drag, drag.startCX + 17, drag.startCY + 7), "commit refused")
            em.Undo.CommitChange()
            Settle()
            local movedX, movedY, movedPose = conf.offsetX, conf.offsetY, Pose(frame)
            assert((movedX ~= x or movedY ~= y) and movedPose ~= pose, "move did not reach actual frame points")
            assert(movedX == x + 17 and movedY == y + 7, "move lost the requested offset delta")
            local movedCenterX, movedCenterY = frame:GetCenter()
            assert(movedCenterX == centerX + 17 and movedCenterY == centerY + 7, "move lost the native center delta")
            assert(em.Nudge.By(1, 0), "nudge refused")
            Settle()
            assert(conf.offsetX ~= movedX and Pose(frame) ~= movedPose, "nudge did not reach actual frame points")
            assert(em.Undo.DoUndo(), "nudge undo refused")
            Settle()
            assert(conf.offsetX == movedX and conf.offsetY == movedY and Pose(frame) == movedPose, "nudge undo lost actual position")
            assert(em.Undo.DoUndo(), "move undo refused")
            Settle()
            assert(conf.offsetX == x and conf.offsetY == y and Pose(frame) == pose, "move undo lost actual position")
            assert(ns.Require("MSUF_SetMSUFEditModeDirect", "release edit")(false, key), "lock refused")
            Settle()
            assert(not ns.EditMode.IsActive(), "lock left edit mode active")
            assert(ns.History.GetHistoryState().activeSurfaces == surfaceCount, "lock leaked a history surface")
        end)
    end
    Case("edit:popups", function()
        -- The menu stays usable beside an open popup: the popup's next step changes its own number, not what the menu set.
        assert(ns.Require("MSUF_SetMSUFEditModeDirect", "release edit")(true, "target"), "unlock refused")
        h:RunDeferred()
        local target, general, party, wrong = env.MSUF_DB.target, env.MSUF_DB.general, GF.GetConf("party"), {}
        -- Values gives the number the "+" of box raises by one, then the numbers that stay as they are.
        local function Step(popup, box, menuChange, Values)
            em.Popups.Open(popup)
            menuChange()
            h:RunDeferred()
            local want = { Values() }
            want[1] = want[1] + 1
            local shown = assert(em.QuickPopup.ShownResetPopup(), popup .. " has no popup")
            local plus = (shown[box] or shown._activeControlSet.numbers[1].box)._msufPlus
            plus:GetScript("OnClick")(plus)
            h:RunDeferred()
            for i, value in ipairs({ Values() }) do
                if value ~= want[i] then
                    wrong[#wrong + 1] = ("%s, + of %s: number %d is %s, not %s"):format(popup, box, i, tostring(value), tostring(want[i]))
                end
            end
        end
        Step("target", "yBox", function() M.UnitFrameSize.Write({ key = "target" }, "w", target.width + 60) end,
            function() return target.offsetY, target.width, target.offsetX end)
        Step("target", "yBox", function() M.SetUnitValue("target", "offsetY", target.offsetY + 70) end,
            function() return target.offsetY, target.height end)
        Step("target", "wBox", function() M.SetUnitValue("target", "offsetY", target.offsetY - 50) end,
            function() return target.width, target.offsetY end)
        M.SetUnitValue("target", "powerBarDetached", true)
        h:RunDeferred()
        Step("target", "yBox", function() M.SetUnitValue("target", "detachedPowerBarHeight", 17) end,
            function() return target.offsetY, target.detachedPowerBarHeight end)
        Step("power_target", "hBox", function() M.SetUnitValue("target", "detachedPowerBarOffsetY", -33) end,
            function() return target.detachedPowerBarHeight, target.detachedPowerBarOffsetY end)
        M.SetUnitValue("target", "powerBarDetached", false)
        h:RunDeferred()
        Step("castbar_target", "wBox", function() M.SetUnitValue("target", "offsetY", target.offsetY + 40) end,
            function() return general.castbarTargetBarWidth, general.castbarTargetOffsetY end)
        Step("gf_party", "hBox", function()
            party.width = party.width + 50
            M.ApplyService.RequestGroup("gf_party", "layout", "release edit")
        end, function() return party.height, party.width end)
        local Auras = ns.MSUF_Auras3.MenuModel
        local function Aura(key) return Auras.ReadNumber("target", "buffGroup" .. key, 0, -4000, 4000) end
        ns.ExportPublic("MSUF_EM2_ActiveAuraGroup", "buff")
        Step("aura_target", "yBox", function()
            Auras.WriteNumber("target", "buffGroupIconSize", 40, 1, 128)
            M.AuraControls.ApplyUnit(nil, "target", "AURAS3_UNIT_SIZE")
        end, function() return Aura("OffsetY"), Aura("IconSize"), Aura("OffsetX") end)
        -- Priority Frames take X and Y only with Placement "Free position": the open popup follows that row as well.
        local strip, SetStrip = GF.GetPriorityConf(), M.GroupFrameAppearance.SetPriorityOption
        local placement = Rows.Show(mw, "priority", "gf_priority.anchorMode")._msuf2CommandAction
        SetStrip(nil, "enabled", true)
        em.Popups.Open("gf_priority")
        h:RunDeferred()
        local row = assert(em.QuickPopup.ShownResetPopup(), "gf_priority has no popup").positionRow
        assert(row:GetAlpha() < 1, "the popup of attached Priority Frames offers X and Y")
        placement.set("FREE")
        h:RunDeferred()
        if row:GetAlpha() < 1 then wrong[#wrong + 1] = "gf_priority: X and Y stay grey after the menu set a free position" end
        Step("gf_priority", "yBox", function() SetStrip(nil, "offsetY", strip.offsetY + 90) end,
            function() return strip.offsetY, strip.offsetX end)
        -- An element with controls of its own, as the GCD bar and the Suite register them.
        local bar, width = env.CreateFrame("Frame", nil, env.UIParent), 180
        assert(ns.EditModeAPI.RegisterElement("ReleaseEdit", {
            id = "bar", label = "Release bar", getFrame = function() return bar end,
            getPosition = function() return {} end, setPosition = function() return true end, resetPosition = function() return true end,
            extraControls = { { id = "width", label = "Width", kind = "number", min = 40, max = 600,
                get = function() return width end, set = function(value) width = value return true end } },
        }))
        Step("external:releaseedit:bar", "first control", function()
            width = 260
            ns.EditModeAPI.RefreshElement("ReleaseEdit", "bar")
        end, function() return width end)
        em.Popups.CloseAll()
        assert(ns.EditModeAPI.UnregisterElement("ReleaseEdit", "bar"))
        assert(#wrong == 0, table.concat(wrong, "\n"))
    end)
    Case("edit:boxes", function()
        -- A box catches the mouse and carries the gold outline. It follows its frame when the menu beside Edit Mode,
        -- MSUF's frame scale, the UI scale or the window size changes that frame.
        assert(ns.Require("MSUF_SetMSUFEditModeDirect", "release edit")(true, "target"), "unlock refused")
        h:RunDeferred()
        local screen, wrong = env.UIParent, {}
        local function ScreenRect(region)
            local scale = region:GetEffectiveScale()
            local left, bottom = region:GetLeft() * scale, region:GetBottom() * scale
            return { left, bottom, left + region:GetWidth() * scale, bottom + region:GetHeight() * scale }
        end
        local function Box(key)
            local box = em.Movers.Get(key)
            return box and box:IsShown() and box
        end
        local function Step(label, change)
            change()
            h:RunDeferred()
            for _, key in ipairs({ "target", "pet", "castbar_player" }) do
                local have, off = ScreenRect(assert(Box(key), key .. " has no box")), 0
                for i, edge in ipairs(ScreenRect(em.Registry.Get(key).getFrame())) do off = math.max(off, math.abs(have[i] - edge)) end
                -- The attached power bar reaches 8 pixels past the frame.
                if off > 9 then wrong[#wrong + 1] = ("%s: the box of %s is %.0f pixels off its frame"):format(label, key, off) end
            end
        end
        Step("Edit Mode opened", function() end)
        Step("Target made wider in the menu", function()
            M.UnitFrameSize.Write({ key = "target" }, "w", env.MSUF_DB.target.width + 60)
        end)
        Step("Target of Target switched off in the menu", function() M.SetUnitValue("targettarget", "enabled", false) end)
        if Box("targettarget") then wrong[#wrong + 1] = "the box of a frame that was switched off still catches the mouse" end
        Step("Target's power bar detached in the menu", function() M.SetUnitValue("target", "powerBarDetached", true) end)
        if not Box("power_target") then wrong[#wrong + 1] = "a power bar detached in the menu got no box to drag it" end
        Step("MSUF Frame Scale changed", function() M.ApplyUnitFrameScaleSetting(0.8) end)
        Step("the Suite changed the Global UI scale", function()
            screen:SetSize(850 * 16 / 9, 850)
            ns.Require("MSUF_SetGlobalUiScale", "release edit")(0.9, true)
        end)
        for i, event in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
            Step(event, function()
                local height = ({ 960, 1125 })[i]
                screen:SetSize(height * 16 / 9, height)
                h:Event(event)
            end)
        end
        assert(#wrong == 0, table.concat(wrong, "\n"))
    end)
    Case("edit:class-resource-arrows", function()
        local function Named(name)
            for _, frame in ipairs(h.world.widgets.frames) do
                if frame:GetName() == name then return frame end
            end
            error("missing " .. name)
        end
        local bars = env.MSUF_DB.bars
        bars.showClassPower, bars.classPowerAnchorToCooldown, bars.classPowerWidthMode = true, false, "custom"
        bars.classPowerOffsetX, bars.classPowerOffsetY = 227, 22.5
        assert(ns.Require("MSUF_ClassPower_Apply", "release edit")({ full = true }))
        -- The fixture does not publish named frames in the client environment.
        local resource = Named("MSUF_ClassPowerContainer")
        env.MSUF_ClassPowerContainer = resource
        em.State.SetUnitKey("classpower")
        em.Popups.Open("classpower")
        h:RunDeferred()
        assert(resource:IsShown() and em.ResourcePopup.IsOpen(), "class resource selection failed")
        local popup = Named("MSUF_EM2_ResourcePopup")
        local function Position(step, x, y)
            assert(bars.classPowerOffsetX == x and bars.classPowerOffsetY == y, step .. " changed the class resource offset incorrectly")
            assert(tonumber(popup.xBox:GetText()) == x and tonumber(popup.yBox:GetText()) == y, step .. " lost the popup position")
            local _, _, _, px, py = resource:GetPoint(1)
            assert(px == x + 2 and py == y - 2, step .. " lost the live class resource position")
        end
        local function Arrow(key, x, y)
            local button = Named("MSUF_EM2_Nudge" .. key)
            button:GetScript("OnClick")(button)
            -- Nudge undo waits for a GetTime deadline. Advance one scheduler frame per turn.
            h:RunDeferred(nil, function() h.widgets:AdvanceTime(1 / 60) end)
            Position(key, x, y)
        end
        Position("start", 227, 22.5)
        Arrow("RIGHT", 228, 22.5)
        Arrow("LEFT", 227, 22.5)
        Arrow("UP", 227, 23.5)
        Arrow("DOWN", 227, 22.5)
        Arrow("DOWN", 227, 21.5)
        Arrow("UP", 227, 22.5)
        popup.xBox:SetText("228")
        popup.xBox:GetScript("OnEnterPressed")(popup.xBox)
        h:RunDeferred()
        Position("X entry only", 228, 22.5)
    end)
    assert(#h.violations == 0, "protected edit write: " .. tostring(h.violations[1]))
    assert(#failures == 0, table.concat(failures, "\n"))
    print("Edit Mode: " .. flavor .. " live unit/group unlock, move, nudge, undo and lock passed")
    return
end
if arg[3] == "name-strip" then
    local scope = arg[4] or "party"
    Case("name-strip:" .. scope, function()
        local function Row(key)
            return Rows.Show(mw, scope, "gf_" .. scope .. "." .. key)
        end
        local function Set(key, value)
            local widget = Row(key)
            assert(widget:IsEnabled() and not widget._msuf2Disabled, key .. " should be editable")
            widget._msuf2CommandAction.set(value)
            Settle()
            assert(GF.GetConf(scope)[key] == value)
        end
        local function SelectName(ui)
            local box = ui.groupBox
            local name = box._textHandles.name
            assert(name:IsVisible())
            MenuWorld.FireScript(name, "OnClick", "LeftButton", false)
            Settle()
            assert(box._selectedHandle == name)
            return box, name, box._msuf2SelectionBar
        end
        Rows.Open(mw, scope, "Name")
        Set("nameAnchor", "RIGHT")
        local conf = GF.GetConf(scope)
        local x, y = conf.nameOffsetX, conf.nameOffsetY
        Set("nameBarEnabled", true)
        local anchor, _, ui = Row("nameAnchor")
        assert(anchor._msuf2Disabled or not anchor:IsEnabled(), "strip still offers the free name anchor")
        local box, name, bar = SelectName(ui)
        assert(name._locked and not bar.axisX.plusButton:IsEnabled() and not bar.editY:IsEnabled())
        assert(not bar.resetButton or not bar.resetButton:IsShown() or not bar.resetButton:IsEnabled())
        local live = assert(h:Children(assert(GF.headers[scope]))[1])
        local function Centered()
            local text = live.MSUFSpec.text
            local sample = box._msufGFRenderState.mock._nameFS
            local actual = live.nameText or live.Name or live.name
            assert(text.nameAnchor == "TOP" and text.nameX == 0)
            assert(actual:GetJustifyH() == "CENTER" and sample:GetJustifyH() == "CENTER")
            for i = 1, 2 do
                local a, _, b, dx, dy = actual:GetPoint(i)
                local p, _, q, sx, sy = sample:GetPoint(i)
                assert(a and a == p and b == q and dx == sx and dy == sy, "strip preview drifted")
            end
        end
        Centered()
        MenuWorld.FireScript(box, "OnKeyDown", "RIGHT")
        MenuWorld.FireScript(bar.axisX.plusButton, "OnClick", "LeftButton")
        assert(not box:NudgeHandleExact(name._key, 1, 3))
        MenuWorld.FireScript(name, "OnDragStart", "LeftButton")
        assert(not name._dragging and not box._dragFrame._handle, "strip name started a drag")
        MenuWorld.FireScript(name, "OnDragStop", "LeftButton")
        Settle()
        Centered()
        if scope == "raid" then
            assert(bar.quick:IsVisible() and not bar.quick.anchor:IsEnabled() and bar.quick.plus:IsEnabled())
            local size = conf.nameFontSize
            MenuWorld.FireScript(bar.quick.plus, "OnClick", "LeftButton")
            Settle()
            assert(conf.nameFontSize == size + 1)
        else
            Set("nameFontSize", 13)
        end
        Centered()
        assert(conf.nameAnchor == "RIGHT" and conf.nameOffsetX == x and conf.nameOffsetY == y)
        Set("nameBarEnabled", false)
        anchor, _, ui = Row("nameAnchor")
        assert(anchor:IsEnabled() and not anchor._msuf2Disabled)
        box, name, bar = SelectName(ui)
        assert(not name._locked and bar.axisX.plusButton:IsEnabled() and bar.editY:IsEnabled())
        if scope == "raid" then assert(bar.quick.anchor:IsEnabled()) end
        MenuWorld.FireScript(box, "OnKeyDown", "RIGHT")
        Settle()
        assert(conf.nameOffsetX == x + 1 and conf.nameOffsetY == y)
        assert(live.MSUFSpec.text.nameAnchor == "RIGHT" and live.MSUFSpec.text.nameX == x + 1)
    end)
    assert(#failures == 0, table.concat(failures, "\n"))
    return
end
if arg[3] == "factory-reset" then
    -- The editor's own reset buttons bring back what a new profile ships.
    local factory = assert(ns.MSUF_CreateFactoryDefaultProfile(), "no factory profile")
    local function Accept(click)
        local prompt, accept = M.ShowPrompt, nil
        M.ShowPrompt = function(_, spec) accept = spec.onAccept return true end
        click()
        M.ShowPrompt = prompt
        assert(accept, "the reset did not ask")
        accept()
        Settle()
    end
    local function Press(part, label, choice)
        local ui = Rows.Open(mw, "player", part)
        for _, action in ipairs(M.ClassPowerWorkspace.EditorActions(ui, ui.partByKey[part], {})) do
            if action.label == label then
                local open = M.Widgets.OpenDropdown
                M.Widgets.OpenDropdown = function(_, _, _, pick) pick(choice) end
                Accept(function() action.click(ui.body) end)
                M.Widgets.OpenDropdown = open
                return
            end
        end
        error(part .. " has no " .. label)
    end
    -- Edited, reset, undone and redone: each state is read from the profile and the live frame.
    local function RoundTrip(reset, edited, shipped)
        M.ClearHistory()
        edited("edit")
        reset()
        shipped("reset")
        assert(M.Undo(), "undo refused")
        Settle()
        edited("undo")
        assert(M.Redo(), "redo refused")
        Settle()
        shipped("redo")
    end
    Case("factory-reset:pet-class-color", function()
        local KEY = "petFrameUsePlayerClassColor"
        local pet = assert(ns.UF.GetFrame("pet"), "no pet frame")
        local function Is(on, width, why)
            local db = env.MSUF_DB
            assert((db.general[KEY] == true) == on, why .. ": wrong Player Class Color switch")
            assert(pet.MSUFSpec.health.petUsePlayerClassColor == on, why .. ": wrong live pet color")
            assert(db.pet.width == width, why .. ": wrong pet width")
            assert(db.general.petFrameColorR == .25, why .. " changed the shared pet color")
        end
        local function Reset(unit)
            local ui = Rows.Open(mw, unit)
            Accept(function() ui.mod.adapter.HeaderSecondaryAction(unit).click() end)
        end
        assert(not factory.general[KEY] and factory.pet.width ~= 333)
        env.MSUF_DB.general.petFrameColorR = .25
        Rows.Show(mw, "pet", "general." .. KEY)._msuf2CommandAction.set(true)
        M.SetUnitValue("pet", "width", 333, "TEST", { preview = true })
        Settle()
        Reset("target")
        RoundTrip(function() Reset("pet") end, function(why) Is(true, 333, why) end,
            function(why) Is(false, factory.pet.width, why) end)
    end)
    Case("factory-reset:class-resource-colors", function()
        local fills, backgrounds = factory.general.classPowerColorOverrides, factory.general.classPowerBgColorOverrides
        local function Is(fill, background, why)
            local g = env.MSUF_DB.general
            assert(ns.ProfileFields.Equal(g.classPowerColorOverrides.COMBO_POINTS, fill), why .. ": wrong combo point color")
            assert(ns.ProfileFields.Equal(g.classPowerBgColorOverrides.COMBO_POINTS, background), why .. ": wrong combo point background")
            assert(g.classPowerColorOverrides.RUNES[1] == .3, why .. " changed another resource")
        end
        local function Shipped(why) Is(fills.COMBO_POINTS, backgrounds.COMBO_POINTS, why) end
        local function Reset()
            Press("Class resource", "Reset…", "colors")
            assert(M.colorsCPToken == "COMBO_POINTS", "the reset took another resource")
        end
        assert(fills.COMBO_POINTS and backgrounds.COMBO_POINTS, "the factory ships no combo point colors")
        M.ColorsPage.SetClassPowerRGB("RUNES", .3, .4, .5)
        Shipped("new profile")
        Reset()
        Shipped("reset of a new profile")
        M.ColorsPage.SetClassPowerRGB("COMBO_POINTS", 0, 0, 1)
        M.ColorsPage.SetClassPowerBgRGB("COMBO_POINTS", 1, 0, 0)
        Settle()
        RoundTrip(Reset, function(why) Is({ 0, 0, 1 }, { 1, 0, 0 }, why) end, Shipped)
        -- A resource without a shipped color follows the client again.
        assert(not fills.CHI and not backgrounds.CHI)
        M.ColorsPage.SetClassPowerRGB("CHI", .1, .2, .3)
        M.ColorsPage.SetClassPowerBgRGB("CHI", .1, .2, .3)
        M.colorsCPToken = "CHI"
        local rows = M.ColorsPage.ClassPowerRows()
        rows.resetColor.action()
        rows.resetBackground.action()
        M.colorsCPToken = "COMBO_POINTS"
        Settle()
        local g = env.MSUF_DB.general
        assert(g.classPowerColorOverrides.CHI == nil and g.classPowerBgColorOverrides.CHI == nil, "the reset stored a color nobody ships")
        Shipped("reset of another resource")
    end)
    Case("factory-reset:resource-segments", function()
        local function Is(on, height, why)
            local db = env.MSUF_DB
            assert((db.player.resourceTenths == true) == on, why .. ": wrong 10 resource segments switch")
            assert(db.bars.classPowerHeight == height, why .. ": wrong class resource height")
            assert(db.player.healthTenths == "split", why .. " changed the health segments")
        end
        local function Reset(choice) return function() Press("Class resource", "Reset…", choice) end end
        assert(not factory.player.resourceTenths and factory.bars.classPowerHeight ~= 23)
        env.MSUF_DB.player.healthTenths, env.MSUF_DB.bars.classPowerHeight = "split", 23
        Rows.Show(mw, "player", "player.resourceTenths")._msuf2CommandAction.set(true)
        Settle()
        Reset("colors")()
        Reset("extras")()
        RoundTrip(Reset("class"), function(why) Is(true, 23, why) end,
            function(why) Is(false, factory.bars.classPowerHeight, why) end)
    end)
    Case("factory-reset:detached-power-text", function()
        local shipped, text = factory.player, assert(player.powerTextCenter, "no power text")
        local function Detach(on)
            Rows.Show(mw, "player", function(row) return row.control == "menu2.uf_player.unit.power.detached" end)._msuf2CommandAction.set(on)
            Settle()
        end
        local function Move(axis, value)
            local id = "menu2.classpower.advanced.detached.power.text." .. axis
            Rows.Show(mw, "player", function(row) return row.control == id end)._msuf2CommandAction.set(value)
            Settle()
        end
        local function Docked()
            Detach(false)
            local point, relative, to, x, y = text:GetPoint(1)
            assert(relative ~= player.targetPowerBar, "the docked text still sits on the detached bar")
            Detach(true)
            return table.concat({ point, to, x, y }, " ")
        end
        local function Offsets(slot)
            local conf = env.MSUF_DB.player
            return tostring(conf["directPower" .. slot .. "OffsetX"]) .. "/" .. tostring(conf["directPower" .. slot .. "OffsetY"])
        end
        local function Shipped(slot) return shipped["directPower" .. slot .. "OffsetX"] .. "/" .. shipped["directPower" .. slot .. "OffsetY"] end
        local function Reset() Press("Power", "Reset detached power bar") end
        local function Moved(why)
            for _, slot in ipairs({ "Left", "Center", "Right" }) do assert(Offsets(slot) == "60/-40", why .. ": " .. slot .. " " .. Offsets(slot)) end
        end
        local function Restored(why)
            for _, slot in ipairs({ "Left", "Center", "Right" }) do
                assert(Offsets(slot) == Shipped(slot), why .. ": " .. slot .. " " .. Offsets(slot) .. ", a new profile has " .. Shipped(slot))
            end
        end
        assert(shipped.directTextLayout and shipped.powerBarDetached and Shipped("Left") ~= "0/0", "the factory layout changed")
        local new = Docked()
        Restored("new profile")
        Move("x", 60)
        Move("y", -40)
        assert(Docked() ~= new, "the move did not reach the docked text")
        RoundTrip(Reset, Moved, Restored)
        assert(Docked() == new, "the docked power text is at " .. Docked() .. ", a new profile has " .. new)
        -- On another point the shipped offsets mean another place: the slot follows the sliders instead.
        local conf = env.MSUF_DB.player
        conf.directPowerLeftPoint = "TOP"
        Move("x", 60)
        Reset()
        assert(conf.directPowerLeftPoint == "TOP" and Offsets("Left") == "0/0" and Offsets("Right") == Shipped("Right"),
            "wrong offsets for an own anchor: " .. Offsets("Left"))
    end)
    assert(#h.violations == 0, "protected reset write: " .. tostring(h.violations[1]))
    assert(#failures == 0, table.concat(failures, "\n"))
    return
end
Case("font-style-requests", function()
    -- Count synchronous requests before the queue can merge duplicates.
    local rows = M.GlobalFontsParts.Rows
    assert(M.GlobalPage.CurrentFontScope() == "shared")
    local request, count = M.RequestGeneralDomains, 0
    local function Change(row, value, reason)
        assert(row.enabled() and row.get() ~= value, reason .. " fixture")
        count = 0
        M.RequestGeneralDomains = function(why, opts)
            count = count + 1
            assert(why == reason and opts.fontScope == "shared" and opts.fonts and opts.preview and opts.applyAll == false, reason)
            assert(row.get() == value, reason .. " requested before saving")
            return request(why, opts)
        end
        row.set(value)
        M.RequestGeneralDomains = request
        assert(count == 1, reason .. " requests: " .. count)
    end
    M.ClearHistory()
    assert(M.BeginHistoryTransaction("Font style", "release", nil))
    Change(rows.baseline, 1, "MSUF2_FONT_BASELINE")
    Change(rows.opacity, 0.85, "MSUF2_FONT_TEXT_ALPHA")
    Change(rows.shadowDistance, 2, "MSUF2_FONT_SHADOW_DISTANCE")
    assert(rows.shadow.kind == "toggle" and rows.shadow.get() == true)
    Change(rows.shadow, false, "MSUF2_FONT_SHADOW")
    assert(not rows.shadowDistance.enabled() and not rows.shadowOpacity.enabled())
    Change(rows.shadow, true, "MSUF2_FONT_SHADOW")
    assert(rows.shadowDistance.enabled() and rows.shadowOpacity.enabled())
    Change(rows.rendering, "SLUG", "MSUF2_FONT_RENDERING")
    rows.shadow.set(false)
    assert(rows.shadow.enabled() and not rows.shadow.get() and rows.rendering.get() == "SLUG"
        and not rows.shadowDistance.enabled() and not rows.shadowOpacity.enabled(), "Slug shadow guard failed")
    Change(rows.rendering, "SMOOTH", "MSUF2_FONT_RENDERING")
    assert(rows.shadow.get() and rows.shadowDistance.enabled() and rows.shadowOpacity.enabled()
        and rows.shadowDistance.get() == 2, "Slug lost saved shadow or active metrics")
    Change(rows.outline, "NONE", "MSUF2_FONT_OUTLINE")
    M.CommitHistoryTransaction()
    Settle()
    assert(M.Undo(), "font style undo refused")
    Settle()
end)
Case("health", function()
    Edit("uf_player", "menu2.uf_player.unit.transparency.hpbaralpha", 0.37,
        -- Foreground opacity is applied to the native fill texture, independently of its status-bar tint.
        function() return assert(Health(player):GetStatusBarTexture(), "missing health fill texture"):GetAlpha() end, 0.37)
end)
Case("extra-health-bar-opacity", function()
    -- Health bar opacity belongs to the health bar alone: the extra health bar is solid in the game and in the editor preview.
    local conf, bars, wrong = env.MSUF_DB.player, env.MSUF_DB.bars, {}
    local enabled, mode, opacity, scheme = bars.playerHPBarEnabled == true, bars.playerHPBarColorMode or "GLOBAL", conf.hpBarAlpha or 1, conf.healthColorMode or "GLOBAL"
    local ownR, ownG, ownB = conf.healthBarColorR, conf.healthBarColorG, conf.healthBarColorB
    local function Set(key, value)
        Rows.Show(mw, "player", key)._msuf2CommandAction.set(value)
        Settle()
    end
    local function Tint(bar) return ("%.2f %.2f %.2f"):format(bar:GetStatusBarColor()) end
    local function Opacity(bar) return select(4, bar:GetStatusBarColor()) end
    local function Check(look, alpha)
        h:Event("UNIT_HEALTH", "player")
        h:RunTimers()
        local editor = M.cache.uf_editor
        local health, extra = editor.editorUI.unitBox.mock._body.hpBar, editor.barsPainter.PHP.bar
        local live = ns.UF.PlayerHP.State.bar
        assert(Opacity(health) == alpha and Opacity(Health(player)) == alpha, look .. ": a health bar lost its own opacity")
        assert(Opacity(live) == 1, look .. ": the live extra bar is not solid")
        if Opacity(extra) ~= 1 then
            wrong[#wrong + 1] = ("%s, health at %d %%: the preview's extra bar is at %d %%"):format(look, alpha * 100, Opacity(extra) * 100)
        end
        return Tint(extra), Tint(health), Tint(live)
    end
    Set("bars.playerHPBarEnabled", true)
    Set("bars.playerHPBarColorMode", "GLOBAL")
    for _, alpha in ipairs({ 1, 0.85, 0.3 }) do
        Set("player.hpBarAlpha", alpha)
        local extra, health = Check("Global", alpha)
        assert(extra == health, "Global does not follow the health bar's color")
    end
    conf.healthBarColorR, conf.healthBarColorG, conf.healthBarColorB = 0.9, 0.2, 0.6
    Set("player.healthColorMode", "unified")
    local extra, health = Check("Global with an own color", 0.3)
    assert(health == "0.90 0.20 0.60" and extra == health, "Global lost the Player's own color: " .. extra .. ", health " .. health)
    for _, choice in ipairs({ "CLASS", "DARK", "GRADIENT" }) do
        Set("bars.playerHPBarColorMode", choice)
        local shown, _, live = Check(choice, 0.3)
        assert(choice ~= "CLASS" or shown == live and shown ~= health, "Class Color differs from the game: " .. shown .. ", live " .. live)
    end
    Set("bars.playerHPBarColorMode", "GLOBAL")
    assert(Check("Global again", 0.3) == health, "Global did not come back")
    Set("player.healthColorMode", scheme)
    conf.healthBarColorR, conf.healthBarColorG, conf.healthBarColorB = ownR, ownG, ownB
    Set("player.hpBarAlpha", opacity)
    Set("bars.playerHPBarColorMode", mode)
    Set("bars.playerHPBarEnabled", enabled)
    M.ClearHistory()
    assert(#wrong == 0, table.concat(wrong, "\n"))
end)
Case("castbar-name-shortening", function()
    local general = env.MSUF_DB.general
    local saved = general.castbarSpellNameShortening
    local frame = assert(ns.Castbars.Frames.Get("player"))
    for _, mode in ipairs({ true, 2, 1, 0, false }) do
        general.castbarSpellNameShortening = mode
        ns.Castbars.Config.Invalidate()
        local toggle, row, ui = Rows.Show(mw, "all frames", "general.castbarSpellNameShortening")
        local access = M.EditorSpecs.RowAccess(row, M.EditorSpecs.ScopeOf(ui, row))
        local function Check(on)
            assert(ns.Castbars.Utils.GetCastbarSpellNameShorteningConfig(frame) == on, "runtime shortening")
            assert(access.get() == on and (not not toggle:GetChecked()) == on and toggle._msuf2SwitchPaintedChecked == on,
                "shortening switch disagrees with player bar for " .. tostring(mode))
            for _, key in ipairs({ "castbarSpellNameMaxLen", "castbarSpellNameReservedSpace" }) do
                local _, dependent = Rows.Find(ui, "general." .. key)
                local widget = ui.unitEditorWidgets[dependent.key]
                assert(widget:IsVisible() and widget:IsEnabled() == on, key .. " gate disagrees with switch")
            end
        end
        Check(mode == true or mode == 2 or mode == 1)
        assert(general.castbarSpellNameShortening == mode, "reading legacy shortening changed the saved value")
        if mode == true or mode == 2 then
            toggle._msuf2LabelHit:Click("LeftButton")
            Settle()
            assert(general.castbarSpellNameShortening == 0, "one click must disable legacy shortening")
            Check(false)
        end
    end
    general.castbarSpellNameShortening = saved
    ns.Castbars.Config.Invalidate()
    M.ClearHistory()
end)
Case("power", function()
    Edit("uf_player", "menu2.uf_player.unit.power.powerbarheight", 13,
        function() return Power(player):GetHeight() end, 13)
end)
Case("castbar-interrupt-preview", function()
    local toggle = Rows.Show(mw, "all frames", "general.castbarInterruptShake")
    local preview = assert(M.GlobalPage.ActiveCastbarPreview())
    local setting = toggle:GetChecked()
    local action = assert(toggle._msuf2CommandAction)
    action.set(false)
    Settle()
    assert(preview:SelectExample("Castbar"))
    assert(preview:SelectExample("Interrupt and latency"))
    assert(preview.interruptUntil and not preview.shakeUntil, "disabled shake on section entry")
    preview:PlayShake(8, false)
    assert(preview.shakeUntil, "strength audition disabled")
    preview:SetRowOffset(3)
    assert(M.PlayCastbarPreviewInterrupt())
    local _, _, _, x = preview.castRow:GetPoint()
    assert(preview.interruptUntil and not preview.shakeUntil and x == 0, "disabled replay moved the bar")
    action.set(true)
    Settle()
    assert(M.PlayCastbarPreviewInterrupt() and preview.shakeUntil, "enabled shake did not start")
    action.set(setting)
    Settle()
end)
Case("castbar", function()
    Edit("uf_player", "menu2.uf_player.unit.castbar.height", 29,
        function() return assert(ns.Castbars.Frames.Get("player"), "no live castbar"):GetHeight() end, 29)
end)
if M.SupportsFrameScope("focus") then
    Case("focus-tracker-history", function()
        local function Toggle(key)
            Rows.Show(mw, "focus", "general." .. key):Click("LeftButton")
            Settle()
        end
        M.ClearHistory()
        Toggle("enableFocusKickIcon")
        for _, enabled in ipairs({ false, true }) do
            Toggle("showFocusCastTime")
            local _, _, ui = Rows.Show(mw, "focus", "general.enableFocusKickIcon")
            local action = M.GlobalPage.EditorCastbarActions(ui, "Focus kick")[1]
            assert(action.enabled() and not action.active())
            action.click()
            Settle()
            local preview
            for _, frame in ipairs(mw.world.widgets.frames) do
                if frame:GetName() == "MSUF_FocusKickPreviewFrame" then preview = frame break end
            end
            local text, timer = assert(preview).timeText, preview._msufFakeTimerAG
            local function CheckTime(expected)
                assert(env.MSUF_DB.general.showFocusCastTime == expected, "history missed the focus time switch")
                assert(action.active() and preview:IsVisible(), "history closed the tracker preview")
                assert(text:IsVisible() == expected and timer:IsPlaying() == expected, "tracker preview missed the restored time switch")
                assert(text:GetText() == (expected and "5.0" or ""), "tracker preview kept stale time text")
            end
            local function Restore(name, expected)
                local button = M.historyControls[name]
                assert(button:IsVisible() and button:IsEnabled())
                button:Click("LeftButton")
                Settle()
                CheckTime(expected)
            end
            CheckTime(enabled)
            Restore("undo", not enabled)
            Restore("redo", enabled)
            action.click()
            Settle()
            assert(not preview:IsShown() and not timer:IsPlaying())
        end
        Toggle("enableFocusKickIcon")
        M.ClearHistory()
    end)
end
Case("fonts", function()
    local _, show = Widget("uf_player", "menu2.uf_player.unit.text.name.show")
    show.set(true)
    Settle()
    Edit("uf_player", "menu2.uf_player.unit.text.name.size", 19, function()
        local text = assert(player.nameText or player.Name or player.name, "no name font string")
        local _, size = text:GetFont()
        return size
    end, 19)
end)
Case("group", function()
    -- For an enabled group the selection bar owns W/H. Exercise the real
    -- input and its own history step instead of a hidden inspector slider.
    local ui = Rows.Open(mw, "party", "Member frame")
    local function Resize(field, axis, read, value)
        local part, row = Rows.Find(ui, function(s) return s.control == "menu2.gf_layout.group.field." .. field end)
        assert(row and row.savedKey == "gf_party." .. field and ui.mod.adapter.PreviewField(ui, part, row))
        assert(ui:Reveal("party", part.key, row))
        Settle()
        local edit = assert(ui.groupBox._msuf2SelectionBar["edit" .. axis])
        local before = read(group)
        assert(edit:IsVisible() and edit:IsEnabled() and before ~= value)
        M.ClearHistory()
        MenuWorld.FireScript(edit, "OnEditFocusGained")
        edit:SetText(tostring(value))
        MenuWorld.FireScript(edit, "OnEnterPressed")
        Settle()
        assert(read(group) == value, axis .. " did not resize the live group")
        assert(M.Undo(), "group size edit has no history")
        Settle()
        assert(read(group) == before, "undo did not restore the live group " .. field)
    end
    Resize("width", "W", group.GetWidth, 167)
    Resize("height", "H", group.GetHeight, 57)
end)
Case("group-dispel-offset", function()
    local ui = Rows.Open(mw, "party", "Dispel Symbol")
    local box = ui.groupBox
    local handle = assert(box._handles.dispelSymbol)
    local limit = ns.Client.IsClassic and 4096 or 256
    local function Check(x, y, renderedX, renderedY)
        Settle()
        local conf = GF.GetConf("party")
        assert(conf.dispelSymbolX == x and conf.dispelSymbolY == y,
            ("expected stored symbol %g,%g, got %g,%g"):format(x, y, conf.dispelSymbolX, conf.dispelSymbolY))
        local engine = box._msufGFScene.scene.engineConfig
        local symbol = ns.Client.IsClassic and engine.visual.symbol or engine.sensors.dispelSymbol
        local point = handle._msufEngineGeometry.points[1]
        x, y = renderedX or x, renderedY or y
        assert(symbol.x == x and symbol.y == y and point[4] == x and point[5] == y, "symbol origin mismatch")
        if not ns.Client.IsClassic then
            for _, slot in ipairs(symbol.slots) do
                local grid = slot.pixelLane.fixedIconGrid
                assert(grid.x == x and grid.y == y)
            end
        end
    end
    local part = assert(ui.partByKey["Dispel Symbol"])
    assert(ui.mod.adapter.SetPresence(part, "party", true))
    Check(0, 0)
    assert(M.PreviewSelectionBar.SelectHandle(box, handle))
    assert(box:NudgeHandleExact("dispelSymbol", limit - 1, -limit))
    Check(limit - 1, -limit)
    MenuWorld.FireScript(box, "OnKeyDown", "RIGHT")
    Check(limit, -limit)
    M.ClearHistory()
    MenuWorld.FireScript(box, "OnKeyDown", "RIGHT")
    Check(limit, -limit)
    assert(not box:NudgeHandleExact("dispelSymbol", -1, -1) and not M.Undo())
    MenuWorld.FireScript(box, "OnKeyDown", "LEFT")
    Check(limit - 1, -limit)
    assert(M.Undo())
    Check(limit, -limit)
    local conf = GF.GetConf("party")
    conf.dispelSymbolX = limit + 20
    box:Refresh("SETTINGS")
    Settle()
    assert(box:NudgeHandleExact("dispelSymbol", -1, 1))
    Check(limit - 1, 1 - limit)
    MenuWorld.FireScript(handle, "OnMouseDown", "LeftButton")
    cursorX, cursorY = 400, 300
    local startX, startY, zoom = handle._dragStartX, handle._dragStartY, handle._previewWriteScale
    MenuWorld.FireScript(box._dragFrame, "OnUpdate", 0)
    local _, _, _, x, y = handle:GetPoint(1)
    assert(math.abs(x - startX - zoom) < 0.001 and math.abs(y - startY + zoom) < 0.001, "drag left symbol bounds")
    MenuWorld.FireScript(handle, "OnMouseUp", "LeftButton")
    cursorX, cursorY = 300, 400
    Check(limit, -limit)
    GF.GetConf("party").dispelSymbolY = -limit - 30
    MenuWorld.FireScript(box._msuf2SelectionBar.resetButton, "OnClick", "LeftButton")
    Check(0, 0)

    -- Recompile a fractional saved origin through the actual anchor setter.
    local _, row = Rows.Find(ui, "gf_party.dispelSymbolAnchor")
    local anchor = assert(M.EditorSpecs.Access(assert(row), "gf_party"))
    local function LoadOffset(value, point)
        GF.GetConf("party").dispelSymbolX = value
        anchor.write(point)
        Settle()
        box:Refresh("SETTINGS")
        Settle()
        assert(M.PreviewSelectionBar.SelectHandle(box, handle))
        M.ClearHistory()
    end
    local half = ns.Client.IsClassic and -1 or 0
    LoadOffset(-0.5, "BOTTOMLEFT")
    Check(-0.5, 0, half)
    MenuWorld.FireScript(box._msuf2SelectionBar.resetButton, "OnClick", "LeftButton")
    Check(0, 0)
    assert(M.Undo(), "fractional reset has no undo")
    Check(-0.5, 0, half)
    assert(box:NudgeHandleExact("dispelSymbol", 1, 0))
    Check(half + 1, 0)
    LoadOffset(-limit + 0.5, "TOPRIGHT")
    local origin = ns.Client.IsClassic and -limit or 1 - limit
    Check(-limit + 0.5, 0, origin)
    MenuWorld.FireScript(box, "OnKeyDown", "RIGHT")
    Check(origin + 1, 0)
    MenuWorld.FireScript(box._msuf2SelectionBar.resetButton, "OnClick", "LeftButton")
    Check(0, 0)
    assert(ui.mod.adapter.SetPresence(part, "party", false))
    Settle()
end)
Case("colors", function()
    -- The schema setter's colour mode changes the live health paint.
    local _, command = Widget("uf_player", "menu2.uf_player.unit.basics.health_color_mode")
    local prior = command.get()
    M.ClearHistory()
    local before = { Health(player):GetStatusBarColor() }
    assert(M.BeginHistoryTransaction("color", "release", nil))
    command.set(player.MSUFSpec.health.mode == "dark" and "class" or "dark")
    M.CommitHistoryTransaction()
    Settle()
    local after = { Health(player):GetStatusBarColor() }
    assert(after[1] ~= before[1] or after[2] ~= before[2] or after[3] ~= before[3], "health color sink did not change")
    assert(M.Undo())
    Settle()
    local restored = { Health(player):GetStatusBarColor() }
    assert(restored[1] == before[1] and restored[2] == before[2] and restored[3] == before[3], "undo lost health color")
end)
Case("aura-fonts", function()
    local auras, rows = ns.MSUF_Auras3, {}
    M.EditorSpecs.CollectAuraFonts(rows)
    local countdown, stacks = assert(rows[1]), assert(rows[2])
    local prefix = "menu2.auras3_styling.auras.style.appearance.countdown-text."
    local function Fields(row)
        row:read("GLOBAL")
        local fields = {}
        for _, field in ipairs(row:fields()) do fields[field.id] = field end
        return fields
    end
    -- The All frames setter and Undo change the very same value read by Global Font.
    Edit("auras3_styling", prefix .. "rendering", "SHARP", function()
        return Fields(countdown).Rendering.get()
    end, "SHARP")
    local initial = not ns.Client.IsClassic and auras.GetNativeVisualInputs()
    local other = Fields(stacks).Rendering.get()
    local values = { Outline = "THICKOUTLINE", Rendering = "SHARP", Shadow = true, ShadowOpacity = .65, ShadowDistance = 2 }
    local old = {}
    for _, key in ipairs({ "Rendering", "Outline", "Shadow", "ShadowOpacity", "ShadowDistance" }) do
        local field = Fields(countdown)[key]
        old[key] = field.linked and "" or field.get()
        field.set(values[key])
    end
    local color = countdown:colors()[1]
    local saved = color.captureState()
    color.set(.25, .75, .5)
    Settle()
    assert(Fields(stacks).Rendering.get() == other, "changing countdown changed the stack font")
    assert(Fields(countdown).ShadowDistance.get() == 2 and countdown.ownColors)
    local _, read = Widget("auras3_styling", prefix .. "outline")
    assert(read.get() == "THICKOUTLINE", "native aura outline is stale after a Global Font edit")
    local fs = player:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if initial then
        local current = auras.GetNativeVisualInputs()
        assert(current.token ~= initial.token, "new countdown style reused a stale native visual signature")
        auras.ApplyAuraBarFont(fs, 13, { _msufA3NativeVisualInputs = current }, "countdownText")
    else
        auras.ApplyAuraTextFont(fs, 13, auras.GetAuraFontInputs().countdownText)
    end
    local _, size, flags = fs:GetFont()
    local r, g, b = fs:GetTextColor()
    assert(size == 13 and flags == "THICKOUTLINE,MONOCHROME" and r == .25 and g == .75 and b == .5)
    assert(fs:GetShadowOffset() == 2 and select(4, fs:GetShadowColor()) == .65)
    Fields(countdown).Rendering.set("SLUG")
    local slug = Fields(countdown)
    assert(slug.Shadow.enabled() and not slug.Shadow.get() and not slug.ShadowDistance and not slug.ShadowOpacity
        and slug.Outline.get() == "OUTLINE")
    local toggle = Widget("auras3_styling", prefix .. "shadow")
    assert(toggle._msuf2SwitchKnob and not toggle:GetChecked() and slug.Shadow.kind == "toggle")
    MenuWorld.FireScript(toggle, "OnClick", "LeftButton")
    assert(M.Widgets.IsDropdownOpen(toggle) and slug.Rendering.get() == "SLUG", "aura shadow silently changed the renderer")
    toggle._msuf2DropdownListSelect("SMOOTH")
    M.Widgets.CloseDropdown()
    Settle()
    assert(slug.Shadow.get() and slug.Rendering.get() == "SMOOTH" and Fields(countdown).ShadowDistance.get() == 2,
        "aura shadow and rendering were not restored together")
    if initial then
        -- A parked native lane keeps its original immutable paint instructions.
        auras.ApplyAuraBarFont(fs, 13, { _msufA3NativeVisualInputs = initial }, "countdownText")
        assert(select(3, fs:GetFont()) == initial.countdownText.flags and fs:GetTextColor() == initial.countdownText.r)
    end
    color.restoreState(saved)
    for _, key in ipairs({ "Outline", "ShadowOpacity", "ShadowDistance", "Shadow", "Rendering" }) do Fields(countdown)[key].set(old[key]) end
    fs:Hide()
    Settle()
    if initial then assert(auras.GetNativeVisualSignature() == initial.token, "aura font reset changed the effective baseline") end
    M.ClearHistory()
end)
Case("purge-color", function()
    -- On Retail the Purge border is an aura sensor with its colour painted in. A colour written without the picker, as Reset
    -- Bar Colors does, reaches it at once and leaves the other aura containers alone.
    if ns.Client.IsClassic then return end
    local A3, general, target = ns.MSUF_Auras3, env.MSUF_DB.general, assert(ns.UF.GetFrame("target"))
    local mode = general.purgeOutlineMode
    general.purgeOutlineMode = 1
    M.RequestUnitDomains("target", "TEST", { auras = true })
    Settle()
    local style = A3.GetNativeVisualSignature()
    for _, color in ipairs({ { 0, 0, 1 }, { 0, 1, 0 }, {} }) do
        for i, channel in ipairs({ "R", "G", "B" }) do
            general["hlPurgeColor" .. channel], general["purgeBorderColor" .. channel] = color[i], color[i]
        end
        M.ApplyService.RequestColors("MSUF2_COLORS")
        Settle()
        local sensor = assert(target.Auras._msufA3Config.sensors.purgeBorder, "Target has no Purge sensor")
        local shown = ("%.2f %.2f %.2f"):format(sensor.r, sensor.g, sensor.b)
        local want = ("%.2f %.2f %.2f"):format(color[1] or 1, color[2] or 0.85, color[3] or 0)
        assert(shown == want, "the live Purge border has the colour " .. shown .. " instead of " .. want)
    end
    assert(A3.GetNativeVisualSignature() == style, "the Purge colour rebuilt every aura container")
    general.purgeOutlineMode = mode
    M.RequestUnitDomains("target", "TEST", { auras = true })
    Settle()
end)
Case("background-tint-warning", function()
    assert(mw:Select("opt_colors"))
    M.ColorsSetPainterCategory("unit")
    Settle()
    local body = assert(M.cache.opt_colors.sections.colors_background)
    local entry = assert(body._msuf2CollapsibleEntry)
    local header, general = entry.header, env.MSUF_DB.general
    local motion = general.reduceMotion
    general.reduceMotion = true
    local function Width(width)
        header:SetWidth(width)
        MenuWorld.FireScript(header, "OnSizeChanged", width, header:GetHeight())
        Settle()
    end
    local function Toggle(open)
        MenuWorld.FireScript(header, "OnClick", "LeftButton")
        Settle()
        assert(entry.open == open and body:IsShown() == open, "background section failed to toggle")
    end
    Width(760)
    Toggle(true)
    local swatch, warning
    for _, child in ipairs({ body:GetChildren() }) do
        if child._msuf2ColorLabel == "Bar background tint" then swatch = child end
    end
    for _, region in ipairs({ body:GetRegions() }) do
        if (region:GetText() or ""):find("Background opacity is set to 0%.", 1, true) then warning = region end
    end
    assert(swatch and warning and not warning:IsShown(), "expected tint control and hidden warning")
    local r, g, b = swatch:GetRGB()
    local alpha = swatch._msuf2GetColorOpacity()
    assert(alpha > 0)
    swatch._msuf2OnColorChanged(r, g, b, 0)
    Settle()
    local summary = assert(entry._msuf2UXSummary, "zero opacity produced no summary")
    assert(warning:IsShown() and not summary:IsShown() and summary:GetWidth() >= 110, "expected body warning only")
    Toggle(false)
    assert(summary:IsShown() and header:GetWidth() == 760, "fold lost the zero-opacity warning without a resize")
    Width(260)
    assert(not summary:IsShown(), "narrow header must omit the summary")
    Width(761)
    assert(summary:IsShown(), "wide header did not recover its summary")
    Toggle(true)
    assert(not summary:IsShown() and warning:IsShown(), "reopening duplicated the zero-opacity warning")
    swatch._msuf2OnColorChanged(r, g, b, alpha)
    Settle()
    Toggle(false)
    assert(not summary:IsShown() and not warning:IsShown(), "positive opacity retained a warning")
    general.reduceMotion = motion
end)
Case("color-drag", function()
    -- A color drag writes on every tick: the ticks of one frame end in one all-unit refresh, and the live border then has the last color.
    -- The dots of its section set this color and the editor lists no row for it: the drag runs on the dots' swatch, as the picker's does.
    local ui = Rows.Open(mw, "all frames")
    local part, row = Rows.Find(ui, function(candidate) return candidate.control == "menu2.opt.bars.global.outline.color" end)
    assert(ui:Reveal("all frames", part.key, row), "the editor did not reveal the bar outline color")
    mw:RunTimers()
    local dots = assert(ui.colorDots and ui.colorDots[row], "no dots set the bar outline color")
    local offered = M.EditorRows.InPalette(ui, dots.dots.colors)
    assert(offered[row], "the dots do not set the bar outline color")
    local owners, swatch, openPicker = nil, nil, M.Widgets.OpenColorContextPicker
    M.Widgets.OpenColorContextPicker = function(_, opened, _, initial) owners, swatch = opened, initial end
    MenuWorld.FireScript(dots, "OnClick", "LeftButton")
    M.Widgets.OpenColorContextPicker = openPicker
    assert(owners and #owners == #offered, "the dots did not open one swatch per color they set")
    assert(swatch and swatch._msuf2ColorLabel == (offered[row].decl.colorLabel or row.label), "the picker did not start on the bar outline color")
    local r, g, b = swatch:GetRGB()
    local compiles, compile = 0, ns.UF.Config.Refresh
    ns.UF.Config.Refresh = function(...) compiles = compiles + 1 return compile(...) end
    for tick = 1, 5 do
        swatch:SetRGB(tick / 10, 0.5, 0.25)
        swatch._msuf2OnColorChanged(tick / 10, 0.5, 0.25)
    end
    assert(compiles == 0, "a color tick refreshed every unit before its frame ended")
    Settle()
    ns.UF.Config.Refresh = compile
    assert(compiles == 1, "5 color ticks of one frame ended in " .. compiles .. " all-unit refreshes")
    assert(player._msufBorderR == 0.5 and player._msufBorderG == 0.5 and player._msufBorderB == 0.25,
        "the live border does not have the last color: " .. tostring(player._msufBorderR) .. " " .. tostring(player._msufBorderG))
    swatch:SetRGB(r, g, b)
    swatch._msuf2OnColorChanged(r, g, b)
    Settle()
end)
Case("row-undo", function()
    -- Undo and Redo of a row's own step repaint the live frames as the row did. Edit's named transaction repaints everything instead.
    local ui, target = Rows.Open(mw, "all frames"), assert(ns.UF.GetFrame("target"))
    local function Access(id, scope)
        scope = scope or "all frames"
        if scope ~= ui.scope then ui = Rows.Open(mw, scope) end
        local _, row = Rows.Find(ui, function(candidate)
            return candidate.savedKey == id or candidate.control == "menu2.opt.bars.global." .. id
        end)
        return M.EditorSpecs.RowAccess(row, M.EditorSpecs.ScopeOf(ui, row)), row
    end
    local function Follows(id, painted, value, scope)
        local access, row = Access(id, scope)
        local before = painted()
        M.ClearHistory()
        access.write(value or not access.get())
        Settle()
        local after = painted()
        assert(after ~= before, row.label .. " did not reach the live frame")
        for _, step in ipairs({ { "Undo", before }, { "Redo", after }, { "Undo", before } }) do
            assert(M[step[1]](), step[1] .. " refused")
            Settle()
            assert(painted() == step[2], step[1] .. " of " .. row.label .. " did not reach the live frame")
        end
    end
    Follows("gloss.health.enabled", function() return player.hpGloss ~= nil and player.hpGloss.upper:IsShown() end)
    Follows("gloss.power.enabled", function() return player.powerGloss ~= nil and player.powerGloss.upper:IsShown() end)
    if ns.Client.Family == "Mainline" then
        local function HealthLoss(frame)
            return function()
                return frame.tempMaxHealthBar ~= nil and frame:IsEventRegistered("UNIT_MAX_HEALTH_MODIFIERS_CHANGED")
            end
        end
        Follows("temp.max.health.enabled", HealthLoss(player))
        assert(M.Redo(), "Redo refused")
        Settle()
        -- A new profile stores this switch as off on every frame. Off on Target alone then changes only the mark that Target owns it.
        env.MSUF_DB.target.tempMaxHealthEnabled = false
        Follows("temp.max.health.enabled", HealthLoss(target), nil, "target")
        -- The switch for the whole frame puts that stored value to use as well.
        M.ClearHistory()
        Access("scope.override.enabled", "target").write(true)
        Settle()
        for _, step in ipairs({ { "Undo", true }, { "Redo", false }, { "Undo", true } }) do
            assert(M[step[1]](), step[1] .. " refused")
            Settle()
            assert(HealthLoss(target)() == step[2], step[1] .. " of Target's own bar settings did not repaint the live frame")
        end
        Access("temp.max.health.enabled").write(false)
        Settle()
    end
    -- The shaped outline of a slanted frame replaces the four square edges.
    Follows("slanted.enabled", function() return player.MSUFBorderEdges.top:IsShown() end)
    -- The aura sensor of the live Target frame looks for purgeable buffs while the Purge border is on.
    Follows("highlight.border.mode.purge.outline.mode", function()
        if ns.Client.IsClassic then return target._msufA3State.config.purgeEnabled end
        return #target.Auras._msufA3Config.neutralSensorRoot.sensors
    end, 1)
    if not ns.Client.IsClassic then
        -- The Dispel border is an aura container on Retail. Without a thickness of its own it is as wide as the outline.
        Follows("outline.thickness", function() return target.Auras._msufA3Config.sensors.dispelBorder.thickness end, 6)
    end
    local _, aggroTest = Widget("opt_bars", "menu2.opt.bars.global.highlight.preview.aggro")
    aggroTest.set(true)
    Settle()
    Follows("highlight.border.thickness", function() return player._msufBorderVisualThickness end, 9)
    aggroTest.set(false)
    Settle()
    -- One switch for the icons of every frame; its row sits on the page of one unit. The icon preview shows a chosen symbol.
    for _, unit in ipairs({ "player", "target" }) do
        env.MSUF_DB[unit].stateIconsTestMode, env.MSUF_DB[unit].combatStateIndicatorSymbol = true, "weapon_swords_crossed"
        M.RequestUnitDomains(unit, "TEST")
    end
    Settle()
    Follows("general.statusIconsUseMidnightStyle", function()
        return player.combatStateIndicatorIcon:GetTexture() .. " " .. target.combatStateIndicatorIcon:GetTexture()
    end)
    if ns.Client.HostsCooldownManager then
        -- The cooldown anchor places every frame that has no anchor of its own, whichever unit's page it was changed on.
        local viewer = env.CreateFrame("Frame", "EssentialCooldownViewer", env.UIParent)
        viewer:SetSize(300, 40)
        viewer:SetPoint("CENTER", env.UIParent, "CENTER", 0, -200)
        env.EssentialCooldownViewer = viewer
        local function Places()
            local places = {}
            for i, unit in ipairs({ "player", "target", "focus", "pet" }) do
                local point, anchor, relative, x, y = ns.UF.GetFrame(unit):GetPoint()
                places[i] = table.concat({ point, anchor == env.UIParent and "screen" or "cooldowns", relative, x, y }, " ")
            end
            return table.concat(places, "; ")
        end
        Follows("general.anchorToCooldown", Places, nil, "player")
        local general = env.MSUF_DB.general
        assert(M.Redo() and general.anchorToCooldown == true, "the frames do not follow the cooldowns")
        Settle()
        Follows("general.cooldownAnchorPosition", Places, "TOP", "target")
        assert(M.Redo() and general.cooldownAnchorPosition == "TOP", "the cooldown alignment is not Above")
        Settle()
        Follows("general.cooldownAnchorLayoutY", Places, -100, "target")
        ns.SetCooldownAnchorEnabled(false, false)
        Settle()
        -- A width mode edit, Undo and Redo must only resize the selected bar.
        local units = { "player", "target", "focus" }
        local function Detach(on)
            env.MSUF_DB.player.detachedPowerBarSyncClassPower = not on
            for i, unit in ipairs(units) do
                env.MSUF_DB[unit].powerBarDetached = on
                env.MSUF_DB[unit].detachedPowerBarWidth = on and (150 + i) or nil
                M.RequestUnitDomains(unit, "TEST", { power = true })
            end
            Settle()
        end
        Detach(true)
        for _, edited in ipairs(units) do
            local owner = edited == "player" and "bars" or edited
            Follows(owner .. ".detachedPowerBarWidthMode", function()
                for i, unit in ipairs(units) do
                    if unit ~= edited then
                        local width = ns.UF.GetFrame(unit).targetPowerBar:GetWidth()
                        assert(width == 150 + i, ("%s width changed to %g when editing %s"):format(unit, width, edited))
                    end
                end
                local width = ns.UF.GetFrame(edited).targetPowerBar:GetWidth()
                if env.MSUF_DB[owner].detachedPowerBarWidthMode == "cooldown" then
                    assert(width == viewer:GetWidth(), edited .. " did not follow Essential Cooldowns")
                end
                return width
            end, "cooldown", edited)
        end
        local utility = env.CreateFrame("Frame", "UtilityCooldownViewer", env.UIParent)
        utility:SetSize(213, 30)
        env.UtilityCooldownViewer = utility
        local playerMode = Access("bars.detachedPowerBarWidthMode", "player")
        playerMode.write("cooldown")
        Settle()
        Rows.Show(mw, "target", "target.detachedPowerBarWidthMode")
        local targetWidth = Access("target.detachedPowerBarWidth", "target")
        assert(targetWidth.enabled(), "Player width mode locked Target's manual width")
        local targetMode = Access("target.detachedPowerBarWidthMode", "target")
        targetMode.write("utility")
        Settle()
        assert(not targetWidth.enabled(), "Target's own viewer did not lock manual width")
        utility:SetWidth(231)
        assert(utility.scripts.OnSizeChanged, "Target's viewer was not observed")(utility)
        Settle()
        assert(player.targetPowerBar:GetWidth() == 300 and target.targetPowerBar:GetWidth() == 231
            and ns.UF.GetFrame("focus").targetPowerBar:GetWidth() == 153, "viewer resize crossed unit boundaries")
        targetMode.write("manual")
        playerMode.write("manual")
        Settle()
        assert(targetWidth.enabled() and target.targetPowerBar:GetWidth() == 152, "Target lost its saved manual width")
        Detach(false)
    end
    -- The class resources draw their copy on the Target frame, not the Target frame itself.
    assert(ns.Require("MSUF_ClassPower_Apply", "release apply")({ full = true }), "class resources refused to start")
    local resource
    for _, frame in ipairs(h.world.widgets.frames) do
        if frame:GetName() == "MSUF_ClassPowerContainer" then resource = frame end
    end
    local function Copy()
        local copy = rawget(resource, "_cpTarget")
        if not (copy and copy:IsShown()) then return "hidden" end
        local _, _, _, x, y = copy:GetPoint()
        return table.concat({ copy:GetWidth(), copy:GetHeight(), x, y }, " ")
    end
    Follows("bars.showTargetClassPower", Copy, nil, "target")
    assert(M.Redo(), "Redo refused")
    Settle()
    for i, key in ipairs({ "Width", "Height", "OffsetX", "OffsetY" }) do
        Follows("bars.targetClassPower" .. key, Copy, i * 10, "target")
    end
end)
Case("independent-power-width", function()
    -- Reset and Quick Setup change the Player source only, even after a full recompile.
    if not ns.Client.HostsCooldownManager then return end
    local db, create, units = env.MSUF_DB, ns.MSUF_CreateFactoryDefaultProfile, { "player", "target", "focus" }
    local factory = M.DeepCopy(db)
    assert(M.Looks.Classify("unit", "detachedPowerBarWidthMode") == "keep", "changing looks would reset a unit's width mode")
    local copy = M.DeepCopy(db)
    copy.bars.detachedPowerBarWidthMode = "cooldown"
    copy.target.detachedPowerBarWidthMode = "utility"
    assert(M.UnitPage.CopyUnitInto(copy, "target", "focus", { power = true }))
    assert(copy.focus.detachedPowerBarWidthMode == "utility" and copy.bars.detachedPowerBarWidthMode == "cooldown",
        "copying Target power to Focus did not preserve the selected sources")
    assert(M.UnitPage.CopyUnitInto(copy, "player", "target", { power = true }))
    assert(copy.target.detachedPowerBarWidthMode == "cooldown", "Player power copy lost its viewer")
    copy.focus.detachedPowerBarWidthMode = nil
    assert(M.UnitPage.CopyUnitInto(copy, "focus", "player", { power = true }))
    assert(not copy.bars.detachedPowerBarWidthMode, "manual power copy left Player on a viewer")
    ns.MSUF_CreateFactoryDefaultProfile = function() return M.DeepCopy(factory) end
    local function Detach(on, width)
        for _, unit in ipairs(units) do
            db[unit].powerBarDetached, db[unit].detachedPowerBarWidth = on, width
            M.RequestUnitDomains(unit, "TEST", { power = true })
        end
    end
    local function Widths(expected, when)
        Settle()
        for i = 2, 3 do
            local width = ns.UF.GetFrame(units[i]).targetPowerBar:GetWidth()
            assert(width == expected, ("the detached power bar of %s is %s wide after %s, expected %s"):format(units[i], width, when, expected))
        end
    end
    Detach(true, 150)
    Widths(150, "detaching it")
    db.bars.detachedPowerBarWidthMode = "cooldown"
    M.ClassPowerPageParts.ApplyDetachedPowerSource()
    ns.UF.Config.Refresh()
    assert(ns.UF.Apply("target") and ns.UF.Apply("focus"))
    Widths(150, "Player width mode Essential Cooldowns")
    M.ClearHistory()
    M.ClassPowerWorkspace.ResetToDefaults("power")
    Widths(150, "Reset detached power bar")
    local origPrompt, quickText = M.ShowPrompt, nil
    local origCP = env.MSUF_ClassPowerContainer
    local cpStub = origCP or { IsShown = function() return false end }
    local prevHidden, prevShown = cpStub._msufOocHidden, cpStub.IsShown and cpStub:IsShown()
    if cpStub.Hide then cpStub:Hide() end
    cpStub._msufOocHidden = true
    env.MSUF_ClassPowerContainer = cpStub
    M.ShowPrompt = function(key, opts)
        if key == "MSUF2_CLASSPOWER_QUICK_RESULT" and opts then quickText = opts.text end
        return origPrompt(key, opts)
    end
    ns.Require("MSUF2_ClassPowerQuickSetup", "release apply")()
    M.ShowPrompt = origPrompt
    cpStub._msufOocHidden = prevHidden
    if prevShown and cpStub.Show then cpStub:Show() end
    env.MSUF_ClassPowerContainer = origCP
    assert(type(quickText) == "string" and quickText:find("Class Power is now positioned", 1, true),
        "OOC-hidden ClassPower must count as visible in Quick Setup (got: " .. tostring(quickText) .. ")")
    M.HidePrompt("MSUF2_CLASSPOWER_QUICK_RESULT")
    Widths(150, "Quick Setup: Class Bar")
    assert(M.Undo() and M.Undo(), "Undo refused")
    ns.MSUF_CreateFactoryDefaultProfile, db.bars.detachedPowerBarWidthMode = create, nil
    Detach(false, nil)
    Settle()
end)
Case("all-frames-look", function()
    -- Set in All frames on Player's own value, and the reset of all own bar values, repaint the live frames that follow All frames.
    local g, target = env.MSUF_DB.general, assert(ns.UF.GetFrame("target"))
    local function Gradient(frame)
        for _, texture in pairs(frame.hpGradients or {}) do
            if type(texture) == "table" and texture.IsShown and texture:IsShown() then return true end
        end
        return false
    end
    local function Gloss(frame) return frame.hpGloss ~= nil and frame.hpGloss.upper:IsShown() end
    local function Loss(frame) return select(4, frame.tempMaxHealthBar:GetStatusBarColor()) end
    local looks = { { "gradient.enable.gradient", "enableGradient", true, Gradient }, { "gloss.health.enabled", "healthGlossEnabled", true, Gloss } }
    if ns.Client.Family == "Mainline" then
        g.tempMaxHealthEnabled, g.tempMaxHealthOpacity = true, 1
        M.RequestGeneralDomains("TEST", { applyAll = false, visual = true })
        Settle()
        looks[3] = { "temp.max.health.opacity", "tempMaxHealthOpacity", .35, Loss }
    end
    for _, look in ipairs(looks) do
        local id, field, value, painted = "menu2.opt.bars.global." .. look[1], look[2], look[3], look[4]
        local before = painted(target)
        assert(before ~= value and painted(player) == before, "the fixture already shows " .. field)
        local _, row, ui = Rows.Show(mw, "player", function(candidate) return candidate.control == id end)
        ui.unitEditorWidgets[row.key]._msuf2CommandAction.set(value)
        Settle()
        assert(painted(player) == value and painted(target) == before, field .. ": Player's own value reached another frame")
        local holder = assert(ui.currentRows.widgets[row.key])
        if not holder.styleApplyAll:IsShown() then MenuWorld.FireScript(holder.styleDefault, "OnClick", "RightButton") end
        MenuWorld.FireScript(holder.styleApplyAll, "OnClick", "LeftButton")
        Settle()
        assert(g[field] == value and painted(player) == value and painted(target) == value, field .. ": Set in All frames did not paint Target")
        Rows.Show(mw, "player", function(candidate) return candidate.control == id end)
        ui.unitEditorWidgets[row.key]._msuf2CommandAction.set(before)
        Settle()
        assert(painted(player) == before, field .. ": Player did not take its own value")
        M.GlobalBarsParts.ResetScopeOverrides(ui.ctx)
        Settle()
        assert(painted(player) == value, field .. ": the reset left Player's old look")
    end
end)
Case("priority-look", function()
    -- Undo, Redo and a copied look reach the pinned frames on screen, whatever group the menu remembers.
    local conf, remembered = GF.GetPriorityConf(), M.gfScope
    local enabled, texture = conf.enabled, env.MSUF_DB.player.healthBarTexture
    conf.enabled = true
    assert(GF.TogglePriorityUnit("party1"))
    Settle()
    local function Shown() return Health(assert(GF.headers.priority:GetAttribute("child1"), "no pinned frame")):GetStatusBarTexture():GetTexture() end
    local function Saved() return GF.CompileSpec(GF.GetPriorityBaseKind(), { _msufGFPriorityFrame = true }, "party1").texture end
    local function Follows(when, before)
        Settle()
        assert(Shown() == Saved(), "the pinned frame kept its old texture after " .. when)
        assert((Shown() == before) == (when == "Undo"), when .. " changed nothing")
    end
    M.gfScope = "raid"
    local before, widget = Shown(), Rows.Show(mw, "priority", "gf_priority.barTexture")
    M.ClearHistory()
    widget._msuf2OnValueChanged("Blizzard")
    Follows("the pick", before)
    assert(M.Undo(), "Undo refused")
    Follows("Undo", before)
    assert(M.Redo(), "Redo refused")
    Follows("Redo", before)
    assert(M.Undo(), "Undo refused")
    Settle()
    -- A step that only moves the pinned frames repaints nobody.
    local spacing, revision = conf.spacing, GF.priorityAppearanceRevision
    M.CaptureHistory("Frame spacing", "test:gf_priority:spacing", function() conf.spacing = (spacing or 0) + 9 return true end, "gf_priority.spacing")
    assert(M.Undo(), "Undo refused")
    Settle()
    assert(conf.spacing == spacing, "Undo kept the new spacing")
    M.GroupPage.CopyPrioritySettings("party", "priority", { general = true })
    Settle()
    assert(GF.priorityAppearanceRevision == revision, "a layout step repainted the group")
    conf.spacing = spacing
    env.MSUF_DB.player.healthBarTexture = "Blizzard"
    M.CopyPlan.Run({ { "player", "priority" } }, {}, "Copy")
    Follows("the copy from Player", before)
    conf.barTexture, env.MSUF_DB.player.healthBarTexture, conf.enabled, M.gfScope = nil, texture, enabled, remembered
    GF.TogglePriorityUnit("party1")
    GF.RebuildAll()
    Settle()
end)
Case("reset-bars-and-fonts", function()
    -- A color mode and a background of a frame's own are bar values too: the button of All frames takes them back. One color for
    -- every frame: the paint then says whose color it is, whatever the unit.
    local g = env.MSUF_DB.general
    local mode = g.barMode
    local function AllFrames(value)
        g.barMode = value
        M.RequestGeneralDomains("TEST", { applyAll = false, colors = true })
        Settle()
    end
    AllFrames("unified")
    local function Look()
        local parts = {}
        for _, frame in ipairs({ player, group }) do
            parts[#parts + 1] = ("%.2f %.2f %.2f"):format(Health(frame):GetStatusBarColor())
            parts[#parts + 1] = ("%.2f %.2f %.2f"):format(assert(frame.hpBarBG, "no health background"):GetVertexColor())
            local health = frame.MSUFSpec.health
            parts[#parts + 1] = tostring(health.backgroundFillMode)
            parts[#parts + 1] = tostring(frame.MSUFSpec.power.texture) .. " " .. tostring(frame.MSUFSpec.power.backgroundTexture)
            parts[#parts + 1] = ("%.2f %.2f %.2f"):format(health.gradientMidR, health.gradientMidG, health.gradientMidB)
            parts[#parts + 1] = ("%.2f %.2f %.2f"):format(health.gradientHighR, health.gradientHighG, health.gradientHighB)
        end
        return table.concat(parts, "/")
    end
    local function Command()
        local ui = Rows.Open(mw, "all frames")
        return ui.mod.adapter.HeaderAction("all frames", ui)
    end
    local function Row(scope, key, value) Rows.Show(mw, scope, scope == "party" and "gf_party." .. key or scope .. "." .. key)._msuf2CommandAction.set(value) end
    local function Background()
        local ui = Rows.Open(mw, "player")
        for _, color in ipairs(M.EditorSpecs.Palette(ui.partByKey["Whole frame"])({ unit = "player", ui = ui }).frame.getTargets()) do
            if tostring(color.label):find(M.Tr("Background Color"), 1, true) then return color.setRGB(.6, .1, .1) end
        end
        error("the Player's colors offer no own background color")
    end
    -- By health on All frames: Party follows it with Low, Mid and High colors of its own.
    local function Gradient()
        local ui, picked = Rows.Open(mw, "party", "Health"), 0
        for _, color in ipairs((M.EditorRows.PartPalette(ui, ui.partByKey.Health).targets())) do
            for i, stop in ipairs({ "Low", "Mid", "High" }) do
                if color.label == M.Tr(stop) then picked = picked + 1 color.setRGB(.1 * i, .2, .9) end
            end
        end
        assert(picked == 3, "Party offers " .. picked .. " By health colors of its own")
    end
    local plain = Look()
    assert(not Command().enabled(), "Reset bars and fonts is offered without an own value")
    for _, choice in ipairs({
        { "Player's own color scheme", Row, "player", "healthColorMode", "dark" },
        { "Player's own background color", Background },
        { "Party's own bar color mode", Row, "party", "gfBarMode", "dark" },
        { "Party's own background fill", Row, "party", "barBgFillMode", "missing" },
        { "Party's own background color", Row, "party", "barBgColorMode", "match_health" },
        { "Player's own power bar texture", Row, "player", "powerBarTexture", "Flat" },
        { "Player's own power background texture", Row, "player", "powerBarBgTexture", "Flat" },
        { "Party's own power bar texture", Row, "party", "powerBarTexture", "Flat" },
        { "Party's own power background texture", Row, "party", "powerBarBgTexture", "Flat" },
        { "Party's own By health colors", Gradient },
    }) do
        if choice[2] == Gradient then
            AllFrames("gradient")
            plain = Look()
        end
        M.ClearHistory()
        assert(M.BeginHistoryTransaction(choice[1], "release", nil), "history refused")
        choice[2](unpack(choice, 3))
        M.CommitHistoryTransaction()
        Settle()
        local own = Look()
        assert(own ~= plain, choice[1] .. " did not reach the live frame")
        local command, prompt, accept = Command(), M.ShowPrompt, nil
        assert(command.enabled(), "Reset bars and fonts is greyed out although it could take back " .. choice[1])
        M.ShowPrompt = function(_, spec) accept = spec.onAccept end
        command.click()
        M.ShowPrompt = prompt
        assert(accept and accept(), "Reset bars and fonts did not run")
        Settle()
        assert(Look() == plain, "Reset bars and fonts kept " .. choice[1] .. ": " .. Look() .. ", expected " .. plain)
        assert(not Command().enabled(), "Reset bars and fonts is still offered after it took back " .. choice[1])
        assert(M.Undo(), "Reset bars and fonts has no undo step")
        Settle()
        assert(Look() == own, "Undo of Reset bars and fonts did not bring back " .. choice[1])
        assert(M.Redo(), "Reset bars and fonts has no redo step")
        Settle()
        assert(Look() == plain, "Redo of Reset bars and fonts kept " .. choice[1])
    end
    AllFrames(mode)
end)
Case("status-reset-selected", function()
    -- Reset selected in the editor puts a status icon where a new profile has it, on the live frame too.
    local target = assert(ns.UF.GetFrame("target"))
    for _, icon in ipairs({
        { "player", player, "raidmarker", "raidMarker", "raidTargetIcon" },
        { "target", target, "raidmarker", "raidMarker", "raidTargetIcon" },
        { "target", target, "eliteicon", "eliteIcon", "eliteIcon" },
    }) do
        local unit, frame, value, prefix = icon[1], icon[2], icon[3], icon[4]
        local region, conf = assert(frame[icon[5]], unit .. " has no " .. value), env.MSUF_DB[unit]
        local function Place()
            local point, _, relative, x, y = region:GetPoint()
            return ("%s px, %s to %s at %s/%s"):format(tostring(region:GetWidth()), tostring(point), tostring(relative), tostring(x), tostring(y))
        end
        local new = Place()
        M.ClearHistory()
        assert(M.BeginHistoryTransaction(value, "release", nil), "history refused")
        conf[prefix .. "Size"], conf[prefix .. "OffsetX"], conf[prefix .. "OffsetY"] = 31, 5, 6
        M.UnitPage.RefreshStatusRuntime(unit, M.UnitPage.CurrentStatusSpec(unit))
        M.CommitHistoryTransaction()
        Settle()
        local own = Place()
        assert(own ~= new, unit .. ": the own " .. value .. " did not reach the live frame")
        Rows.Show(mw, unit, function(row, part)
            return part.key == "status:" .. value and row.control == "menu2.uf_" .. unit .. ".unit.status.selected.reset"
        end):Click("LeftButton")
        Settle()
        assert(Place() == new, ("Reset selected of %s on %s: %s, a new profile has %s"):format(value, unit, Place(), new))
        assert(M.Undo(), "Reset selected has no undo step")
        Settle()
        assert(Place() == own, "Undo of Reset selected left " .. Place() .. ", expected " .. own)
        assert(M.Redo(), "Reset selected has no redo step")
        Settle()
        assert(Place() == new, "Redo of Reset selected left " .. Place() .. ", expected " .. new)
    end
end)
Case("border-test-modes", function()
    -- A failed check is raised after the loop: every kind still runs, and puts its mode and the compiler back, before the run stops.
    local failed
    local function Check(ok, message)
        if not ok and not failed then failed = message end
    end
    local prefix = "menu2.opt.bars.global.highlight."
    local kinds = { "aggro", "dispel", "purge" }
    if ns.UF.IsManagedUnit("boss1") then kinds[4] = "bossTarget" end
    for _, kind in ipairs(kinds) do
        local boss = kind == "bossTarget"
        local frame = boss and ns.UF.GetFrame("boss1") or kind == "purge" and assert(ns.UF.GetFrame("target")) or player
        local _, mode = Widget("opt_bars", prefix .. (boss and "boss.target.mode" or "border.mode." .. kind .. ".outline.mode"))
        local previousMode = mode.get()
        mode.set(1)
        Settle()
        local widget, _, ui = Rows.Show(mw, "all frames", function(row)
            return row.control == prefix .. "preview." .. (boss and "boss_target" or kind)
        end)
        local command = widget._msuf2CommandAction
        local sample = ui.sharedSample.unit:Frame()
        local previous = sample._msufBorderVisualSource
        local before = { frame._msufBorderR, frame._msufBorderG, frame._msufBorderB }
        local source, shown = frame._msufBorderVisualSource, frame._msufBorderShown
        -- A test mode is a runtime flag and no setting: starting and stopping it recompiles no unit spec.
        local compiles, compile = 0, ns.UF.Config.Refresh
        ns.UF.Config.Refresh = function(...) compiles = compiles + 1 return compile(...) end
        command.set(true)
        Settle()
        Check(command.get() == true, kind .. " test did not activate")
        Check(sample._msufBorderVisualSource == kind and sample.MSUFBorderEdges.top:IsVisible(),
            kind .. " missing on the All frames sample, saw " .. tostring(sample._msufBorderVisualSource))
        if boss or kind == "purge" then
            Check(player._msufBorderVisualSource ~= kind, kind .. " leaked to the live player")
        end
        local visible = 0
        for _, edge in pairs(frame.MSUFBorderEdges or {}) do
            if edge:IsShown() then visible = visible + 1 end
        end
        if not boss or frame ~= player then
            Check(frame._msufBorderShown == true and visible > 0, kind .. " test painted no live border")
            Check(frame._msufBorderVisualSource == kind, kind .. " test did not change the active border source")
        end
        command.set(false)
        Settle()
        ns.UF.Config.Refresh = compile
        Check(compiles == 0, kind .. " test recompiled every unit spec " .. compiles .. " times")
        Check(command.get() == false, kind .. " test did not stop")
        Check(sample._msufBorderVisualSource == previous, kind .. " stayed on the All frames sample")
        Check(frame._msufBorderVisualSource == source and frame._msufBorderShown == shown,
            kind .. " test did not restore border ownership/visibility")
        Check(frame._msufBorderR == before[1] and frame._msufBorderG == before[2] and frame._msufBorderB == before[3],
            kind .. " test did not restore border color")
        mode.set(previousMode)
        Settle()
    end
    assert(not failed, failed)
end)
Case("auras", function()
    -- The factory profile shows no player auras: the case turns the buff lane on through its own row.
    local _, visible = Widget("uf_player", "menu2.uf_player.auras.unit-workspace.lane.buff.layout.visible")
    visible.set(true)
    Settle()
    local _, cap = Widget("uf_player", "menu2.uf_player.auras.unit-workspace.lane.buff.layout.max-icons")
    cap.set(3)
    Settle()
    local id = "menu2.uf_player.auras.unit-workspace.lane.buff.layout.icon-size"
    Edit("uf_player", id, 37, function()
        local config = ns.Client.IsClassic and player._msufA3State and player._msufA3State.config
            or player.Auras and player.Auras._msufA3Config
        assert(config, "live aura owner has no applied config")
        return assert(config.lanes.buff, "live aura owner has no buff lane").size
    end, 37)
end)
Case("aura-row-padding", function()
    -- "Space around icons" belongs to its own row: a row that never set it shows 0 and stands at 0, whatever the Buffs say.
    local model = ns.MSUF_Auras3.MenuModel
    local defensive = model.CustomContainer("player", 4, true)
    local enabled, icon, padding = defensive.enabled, defensive.portraitIcon, defensive.placed.stylePadding
    defensive.enabled, defensive.portraitIcon, defensive.placed.stylePadding = true, false, nil
    local own, dots = model.ResetCustomContainer("player", 1), model.ResetCustomContainer("target", 4)
    own.enabled, own.auraType, own.spellIDs, own.placed.stylePadding = true, "BUFF", "1459", nil
    dots.enabled, dots.portraitIcon, dots.placed.stylePadding = true, false, nil
    assert(model.AddCustomContainerSpell("target", 4, "589"))
    local function Check(buffs, first, when)
        for _, unit in ipairs({ "player", "target" }) do
            model.SetUnitEnabled(unit, true)
            model.SetGroupShown(unit, "buff", true)
            model.WriteLaneStyleNumber(unit, "buff", "stylePadding", buffs, 0, 16)
            M.RequestUnitDomains(unit, "TEST", { auras = true })
            Settle()
            local frame = ns.UF.GetFrame(unit)
            local lanes = (ns.Client.IsClassic and frame._msufA3State.config or frame.Auras._msufA3Config).lanes
            local want = { buff = buffs, custom4 = 0, custom1 = unit == "player" and first or nil }
            for kind, value in pairs(want) do
                local lane = assert(lanes[kind], unit .. " has no " .. kind)
                assert(lane.padding == value, ("%s: %s %s has %s around its icons instead of %d"):format(when, unit, kind,
                    tostring(lane.padding), value))
            end
        end
    end
    Check(0, 0, "at the start")
    Check(12, 0, "after the Buffs slider")
    own.placed.stylePadding = 5
    Check(12, 5, "with its own value")
    own.placed.stylePadding = 0
    Check(12, 0, "with a saved 0")
    Check(0, 0, "after the Buffs went back")
    defensive.enabled, defensive.portraitIcon, defensive.placed.stylePadding = enabled, icon, padding
    model.ResetCustomContainer("player", 1)
    model.ResetCustomContainer("target", 4)
    for _, unit in ipairs({ "player", "target" }) do M.RequestUnitDomains(unit, "TEST", { auras = true }) end
    Settle()
end)
Case("auras-on-the-portrait", function()
    -- Aura lanes can stand in the portrait's place or take its shape: every edit that changes the portrait reaches them.
    local model, target, saved = ns.MSUF_Auras3.MenuModel, assert(ns.UF.GetFrame("target")), env.MSUF_DB.target
    local shapes = ns.MSUF_Auras3.EnsureDB().shared.appearanceIconShapes
    local dots, dotShape = model.ResetCustomContainer("target", 4), shapes.targetDots
    dots.enabled, dots.portraitIcon, shapes.targetDots = true, true, "FOLLOW_PORTRAIT"
    assert(model.AddCustomContainerSpell("target", 4, "589"))
    saved.portraitMode, saved.portraitSizeOverride, saved.portraitSizeMode, saved.portraitShape = "LEFT", 40, "UNIFORM", "SQUARE"
    M.RequestUnitDomains("target", "TEST", { auras = true })
    Settle()
    local function Config(frame)
        return ns.Client.IsClassic and frame._msufA3State.config or frame.Auras._msufA3Config
    end
    local function Dots(place, shape, when)
        local lanes, portrait = Config(target).lanes, target.MSUFSpec.portrait
        local lane = lanes.targetDotPortrait
        local at = lane and "portrait" or lanes.custom4 and "bar" or "nowhere"
        assert(at == place, ("%s: the DoTs stand at the %s instead of the %s"):format(when, at, place))
        if not lane then return end
        assert(lane.buttonWidth == portrait.width and lane.buttonHeight == portrait.height and lane.iconShape == shape,
            ("%s: a %sx%s %s icon on a %sx%s %s portrait"):format(when, tostring(lane.buttonWidth), tostring(lane.buttonHeight),
                tostring(lane.iconShape), tostring(portrait.width), tostring(portrait.height), tostring(portrait.shape)))
    end
    local function Portrait(key, value)
        M.UnitPage.SetPortraitValue("target", key, value)
        Settle()
    end
    Dots("portrait", "RECTANGLE", "at the start")
    local function Control(expected)
        local lane = Config(target).lanes.crowdControlPortrait
        assert((lane ~= nil) == expected, "CC portrait did not follow its switch and portrait visibility")
        if not lane then return end
        local portrait = target.MSUFSpec.portrait
        assert(lane.max == 1 and lane.portraitOverlay and lane.showCooldownText and lane.showCooldownSwipe
            and lane.buttonWidth == portrait.width and lane.buttonHeight == portrait.height
            and lane.iconShape == (portrait.shape == "CIRCLE" and "CIRCLE" or "RECTANGLE"), "CC portrait geometry or timer")
        if ns.Client.IsClassic then
            assert(lane.harmful and lane.filterRequirements.crowdControl and not lane.includeSpellIDs, "CC membership")
            local function IsControl(unit, id, filter)
                return unit == "target" and id == 12 and filter == "HARMFUL|CROWD_CONTROL"
            end
            local match = ns.MSUF_Auras3.ClassicFeatures.MatchAura
            assert(match(lane, "target", { auraInstanceID = 12 }, IsControl)
                and not match(lane, "target", { auraInstanceID = 13 }, IsControl), "ordinary debuff replaced the portrait")
        else
            assert(lane.nativeFilter == "HARMFUL|CROWD_CONTROL" and not lane.candidateFilters, "CC native filter")
            local level = ns.MSUF_Auras3.Runtime.CustomConfig.ManagedLaneFrameLevel
            local dots = Config(target).lanes.targetDotPortrait
            if dots then
                local holder = assert(target.MSUFPortraitHolder)
                assert(level(holder, lane) > level(holder, dots) + (ns.UF.Layers.AURA_TEXT_LEVEL_OFFSET or 8), "CC below DoT timer")
            end
        end
    end
    Control(false)
    Portrait("portraitCrowdControl", true)
    Control(true)
    Dots("portrait", "RECTANGLE", "under crowd control")
    Portrait("portraitSizeOverride", 64)
    Dots("portrait", "RECTANGLE", "after the portrait size")
    Portrait("portraitShape", "CIRCLE")
    Dots("portrait", "CIRCLE", "after the portrait shape")
    Control(true)
    Portrait("portraitSizeOverride", 0)
    local width = target.MSUFSpec.portrait.width
    M.UnitFrameSize.Write({ key = "target" }, "h", saved.height + 20)
    Settle()
    assert(target.MSUFSpec.portrait.width == width + 20, "an automatic portrait does not follow the frame height")
    Dots("portrait", "CIRCLE", "after the frame height")
    Portrait("portraitMode", "OFF")
    Dots("bar", nil, "after the portrait went off")
    Control(false)
    Portrait("portraitMode", "RIGHT")
    Dots("portrait", "CIRCLE", "after the portrait came back")
    Control(true)
    Portrait("portraitCrowdControl", false)
    Control(false)
    -- Copy to... with Status icons repaints those at once and refills the frame's spec before the auras are asked.
    local focus = env.MSUF_DB.focus
    local look = { focus.portraitMode, focus.portraitSizeOverride, focus.portraitSizeMode, focus.portraitShape }
    focus.portraitMode, focus.portraitSizeOverride, focus.portraitSizeMode, focus.portraitShape = "LEFT", 72, "UNIFORM", "SQUARE"
    M.UnitPage.CopyUnitSettings("focus", "target", { portrait = true, status = true })
    Settle()
    assert(target.MSUFSpec.portrait.width == 72, "Copy to... did not bring the portrait")
    Dots("portrait", "RECTANGLE", "after a copy with Status icons")
    focus.portraitMode, focus.portraitSizeOverride, focus.portraitSizeMode, focus.portraitShape = look[1], look[2], look[3], look[4]
    -- An edit that leaves the portrait alone, or a unit that takes nothing from it, costs no aura rebuild.
    local config = Config(target)
    M.SetUnitValue("target", "alphaInCombat", 0.8, "TEST", { preview = true })
    Settle()
    assert(Config(target) == config, "an edit beside the portrait rebuilt the auras")
    dots.enabled, dots.portraitIcon, shapes.targetDots = false, false, dotShape
    M.RequestUnitDomains("target", "TEST", { auras = true })
    Settle()
    config = Config(target)
    Portrait("portraitSizeOverride", 50)
    assert(Config(target) == config, "a portrait that no aura follows rebuilt the auras")
    -- The shipped Defensive Buffs take only the shape: the ticks of a size or level slider are nothing to them.
    local defensive, own = model.CustomContainer("player", 4, true), env.MSUF_DB.player
    local enabled, icon, ownMode, ownShape = defensive.enabled, defensive.portraitIcon, own.portraitMode, own.portraitShape
    defensive.enabled, defensive.portraitIcon, own.portraitMode, own.portraitShape = true, false, "LEFT", "SQUARE"
    M.RequestUnitDomains("player", "TEST", { auras = true })
    Settle()
    config = Config(player)
    local height, size = own.height, player.MSUFSpec.portrait.width
    for tick = 1, 3 do
        M.UnitFrameSize.Write({ key = "player" }, "h", height + tick)
        Settle()
    end
    assert(player.MSUFSpec.portrait.width == size + 3 and Config(player) == config, "a height tick rebuilt auras that take only the shape")
    M.UnitPage.SetPortraitValue("player", "portraitShape", "CIRCLE")
    Settle()
    assert(Config(player) ~= config, "the Defensive Buffs did not follow the portrait shape")
    -- A frame without auras has no say over those of the player.
    defensive.portraitIcon = true
    M.RequestUnitDomains("player", "TEST", { auras = true })
    Settle()
    config = Config(player)
    M.UnitPage.SetPortraitValue("targettarget", "portraitSizeOverride", 41)
    Settle()
    assert(Config(player) == config, "the portrait of Target of Target rebuilt the player's auras")
    M.UnitPage.SetPortraitValue("targettarget", "portraitSizeOverride", 0)
    M.UnitFrameSize.Write({ key = "player" }, "h", height)
    defensive.enabled, defensive.portraitIcon, own.portraitMode, own.portraitShape = enabled, icon, ownMode, ownShape
    M.RequestUnitDomains("player", "TEST", { auras = true })
    Settle()
    Portrait("portraitMode", "OFF")
    model.ResetCustomContainer("target", 4)
end)
if ns.Client.IsClassic and ns.MSUF_Auras3.AuraSpellIDAliases[2818] then
    Case("dot-priority-ranks", function()
        -- Each rank of Deadly Poison has its own name and ID: it takes its spell's place, unless it is listed itself.
        local model = ns.MSUF_Auras3.MenuModel
        local target, dots = assert(ns.UF.GetFrame("target")), model.ResetCustomContainer("target", 4)
        dots.enabled = true
        for _, id in ipairs({ "1943", "2818", "703" }) do assert(model.AddCustomContainerSpell("target", 4, id)) end
        assert(model.EnableCustomContainerSpellPriority("target", 4))
        local function Check(priority, expected)
            dots.prioritySpellIDs = priority
            M.RequestUnitDomains("target", "TEST", { auras = true })
            Settle()
            local lane, shown, ids = assert(target._msufA3State.config.lanes.custom4), {}, {}
            for i = #expected, 1, -1 do
                assert(lane.includeSpellIDs[expected[i]], "untracked rank " .. expected[i])
                shown[#shown + 1] = { spellId = expected[i], auraInstanceID = #shown + 1 }
            end
            table.sort(shown, lane.sortComparator)
            for i, aura in ipairs(shown) do ids[i] = aura.spellId end
            local want, got = table.concat(expected, " "), table.concat(ids, " ")
            assert(got == want, "listed " .. table.concat(priority, " ") .. ": expected " .. want .. ", got " .. got)
        end
        Check({ 2818, 1943, 703 }, { 2818, 1943, 703 })
        for _, rank in ipairs(ns.MSUF_Auras3.AuraSpellIDAliases[2818]) do
            Check({ 2818, 1943, 703 }, { rank, 1943, 703 })
            Check({ 1943, 2818, 703 }, { 1943, rank, 703 })
        end
        assert(model.AddCustomContainerSpell("target", 4, "25349", true))
        Check({ 2818, 1943, 25349, 703 }, { 2819, 1943, 25349, 703 })
        Check({ 25349, 1943, 2818, 703 }, { 25349, 1943, 2819, 703 })
        model.ResetCustomContainer("target", 4)
        M.RequestUnitDomains("target", "TEST", { auras = true })
        Settle()
    end)
end
Case("dispel-border-copy", function()
    -- Copy to… with two frames ticked: both live frames take the value of the copied row, a frame that was not ticked keeps its own.
    local id = "menu2.opt.bars.global.highlight.border.mode.dispel.outline.mode"
    local function Border(unit)
        local frame = assert(ns.UF.GetFrame(unit), "factory created no " .. unit)
        if ns.Client.IsClassic then
            local visual = assert(frame._msufA3State, unit .. " has no live aura owner").config.visual
            return visual ~= nil and visual.borderEnabled
        end
        local sensors = assert(frame.Auras, unit .. " has no live aura owner")._msufA3Config.sensors
        return sensors ~= nil and sensors.dispelBorder ~= nil
    end
    local function Focus() return ns.UF.GetFrame("focus") and Border("focus") end
    -- A row offers its copy only while it differs from All frames.
    for _, value in ipairs({ 0, 1 }) do
        local _, everywhere = Widget("opt_bars", id)
        everywhere.set(1 - value)
        Settle()
        local _, row, ui = Rows.Show(mw, "player", function(candidate) return candidate.control == id end)
        ui.unitEditorWidgets[row.key]._msuf2CommandAction.set(value)
        Settle()
        local focus = Focus()
        assert(Border("target") == (value == 0) and Border("pet") == (value == 0), "the fixture already shows the copied value")
        local holder = assert(ui.currentRows.widgets[row.key])
        if not holder.styleCopy:IsShown() then MenuWorld.FireScript(holder.styleDefault, "OnClick", "RightButton") end
        MenuWorld.FireScript(holder.styleCopy, "OnClick", "LeftButton")
        local picker = assert(ui.styleCopy.popup.GetPopup())
        for i, frame in ipairs(ui.styleCopy.categories) do
            if frame.key == "target" or frame.key == "pet" then
                picker._checks[i]:SetChecked(true)
                MenuWorld.FireScript(picker._checks[i], "OnClick", "LeftButton")
            end
        end
        MenuWorld.FireScript(picker._runBtn, "OnClick", "LeftButton")
        Settle()
        for _, unit in ipairs({ "target", "pet" }) do
            assert(env.MSUF_DB[unit].dispelOutlineMode == value, "the copy did not save " .. unit .. "'s Dispel border")
            assert(Border(unit) == (value == 1), unit .. "'s live frame kept its old Dispel border after the copy to Target and Pet")
        end
        assert(Focus() == focus, "the copy to Target and Pet changed Focus's Dispel border")
    end
end)
if not ns.Client.IsClassic then
    Case("dispel-border-outline", function()
        -- On Retail the Dispel and Purge borders are aura containers. They take thickness, layer and order from the same settings as the
        -- frame's own outline and highlight borders, so an edit of those settings has to reach the containers of the live frames too.
        local control, target = "menu2.opt.bars.global.", assert(ns.UF.GetFrame("target"))
        for _, kind in ipairs({ "dispel", "purge" }) do
            local _, mode = Widget("opt_bars", control .. "highlight.border.mode." .. kind .. ".outline.mode")
            mode.set(1)
        end
        Settle()
        local function Borders(frame)
            local sensors = assert(frame.Auras and frame.Auras._msufA3Config, "a live frame has no applied auras").sensors
            local dispel, purge = assert(sensors.dispelBorder, "a live frame has no Dispel border"), sensors.purgeBorder
            return dispel.thickness .. " px, layer " .. dispel.layer .. (purge and ", purge " .. (purge.detail > dispel.detail and "above" or "below") or "")
        end
        local function Check(when, targetLook, groupLook)
            for _, case in ipairs({ { "Target", target, targetLook }, { "a party member", group, groupLook } }) do
                local shown = Borders(case[2])
                assert(shown == case[3], ("%s: the Dispel border of %s is %s, expected %s"):format(when, case[1], shown, case[3]))
            end
        end
        local function Set(id, value)
            local _, command = Widget("opt_bars", control .. id)
            command.set(value)
            Settle()
        end
        Check("before", "2 px, layer 0, purge below", "2 px, layer 0")
        Set("outline.thickness", 6)
        Check("after Bar outline thickness 6", "6 px, layer 0, purge below", "6 px, layer 0")
        Set("outline.layer", 20)
        Check("after Frame outline layer 20", "6 px, layer 20, purge below", "6 px, layer 20")
        env.MSUF_DB.general.hlPrioOrder = { "purge", "dispel", "aggro", "bosstarget" }
        Set("highlight.priority.enabled", true)
        Check("after the priority with Purge first", "6 px, layer 20, purge above", "6 px, layer 20")
        -- Target takes its own value, then follows All frames again with the button of the row.
        for _, own in ipairs({ { "outline.thickness", 3, "3 px, layer 20" }, { "highlight.border.thickness", 9, "9 px, layer 20" },
            { "outline.layer", 11, "6 px, layer 11" } }) do
            local _, row, ui = Rows.Show(mw, "target", function(candidate) return candidate.control == control .. own[1] end)
            ui.unitEditorWidgets[row.key]._msuf2CommandAction.set(own[2])
            Settle()
            Check("after Target's own " .. row.label, own[3] .. ", purge above", "6 px, layer 20")
            MenuWorld.FireScript(assert(ui.currentRows.widgets[row.key]).styleDefault, "OnClick", "LeftButton")
            Settle()
            Check("after Use All frames for Target's " .. row.label, "6 px, layer 20, purge above", "6 px, layer 20")
        end
    end)
end
Case("wave4-zero-cost", function()
    local UF = ns.UF
    -- B2: FillPredictionColors prunes independent 0%-alpha prediction bars while preserving active consumers.
    local pruned = { heal = true, absorb = true, healAbsorb = true, absorbAnchorMode = 2, overAbsorbOverlay = false, fullHealthAbsorbStripe = false }
    UF.FillPredictionColors(pruned, { healPredictionBarOpacity = 0, absorbBarOpacity = 0, healAbsorbBarOpacity = 0 }, {})
    assert(not pruned.heal and not pruned.absorb and not pruned.healAbsorb and not pruned.enabled,
        "independent 0%-alpha prediction bars must be pruned at compile time")
    local followHP = UF.Shared.ABSORB_ANCHOR.FOLLOW_HP
    local keptOver = { heal = true, absorb = true, healAbsorb = true, absorbAnchorMode = followHP, overAbsorbOverlay = true, fullHealthAbsorbStripe = false }
    UF.FillPredictionColors(keptOver, { healPredictionBarOpacity = 0, absorbBarOpacity = 0, healAbsorbBarOpacity = 0 }, {})
    assert(keptOver.absorb and keptOver.heal and not keptOver.healAbsorb and keptOver.enabled,
        "0%-alpha absorb feeding overAbsorbOverlay and follow-HP heal must stay active while healAbsorb prunes")

    -- B1: 0% health/power background alpha hides background bars and disables missing-health value updates.
    local Health = assert(UF.elements.Health)
    local Power = assert(UF.elements.Power)
    local frame = assert(UF.GetFrame("target"))
    local origSpec = frame.MSUFSpec
    local zeroSpec = M.DeepCopy(origSpec)
    zeroSpec.backgroundAlpha = 0
    zeroSpec.health = zeroSpec.health or {}
    zeroSpec.health.background = { r = 0, g = 0, b = 0, a = 0 }
    zeroSpec.health.backgroundFillMode = "missing"
    zeroSpec.health.backgroundColorMode = "match_health"
    zeroSpec.power = zeroSpec.power or {}
    zeroSpec.power.enabled = true
    zeroSpec.power.background = { r = 0, g = 0, b = 0, a = 0 }
    zeroSpec.power.backgroundAlpha = 0
    frame.MSUFSpec = zeroSpec
    Health.Apply(frame, zeroSpec)
    assert(frame._msufHealthBackgroundAlphaZero == true and frame._msufHealthBackgroundNeedsValue == false
        and frame._msufHealthBgDynamic == false and not frame.healthBackgroundBar:IsShown(),
        "0% health background alpha must hide healthBackgroundBar and disable missing-health / dynamic color work")
    Power.Apply(frame, zeroSpec)
    assert(frame._msufPowerBgAlphaZero == true and not frame.powerBarBG:IsShown(),
        "0% power background alpha must hide powerBarBG")
    -- OOC show transition must keep 0%-alpha powerBarBG hidden.
    Power.SetClassResourceOocHidden(frame, true)
    Power.SetClassResourceOocHidden(frame, false)
    assert(not frame.powerBarBG:IsShown(), "OOC unhide must keep 0%-alpha powerBarBG hidden")
    -- Dynamic visual refresh transitioning 0% -> >0% restores flags, visibility and missing-health value;
    -- active group Dead-BG must not be overwritten by a normal 0% visual refresh.
    local savedDeadState = frame._msufGFDeadBgState
    frame._msufGFDeadBgState = true
    frame.healthBackgroundBar:Show()
    frame._msufHPBgR, frame._msufHPBgG, frame._msufHPBgB, frame._msufHPBgA = 0.6, 0.05, 0.05, 0.9
    ns.Bars.ApplyBarBackgroundVisual(frame)
    assert(frame.healthBackgroundBar:IsShown() and frame._msufHPBgA == 0.9,
        "ApplyBarBackgroundVisual must preserve active Dead-BG tint and visibility")
    frame._msufGFDeadBgState = savedDeadState
    zeroSpec.backgroundAlpha = 0.7
    zeroSpec.health.background.a = 0.7
    zeroSpec.power.background.a = 0.7
    zeroSpec.power.backgroundAlpha = 0.7
    zeroSpec.power.backgroundMatchHealth = true
    ns.Bars.ApplyBarBackgroundVisual(frame)
    assert(not frame._msufHealthBackgroundAlphaZero and frame.healthBackgroundBar:IsShown()
        and frame._msufHealthBackgroundNeedsValue == true and frame._msufHealthBgDynamic == true
        and not frame._msufPowerBgAlphaZero and frame.powerBarBG:IsShown() and frame._msufPowerBgDynamic == true,
        "ApplyBarBackgroundVisual 0% -> >0% must restore visibility, dynamic flags and missing-health value")
    -- Dynamic >0% -> 0% -> >0% must reset hbg's missing-health cache so restoring >0% repaints the true value.
    local pOrigSpec = player.MSUFSpec
    local pMissing = M.DeepCopy(pOrigSpec)
    pMissing.backgroundAlpha = 0.7
    pMissing.health = pMissing.health or {}
    pMissing.health.background = { r = 0, g = 0, b = 0, a = 0.7 }
    pMissing.health.backgroundFillMode = "missing"
    player.MSUFSpec = pMissing
    h.SetUnitPercentOverride("player", 60)
    Health.Apply(player, pMissing)
    Health.Update(player, "UNIT_HEALTH", "player")
    local beforeMissing = player.healthBackgroundBar:GetValue()
    assert(beforeMissing == 40, "missing-health update at 60% HP must paint 40 before 0% transition, got " .. tostring(beforeMissing))
    pMissing.backgroundAlpha = 0
    pMissing.health.background.a = 0
    ns.Bars.ApplyBarBackgroundVisual(player)
    assert(not player.healthBackgroundBar:IsShown() and player.healthBackgroundBar:GetValue() == 100,
        "ApplyBarBackgroundVisual >0% -> 0% must hide healthBackgroundBar and reset missing value to 100")
    pMissing.backgroundAlpha = 0.7
    pMissing.health.background.a = 0.7
    ns.Bars.ApplyBarBackgroundVisual(player)
    assert(player.healthBackgroundBar:IsShown() and player.healthBackgroundBar:GetValue() == 40,
        "ApplyBarBackgroundVisual >0% -> 0% -> >0% must invalidate hbg missing cache and repaint 40")
    h.SetUnitPercentOverride(nil)
    player.MSUFSpec = pOrigSpec
    Health.Apply(player, pOrigSpec)
    -- Group dead -> Apply(0%, missing) -> revive with partial HP -> dead again must show full Dead-BG (value 100).
    local gSpec = group.MSUFSpec
    local gZero = M.DeepCopy(gSpec)
    gZero.backgroundAlpha = 0
    gZero.health = gZero.health or {}
    gZero.health.background = { r = 0, g = 0, b = 0, a = 0 }
    gZero.health.backgroundFillMode = "missing"
    gZero.group = gZero.group or {}
    gZero.group.deadBgEnabled = true
    gZero.group.deadBgA = 0.9
    gZero.group._msufVisualRuntimeCompiled = nil
    group.MSUFSpec = gZero
    local gv = assert(UF.elements.GroupVisuals, "GroupVisuals element missing")
    gv.Apply(group)
    gv.UpdateGoneState(group, "UNIT_HEALTH", group.MSUFUnitKey, 0)
    Health.Apply(group, gZero)
    assert(group.healthBackgroundBar:IsShown(), "dead group frame with 0% normal bg must keep Dead-BG shown")
    group.healthBackgroundBar:SetValue(40)
    gv.UpdateGoneState(group, "UNIT_HEALTH", group.MSUFUnitKey, 60)
    assert(not group.healthBackgroundBar:IsShown() and group._msufHealthBackgroundNeedsValue == false,
        "revived group frame with 0% normal bg must re-hide background and stop missing-health updates")
    gv.UpdateGoneState(group, "UNIT_HEALTH", group.MSUFUnitKey, 0)
    assert(group.healthBackgroundBar:IsShown() and group.healthBackgroundBar:GetValue() == 100,
        "second death on 0% missing-fill group frame must show full Dead-BG at value 100")
    group.MSUFSpec = gSpec
    Health.Apply(group, gSpec)
    gv.Apply(group)
    gv.UpdateGoneState(group, "UNIT_HEALTH", group.MSUFUnitKey, 100)
    frame.MSUFSpec = origSpec
    Health.Apply(frame, origSpec)
    Power.Apply(frame, origSpec)
    assert(not frame._msufHealthBackgroundAlphaZero and frame.healthBackgroundBar:IsShown(),
        "restoring non-zero health background alpha did not show healthBackgroundBar")

    -- B6: TempMaxHealth 0%-alpha exclusion & public-0 hide.
    local TMH = assert(UF.elements.TempMaxHealth)
    local tmhZero = { tempMaxHealth = { enabled = true, a = 0, backgroundAlpha = 0 } }
    assert(not TMH.IsEnabled(frame, tmhZero), "TempMaxHealth with both alphas 0 must be disabled")
    local tmhLive = M.DeepCopy(origSpec)
    tmhLive.tempMaxHealth = { enabled = true, a = 0.8, backgroundAlpha = 0.5 }
    frame.MSUFSpec = tmhLive
    TMH.Apply(frame, tmhLive)
    local prevGetMod = env.GetUnitTotalModifiedMaxHealthPercent
    local prevCalc = env.UnitGetDetailedHealPrediction
    if not ns.Client.TaggedSecrets then
        TMH.Update(frame, "UNIT_MAX_HEALTH_MODIFIERS_CHANGED", "target", 0)
        assert(not frame.tempMaxHealthBar:IsShown(), "TempMaxHealth must hide on public 0 value")
        TMH.Update(frame, "UNIT_MAX_HEALTH_MODIFIERS_CHANGED", "target", 0.25)
        assert(frame.tempMaxHealthBar:IsShown(), "TempMaxHealth did not show on public >0 value")
    end
    env.GetUnitTotalModifiedMaxHealthPercent, env.UnitGetDetailedHealPrediction = prevGetMod, prevCalc
    TMH.Disable(frame)
    frame.MSUFSpec = origSpec

    -- B6: Mouseover text overlay truly hides when faded to 0 and re-shows on hover.
    local Text = assert(UF.elements.Text)
    local pFrame = assert(UF.GetFrame("player"))
    local prevNameHover = env.MSUF_DB.player.nameTextMouseover
    env.MSUF_DB.player.nameTextMouseover = true
    M.RequestUnitDomains("player", "TEST", { text = true })
    Settle()
    local ov = pFrame._msufHoverName
    assert(ov, "player name mouseover overlay must exist")
    assert(not ov:IsShown() and ov._msufHoverAlpha == 0, "mouseover text overlay must start hidden when mouse is outside")
    local gt1, gt2 = env.GameTooltip, ns.Tooltips and ns.Tooltips.NativeUnitTooltip
    local pf1 = gt1 and gt1.IsForbidden
    local pf2 = gt2 and gt2.IsForbidden
    if gt1 and not pf1 then gt1.IsForbidden = function() return true end end
    if gt2 and not pf2 then gt2.IsForbidden = function() return true end end
    MenuWorld.FireScript(pFrame, "OnEnter")
    assert(ov:IsShown(), "mouseover text overlay did not re-show on enter")
    MenuWorld.FireScript(pFrame, "OnLeave")
    if ov._msufHoverFading and ov._msufHoverAnimation then
        MenuWorld.FireScript(ov._msufHoverAnimation, "OnFinished")
    end
    assert(not ov:IsShown() and ov._msufHoverAlpha == 0, "mouseover text overlay must truly Hide() on leave")
    -- Exercise the same visibility transition on the real panel without a native SetUnit stub.
    do
        local tips, g = ns.Tooltips, env.MSUF_DB.general
        local provider, anchor, mode, modifier = g.unitTooltipProvider, g.unitTooltipAnchor, g.unitTooltipMode, g.unitTooltipModifier
        local mouseOver = pFrame.mouseOver
        g.unitTooltipProvider, g.unitTooltipAnchor, g.unitTooltipMode, g.unitTooltipModifier = "MSUF", "CURSOR", "ALWAYS", "ALT"
        tips.Refresh()
        pFrame.mouseOver = true
        MenuWorld.FireScript(pFrame, "OnEnter")
        assert(tips.PanelOwner() == pFrame, "Always must open the player tooltip")
        g.unitTooltipMode = "MODIFIER"
        tips.Refresh()
        assert(not tips.PanelOwner(), "switching to Alt-only must close the open player tooltip")
        local function Alt(down)
            altDown = down
            h.world:FireEvent("MODIFIER_STATE_CHANGED", "LALT", down and 1 or 0)
        end
        local function Mode(value)
            g.unitTooltipMode = value
            tips.Refresh()
        end
        Alt(true)
        assert(tips.PanelOwner() == pFrame, "Alt must reopen without a new hover")
        Alt(false)
        assert(not tips.PanelOwner(), "releasing Alt must close without a new hover")
        -- The harness denies native access. Changing providers must still release the live panel.
        local native = gt2 or gt1
        local nativeShown = native:IsShown()
        g.unitTooltipProvider = "GAME"
        tips.Refresh()
        Alt(true)
        assert(not tips.PanelOwner(), "a forbidden game tooltip must not acquire an owner")
        g.unitTooltipProvider = "MSUF"
        tips.Refresh()
        Alt(false)
        Alt(true)
        assert(tips.PanelOwner() == pFrame, "the panel must open even when the game tooltip is inaccessible")
        Alt(false)
        assert(not tips.PanelOwner() and native:IsShown() == nativeShown, "Alt release must close only the live panel")
        g.unitTooltipAnchor = "FIXED"
        tips.Refresh()
        ns.Require("MSUF_Tooltip_ShowEditPreview", "release apply")()
        local sample, handle, watcher
        for _, frame in ipairs(h.world.widgets.frames) do
            if frame:GetName() == "MSUF_TooltipDragHandle" then handle, sample = frame, frame:GetParent() end
            local handler = frame:GetScript("OnEvent")
            if type(handler) == "function" and debug.getinfo(handler, "S").source:match("MSUF_UnitTooltips%.lua$") then
                watcher = frame
            end
        end
        assert(sample and sample:IsShown() and handle:IsShown() and watcher, "missing tooltip preview or watcher")
        local function Preview(text, watching, message)
            assert(sample:IsShown() and handle:IsShown() and sample.name:GetText() == text
                and watcher:IsEventRegistered("MODIFIER_STATE_CHANGED") == watching, message)
        end
        local placeholder = assert(sample.name:GetText())
        Alt(true)
        local live = sample.name:GetText()
        assert(live and live ~= "" and live ~= placeholder, "Alt must show the live player over the sample")
        Alt(false)
        Preview(placeholder, true, "releasing Alt must restore the draggable tooltip sample")
        Mode("ALWAYS")
        Preview(live, false, "Always must restore the player and stop watching Alt")
        Mode("MODIFIER")
        Preview(placeholder, true, "returning to Alt-only must reacquire the live player over the sample")
        Alt(true)
        Preview(live, true, "Alt must reopen after reacquisition")
        Alt(false)
        Preview(placeholder, true, "Alt release after reacquisition must restore the sample")
        pFrame.mouseOver = false
        MenuWorld.FireScript(pFrame, "OnLeave")
        Preview(placeholder, false, "leaving must stop watching Alt")
        Mode("ALWAYS")
        pFrame.mouseOver = true
        MenuWorld.FireScript(pFrame, "OnEnter")
        Preview(live, false, "Always must replace the sample before a preview repaint")
        ns.Require("MSUF_Tooltip_ShowEditPreview", "release apply")()
        Mode("MODIFIER")
        Alt(true)
        Preview(placeholder, false, "a repainted sample alone must never adopt the previous player")
        Alt(false)
        pFrame.mouseOver = false
        MenuWorld.FireScript(pFrame, "OnLeave")
        Mode("ALWAYS")
        pFrame.mouseOver = true
        MenuWorld.FireScript(pFrame, "OnEnter")
        Preview(live, false, "a fresh Always hover must replace the sample")
        Mode("MODIFIER")
        Preview(placeholder, true, "switching the fresh hover to Alt-only must restore the sample immediately")
        Alt(true)
        Preview(live, true, "Alt must reopen the fresh hover")
        Mode("ALWAYS")
        Preview(live, false, "Always must stop watching even with Alt held")
        Mode("MODIFIER")
        Preview(live, true, "switching with Alt held must keep the player and subscribe")
        Alt(false)
        Preview(placeholder, true, "releasing a held Alt after switching must restore the sample")
        ns.Require("MSUF_Tooltip_HideEditPreview", "release apply")()
        g.unitTooltipAnchor = "CURSOR"
        g.unitTooltipMode = "ALWAYS"
        tips.Refresh()
        assert(tips.PanelOwner() == pFrame, "Always must restore the stationary hover")
        g.unitTooltipMode = "NEVER"
        tips.Refresh()
        assert(tips.hoverInert and not tips.PanelOwner(), "Never must still close the tooltip")
        pFrame.mouseOver = mouseOver
        MenuWorld.FireScript(pFrame, "OnLeave")
        g.unitTooltipProvider, g.unitTooltipAnchor, g.unitTooltipMode, g.unitTooltipModifier = provider, anchor, mode, modifier
        tips.Refresh()
    end
    if gt1 then gt1.IsForbidden = pf1 end
    if gt2 then gt2.IsForbidden = pf2 end
    env.MSUF_DB.player.nameTextMouseover = prevNameHover
    M.RequestUnitDomains("player", "TEST", { text = true })
    Settle()

    -- B6: Additional group pet frame unregisters all 4 unit events on Hide and rebinds on Show.
    local petHeader = env.CreateFrame("Frame", nil, env.UIParent)
    petHeader._msufAdditionalKind, petHeader._msufAdditionalPrefix = "party", "pets"
    local petBtn = env.CreateFrame("Button", nil, petHeader)
    petBtn.Health = env.CreateFrame("StatusBar", nil, petBtn)
    petBtn.Health.Name = petBtn.Health:CreateFontString(nil, "OVERLAY")
    petBtn.Health.Background = petBtn.Health:CreateTexture(nil, "BACKGROUND")
    petBtn:Show()
    GF.AdditionalUnitOnLoad(petBtn)
    assert(petBtn._msufListenShown == true, "additional pet button must set _msufListenShown")
    petBtn:SetAttribute("unit", "partypet1")
    MenuWorld.FireScript(petBtn, "OnAttributeChanged", "unit", "partypet1")
    assert(petBtn:IsEventRegistered("UNIT_HEALTH") and petBtn:IsEventRegistered("UNIT_NAME_UPDATE"),
        "visible additional pet button did not register unit events")
    petBtn:Hide()
    MenuWorld.FireScript(petBtn, "OnHide")
    assert(not petBtn:IsEventRegistered("UNIT_HEALTH") and not petBtn:IsEventRegistered("UNIT_MAXHEALTH")
        and not petBtn:IsEventRegistered("UNIT_NAME_UPDATE") and not petBtn:IsEventRegistered("UNIT_CONNECTION"),
        "hidden additional pet button must unregister all 4 health/name/connection events")
    petBtn:Show()
    MenuWorld.FireScript(petBtn, "OnShow")
    assert(petBtn:IsEventRegistered("UNIT_HEALTH") and petBtn:IsEventRegistered("UNIT_NAME_UPDATE"),
        "re-shown additional pet button did not re-register unit events")
end)
if flavor == "Mainline" then
    Case("priority-aura-bars", function()
        local function Lane()
            return { enabled = true, max = 2, perRow = 2, size = 16, spacing = 1, trackedEnabled = false, showAuraBars = true }
        end
        local raid, style = GF.GetConf("raid"), {}
        raid.enabled, GF.GetPriorityConf().enabled = true, true
        raid.auras = { enabled = true, renderer = "CUSTOM", buff = Lane(), debuff = Lane(), externals = { enabled = false } }
        raid.auras.buff.auraBarStyle = style
        h:SetRaid(20, { 2, 3, 4, 5 })
        GF.InvalidateCompiledSpecs("raid")
        h:Event("GROUP_ROSTER_UPDATE")
        GF.RefreshHeaderLayout()
        h:RunDeferred()
        assert(GF.GetPriorityBaseKind() == "raid")
        local function Inspect(part, combined)
            style.combineDebuffs = combined
            GF.InvalidateCompiledSpecs("raid")
            local ui = Rows.Open(mw, "priority", part)
            assert(ui.inspectedKey == part)
            for pass = 1, 2 do
                local frame = assert(ui.prioritySample:Refresh())
                h:RunDeferred()
                local pool, hosts = frame._msufGFFrameAuraPreviews, frame._msufGFFrameAuraPreviewHosts
                assert(pool.used == 4 and (not not frame._msufGFCombinedAuraBars) == combined)
                for i = 1, 4 do
                    local bar, kind = pool[i], i <= 2 and "buff" or "debuff"
                    assert(bar._sceneAuraKind == kind and bar._sceneAuraLayoutHost == hosts[combined and "buff" or kind])
                    -- A shown bar can still be hidden by a parent other than its anchor.
                    while bar do
                        assert(bar:IsShown(), part .. " hid a " .. kind .. " bar on pass " .. pass)
                        bar = bar:GetParent()
                    end
                end
            end
        end
        Inspect("Textures", false)
        Inspect("Textures", true)
        Inspect("Frame Outline", true)
        Inspect("Textures", false)
    end)
end
Case("tooltip-unknown-level", function()
    -- A level of -1 reads ?? like on the frame and keeps the rest of its line; an unreadable level adds nothing.
    local tips, target, unit, saved, wrong = ns.Tooltips, assert(ns.UF.GetFrame("target")), {}, {}, {}
    for name, answer in pairs({
        UnitExists = function() return true end,
        UnitIsPlayer = function() return unit.player == true end,
        UnitLevel = function() return unit.level end,
        UnitClassification = function() return unit.class end,
        UnitRace = function() return unit.race end,
        UnitCreatureType = function() return "Beast" end,
    }) do saved[name], env[name] = rawget(env, name) or false, answer end
    local native = tips.NativeUnitTooltip or env.GameTooltip
    local forbidden = native.IsForbidden
    native.IsForbidden = function() return true end
    local function Check(expected, level, class, race)
        unit.level, unit.class, unit.race, unit.player = level, class, race, class == nil
        assert(tips.ShowUnit(target, "target", { provider = "MSUF", ignoreMode = true }))
        local panel
        for _, frame in ipairs(h.world.widgets.frames) do
            if frame:GetName() == "MSUF_PlayerInfoFrame" then panel = frame end
        end
        local text = assert(panel and panel:IsShown() and panel.line2:GetText(), "missing tooltip panel")
        if text ~= expected then wrong[#wrong + 1] = "expected [" .. expected .. "], got [" .. text .. "]" end
        tips.HideUnit(target)
    end
    Check("Level 80 (Elite)", 80, "elite")
    Check("Level 83 (Boss)", 83, "worldboss")
    Check("Level 80", 80, "normal")
    Check("Level 80 Orc Rogue", 80, nil, "Orc")
    Check("Level 80 Rogue", 80)
    Check("Level ?? (Boss)", -1, "worldboss")
    Check("Level ?? (Elite)", -1, "elite")
    Check("Level ?? (Rare Elite)", -1, "rareelite")
    Check("Level ??", -1, "normal")
    Check("Level ?? Orc Rogue", -1, nil, "Orc")
    Check("Level ?? Rogue", -1)
    for _, level in ipairs({ false, 0, -1 }) do
        -- No answer, a unit without a level, then a -1 the client keeps secret.
        secretValue = level == -1 and level or nil
        Check("", level or nil, "worldboss")
        Check("Rogue", level or nil, nil, "Orc")
    end
    -- An unknown level stands on its own when the client keeps the rest secret.
    secretValue = "worldboss"
    Check("Level ??", -1, "worldboss")
    Check("Level 83", 83, "worldboss")
    secretValue = "Orc"
    Check("Level ?? Rogue", -1, nil, "Orc")
    Check("Level 80 Rogue", 80, nil, "Orc")
    secretValue = nil
    local L, boss, race = ns.L, rawget(ns.L, "Level %d (%s)"), rawget(ns.L, "Level %d %s %s")
    L["Level %d (%s)"], L["Level %d %s %s"] = "Stufe %d: %s", "%d. Stufe, %s %s"
    Check("Stufe 83: Boss", 83, "worldboss")
    Check("Stufe ??: Boss", -1, "worldboss")
    Check("80. Stufe, Orc Rogue", 80, nil, "Orc")
    Check("??. Stufe, Orc Rogue", -1, nil, "Orc")
    L["Level %d (%s)"], L["Level %d %s %s"] = boss, race
    for name, answer in pairs(saved) do env[name] = answer or nil end
    native.IsForbidden = forbidden
    assert(#wrong == 0, table.concat(wrong, "; "))
end)
Case("raid-preview-size", function()
    local function Raid() return GF.GetConf("raid") end
    local c = Raid()
    c.enabled, c.frameScaleMode, c.layoutTiersEnabled = true, "off", true
    c.width, c.height = 80, 32
    c.tier20Width, c.tier20Height = 110, 45
    c.tier25Width, c.tier25Height = 125, 50
    h:SetRaid(20, { 2, 3, 4, 5 })
    h:Event("GROUP_ROSTER_UPDATE")
    GF.RefreshHeaderLayout()
    Settle()
    local function Open()
        local ui = Rows.Open(mw, "raid", "Member frame")
        Settle()
        return assert(ui.groupBox._msuf2SelectionBar), ui
    end
    local bar, ui = Open()
    local function Submit(edit, value)
        assert(edit:IsVisible() and edit:IsEnabled(), "raid preview size input unavailable")
        MenuWorld.FireScript(edit, "OnEditFocusGained")
        edit:SetText(tostring(value))
        MenuWorld.FireScript(edit, "OnEnterPressed")
        Settle()
    end
    assert(tonumber(bar.editW:GetText()) == 110 and tonumber(bar.editH:GetText()) == 45,
        "raid preview size must show active raid overrides")
    local part, row = Rows.Find(ui, "gf_raid.width")
    assert(not ui.mod.adapter.PreviewField(ui, part, row), "overridden width hid the base row")
    Submit(bar.editW, 135)
    Submit(bar.editH, 55)
    assert(c.width == 80 and c.height == 32 and c.tier20Width == 135 and c.tier20Height == 55)
    local width, height = GF.GetScaledFrameMetrics("raid", nil, true)
    assert(width == 135 and height == 55, "edited dimensions did not reach raid layout")
    M.ClearHistory()
    MenuWorld.FireScript(bar.resetButton, "OnClick")
    Settle()
    assert(c.tier20Width == GF.GetProfileDefault("raid", "tier20Width")
        and c.tier20Height == GF.GetProfileDefault("raid", "tier20Height") and c.width == 80 and c.height == 32)
    assert(M.Undo(), "raid size reset has no undo")
    Settle()
    c = Raid()
    assert(c.tier20Width == 135 and c.tier20Height == 55, "undo must restore both raid overrides")
    c.tier20Height = 0
    bar = Open()
    Submit(bar.editW, 480)
    Submit(bar.editH, 12)
    assert(c.tier20Width == 480 and c.width == 80 and c.tier20Height == 0 and c.height == 16,
        "each axis must use its own key and bounds")
    MenuWorld.FireScript(bar.editW, "OnEditFocusGained")
    bar.editW:SetText("175")
    h:SetRaid(25)
    h:Event("GROUP_ROSTER_UPDATE")
    MenuWorld.FireScript(bar.editW, "OnEnterPressed")
    Settle()
    assert(GF.GetLayoutTier("raid") == "tier25", "roster change did not switch raid sizes")
    assert(c.tier20Width == 480 and c.tier25Width == 125 and c.width == 80, "stale edit crossed raid sizes")
    c.layoutTiersEnabled = false
    bar = Open()
    Submit(bar.editW, 155)
    assert(c.width == 155 and c.tier25Width == 125, "disabled overrides must leave W editing the base")
end)
Case("portrait-shield-light", function()
    local function Set(key, value)
        M.UnitPage.SetPortraitValue("player", key, value)
    end
    Set("portraitMode", "LEFT")
    Set("portraitRender", "2D")
    Set("portraitSizeOverride", 42)
    Set("portraitShape", "SHIELD")
    Set("portraitBorderStyle", "SOLID")
    Set("portraitBorderThickness", 2)
    Set("portraitBorderArt", "RELIEF")
    Set("portraitBorderDirection", "UP")
    Settle()
    local holder = assert(player.MSUFPortraitHolder)
    local art, mask = assert(holder.artBorder), assert(holder.mask)
    local maskPath = mask:GetTexture()
    local prefix = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Borders\\msuf_portrait_ring_"
    local function CheckShield(direction)
        local p = player.MSUFSpec.portrait
        assert(p.shape == "SHIELD" and p.border.direction == direction and holder.artBorder == art and art:IsShown())
        assert(player.portrait:GetMaskTexture(1) == mask and mask:GetTexture() == maskPath, "shield mask changed")
        assert(table.concat({ art:GetTexCoord() }, ",") == "0,0,0,1,1,0,1,1", "shield rim rotated for " .. direction)
        local file = direction == "UP" and "shield.png" or "shield_" .. direction:lower() .. ".tga"
        assert(art:GetTexture() == prefix .. file, "wrong shield lighting for " .. direction)
    end
    CheckShield("UP")
    for _, direction in ipairs({ "RIGHT", "DOWN", "LEFT", "UP" }) do
        Set("portraitBorderDirection", direction)
        Settle()
        CheckShield(direction)
    end
    Set("portraitShape", "CIRCLE")
    Set("portraitBorderDirection", "RIGHT")
    Settle()
    assert(art:GetTexture() == prefix .. "circle.tga" and table.concat({ art:GetTexCoord() }, ",") == "0,1,1,1,0,0,1,0",
        "circle should still rotate the original relief")
    Set("portraitShape", "SHIELD")
    Settle()
    CheckShield("RIGHT")
    Set("portraitBorderArt", "FLAT")
    Settle()
    assert(not art:IsShown(), "flat shield retained relief")
end)
Case("group-copy-look", function()
    -- Raid has only legacy fill switches. Copying it must also clear Party's explicit styles.
    local plan = M.CopyPlan
    local fields = {
        bars = { "reverseFill", "healthLossStyle", "healthGainStyle", "healthEdgeStyle", "smoothFill", "chunkedFill", "emberFill", "healFlash" },
        texts = { "nameNoEllipsis", "nameBarR", "nameBarG", "nameBarB", "nameBarAlpha" },
        layout = { "width", "nameBarHeight", "nameBarEnabled" },
    }
    local party = { width = 181, nameBarHeight = 17, nameBarEnabled = true, nameNoEllipsis = true,
        nameBarR = 1, nameBarG = .3, nameBarB = 0, nameBarAlpha = .7, reverseFill = true,
        healthLossStyle = "instant", healthGainStyle = "none", healthEdgeStyle = "flare",
        smoothFill = false, chunkedFill = false, emberFill = false, healFlash = false }
    local raid = { width = 105, nameBarHeight = 13, nameBarEnabled = true, nameNoEllipsis = false,
        nameBarR = 0, nameBarG = .1, nameBarB = 1, nameBarAlpha = 0, reverseFill = false,
        smoothFill = true, chunkedFill = true, emberFill = true, healFlash = true }
    local initial = { party = party, raid = raid }
    for kind, values in pairs(initial) do
        local conf = GF.GetConf(kind)
        for _, keys in pairs(fields) do
            for _, key in ipairs(keys) do conf[key] = values[key] end
        end
    end
    -- The raid preview retired the party header captured at startup.
    h:SetRoster({ "player", "party1", "party2" })
    h:Event("GROUP_ROSTER_UPDATE")
    GF.RefreshAll()
    Settle()
    local function TargetSpec(dst)
        if dst == "raid" then return assert(GF.CompileSpec(dst)) end
        local frame = assert(GF.FrameForUnit("party1"), "missing live party member")
        return assert(frame.MSUFSpec, "live party member has no compiled spec")
    end
    local function Copy(src, dst, action)
        local label = src .. " to " .. dst .. " " .. action
        local function Check(conf, selected, spec)
            for category, keys in pairs(fields) do
                local take = selected == category or selected == "sync" and category ~= "layout"
                local expected = initial[take and src or dst]
                for _, key in ipairs(keys) do
                    assert(conf[key] == expected[key], label .. " copied the wrong " .. key)
                end
                if spec and category == "bars" then
                    local hp = spec.health
                    assert(hp.lossStyle == (expected.healthLossStyle or "ember") and hp.gainStyle == (expected.healthGainStyle or "glow")
                        and hp.edgeStyle == (expected.healthEdgeStyle or "none"), label .. " stale health effects")
                elseif spec and category == "texts" then
                    local strip = spec.group
                    assert(strip.nameBarR == expected.nameBarR and strip.nameBarG == expected.nameBarG
                        and strip.nameBarB == expected.nameBarB and strip.nameBarAlpha == expected.nameBarAlpha, label .. " stale strip")
                end
            end
        end
        M.ClearHistory()
        if action == "sync" then
            local ui = Rows.Open(mw, src, "Whole group")
            local actions = ui.mod.adapter.Actions(ui.partByKey["Whole group"], src, ui)
            assert(actions[1].label == "Sync look to all groups")
            actions[1].click()
        else
            local manual = {}
            for _, chip in ipairs(plan.CHIPS) do manual[chip.id] = chip.id == action end
            plan.Begin()
            local count, trial = plan.Trial(src, dst, manual)
            assert(count > 0 and plan.Try(src, dst, manual, nil, true) == count, label .. " preview count")
            Check(trial["gf_" .. dst], action)
            Check(GF.GetConf(dst))
            assert(plan.Run({ { src, dst } }, manual, label) == 1)
        end
        Settle()
        Check(GF.GetConf(dst), action, TargetSpec(dst))
        assert(M.Undo(), label .. " undo refused")
        Settle()
        Check(GF.GetConf(dst), nil, TargetSpec(dst))
    end
    for _, action in ipairs({ "bars", "texts", "layout", "sync" }) do
        Copy("party", "raid", action)
        Copy("raid", "party", action)
    end
end)
Case("legacy-shared-outline", function()
    local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
    env.C_EncodingUtil = codec.New()
    env.Enum.CompressionMethod, env.Enum.CompressionLevel = codec.CompressionMethod, codec.CompressionLevel
    local target = assert(ns.UF.GetFrame("target"))
    local function Check(width, switch)
        Settle()
        local bars, border = env.MSUF_DB.bars, target.MSUFSpec.border
        assert(bars.barOutlineThickness == width and border.thickness == width, "shared width was lost")
        assert(bars.showBarBorder == switch and border.enabled == (switch and width > 0),
            "legacy switch vetoed the shared outline")
    end
    local function Import(switch)
        local fields = switch and "showBarBorder=true,barOutlineThickness=0" or "showBarBorder=false"
        assert(ns.PublicGlobals.MSUF_ImportFromString(
            '{addon="MSUF",fmt=2,schema=600,kind="all",payload={general={},player={},bars={' .. fields .. '}}}'))
        Check(0, switch)
        M.ClearHistory()
    end
    local function CheckHistory(width, previous)
        Check(width, true)
        assert(M.Undo())
        Check(0, previous)
        assert(M.Redo())
        Check(width, true)
    end
    Import(false)
    local _, row, ui = Rows.Show(mw, "all frames", "bars.barOutlineThickness")
    M.EditorSpecs.RowAccess(row, M.EditorSpecs.ScopeOf(ui, row)).write(3)
    CheckHistory(3, false)
    for _, switch in ipairs({ true, false }) do
        Import(switch)
        local widget, setting, editor = Rows.Show(mw, "player", function(candidate)
            return candidate.control == "menu2.opt.bars.global.outline.thickness"
        end)
        widget._msuf2CommandAction.set(4)
        Check(0, switch)
        assert(player.MSUFSpec.border.thickness == 4 and player.MSUFSpec.border.enabled == switch)
        local holder = editor.currentRows.widgets[setting.key]
        if not holder.styleApplyAll:IsShown() then MenuWorld.FireScript(holder.styleDefault, "OnClick", "RightButton") end
        assert(holder.styleApplyAll:IsVisible() and holder.styleApplyAll:IsEnabled())
        M.ClearHistory()
        MenuWorld.FireScript(holder.styleApplyAll, "OnClick", "LeftButton")
        CheckHistory(4, switch)
    end
    for _, page in ipairs({ "frame_defaults", "opt_bars" }) do
        for _, switch in ipairs({ true, false }) do
            Import(switch)
            Rows.Show(mw, "all frames", "bars.barOutlineThickness")
            assert(M.ResetPageToDefaults(page))
            CheckHistory(1, switch)
        end
    end
    Import(false)
    assert(M.ResetPageToDefaults("opt_fonts"))
    Check(0, false)
end)
Case("import-auras-on-the-portrait", function()
    -- An import asks for the auras before it applies the frames whose portrait they stand on.
    local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
    env.C_EncodingUtil = codec.New()
    env.Enum.CompressionMethod, env.Enum.CompressionLevel = codec.CompressionMethod, codec.CompressionLevel
    local api, auras, classic = ns.PublicGlobals, ns.MSUF_Auras3, ns.Client.IsClassic
    local target, active = assert(ns.UF.GetFrame("target")), env.MSUF_ActiveProfile
    local before = assert(api.MSUF_ExportSelectionToString("all"))
    local dots = auras.MenuModel.ResetCustomContainer("target", 4)
    dots.enabled, dots.portraitIcon = true, true
    assert(auras.MenuModel.AddCustomContainerSpell("target", 4, "589"))
    local function Export(mode, kind)
        env.MSUF_DB.target.portraitMode = mode
        return assert(api.MSUF_ExportSelectionToString(kind))
    end
    local off, frames, on = Export("OFF", "all"), Export("OFF", "unitframe"), Export("LEFT", "all")
    M.RequestUnitDomains("target", "TEST", { auras = true })
    Settle()
    -- The next frame: the addon's scheduler, then the timers.
    local scheduler = assert(ns.Scheduler.frame)
    local function NextFrame()
        local update = scheduler:GetScript("OnUpdate")
        if update then update(scheduler, 1 / 60) end
    end
    local function Apply() NextFrame() Settle() end
    -- The first import can also start the one-time font probe, whose own refresh is not counted here.
    assert(api.MSUF_ImportFromString(on))
    Apply()
    local apply, builds = ns.UF.ApplyElementToFrame, 0
    ns.UF.ApplyElementToFrame = function(frame, element, ...)
        if frame == target and element == "Auras" then builds = builds + 1 end
        return apply(frame, element, ...)
    end
    local function Check(place, when)
        local lanes = (classic and target._msufA3State.config or target.Auras._msufA3Config).lanes
        local at = lanes.targetDotPortrait and "portrait" or lanes.custom4 and "bar" or "nowhere"
        assert(at == place, when .. ": the DoTs stand at the " .. at .. " instead of the " .. place)
        -- Retail updates its containers in place; Classic rebuilds the lanes, once per import.
        assert(not classic or builds == 1, when .. ": " .. builds .. " aura rebuilds")
        builds = 0
    end
    local function Import(text, place, when)
        assert(api.MSUF_ImportFromString(text))
        Apply()
        Check(place, when)
    end
    builds = 1
    Check("portrait", "at the start")
    Import(off, "bar", "after an import without the portrait")
    Import(on, "portrait", "after an import with the portrait")
    Import(frames, "bar", "after a Unit frames import")
    assert(api.MSUF_ImportExternal(on, active))
    Apply()
    Check("portrait", "after an external import")
    if classic then
        local reason = "MSUF_PROFILE_IMPORT_AURAS"
        auras.ApplyFontsFromGlobal("target", reason)
        auras.ApplyFontsFromGlobal("player", reason)
        assert(builds == 0, "a scoped import did not wait for the frames")
        Apply()
        Check("portrait", "after a scoped import")
        auras.ApplyFontsFromGlobal("player", reason)
        auras.ApplyFontsFromGlobal(nil, reason)
        Apply()
        Check("portrait", "after a scoped and a full import")
        -- Combat can begin before the next frame: the work waits for its end.
        assert(api.MSUF_ImportFromString(off))
        h.widgets:SetCombat(true)
        NextFrame()
        assert(builds == 0, "the import rebuilt auras in combat")
        h.widgets:SetCombat(false)
        local driver = assert(auras._deferredAuraRuntimeFrame)
        assert(driver:IsEventRegistered("PLAYER_REGEN_ENABLED"), "the import does not wait for the end of combat")
        driver:GetScript("OnEvent")(driver, "PLAYER_REGEN_ENABLED")
        Apply()
        assert(not driver:IsEventRegistered("PLAYER_REGEN_ENABLED"), "the finished import still listens for combat")
        Check("bar", "after combat")
        -- An import can also start in combat: the frames wait for its end too, and the auras for the frames.
        -- The aura driver goes first here, whatever order the frames were created in.
        local function CombatEnds()
            h.widgets:SetCombat(false)
            driver:GetScript("OnEvent")(driver, "PLAYER_REGEN_ENABLED")
        end
        h.widgets:SetCombat(true)
        assert(api.MSUF_ImportExternal(on, active))
        NextFrame()
        assert(builds == 0, "an import in combat rebuilt auras")
        CombatEnds()
        h:Event("PLAYER_REGEN_ENABLED")
        Apply()
        Check("portrait", "after an import in combat")
        -- Another refresh at combat end, as the font recovery asks for one, and a new fight before the frames are applied.
        h.widgets:SetCombat(true)
        assert(api.MSUF_ImportExternal(off, active))
        NextFrame()
        h.widgets:SetCombat(false)
        auras.RefreshAll()
        assert(builds == 0, "a refresh at combat end overtook the frames")
        CombatEnds()
        h.widgets:SetCombat(true)
        assert(auras._FlushDeferredAuraRuntime() == false and builds == 0, "the next fight did not stop the auras")
        assert(driver:IsEventRegistered("PLAYER_REGEN_ENABLED"), "the next fight lost the import")
        CombatEnds()
        h:Event("PLAYER_REGEN_ENABLED")
        Apply()
        Check("bar", "after an import in combat and a second fight")
        assert(not driver:IsEventRegistered("PLAYER_REGEN_ENABLED"), "the finished import still listens for combat")
    end
    assert(api.MSUF_ImportIntoNewProfile("Imported auras", on))
    Apply()
    Check("portrait", "after an import into a new profile")
    ns.UF.ApplyElementToFrame = apply
    assert(api.MSUF_SwitchProfile(active) ~= false)
    Apply()
    assert(api.MSUF_DeleteProfile("Imported auras") ~= false)
    assert(api.MSUF_ImportFromString(before))
    Apply()
    M.ClearHistory()
end)
Case("resource-label-reset", function()
    local create, factory = ns.MSUF_CreateFactoryDefaultProfile, M.DeepCopy(env.MSUF_DB)
    ns.MSUF_CreateFactoryDefaultProfile = function() return M.DeepCopy(factory) end
    local slots = { "Left", "Center", "Right" }
    local function Labels(kind, scope, prefix)
        local db = env.MSUF_DB
        for _, slot in ipairs(slots) do
            local key = prefix .. slot
            factory[scope][key], factory[scope][key .. "Custom"] = "NONE", nil
            db[scope][key], db[scope][key .. "Custom"] = "CUSTOMTEXT", kind .. slot
        end
        return function(reset)
            local current = env.MSUF_DB[scope]
            for _, slot in ipairs(slots) do
                local key = prefix .. slot
                assert(current[key] == (reset and "NONE" or "CUSTOMTEXT"), key)
                local label = current[key .. "Custom"]
                if reset then assert(label == nil, key .. " kept its custom label")
                else assert(label == kind .. slot, key .. " lost its custom label") end
            end
        end
    end
    local hp = Labels("hp", "bars", "playerHPBarText")
    local power = Labels("power", "player", "powerText")
    for _, kind in ipairs({ "hp", "power" }) do
        local function Check(reset)
            Settle()
            hp(reset and kind == "hp")
            power(reset and kind == "power")
        end
        M.ClearHistory()
        M.ClassPowerWorkspace.ResetToDefaults(kind)
        Check(true)
        assert(M.Undo())
        Check(false)
        assert(M.Redo())
        Check(true)
        assert(M.Undo())
        Check(false)
    end
    ns.MSUF_CreateFactoryDefaultProfile = create
end)
Case("party-health-texture-inheritance", function()
    -- Earlier cases may have imported a profile or left the roster in a raid.
    local party = env.MSUF_DB.gf_party
    party.enabled, party.showPlayer, party.healthColorMode = true, true, "CLASS"
    h:SetRoster({ "player", "party1", "party2" })
    h:Event("GROUP_ROSTER_UPDATE")
    GF.RefreshHeaderLayout()
    Settle()
    local function Pick(scope, key, mode)
        local widget = Rows.Show(mw, scope, key)
        for _, button in ipairs(widget.buttons) do
            if button._msuf2Value == mode then
                assert(widget:IsEnabled() and button:IsVisible() and button:IsEnabled(), "unavailable " .. key .. " tile")
                MenuWorld.FireScript(button, "OnClick", "LeftButton")
                Settle()
                return
            end
        end
        error("missing " .. key .. " tile " .. mode)
    end
    local function Tint(scope, label, r, g, b)
        for _, frame in ipairs(mw.world.widgets.frames) do
            local dots = frame.dots
            if type(dots) == "table" and dots.ui and dots.ui.scope == scope and frame:IsVisible() and frame:IsEnabled() then
                for _, source in ipairs(dots.sources) do
                    for _, target in ipairs(source.targets and source.targets() or {}) do
                        if target.label == label then
                            assert(not target.isEnabled or target.isEnabled(), "unavailable " .. label)
                            target.setRGB(r, g, b)
                            Settle()
                            return
                        end
                    end
                end
            end
        end
        error("missing " .. scope .. " palette target " .. label)
    end
    local function Check(mode, own)
        local field, _, ui = Rows.Show(mw, "party", "gf_party.barTexture")
        ui:RefreshSelection()
        Settle()
        local bars, health = assert(field._msuf2TileBars), GF.CompileSpec("party").health
        local rgb = assert(bars.fill.vertexColor)
        assert(health.mode == mode and bars.fill:IsVisible())
        assert((health.r == 1 and health.g == 0 and health.b == 0) == own,
            ("unexpected Party fixture color %s own=%s rgb=%s/%s/%s"):format(mode, tostring(own), health.r, health.g, health.b))
        if not own and mode == "unified" then assert(health.r == 0 and health.g == 0 and health.b == 1) end
        assert(rgb[1] == health.r and rgb[2] == health.g and rgb[3] == health.b,
            "Party texture must match the effective " .. mode .. " health color")
        assert(bars.rest:IsVisible() == (mode == "dark"), "wrong Party texture dark portion")
    end
    for _, mode in ipairs({ "unified", "dark" }) do
        Pick("all frames", "general.barMode", mode)
        if mode == "unified" then Tint("all frames", "Unified bar color", 0, 0, 1) end
        Pick("party", "gf_party.gfBarMode", mode)
        assert(party.gfBarMode == mode, "Party did not take its own " .. mode)
        Tint("party", "Health bar color", 1, 0, 0)
        local prefix = mode == "dark" and "gfDark" or "gfUnified"
        local function SavedRed()
            assert(party[prefix .. "R"] == 1 and party[prefix .. "G"] == 0 and party[prefix .. "B"] == 0,
                mode .. " Party swatch must stay red")
        end
        SavedRed()
        Check(mode, true)
        local back = Rows.Show(mw, "party", "gf_party.gfBarMode")._msuf2TileHolder.ownBack
        assert(back:IsVisible() and back:IsEnabled())
        MenuWorld.FireScript(back, "OnClick", "LeftButton")
        Settle()
        assert(party.gfBarMode == nil and party.healthColorMode == "CLASS")
        SavedRed()
        Check(mode, false)
        local fallback = party.healthColorMode
        party.healthColorMode = nil
        Check(mode, false)
        party.healthColorMode = fallback
        Pick("party", "gf_party.gfBarMode", mode)
        Check(mode, true)
    end
end)
Case("all-frames-looks", function()
    local db = env.MSUF_DB
    local g = db.general
    local before = {}
    local function Set(t, key, value)
        before[#before + 1] = { t, key, t[key] }
        t[key] = value
    end
    Set(db.gf_party, "enabled", true)
    Set(g, "groupFramesOff", false)
    Set(g, "castbarPlayerBackend", "MSUF")
    Set(g, "castbarTargetBackend", "MSUF")
    Set(g, "enablePlayerCastbar", true)
    Set(g, "enableTargetCastbar", true)
    Set(g, "castbarFillDirection", "RTL")
    Set(g, "castbarOpositeDirectionTarget", true)
    Set(g, "playerCastbarOverrideEnabled", true)
    Set(g, "playerCastbarOverrideMode", "CUSTOM")
    Set(g, "playerCastbarOverrideR", .23)
    Set(g, "playerCastbarOverrideG", .45)
    Set(g, "playerCastbarOverrideB", .67)
    local function Open(kind)
        local ui = assert(M.LooksPage.Select(kind))
        Settle()
        assert(ui.customize:IsVisible() and ui.preview.scene:IsVisible(), kind .. " lost its shared preview")
        return ui.preview
    end
    local view = Open("units")
    local cells = view.cells
    assert(cells.party:IsVisible() and #cells.party.pictures == 4, "missing party stack")
    local playerCast, targetCast = cells.player.pictures[1].cast, cells.target.pictures[1].cast
    assert(playerCast:IsVisible() and targetCast:IsVisible(), "missing castbar preview")
    local r, green, b = playerCast:GetStatusBarColor()
    assert(r == .23 and green == .45 and b == .67, "player castbar ignored custom color")
    assert(playerCast:GetReverseFill() and not targetCast:GetReverseFill(), "wrong castbar direction")
    g.groupFramesOff, g.castbarPlayerBackend, g.castbarTargetBackend = true, "FORCE_OFF", "HIDE"
    view.Refresh()
    assert(not cells.party:IsVisible(), "disabled Group Frames left a clickable Party stack")
    assert(not playerCast:IsVisible() and not targetCast:IsVisible(), "legacy switches overrode hidden castbars")
    g.groupFramesOff, g.castbarPlayerBackend, g.castbarTargetBackend = false, "MSUF", "MSUF"
    g.castbarFillDirection = "LTR"
    local groups = Open("groups")
    for _, scope in ipairs({ "party", "raid", "mythicraid", "priority" }) do
        if M.SupportsFrameScope(scope) then
            assert(groups.cells[scope].pictures[1]:IsVisible(), "missing group sample " .. scope)
        end
    end
    local again = Open("units").cells
    assert(again.party:IsVisible() and not again.player.pictures[1].cast:GetReverseFill()
        and again.target.pictures[1].cast:GetReverseFill(), "cached overview did not repaint")

    -- Coming back with nothing changed shows the same pictures: no settings compile, no frame is applied. Every change
    -- that can happen meanwhile (a write, an apply without one, the sample clock) still paints.
    local applied, compiled = 0, {}
    local apply, compileUnit, compileGroup = ns.UF.ApplySceneSpec, ns.UF.Config.CompileSpec, GF.CompileSpecFromConf
    ns.UF.ApplySceneSpec = function(frame, spec, mask, ...)
        if type(mask) == "table" and mask.Health then applied = applied + 1 end
        return apply(frame, spec, mask, ...)
    end
    local function Count(compile)
        return function(key, ...)
            compiled[key] = (compiled[key] or 0) + 1
            return compile(key, ...)
        end
    end
    ns.UF.Config.CompileSpec, GF.CompileSpecFromConf = Count(compileUnit), Count(compileGroup)
    local function Visit(kind)
        applied, compiled = 0, {}
        return Open(kind)
    end
    local function Return(kind) return Visit(kind) and applied end
    local function Written(t, key, value)
        Set(t, key, value)
        ns.ApplyService.NoteWrite()
    end
    Visit("groups")
    Visit("units")
    assert(Return("groups") == 0 and not next(compiled), "an unchanged group overview was painted again")
    assert(Return("units") == 0 and not next(compiled), "an unchanged frame overview was painted again")
    local picture = cells.player.pictures[1]
    local frame = picture.root.units.player:Frame()
    assert(frame:IsVisible() and cells.party.pictures[4].root.units.party:Frame():IsVisible(), "a kept picture stayed hidden")
    -- Combat hides the pictures; its end brings the same ones back.
    local handlers = ns.EventBus.handlers
    local function Signal(event)
        for _, handler in ipairs(handlers[event].list) do
            if handler.key == "MSUF2.FramePicture" then handler.fn(event) return end
        end
        error("the pictures do not hear " .. event)
    end
    applied = 0
    Signal("PLAYER_REGEN_DISABLED")
    assert(not frame:IsVisible(), "combat left a picture visible")
    Signal("PLAYER_REGEN_ENABLED")
    Settle()
    assert(frame:IsVisible() and applied == 0, "the end of combat did not bring the same pictures back")
    picture:SetClock(0.5, true)
    picture:SetClock(nil, true)
    view.Refresh()
    assert(applied == 1, "a moved sample did not return to its static picture")
    Visit("groups")
    -- Change a setting without advancing the write serial. Deliver to the picture
    -- listener alone so unrelated preview surfaces do not enter its compile count.
    Set(db.player, "width", (tonumber(db.player.width) or 200) + 10)
    Signal("CONFIG_APPLIED")
    assert(Return("units") > 0 and compiled.player == 1 and frame:GetWidth() == db.player.width,
        "an apply while hidden did not rebuild the player picture")
    Visit("groups")
    Written(db.player, "width", (tonumber(db.player.width) or 200) + 20)
    Set(db.targettarget, "enabled", false)
    assert(Return("units") > 0 and frame:GetWidth() == db.player.width, "a write while hidden did not repaint the overview")
    assert(compiled.player == 1 and not compiled.targettarget, "an unchanged or switched off frame was compiled")
    assert(compiled.party == 1, "the Party samples compiled the same settings twice")
    Visit("groups")
    assert(not compiled.party, "All groups compiled the Party settings again")
    -- Quiescing the menu also cancels a config refresh queued just before combat.
    Signal("CONFIG_APPLIED")
    M.MenuRuntime:Quiesce("test")
    for _, name in ipairs({ "CONFIG_APPLIED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        assert(not handlers[name] or not handlers[name].index["MSUF2.FramePicture"], "hidden picture listener " .. name)
    end
    assert(M.MenuRuntime:PendingTaskCount() == 0, "queued picture paint survived quiesce")
    M.MenuRuntime:Resume("test")
    assert(Return("units") > 0, "a new session reused pictures without observing intervening changes")
    ns.UF.ApplySceneSpec, ns.UF.Config.CompileSpec, GF.CompileSpecFromConf = apply, compileUnit, compileGroup
    for _, field in ipairs(before) do field[1][field[2]] = field[3] end
end)

Case("all-frames-sample", function()
    local ui = Rows.Open(mw, "all frames")
    local sample = assert(ui.sharedSample)
    local frame = sample.unit:Frame()
    for _, home in ipairs(M.FrameDefaultsStepsData.homes) do
        M.UnitEditorHomes.Open(ui, home.key)
        Settle()
        assert(ui.homeKey == home.key and sample.host:IsVisible() and frame:IsVisible(), home.key .. " has no sample")
        if home.key == "Aura icons" then
            for _, aura in ipairs(sample.auras) do
                assert(aura.bench.buttons[1]:IsVisible(), "missing " .. aura.kind .. " aura")
            end
        end
        if sample.hasDetail then
            assert(ui.castPreview.editorHost:IsVisible() and ui.castPreview.frame:IsVisible(), "missing Castbar detail")
        else
            assert(sample.cast:Frame():IsVisible() and #sample.groupTiles == 2, home.key .. " lost the shared strip")
            for _, tile in ipairs(sample.groupTiles) do assert(tile:Frame():IsVisible(), home.key .. " lost a group frame") end
        end
    end
    local function Write(id, value)
        local widget = Rows.Show(mw, "all frames", function(row) return row.control == "menu2." .. id end)
        widget._msuf2CommandAction.set(value)
        Settle()
    end
    Write("opt.bars.global.temp.max.health.enabled", true)
    assert(frame.tempMaxHealthBar:IsVisible() and frame.tempMaxHealthBar:GetValue() > 0, "missing maximum-health loss")
    Write("opt.bars.global.temp.max.health.enabled", false)
    local prefix = "opt.bars.global.highlight."
    Write(prefix .. "border.mode.dispel.outline.mode", 1)
    Write(prefix .. "border.mode.aggro.outline.mode", 1)
    Write(prefix .. "border.mode.purge.outline.mode", 1)
    if ns.UF.IsManagedUnit("boss1") then Write(prefix .. "boss.target.mode", 1) end
    Write(prefix .. "priority.enabled", true)
    local order = Rows.Show(mw, "all frames", function(row) return row.control == "menu2." .. prefix .. "priority.order.order" end)
    local holder = order:GetParent()
    local nextKey = holder.rows[2].key
    assert(frame._msufBorderVisualSource == holder.rows[1].key, "priority sample did not show the first active highlight")
    local moving = holder.rows[2].frame
    local center = moving.GetCenter
    moving.GetCenter = function() return 0, holder:GetTop() - 11 end
    MenuWorld.FireScript(moving, "OnDragStart", "LeftButton")
    MenuWorld.FireScript(moving, "OnDragStop", "LeftButton")
    moving.GetCenter = center
    local winner = env.MSUF_DB.general.hlPrioOrder[1]
    Settle()
    assert(winner == nextKey, "priority drag did not move the second row")
    assert(frame._msufBorderVisualSource == winner, "priority drag did not repaint the sample")
    local _, row = Rows.Find(ui, function(item) return item.control == "menu2.opt.bars.global.outline.thickness" end)
    M.EditorSpecs.RowAccess(row, "all frames").write(4)
    Settle()
    assert(frame._msufBorderVisualSource == "normal" and frame._msufBorderVisualThickness == 4, "priority hid outline edit")
    Write(prefix .. "priority.enabled", true)
    sample:FocusSection(nil, false)
    Settle()
    assert(frame._msufBorderVisualSource == "normal", "priority still covers the outline after collapse")
    local general = env.MSUF_DB.general
    local previousStyle = general.bossTargetHighlightStyle
    if ns.UF.IsManagedUnit("boss1") then
        general.bossTargetHighlightStyle = "BORDER_ARROW"
        Write(prefix .. "boss.target.mode", 1)
        Write(prefix .. "preview.boss_target", true)
        assert(frame._msufBossTargetIndicator and frame._msufBossTargetIndicator:IsVisible(), "missing Boss Target arrow")
    end
    Write(prefix .. "preview.dispel", true)
    Write(prefix .. "preview.purge", true)
    sample:FocusSection({ homeSection = ui.homes.byKey[ui.homeKey].byName["Purge border"] }, false)
    Settle()
    assert(frame._msufBorderVisualSource == "purge" and not sample.outline:IsShown(), "previous preview hid Purge")
    if ns.UF.IsManagedUnit("boss1") then assert(frame._msufBossTargetIndicator:IsVisible(), "another border displaced the Boss Target arrow") end
    general.bossTargetHighlightStyle = previousStyle
    local shared = "frame.defaults.shared."
    Write(shared .. "status.dead.text.enabled", true)
    assert(frame._msufScene_statusText and frame._msufScene_statusText:IsVisible(), "missing Dead text")
    assert(frame._msufBorderVisualSource == "normal" and not env.MSUF_DispelBorderTestMode
        and not env.MSUF_PurgeBorderTestMode, "border outlived its step")
    Write(shared .. "status.afktext.enabled", true)
    assert(frame._msufScene_statusAFKText:IsVisible() and not frame._msufScene_statusText:IsShown(), "AFK overlaps Dead")
    local focused
    for _, entry in ipairs(ui.entries) do
        if entry.homeSection and entry.homeSection.name == "Dead / Offline Text" then
            focused = true
            sample:FocusSection(entry, false)
            Settle()
            assert(frame._msufScene_statusAFKText:IsVisible(), "unrelated fold cleared AFK")
            sample:FocusSection(entry, true)
            M.UnitEditorHomes.Focus(ui, entry.focusPart, entry)
            Settle()
            assert(frame._msufScene_statusText:IsVisible() and not frame._msufScene_statusAFKText:IsShown(), "lost status focus")
            sample:FocusSection(entry, false)
            Settle()
            assert(not frame._msufScene_statusText:IsShown(), "status remained after fold")
            break
        end
    end
    assert(focused, "no status section to focus")
    if ns.UF.IsManagedUnit("boss1") then
        Write(shared .. "show.boss.number.indicator", true)
        assert(frame.bossNumberText:IsVisible() and frame.bossNumberText:GetText() == "1", "missing Boss number")
    end
    if ns.Client.SupportsThreatText then
        Write(shared .. "show.threat.indicator", true)
        assert(frame.threatIndicatorText:IsVisible(), "missing Threat sample")
    end
    if ns.Client.SupportsPetHappiness then
        Write(shared .. "show.pet.happiness.indicator", true)
        assert(frame.petHappinessIndicatorIcon:IsVisible(), "missing Pet Happiness sample")
    end
    Write(shared .. "text.right", "PERCENT")
    assert(not frame._msufScene_statusAFKText:IsShown() and sample.unit.unit == "player", "status outlived its step")
    for i, unit in ipairs({ sample.unit, sample.groupTiles[1], sample.groupTiles[2] }) do
        local text = unit:Frame().hpText
        local expected = ({ "72%", "84%", "62%" })[i]
        assert(text:IsVisible() and text:GetText() == expected, "expected " .. expected .. ", saw " .. tostring(text:GetText()))
    end
    Write(shared .. "hp.text.right.hide.percent.symbol", true)
    assert(frame.hpText:GetText() == "72", "Hide percent symbol did not repaint")
    Write(shared .. "text.right", "NONE")
    assert(not frame.hpText:IsShown() or frame.hpText:GetText() == "", "hidden health slot still has a label")
end)
-- On Classic the All frames aura samples wear the text colours a live button paints for the same aura.
if ns.Client.IsClassic then Case("aura-sample-text-colors", function()
    local A3, general, target = ns.MSUF_Auras3, env.MSUF_DB.general, assert(ns.UF.GetFrame("target"))
    local Buttons, Tracked = A3._ClassicBackend.Buttons, A3.ClassicVisuals.TimerTracked
    local ui = Rows.Open(mw, "all frames")
    local function RGB(region)
        local r, g, b = region:GetTextColor()
        return ("%.2f/%.2f/%.2f"):format(r or -1, g or -1, b or -1)
    end
    local function Check(label, timer, stacks)
        Settle()
        ui.sharedSample:Refresh()
        local config = assert(A3.ResolveUnitFrameConfig("target", target.MSUFSpec).lanes.buff, "no live buff lane")
        local lane = { config = config, frame = target, root = target, unit = "target", mine = {}, visibleByID = {} }
        local live = Buttons.EnsureButton(lane, 1)
        Buttons.UpdateButton(lane, live, "target", ui.sharedSample.auras[1].bench.samples[1])
        assert(RGB(live.Cooldown) == timer and RGB(live.Count) == stacks,
            label .. ": live timer " .. RGB(live.Cooldown) .. ", stacks " .. RGB(live.Count))
        Buttons.HideButton(live)
        for _, aura in ipairs(ui.sharedSample.auras) do
            local button = aura.bench.buttons[1]
            assert(RGB(button.Cooldown) == timer and RGB(button.Count) == stacks,
                label .. ": " .. aura.kind .. " sample timer " .. RGB(button.Cooldown) .. ", stacks " .. RGB(button.Count)
                .. ", live " .. timer .. ", " .. stacks)
        end
    end
    local function Access(control)
        local part, row = Rows.Find(ui, function(row) return row.control == "menu2.opt.colors.advanced." .. control end)
        assert(row and ui:Reveal("all frames", part.key, row), "no row " .. control)
        return M.EditorSpecs.RowAccess(row, "all frames")
    end
    general.useCustomFontColor, general.fontColor, general.aurasStackCountColor = false, "white", nil
    general.aurasCooldownTextUseBuckets = false
    A3.RefreshAll()
    Check("default", "1.00/1.00/1.00", "1.00/1.00/1.00")
    Access("api.set.global.font.color").set(1, 0, 0)
    Check("red font", "1.00/0.00/0.00", "1.00/1.00/1.00")
    general.aurasStackCountColor = { 0, 1, 0 }
    A3.RefreshAll()
    Check("saved green stacks", "1.00/0.00/0.00", "0.00/1.00/0.00")
    local byTime = Access("auras.cooldown.color.by.time")
    byTime.set(true)
    Check("color by time, 2.7 s left", "1.00/0.55/0.10", "0.00/1.00/0.00")
    -- Above the last threshold the visible sample crosses it on the shared timer driver.
    general.aurasCooldownTextUrgentSeconds = 1
    A3.RefreshAll()
    Check("color by time, warning", "1.00/0.85/0.20", "0.00/1.00/0.00")
    local cooldown = ui.sharedSample.auras[1].bench.buttons[1].Cooldown
    assert(cooldown._msufA3BucketWanted == true, "a sample above its last threshold is not tracked")
    A3.ClassicVisuals.RepaintCooldownBucket(cooldown, env.GetTime() + 2)
    assert(RGB(cooldown) == "1.00/0.55/0.10" and not Tracked(cooldown), "the sample did not cross its last threshold")
    byTime.set(false)
    Check("color by time off", "1.00/0.00/0.00", "0.00/1.00/0.00")
    for _, aura in ipairs(ui.sharedSample.auras) do
        assert(not Tracked(aura.bench.buttons[1].Cooldown), aura.kind .. " sample still ticks with Color by time off")
    end
end) end
assert(#h.violations == 0, "protected frame write: " .. tostring(h.violations[1]))
assert(#failures == 0, flavor .. " apply failures:\n" .. table.concat(failures, "\n"))
print("apply: " .. flavor .. ", " .. passed .. " live domains including history passed")
