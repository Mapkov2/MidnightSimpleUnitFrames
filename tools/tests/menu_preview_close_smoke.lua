-- Closing a page releases only its previews; an unchanged idle owner must not
-- rebuild the live Boss/Arena families; the editor's dropdown bar samples fit their lanes.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MW.Open(root, flavor, { page = "home", clientScriptBindings = true })
local M, core = mw.M, mw.core
local function Settle() mw:RunTimers(); M.Theme.StopAllMenuAnimations() end
-- The family switches are locals of the page preview sync (MSUF_Menu2_PagePreviews.lua).
local function Upvalue(fn, name)
    local index = 1
    while true do
        local key, value = debug.getupvalue(fn, index)
        if key == name then return value end
        assert(key ~= nil, "the page preview sync no longer reaches " .. name)
        index = index + 1
    end
end
local boss = Upvalue(M.SyncBossPagePreviewForKey, "SetBossPagePreviewActive")
local arena = Upvalue(Upvalue(M.SyncBossPagePreviewForKey, "SyncArenaPagePreview"), "SetArenaPagePreviewActive")
local calls = 0
local function Count(event)
    if event == "call" then
        local fn = debug.getinfo(2, "f").func
        if fn == boss or fn == arena then calls = calls + 1 end
    end
end
local function Close()
    calls = 0
    debug.sethook(Count, "c")
    M.HideSlashMenuAndMinibar(mw.win)
    Settle()
    debug.sethook()
    return calls
end
assert(Close() == 0, "idle close redundantly synchronizes Boss/Arena previews: " .. calls)

-- The same idle page can coexist with Edit Mode's independent preview request.
local preview = core.UF.Preview
preview.SetEditMode(true)
preview.SetBoss(true)
assert(M.Open("home")); Settle()
assert(Close() == 0, "idle close rebuilt Edit Mode's family previews")
assert(preview.State.editMode == true and preview.State.boss == true, "close changed Edit Mode ownership")
preview.SetEditMode(nil)
preview.SetBoss(nil)
-- Both settled and still queued family pages release their page ownership.
for _, family in ipairs({ "boss", "arena" }) do
    if core.Client.SupportsUnit(family) then
        assert(M.Open("uf_" .. family)); Settle()
        assert(M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI.scope == family, "family route missed editor tab")
        assert(preview.State[family .. "Page"] == true, family .. " page did not acquire its preview")
        local auraFlag = family == "arena" and "MSUF2_ArenaPageAuraPreviewActive" or "MSUF2_BossPageAuraPreviewActive"
        assert(core.PublicGlobals[auraFlag] == true, family .. " page did not acquire its aura preview")
        assert(M.EditorPilot.Open("all frames")); Settle()
        assert(preview.State[family .. "Page"] ~= true and not core.PublicGlobals[auraFlag], family .. " survived tab switch")
        assert(M.EditorPilot.Open(family)); Settle()
        assert(preview.State[family .. "Page"] == true, family .. " tab did not reacquire its preview")
        Close()
        assert(preview.State[family .. "Page"] ~= true, family .. " page survived close")
        assert(M.Open("uf_" .. family))
        Close() -- Close before the delayed page preview request gets its turn.
        assert(preview.State[family .. "Page"] ~= true, family .. " delayed preview survived close")
        assert(M.Open("uf_" .. family)); Settle()
        mw.world:EnterCombat(); Settle()
        assert(not mw.win:IsShown(), "combat did not close the menu")
        mw.world:LeaveCombat(); Settle()
        assert(preview.State[family .. "Page"] ~= true, family .. " page reactivated after combat")
    end
end
if core.Client.SupportsUnit("boss") and core.Client.SupportsUnit("arena") then
    assert(M.Open("uf_boss")); Settle()
    local ui = M.cache.uf_editor.editorUI
    ui:SetScope("arena"); Settle()
    assert(preview.State.arenaPage and not preview.State.bossPage, "stacked family ownership crossed tabs")
    ui:SetScope("boss")
    assert(M.EditorPilot.Open("all frames")); Settle()
    assert(not preview.State.bossPage and not preview.State.arenaPage, "queued family reappeared on All frames")
    Close()
end
-- The editor's Frame Defaults castbar parts run a fake cast on the real castbar of the unit their preview selects (boss and arena
-- borrow their frame preview so the castbar anchors as live). It has to stop with the part, the scope, the window and combat.
local apply = core.PublicGlobals.MSUF_ApplyCastbarPagePreviewState
local lastUnit, castCalls
core.ExportPublic("MSUF_ApplyCastbarPagePreviewState", function(unit)
    lastUnit, castCalls = unit, (castCalls or 0) + 1
    return unit
end)
assert(M.Open("opt_castbar")); Settle()
local ui = M.cache.frame_defaults.editorUI
assert(M.activeKey == "frame_defaults" and ui.scope == "all frames" and ui.inspectedKey == "Castbar", "opt_castbar missed the Castbar part")
assert(lastUnit == "player", "castbar part did not acquire its preview")
ui.castPreview.unitButton._msuf2OnValueChanged("target")
assert(lastUnit == "target", "unit selector did not retarget the castbar preview")
for _, family in ipairs({ "boss", "arena" }) do
    if core.Client.SupportsUnit(family) then
        M.SetCastbarPreviewUnit(family)
        assert(lastUnit == family and preview.State[family .. "Page"] == true, family .. " castbar did not borrow its frame preview")
        M.SetCastbarPreviewUnit("player")
        assert(lastUnit == "player" and preview.State[family .. "Page"] ~= true, family .. " frame preview outlived its castbar")
    end
end
M.SetCastbarPreviewUnit("player")
assert(lastUnit == "player", "unit selector did not return to Player")
assert(ui:SelectPart("Health")); Settle()
assert(lastUnit == nil, "a part without castbar rows kept the castbar preview")
assert(ui:SelectPart("Channel ticks")); Settle()
assert(lastUnit == "player", "another castbar part did not restart the castbar preview")
-- The sample's own links select without the list, and the cast link opens the Castbar part.
ui.sharedSample.links.hpBar:Click("LeftButton")
assert(ui.inspectedKey == "Health" and lastUnit == nil, "sample click on the frame kept the castbar preview")
ui.sharedSample.links.cast:Click("LeftButton")
assert(ui.inspectedKey == "Castbar" and lastUnit == "player", "sample click on the cast did not start the castbar preview")
assert(M.EditorPilot.Open("player")); Settle()
assert(lastUnit == nil, "another scope kept the castbar preview")
assert(M.EditorPilot.Open("all frames")); Settle()
assert(ui.inspectedKey == "Castbar" and lastUnit == "player", "back on Frame Defaults the castbar preview did not return")
-- Leaving Unitframes' Castbar part must not start the Frame Defaults castbar preview when Frame Defaults is on Health.
assert(ui:SelectPart("Health")); Settle()
local unitUI = assert(M.EditorPilot.Open("player")); assert(unitUI:SelectPart("Castbar")); Settle()
castCalls = 0
assert(M.EditorPilot.Open("all frames")); Settle()
assert(ui.inspectedKey == "Health" and lastUnit == nil and castCalls == 0, "the unit scope's Castbar part started the castbar preview")
assert(ui:SelectPart("Castbar")); Settle()
assert(lastUnit == "player")
castCalls = 0
Close()
assert(castCalls == 1 and lastUnit == nil, "closing leaked/repeated the castbar preview")
assert(M.Open("opt_castbar")); Settle()
assert(lastUnit == "player", "reopening did not restart the castbar preview")
mw.world:EnterCombat(); Settle()
assert(not mw.win:IsShown() and lastUnit == nil, "combat close leaked the castbar preview")
mw.world:LeaveCombat(); Settle()
assert(lastUnit == nil, "castbar preview reactivated after combat")
core.ExportPublic("MSUF_ApplyCastbarPagePreviewState", apply)

-- A manual restore reacquires the page before Edit Mode tears down the shared previews.
local reducedMotion = M.Theme.ReducedMotionEnabled
M.Theme.ReducedMotionEnabled = function() return true end
for _, unit in ipairs({ "player", "target", "focus" }) do
    if core.Client.SupportsUnit(unit) then
        assert(M.Open("opt_castbar"))
        M.SetCastbarPreviewUnit(unit)
        Settle()
        assert(core.EditMode.Enter("player"))
        Settle()
        if not mw.win._msuf2Minimized then
            assert(M.ParkMenuForEditMode())
            Settle()
        end
        assert(not mw.win:IsShown() and mw.win._msuf2Minimized, "Edit Mode did not park the menu")
        assert(M.RestoreMinimizedSlashMenu(mw.win))
        Settle()
        local bar = assert(core.Castbars.Frames.Get(unit .. "Preview"))
        assert(bar:IsShown() and bar.MSUF_testMode, unit .. " menu preview did not start after restore")
        core.EditMode.Exit()
        Settle()
        assert(bar:IsShown() and bar.MSUF_testMode and bar:GetScript("OnUpdate"), unit .. " menu preview stopped on Edit Mode exit")
        Close()
        assert(not bar.MSUF_testMode and not bar:GetScript("OnUpdate"), unit .. " menu preview survived close")
    end
end
M.Theme.ReducedMotionEnabled = reducedMotion
-- Like the client, Show() on a hidden frame under a visible parent runs its OnShow:
-- a dropdown field paints once, and its bar sample builds from the lane's OnShow.
local Methods = mw.world.widgets.Methods
local methodShow = Methods.Show
function Methods.Show(self, ...)
    local wasShown = self:IsShown()
    methodShow(self, ...)
    if not wasShown and self:IsVisible() then MW.FireScript(self, "OnShow") end
end
local ui = assert(M.EditorPilot.Open("all frames", "Absorb and heal prediction"))
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
Settle()
local choices = {}
for _, setting in ipairs(ui.partByKey["Absorb and heal prediction"].settings) do
    if setting.kind == "dropdown" and ui:Reveal("all frames", "Absorb and heal prediction", setting) then
        local widget = ui.unitEditorWidgets[setting.key]
        if widget and widget._msuf2BarPreview then choices[#choices + 1] = widget end
    end
end
Settle()
Methods.Show = methodShow
assert(#choices > 0, "the editor did not create an absorb anchor sample")
for _, choice in ipairs(choices) do
    local lane = choice._msuf2BarPreview[1]
    local sample = assert(lane.surface.scene, "absorb anchor scene missing"):Frame()
    assert(sample:GetParent() == lane.host, "absorb sample escaped its dropdown lane")
    assert(not sample._msufGFFrameAuraPreviewHosts and not sample._msufSceneEffectOwner,
        "bar dropdown built aura preview hosts")
    assert(not sample.MSUFPortraitHolder and not sample.nameText and not sample.raidTargetIcon,
        "bar dropdown built a full unit frame")
    assert(not choice._msuf2BarPreview[2], "single-lane field created a second renderer")
    assert(sample:GetHeight() == 8 and sample:GetWidth() == lane.host:GetWidth(),
        "bar dropdown did not fit the runtime bar to its lane")
    assert(sample.MSUFSpec.health.vertical == false and sample.MSUFSpec.prediction.absorbOffsetY == 0,
        "bar dropdown inherited unrelated player geometry")
    local scene, paints = lane.surface.scene, 0
    local refresh = scene.Refresh
    function scene:Refresh()
        paints = paints + 1
        return refresh(self)
    end
    MW.FireVisibilityScripts(lane.host)
    lane.host:Hide()
    lane.host:Show()
    assert(paints == 1 and scene:Frame() == sample, "reopen must paint once and reuse its bar")
end
print("menu_preview_close_smoke: ok " .. flavor)
