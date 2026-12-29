-- One grammar for Edit Mode popups and the toolbar: no read-only numbers on the
-- toolbar, greyed rows say why, "Reset position" in every popup footer with the
-- toolbar's Reset following it, the anchor button's set and clear state, the
-- Discard question, the Suite seam (settingsLabel, positionLockReason), one
-- notice when combat closes Edit Mode, and the Blizzard layout prompts.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, flavor)
local env, core = world.env, world.core
for _, name in ipairs({ "EnableKeyboard", "SetPropagateKeyboardInput", "SetNumeric", "SetTextInsets",
    "SetMaxLetters", "SetCursorPosition", "HighlightText", "SetAutoFocus", "ClearFocus" }) do
    world.widgets.Methods[name] = function() end
end
world.widgets.UIParent.IsForbidden = function() return false end
world.widgets.UIParent.GetName = function(frame) return frame.name or frame.frameName end
world.widgets.Methods.HasFocus = function() return false end
env.UnitExists = function() return true end
env.UnitIsConnected = function() return true end
env.UnitHealth, env.UnitHealthMax = function() return 800 end, function() return 1000 end
env.UnitPower, env.UnitPowerMax = function() return 50 end, function() return 100 end
env.MAX_BOSS_FRAMES = 5
env.TotemFrame = false
local errors = {}
env.UIErrorsFrame = { AddMessage = function(_, text) errors[#errors + 1] = tostring(text) end }
-- The real codec, so a fresh profile's positions are the shipped ones.
local Codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
env.C_EncodingUtil = Codec.New()
env.Enum = setmetatable({ CompressionMethod = Codec.CompressionMethod, CompressionLevel = Codec.CompressionLevel }, { __index = env.Enum })
world:Boot()
local failure = world:FirstFailure()
assert(not failure, failure and (failure.file .. ": " .. failure.message))

local failures = {}
local function Check(ok, message) if not ok then failures[#failures + 1] = flavor .. ": " .. message end end
local function Public(name) return core.PublicGlobals and core.PublicGlobals[name] or env[name] end
for _, unit in ipairs(core.UF.unitOrder) do env[core.UF.FrameName(unit)] = false end
-- The screen exists before the profile: a fresh profile's places depend on its height.
local ui = env.UIParent
ui.width, ui.height, ui.left, ui.bottom = 1366, 768, 0, 0
Public("MSUF_InitProfiles")()
local db = env.MSUF_DB
db.general.anchorToCooldown, db.general.anchorName = false, "UIParent"
core.UF.Factory.SpawnAll()
local EM2 = core.EditModeController or Public("MSUF_EM2")
local Selection = EM2.HUDSelection
local ResetTarget = Selection.ResetTarget or function() end
-- WoW Forever ships places for a 1440 pixel high screen and moves them on first use. The party place belongs to this screen here,
-- so an Undo below cannot bring the larger numbers of the same place back.
if db.gf_party.screenPositionHeight then db.gf_party.screenPositionHeight = ui.height end
-- Where a fresh profile has the unit frames on this screen, before anything moves them: the offsets with what they count from.
core.UF.Config.Refresh()
local FRESH_PLACE = {}
local function PlaceBase(conf)
    return ("%s of %s %s|%s"):format(tostring(conf.point), tostring(conf.relativePoint), tostring(conf.anchorFrameName),
        tostring(conf.anchorToUnitframe))
end
for _, key in ipairs({ "player", "target", "focus", "pet", "targettarget", "focustarget", "pettarget", "boss", "arena" }) do
    if core.Client.SupportsUnit(key) then
        local conf = db[key]
        FRESH_PLACE[#FRESH_PLACE + 1] = { key = key, x = conf.offsetX, y = conf.offsetY, height = conf.screenPositionHeight, base = PlaceBase(conf) }
    end
end
-- Another place: moved, counted from other corners of another frame, with the height of an older screen.
local function Displace(fresh)
    local conf = db[fresh.key]
    conf.offsetX, conf.offsetY, conf.anchorFrameName, conf.anchorToUnitframe = 37, 41, nil, "GLOBAL"
    conf.point, conf.relativePoint, conf.screenPositionHeight = "BOTTOM", "TOP", fresh.height and 1000
end
local function CheckFresh(fresh, way)
    local conf = db[fresh.key]
    core.UF.Config.Refresh()
    Check(math.abs(conf.offsetX - fresh.x) < 0.01 and math.abs(conf.offsetY - fresh.y) < 0.01 and PlaceBase(conf) == fresh.base
        and conf.screenPositionHeight == fresh.height, ("%s: the %s reset stored %s, %s from %s, a fresh profile has %s, %s from %s"):format(
        fresh.key, way, tostring(conf.offsetX), tostring(conf.offsetY), PlaceBase(conf), tostring(fresh.x), tostring(fresh.y), fresh.base))
end
-- The same for the groups. Mythic Raid is shipped in the older grid mode; showing it turns its offsets into the ones used here.
local FRESH_GROUP, shippedProfile = {}, core.MSUF_CreateFactoryDefaultProfile()
for _, kind in ipairs({ "party", "raid", "mythicraid" }) do
    if core.Client.SupportsGroupKind(kind) then
        local place = shippedProfile["gf_" .. kind]
        core.GF.EnsureStableGridPosition(kind, nil, place)
        core.UF.Config.AdaptScreenPosition(place, "UIParent")
        FRESH_GROUP[#FRESH_GROUP + 1] = { kind = kind, x = place.offsetX, y = place.offsetY, height = place.screenPositionHeight,
            anchor = core.GF.GetAnchorPoint(place), attach = place.anchorToFrame }
    end
end
-- And the aura rows: the saved table of a row, with the names of its X, its Y and the corner they are measured from.
local function AuraRow(unit, kind)
    if kind == "custom4" then return db.auras3.customContainers.perUnit[unit].items[4].placed, "x", "y", "anchor" end
    return db.auras3.perUnit[unit].layout, kind .. "GroupOffsetX", kind .. "GroupOffsetY", kind .. "Anchor"
end
local FRESH_ROWS = {}
for _, unit in ipairs({ "player", "target", "focus", "boss1", "boss5", "arena1", "arena3" }) do
    if core.Client.SupportsUnit(unit) then
        for _, kind in ipairs({ "buff", "debuff", unit == "player" and "custom4" or nil }) do
            local row, x, y, corner = AuraRow(unit, kind)
            FRESH_ROWS[#FRESH_ROWS + 1] = { unit = unit, kind = kind, x = row[x], y = row[y], corner = row[corner] }
        end
    end
end

local function Settle() world.widgets:RunTimers() end
local function Text(widget)
    local label = widget and (widget._label or widget._msuf2Label)
    if label then return label:GetText() end
    return widget and widget.GetText and widget:GetText() or nil
end
local function Named(name)
    local found
    for _, frame in ipairs(world.widgets.frames) do
        if frame.frameName == name then found = frame end
    end
    return found
end
local function Walk(frame, visit)
    visit(frame)
    for _, region in ipairs(frame.regions or {}) do visit(region) end
    for _, child in ipairs(frame.children or {}) do Walk(child, visit) end
end
local function ChildByText(frame, text)
    local found
    Walk(frame, function(widget)
        if not found and widget ~= frame and widget.GetScript and widget:GetScript("OnClick") and Text(widget) == text then
            found = widget
        end
    end)
    return found
end
local function Click(button, mouse) button:GetScript("OnClick")(button, mouse or "LeftButton") end
-- A reason line's text while it shows (nil also when the popup has none).
local function LineText(line) return line and line:IsShown() and line._label:GetText() or nil end
local function Field(widget, name) return widget and widget[name] end

-- Search opens the castbar popup before the deferred Edit Mode entry has run.
local function FinishEntry()
    local scheduler = core.Scheduler.frame
    for i = 1, 16 do
        Settle()
        local tick = scheduler:GetScript("OnUpdate")
        if not tick then return end
        tick(scheduler, 0.016)
    end
end
for _, route in ipairs({ "direct", "cancel", "settled" }) do
    assert(EM2.State.Enter("castbar_player"))
    if route == "settled" then FinishEntry() end
    assert(EM2.CastPopup.Open("player"))
    local frames = core.Castbars.Frames
    local function CheckLive()
        local player = frames.player
        assert(not player or not (player.MSUF_testMode or player._msufTestActive), "popup put a test on the live player castbar")
    end
    CheckLive()
    assert(frames.playerPreview and frames.playerPreview.MSUF_testMode, "popup did not test the preview bar")
    FinishEntry()
    if route == "cancel" then
        EM2.State.CancelAll()
    else
        EM2.CastPopup.Close()
        EM2.State.Exit("save")
    end
    FinishEntry()
    CheckLive()
    assert(not frames.playerPreview:IsShown(), "player castbar preview stayed visible after exit")
end

assert(EM2.State.Enter("player"))
Settle()
local hud = assert(Named("MSUF_EM2_HUD"), "toolbar missing")
EM2.Focus.SetSelection("player", "frame", nil, { menu = false })
EM2.HUD.RefreshControls(true)

-- 1. The toolbar shows no number it cannot edit (the old X/Y/W/H cells).
Walk(assert(Named("MSUF_EM2_HUD_Row2"), "toolbar status row missing"), function(region)
    local text = region.GetText and region:GetText()
    Check(not (type(text) == "string" and text:match("^[XYWH] ")), "toolbar shows a read-only number: " .. tostring(text))
end)
local sizeBtn = assert(ChildByText(hud, "Size and position"), "no direct size control in Edit Mode")
local function SelectFrame(key)
    EM2.State.SetUnitKey(key)
    EM2.Focus.SetSelection(key, "frame", nil, { menu = false })
    EM2.HUD.RefreshControls(true)
end
do
    local button = assert(ChildByText(hud, "Selected only"), "selection view missing")
    local player, target = EM2.Movers.Get("player"), EM2.Movers.Get("target")
    Check(player and target and player:IsShown() and target:IsShown(), "unexpected initial selection mask")
    Click(button)
    Check(EM2.Movers.SelectionOnly() and player:IsShown() and not target:IsShown(), "selection did not isolate Player")
    Check(Text(button) == "Show all", "selection view has no way back")
    SelectFrame("target")
    EM2.Movers.SyncAll()
    Check(target:IsShown() and not player:IsShown(), "selection did not follow Target")
    Click(button)
    Check(player:IsShown() and target:IsShown() and not EM2.Movers.SelectionOnly(), "Show all did not restore movers")
    local function SelectBoth()
        local wasShift = env.IsShiftKeyDown
        env.IsShiftKeyDown = function() return true end
        EM2.Movers.GroupPress("player")
        SelectFrame("player")
        assert(EM2.Movers.GroupClick("player") and EM2.Movers.GroupCount() == 2, "could not select both frames")
        env.IsShiftKeyDown = wasShift
    end
    SelectBoth()
    local playerCfg, cfg = EM2.Registry.Get("player"), EM2.Registry.Get("target")
    local playerBounds, targetBounds = playerCfg.getMoverBounds, cfg.getMoverBounds
    playerCfg.getMoverBounds = function() return 500, 700, 500, 460 end
    cfg.getMoverBounds = function() return 800, 1000, 400, 360 end
    -- This widget world records anchors without resolving them to screen coordinates.
    local x, y, tx, ty = player.left, player.bottom, target.left, target.bottom
    player.left, player.bottom, target.left, target.bottom = 500, 460, 800, 360
    Click(button)
    Check(player:IsShown() and target:IsShown() and EM2.Movers.GroupCount() == 2, "Selected only lost the second frame")
    local shade
    for _, frame in ipairs(world.widgets.frames) do if frame.panes then shade = frame end end
    local _, _, _, right, down = shade.panes[4]:GetPoint(2)
    Check(right == 302 and down == -102, "selection shade covered part of the second frame")
    player.left, player.bottom, target.left, target.bottom = x, y, tx, ty
    playerCfg.getMoverBounds, cfg.getMoverBounds = playerBounds, targetBounds
    Click(button)
    Check(EM2.Movers.GroupCount() == 2, "Show all lost the selection")
    Click(button)
    EM2.Movers.GroupClick("player")
    Check(player:IsShown() and not target:IsShown() and not EM2.Movers.ActiveGroup(), "plain click left the old group exposed")
    Click(button)
    SelectFrame("target")
    SelectBoth()
    Click(button)
    -- An actual loss of membership still disbands the group.
    local get = cfg.getFrame
    cfg.getFrame = function() end
    EM2.Movers.SyncAll()
    Check(player:IsShown() and not target:IsShown() and not EM2.Movers.ActiveGroup(), "a missing member stayed in the group")
    cfg.getFrame = get
    Click(button)
    Check(target:IsShown(), "Show all did not restore the returning frame")
end
for _, key in ipairs({ "player", "target", "gf_party", "gf_raid", "gf_mythicraid" }) do
    SelectFrame(key)
    Check(sizeBtn:IsShown(), key .. ": no size control in Edit Mode")
end
SelectFrame("gf_priority")
Check(not sizeBtn:IsShown(), "priority position alone cannot resize")
SelectFrame("player")
local groupsCaptions = 0
Walk(hud, function(widget) if Text(widget) == "Groups" then groupsCaptions = groupsCaptions + 1 end end)
Check(groupsCaptions <= 1, "two toolbar controls share the caption Groups")
Check(Selection.LABEL_BY_KEY.targettarget == "Target of Target", "the toolbar still writes ToT")
local classpower = EM2.Registry.Get("classpower")
Check(not classpower or classpower.label == "Class resource", "class resource label differs from the menu")

-- 2. "Reset position" in every popup footer; the toolbar's Reset runs it.
local shift = false
env.IsShiftKeyDown = function() return shift end
-- Tab order follows the visible fields of this popup, including across cards.
local function CheckGeometryTab(label, popup)
    local x, y, w, h = popup.xBox, popup.yBox, popup.wBox, popup.hBox
    local methods, target = world.widgets.Methods
    local oldFocus, oldVisible = methods.SetFocus, methods.IsVisible
    methods.SetFocus = function(box) target = box end
    -- The common stub only checks the field's own flag. Optional rows can be hidden by their parent.
    methods.IsVisible = function(box)
        while box do
            if not box:IsShown() then return false end
            box = box:GetParent()
        end
        return true
    end
    local function Tab(box, expected, reverse)
        shift, target = reverse == true, nil
        local tab = box:GetScript("OnTabPressed")
        if tab then tab(box) end
        Check(tab and target == expected, label .. (shift and ": Shift+Tab" or ": Tab") .. " from " .. box:GetText()
            .. " expected " .. (expected and expected:GetText() or "no focus") .. ", got " .. (target and target:GetText() or "no focus"))
        shift = false
    end
    Tab(x, y)
    Tab(y, w)
    Tab(w, h)
    Tab(h, w, true)
    Tab(w, y, true)
    w:SetEnabled(false)
    Tab(y, h)
    w:SetEnabled(true)
    w:Hide()
    Tab(h, y, true)
    w:Show()
    h:SetEnabled(false)
    Tab(w, popup.dpbPanel and popup.dpbPanel:IsVisible() and popup.dpbXBox or nil)
    h:SetEnabled(true)
    methods.SetFocus, methods.IsVisible = oldFocus, oldVisible
end
local function CheckSizeFields(label, popup)
    Check(Text(popup._doneBtn) == "Close", label .. ": quick popup and Edit Mode both say Done")
    local w, marked = assert(popup.wBox)
    local oldMark = w.HighlightText
    w.HighlightText = function(self) marked = self:GetText() end
    local onFocus = w:GetScript("OnEditFocusGained")
    if onFocus then onFocus(w) end
    Check(marked and marked == w:GetText(), label .. ": first click inserts digits into the old width")
    w.HighlightText = oldMark
    CheckGeometryTab(label, popup)
end
local resetBtn = assert(ChildByText(hud, "Reset"), "toolbar Reset missing")
local footers = {}
local function CheckFooter(label, popup)
    Check(popup ~= nil, label .. ": popup did not open")
    if not popup then return end
    footers[#footers + 1] = label
    local button = popup._resetPosBtn
    Check(button ~= nil and Text(button) == "Reset position" and button:IsShown(), label .. ": no Reset position in the footer")
    if not button then return end
    Check(Text(popup._onlyThisBtn) == "Only show this", label .. ": no Only show this in the footer")
    local kind, target = ResetTarget()
    Check(kind == "popup" and target == popup, label .. ": the toolbar Reset does not follow the popup")
    EM2.HUD.RefreshControls(true)
    Check(resetBtn._msufControlEnabled == true, label .. ": the toolbar Reset is greyed while the popup can reset")
    local original, calls = popup._onResetPosition, 0
    popup._onResetPosition = function() calls = calls + 1 end
    EM2.HUD.ResetCurrentPosition()
    popup._onResetPosition = original
    Check(calls == 1, label .. ": the toolbar Reset did not run the popup's reset")
end

-- Stub Show/Hide only flip a flag. Dispatch the actual quick-shell hooks as the client would.
local function DispatchVisibility(popup, visible)
    assert(popup:IsShown() == visible)
    local hook = popup:GetScript(visible and "OnShow" or "OnHide")
    if hook then hook(popup) end
    Settle()
end
-- The client runs OnHide inside Hide, and reads key propagation after the key handler:
-- Escape must close this window only, not also the target, Edit Mode or the menu.
local function CheckEscape(popup, label)
    local hide, setPropagate, propagate = rawget(popup, "Hide"), rawget(popup, "SetPropagateKeyboardInput"), true
    popup.SetPropagateKeyboardInput = function(_, value) propagate = value end
    popup.Hide = function(self)
        world.widgets.Methods.Hide(self)
        local hook = self:GetScript("OnHide")
        if hook then hook(self) end
    end
    popup:GetScript("OnKeyDown")(popup, "ESCAPE")
    Check(not popup:IsShown() and propagate == false, label .. ": Escape also reached the game")
    local shown = popup:GetScript("OnShow")
    if shown then shown(popup) end
    Check(propagate == true, label .. ": reopened, it keeps every key from the game")
    popup.Hide, popup.SetPropagateKeyboardInput = hide, setPropagate
end
Click(sizeBtn)
assert(EM2.UnitPopup.IsOpen(), "toolbar did not open player size")
local unitPopup = Named("MSUF_EM2_UnitPopup")
DispatchVisibility(unitPopup, true)
Check(not sizeBtn:IsShown(), "player: stale size shortcut on entering the popup")
CheckFooter("unit", unitPopup)
CheckSizeFields("player", unitPopup)
Check(Text(unitPopup.settingsBtn) == "Open Player settings", "unit popup settings caption: " .. tostring(Text(unitPopup.settingsBtn)))
Check(ChildByText(unitPopup, "Frame") == nil, "unit popup keeps a second button for the same settings")
Click(unitPopup._doneBtn)
DispatchVisibility(unitPopup, false)
Check(sizeBtn:IsShown() and not EM2.Popups.IsAnyOpen(), "player: Close stranded the size shortcut")
Click(sizeBtn)
DispatchVisibility(unitPopup, true)
Check(not sizeBtn:IsShown(), "player: repeated open did not update inspector")
CheckEscape(unitPopup, "unit popup")
DispatchVisibility(unitPopup, false)
Check(sizeBtn:IsShown() and not EM2.Popups.IsAnyOpen(), "player: Escape stranded the size shortcut")

-- "Only show this" lasts while a popup is open and follows to the next one. Without a
-- popup every frame is back, so the next one can be clicked.
do
    local player, target, only = EM2.Movers.Get("player"), EM2.Movers.Get("target"), unitPopup._onlyThisBtn
    local function OpenUnit(key)
        SelectFrame(key)
        assert(EM2.Popups.Open(key))
        DispatchVisibility(unitPopup, true)
    end
    local function CloseUnit()
        Click(unitPopup._doneBtn)
        DispatchVisibility(unitPopup, false)
    end
    OpenUnit("player")
    Check(player:IsShown() and target:IsShown() and not only._checked, "a popup hides the other frames unasked")
    -- A drag can change the toolbar selection while the Player popup stays open.
    EM2.Movers.SelectDragged("target", EM2.Registry.Get("target"))
    Click(assert(ChildByText(hud, "Selected only")))
    Check(target:IsShown() and not player:IsShown() and EM2.UnitPopup.IsOpen(), "toolbar ignored the dragged Target")
    Click(only)
    Check(EM2.State.GetUnitKey() == "target" and player:IsShown() and target:IsShown(), "leaving isolation changed selection")
    EM2.Movers.SelectDragged("gf_raid", EM2.Registry.Get("gf_raid"))
    Check(EM2.UnitPopup.IsOpen() and EM2.State.GetUnitKey() == "gf_raid", "raid drag lost the open Player popup or selection")
    Click(only)
    Check(EM2.State.GetUnitKey() == "player" and EM2.Focus.GetSelection() == "player"
        and player:IsShown() and not target:IsShown(), "Player popup isolated the last dragged frame")
    Click(only)
    Check(player:IsShown() and target:IsShown() and not only._checked, "popup could not leave the restored Player view")
    Click(only)
    Check(player:IsShown() and not target:IsShown() and only._checked, "Only show this did not isolate Player")
    CloseUnit()
    Check(player:IsShown() and target:IsShown(), "closing the popup left the other frames hidden")
    Check(ChildByText(hud, "Selected only") ~= nil, "the toolbar still offers Show all without a popup")
    OpenUnit("target")
    Check(target:IsShown() and not player:IsShown() and only._checked, "Only show this did not follow to Target")
    Click(assert(ChildByText(hud, "Show all"), "the toolbar has no way back from the popup view"))
    Check(player:IsShown() and target:IsShown() and not only._checked, "the toolbar's Show all did not switch the popup view off")
    -- The toolbar's own view stays until Show all; the popup shows it and can end it.
    Click(assert(ChildByText(hud, "Selected only")))
    Check(only._checked, "the popup does not show the toolbar's view")
    CloseUnit()
    Check(target:IsShown() and not player:IsShown(), "closing a popup ended the toolbar's view")
    OpenUnit("target")
    Click(only)
    Check(player:IsShown() and not only._checked, "the popup did not end the toolbar's view")
    CloseUnit()

    -- Aura previews of other elements would lie over the uncovered frame.
    local auras, shade = core.MSUF_Auras3.EditMode, nil
    db.auras3.perUnit.player.layoutShared.showBuffs = true -- the shipped Forever profile leaves them out
    for _, unit in ipairs({ "player", "target" }) do auras.RefreshUnit(unit) end
    local groups = auras.groups
    local buffs, debuffs, targetBuffs = groups.player.buff, groups.player.debuff, groups.target.buff
    Check(buffs:IsShown() and debuffs:IsShown() and targetBuffs:IsShown(), "no aura previews to cover")
    for _, frame in ipairs(world.widgets.frames) do if frame.panes then shade = frame end end
    OpenUnit("player")
    Click(only)
    Check(not buffs:IsShown() and not targetBuffs:IsShown(), "Only show this left aura previews over the frame")
    auras.RefreshUnit("target")
    Check(not targetBuffs:IsShown(), "an aura refresh brought a covered preview back")
    CloseUnit()
    Check(buffs:IsShown() and debuffs:IsShown() and targetBuffs:IsShown(), "closing the popup kept aura previews hidden")
    OpenUnit("player")
    auras.HideUnit("target")
    CloseUnit()
    Check(buffs:IsShown() and not targetBuffs:IsShown(), "an aura preview hidden meanwhile came back with the others")
    auras.RefreshUnit("target")

    -- Edit Mode offers the aura groups the live frame draws. Older profiles have the Buffs and Debuffs of a frame off as a whole:
    -- its Defensive Buffs or a custom container must not bring them along.
    for unit, case in pairs({ player = { flag = "showPlayer", kind = "custom4" }, focus = { flag = "showFocus", kind = "custom1" } }) do
        if core.Client.SupportsUnit(unit) then
            local Model, saved = core.MSUF_Auras3.MenuModel, db.auras3[case.flag]
            local container = Model.CustomContainer(unit, tonumber(case.kind:match("%d")), true)
            -- A portrait icon has no independent mover. Exercise the free-standing lane.
            local enabled, portrait = container.enabled, container.portraitIcon
            container.enabled, container.portraitIcon = true, false
            for _, on in ipairs({ false, true }) do
                db.auras3[case.flag] = on
                core.MSUF_Auras3.BumpRuntimeConfig()
                auras.RefreshUnit(unit)
                local shown = {}
                for kind, group in pairs(groups[unit]) do if group:IsShown() then shown[#shown + 1] = kind end end
                table.sort(shown)
                shown = table.concat(shown, " ")
                Check(shown == (on and "buff " .. case.kind .. " debuff" or case.kind), ("%s with its Buffs and Debuffs %s: Edit Mode shows %s")
                    :format(unit, on and "on" or "off", shown))
            end
            db.auras3[case.flag], container.enabled, container.portraitIcon = saved, enabled, portrait
            core.MSUF_Auras3.BumpRuntimeConfig()
            auras.RefreshUnit(unit)
        end
    end

    -- Boss 2-5 share the mover of Boss 1: the view leaves the whole stack uncovered.
    local bossCfg, boss = EM2.Registry.Get("boss"), EM2.Movers.Get("boss")
    if boss and boss:IsShown() then
        local bounds = bossCfg.getSupplementalMoverBounds
        bossCfg.getMoverBounds = function() return 900, 1100, 500, 460 end
        bossCfg.getSupplementalMoverBounds = function()
            return { { l = 900, r = 1100, t = 440, b = 400 }, { l = 880, r = 1110, t = 380, b = 340 } }
        end
        OpenUnit("boss")
        local function Offset(pane) return select(4, shade.panes[pane]:GetPoint(1)) end
        local _, up = Offset(1)
        local _, down = Offset(2)
        Check(up == 2 and down == -122 and Offset(3) == -22 and Offset(4) == 12, "Only show this covers Boss 2-5")
        CloseUnit()
        bossCfg.getMoverBounds, bossCfg.getSupplementalMoverBounds = nil, bounds
    else
        Check(flavor == "Vanilla" or flavor == "TBC", "no boss frames to uncover")
    end
    OpenUnit("player")
    Click(only)
    Check(targetBuffs:IsShown(), "switching Only show this off kept aura previews hidden")
    CloseUnit()

    -- A click on a castbar preview opens its popup without selecting it first.
    core.Require("MSUF_OpenCastbarPositionPopup", "test")("target")
    Check(EM2.CastPopup.IsOpen() and EM2.Focus.GetSelection() == "castbar_target", "the selection does not follow the castbar popup")
    EM2.Popups.CloseAll()

    -- Aura groups are no movers: every mover hides and the shade leaves the group open.
    SelectFrame("player")
    core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "buff")
    core.ExportPublic("MSUF_EM2_ActiveAuraUnit", "player")
    assert(EM2.AuraPopup.Open("player"))
    local auraPopup = Named("MSUF_EM2_AuraPopup")
    DispatchVisibility(auraPopup, true)
    Click(auraPopup._onlyThisBtn)
    local function Uncovered()
        local _, around = shade.panes[1]:GetPoint(1)
        return shade:IsShown() and around or nil
    end
    Check(not player:IsShown() and not target:IsShown(), "Only show this left movers over an aura group")
    Check(Uncovered() == buffs and buffs:IsShown() and not debuffs:IsShown(), "Only show this does not uncover the Buffs alone")
    Click(auraPopup.debuffLaneBtn)
    Settle()
    Check(Uncovered() == debuffs and debuffs:IsShown() and not buffs:IsShown(), "Only show this did not follow to the Debuffs")
    -- Combined bars draw the debuffs inside the Buffs preview.
    debuffs:Hide()
    buffs._msufA3AnimationTrailingBarLane = {}
    EM2.Movers.SyncAll()
    Check(Uncovered() == buffs and buffs:IsShown(), "Only show this lost the combined aura bars")
    buffs._msufA3AnimationTrailingBarLane = nil
    auras.RefreshUnit("player")
    Check(Uncovered() == debuffs and debuffs:IsShown(), "Only show this did not return to the Debuffs")
    -- The Auras switch takes the previews away and brings them back.
    auras.HideUnit("player")
    Check(not shade:IsShown() and targetBuffs:IsShown() and player:IsShown(), "the screen stayed dark without the aura preview")
    auras.RefreshUnit("player")
    Check(Uncovered() == debuffs and not targetBuffs:IsShown(), "the view did not come back with the aura preview")
    Click(auraPopup._onlyThisBtn)
    Check(player:IsShown() and buffs:IsShown() and targetBuffs:IsShown() and not shade:IsShown(),
        "switching Only show this off kept the aura view")
    EM2.Popups.CloseAll()
    DispatchVisibility(auraPopup, false)
    core.ExportPublic("MSUF_EM2_ActiveAuraUnit", nil)

    -- The toolbar's "Size and position" opens the frame while one of its aura groups is selected.
    EM2.Focus.SetSelection("player", "auras", "buff", { menu = false })
    assert(EM2.Popups.Open("player"))
    DispatchVisibility(unitPopup, true)
    Click(only)
    Check(player:IsShown() and Uncovered() == player and not buffs:IsShown(), "Only show this shows the Buffs for the Player popup")
    Click(only)
    CloseUnit()
    SelectFrame("player")
end

if EM2.CastPopup.Open("player") then
    local castPopup = Named("MSUF_EM2_CastPopup")
    CheckFooter("castbar", castPopup)
    CheckGeometryTab("castbar", castPopup)
    Check(Text(castPopup.unitCastbarBtn) == "Open Player settings", "castbar popup settings caption")
    -- The height box keeps an automatic width mode; a typed width, or a height with the ratio locked, ends it.
    local general, fields = db.general, core.Castbars.UNIT_CASTBAR.player
    local function CommitSize(box, value)
        box:SetText(tostring(value))
        box:GetScript("OnEnterPressed")(box)
        Settle()
    end
    for index, source in ipairs({ "unitframe", "essential", "utility" }) do
        general[fields.match], general[fields.w], general[fields.h] = source, 300, 18
        CommitSize(castPopup.hBox, 24 + index)
        Check(general[fields.match] == source and general[fields.w] == 300 and general[fields.h] == 24 + index,
            ("castbar height with width mode %s stored %s/%s/%s"):format(source, tostring(general[fields.match]),
                tostring(general[fields.w]), tostring(general[fields.h])))
    end
    CommitSize(castPopup.wBox, 311)
    Check(general[fields.match] == nil and general[fields.w] == 311, "a typed castbar width kept the automatic width mode")
    general[fields.match] = "unitframe"
    EM2.CastPopup.Sync()
    local lockedWidth = math.floor(20 * tonumber(castPopup.wBox:GetText()) / tonumber(castPopup.hBox:GetText()) + 0.5)
    Click(castPopup.ratioBtn)
    for _, invalid in ipairs({ "", "2x", "1e999" }) do
        local width, height = general[fields.w], general[fields.h]
        local shown = castPopup.hBox:GetText()
        CommitSize(castPopup.hBox, invalid)
        Check(general[fields.match] == "unitframe" and general[fields.w] == width and general[fields.h] == height,
            "invalid locked height changed the saved size or ended automatic width")
        Check(castPopup.hBox:GetText() == shown, "invalid height did not return to the saved value")
    end
    local ctrl, alt = env.IsControlKeyDown, env.IsAltKeyDown
    env.IsControlKeyDown, env.IsAltKeyDown = env.IsShiftKeyDown, env.IsShiftKeyDown
    for _, box in ipairs({ castPopup.xBox, castPopup.yBox }) do
        local shown, x, y = box:GetText(), general[fields.x], general[fields.y]
        box:SetText("2x")
        Click(box._msufPlus)
        Settle()
        Check(general[fields.x] == x and general[fields.y] == y and box:GetText() == shown,
            "stepping an invalid " .. (box == castPopup.xBox and "X" or "Y") .. " moved the castbar")
    end
    for _, box in ipairs({ castPopup.hBox, castPopup.wBox }) do
        local shown, width, height = box:GetText(), general[fields.w], general[fields.h]
        CommitSize(box, shown .. ".0")
        Check(general[fields.match] == "unitframe" and general[fields.w] == width and general[fields.h] == height
            and box:GetText() == shown, "equivalent number ended automatic width or changed the size")
        CommitSize(box, shown .. ".1")
        Check(general[fields.match] == "unitframe" and general[fields.w] == width and general[fields.h] == height
            and box:GetText() == shown, "rounding to the current size ended automatic width")
        for _, button in ipairs({ box._msufPlus, box._msufMinus }) do
            box:SetText("2x")
            Click(button)
            Settle()
            Check(general[fields.match] == "unitframe" and general[fields.w] == width and general[fields.h] == height
                and box:GetText() == shown, "stepping an invalid size overwrote the automatic width or saved size")
        end
    end
    CommitSize(castPopup.hBox, 20)
    Check(general[fields.match] == nil and general[fields.w] == lockedWidth and general[fields.h] == 20, "a locked ratio lost its width")
    Click(castPopup.ratioBtn)
    Click(castPopup.hBox._msufPlus)
    Settle()
    Check(general[fields.h] == 21 and general[fields.w] == lockedWidth, "valid step stopped working after a rejected size")
    castPopup.hBox:SetText("5000")
    Click(castPopup.hBox._msufPlus)
    Settle()
    Check(general[fields.h] == 100, "a large positive height stepped to the minimum")
    general[fields.h], general[fields.match] = 100, "unitframe"
    EM2.CastPopup.Sync()
    Click(castPopup.ratioBtn)
    Click(castPopup.hBox._msufPlus)
    Settle()
    Check(general[fields.match] == "unitframe" and general[fields.w] == lockedWidth and general[fields.h] == 100
        and castPopup.hBox:GetText() == "100", "stepping at the height limit ended automatic width")
    Click(castPopup.ratioBtn)
    env.IsControlKeyDown, env.IsAltKeyDown = ctrl, alt
    EM2.Popups.CloseAll()
end

core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "buff")
if EM2.AuraPopup.Open("player") then
    CheckFooter("aura", Named("MSUF_EM2_AuraPopup"))
    EM2.Popups.CloseAll()
end

-- Custom containers use one position across all boss or arena slots, even with separate buff/debuff layouts.
do
    local a3, shared = core.MSUF_Auras3, db.auras3.shared
    -- The world gives unknown globals a truthy stub. The popup must work with no global spec.
    local oldSpec = rawget(env, "spec")
    env.spec = false
    for _, scope in ipairs({ "boss", "arena" }) do
        local first = scope .. "1"
        if core.Client.SupportsUnit(first) then
            local key = scope .. "EditTogether"
            local placed = assert(a3.MenuModel.CustomContainer(first, 1, true)).placed
            local together, x, y = shared[key], placed.x, placed.y
            shared[key], placed.x, placed.y = false, 29, -17
            core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "custom1")
            assert(EM2.AuraPopup.Open(first))
            local request, calls = a3.RequestScope, {}
            a3.RequestScope = function(unit, reason)
                if reason == "EM2_AURA_POPUP_APPLY" then calls[unit] = (calls[unit] or 0) + 1 end
                return request(unit, reason)
            end
            Click(Named("MSUF_EM2_AuraPopup")._resetPosBtn)
            a3.RequestScope = request
            Check(placed.x == 0 and placed.y == 0, scope .. " custom container position did not reset")
            for i = 1, scope == "boss" and 5 or core.Client.MaxArenaOpponents do
                local unit = scope .. i
                Check(calls[unit] == 1, unit .. " did not receive exactly one shared custom container reset")
            end
            EM2.Popups.CloseAll()
            shared[key], placed.x, placed.y = together, x, y
            core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "buff")
        end
    end
    env.spec = oldSpec
end

-- A number past the limit, by a step or typed: the box shows the one that is saved, and the first minus counts down from it.
local function CheckLimit(label, conf, key, box)
    local limit = conf[key]
    Click(box._msufPlus)
    Check(box:GetText() == tostring(limit), ("%s: a step past the limit shows %s, saved is %s"):format(label, box:GetText(), conf[key]))
    box:SetText("999")
    box:GetScript("OnEnterPressed")(box)
    Check(box:GetText() == tostring(limit), ("%s: 999 typed shows %s, saved is %s"):format(label, box:GetText(), conf[key]))
    Click(box._msufMinus)
    Check(conf[key] < limit, ("%s: a step down from the limit still stores %s"):format(label, conf[key]))
end
do
    local placed = assert(core.MSUF_Auras3.MenuModel.CustomContainer("player", 1, true)).placed
    local size, spacing, y = placed.size, placed.spacing, placed.y
    placed.size, placed.spacing = 128, 64
    core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "custom1")
    assert(EM2.AuraPopup.Open("player"))
    local popup = Named("MSUF_EM2_AuraPopup")
    CheckLimit("custom aura size", placed, "size", popup.sizeBox)
    CheckLimit("custom aura spacing", placed, "spacing", popup.spacingBox)
    EM2.Popups.CloseAll()

    placed.size, placed.y = 100, 0
    assert(EM2.AuraPopup.Open("player"))
    popup = Named("MSUF_EM2_AuraPopup")
    popup.sizeBox:SetText("24.26")
    popup.sizeBox:GetScript("OnEnterPressed")(popup.sizeBox)
    Check(placed.size == 24.25, "custom aura typed size did not use the quarter-step")
    popup.yBox:SetText("0")
    Click(popup.yBox._msufPlus)
    Check(placed.size == 24.25 and placed.y ~= 0, ("Y step rounded or changed custom aura size: %s / y %s"):format(tostring(placed.size), tostring(placed.y)))
    EM2.Popups.CloseAll()
    placed.size, placed.spacing, placed.y = size, spacing, y
    core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "buff")
end

if classpower then
    local resourceFrame = env.CreateFrame("Frame", nil, ui)
    resourceFrame:SetSize(120, 10)
    local getFrame = classpower.getFrame
    classpower.getFrame = function() return resourceFrame end
    if EM2.ResourcePopup.Open("classpower") then
        local popup
        for _, frame in ipairs(world.widgets.frames) do
            if frame.syncBtn and frame.anchorBtn and frame._resetPosBtn then popup = frame end
        end
        CheckFooter("class resource", popup)
        Check(popup and Text(popup.syncBtn) == "Same width as class resource", "class resource: Sync class caption stays")
        Check(popup and Text(popup.anchorBtn) == "Attach to class resource", "class resource: Anchor class caption stays")

        -- Reset: a fresh profile's place on the player frame, or directly on the cooldown row. The shipped X belongs to the
        -- shipped width: a bar in Player width stays flush with the frame.
        local fresh = assert(core.MSUF_CreateFactoryDefaultProfile()).bars
        local freshX, freshY, freshTop = fresh.classPowerOffsetX, fresh.classPowerOffsetY, tostring(fresh.classPowerCooldownTopAnchor)
        Check(freshX ~= 0 and fresh.classPowerWidthMode == "custom", "fixture: the shipped class resource has no place of its own")
        local function Place()
            local bars = env.MSUF_DB.bars
            return ("%s, %s, %s"):format(bars.classPowerOffsetX, bars.classPowerOffsetY, tostring(bars.classPowerCooldownTopAnchor))
        end
        local function Reset(onCooldowns, run, x, y)
            x, y = x or 3, y or -25
            env.MSUF_DB.bars.classPowerAnchorToCooldown = onCooldowns
            popup.xBox:SetText(tostring(x))
            popup.yBox:SetText(tostring(y))
            popup.yBox:GetScript("OnEnterPressed")(popup.yBox)
            Settle()
            Check(Place() == ("%d, %d, true"):format(x, y), "fixture: the typed place was not stored: " .. Place())
            run()
            Settle()
            return Place()
        end
        for label, run in pairs({ footer = function() Click(popup._resetPosBtn) end, toolbar = EM2.HUD.ResetCurrentPosition }) do
            local place = Reset(true, run)
            Check(place == "0, 0, true", label .. " reset on the cooldown row stored " .. place)
            place = Reset(false, run)
            Check(place == ("%s, %s, %s"):format(freshX, freshY, freshTop), label .. " reset on the player frame stored " .. place)
            Public("MSUF_EM_UndoUndo")()
            Check(Place() == "3, -25, true", label .. " reset, undone: " .. Place())
            env.MSUF_DB.bars.classPowerWidthMode = "player"
            place = Reset(false, run)
            Check(place == ("0, %s, %s"):format(freshY, freshTop), label .. " reset in Player width stored " .. place)
            Public("MSUF_EM_UndoUndo")()
            env.MSUF_DB.bars.classPowerWidthMode = "custom"
            -- A fresh place typed by hand (the box takes whole numbers) that ships without the marker: the reset only drops it, one
            -- undo step of its own.
            local get, shipped = core.Defaults.Get, { classPowerOffsetX = 5, classPowerOffsetY = -41 }
            core.Defaults.Get = function(scope, key) if key:find("^classPower") then return shipped[key] end return get(scope, key) end
            place = Reset(false, run, 5, -41)
            core.Defaults.Get = get
            Check(place == "5, -41, nil", label .. " reset at the fresh place stored " .. place)
            Public("MSUF_EM_UndoUndo")()
            Check(Place() == "5, -41, true", label .. " reset at the fresh place, undone: " .. Place())
        end
        local bars = env.MSUF_DB.bars
        local width, height, mode = bars.classPowerWidth, bars.classPowerHeight, bars.classPowerWidthMode
        -- At 900p and scale 0.63 the nearest pixel to custom width 800 is 800.508 UI units.
        local pixel = 768 / 900 / .63
        resourceFrame:SetSize(math.floor(800 / pixel + .5) * pixel, 30)
        bars.classPowerWidth, bars.classPowerHeight, bars.classPowerWidthMode = 800, 30, "custom"
        EM2.ResourcePopup.Sync()
        CheckGeometryTab("class resource", popup)
        local box = popup.wBox
        local ctrl, alt = env.IsControlKeyDown, env.IsAltKeyDown
        env.IsControlKeyDown, env.IsAltKeyDown = env.IsShiftKeyDown, env.IsShiftKeyDown
        box.HasFocus = function() return true end
        for expected = 799, 798, -1 do
            Click(box._msufMinus)
            Check(bars.classPowerWidth == expected and box:GetText() == tostring(expected),
                ("custom width minus: expected %d, saved %s, shown %s"):format(expected, bars.classPowerWidth, box:GetText()))
        end
        box.HasFocus = nil
        env.IsControlKeyDown, env.IsAltKeyDown = ctrl, alt
        bars.classPowerWidth = 800
        EM2.ResourcePopup.Sync()
        for key, box in pairs({ classPowerWidth = popup.wBox, classPowerHeight = popup.hBox }) do
            local limit = bars[key]
            Click(box._msufPlus)
            Check(box:GetText() == tostring(limit), ("class resource: a step past the limit shows %s, saved is %s"):format(box:GetText(), bars[key]))
            box:SetText("999")
            box:GetScript("OnEnterPressed")(box)
            Check(box:GetText() == tostring(limit), ("class resource: 999 typed shows %s, saved is %s"):format(box:GetText(), bars[key]))
            Click(box._msufMinus)
            Check(bars[key] < limit, ("class resource: a step down from the limit still stores %s"):format(bars[key]))
        end
        resourceFrame:SetSize(120, 10)
        bars.classPowerWidthMode = "player"
        EM2.ResourcePopup.Sync()
        Check(popup.wBox:GetText() == "120", "a stored custom width overrode automatic width")
        bars.classPowerWidth, bars.classPowerHeight, bars.classPowerWidthMode = width, height, mode
        EM2.Popups.CloseAll()

        local power = EM2.Registry.Get("power_player")
        local getPower, conf = power.getFrame, env.MSUF_DB.player
        power.getFrame = classpower.getFrame
        assert(EM2.ResourcePopup.Open("power_player"))
        -- The shipped offset belongs to the class resource at the frame. Elsewhere the bar has the common gap.
        local shipped, bars, onClass = core.MSUF_CreateFactoryDefaultProfile().player, env.MSUF_DB.bars, conf.detachedPowerBarAnchorToClassPower
        for _, case in ipairs({ { true, false, shipped.detachedPowerBarOffsetY }, { true, true, -4 }, { false, false, -4 } }) do
            conf.detachedPowerBarAnchorToClassPower, bars.classPowerAnchorToCooldown = case[1], case[2]
            conf.detachedPowerBarOffsetX, conf.detachedPowerBarOffsetY = 5, 9
            EM2.ResourcePopup.Sync()
            Click(popup._resetPosBtn)
            Check(conf.detachedPowerBarOffsetX == 0 and conf.detachedPowerBarOffsetY == case[3], ("detached power reset stored %s, %s, not 0, %s")
                :format(conf.detachedPowerBarOffsetX, conf.detachedPowerBarOffsetY, case[3]))
        end
        conf.detachedPowerBarAnchorToClassPower, bars.classPowerAnchorToCooldown = onClass, false
        EM2.Popups.CloseAll()
        power.getFrame = getPower
    end
    classpower.getFrame = getFrame
end

-- Priority frames: attached ones grey X/Y and say where it is set.
db.gf_priority = db.gf_priority or {}
db.gf_priority.anchorMode = "PARTY"
assert(EM2.PositionPopup.Open("gf_priority"))
local priority
for _, frame in ipairs(world.widgets.frames) do
    if frame._msufPositionKey == "gf_priority" then priority = frame end
end
Check(LineText(priority.reasonLine) == "Set in Placement ›", "attached Priority frames grey X/Y without a reason")
Check(Text(priority.settingsBtn) == "Open Priority settings", "Priority settings caption: " .. tostring(Text(priority.settingsBtn)))
CheckFooter("priority", priority)
db.gf_priority.anchorMode = "FREE"
EM2.PositionPopup.Sync()
Check(priority.reasonLine and LineText(priority.reasonLine) == nil, "free Priority frames still show a reason")

-- Forever's gamepad follows windows by poll; this one has no global name to look up.
local pad = core.PadNavigation
Check((pad ~= nil) == (flavor == "Forever"), "gamepad navigation on the wrong client")
local function PadPoll(gamepadUI)
    env.InputUtil = { IsGamepadUIEnabled = function() return gamepadUI end }
    world:FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
    for _, ticker in ipairs(world.widgets.tickers) do
        if ticker.delay == 0.25 and not ticker.cancelled then ticker.callback() end
    end
end
if pad then
    world.widgets.Methods.EnableGamePadButton = function() end
    world.widgets.Methods.EnableGamePadStick = function() end
    priority.Finish = false -- the shared stub gives frames the animation method of that name
    priority.settingsBtn:EnableMouse(true) -- the client's buttons take the mouse by default
    PadPoll(true)
    Check(priority._msufPadHeld == true, "the gamepad does not enter the position popup")
    pad.SelectControl(priority.settingsBtn)
    Check(pad.GetSelection() == priority.settingsBtn, "the gamepad does not reach the position popup's settings button")
    for _, frame in ipairs(world.widgets.frames) do
        local press = frame:GetScript("OnGamePadButtonDown")
        if press then press(frame, "PAD2") end
    end
    Check(not priority:IsShown() and EM2.State.IsActive(), "B does not close the position popup, or it leaves Edit Mode")

    -- A hover list the pad holds stays open without the pointer, and closes like any other once the Gamepad UI is off.
    local clock, getTime = env.GetTime(), env.GetTime
    env.GetTime = function() return clock end
    local function Away(list, owner)
        list.IsMouseOver, owner.IsMouseOver = function() return false end, function() return false end
        for _ = 1, 3 do
            if list:IsShown() then list:GetScript("OnUpdate")(list, 0.02) end
            clock = clock + 1
        end
        list.IsMouseOver, owner.IsMouseOver = nil, nil
        return not list:IsShown()
    end
    local function PadHeldList(what, list, owner)
        pad.Attach(list)
        pad.Activate(list)
        Check(list:IsShown() and list._msufPadHeld == true, what .. ": the gamepad does not hold the open list")
        Check(not Away(list, owner), what .. ": the list closes under the gamepad")
        PadPoll(false)
        Check(Away(list, owner), what .. ": the list stays open after the switch to mouse and keyboard")
        list:Hide()
        PadPoll(true)
    end
    assert(EM2.Popups.Open("player"))
    local copy = assert(ChildByText(Named("MSUF_EM2_UnitPopup"), "Copy size to…"), "the player popup has no copy menu")
    Click(copy)
    PadHeldList("popup menu", copy._menu, copy)
    EM2.Popups.CloseAll()
    local getText = world.widgets.Methods.GetText
    world.widgets.Methods.GetText = function(self) return getText(self) or "" end -- the native search field starts empty, not nil
    EM2.HUD.ToggleFramePicker()
    local framePicker = EM2.HUDDock.framePicker
    framePicker:GetScript("OnShow")(framePicker)
    PadHeldList("frame picker", framePicker, EM2.HUDDock.contextBtn)
    world.widgets.Methods.GetText, env.GetTime = getText, getTime
    PadPoll(false)
end
EM2.Popups.CloseAll()

Public("MSUF_EM2_ShowGFPopup")("raid")
local raidPopup = Named("MSUF_EM2_GFPopup_raid")
if raidPopup and raidPopup:IsShown() then
    CheckFooter("raid", raidPopup)
    Check(ChildByText(raidPopup, "Open Raid Frames settings") ~= nil, "raid popup settings caption")
    Check(ChildByText(raidPopup, "Copy size to…") ~= nil, "raid popup copy caption")
end
EM2.Popups.CloseAll()

-- A unit frame goes back to the place a fresh profile has on this screen: from its footer, from the toolbar, from the clear-position
-- callback of the EllesmereUI shell and with /msuf reset.
for _, fresh in ipairs(FRESH_PLACE) do
    for _, way in ipairs({ "footer", "toolbar" }) do
        SelectFrame(fresh.key)
        if way == "footer" then assert(EM2.Popups.Open(fresh.key)) end
        Displace(fresh)
        Click(way == "footer" and unitPopup._resetPosBtn or resetBtn)
        EM2.Popups.CloseAll()
        CheckFresh(fresh, way)
    end
end
local controller = EM2.ExternalProviders.Get("ellesmere")
Check((controller ~= nil) == (flavor == "Mainline" or flavor == "Forever"), "the EllesmereUI shell is on the wrong client")
if controller then
    local undo, apply, sync = controller.BridgeUndoCall, controller.ApplyKey, controller.SyncProxy
    controller.BridgeUndoCall, controller.ApplyKey, controller.SyncProxy = function() end, function() end, function() end
    for _, fresh in ipairs(FRESH_PLACE) do
        Displace(fresh)
        controller:ClearPosition("test-" .. fresh.key, { getConf = function() return db[fresh.key] end }, fresh.key)
        CheckFresh(fresh, "EllesmereUI")
    end
    -- Parts with offsets of their own go to the place of a new profile, the class resource on the cooldown row right on the row.
    local factory, bars = core.MSUF_CreateFactoryDefaultProfile(), db.bars
    local function CheckPart(key, conf, shipped, x, y)
        local cfg = EM2.Registry.Get(key)
        local xKey, yKey = cfg.subframeOffsetXKey, cfg.subframeOffsetYKey
        conf[xKey], conf[yKey] = 40, 12
        controller:ClearPosition("test-" .. key, cfg, key)
        x, y = x or shipped[xKey], y or shipped[yKey]
        Check(conf[xKey] == x and conf[yKey] == y, ("the EllesmereUI reset stored %s, %s for %s, not %s, %s"):format(conf[xKey], conf[yKey], key, x, y))
    end
    CheckPart("classpower", bars, factory.bars)
    Check(bars.classPowerCooldownTopAnchor == factory.bars.classPowerCooldownTopAnchor, "the EllesmereUI reset left another class resource marker")
    CheckPart("power_player", db.player, factory.player)
    if EM2.Registry.Get("arena_trinket") then CheckPart("arena_trinket", db.arena, factory.arena) end
    bars.classPowerAnchorToCooldown = true
    CheckPart("classpower", bars, factory.bars, 0, 0)
    bars.classPowerAnchorToCooldown = false
    controller.BridgeUndoCall, controller.ApplyKey, controller.SyncProxy = undo, apply, sync
end
for _, fresh in ipairs(FRESH_PLACE) do Displace(fresh) end
core.SlashCommands.ResetPositions()
for _, fresh in ipairs(FRESH_PLACE) do CheckFresh(fresh, "/msuf") end
-- The frame beside which a fresh profile has this one hangs on it now: the reset of this one alone would tie the two to each other.
-- It is refused and leaves no undo step; /msuf reset moves both.
for _, fresh in ipairs(FRESH_PLACE) do
    local key, parent = fresh.key, core.Defaults.Get(fresh.key, "anchorToUnitframe")
    if core.UF.frames[parent] then
        local unit = core.UF.frames[key] and key or key .. "1"
        Displace(fresh)
        db[parent].anchorFrameName, db[parent].anchorToUnitframe = nil, unit
        for _, moved in ipairs({ key, parent }) do assert(EM2.Util.ApplySettingsForKeySafe(moved)) end
        local ways = { footer = function() Click(unitPopup._resetPosBtn) end, toolbar = function() Click(resetBtn) end }
        if controller then
            ways.EllesmereUI = function()
                controller:ClearPosition("test-" .. key, { popupType = "unit", getConf = function() return db[key] end }, key)
            end
        end
        for way, run in pairs(ways) do
            SelectFrame(key)
            if way == "footer" then assert(EM2.Popups.Open(key)) end
            local steps, x = core.History.GetHistoryState().undoCount, db[key].offsetX
            run()
            EM2.Popups.CloseAll()
            Check(db[key].offsetX == x and db[key].anchorToUnitframe == "GLOBAL" and db[parent].anchorToUnitframe == unit
                and core.History.GetHistoryState().undoCount == steps, ("%s: the %s reset ties it and %s to each other"):format(key, way, parent))
        end
        core.SlashCommands.ResetPositions()
        CheckFresh(fresh, "/msuf")
        Check(select(2, core.UF.frames[unit]:GetPoint(1)) == core.UF.frames[parent], key .. ": /msuf reset left it on another frame than " .. parent)
    end
end
-- Focus Target goes back beside the global anchor. One that hangs on the frame refuses its reset the same way.
local globalAnchor, globalCount = env.CreateFrame("Frame", "Grammar_GlobalAnchor", ui), 0
env.Grammar_GlobalAnchor = globalAnchor
for _, fresh in ipairs(FRESH_PLACE) do
    local key = fresh.key
    if core.Defaults.Get(key, "anchorToUnitframe") == "GLOBAL" and not core.Defaults.Get(key, "anchorFrameName") then
        globalCount = globalCount + 1
        Displace(fresh)
        db[key].anchorFrameName, db.general.anchorName = "UIParent", "Grammar_GlobalAnchor"
        assert(EM2.Util.ApplySettingsForKeySafe(key))
        SelectFrame(key)
        globalAnchor:ClearAllPoints()
        globalAnchor:SetPoint("CENTER", core.UF.frames[key], "CENTER", 0, 0)
        local steps, x = core.History.GetHistoryState().undoCount, db[key].offsetX
        Click(resetBtn)
        Check(db[key].offsetX == x and db[key].anchorFrameName == "UIParent" and core.History.GetHistoryState().undoCount == steps,
            key .. ": the reset ties it and the global anchor to each other")
        globalAnchor:ClearAllPoints()
        globalAnchor:SetPoint("CENTER", ui, "CENTER", 0, 0)
        Click(resetBtn)
        Check(db[key].offsetX ~= x and db[key].anchorFrameName == nil,
            key .. ": the reset beside a global anchor of its own does nothing")
    end
end
assert(globalCount > 0, "no frame uses the global anchor in a fresh profile")
core.SlashCommands.ResetPositions()

-- An aura row goes back to its place in a fresh profile, Boss 5 and Arena 3 with the popup of the first. A row on the corner older
-- profiles have it on keeps the default that belongs to that corner.
local OLD_CORNER = { buff = { "BOTTOMRIGHT", 0, 36 }, debuff = { "TOPLEFT", 0, 6 } }
local function CheckRowReset(rows, corner, when)
    for _, fresh in ipairs(rows) do
        local row, x, y, anchor = AuraRow(fresh.unit, fresh.kind)
        row[x], row[y], row[anchor] = 37, 41, corner or fresh.corner
    end
    for _, fresh in ipairs(rows) do
        if not fresh.unit:match("[35]$") then
            core.ExportPublic("MSUF_EM2_ActiveAuraGroup", fresh.kind)
            assert(EM2.AuraPopup.Open(fresh.unit))
            Click(Named("MSUF_EM2_AuraPopup")._resetPosBtn)
            EM2.Popups.CloseAll()
        end
    end
    for _, fresh in ipairs(rows) do
        local row, x, y, anchor = AuraRow(fresh.unit, fresh.kind)
        local wantX, wantY = fresh.x, fresh.y
        if corner and corner ~= fresh.corner then wantX, wantY = OLD_CORNER[fresh.kind][2], OLD_CORNER[fresh.kind][3] end
        Check(row[x] == wantX and row[y] == wantY and row[anchor] == (corner or fresh.corner), ("%s %s on %s: Reset position stored %s, %s "
            .. "at %s, %s has %s, %s"):format(fresh.unit, fresh.kind, corner or fresh.corner, row[x], row[y], row[anchor], when, wantX, wantY))
    end
end
CheckRowReset(FRESH_ROWS, nil, "a fresh profile")
for kind, old in pairs(OLD_CORNER) do
    local rows = {}
    for _, fresh in ipairs(FRESH_ROWS) do if fresh.kind == kind then rows[#rows + 1] = fresh end end
    CheckRowReset(rows, old[1], "that corner")
end
CheckRowReset(FRESH_ROWS, nil, "a fresh profile")
core.ExportPublic("MSUF_EM2_ActiveAuraGroup", nil)

-- The group footer and the toolbar's Reset store the same value: a fresh profile's position.
for _, fresh in ipairs(FRESH_GROUP) do
    local kind = fresh.kind
    local key, conf = "gf_" .. kind, core.GF.GetConf(kind)
    -- Attached to the player frame and moved there, with another Anchor and an older profile's second anchor point. A group that hung
    -- on another frame still carries the height of an older screen.
    local function Move()
        conf.offsetX, conf.offsetY, conf.screenPositionHeight = 37, 41, fresh.height and 1000
        conf.anchorToFrame, conf.anchorPoint, conf.point, conf.relativePoint = "MSUF_player", "BOTTOMRIGHT", "BOTTOMRIGHT", "TOP"
    end
    local function CheckPlace(way)
        local anchor = core.GF.GetAnchorPoint(conf)
        Check(anchor == fresh.anchor and conf.relativePoint == nil and conf.anchorToFrame == fresh.attach,
            ("%s: the %s reset left Anchor %s (second point %s) and Attach to %s, but a fresh profile's offsets count from %s of %s"):format(kind,
            way, anchor, tostring(conf.relativePoint), tostring(conf.anchorToFrame or "Screen"), fresh.anchor, fresh.attach or "Screen"))
        Check(math.abs(conf.offsetX - fresh.x) < 0.01 and math.abs(conf.offsetY - fresh.y) < 0.01
            and conf.screenPositionHeight == fresh.height, ("%s: the %s reset stored %s, %s, a fresh profile has %s, %s"):format(kind, way,
            tostring(conf.offsetX), tostring(conf.offsetY), tostring(fresh.x), tostring(fresh.y)))
    end
    Check(conf == db[key], kind .. ": the group conf is not the profile's")
    SelectFrame(key)
    Click(sizeBtn)
    local popup = Named("MSUF_EM2_GFPopup_" .. kind)
    Check(popup and popup:IsShown(), kind .. ": group popup did not open")
    if popup and popup:IsShown() then
        CheckSizeFields(kind, popup)
        Move()
        Click(popup._resetPosBtn)
        CheckPlace("footer")
        EM2.HUD.RefreshControls(true)
        Click(popup._doneBtn)
        DispatchVisibility(popup, false)
        Check(sizeBtn:IsShown() and not EM2.Popups.IsAnyOpen(), kind .. ": Close stranded the size shortcut")
        Move()
        EM2.State.SetUnitKey(key)
        EM2.Focus.SetSelection(key, nil, nil, { menu = false })
        EM2.HUD.ResetCurrentPosition()
        CheckPlace("toolbar")
    end
end
EM2.Popups.CloseAll()

-- "Lock ratio" keeps the proportions the popup shows: over many clicks, and for a size that Undo or the menu brought.
env.IsControlKeyDown, env.IsAltKeyDown = env.IsShiftKeyDown, env.IsShiftKeyDown -- no modifier: one click is one unit
local castbar = core.Castbars.UNIT_CASTBAR.target
for _, case in ipairs({
    { "target", "MSUF_EM2_UnitPopup", db.target, "width", "height" },
    { "castbar_target", "MSUF_EM2_CastPopup", db.general, castbar.w, castbar.h },
    { "gf_party", "MSUF_EM2_GFPopup_party", db.gf_party, "width", "height" },
}) do
    local key, name, conf, widthKey, heightKey = unpack(case)
    EM2.Popups.Open(key)
    local popup = assert(Named(name), key .. ": popup did not open")
    local function CheckClicks(width, height, message)
        for clicks = 1, 20 do
            Click(popup.wBox._msufPlus)
            Settle()
            local wide, high = width + clicks, math.floor((width + clicks) * height / width + 0.5)
            Check(conf[widthKey] == wide and conf[heightKey] == high or clicks > 1 and clicks < 20,
                ("%s: with Lock ratio on, %s, %d click(s) on Width + made %sx%s out of %dx%d, not %dx%d"):format(key, message, clicks,
                    tostring(conf[widthKey]), tostring(conf[heightKey]), width, height, wide, high))
        end
    end
    -- The lock closes while the width is still being typed: it holds the typed width and the height next to it.
    local box = popup.wBox
    local width, height = tonumber(box:GetText()), tonumber(popup.hBox:GetText())
    box.HasFocus = function() return true end
    box.ClearFocus = function()
        box.HasFocus, box.ClearFocus = nil, nil
        box:GetScript("OnEditFocusLost")(box)
    end
    box:SetText(tostring(width + 100))
    Click(popup.ratioBtn)
    box:GetScript("OnEnterPressed")(box)
    Settle()
    Check(conf[widthKey] == width + 100 and conf[heightKey] == height, ("%s: a typed width under Lock ratio stored %sx%s"):format(key,
        tostring(conf[widthKey]), tostring(conf[heightKey])))
    Public("MSUF_EM_UndoUndo")()
    Settle()
    Check(tonumber(box:GetText()) == width, key .. ": Undo did not bring the typed width back")
    CheckClicks(width, height, "after Undo")
    EM2.Popups.CloseAll()
    conf[widthKey], conf[heightKey] = 120, 30
    EM2.Popups.Open(key)
    CheckClicks(120, 30, "after a new size from the menu")
    -- One size is half typed when a click with Shift, which leaves the cursor in its box, steps the other one: the lock counts.
    -- The clicks above ended at 140x35.
    local function StepWhileTyping(typed, extra, button, wide, high, when)
        typed.HasFocus = function() return true end
        typed.ClearFocus = function()
            typed.HasFocus, typed.ClearFocus = nil, nil
            typed:GetScript("OnEditFocusLost")(typed)
        end
        local set, writes = typed.SetText, 0
        if extra then typed:SetText(tostring(tonumber(typed:GetText()) + extra)) end
        typed.SetText = function(...) writes = writes + 1 return set(...) end
        Click(button)
        typed.SetText = nil
        typed:GetScript("OnEnterPressed")(typed)
        Settle()
        Check(conf[widthKey] == wide and conf[heightKey] == high, ("%s: with Lock ratio on, %s made %sx%s, not %dx%d"):format(
            key, when, tostring(conf[widthKey]), tostring(conf[heightKey]), wide, high))
        return writes
    end
    StepWhileTyping(popup.hBox, 10, popup.wBox._msufPlus, 141, 35, "a half-typed height")
    -- Writing the same number again would drop its selection: the next digits would join it instead of replacing it.
    Check(StepWhileTyping(popup.hBox, nil, popup.wBox._msufMinus, 140, 35, "a step to the same height") == 0,
        key .. ": a step rewrites the height it leaves as it is")
    StepWhileTyping(popup.wBox, 40, popup.hBox._msufPlus, 144, 36, "a half-typed width")
    -- The same click on another button saves the typed size: the other size follows here as well.
    local copyBtn = ChildByText(popup, "Copy size to…")
    if copyBtn then
        local target, targetConf = "Player", db.player
        if key == "gf_party" then target, targetConf = "Raid", db.gf_raid end
        Click(copyBtn)
        local entry = assert(ChildByText(copyBtn._menu, target), key .. ": copy target missing")
        StepWhileTyping(popup.wBox, 56, entry, 200, 50, "a copy with a half-typed width")
        Check(targetConf.width == 200 and targetConf.height == 50, ("%s: the copy gave %s the size %sx%s, not 200x50"):format(
            key, target, tostring(targetConf.width), tostring(targetConf.height)))
        StepWhileTyping(popup.hBox, 10, popup.yBox._msufPlus, 240, 60, "a step on Y with a half-typed height")
    end
    if key == "target" then
        StepWhileTyping(popup.wBox, 9999, popup.yBox._msufMinus, 800, 200, "a step on Y with a width over the limit")
    end
    Click(popup.ratioBtn)
    EM2.Popups.CloseAll()
end

-- A locked size that reaches either dimension limit keeps the saved ratio.
do
    local key = "castbar_target"
    local conf = db.general
    conf[castbar.w], conf[castbar.h] = 120, 30
    EM2.Popups.Open(key)
    local popup = assert(Named("MSUF_EM2_CastPopup"))
    Click(popup.ratioBtn)
    popup.wBox:SetText("999")
    popup.wBox:GetScript("OnEnterPressed")(popup.wBox)
    Settle()
    Check(conf[castbar.w] == 400 and conf[castbar.h] == 100,
        ("castbar: width over the limit lost ratio: %s x %s"):format(tostring(conf[castbar.w]), tostring(conf[castbar.h])))
    popup.hBox:SetText("999")
    popup.hBox:GetScript("OnEnterPressed")(popup.hBox)
    Settle()
    Check(conf[castbar.w] == 400 and conf[castbar.h] == 100,
        ("castbar: height over the limit lost ratio: %s x %s"):format(tostring(conf[castbar.w]), tostring(conf[castbar.h])))
    EM2.Popups.CloseAll()
end

-- A profile variant comes on under an open popup (the player joins a group). The popup shows the variant's values, also in
-- the box the cursor stands in, and one step on Y changes Y alone, in the variant alone.
-- Undo and a step past the limit leave the saved value in the box with the cursor, too.
do
    local Variants, grouped = core.ProfileVariants, false
    local client = { IsInGroup = function() return grouped end, IsInInstance = function() return false, "none" end,
        IsControlKeyDown = function() return false end, IsAltKeyDown = function() return false end }
    for name, answer in pairs(client) do client[name], env[name] = env[name], answer end
    local function Group(value)
        grouped = value
        world:FireEvent("GROUP_ROSTER_UPDATE")
        Settle()
    end
    db.auras3.perUnit.player = db.auras3.perUnit.player or {}
    local auras = db.auras3.perUnit.player
    auras.layout, auras.overrideLayout = auras.layout or {}, true
    auras.layout.buffGroupOffsetX, auras.layout.buffGroupOffsetY, auras.layout.buffGroupIconSize = -2, 41, 31
    core.ExportPublic("MSUF_EM2_ActiveAuraGroup", "buff")
    core.MSUF_Auras3.BumpRuntimeConfig()
    core.MSUF_Auras3.EditMode.RefreshUnit("player")
    -- The aura popup reads its place from the preview on screen: here the lane's own offset.
    local lane = assert(core.MSUF_Auras3.EditMode.groups.player.buff, "no buff preview")
    local body = lane.Body or lane
    local function Side(point, size) return function() return 500 + select(point, lane:GetPoint(1)) + size end end
    body.GetLeft, body.GetRight, body.GetBottom, body.GetTop = Side(4, 0), Side(4, 100), Side(5, -30), Side(5, 0)
    db.gf_party.anchorMode = "FREE"
    for _, case in ipairs({
        { key = "player", name = "MSUF_EM2_UnitPopup", path = { "player" }, x = "offsetX", y = "offsetY", size = "width", box = "wBox",
            limit = 800 },
        { key = "gf_party", name = "MSUF_EM2_GFPopup_party", path = { "gf_party" }, x = "offsetX", y = "offsetY", size = "width", box = "wBox",
            limit = 400 },
        { key = "aura_player", name = "MSUF_EM2_AuraPopup", path = { "auras3", "perUnit", "player", "layout" },
            x = "buffGroupOffsetX", y = "buffGroupOffsetY", size = "buffGroupIconSize", box = "sizeBox", limit = 80 },
    }) do
        local conf = core.ProfileFields.Read(db, case.path)
        local x, y, size = conf[case.x], conf[case.y], conf[case.size]
        local function Values() return ("%s/%s size %s"):format(conf[case.x], conf[case.y], conf[case.size]) end
        local function Field(key, value)
            local path = core.ProfileFields.Copy(case.path)
            path[#path + 1] = key
            return { path = path, value = value }
        end
        assert(Variants.Replace(db, { version = 1, entries = { { name = "Group", conditions = { context = "world" },
            patch = { Field(case.y, y + 20), Field(case.size, size + 9) } } } }))
        local popup
        local function Shown() return "Y " .. popup.yBox:GetText() .. ", size " .. popup[case.box]:GetText() end
        local function Open(value)
            EM2.Popups.CloseAll()
            Group(value)
            core.MSUF_Auras3.EditMode.RefreshUnit("player") -- what the queue does over the next frames
            assert(EM2.Popups.Open(case.key), case.key .. " popup did not open")
            popup = Named(case.name)
            return Shown()
        end
        local inVariant, inNormal = Open(true), Open(false)
        assert(inVariant ~= inNormal, case.key .. ": fixture: the variant changes nothing")
        local box, sizeBox = popup.yBox, popup[case.box]
        local focused
        local editing = inNormal
        if case.key == "gf_party" then
            -- A scaled group offset is compact at rest and exposes every digit while editing.
            local fullY = tostring(y)
            local idleY = #fullY > 8 and ("%.2f"):format(y) or fullY
            Check(box:GetText() == idleY, ("party Y at rest shows %s, expected %s"):format(box:GetText(), idleY))
            editing = "Y " .. fullY .. ", size " .. sizeBox:GetText()
        end
        local function FocusY()
            focused = box
            box:GetScript("OnEditFocusGained")(box)
            Check(Shown() == editing, ("%s: focused Y shows %s, expected %s"):format(case.key, Shown(), editing))
        end
        for _, target in ipairs({ box, sizeBox }) do
            target.HasFocus = function(self) return focused == self end
            target.ClearFocus = function(self)
                focused = nil
                self:GetScript("OnEditFocusLost")(self)
            end
        end
        FocusY()
        box:SetText("7")
        Group(true)
        Check(conf[case.y] == y + 20 and conf[case.size] == size + 9, case.key .. ": the variant did not come on, or half-typed text was saved: "
            .. Values())
        Check(Shown() == inVariant, ("%s: the open popup shows %s after the variant came on, not %s"):format(case.key, Shown(), inVariant))
        focused = nil
        Click(box._msufPlus)
        Check(conf[case.x] == x and conf[case.y] == y + 21 and conf[case.size] == size + 9, ("%s: one step on Y in the variant stored %s, not "
            .. "%s/%s size %s"):format(case.key, Values(), x, y + 21, size + 9))
        Group(false)
        Check(conf[case.x] == x and conf[case.y] == y and conf[case.size] == size, ("%s: the step in the variant changed the normal profile to "
            .. "%s, from %s/%s size %s"):format(case.key, Values(), x, y, size))
        Check(Shown() == inNormal, ("%s: the open popup shows %s after the variant went off, not %s"):format(case.key, Shown(), inNormal))
        FocusY()
        Click(box._msufPlus)
        assert(conf[case.y] ~= y, case.key .. ": fixture: the step did nothing")
        EM2.Undo.DoUndo()
        Settle()
        Check(conf[case.y] == y and Shown() == editing, ("%s: the open popup shows %s after Undo with the cursor in Y, not %s"):format(
            case.key, Shown(), editing))
        Check(focused == box, case.key .. ": Undo took the cursor out of the Y box")
        Check(not EM2.QuickPopup.IsBoxEdited(box), case.key .. ": Undo left the restored Y marked as a draft")
        Click(box._msufPlus)
        Settle()
        box:SetText("7")
        EM2.Undo.DoUndo()
        Settle()
        Check(box:GetText() == "7", ("%s: Undo replaced half-typed text by %s"):format(case.key, box:GetText()))
        box:GetScript("OnEscapePressed")(box)
        Check(not box:HasFocus(), case.key .. ": Escape left the cursor in Y")
        Check(conf[case.y] == y and Shown() == inNormal, ("%s: the open popup shows %s after Undo and Escape in Y, not %s"):format(
            case.key, Shown(), inNormal))
        sizeBox:SetText(tostring(case.limit))
        sizeBox:GetScript("OnEnterPressed")(sizeBox)
        Settle()
        assert(conf[case.size] == case.limit, case.key .. ": fixture: the size limit was not stored: " .. conf[case.size])
        focused = sizeBox
        Click(sizeBox._msufPlus)
        Settle()
        Check(sizeBox:GetText() == tostring(case.limit), ("%s: a step past the limit shows size %s, saved is %s"):format(
            case.key, sizeBox:GetText(), conf[case.size]))
        sizeBox:ClearFocus()
        Click(sizeBox._msufMinus)
        Settle()
        Check(conf[case.size] == case.limit - 1 and sizeBox:GetText() == tostring(case.limit - 1),
            ("%s: one step down from the limit %s shows size %s and saved %s"):format(case.key, case.limit, sizeBox:GetText(), conf[case.size]))
        EM2.Popups.CloseAll()
        conf[case.size] = size
        for _, target in ipairs({ box, sizeBox }) do target.HasFocus, target.ClearFocus = nil, nil end
    end
    -- The live auras follow the variant too, down to the icon look all of them share.
    local styles = db.auras3.shared.appearanceIconStyles
    db.auras3.shared.appearanceIconStyles = { buff = { styleBorderEnabled = false } }
    assert(Variants.Replace(db, { version = 1, entries = { { name = "Group", conditions = { context = "world" },
        patch = { { path = { "auras3", "shared", "appearanceIconStyles", "buff", "styleBorderEnabled" }, value = true } } } } }))
    local live = core.UF.GetFrame("player")
    local function Border()
        return core.MSUF_Auras3.ResolveUnitFrameConfig("player", live.MSUFSpec).lanes.buff.iconStyle.borderEnabled
    end
    for _, on in ipairs({ false, true, false }) do
        Group(on)
        Check(Border() == on, ("buff icons on the player frame %s the border with the variant %s"):format(Border() and "have" or "miss",
            on and "on" or "off"))
    end
    db.auras3.shared.appearanceIconStyles = styles
    assert(Variants.Replace(db, nil))
    body.GetLeft, body.GetRight, body.GetBottom, body.GetTop = nil, nil, nil, nil
    core.ExportPublic("MSUF_EM2_ActiveAuraGroup", nil)
    for name, answer in pairs(client) do env[name] = answer end
    Settle()
end

-- 3. The Suite seam.
local API = core.EditModeAPI
Check(API.GetCapabilities().positionLockReason == true, "GetCapabilities does not announce positionLockReason")
local function Element(id, label, extra)
    local frame = env.CreateFrame("Frame", "Grammar_" .. id, ui)
    frame.left, frame.bottom, frame.width, frame.height = 300, 300, 150, 40
    local state = { x = 0, y = 0 }
    local element = {
        id = id, label = label, getFrame = function() return frame end,
        captureState = function() return { x = state.x, y = state.y } end,
        restoreState = function(saved) state.x, state.y = saved.x, saved.y return true end,
        movePosition = function() return true end,
    }
    for field, value in pairs(extra or {}) do element[field] = value end
    return element, frame
end
for _, bad in ipairs({ { "positionLockReason", 7, "invalid_position_lock_reason" },
    { "positionLockReason", "", "invalid_position_lock_reason" },
    { "positionLockReason", string.rep("a", 121), "invalid_position_lock_reason" },
    { "settingsLabel", "", "invalid_settings_label" }, { "settingsLabel", string.rep("a", 121), "invalid_settings_label" } }) do
    local ok, reason = API.RegisterElement("GrammarBad", Element("bad", "Bad", { [bad[1]] = bad[2] }))
    Check(not ok and reason == bad[3], bad[1] .. " accepted an invalid value: " .. tostring(reason))
end
local function Locked() return true end
local function Settings() return true end
local resets = 0
local function ResetElement() resets = resets + 1 return true end
assert(API.RegisterElement("GrammarSuite", Element("minimap", "Suite minimap", {
    group = "MSUF Suite", settingsLabel = "Open Minimap settings", openSettings = Settings, isPositionLocked = Locked,
    positionLockReason = "Set in Minimap › Placement", resetPosition = ResetElement })))
assert(API.RegisterElement("GrammarSuite", Element("map", "Suite map", {
    group = "MSUF Suite", settingsLabel = "Open Minimap settings", openSettings = Settings, isPositionLocked = Locked })))
assert(API.RegisterElement("GrammarSuite", Element("bags", "Suite bags", {
    group = "MSUF Suite", isPositionLocked = Locked, positionLockReason = function() return "Turn on Free placement ›" end })))
local unlockedElement = Element("chat", "Suite chat", { group = "MSUF Suite", resetPosition = ResetElement })
assert(API.RegisterElement("GrammarSuite", unlockedElement))
assert(API.RegisterElement("OldAddon", Element("bar", "Old bar", { openSettings = Settings, isPositionLocked = Locked })))
EM2.Movers.SyncAll()

-- What a click on a mover selects (Movers.lua): the session's key and the focus.
local function Select(key)
    EM2.State.SetUnitKey(key)
    EM2.Focus.SetSelection(key, nil, nil, { menu = false })
end
local function OpenExternal(key)
    Select(key)
    assert(EM2.Popups.Open(key), key .. " popup did not open")
    return Named("MSUF_EM2_ExternalPopup")
end
local function Pill(popup) return popup._liveStatus and popup._liveStatus._label:GetText() end
local function Reason(popup) return LineText(popup._lockReason) end

-- Identical rows share widgets, but each owner supplies its own increments.
do
    local function Number(id, step, axis, label)
        local value = 50
        return { kind = "number", id = id, label = label or axis or "Scale %", min = 0, max = 200, step = step, positionAxis = axis,
            get = function() return value end, set = function(v) value = v return true end }
    end
    local function Register(id, step, second)
        local controls = { Number("scale", step) }
        if second then
            controls = { Number("x", step, "x"), { kind = "toggle", id = "show", label = "Show",
                get = function() return true end, set = function() return true end }, Number("y", second, "y") }
        end
        assert(API.RegisterElement("GrammarSuite", Element(id, id, { extraControls = controls })))
    end
    Register("coarse", 5)
    Register("fine", 1)
    Register("free")
    Register("pair", 2, 7)
    Register("nextpair", 1, 3)
    EM2.Movers.SyncAll()
    local function Step(id, button, first, second)
        local key = "external:grammarsuite:" .. id
        local set = OpenExternal(key)._activeControlSet
        for i, expected in ipairs({ first, second }) do
            local field = set.numbers[i]
            local name = second and (i == 1 and "x" or "y") or "scale"
            Check(field.id == name and field.index == (i == 1 and 1 or 3), id .. " lost the field mapping for " .. name)
            Click(field.box[button])
            local actual = EM2.ExternalElements.GetControlValue(key, name)
            Check(actual == expected, ("%s %s stored %s, expected %s"):format(id, name, tostring(actual), expected))
        end
        return set
    end
    local single = Step("coarse", "_msufPlus", 55)
    Check(single == Step("fine", "_msufPlus", 51), "different increments duplicated the scale row")
    Step("coarse", "_msufMinus", 50)
    Step("free", "_msufMinus", 49)
    local pair = Step("pair", "_msufMinus", 48, 43)
    Check(pair == Step("nextpair", "_msufMinus", 49, 47), "different increments duplicated the position row")

    -- Use fresh IDs for each opening order so neither layout is already cached.
    for _, id in ipairs({ "a", "c" }) do
        local layouts = {
            pair = { Number(id, 2, nil, "A"), Number("b", 7, nil, "B") },
            single = { Number(id, 1, nil, "A:|number:b:B") },
            left = { Number(id, 3, nil, "A\0B") },
            right = { Number(id, 4, nil, "A\0C") },
        }
        local order = id == "a" and { "pair", "single", "left", "right" } or { "right", "left", "single", "pair" }
        for _, name in ipairs(order) do
            assert(API.RegisterElement("GrammarSuite", Element(id .. name, name, { extraControls = layouts[name] })))
        end
        EM2.Movers.SyncAll()
        local seen = {}
        for _, name in ipairs(order) do
            local set = OpenExternal("external:grammarsuite:" .. id .. name)._activeControlSet
            Check(not seen[set], id .. name .. " reused a different layout")
            seen[set] = true
            Check(#set.numbers == #layouts[name], id .. name .. " has the wrong field count")
            for j, spec in ipairs(layouts[name]) do
                if set.numbers[j] then Click(set.numbers[j].box._msufPlus) end
                Check(spec.get() == 50 + spec.step, id .. name .. " applied the wrong step to " .. spec.id)
            end
        end
    end
    EM2.Popups.CloseAll()
end

local popup = OpenExternal("external:grammarsuite:minimap")
Check(Pill(popup) == "Changes apply live", "a Suite element reads as a foreign addon: " .. tostring(Pill(popup)))
Check(Text(popup._settingsBtn) == "Open Minimap settings", "a full-caption settingsLabel is not shown as given: "
    .. tostring(Text(popup._settingsBtn)))
Check(Reason(popup) == "Set in Minimap › Placement", "the element's lock reason is not shown: " .. tostring(Reason(popup)))
Check(popup._positionRow:GetAlpha() < 1, "a locked X/Y row is not greyed")
local footerReset = popup._resetPosBtn
Check(footerReset and footerReset:IsShown() and footerReset._msufResetEnabled == false
    and footerReset._msufReason == "Set in Minimap › Placement", "a locked reset is not greyed with its reason")
local kind, _, why = ResetTarget()
Check(kind == nil and why == "Set in Minimap › Placement", "the toolbar Reset does not mirror a greyed popup reset")
EM2.HUD.RefreshControls(true)
Check(resetBtn._msufControlEnabled == false and resetBtn._msufTipText == "Set in Minimap › Placement",
    "the greyed toolbar Reset does not say why")

popup = OpenExternal("external:grammarsuite:map")
Check(Text(popup._settingsBtn) == "Open Minimap settings", "full caption without a reason: " .. tostring(Text(popup._settingsBtn)))
Check(Reason(popup) == "Set in MSUF Suite ›", "the default reason does not name the group: " .. tostring(Reason(popup)))

popup = OpenExternal("external:grammarsuite:bags")
Check(Reason(popup) == "Turn on Free placement ›", "a lock reason function is not shown: " .. tostring(Reason(popup)))
Check(Text(popup._settingsBtn) == "Open MSUF Suite settings", "an element without settingsLabel lost the generic caption")
Check(popup._resetPosBtn and not popup._resetPosBtn:IsShown(), "an element without resetPosition shows Reset position")

popup = OpenExternal("external:oldaddon:bar")
Check(Pill(popup) == "Managed by its addon", "another addon's element lost its pill")
Check(Text(popup._settingsBtn) == "Open OldAddon settings", "old element caption: " .. tostring(Text(popup._settingsBtn)))
Check(Reason(popup) == "Set in OldAddon ›" and popup._lockReason:IsMouseEnabled() == true,
    "an old element's greyed row has no default reason: " .. tostring(Reason(popup)))

popup = OpenExternal("external:grammarsuite:chat")
Check(Reason(popup) == nil and popup._positionRow:GetAlpha() == 1, "a movable element shows a lock reason")
resets = 0
CheckFooter("external", popup)
Check(Field(popup._resetPosBtn, "_msufResetEnabled") ~= false, "a movable element's reset is greyed")
EM2.Popups.CloseAll()
Select("external:grammarsuite:chat")
do
    EM2.HUD.RefreshControls(true)
    local view = assert(ChildByText(hud, "Selected only"))
    Check(EM2.HUD.UnitPageActive(), "unit preview missing before focus")
    Click(view)
    Check(not EM2.HUD.UnitPageActive(), "dummy auras still cover the chat selection")
    Click(view)
    Check(EM2.HUD.UnitPageActive(), "Show all did not restore the unit preview")
    local preview = assert(ChildByText(hud, "Preview"))
    Click(preview)
    Click(view)
    Click(view)
    Check(not EM2.HUD.UnitPageActive(), "Show all revived a preview the user disabled")
    Click(preview)
end
EM2.HUD.ResetCurrentPosition()
Check(resets == 1, "the toolbar Reset of a selected Suite element did not reset it")

-- Every way the list closes restarts the toolbar's auto-hide deadline, with a pick or without one.
do
    local dock, state = EM2.HUDDock, EM2.HUDDock.EnsureDockState()
    local oldAutoHide = state.autoHide
    state.autoHide = true
    local oldGetText, oldSetFocus = world.widgets.Methods.GetText, world.widgets.Methods.SetFocus
    world.widgets.Methods.GetText = function(self) return self.text or "" end
    world.widgets.Methods.SetFocus = function() end
    local toolbar = Named("MSUF_EM2_HUD")
    for _, case in ipairs({ { "ToggleFramePicker", true }, { "ToggleFramePicker" }, { "ToggleMenuPicker" } }) do
        dock.CancelAutoHide()
        dock.SetDockExpanded(true)
        EM2.HUD[case[1]]()
        local list, row = dock.framePicker, nil
        -- The client runs OnHide inside Hide.
        list.Hide = function(self)
            world.widgets.Methods.Hide(self)
            self:GetScript("OnHide")(self)
        end
        -- The pointer rests in the list while the deadline of the button it came from passes.
        list.mouseOver = true
        dock.ScheduleDockAutoHide()
        Settle()
        Check(toolbar:GetAlpha() == 1, "the toolbar faded behind its open list")
        list.mouseOver = false
        for _, candidate in ipairs(list._rows) do
            if candidate._msufKey == "external:grammarsuite:chat" then row = candidate end
        end
        Check(row ~= nil, "frame picker did not list the registered Suite element")
        if case[2] then Click(row) else list:Hide() end
        Settle()
        Check(toolbar:GetAlpha() < 0.2, case[1] .. (case[2] and ": a pick" or ": closing without a pick")
            .. " did not schedule toolbar auto-hide")
        list.Hide = nil
    end
    world.widgets.Methods.GetText, world.widgets.Methods.SetFocus = oldGetText, oldSetFocus
    -- A pointer that leaves a button fast can skip the bar around it.
    for name, button in pairs({
        ["frame settings"] = dock.inspectorSelection, ["Size and position"] = dock.inspectorSize,
        ["Selected only"] = dock.inspectorView,
    }) do
        dock.SetDockExpanded(true)
        for _, hook in ipairs({ "OnEnter", "OnLeave" }) do
            local script = button:GetScript(hook)
            if script then script(button) end
        end
        Settle()
        Check(toolbar:GetAlpha() < 0.2, name .. ": leaving the button did not schedule toolbar auto-hide")
    end
    state.autoHide = oldAutoHide
    if oldAutoHide then dock.SetDockExpanded(true) end
end

-- A free dock placed near the lower edge moves its status row above the toolbar.
do
    local dock, state = EM2.HUDDock, EM2.HUDDock.EnsureDockState()
    local oldDock, oldFreeX, oldFreeY = state.dock, state.freeX, state.freeY
    state.dock, state.freeX, state.freeY = "FREE", 0, -320
    EM2.HUD.Show()
    local row2 = assert(Named("MSUF_EM2_HUD_Row2"))
    local point, relativeTo, relativePoint = row2:GetPoint(1)
    Check(point == "BOTTOM" and relativeTo == Named("MSUF_EM2_HUD") and relativePoint == "TOP",
        "the status row falls below a free toolbar placed near the screen bottom")
    state.dock, state.freeX, state.freeY = oldDock, oldFreeX, oldFreeY
    EM2.HUD.Show()
end

-- Opening Edit Mode while Options is already visible keeps the toolbar behind it.
do
    local addon, oldMenu = env.MSUF, env.MSUF.MSUF2
    local menuOpen = true
    EM2.HUD.Hide()
    addon.MSUF2 = { frame = { IsShown = function() return menuOpen end } }
    EM2.HUD.Show()
    Check(not Named("MSUF_EM2_HUD"):IsShown() and EM2.HUDDock.menuPaused,
        "opening Edit Mode over the visible options window showed the toolbar")
    menuOpen = false
    EM2.HUD.SetMenuVisible(false)
    Check(Named("MSUF_EM2_HUD"):IsShown() and not EM2.HUDDock.menuPaused,
        "closing Options did not resume the paused Edit Mode toolbar")
    addon.MSUF2 = oldMenu
end

-- 4. Anchor: lit while set, names the frame by its shown name, right-click clears it.
local anchorBtn = assert(ChildByText(hud, "Anchor"), "toolbar Anchor missing")
EM2.HUD.RefreshControls(true)
Check(anchorBtn._msufActive ~= true, "Anchor is lit without an anchor")
Click(anchorBtn)
local picker = assert(Public("MSUF_EnsureAnchorPicker")(), "anchor picker missing")
local toolbar = Named("MSUF_EM2_HUD")
-- The second row sits one level above the toolbar.
Check(picker._topPanel:GetFrameStrata() == toolbar:GetFrameStrata()
    and picker._topPanel:GetFrameLevel() > toolbar:GetFrameLevel() + 1
    and picker:GetFrameStrata() == "FULLSCREEN_DIALOG",
    ("the toolbar covers the anchor picker's instructions: %s %s under %s %s"):format(picker._topPanel:GetFrameStrata(),
        picker._topPanel:GetFrameLevel(), toolbar:GetFrameStrata(), toolbar:GetFrameLevel()))
local scaledAnchor = world.widgets:CreateFrame("Frame", "MSUF_GrammarScaledAnchor", ui)
scaledAnchor.name = "MSUF_GrammarScaledAnchor"
scaledAnchor._testRect, scaledAnchor._testScale = { 110, 75, 40, 20 }, 2
scaledAnchor.GetEffectiveScale = function(self) return self._testScale end
scaledAnchor.GetLeft = function(self) return self._testRect[1] end
scaledAnchor.GetRight = function(self) return self._testRect[1] + self._testRect[3] end
scaledAnchor.GetBottom = function(self) return self._testRect[2] end
scaledAnchor.GetTop = function(self) return self._testRect[2] + self._testRect[4] end
local oldFoci, oldFocus, oldReturnMenu = env.GetMouseFoci, env.GetMouseFocus, picker._returnMenu
picker._returnMenu = function() end
env.GetMouseFoci = function() return { scaledAnchor } end
env.GetMouseFocus = function() return scaledAnchor end
picker:Show()
local pickerShow = picker:GetScript("OnShow")
if pickerShow then pickerShow(picker) end
local pickerUpdate = picker:GetScript("OnUpdate")
if pickerUpdate then pickerUpdate(picker, 0.04) end
local _, _, _, highlightX, highlightY = picker._highlight:GetPoint(1)
Check(math.abs((highlightX or 0) - 220) < 0.01 and math.abs((highlightY or 0) - 150) < 0.01
    and picker._highlight:GetWidth() == 80 and picker._highlight:GetHeight() == 40,
    ("scaled anchor outline is not aligned to its hovered frame: %s, %s, %s, %s"):format(
        tostring(highlightX), tostring(highlightY), tostring(picker._highlight:GetWidth()), tostring(picker._highlight:GetHeight())) .. " target=" .. tostring(picker._pickedName) .. " hover=" .. tostring(picker._hover:GetText()))
scaledAnchor.CanBeAccessedInContext = function() return false end
scaledAnchor.GetLeft = function() error("restricted anchor geometry was read") end
picker._elapsed = 0
if pickerUpdate then pickerUpdate(picker, 0.04) end
Check(not picker._highlight:IsShown(), "the picker read geometry from a context-restricted anchor")
picker:Hide()
env.GetMouseFoci, env.GetMouseFocus, picker._returnMenu = oldFoci, oldFocus, oldReturnMenu
picker._onPick("Grammar_chat")
picker:Hide()
Settle()
EM2.HUD.RefreshControls(true)
Check(db.general.anchorName == "Grammar_chat", "the picked anchor was not written")
Check(anchorBtn._msufActive == true, "Anchor is not lit while an anchor is set")
Check(tostring(anchorBtn._msufTipText):find("Suite chat", 1, true) ~= nil, "Anchor does not name the frame: "
    .. tostring(anchorBtn._msufTipText))
Click(anchorBtn, "RightButton")
Settle()
EM2.HUD.RefreshControls(true)
Check(db.general.anchorName == "UIParent" and anchorBtn._msufActive ~= true, "right-click did not clear the anchor")
if pad then
    -- The gamepad's pick ends with the Gamepad UI: a click would anchor another frame than the marked one.
    local restored, picked = 0, nil
    env.MSUF_AnchorPickerOverlay = picker -- the fixture does not name frames globally
    local function Pick()
        picker._returnMenu = function() restored = restored + 1 end
        picker._onPick = function(name) picked = name end
        picker:Show()
        DispatchVisibility(picker, true)
        PadPoll(true)
        Check(picker._hover:GetText() ~= picker._lHoverNone, "the gamepad marks no frame in the anchor picker")
    end
    local function NextFrame()
        local step = picker:GetScript("OnUpdate")
        if step then step(picker, 1) end
    end
    Pick()
    local marked = picker._hover:GetText()
    NextFrame()
    Check(picker:IsShown() and picker._hover:GetText() == marked, "the pointer moved the gamepad's choice")
    PadPoll(false)
    NextFrame()
    Check(not picker:IsShown(), "the anchor picker keeps the gamepad's choice without the Gamepad UI")
    picker:Hide()
    DispatchVisibility(picker, false)
    Check(restored == 1 and picked == nil, "the ended pick wrote an anchor or did not return the menu once")
    picker:Show()
    DispatchVisibility(picker, true)
    NextFrame()
    Check(picker:IsShown(), "after the gamepad's pick, the picker closes on the mouse")
    picker:Hide()
    DispatchVisibility(picker, false)
    Pick()
    local isActive = EM2.State.IsActive
    picker._returnMenu, EM2.State.IsActive = nil, function() return false end
    NextFrame()
    EM2.State.IsActive = isActive
    Check(not picker:IsShown(), "the gamepad's pick outlives Edit Mode and the menu")
    picker:Hide()
    DispatchVisibility(picker, false)
    PadPoll(false)
end

-- 5. Discard asks a question that names the loss.
Click(assert(ChildByText(hud, "Discard"), "toolbar Discard missing"))
local confirm = assert(Named("MSUF_EM2_CancelConfirm"), "Discard question missing")
Check(tostring(Text(confirm._message)):find("options settings included?", 1, true) ~= nil,
    "Discard does not say that options settings go too")
Check(Text(confirm._discardBtn) == "Discard" and Text(confirm._cancelBtn) == "Cancel", "Discard buttons are not Discard / Cancel")
if confirm._cancelBtn then Click(confirm._cancelBtn) else confirm:Hide() end
Check(EM2.State.IsActive() and not confirm:IsShown(), "Cancel left Edit Mode")
Click(ChildByText(hud, "Discard"))
CheckEscape(confirm, "Discard question")
Check(EM2.State.IsActive(), "Escape on the Discard question left Edit Mode")

-- 6. Combat that closes Edit Mode says so once, after the fight.
local function Count(list, text)
    local n = 0
    for _, line in ipairs(list) do if line:find(text, 1, true) then n = n + 1 end end
    return n
end
world:EnterCombat()
Check(not EM2.State.IsActive(), "combat did not close Edit Mode")
world:LeaveCombat()
Settle()
Check(Count(errors, "Edit Mode was closed by combat.") == 1, "combat close notice count " .. Count(errors, "closed by combat"))
Check(Count(errors, "locked in combat") + Count(world.prints, "locked in combat") == 0, "combat close still shows the lock message")
world:EnterCombat()
world:LeaveCombat()
Settle()
Check(Count(errors, "Edit Mode was closed by combat.") == 1, "a fight without Edit Mode repeated the notice")

-- Check before a menu restore or hover tick can change which opener looks active.
do
    local menuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
    menuWorld.FireVisibilityScripts(picker)
    local controlKey = rawget(env, "IsControlKeyDown")
    env.IsControlKeyDown = function() return false end
    local done = assert(ChildByText(hud, EM2.HUDKit.HelpText("EM_TOUR_DONE")), "toolbar Done missing")
    local function MenuPick() error("exit committed the menu pick") end
    for _, action in ipairs({ "Done", "Discard", "menu takeover" }) do
        assert(EM2.State.Enter("player"))
        FinishEntry()
        Click(anchorBtn)
        assert(picker:IsShown() and picker._onPick and picker:GetScript("OnUpdate")
            and picker:IsEventRegistered("GLOBAL_MOUSE_DOWN") and picker:IsEventRegistered("PLAYER_REGEN_DISABLED"))
        picker:GetScript("OnEvent")(picker, "GLOBAL_MOUSE_DOWN", "LeftButton")
        assert(picker:IsShown() and picker._sub:GetText() == picker._lCtrlRequired)
        if action == "Discard" then
            Click(ChildByText(hud, "Discard"))
            local question = assert(Named("MSUF_EM2_CancelConfirm"))
            assert(question:IsShown() and picker:IsShown())
            Click(question._discardBtn)
        else
            if action == "menu takeover" then picker._onPick = MenuPick end
            Click(done)
        end
        assert(not EM2.State.IsActive() and not EM2.HUD.IsShown(), action .. " did not exit Edit Mode")
        if action == "menu takeover" then
            Check(picker:IsShown() and picker._onPick == MenuPick and picker:GetScript("OnUpdate"),
                "HUD exit closed another owner's anchor picker")
        else
            Check(not picker:IsShown() and not picker._onPick and not picker._isCandidateAllowed
                and not picker:GetScript("OnUpdate") and not picker:IsEventRegistered("GLOBAL_MOUSE_DOWN")
                and not picker:IsEventRegistered("PLAYER_REGEN_DISABLED"), action .. " left the HUD anchor picker active")
        end
        picker:Hide()
        FinishEntry()
    end
    env.IsControlKeyDown = controlKey
end

-- 7. Blizzard layout: readable failure text, a question, then the reload prompt (N11).
local source = World.Read(root .. "/MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_Blizzard.lua")
local function Slice(first, last)
    local a = source:find(first, 1, true)
    local b = a and source:find(last, a, true)
    Check(b ~= nil, "Blizzard.lua has no " .. first)
    return b and source:sub(a, b - 1) or ""
end
local shown = {}
local sandbox = {
    MSUF = { Translate = function(text) return text end, UI = {
        ShowPrompt = function(_, spec) shown[#shown + 1] = spec end, HidePrompt = function() end } },
    STAGED_KEYS = { [1] = "minimap" }, reloadLabels = { [1] = "Minimap" }, RELOAD_PROMPT = "test",
    StagedRows = function() return { [3] = 1 }, nil, nil, nil, "Raid" end,
    NoteReloadPending = function() end, InCombat = function() return false end,
    CommitStaged = function() return true end,
    string = string, table = table, pairs = pairs, next = next, tostring = tostring,
}
local chunk = assert(loadstring(Slice("local function LayoutFailureText(", "local function ReportLayoutFailure(")
    .. Slice("local function OfferReload(", "local SNAPSHOT_KEYS") .. "\nreturn LayoutFailureText, OfferReload"))
setfenv(chunk, sandbox)
local FailureText, OfferReload = chunk()
FailureText = FailureText or tostring
Check(FailureText("no_preset_source") == "The Blizzard layout could not be created.", "a raw failure reason reaches the player")
Check(FailureText("combat") == "Not available in combat.", "combat failure text")
OfferReload(true)
local ask = shown[1]
Check(ask and ask.text == 'Apply your changes to Minimap in the Blizzard layout "Raid"?' and ask.accept == "Apply",
    "the layout prompt is not a question: " .. tostring(ask and ask.text))
if ask then ask.onAccept() end
local reload = shown[2]
Check(reload and reload.reload == true and reload.text:sub(-11) == "Reload now?" and reload.accept == "Reload"
    and reload.cancel == "Not now", "the reload prompt does not follow N11: " .. tostring(reload and reload.text))

assert(#failures == 0, "editmode_popup_grammar_smoke failed:\n" .. table.concat(failures, "\n"))
print("editmode_popup_grammar_smoke " .. flavor .. ": footers " .. table.concat(footers, ", ")
    .. "; toolbar, seam, anchor, discard, combat and layout prompts ok")
