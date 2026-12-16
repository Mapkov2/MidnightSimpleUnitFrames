-- menu_group_homes_review_smoke.lua <root> <client>
-- The Group Frames homes (Party) keep what the parts list did and show what they edit:
--  1 a value set apart from the shared default offers "Use All frames";
--  2 Borders and highlights opens on Target Highlight (its Reset is not the Whole group's spacing);
--  3 the tiles of a lane that is off wait for its switch;
--  4 a cancelled background color puts its mode row back;
--  5 a search on a status icon's setting scrolls to that row inside the tiles;
--  6 a search on another kind's "by me" filter keeps the picked kind's own "Only cast by me" switch;
--  7 another status icon in focus drops the last one's off note and measures the tiles again;
--  8 the Cooldown section switch says what it switches (the swipe);
--  10 the health color tiles paint the group's own colors.
-- (9, the first visit of Member targets, is menu_editor_ops_budget_smoke's partCold.)
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M = mw.M
assert(M.Open("home"))
mw:RunTimers()
local Homes = assert(M.UnitEditorHomes)
local gadapter = M.EditorShell.Module("groupframes").adapter
if not gadapter.Homes("party") then
    print("SKIP group homes review " .. client .. ": Party lists no homes")
    return
end
local db = mw.env.MSUF_DB
db.gf_party.enabled = true
mw.core.GF.InvalidateConfCache()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local ui = Rows.Open(mw, "party")
local function Tall(height)
    ui.inspectorPanel:SetSize(380, height)
    ui:Paint()
    mw:RunTimers()
end
Tall(2400)
local function Refresh()
    ui.refreshEditorControls = true
    ui:Paint()
    mw:RunTimers()
end
local function Setting(part, match)
    for _, s in ipairs(part.settings) do if match(s) then return s end end
end
local function TileHolder(prefix)
    for _, entry in ipairs(ui.entries) do
        local key = entry.custom and entry.custom.key
        if key and key:find(prefix, 1, true) == 1 then return ui.currentRows.widgets[key], entry end
    end
end
local checked = 0
-- Shown up the parent chain (the world's IsVisible can miss a hidden parent).
local function Visible(frame)
    while frame do
        if not frame:IsShown() then return false end
        frame = frame:GetParent()
    end
    return true
end

-- 1 "Use All frames": a Party value kept apart from a shared default (an override) offers the way back.
do
    local ids = {}
    for _, part in ipairs(M.EditorShell.Module("framedefaults").adapter.Parts("all frames")) do
        for _, s in ipairs(part.settings) do
            local id = (s.savedKey or ""):match("^general%.frameDefaults%.(.+)$")
            if id then ids[id] = s end
        end
    end
    local part, setting
    for _, p in ipairs(ui.parts) do
        for _, s in ipairs(p.settings) do
            local id = (s.savedKey or ""):match("^gf_party%.([%w]+)$")
            if not setting and id and ids[id] and ids[id].kind == s.kind and s.kind == "toggle" then part, setting = p, s end
        end
    end
    assert(setting, "no Party switch with a shared default")
    local id = setting.savedKey:match("^gf_party%.(.+)$")
    db.general.frameDefaults = db.general.frameDefaults or {}
    db.general.frameDefaultOverrides = db.general.frameDefaultOverrides or {}
    db.general.frameDefaults[id] = true
    db.general.frameDefaultOverrides[setting.savedKey] = true
    assert(ui:SelectPart(part.key))
    mw:RunTimers()
    Refresh()
    local found = false
    for _, button in ipairs(ui.homeActionButtons or {}) do
        if button.action and button.action.label == "Use All frames" and button:IsShown() then found = true end
    end
    assert(found, "party: " .. part.key .. " (" .. setting.savedKey .. " kept apart from All frames) offers no Use All frames")
    db.general.frameDefaults[id], db.general.frameDefaultOverrides[setting.savedKey] = nil, nil
    checked = checked + 1
end

-- 2 Borders and highlights opens on Target Highlight.
do
    assert(Homes.Open(ui, "Borders and highlights"))
    mw:RunTimers()
    assert(ui.inspectedKey == "Target Highlight", "party: Borders and highlights opens on " .. tostring(ui.inspectedKey))
    checked = checked + 1
end

-- 6 All buffs picked, a search on "Big Defensive by Me" (the first visit of Buffs: its tiles are built with the reveal under way): the
-- switch shown is All buffs' own, and it works.
local buffs = ui.partByKey.Buffs
do
    local conf = db.gf_party.auras.buff
    conf.filterToken = "ALL"
    local big = Setting(buffs, function(s) return (s.control or ""):find("%.filters%.native%.bigdefensiveplayer$") end)
    if big then
        assert(ui:Reveal("party", "Buffs", big))
        mw:RunTimers()
        local holder = assert(TileHolder("tiles:Buffs/Buffs/Show only:"), "party: no buff filter tiles after the search")
        local function Widget(token)
            for key, widget in pairs(holder.widgets) do
                if key:find("%.filters%.native%." .. token .. "\031") then return widget end
            end
        end
        local own = assert(Widget("player"), "party: All buffs has no Only cast by me")
        assert(Visible(own) and own:IsEnabled(), "party: a search on Big Defensive by Me hides or greys All buffs' Only cast by me")
        assert(not Visible(Widget("bigdefensiveplayer")), "party: the searched kind's switch stands for All buffs'")
        World.FireScript(own, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(conf.filterToken == "Player", "party: All buffs' Only cast by me wrote " .. tostring(conf.filterToken))
        conf.filterToken = "MSUF_GROUP_HIGHLIGHTS_V1"
        Refresh()
        checked = checked + 1
    end
end

-- 3 Buffs off: the Show only tiles wait for its switch.
do
    local was = gadapter.Presence(buffs, "party")
    assert(gadapter.SetPresence(buffs, "party", false))
    -- As after the player's click on the switch: the editor reads its parts again.
    ui:RefreshSelection()
    mw:RunTimers()
    Homes.Open(ui, "Buffs")
    mw:RunTimers()
    Refresh()
    local holder = TileHolder("tiles:Buffs/Buffs/Show only:")
    assert(holder and holder:IsShown(), "party: the buff filter tiles are not drawn")
    local cover = holder._msuf2OffCover
    assert(cover and cover:IsShown(), "party: the buff filter tiles of turned-off Buffs take clicks")
    gadapter.SetPresence(buffs, "party", was)
    mw:RunTimers()
    Refresh()
    checked = checked + 1
end

-- 8 The Cooldown switch in the Buffs and Debuffs sections names the swipe it switches.
do
    for _, key in ipairs({ "Buffs", "Debuffs" }) do
        Homes.Open(ui, key)
        mw:RunTimers()
        local label
        for _, entry in ipairs(ui.entries) do
            if entry.section and entry.switch and (entry.switch.savedKey or ""):find("showCooldownSwipe$") then label = entry.label end
        end
        assert(label == "Cooldown swipe", "party " .. key .. ": the swipe's section switch is labelled " .. tostring(label))
    end
    checked = checked + 1
end

-- 5 and 7: the status icons.
local status = ui.homes.byKey["Status icons"]
if status and status.style and M.EditorTiles then
    local role, assist = ui.partByKey["Role Icon"], ui.partByKey["Assist"]
    local dps = role and Setting(role, function(s) return s.label == "DPS" end)
    -- 5 A search on DPS in a short inspector shows the DPS row, not the top of the tiles.
    if dps then
        Tall(350)
        Homes.Open(ui, "Whole group")
        mw:RunTimers()
        assert(ui:Reveal("party", role.key, dps))
        mw:RunTimers()
        local holder = TileHolder("tiles:Status icons/icons:")
        local widget = holder and holder.widgets[dps.key]
        assert(widget and widget:IsShown(), "party: the DPS row is not shown after its search")
        local y = ui.inspectorChild:GetTop() - widget:GetTop()
        local offset, height = ui.inspectorPanel:GetVerticalScroll(), ui.inspectorPanel:GetHeight()
        assert(y >= offset - 1 and y + widget:GetHeight() <= offset + height + 1,
            ("party: the DPS search shows %d-%d, the row is at %d"):format(offset, offset + height, y))
        Tall(2400)
        checked = checked + 1
    end
    -- 7 Assist off in focus, then Role Icon: no "Assist is off", and the column is as tall as the tiles it holds.
    if assist and role and assist.presence and role.presence then
        local wasAssist, wasRole = gadapter.Presence(assist, "party"), gadapter.Presence(role, "party")
        gadapter.SetPresence(assist, "party", false)
        gadapter.SetPresence(role, "party", true)
        ui:RefreshSelection()
        mw:RunTimers()
        Homes.Open(ui, "Status icons")
        mw:RunTimers()
        -- At the top, where the action strip and its note are (5 left the column scrolled down).
        ui.inspectorPanel:SetVerticalScroll(0)
        ui:Paint()
        mw:RunTimers()
        Homes.Focus(ui, assist)
        mw:RunTimers()
        local function Note()
            local note = ui.actionsNote
            return note and Visible(note) and note:GetText() or ""
        end
        assert(Note():find("Assist", 1, true), "party: Assist off in focus says no off note (" .. Note() .. ")")
        Homes.Focus(ui, role)
        mw:RunTimers()
        local text = Note()
        assert(not text:find("Assist", 1, true), "party: Role Icon in focus still says " .. text)
        local holder = TileHolder("tiles:Status icons/icons:")
        local bottom = (holder._msuf2AtY or 0) + holder:GetHeight()
        assert(ui.inspectorChild:GetHeight() + 1 >= bottom,
            ("party: the column is %d tall, its tiles end at %d"):format(ui.inspectorChild:GetHeight(), bottom))
        gadapter.SetPresence(assist, "party", wasAssist)
        gadapter.SetPresence(role, "party", wasRole)
        mw:RunTimers()
        checked = checked + 1
    end
end

-- 10 Custom Color: the group's own magenta in its tile, not the shared color.
do
    local conf = db.gf_party
    conf.gfBarMode, conf.healthCustomR, conf.healthCustomG, conf.healthCustomB = "custom", 1, 0, 1
    mw.core.GF.InvalidateConfCache()
    Homes.Open(ui, "Health bar")
    mw:RunTimers()
    Refresh()
    local tile
    for _, entry in ipairs(ui.entries) do
        local key = entry.custom and entry.custom.key
        local holder = key and ui.currentRows.widgets[key]
        if holder and holder.style == "color" then
            for _, e in ipairs(holder.entries) do
                for _, button in ipairs(e.widget and e.widget.buttons or {}) do
                    if type(button._msuf2Value) == "string" and button._msuf2Value:lower() == "custom" then tile = button end
                end
            end
        end
    end
    if tile then
        local r, g, b = tile.sample.fill:GetVertexColor()
        assert(math.abs(r - 1) < 0.01 and math.abs(g) < 0.01 and math.abs(b - 1) < 0.01,
            ("party: the Custom Color tile paints %.2f %.2f %.2f, not the group's 1 0 1"):format(r, g, b))
        checked = checked + 1
    end
end

-- 15 One color with no Party color of its own: its tile paints the shared color the group frames use, not a default blue.
do
    local conf, general = db.gf_party, db.general
    conf.gfBarMode, conf.gfUnifiedR, conf.gfUnifiedG, conf.gfUnifiedB = "unified", nil, nil, nil
    general.unifiedBarR, general.unifiedBarG, general.unifiedBarB = 0.84, 0.17, 0.33
    mw.core.UF.Config.RefreshSettingsCache()
    mw.core.GF.InvalidateConfCache()
    Homes.Open(ui, "Health bar")
    mw:RunTimers()
    -- The writes came from outside the editor: a refresh reads them.
    ui:RefreshSelection()
    mw:RunTimers()
    local tile
    for _, entry in ipairs(ui.entries) do
        local key = entry.custom and entry.custom.key
        local holder = key and ui.currentRows.widgets[key]
        if holder and holder.style == "color" then
            for _, e in ipairs(holder.entries) do
                for _, button in ipairs(e.widget and e.widget.buttons or {}) do
                    if type(button._msuf2Value) == "string" and button._msuf2Value:lower() == "unified" then tile = button end
                end
            end
        end
    end
    local r, g, b = assert(tile, "party: no One color tile").sample.fill:GetVertexColor()
    assert(math.abs(r - 0.84) < 0.01 and math.abs(g - 0.17) < 0.01 and math.abs(b - 0.33) < 0.01,
        ("party: the One color tile paints %.2f %.2f %.2f, not the shared 0.84 0.17 0.33"):format(r, g, b))
    checked = checked + 1
end

-- The real picker, its transaction and Cancel: MenuWorld's ColorSelect gets the native texture slots (as in the palette cases).
do
    local create = mw.env.CreateFrame
    mw.env.CreateFrame = function(kind, ...)
        local frame = create(kind, ...)
        if kind == "ColorSelect" then
            local function Thumb(self, path)
                local region = self:CreateTexture()
                region:SetTexture(path)
                return region
            end
            function frame:SetColorWheelTexture(texture) self.wheelTexture = texture end
            function frame:SetColorValueTexture(texture) self.valueTexture = texture end
            function frame:SetColorWheelThumbTexture(path) self.wheelThumb = Thumb(self, path) end
            function frame:SetColorValueThumbTexture(path) self.valueThumb = Thumb(self, path) end
            function frame:GetColorWheelThumbTexture() return self.wheelThumb end
            function frame:GetColorValueThumbTexture() return self.valueThumb end
            function frame:SetColorRGB(r, g, b) self.r, self.g, self.b = r, g, b end
        end
        return frame
    end
end
local function OpenPicker(button)
    local open, panel = M.Widgets.OpenColorContextPicker
    M.Widgets.OpenColorContextPicker = function(...)
        panel = open(...)
        return panel
    end
    World.FireScript(button, "OnClick", "LeftButton")
    M.Widgets.OpenColorContextPicker = open
    return assert(panel, "the color picker did not open")
end
-- A color row of the open editor, revealed: its swatch.
local function SwatchOf(editor, match, where)
    for _, part in ipairs(editor.parts) do
        local s = Setting(part, match)
        if s and editor:Reveal(editor.scope, part.key, s) then
            mw:RunTimers()
            return assert(editor.unitEditorWidgets[s.key], where .. ": no swatch"), s
        end
    end
    error(where .. ": no color row")
end
-- Cancel on a color the group inherits keeps its fields absent and leaves no Undo step.
local function CancelKeepsAbsent(swatch, conf, keys, where)
    M.ClearHistory()
    local count = M.GetHistoryState().undoCount
    local picker = OpenPicker(swatch)
    picker:SetOwner(assert(picker.owners[1], where .. ": the picker has no color"))
    picker:Apply(.12, .34, .56)
    picker:Finish(true)
    for _, key in ipairs(keys) do assert(conf[key] == nil, where .. ": Cancel wrote " .. key .. " = " .. tostring(conf[key])) end
    assert(M.GetHistoryState().undoCount == count, where .. ": Cancel left an Undo step")
    checked = checked + 1
end

-- 11 Party's inherited health color (One color): Cancel writes no RGB of its own.
do
    local conf = db.gf_party
    conf.gfBarMode, conf.gfUnifiedR, conf.gfUnifiedG, conf.gfUnifiedB = "unified", nil, nil, nil
    mw.core.GF.InvalidateConfCache()
    Refresh()
    local swatch = SwatchOf(ui, function(s) return s.label == "Health bar color" end, "party health color")
    CancelKeepsAbsent(swatch, conf, { "gfUnifiedR", "gfUnifiedG", "gfUnifiedB" }, "party health color")
end

-- 16 A color confirmed in the picker repaints its mode's tile at once, with no other refresh.
do
    local conf = db.gf_party
    local swatch = SwatchOf(ui, function(s) return s.label == "Health bar color" end, "party health color")
    local holder = swatch
    while holder and holder.style ~= "color" do holder = holder:GetParent() end
    local tile
    for _, e in ipairs(assert(holder, "party: the health color swatch is in no tile group").entries) do
        for _, button in ipairs(e.widget and e.widget.buttons or {}) do
            if type(button._msuf2Value) == "string" and button._msuf2Value:lower() == conf.gfBarMode then tile = button end
        end
    end
    local picker = OpenPicker(swatch)
    picker:SetOwner(assert(picker.owners[1], "party health color: the picker has no color"))
    picker:Apply(1, 0, 1)
    picker:Finish(false)
    local r, g, b = assert(tile, "party: no tile for " .. tostring(conf.gfBarMode)).sample.fill:GetVertexColor()
    assert(math.abs(r - 1) < 0.01 and math.abs(g) < 0.01 and math.abs(b - 1) < 0.01,
        ("party: after a magenta pick the tile still paints %.2f %.2f %.2f"):format(r, g, b))
    checked = checked + 1
end

-- 17 An inherited gradient stop (Party, Gradient and gloss): Cancel keeps it inherited, with no Undo step.
-- 20 A confirmed stop repaints the By health tile at once.
do
    local conf, general = db.gf_party, db.general
    general.enableGradient, conf.gfBarMode = true, "gradient"
    for _, stop in ipairs({ "Low", "Mid", "High" }) do
        conf["healthGradient" .. stop .. "R"], conf["healthGradient" .. stop .. "G"], conf["healthGradient" .. stop .. "B"] = nil, nil, nil
    end
    mw.core.UF.Config.RefreshSettingsCache()
    mw.core.GF.InvalidateConfCache()
    Homes.Open(ui, "Health bar")
    mw:RunTimers()
    ui:RefreshSelection()
    mw:RunTimers()
    local tile
    for _, entry in ipairs(ui.entries) do
        local key = entry.custom and entry.custom.key
        local holder = key and ui.currentRows.widgets[key]
        if holder and holder.style == "color" then
            for _, e in ipairs(holder.entries) do
                for _, button in ipairs(e.widget and e.widget.buttons or {}) do
                    if type(button._msuf2Value) == "string" and button._msuf2Value:lower() == "gradient" then tile = button end
                end
            end
        end
    end
    assert(tile, "party: no By health tile")
    local function Low(s) return (s.control or ""):find("group%.frame%.color%.health%.gradient%.low$") ~= nil end
    local swatch = SwatchOf(ui, Low, "party gradient low")
    CancelKeepsAbsent(swatch, conf, { "healthGradientLowR", "healthGradientLowG", "healthGradientLowB" }, "party gradient low")
    local low, seen = tile.sample.low, nil
    local paint = low.SetGradient
    low.SetGradient = function(self, orientation, a, z) seen = a return paint(self, orientation, a, z) end
    local picker = OpenPicker(swatch)
    picker:SetOwner(assert(picker.owners[1], "party gradient low: the picker has no color"))
    picker:Apply(0, 0, 1)
    picker:Finish(false)
    low.SetGradient = paint
    assert(seen, "party: a confirmed Low stop did not repaint the By health tile")
    local r, g, b
    if seen.GetRGB then r, g, b = seen:GetRGB() else r, g, b = seen.r, seen.g, seen.b end
    assert(math.abs(r) < 0.01 and math.abs(g) < 0.01 and math.abs(b - 1) < 0.01,
        ("party: after a blue Low stop the By health tile still starts at %.2f %.2f %.2f"):format(r, g, b))
    checked = checked + 1
end

-- 18 Dark with no Party color of its own: the picker opens on the shared dark color the tile and the frames show.
do
    local conf, general = db.gf_party, db.general
    conf.gfBarMode, conf.gfDarkR, conf.gfDarkG, conf.gfDarkB = "dark", nil, nil, nil
    general.darkBarR, general.darkBarG, general.darkBarB = 0.31, 0.42, 0.53
    mw.core.UF.Config.RefreshSettingsCache()
    mw.core.GF.InvalidateConfCache()
    ui:RefreshSelection()
    mw:RunTimers()
    local swatch = SwatchOf(ui, function(s) return s.label == "Health bar color" end, "party dark color")
    local r, g, b = swatch._msuf2CommandAction.get()
    assert(math.abs(r - 0.31) < 0.01 and math.abs(g - 0.42) < 0.01 and math.abs(b - 0.53) < 0.01,
        ("party: the Dark color picker reads %.2f %.2f %.2f, not the shared 0.31 0.42 0.53"):format(r, g, b))
    checked = checked + 1
end

-- Priority frames (12-14, 19).
local priority = Rows.Open(mw, "priority")
priority.inspectorPanel:SetSize(380, 2400)
priority:Paint()
mw:RunTimers()
local outlineColor = function(s) return (s.control or ""):find("appearance%.baroutlinecolor$") ~= nil end
-- 12 The inherited Priority outline color: Cancel keeps it inherited.
do
    local conf = mw.core.GF.GetPriorityConf()
    conf.barOutlineColor = nil
    local swatch = SwatchOf(priority, outlineColor, "priority outline color")
    CancelKeepsAbsent(swatch, conf, { "barOutlineColor" }, "priority outline color")
    -- 13 Its swatch is a color, not an opacity: the Opacity row next to it sets that (a fourth channel had no writer).
    assert(select(4, swatch._msuf2CommandAction.get()) == nil, "priority outline color: the swatch reads an opacity it cannot write")
    checked = checked + 1
end
-- 14 Borders and highlights on Priority (no Target Highlight there) focuses its outline, not the Whole group's spacing.
do
    assert(Homes.Open(priority, "Borders and highlights"))
    mw:RunTimers()
    assert(priority.inspectedKey == "Frame Outline", "priority: Borders and highlights focuses " .. tostring(priority.inspectedKey)
        .. ", not Frame Outline (a Reset of Whole group is the spacing's)")
    checked = checked + 1
end
-- 19 Its Colors button, opened and cancelled, keeps that focus: Reset stays the outline's.
do
    local button
    for _, b in ipairs(priority.homeActionButtons or {}) do
        if b.action and b.action.palette then button = b end
    end
    local picker = OpenPicker(assert(button, "priority: Borders and highlights has no Colors button"))
    picker:Finish(true)
    mw:RunTimers()
    assert(priority.inspectedKey == "Frame Outline", "priority: Colors moved the focus to " .. tostring(priority.inspectedKey))
    checked = checked + 1
end

-- 21 Party, Raid and Mythic raid: Borders and highlights (focus Target Highlight), Colors, Cancel keeps that focus and its Reset.
for _, scope in ipairs({ "party", "raid", "mythicraid" }) do
    if db["gf_" .. scope] then
        db["gf_" .. scope].enabled = true
        mw.core.GF.InvalidateConfCache()
        local editor = Rows.Open(mw, scope)
        editor.inspectorPanel:SetSize(380, 2400)
        assert(Homes.Open(editor, "Borders and highlights"))
        mw:RunTimers()
        local focus, button = editor.inspectedKey, nil
        for _, b in ipairs(editor.homeActionButtons or {}) do if b.action and b.action.palette then button = b end end
        if button then
            local picker = OpenPicker(button)
            picker:Finish(true)
            mw:RunTimers()
            assert(editor.inspectedKey == focus, scope .. ": Colors moved the focus from " .. tostring(focus) .. " to " .. tostring(editor.inspectedKey))
            checked = checked + 1
        end
    end
end

-- The mode tile of value in the open editor's color tile group.
local function ModeTile(editor, value)
    for _, entry in ipairs(editor.entries) do
        local key = entry.custom and entry.custom.key
        local holder = key and editor.currentRows.widgets[key]
        if holder and holder.style == "color" then
            for _, e in ipairs(holder.entries) do
                for _, b in ipairs(e.widget and e.widget.buttons or {}) do
                    if type(b._msuf2Value) == "string" and b._msuf2Value:lower() == value then return b end
                end
            end
        end
    end
end
-- How often a tile's sample repaints its gradient while act runs, and the color it shows at the end.
local function Gradients(tile, act)
    local low, count, last = tile.sample.low, 0, nil
    local paint = low.SetGradient
    low.SetGradient = function(self, o, a, z) count, last = count + 1, a return paint(self, o, a, z) end
    act()
    low.SetGradient = paint
    return count, last
end
local function PickLow(editor, r, g, b)
    local swatch = SwatchOf(editor, function(s) return (s.control or ""):find("group%.frame%.color%.health%.gradient%.low$") ~= nil end, "low stop")
    local picker = OpenPicker(swatch)
    picker:SetOwner(assert(picker.owners[1], "low stop: the picker has no color"))
    picker:Apply(r, g, b)
    picker:Finish(false)
end
local function RGB(color) if color.GetRGB then return color:GetRGB() end return color.r, color.g, color.b end

-- 22 Party Health bar, Raid Health bar, back to Party: a Low stop repaints Party's tile, not the hidden Raid one.
do
    db.gf_party.gfBarMode, db.gf_raid.gfBarMode = "gradient", "gradient"
    mw.core.GF.InvalidateConfCache()
    local party = Rows.Open(mw, "party")
    assert(Homes.Open(party, "Health bar"))
    mw:RunTimers()
    local raid = Rows.Open(mw, "raid")
    assert(Homes.Open(raid, "Health bar"))
    mw:RunTimers()
    party = Rows.Open(mw, "party")
    assert(Homes.Open(party, "Health bar"))
    mw:RunTimers()
    party:RefreshSelection()
    mw:RunTimers()
    local tile = assert(ModeTile(party, "gradient"), "party: no By health tile")
    local count, first = Gradients(tile, function() PickLow(party, 0, 1, 1) end)
    assert(count > 0, "party: after Raid the By health tile no longer repaints")
    local r, g, b = RGB(first)
    assert(math.abs(r) < .01 and math.abs(g - 1) < .01 and math.abs(b - 1) < .01, "party: the tile repainted a stale color")
    checked = checked + 1
end

-- 23 Same as All frames on By health: Party's Low stop repaints that tile too.
do
    db.gf_party.gfBarMode = nil
    db.general.barMode = "gradient"
    mw.core.UF.Config.RefreshSettingsCache()
    mw.core.GF.InvalidateConfCache()
    local party = Rows.Open(mw, "party")
    party:RefreshSelection()
    mw:RunTimers()
    local tile = assert(ModeTile(party, "global"), "party: no Same as All frames tile")
    local count, first = Gradients(tile, function() PickLow(party, 1, 0, 1) end)
    assert(count > 0, "party: Same as All frames keeps the old gradient")
    local r, g, b = RGB(first)
    assert(math.abs(r - 1) < .01 and math.abs(g) < .01 and math.abs(b - 1) < .01, "party: Same as All frames repainted a stale color")
    checked = checked + 1
end

-- 24 A One color pick repaints its own sample, not the gradient ones.
do
    db.gf_party.gfBarMode = "unified"
    db.general.barMode = "dark"
    mw.core.UF.Config.RefreshSettingsCache()
    mw.core.GF.InvalidateConfCache()
    local party = Rows.Open(mw, "party")
    party:RefreshSelection()
    mw:RunTimers()
    local tile = assert(ModeTile(party, "gradient"), "party: no By health tile")
    local swatch = SwatchOf(party, function(s) return s.label == "Health bar color" end, "party health color")
    local count = Gradients(tile, function()
        local picker = OpenPicker(swatch)
        picker:SetOwner(assert(picker.owners[1], "party health color: the picker has no color"))
        for i = 1, 10 do picker:Apply(i / 10, .5, .5) end
        picker:Finish(false)
    end)
    assert(count == 0, "party: ten One color drags repainted the By health sample " .. count .. " times")
    checked = checked + 1
end

print(("PASS group homes review %s: %d checks"):format(client, checked))
