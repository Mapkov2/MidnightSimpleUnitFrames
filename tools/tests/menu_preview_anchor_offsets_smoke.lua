-- A selected row or text slot must show the offsets its layout edits, independent of glyph or icon width.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local shift, cursorX, cursorY = false, 360, 240
local formIndex = 0
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.UnitIsPlayerControlledOrGroupMember = function(u) return u == "player" or u:match("^party%d+$") ~= nil end
        env.AnchorUtil = { FlowDirection = { Left = -1, Right = 1, Down = -1, Up = 1 }, FlowLayoutAxis = { Horizontal = 0, Vertical = 1 } }
        env.C_AddOns.IsAddOnLoaded = function() return true end
        env.GetShapeshiftForm = function() return formIndex end
        env.GetShapeshiftFormInfo = function() return 1, true, true, 768 end
        env.C_Spell = setmetatable({ GetSpellName = function(id) return id == 768 and "Cat Form" or "Spell" end }, { __index = env.C_Spell })
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsMouseButtonDown = function() return true end
        env.IsShiftKeyDown = function() return shift end
        env.GetCursorPosition = function() return cursorX, cursorY end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, db, core = mw.M, mw.env.MSUF_DB, mw.core
local barAPI = M.PreviewSelectionBar
M.IsConfigCombatLocked = function() return false end
local function Flush()
    mw:RunTimers()
    M.Theme.StopAllMenuAnimations()
end
local function Open(path, key)
    assert(M.Open(path))
    Flush()
    local ui = assert(M.cache[key].editorUI)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    Flush()
    return ui, ui.unitBox or ui.groupBox
end
local function Pick(ui, key)
    assert(ui:SelectPart(key), key)
    Flush()
end
local function Refresh(box)
    core.GF.InvalidateCompiledSpecs()
    box:Refresh("SETTINGS")
    Flush()
end
local function Drag(owner, handle, dx, dy)
    local driver = owner._dragFrame or owner.dragFrame
    World.FireScript(handle, "OnMouseDown", "LeftButton")
    assert(driver._handle == handle, "drag started on a different element")
    cursorX, cursorY = cursorX + dx, cursorY + dy
    World.FireScript(driver, "OnUpdate", 0.02)
    World.FireScript(handle, "OnMouseUp", "LeftButton")
    Flush()
    assert(owner._selectedHandle == handle and not driver._handle, handle._key .. " selection lost after drag")
end
local function Read(box, handle, x, y)
    local bar = box._msuf2SelectionBar
    local actualX, actualY = bar.editX:GetText(), bar.editY:GetText()
    assert(tonumber(actualX) == x and tonumber(actualY) == y,
        ("%s showed (%s,%s), expected (%s,%s)"):format(handle._key, actualX, actualY, x, y))
    return bar
end

local function Select(box, handle, x, y)
    assert(handle and handle:IsShown(), handle and handle._key or "missing handle")
    assert(barAPI.SelectHandle(box, handle))
    return Read(box, handle, x, y)
end
local ui, box = Open("party", "gf_editor")
assert(ui.mod.adapter.SetPresence(ui.partByKey["Whole group"], "party", true) ~= false)
ui:RefreshSelection()
Flush()
-- A straight drag never moves the untouched axis, including when a diagonal drag returns to it.
do
    local oldAlt = mw.env.IsAltKeyDown
    mw.env.IsAltKeyDown = function() return false end
    local helper = M.PreviewHelpers
    local function Rect(x, y)
        local frame = mw.env.CreateFrame("Frame", nil, box)
        frame.GetRect = function() return x, y, 14, 14 end
        frame.GetEffectiveScale = function() return 1 end
        return frame
    end
    local owner, target = {}, Rect(18, 7)
    helper.BeginPreviewSnap(owner, target, Rect(0, 0), Rect(20, 0))
    local snap = assert(owner._msufPreviewSnap)
    local x, y = helper.ApplyPreviewSnap(owner, 0, -6)
    assert(x == 0 and y == -7 and not snap.vertical:IsShown() and snap.horizontal:IsShown(), "vertical drag also changed X")
    x, y = helper.ApplyPreviewSnap(owner, 3, -6)
    assert(x == 2 and y == -7 and snap.vertical:IsShown() and snap.horizontal:IsShown(), "diagonal snap")
    x, y = helper.ApplyPreviewSnap(owner, 3, 0)
    assert(x == 2 and y == 0 and snap.vertical:IsShown() and not snap.horizontal:IsShown(), "horizontal drag also changed Y")
    x, y = helper.ApplyPreviewSnap(owner, 0, 0)
    assert(x == 0 and y == 0 and not snap.vertical:IsShown() and not snap.horizontal:IsShown(), "snap changed origin")
    helper.EndPreviewSnap(owner)
    mw.env.IsAltKeyDown = oldAlt
end

local conf = db.gf_party
local buff, debuff = conf.auras.buff, conf.auras.debuff
buff.x, buff.y, debuff.x, debuff.y = -56, 0, 4, 3
Pick(ui, "Buffs")
Refresh(box)
local function Enter(field, value)
    World.FireScript(field, "OnEditFocusGained")
    field:SetText(tostring(value))
    World.FireScript(field, "OnEnterPressed")
    Flush()
end
local function CheckFont(owner, handle, settings, key, sibling)
    local strip = owner._msuf2SelectionBar
    local before = tonumber(strip.editSize:GetText())
    assert(owner._selectedHandle == handle and strip.axisSize:IsShown() and before and strip.editSize:IsEnabled(), key .. " not editable")
    local other = settings[sibling]
    Enter(strip.editSize, before + 2)
    assert(settings[key] == before + 2 and settings[sibling] == other, key .. " wrote the wrong slot")
    World.FireScript(strip.axisSize.minusButton, "OnClick", "LeftButton")
    Flush()
    assert(settings[key] == before + 1 and tonumber(strip.editSize:GetText()) == before + 1, key .. " stepper stale")
end
local bar = Select(box, box._handles.buff, -56, 0)
local oldMax = buff.max
buff.max = 0
Refresh(box)
assert(not box._selectedHandle and not bar.editX:IsEnabled(), "empty lane kept an active offset")
buff.max = oldMax
Refresh(box)
assert(box._selectedHandle == box._handles.buff and bar.editX:IsEnabled(), "Buffs lost the selection when its icons returned")
buff.max = 0
Refresh(box)
Pick(ui, "Debuffs")
buff.max = oldMax
Refresh(box)
assert(box._selectedHandle == box._handles.debuff, "an older hidden lane stole a newer selection")
Pick(ui, "Buffs")
Enter(bar.editX, -41)
assert(buff.x == -41 and buff.y == 0 and debuff.x == 4 and debuff.y == 3, "buff X changed another coordinate")
Drag(box, box._handles.buff, 31, 16)
assert(buff.x ~= -41, "drag did not move the buff lane")
Read(box, box._handles.buff, buff.x, buff.y)
Pick(ui, "Debuffs")
local dh = box._handles.debuff
Select(box, dh, 4, 3)
Enter(bar.editY, -7)
assert(debuff.x == 4 and debuff.y == -7, "debuff Y lost its anchor")

conf.showHPText, conf.textLeft, conf.textRight = true, "CURRENT", "PERCENT"
conf.hpOffsetX, conf.hpOffsetY, conf.hpTextLeftOffsetY = 3, -6, 8
conf.hpTextRightOffsetX, conf.hpTextRightOffsetY = -4, 0
conf.showPowerText, conf.powerTextLeft, conf.powerTextRight = true, "CURRENT", "PERCENT"
conf.powerTextRightOffsetX, conf.powerTextRightOffsetY = 1, -3
Pick(ui, "Health text")
Refresh(box)
local handles = box._textHandles
assert(handles.hpRight:IsShown() and handles.hpLeft:IsShown() and not handles.hpGroup:IsShown(), "new text selection moves every slot")
Select(box, handles.hpRight, -4, 0)
CheckFont(box, handles.hpRight, conf, "hpTextRightFontSize", "hpTextLeftFontSize")
Enter(bar.editY, 11)
assert(conf.hpTextRightOffsetY == 11 and conf.hpTextLeftOffsetY == 8 and conf.hpOffsetY == -6, "right HP moved a sibling")
conf.hpTextReverse = true
Refresh(box)
Select(box, handles.hpRight, -4, 11)
Select(box, handles.powerRight, 1, -3)
CheckFont(box, handles.powerRight, conf, "powerTextRightFontSize", "hpTextRightFontSize")
Enter(bar.editX, 7)
assert(conf.powerTextRightOffsetX == 7, "right power slot X mismatch")
local function QuickActions(handle)
    World.FireScript(handle, "OnClick", "RightButton", false)
    local popup = assert(M.PreviewHelpers._previewHandleContextPopup)
    assert(popup:IsShown() and popup._handle == handle and popup._open:IsShown() and popup._keep:IsShown())
    return popup
end
local function ContextToggle(owner, source, target)
    local popup = QuickActions(source)
    local toggle = popup._moveText
    assert(toggle and toggle:IsShown(), source._key .. " has no movement choice")
    local combined = source._slotRegions
    assert(toggle:GetText() == M.Tr(combined and "Move separately" or "Move together"))
    World.FireScript(toggle, "OnClick", "LeftButton")
    Flush()
    assert(not popup:IsShown() and owner._selectedHandle == target and target:IsShown() and not source:IsShown(),
        source._key .. " did not switch to " .. target._key)
end
local function ShiftClick(owner, source, target)
    shift = true
    World.FireScript(source, "OnMouseDown", "LeftButton")
    World.FireScript(source, "OnMouseUp", "LeftButton")
    World.FireScript(source, "OnClick", "LeftButton", false)
    shift = false
    Flush()
    assert(owner._selectedHandle == target and target:IsShown() and not source:IsShown(),
        source._key .. " Shift-click did not switch to " .. target._key)
end
ContextToggle(box, handles.hpRight, handles.hpGroup)
Select(box, handles.hpGroup, 3, -6)
Enter(bar.editY, -2)
assert(conf.hpOffsetY == -2 and conf.hpTextLeftOffsetY == 8 and conf.hpTextRightOffsetY == 11, "combined HP moved one slot")
ShiftClick(box, handles.hpGroup, handles.hpRight)
Select(box, handles.hpRight, -4, 11)
Drag(box, handles.hpRight, -24, 31)
assert(conf.hpTextRightOffsetY ~= 11 and conf.hpTextLeftOffsetY == 8 and conf.hpOffsetY == -2, "reversed HP drag moved siblings")
Read(box, handles.hpRight, conf.hpTextRightOffsetX, conf.hpTextRightOffsetY)
conf.powerTextLeft, conf.powerTextCenter = "NONE", "NONE"
Refresh(box)
local popup = QuickActions(handles.powerRight)
assert(not popup._moveText:IsShown() and popup:GetHeight() == 76, "single slot kept a redundant command")
popup:Hide()
do
    local si, aura = conf.spellIndicators, "Renew"
    local spec = core.GF.SpellIndicators.SpecDefaults.HolyPriest and "HolyPriest" or "ClassicPriest"
    si.enabled, si.spec, si.specs, si.iconScale = true, spec, {}, 200
    M.GroupPage.SetCurrentSpellAura("party", aura, spec)
    Pick(ui, "Spell indicators")
    Refresh(box)
    local defaults = core.GF.SpellIndicators.SpecDefaults[spec][aura].placed
    local real
    for _, handle in pairs(box._handles) do
        if handle._cfgSpellItem and handle._cfgSpellItem.auraName == aura and handle:IsShown() then real = handle end
    end
    local fallback = box._handles.si
    assert(not fallback:IsShown(), "duplicate generic handle covers Renew")
    si.specs = { [spec] = { [aura] = { enabled = false } } }
    Refresh(box)
    assert(fallback:IsShown() and not real:IsShown(), "missing disabled spell insertion handle")
    si.specs = {}
    Refresh(box)
    assert(not fallback:IsShown() and real:IsShown(), "former insertion handle still selectable")
    assert(real and defaults.size == 22 and real._msufSpellIndicatorPlaced.size == 44, "scaled Renew fixture")
    for _, sparse in ipairs({ false, true }) do
        si.specs = sparse and { [spec] = { [aura] = { enabled = true } } } or {}
        Refresh(box)
        local calls, resolve = 0, M.GroupPage.SpellConfigFor
        M.GroupPage.SpellConfigFor = function(...) calls = calls + 1 return resolve(...) end
        assert(barAPI.SelectHandle(box, real))
        barAPI.Refresh(box)
        M.GroupPage.SpellConfigFor = resolve
        assert(calls == 0, "inherited quick read called the full spell model")
        local quick = box._msuf2SelectionBar.quick
        assert(quick:IsShown() and tonumber(quick.size:GetText()) == 22, "quick size used scaled pixels")
        assert(not (si.specs[spec] and si.specs[spec][aura].placed), "read materialized inherited placement")
        World.FireScript(quick.plus, "OnClick", "LeftButton")
        Flush()
        Refresh(box)
        local placed = si.specs[spec][aura].placed
        assert(placed.size == 23 and real._msufSpellIndicatorPlaced.size == 46, "scaled size applied twice")
        assert(defaults.size == 22 and placed.x == defaults.x and placed.anchor == defaults.anchor, "overwrote built-in placement")
        if not sparse then
            World.FireScript(real, "OnMouseDown", "LeftButton")
            assert(box._dragFrame._handle == real)
            M.GroupPage.SpellConfigFor = function(...) calls = calls + 1 return resolve(...) end
            cursorX, cursorY = cursorX + 12, cursorY + 4
            World.FireScript(box._dragFrame, "OnUpdate", 0.02)
            M.GroupPage.SpellConfigFor = resolve
            assert(calls == 0 and placed.x ~= defaults.x, "saved drag went through the full spell model")
            World.FireScript(real, "OnMouseUp", "LeftButton")
            Flush()
        end
    end
    local placed = si.specs[spec][aura].placed
    assert(barAPI.SelectHandle(box, real))
    World.FireScript(box, "OnKeyDown", "RIGHT")
    Flush()
    assert(placed.x == defaults.x + 1 and placed.y == defaults.y, "Renew nudge failed")
    World.FireScript(box._msuf2SelectionBar.resetButton, "OnClick", "LeftButton")
    Flush()
    assert(placed.x == defaults.x and placed.y == defaults.y, "reset discarded built-in spell offsets")
    assert(placed.size == 23 and placed.anchor == defaults.anchor, "reset changed spell appearance")
end
do
    conf.roleIcon, conf.roleIconShowHealer, conf.roleIconShowTank = true, true, true
    M.gfPreviewRoles = { party = "HEALER" }
    Pick(ui, "Role Icon")
    Refresh(box)
    local role, icon = box._handles.status_roleIcon, box._mock._cell.roleIcon
    assert(role:IsShown() and icon:IsShown() and barAPI.SelectHandle(box, role), "healer role fixture")
    conf.roleIconShowHealer = false
    Refresh(box)
    assert(not icon:IsShown() and not role:IsShown() and box._selectedHandle ~= role, "filtered healer handle still selectable")
    M.gfPreviewRoles.party = "TANK"
    Refresh(box)
    assert(role:IsShown() and icon:IsShown(), "allowed role lost its handle")
end
if client == "Mainline" then
    conf.auras.enabled, conf.auras.renderer = true, "CUSTOM"
    buff.enabled, buff.max, buff.showAuraBars = true, 3, true
    debuff.enabled, debuff.max, debuff.showAuraBars = true, 3, true
    buff.auraBarStyle = { growth = "LEFT", combineDebuffs = false, iconPlacement = "OUTSIDE_LEFT" }
    Pick(ui, "Debuffs")
    Refresh(box)
    local x = debuff.x
    assert(dh:IsShown() and barAPI.SelectHandle(box, dh), "split bar fixture")
    buff.auraBarStyle.combineDebuffs = true
    Refresh(box)
    local cell = box._mock._cell
    assert(cell._msufGFCombinedAuraBars and not cell._msufGFFrameAuraPreviewHosts.debuff:IsShown(), "combined bar fixture")
    assert(not dh:IsShown() and box._selectedHandle ~= dh and box._handles.buff:IsShown(), "combined bar retained debuff handle")
    buff.auraBarStyle.combineDebuffs = false
    Refresh(box)
    assert(dh:IsShown() and debuff.x == x, "split did not restore debuff placement")
end
local unitUI, unit = Open("uf_player", "uf_editor")
do
    local scene, apply = unit._unitScene, core.UF.ApplySceneSpec
    core.UF.ApplySceneSpec = function() return false end
    local refreshed = scene:RefreshGeometry(true)
    core.UF.ApplySceneSpec = apply
    assert(refreshed == false, "failed border apply reported successful geometry refresh")
    assert(scene:RefreshGeometry(true), "geometry refresh did not recover")
end
local player, own = db.player, db.auras3.perUnit.player
player.showHP, player.textLeft, player.textRight = true, "CURRENT", "PERCENT"
player.hpOffsetY, player.hpTextLeftOffsetY = -7, 9
player.hpTextRightOffsetX, player.hpTextRightOffsetY = 2, 0
player.showPower, player.showPowerText, player.powerTextLeft, player.powerTextRight = true, true, "CURRENT", "PERCENT"
player.powerTextRightOffsetX, player.powerTextRightOffsetY = -2, 4
db.auras3.showPlayer, own.overrideLayout, own.layoutShared.showBuffs = true, true, true
local layout = core.MSUF_Auras3.MenuModel
layout.WriteNumber("player", "buffGroupOffsetX", 23, -4096, 4096)
layout.WriteNumber("player", "buffGroupOffsetY", 16, -4096, 4096)
core.MSUF_Auras3.BumpRuntimeConfig()
Pick(unitUI, "Buffs")
core.UFPreview.Refresh(unit, "SETTINGS")
Flush()
local unitBar = Select(unit, unit.handleAuraBuffs, 23, 16)
Enter(unitBar.editY, -5)
assert(layout.ReadNumber("player", "buffGroupOffsetY", 0, -4096, 4096) == -5, "unit buff Y lost anchor")
Pick(unitUI, "HP Text")
assert(unit.handleHPRight:IsShown() and unit.handleHPLeft:IsShown() and not unit.handleHP:IsShown(), "new unit text groups all slots")
Select(unit, unit.handleHPRight, 2, 0)
CheckFont(unit, unit.handleHPRight, player, "hpTextRightFontSize", "hpTextLeftFontSize")
Enter(unitBar.editY, 11)
assert(player.hpTextRightOffsetY == 11 and player.hpTextLeftOffsetY == 9 and player.hpOffsetY == -7, "unit right HP moved siblings")
Select(unit, unit.handlePowerRight, -2, 4)
CheckFont(unit, unit.handlePowerRight, player, "powerTextRightFontSize", "hpTextRightFontSize")
Enter(unitBar.editX, 7)
assert(player.powerTextRightOffsetX == 7, "unit right power slot X mismatch")
ContextToggle(unit, unit.handlePowerRight, unit.handlePower)
ShiftClick(unit, unit.handlePower, unit.handlePowerRight)
Select(unit, unit.handlePowerRight, 7, 4)
Select(unit, unit.handleHPRight, 2, 11)
ShiftClick(unit, unit.handleHPRight, unit.handleHP)
ContextToggle(unit, unit.handleHP, unit.handleHPRight)
Select(unit, unit.handleHPRight, 2, 11)
Drag(unit, unit.handleHPRight, 23, 35)
assert(player.hpTextRightOffsetY ~= 11 and player.hpTextLeftOffsetY == 9 and player.hpOffsetY == -7, "unit HP drag moved siblings")
Read(unit, unit.handleHPRight, player.hpTextRightOffsetX, player.hpTextRightOffsetY)
-- Edit the real slot controls, first adding another value and then removing the previously selected one.
Select(unit, unit.handlePowerRight, 7, 4)
Pick(unitUI, "Power Text")
local function Mode(field, mode)
    for _, row in ipairs(unitUI.partByKey["Power Text"].settings) do
        if row.savedKey == "player.powerText" .. field then
            -- A home builds a closed section's rows when it opens: the player opens the slot sections (a row reveal would move
            -- the preview's focus to that slot).
            if unitUI.homes and not (unitUI.unitEditorWidgets[row.key] and unitUI.unitEditorWidgets[row.key]:IsVisible()) then
                unitUI.inspectorPanel:SetSize(380, 3000)
                unitUI:Layout()
                World.OpenSections(unitUI)
                Flush()
            end
            local control = assert(unitUI.unitEditorWidgets[row.key])
            assert(control:IsEnabled())
            control._msuf2CommandAction.set(mode)
            Flush()
            return
        end
    end
    error(field)
end
Mode("Left", "NONE")
assert(unit._msuf2PartZoom and unit._selectedHandle == unit.handlePowerRight, "unrelated slot dropped current focus")
Mode("Center", "CURRENT")
assert(not unit._msuf2PartZoom, "new slot is still zoomed onto the old slot")
assert(unit._selectedHandle == unit.handlePowerCenter and unit.handlePowerCenter:IsShown(), "new visible power text not selected")
Mode("Right", "NONE")
assert(unit._selectedHandle == unit.handlePowerCenter and M.unitTextSlotSelection.player.power == "center", "lost power text")
Mode("Left", "PERCENT")
assert(unit._selectedHandle == unit.handlePowerLeft, "did not follow the edited slot")
Mode("Left", "NONE")
assert(unit._selectedHandle == unit.handlePowerCenter and unitBar.editX:IsEnabled(), "fallback missed remaining slot")

-- Debuffs define the upper edge. The first fine Y adjustment after a drop changes that edge.
do
    player.hpTextRightOffsetX, player.hpTextRightOffsetY = 2, 0
    player.showLevelIndicator = false
    player.restedStateIndicatorAnchor, player.restedStateIndicatorSize = "CENTER", 14
    player.restedStateIndicatorOffsetX, player.restedStateIndicatorOffsetY = 10, 0
    player.incomingResIndicatorAnchor, player.incomingResIndicatorSize = "CENTER", 14
    db.general.castbarPlayerOffsetY = -78
    unit.canvas:SetSize(740, 670)
    own.layoutShared.showBuffs, own.layoutShared.showDebuffs = false, true
    own.layout.debuffAnchor = "TOPLEFT"
    layout.WriteNumber("player", "debuffGroupIconSize", 24, 8, 64)
    layout.WriteNumber("player", "debuffSpacing", 1, 0, 40)
    layout.WriteNumber("player", "debuffGroupOffsetX", 2, -4096, 4096)
    layout.WriteNumber("player", "debuffGroupOffsetY", 40, -4096, 4096)
    core.MSUF_Auras3.BumpRuntimeConfig()
    M.UnitPage.RefreshStatusRuntime("player")
    World.FireScript(unit.zoomFitButton, "OnClick", "LeftButton")
    Pick(unitUI, "Debuffs")
    core.UFPreview.Refresh(unit, "SETTINGS")
    Flush()
    local bar = Select(unit, unit.handleAuraDebuffs, 2, 40)
    local scale = unit._mockEffectiveScale * unit.canvas:GetEffectiveScale()
    local k, x, y = unit._mockScale, unit._mockBaseOffsetX, unit._mockBaseOffsetY
    local function SameView(step)
        assert(unit._mockScale == k and unit._mockBaseOffsetX == x and unit._mockBaseOffsetY == y,
            step .. " recentered the whole preview from Y " .. y .. " to " .. unit._mockBaseOffsetY)
    end
    local outer = unit._msufPreviewScene.maxY
    Drag(unit, unit.handleAuraDebuffs, -scale, -15 * scale)
    SameView("drop")
    assert(unit._msufPreviewScene.maxY < outer, "debuff lane is not the upper edge")
    Read(unit, unit.handleAuraDebuffs, 1, 25)
    World.FireScript(bar.axisX.minusButton, "OnClick", "LeftButton")
    Flush()
    SameView("X -1")
    World.FireScript(bar.axisY.plusButton, "OnClick", "LeftButton")
    Flush()
    Read(unit, unit.handleAuraDebuffs, 0, 26)
    SameView("Y +1")
    Enter(bar.editY, 700)
    assert(not unit._releasedView and unit._mockScale < k, "overflow did not refit the complete layout")
end
-- A detached slot adds its individual offset to the shared text position.
do
    player.powerBarDetached, player.detachedPowerBarTextOnBar, player.showPowerBar = true, true, true
    player.directTextLayout = true
    player.powerOffsetX, player.powerOffsetY = -13, 4
    player.powerTextCenterOffsetX, player.powerTextCenterOffsetY = 0, 0
    player.powerTextRightOffsetX, player.powerTextRightOffsetY = 9, -6
    player.powerTextRight = "PERCENT"
    core.UF.Config.Refresh()
    Pick(unitUI, "Power Text")
    core.UFPreview.Refresh(unit, "SETTINGS")
    Flush()
    local function Position(x, y)
        local _, anchor, _, ax, ay = unit.mock._body.powerTextCenter:GetPoint(1)
        assert(anchor == unit.mock._body.targetPowerBar and ax == x and ay == y, "detached center layout")
        Read(unit, unit.handlePowerCenter, x, y)
    end
    Select(unit, unit.handlePowerCenter, -13, 4)
    Position(-13, 4)
    Enter(unitBar.editX, 0)
    Position(0, 4)
    Enter(unitBar.editY, 0)
    Position(0, 0)
    assert(player.powerOffsetX == -13 and player.powerOffsetY == 4 and player.powerTextCenterOffsetX == 13
        and player.powerTextCenterOffsetY == -4, "moving one slot changed the base")
    Select(unit, unit.handlePowerRight, -4, -2)
    assert(player.powerTextRightOffsetX == 9 and player.powerTextRightOffsetY == -6, "detached sibling moved")
    Select(unit, unit.handlePowerCenter, 0, 0)
    World.FireScript(unitBar.axisX.plusButton, "OnClick", "LeftButton")
    Flush()
    Position(1, 0)
    World.FireScript(unitBar.resetButton, "OnClick", "LeftButton")
    Flush()
    Position(-13, 4)
    assert(M.Undo(), "detached slot reset did not add an undo step")
    Flush()
    Position(1, 0)
    assert(M.Redo(), "detached slot reset did not redo")
    Flush()
    Position(-13, 4)
    player = mw.env.MSUF_DB.player
    player.powerBarDetached = false
    core.UF.Config.Refresh()
    core.UFPreview.Refresh(unit, "SETTINGS")
    Flush()
    Select(unit, unit.handlePowerRight, 9, -6)
end
-- The portrait replaces the visual, while the independent lane keeps its own position.
do
    local item = layout.CustomContainer("player", 4, true)
    item.enabled, item.playerDefensives, item.portraitIcon = true, true, true
    item.placed.x, item.placed.y = -293, 11
    player.portraitMode, item.spellIDs = "LEFT", "17"
    core.UF.Config.Refresh()
    local function RepaintAura()
        M.ApplyService.RequestAuras("player", "MSUF2_PREVIEW")
        M.ApplyService.Flush()
        unit:RequestRefresh("OPTIONS_APPLY_DB_IMMEDIATE")
        Flush()
    end
    RepaintAura()
    local h = unit.handleAuraCustom4
    local host = unit.mock._body._msufGFFrameAuraPreviewHosts.defensivePortrait
    assert(h:IsShown() and host and h._msufAuraDragVisual == host, "portrait aura fixture")
    assert(barAPI.SelectHandle(unit, h))
    M.ClearHistory()
    local steps = M.GetHistoryState().undoCount
    local _, rel, _, x, y = host:GetPoint(1)
    core.UFPreviewSelection.NudgeSelectedDelta(unit, 0, 1)
    Flush()
    assert(item.placed.x == -293 and item.placed.y == 11, "portrait nudge moved the standalone defensive lane")
    assert(not unitBar.editX:IsEnabled() and not unitBar.editY:IsEnabled(), "portrait offers editing of unrelated offsets")
    Enter(unitBar.editX, 15)
    World.FireScript(unitBar.resetButton, "OnClick", "LeftButton")
    Flush()
    Drag(unit, h, 40, 26)
    local _, target, _, ax, ay = host:GetPoint(1)
    assert(rel == target and ax == x and ay == y, "drag displaced portrait aura")
    assert(item.placed.x == -293 and item.placed.y == 11 and M.GetHistoryState().undoCount == steps, "portrait made a hidden edit")
    item.portraitIcon = false
    RepaintAura()
    Select(unit, h, -293, 11)
    assert(unitBar.editX:IsEnabled() and unitBar.editY:IsEnabled(), "standalone axes stayed locked")
    core.UFPreviewSelection.NudgeSelectedDelta(unit, 1, 0)
    Flush()
    assert(item.placed.x == -292, "standalone lane lost movement")
    Enter(unitBar.editX, 5000)
    Enter(unitBar.editY, -5000)
    assert(item.placed.x == 4096 and item.placed.y == -4096, "custom offsets exceed runtime limit")
    Read(unit, h, 4096, -4096)
    item.placed.x, item.placed.y = 5000, -5000
    RepaintAura()
    Select(unit, h, 4096, -4096)
    assert(item.placed.x == 5000 and item.placed.y == -5000, "selection rewrote saved offsets")
    core.UFPreviewSelection.NudgeSelectedDelta(unit, -1, 1)
    Flush()
    assert(item.placed.x == 4095 and item.placed.y == -4095, "inward nudge was lost")
    Read(unit, h, 4095, -4095)
end
do
    player.showStanceIndicator = true
    core.UF.Config.RefreshUnit("player")
    core.UFPreview.SelectStatusIcon("stance")
    core.UFPreview.SetStatusPreviewMode("current")
    for _, index in ipairs({ 1, 0 }) do
        formIndex = index
        unit:RequestRefresh("SETTINGS")
        Flush()
        local label = unit.mock._body.stanceIndicatorText
        assert(label and label:IsShown(), "stance sample fixture")
        assert(label:GetText() == (index == 1 and "Cat Form" or core.Translate("Stance")), "stance preview lost the active form or fallback")
    end
end
if client == "Forever" then
    -- The ring can leave the selected text slot before Y starts moving it.
    Pick(unitUI, "HP Text")
    local power, hp = unit.handlePowerRight, unit.handleHPRight
    local env, pad, input = mw.env, assert(core.PadNavigation)
    local methods = mw.world.widgets.Methods
    env.InputUtil = { IsGamepadUIEnabled = function() return true end }
    env.IsModifierKeyDown = function() return false end
    methods.EnableGamePadButton = function(self, on) if on then input = self end end
    methods.EnableGamePadStick = function() end
    env.GameTooltip = false
    for _, handle in ipairs({ power, hp }) do
        function handle:MouseDown(button) World.FireScript(self, "OnMouseDown", button) end
        function handle:MouseUp(button) World.FireScript(self, "OnMouseUp", button) end
    end
    function power:GetRect() return 1000, 500, 40, 20 end
    function hp:GetRect() return 1000, 540, 40, 20 end
    M.ResumeForeverPadNavigation()
    assert(pad.SelectControl(power) and pad.IsCapturing())
    local now = env.GetTime()
    env.GetTime = function() return now end
    local function Press(button)
        now = now + 0.2
        World.FireScript(input, "OnGamePadButtonDown", button)
        World.FireScript(input, "OnGamePadButtonUp", button)
    end
    local function Nudge(powerY, hpY)
        Press("PAD4")
        Press("PADDUP")
        assert(player.powerTextRightOffsetY == powerY and player.hpTextRightOffsetY == hpY,
            ("Y moved power/HP to %s/%s, expected %s/%s"):format(player.powerTextRightOffsetY, player.hpTextRightOffsetY, powerY, hpY))
        Press("PAD4")
    end
    local powerY, hpY = player.powerTextRightOffsetY, player.hpTextRightOffsetY
    Press("PAD1")
    assert(unit._selectedHandle == power and not M.previewHandleDriver)
    Nudge(powerY + 1, hpY)
    Press("PADDUP")
    assert(pad.GetSelection() == hp and unit._selectedHandle == power)
    Nudge(powerY + 1, hpY + 1)
    assert(unit._selectedHandle == hp and pad.GetSelection() == hp)
    local plus = unitBar.axisX.plusButton
    function plus:GetRect() return 1100, 500, 20, 20 end
    plus:EnableMouse(true)
    assert(pad.SelectControl(plus))
    Nudge(powerY + 1, hpY + 2)
    -- A resting pointer over both handles must not turn Y into a mouse pick.
    function hp:GetRect() return 1000, 512, 40, 20 end
    local scale = hp:GetEffectiveScale()
    cursorX, cursorY = 1010 * scale, 516 * scale
    assert(barAPI.SelectHandle(unit, power) and pad.SelectControl(hp))
    assert(M.PreviewHelpers.PickPreviewOverlap(unit, hp, unit.handles), "expected overlapping handles")
    Nudge(powerY + 1, hpY + 3)
    assert(unit._selectedHandle == hp and pad.GetSelection() == hp and not M.Widgets.IsDropdownOpen())
end
print("PASS: " .. client .. " preview aura anchors, text slots, shared offsets and axis snapping")
