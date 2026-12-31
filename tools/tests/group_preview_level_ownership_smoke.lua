-- An embedded preview's level band belongs to its frame, including nested
-- layout sinks, default previews, and a caught inner compile failure.
local root, flavor, mode = assert(arg[1]), arg[2] or "Mainline", arg[3] or "nested"
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local h = Harness.New(root, flavor, { beforeBoot = function(world)
    local env = world.env
    env.MAX_BOSS_FRAMES = 5
    if flavor == "Mainline" then env.TotemFrame = env.CreateFrame("Frame", nil, env.UIParent) end
end })
local GF, Layers = h.GF, h.core.UF.Layers
GF.EnsureDB()
h.core.ExportPublic("MSUF2_GFPagePreviewActive", true)
local function New(level, unit)
    local parent = h.env.CreateFrame("Frame", nil, h.env.UIParent)
    parent:SetSize(400, 250)
    local owner = GF.NewPreviewScene(parent)
    local group
    if unit then
        group = owner:Unit("target")
        group.level = level
        group:Show()
    else
        group = owner:Group("party", 1)
        group:Configure({ level = level })
    end
    owner:Activate()
    h:RunDeferred()
    return owner, group, assert(unit and group:Frame() or group:Frames()[1])
end
local outerRoot, outer, frame = New(500, mode == "unit-group")
local innerRoot, inner, innerFrame = New(900, mode == "group-unit")
local textHost = assert(frame.nameText:GetParent())
local expected = textHost:GetFrameLevel()
assert(expected >= 600, "outer level-band control was not applied")
local bar, entered = frame.hpBar, false
local point, compile = bar.SetPoint, GF.CompileSpec
bar.SetPoint = function(self, ...)
    if not entered then
        entered = true
        innerFrame._msufGFPreviewApplyKey = nil
        if mode == "error" then
            GF.CompileSpec = function(kind, target, ...)
                if target == innerFrame then error("inner scene compile failure") end
                return compile(kind, target, ...)
            end
            local ok, why = pcall(inner.Refresh, inner, { immediate = true })
            GF.CompileSpec = compile
            assert(not ok and tostring(why):find("inner scene compile failure", 1, true), "compile-failure control did not run")
        elseif mode == "default" then
            assert(GF.ShowPreview("party", 1, { immediate = true }))
        else
            assert(inner:Refresh({ immediate = true }))
        end
    end
    return point(self, ...)
end
frame._msufGFPreviewApplyKey = nil
bar._msufHealthPowerInset = nil
assert(outer:Refresh({ immediate = true }))
bar.SetPoint = point
assert(entered, "real Health.Layout did not reach the nested geometry sink")
assert(textHost:GetFrameLevel() == expected, "nested apply replaced the outer frame's level band")
if mode == "default" then
    local default = assert(GF._previewFrames.party[1])
    assert(default.nameText:GetParent():GetFrameLevel() == expected - 500,
        "default preview inherited an embedded scene's level band")
    GF.HidePreview("party")
end
assert(Layers.ElementLevel(0, 0, 0) == 100, "scene paint changed the live/Suite element-level contract")
assert(inner:Refresh({ immediate = true }) and outer:Refresh({ immediate = true }))
assert(textHost:GetFrameLevel() == expected, "interleaved refresh lost the outer level band")
-- Clearing the optional level restores the ordinary base on the next spec
-- apply, including a frame already cached at a raised level.
if mode == "unit-group" then outer.level = nil else outer:SetLevel(nil) end
assert(outer:Refresh({ immediate = true }))
assert(textHost:GetFrameLevel() == expected - 500, "clearing the scene level retained its old element band")
outerRoot:Release()
innerRoot:Release()
-- A standalone HUD can start above or below the unit frames. Manual ranks share
-- their band and Auto returns to exactly the original level and strata.
local layers, parent = h.core.UF.Layers, h.env.UIParent
for _, strata in ipairs({ "DIALOG", "BACKGROUND", "MEDIUM" }) do
    local host = h.env.CreateFrame("Frame", nil, parent)
    host:SetFrameStrata(strata)
    host:SetFrameLevel(39)
    assert(not layers.ApplyHUDLayer(host, nil))
    for rank = 1, 30 do
        assert(layers.ApplyHUDLayer(host, rank, 2))
        assert(host:GetFrameStrata() == "MEDIUM" and host:GetFrameLevel() == layers.ElementLevel(rank, 0, 2))
        assert(not layers.ApplyHUDLayer(host, rank, 2), "unchanged HUD rank did work")
    end
    assert(layers.ApplyHUDLayer(host, -1))
    assert(host:GetFrameStrata() == strata and host:GetFrameLevel() == 39, "Auto lost the original HUD order")
    assert(not layers.ApplyHUDLayer(host, 0))
end
if mode == "nested" then
    local overview, map = h.core.MSUF2.LayerOverview, {}
    local function Collect()
        for _, row in ipairs(overview.CollectLayerOverviewRows()) do map[row.settingKey] = row end
    end
    Collect()
    local keys = { "gameplay.combatTimerLayer", "gameplay.combatStateLayer", "gameplay.combatCrosshairLayer",
        "gf_party.targetsLayer", "gf_party.petsLayer", "gf_party.healerManaLayer", "gf_raid.petsLayer" }
    if h.core.Client.SupportsUnit("focus") then keys[#keys + 1] = "general.castbarFocusKickLayer" end
    if h.core.Client.SupportsUnit("arena") then keys[#keys + 1] = "arena.stealthLayer" end
    if h.core.Castbars.GCD.GCDBar_IsSupported() then keys[#keys + 1] = "general.castbarGCDLayer" end
    if h.core.SwingTimer and h.core.SwingTimer.IsAvailable() then keys[#keys + 1] = "swingTimers.main.layer" end
    keys[#keys + 1] = "bars.resourceExtraLayer"
    if h.core.TimerBars.IsAvailable("breath") then keys[#keys + 1] = "general.castbarTimers.breath.layer" end
    for _, key in ipairs(keys) do
        local row = assert(map[key], "missing HUD layer " .. key)
        assert(row.automatic, key .. " should preserve Auto")
        assert(overview.SetLayerValue(row, 30), key)
    end
    Collect()
    for _, key in ipairs(keys) do
        assert(map[key].layer == 30 and not map[key].automatic, key)
        assert(overview.SetLayerValue(map[key], "Auto"), key)
    end
    Collect()
    for _, key in ipairs(keys) do assert(map[key].automatic, key) end
    if flavor == "Mainline" then
        local rootFrame = h.core.UF.GetPetBattleFrameHider()
        assert(rootFrame:GetFrameStrata() == "MEDIUM", "unit and HUD layers use different strata")
        local conf = GF.GetConf(GF.GetLiveGroupKind() or "party")
        conf.enabled, conf.showSolo, conf.healerManaEnabled, conf.healerManaLayer = true, true, true, 27
        GF.RefreshAdditionalGroups(nil, true)
        local holder = assert(h.core.PublicGlobals.MSUF_GroupAdditional_HealerMana)
        assert(holder:GetFrameLevel() == layers.ElementLevel(27, 0), "empty healer group lost its pre-combat layer")
        local row, totems = assert(map["gameplay.playerTotemsLayer"]), h.env.TotemFrame
        local db = h.env.MSUF_DB.gameplay
        local apply = h.core.MSUF_Gameplay_PlayerTotems_Apply
        db.enablePlayerTotems, db.playerTotemsAnchor = false, "none"
        apply(db)
        totems:SetFrameStrata("LOW")
        totems:SetFrameLevel(49)
        assert(overview.SetLayerValue(row, 30))
        assert(totems:GetFrameLevel() == 49, "disabled totems acquired a layer")
        db.enablePlayerTotems = true
        apply(db)
        assert(totems:GetFrameLevel() == layers.ElementLevel(30, 0), "managed totems ignored their layer")
        assert(totems:GetFrameStrata() == "MEDIUM")
        assert(overview.SetLayerValue(row, "Auto"))
        assert(totems:GetFrameLevel() == 49 and totems:GetFrameStrata() == "LOW", "totem Auto failed")
        assert(overview.SetLayerValue(row, 1))
        h.widgets:SetCombat(true)
        db.enablePlayerTotems = false
        apply(db)
        assert(totems:GetFrameLevel() == layers.ElementLevel(1, 0), "totem restore ran in combat")
        h:LeaveCombat()
        assert(totems:GetFrameLevel() == 49 and totems:GetFrameStrata() == "LOW", "totem release lost the original layer")
    end
end
assert(#h.violations == 0, "level ownership test wrote protected geometry")
print("PASS group preview level ownership " .. flavor .. " " .. mode)
