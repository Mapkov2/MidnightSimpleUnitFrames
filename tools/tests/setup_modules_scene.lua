assert(C_AddOns.IsAddOnLoaded("MidnightSimpleUnitFrames"))
assert(C_AddOns.IsAddOnLoaded("MSUF_Suite"))
assert(C_AddOns.LoadAddOn("MidnightSimpleUnitFrames_Options"))
local suite = MSUFSuite
assert(suite.Installer.Open(nil, false, "preMidnight"))
local f, v = MSUFSuiteInstallFrame, MSUF.MSUF2.setupPreview
assert(v:IsVisible() and v.inline and v.samples and v.samples.ui.hud.n > 0, "missing inline stage")
-- Inline and full-size views must show the same reason for a suppressed event.
local function CheckFilter(s)
    local filter = suite.Client.isForever and "flightTimer" or "lootToastFilter"
    local saved, ui = s.enabled[filter], s.ui
    assert(saved, "missing default sample " .. filter)
    local config = suite.CopyValue(saved)
    if suite.Client.isForever then config.hideDisplay = true
    else config.itemIDs, config.itemGoals, config.kindFilter = "823", "", 2 end
    s.enabled[filter] = config
    s:Show(s.index[filter])
    local text = suite.Text(suite.Client.isForever and "Hidden" or "No matching loot")
    assert(not ui.current and ui.detail:IsVisible() and ui.art.m > 0 and ui.art.n > 0, "missing filtered state")
    assert(ui.art.lines[1]:GetText() == text, "missing reason for hidden example")
    s.enabled[filter] = saved
    s:Close()
end

-- The main layout and module details must use the same staged settings as
-- the editors. A coloured rectangle or a label alone cannot pass this check.
local function CheckPanels(s)
    -- Actual drawn icons can extend far outside a perfectly valid owner.
    -- Compare in physical pixels so nested scales cannot mask clipping.
    local scale = v:GetEffectiveScale()
    local left, right = v:GetLeft() * scale - 1, v:GetRight() * scale + 1
    local top, bottom = v:GetTop() * scale + 1, v:GetBottom() * scale - 1
    for id, unit in pairs(v.root.units) do
        if unit:IsActive() then
            local symbols = unit:Frame()._msufSceneDispelSymbol
            assert(not symbols or not symbols:IsVisible(), "editor dispel test obscures " .. id)
            local seen = {}
            for _, icon in ipairs({unit:Frame():GetChildren()}) do
                local kind = rawget(icon, "_sceneAuraKind")
                if kind and icon:IsVisible() then
                    local k = icon:GetEffectiveScale()
                    local x, y = icon:GetLeft() * k, icon:GetBottom() * k
                    local x2, y2 = icon:GetRight() * k, icon:GetTop() * k
                    assert(x >= left and x2 <= right and y >= bottom and y2 <= top, s.layout.layout .. " clipped " .. id .. kind)
                    for _, r in ipairs(seen) do
                        assert(x2 <= r[1]+1 or x >= r[3]-1 or y2 <= r[2]+1 or y >= r[4]-1, "overlapping auras on " .. id)
                    end
                    seen[#seen+1] = {x, y, x2, y2}
                end
            end
        end
    end
    local panels = assert(v.moduleLayer.setupPanels, "missing fitted module panels")
    if s.layout.compass then
        local compass = assert(panels.compass and panels.compass.tape, "missing compass rail")
        assert(compass.frame:IsVisible() and compass.cardinals[0]:GetText() and #compass.marks > 8
            and not v.anchors.compass.name:IsShown(), "compass shows module name instead of bearings")
    end
    if s.enabled.battleRes and s.layout.battleRes then
        local frame = panels.battleRes.frame
        local host = frame.suiteBattleResPreview.host
        assert(host:IsVisible() and host:GetFrameStrata() == frame:GetFrameStrata()
            and host:GetFrameLevel() > frame:GetFrameLevel(), "counter behind the setup scene")
    end
    for i = 1, 5 do
        local c, prefix = s.enabled.dataTexts, "bar" .. i
        if c and c[prefix .. "Enabled"] and c[prefix .. "FullScreen"] then
            local sample = assert(panels["data" .. i].data.sample)
            local vertical = c[prefix .. "Vertical"]
            local length = vertical and sample:GetHeight() or sample:GetWidth()
            assert(math.abs(length - (vertical and s.layout.height or s.layout.width)) < 1.5, "old UI scale on " .. prefix)
        end
    end
    for _, key in ipairs({ "chat", "minimap", "w1", "w2", "w3", "w4", "w5" }) do
        local r, stage = s.layout[key], panels[key]
        if r and s.enabled[r.module] then
            local c = s.enabled[r.module]
            assert(stage and stage.frame:IsVisible() and not v.anchors[key].back:IsShown(), "placeholder " .. key)
            if key == "chat" then
                local p = stage.parts
                assert(p.messageLines[1]:IsVisible() and p.messageLines[2]:IsVisible() and #p.lines:GetText() > 12, "empty chat")
                assert(p.width == c.windowWidth and p.previewOwner.config == c, "wrong chat draft")
            elseif key == "minimap" then
                local map = stage.map
                assert(map.art.arrow:IsVisible() and map.art.width == c.size and map.art.height == r.height, "map geometry")
                assert(not map.art.map:IsMouseEnabled(), "map steals clicks")
                for _, item in ipairs(map.textItems) do
                    if item.button:IsVisible() then
                        assert(item.button:GetFrameLevel() > map.art.clip:GetFrameLevel(), "map covers " .. item.spec[1])
                    end
                end
            else
                local w = stage.win
                assert(w.menuConfig == c and w.meterType == c[key .. "Type"] - 1 and w.frame:IsVisible(), "wrong meter " .. key)
                assert(w.rows[1]:IsVisible() and w.frame:GetScale() == c[key .. "Scale"] / 100, "empty meter " .. key)
            end
        else
            assert(not stage or not stage.frame:IsVisible(), "stale " .. key)
        end
    end
end
CheckPanels(v.samples)

local function InspectModules(s)
    CheckPanels(s)
    local ui, native = s.ui, 0
    for i, id in ipairs(s.ids) do
        local original = s.enabled[id]
        if id == "enemyCastStack" then
            local tall = suite.CopyValue(original)
            tall.listSize, tall.rowHeight, tall.scale = 6, 30, 100
            s.enabled[id] = tall
        end
        s:Show(i)
        if ui.current then native = native + 1 end
        local stage = ui.current
        local screen = stage and stage.screen and (id == "lootRolls" or id == "lootWindow" or id == "glimmer"
            or id == "combatMovementCue" or id == "combatPetStatus" or id == "procAlerts")
        local host = stage and (id == "battleRes" or id == "actionTracker" or id == "enemyCastStack") and stage.frame:GetChildren()
        local scale = host and host:GetScale()
        for step = 0, 1 do
            if step == 1 then ui.pick:Click() end
            if id == "damageMeter" or id == "minimap" or id == "chat" then
                assert(ui.current and ui.current.frame:IsVisible(), "missing editor paint " .. id)
            end
            assert(ui.id == id and ui.step == step, "wrong sample state " .. id)
            assert(ui.detail:IsVisible() and ui.art.n > 0 or ui.current and ui.current.frame:IsVisible(),
                "missing preview " .. id .. " at step " .. step)
        end
        if screen or host then
            assert(ui.current == stage and ui.detail:IsVisible() and stage.frame:GetParent() == ui.stage,
                "second click did not focus " .. id)
            if host then assert(host:GetScale() > scale, "unchanged detail " .. id) end
            ui.pick:Click()
            assert(ui.current == stage and ui.step == 0, "lost sample after zoom " .. id)
            if screen then assert(stage.frame:GetParent() == ui.layer and not ui.detail:IsShown(), "lost screen placement " .. id) end
            if host then assert(host:GetScale() == scale, "lost original scale " .. id) end
        end
        s.enabled[id] = original
    end
    print("MSUF sample coverage", #s.ids, native)
end

-- Use the installer controls so opt-ins take the same path as an actual draft.
-- Reset before taking the preset screenshot, including the original row order.
local function CheckOptIns()
    local defaults = table.concat(v.samples.ids, ",")
    for _, row in ipairs(f.moduleRows) do
        if not v.samples.index[row.id] then
            row:Click()
            assert(v.samples.index[row.id], "opt-in missing from inline preview " .. row.id)
        end
    end
    f.layoutPreview.modules:Click()
    assert(not v.inline and #v.samples.ids == #f.moduleRows, "incomplete module list")
    InspectModules(v.samples)
    v:GetScript("OnKeyDown")(v, "ESCAPE")
    assert(v.inline and f.layoutPreview.browse and f.moduleReset:IsEnabled(), "lost module draft")
    f.moduleReset:Click()
    assert(not f.moduleReset:IsEnabled() and table.concat(v.samples.ids, ",") == defaults, "reset changed preset")
end

CheckFilter(v.samples)
f.layoutPreview.modules:Click()
assert(f.layoutPreview.browse and f.layoutPreview.modules:IsShown())
CheckOptIns()
f.layoutPreview.modules:Click()
assert(not v.inline and v.samples and v.samples.ui.bar:IsVisible(), "missing interactive toolbar")
local s = v.samples
local ui = s.ui
v.hideToolbar:Click()
assert(v.reveal:IsVisible() and not v.panel:IsShown() and v.moduleLayer:IsVisible(), "unobstructed view")
v.reveal:Click()
assert(not v.reveal:IsShown() and v.panel:IsVisible() and v.samples == s, "restore toolbar")
assert(ui.hud.clock and ui.hud.clock.ticker and ui.hud.count > 0, "inactive cast sample")
print("Offered", #f.moduleRows, "enabled", #s.ids)
ui.browse:Click()
assert(ui.picker:IsVisible())
ui.rows[1]:Click()
assert(ui.detail:IsVisible() or ui.current and ui.current.frame:IsVisible())
InspectModules(s)
CheckFilter(s)
local id = suite.Client.isForever and "flightTimer" or "skyriding"
s:Show(assert(s.index[id]))
assert(ui.current and ui.current.frame:IsVisible(), "missing native sample " .. id)
assert(not ui.detail:IsVisible() and ui.current.screen, "still in a card")
local last = assert(ui.current.clock)
assert(last.active and last.ticker,"missing sample clock")
if suite.Client.isForever then assert(not v.anchors.experience:IsShown(), "double flight and XP") end
local meter = assert(v.moduleLayer.setupPanels.w1)
-- A simulated long first viewing must not leave the meter frozen on resume.
ui.hud.clock.start = GetTime() - 40
local start = ui.hud.clock.start
local panels = suite.Presets.samples.Panels
panels.Advance(ui.hud.panels, 40)
local chat = ui.hud.panels.chat.parts
local line = chat.lines:GetText()
panels.Advance(ui.hud.panels, 42)
assert(chat.lines:GetText() ~= line, "newest chat message was dropped")
local total = meter.win.sampleFight.totalAmount
v.moduleButton:Click()
assert(not ui.current and not ui.detail:IsVisible() and not ui.picker:IsVisible())
assert(not ui.hud.clock.active and not ui.hud.clock.ticker, "ambient sample survived toggle")
assert(not last.active and not last.ticker, "clock survived toggle")
if suite.Client.isForever then assert(v.anchors.experience:IsShown(), "XP not restored") end
v.moduleButton:Click()
assert(ui.hud.clock.active and ui.hud.clock.ticker, "ambient samples failed to return")
assert(ui.hud.clock.start == start, "meter deadline detached from its clock")
panels.Advance(ui.hud.panels, 42 + meter.win.menuConfig.refreshRate + 1)
assert(meter.win.sampleFight.totalAmount ~= total, "meter stalled after toggle")
s:Show(s.index.damageMeter)
local detail = ui.current
local before = detail.win.sampleFight.totalAmount
panels.Advance(ui.hud.panels, 46, ui.hud.stages.damageMeter)
assert(detail.win.sampleFight.totalAmount ~= before, "detail meter never advances")
s:Close()
before = detail.win.sampleFight.totalAmount
panels.Advance(ui.hud.panels, 50, ui.hud.stages.damageMeter)
assert(detail.win.sampleFight.totalAmount == before, "closed detail meter still running")
ui.browse:Click()
assert(ui.picker:IsVisible())
ui.close:Click()
assert(not ui.picker:IsVisible())
s:Show(s.index[id])
local proof = CreateFrame("Frame", "MSUF_UI_CHECK_PASSED", UIParent)
proof:SetSize(1,1)
proof:SetPoint("BOTTOMLEFT")
