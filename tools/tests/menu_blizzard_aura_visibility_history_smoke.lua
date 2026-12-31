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
print("menu_blizzard_aura_visibility_history_smoke " .. flavor .. ": ok")
