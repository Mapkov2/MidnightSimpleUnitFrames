local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        local function Frame(parent)
            local frame = { parent = parent, shown = true }
            function frame:IsForbidden() return false end
            function frame:IsProtected() return false end
            function frame:GetParent() return self.parent end
            function frame:SetParent(value) self.parent = value end
            function frame:IsShown() return self.shown end
            function frame:Show() self.shown = true end
            function frame:Hide() self.shown = false end
            return frame
        end
        env.BuffFrame = Frame(env.UIParent)
        env.DebuffFrame = { AuraContainer = Frame(env.UIParent) }
    end })
local M, core, db = mw.M, mw.core, mw.env.MSUF_DB
assert(M.Open("home"))
mw:RunTimers()
local model = assert(core.MSUF_Auras3.MenuModel)
local buffFrame, debuffContainer = mw.env.BuffFrame, mw.env.DebuffFrame.AuraContainer

for _, spec in ipairs({
    { key = "hideBlizzardBuffFrame", write = model.WriteHideBlizzardBuffFrame },
    { key = "hideBlizzardDebuffFrame", write = model.WriteHideBlizzardDebuffFrame },
}) do
    local shared = db.auras3.shared
    shared.hideBlizzardBuffFrame, shared.hideBlizzardDebuffFrame, shared.hideBlizzardAuraFrames = false, false, nil
    M.SyncExternalHistoryState()
    M.RunWithHistory("Hide Blizzard aura frame", "test:hide-blizzard:" .. spec.key, function() spec.write(true) end)
    assert(shared[spec.key] == true, spec.key .. ": actual setter did not save")
    local function IsVisible()
        if spec.key == "hideBlizzardBuffFrame" then return buffFrame:GetParent() == mw.env.UIParent end
        return debuffContainer:IsShown()
    end
    assert(not IsVisible(), spec.key .. ": actual setter did not hide Blizzard's frame")
    assert(M.Undo(), spec.key .. ": no Undo step")
    assert(shared[spec.key] == false and IsVisible(), spec.key .. ": Undo did not restore Blizzard's frame")
    assert(M.Redo(), spec.key .. ": no Redo step")
    assert(shared[spec.key] == true and not IsVisible(), spec.key .. ": Redo did not hide Blizzard's frame")
end

-- The effect uses layoutShared, while the icons on the same lane use layout.
-- The shortcut, writes and history must all address the effect independently.
local overview = M.LayerOverview
local function Layers()
    local rows = {}
    for _, row in ipairs(overview.CollectLayerOverviewRows()) do rows[row.id] = row end
    return rows
end
local rows = Layers()
local total = 0
for id, row in pairs(rows) do
    local scope, lane = id:match("^auras3%.(%a+)%.(%a+)FrameEffectLayer$")
    if scope then
        total = total + 1
        local runtime = ({ boss = "boss1", arena = "arena1" })[scope] or scope
        assert(row.paths[1] == "auras3.perUnit." .. runtime .. ".layoutShared." .. lane .. "FrameEffectLayer")
    end
end
assert(total == (core.Client.IsClassic and 0 or core.Client.IsForever and 10 or 12), "wrong number of aura effect layers: " .. total)
if total > 0 then
    local id = "auras3.target.buffFrameEffectLayer"
    local function Effect() return model.ReadValue("target", "buffFrameEffectLayer", 0) end
    local lane = model.ReadLaneLayer("target", "buff")
    M.SyncExternalHistoryState()
    assert(overview.SetLayerValue(rows[id], 30))
    assert(Effect() == 30 and Layers()[id].layer == 30 and model.ReadLaneLayer("target", "buff") == lane)
    assert(M.Undo() and Effect() == 0 and Layers()[id].automatic)
    assert(M.Redo() and Effect() == 30)
    assert(overview.SetLayerValue(Layers()[id], "Auto") and Effect() == 0)
end
local name = rows["unit.player.nameTextLayer"]
for _, bad in ipairs({ -1, 0, 1.5, 31, "bad" }) do assert(not overview.SetLayerValue(name, bad), tostring(bad)) end
for _, rank in ipairs({ 1, 30 }) do
    assert(overview.SetLayerValue(name, rank) and Layers()[name.id].layer == rank)
end
local icon = "castbar.player.icon"
assert(overview.SetLayerValue(rows[icon], 30) and Layers()[icon].layer == 30)
assert(overview.SetLayerValue(Layers()[icon], "Auto"))
assert(Layers()[icon].automatic and Layers()[icon].layer == Layers()["castbar.player.root"].layer)

local function Focus(id, focus)
    M.HideLayerOverview()
    local popup = M.ShowLayerOverview(mw.win, focus or id)
    assert(popup._selected and popup._selected.id == id, "no layer shortcut for " .. id)
    for i = 1, popup._visibleCount do
        if popup._rows[i]._selected then return popup._rows[i] end
    end
    error("no row for " .. id)
end
do
    mw.env.MSUF_DB.player.nameTextLayer = 0
    local old = Focus(name.id)
    assert(not Layers()[name.id].automatic and old._valueEdit:GetText() == M.Tr("Base"),
        "legacy base placement was labelled Auto")
    World.FireScript(old._valueEdit, "OnEnterPressed")
    assert(mw.env.MSUF_DB.player.nameTextLayer == 0)
    World.FireScript(old._plus, "OnClick", "LeftButton")
    assert(mw.env.MSUF_DB.player.nameTextLayer == 1)
end
if total > 0 then
    local id = "auras3.target.buffFrameEffectLayer"
    local row = Focus(id, {settingKeys = {rows[id].paths[1]}})
    assert(row._valueEdit:GetText() == "Auto")
    World.FireScript(row._plus, "OnClick", "LeftButton")
    assert(Layers()[id].layer == 1 and not row._minus:IsEnabled())
    row._valueEdit:SetText("Auto")
    World.FireScript(row._valueEdit, "OnEnterPressed")
    assert(Layers()[id].automatic)
end
-- The layer button lists each lane effect once, and the editor rows follow what the window writes.
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local function Layer(part, pattern)
        for _, setting in ipairs(part.settings) do
            if setting.control and setting.control:match(pattern) then return setting end
        end
    end
    local function Open(ui)
        M.HideLayerOverview()
        assert(ui.layerButton:IsVisible())
        World.FireScript(ui.layerButton, "OnClick", "LeftButton")
        local popup = overview.popup
        if popup._depth < 2 and popup._more:IsShown() then World.FireScript(popup._more, "OnClick", "LeftButton") end
        return popup
    end
    for _, scope in ipairs({ "player", "target", "focus", "pet", "boss", "arena" }) do
        local ui = core.Client.SupportsUnit(scope) and Rows.Open(mw, scope)
        for key, lane in pairs(ui and { Buffs = "buff", Debuffs = "debuff" } or {}) do
            local part = ui.partByKey[key]
            local effect = Layer(part, "%.full%-frame%.layer$")
            if effect and not ui.mod.adapter.IsAvailable(effect, scope) then effect = nil end
            assert((effect ~= nil) == (total > 0), scope .. " " .. key .. ": wrong client for the effect layer")
            assert(ui:SelectPart(key, true))
            mw:RunTimers()
            local popup, found = Open(ui), {}
            assert(popup._selected and popup._selected.id == "auras3." .. scope .. "." .. lane .. "Layer", scope .. ": wrong layer selected")
            for i = 1, popup._visibleCount do
                local data = popup._rows[i]._data
                if data.label == M.Format("%s Full-Frame Effect", M.Tr(key)) and data.scope == popup._selected.scope then
                    found[#found + 1] = popup._rows[i]
                end
            end
            assert(#found == (effect and 1 or 0), scope .. " " .. key .. " lists its effect " .. #found .. " times")
            if scope == "target" then
                local function Access(setting) return M.EditorSpecs.RowAccess(setting, scope) end
                if effect then
                    assert(Access(effect).get() == 0 and found[1]._valueEdit:GetText() == "Auto")
                    found[1]._valueEdit:SetText("12")
                    World.FireScript(found[1]._valueEdit, "OnEnterPressed")
                    assert(model.ReadValue(scope, lane .. "FrameEffectLayer", 0) == 12)
                    assert(Access(effect).get() == 12, key .. ": the editor kept the old effect layer")
                    assert(ui:Reveal(scope, key, effect) and ui.inspectedSetting == effect)
                    assert(Open(ui)._selected.id == "auras3.target." .. lane .. "FrameEffectLayer", "the selected effect lost its own row")
                    assert(overview.SetLayerValue(Layers()["auras3.target." .. lane .. "FrameEffectLayer"], "Auto"))
                    assert(Access(effect).get() == 0)
                end
                local icons = Access(Layer(part, "%.layout%.layer$"))
                local old = icons.get()
                assert(old ~= 17 and overview.SetLayerValue(Layers()["auras3.target." .. lane .. "Layer"], 17))
                assert(icons.get() == 17, key .. ": the editor kept the old icon layer")
                assert(overview.SetLayerValue(Layers()["auras3.target." .. lane .. "Layer"], old) and icons.get() == old)
            end
        end
        if scope == "target" then
            local _, setting = Rows.Find(ui, "auras3.customContainers.perUnit.target.items.1.layer")
            local custom = M.EditorSpecs.RowAccess(assert(setting), scope)
            local old = custom.get()
            assert(old ~= 17 and overview.SetLayerValue(Layers()["auras3.target.custom.1.layer"], 17))
            assert(custom.get() == 17, "the editor kept the old custom container layer")
            assert(overview.SetLayerValue(Layers()["auras3.target.custom.1.layer"], old) and custom.get() == old)
        end
    end
    M.HideLayerOverview()
    assert(M.Open("home"))
    mw:RunTimers()
end

-- External ranks are absolute. Two-state placements keep their own On/Off values.
local rank, placement, writes = -1, 0, 0
local function Set(edit, value)
    writes = writes + 1
    if edit.toggle then placement = value else rank = value end
    return true
end
overview.RegisterProvider("layer-test", function(sink)
    sink:Layer({id = "test.rank", value = rank == -1 and 5 or rank, default = 5, automatic = rank == -1,
        area = "Nameplates", scope = "Nameplates", label = "Layer",
        edit = {kind = "external", module = "nameplates", set = Set, allowAuto = true}})
    sink:Layer({id = "test.toggle", value = placement, default = 0, area = "Nameplates", scope = "Nameplates",
        label = "Placement", edit = {kind = "external", module = "nameplates", set = Set, toggle = true, on = 10}})
end)
local row = Focus("test.rank")
World.FireScript(row._valueEdit, "OnEnterPressed")
assert(writes == 0)
World.FireScript(row._plus, "OnClick", "LeftButton")
assert(rank == 6 and writes == 1)
assert(overview.SetLayerValue(row._data, 1) and rank == 1)
assert(overview.SetLayerValue(row._data, "Auto") and rank == -1)
row = Focus("test.toggle")
assert(not row._valueEdit:IsShown() and not row._minus:IsShown() and not row._plus:IsShown())
assert(row.presence:IsVisible() and not row.presence:GetChecked())
World.FireScript(row.presence, "OnClick", "LeftButton")
assert(placement == 10 and row.presence:GetChecked())
World.FireScript(row.presence, "OnClick", "LeftButton")
assert(placement == 0 and not row.presence:GetChecked())
M.HideLayerOverview()

-- A drag writes only the final value of each frame. End-of-drag and hide
-- must settle the last input before the single Undo transaction closes.
do
    local slider = M.Widgets.Slider(mw.win, "Width", 10, 500, 1, 270)
    local calls = 0
    local function Read() return db.player.width end
    local function Write(v) calls = calls + 1; db.player.width = v end
    db.player.width = 150
    M.SyncExternalHistoryState()
    local ctx = { key = "home", refreshers = {} }
    local function Label(v) return "Width " .. v end
    M.BindSliderLiveLabel(ctx, slider, Read, Label)
    M.BindSlider(ctx, slider, Read, Write)
    local function Begin()
        slider._msuf2SliderActive = true
        slider:_msuf2BeginSliderHistory()
    end
    local function Change(value)
        slider._msuf2Refreshing = true
        slider:SetValue(value)
        slider._msuf2Refreshing = nil
        World.FireScript(slider, "OnValueChanged", value)
    end
    local function Frame()
        local driver = core.Scheduler.frame
        if driver:GetScript("OnUpdate") then World.FireScript(driver, "OnUpdate", 0.016) end
    end
    local oldCursor, oldDown = mw.env.GetCursorPosition, mw.env.IsMouseButtonDown
    mw.env.GetCursorPosition = nil
    mw.env.IsMouseButtonDown = function() return true end
    World.FireScript(slider, "OnMouseDown", "LeftButton")
    Change(151); Change(152); Change(153)
    World.FireScript(slider, "OnUpdate", 0.016)
    assert(calls == 1 and Read() == 153, "drag wrote intermediate values")
    Change(155); Change(153)
    World.FireScript(slider, "OnUpdate", 0.016)
    assert(calls == 1, "drag back to the model wrote a stale value")
    Change(156)
    World.FireScript(slider, "OnMouseUp", "LeftButton")
    mw.env.GetCursorPosition, mw.env.IsMouseButtonDown = oldCursor, oldDown
    assert(calls == 2 and Read() == 156, "release lost the last value")
    Frame()
    mw:RunTimers()
    assert(calls == 2 and M.Undo() and Read() == 150, "drag must undo in one step")
    assert(M.Redo() and Read() == 156, "redo lost the final value")
    Begin()
    Change(157); Change(158)
    World.FireScript(slider, "OnHide")
    assert(calls == 3 and Read() == 158, "hide lost the last value")
    Frame()
    mw:RunTimers()
    Change(159)
    assert(calls == 4 and Read() == 159, "non-drag input should stay synchronous")
    Begin()
    Change(160)
    for _, refresh in ipairs(ctx.refreshers) do refresh() end
    assert(slider._msuf2Title:GetText() == Label(160), "refresh overwrote the current drag label")
    assert(slider:GetValue() == 160, "refresh snapped the thumb back before the queued write")
    db.player.width = 161
    Frame()
    assert(calls == 4 and Read() == 161, "queued value overwrote a newer model")
    assert(slider:GetValue() == 161 and tonumber(slider.editBox:GetText()) == 161, "rejected drag left a stale thumb or input")
    World.FireScript(slider, "OnMouseUp", "LeftButton")
    mw:RunTimers()
    Begin()
    Change(162)
    M.RebaseHistoryForProfileChange()
    Frame()
    assert(calls == 4 and Read() == 161, "drag crossed a profile change")
    World.FireScript(slider, "OnMouseUp", "LeftButton")
    mw:RunTimers()
    -- A native Suite slider may send its last value after MouseUp.
    local native = mw.env.CreateFrame("Slider", nil, mw.win)
    native:SetMinMaxValues(10, 500)
    M.BindSlider({ key = "home", refreshers = {} }, native, Read, Write)
    M.SyncExternalHistoryState()
    World.FireScript(native, "OnMouseDown", "LeftButton")
    World.FireScript(native, "OnValueChanged", 165)
    World.FireScript(native, "OnValueChanged", 166)
    Frame()
    assert(calls == 5 and Read() == 166, "native drag did not coalesce")
    World.FireScript(native, "OnMouseUp", "LeftButton")
    World.FireScript(native, "OnValueChanged", 167)
    mw:RunTimers()
    assert(calls == 6 and Read() == 167 and M.Undo() and Read() == 161, "late native tick split Undo")
    Begin()
    Change(163)
    mw.world:EnterCombat()
    Frame()
    mw.world:LeaveCombat()
    assert(calls == 6 and Read() == 161, "drag wrote during combat entry")
    assert(M.Open("home"))
    mw:RunTimers()
    World.FireScript(native, "OnMouseDown", "LeftButton")
    World.FireScript(native, "OnValueChanged", 168)
    M.HideSlashMenuAndMinibar(mw.win)
    Frame()
    assert(calls == 7 and Read() == 168, "window close lost or replayed the last sample")
end
print("menu_blizzard_aura_visibility_history_smoke " .. flavor .. ": ok")
