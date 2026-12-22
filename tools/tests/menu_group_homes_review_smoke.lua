-- menu_group_homes_review_smoke.lua <root> <client>
-- The Group Frames homes (Party) keep what the parts list did and show what they edit:
--  1 a value set apart from the shared default shows the orange mark, its All frames button and the list dot;
--  2 Borders and highlights opens on Target Highlight (its Reset is not the Whole group's spacing);
--  3 the tiles of a lane that is off wait for its switch;
--  4 a cancelled background color puts its mode row back;
--  5 a search on a status icon's setting scrolls to that row inside the tiles;
--  6 a search on another kind's "by me" filter keeps the picked kind's own "Only cast by me" switch;
--  7 another status icon in focus drops the last one's off note and measures the tiles again;
--  8 the Cooldown heading carries the swipe switch;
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
-- A color can show a reset link after the saved style is enabled. Keep the switch above both changing rows.
do
    local master, player, npc
    for index, row in ipairs(Homes.Settings(ui, assert(ui.homes.byKey.Name))) do
        local id = row.setting.control
        if id == "menu2.opt.fonts.global.scope.override.enabled" then master = index end
        if id == "menu2.opt.fonts.global.colors.player.name" then player = index end
        if id == "menu2.opt.fonts.global.colors.npc.name" then npc = index end
    end
    assert(master and player and npc and master < player and master < npc, "the text style switch moves when a name color gains a reset link")
end
-- Shown up the parent chain (the world's IsVisible can miss a hidden parent).
local function Visible(frame)
    while frame do
        if not frame:IsShown() then return false end
        frame = frame:GetParent()
    end
    return true
end

-- A row's own state (UnitEditorOverrides.StyleActions): its orange mark (or its tile group's dot) and, while it can act, its
-- All frames button (or the group's).
local function OwnShown(setting, button)
    local row = ui.currentRows.widgets[setting.key]
    if row then return row.styleOwn == true and Visible(row.styleCustomMark) and (not button or Visible(row.styleDefault)) end
    for _, holder in pairs(ui.currentRows.widgets) do
        for _, entry in ipairs(type(holder) == "table" and holder.entries or {}) do
            if entry.setting == setting then
                return entry.frame.styleOwn == true and Visible(holder.ownDot) and (not button or Visible(holder.ownBack))
            end
        end
    end
    return false
end
-- Whether the list row of a home shows the orange dot, with every home in view (the list shows the rows it has room for).
local function ListDot(home)
    local w, h = ui.listScroll:GetSize()
    ui.listScroll:SetSize(w, 2400)
    ui:Paint()
    mw:RunTimers()
    local dotted = false
    for _, row in ipairs(ui.listRows) do
        if row:IsShown() and row.homeShown == home then dotted = row.ownDot ~= nil and row.ownDot:IsShown() end
    end
    ui.listScroll:SetSize(w, h)
    ui:Paint()
    mw:RunTimers()
    return dotted
end
-- 1 A Party value kept apart from a shared default (an override) shows the way back, and its home's list row the dot.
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
    local kept = db.gf_party[id]
    db.general.frameDefaults = db.general.frameDefaults or {}
    db.general.frameDefaults[id] = true
    -- Kept apart by its value (the own rule; the old frameDefaultOverrides flag is no longer read), announced as writers do.
    db.gf_party[id] = false
    M.ApplyService.NoteWrite()
    assert(ui:Reveal(ui.scope, part.key, setting))
    mw:RunTimers()
    assert(OwnShown(setting, true), "party: " .. part.key .. " (" .. setting.savedKey .. " kept apart from All frames) shows no All frames button")
    assert(ListDot(ui.homes.byKey[ui.homeKey]), "party: the list row of " .. part.key .. " shows no orange dot")
    db.general.frameDefaults[id], db.gf_party[id] = nil, kept
    M.ApplyService.NoteWrite()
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

-- 8 The Party picture calls the section Cooldown. Its switch still controls the swipe alone.
do
    for _, key in ipairs({ "Buffs", "Debuffs" }) do
        Homes.Open(ui, key)
        mw:RunTimers()
        local label
        for _, entry in ipairs(ui.entries) do
            if entry.section and entry.switch and (entry.switch.savedKey or ""):find("showCooldownSwipe$") then
                assert(not label and entry.focusPart.key == key, "party " .. key .. ": duplicate or misplaced swipe switch")
                label = entry.label
            end
        end
        assert(label == "Cooldown", "party " .. key .. ": the swipe's section switch is labelled " .. tostring(label))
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
        -- Each indicator keeps a size of its own against a saved All frames size (two group frames alone would make Party's the
        -- value most frames use). The sizes are placed in the preview (no row); the indicators' switches are Party's own, so the
        -- tile group and the list row keep the orange dot (the own rule, FrameDefaultsOwn) whatever the switches make of them:
        -- only the off note could move the tiles then.
        local shared, kept = {}, {}
        for _, p in ipairs(M.EditorShell.Module("framedefaults").adapter.Parts("all frames")) do
            for _, s in ipairs(p.settings) do
                if s.frameDefault then
                    shared[s.id] = s
                    if s.alias then shared[s.alias] = s end
                end
            end
        end
        for _, p in ipairs({ assist, role }) do
            local s = assert(Setting(p, function(s)
                local key = s.kind == "slider" and (s.savedKey or ""):match("^gf_party%.(.+)$")
                return key and shared[key] and shared[key].kind == "slider"
            end), "party: " .. p.key .. " has no shared size")
            local key = s.savedKey:match("^gf_party%.(.+)$")
            local id, value = shared[key].id, M.FrameDefaultsOwn.Value(shared[key])
            db.general.frameDefaults = db.general.frameDefaults or {}
            kept[#kept + 1] = { key, db.gf_party[key], id, db.general.frameDefaults[id] }
            db.general.frameDefaults[id], db.gf_party[key] = value, value + 1
        end
        M.ApplyService.NoteWrite()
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
        local grid = assert(TileHolder("tiles:Status icons/icons:"))
        local top = assert(grid._msuf2AtY)
        assert(Note():find("Assist", 1, true), "party: Assist off in focus says no off note (" .. Note() .. ")")
        assert(Visible(grid.ownDot) and ListDot(ui.homes.byKey["Status icons"]), "party: Assist off shows no orange dot")
        Homes.Focus(ui, role)
        mw:RunTimers()
        local text = Note()
        assert(not text:find("Assist", 1, true), "party: Role Icon in focus still says " .. text)
        assert(Visible(grid.ownDot), "party: Role Icon in focus shows no orange dot on the tiles")
        local holder = TileHolder("tiles:Status icons/icons:")
        assert(holder == grid and holder._msuf2AtY == top, "party: the off note shifted the status tiles")
        local bottom = (holder._msuf2AtY or 0) + holder:GetHeight()
        assert(ui.inspectorChild:GetHeight() + 1 >= bottom,
            ("party: the column is %d tall, its tiles end at %d"):format(ui.inspectorChild:GetHeight(), bottom))
        gadapter.SetPresence(assist, "party", wasAssist)
        gadapter.SetPresence(role, "party", wasRole)
        for _, k in ipairs(kept) do db.gf_party[k[1]], db.general.frameDefaults[k[3]] = k[2], k[4] end
        M.ApplyService.NoteWrite()
        mw:RunTimers()
        checked = checked + 1
    end
    -- 25 The check on a group indicator's tile reads the editor again (the home's count, the rows that wait for it), as the
    -- indicator's list switch does: every group row's write ends in the group editor's AfterWrite.
    if role and role.presence then
        Homes.Open(ui, "Status icons")
        mw:RunTimers()
        local holder, tile = assert(TileHolder("tiles:Status icons/icons:"), "party: no indicator tiles"), nil
        for _, entry in ipairs(holder.entries) do
            if entry.body and holder.partOf[entry.status] == role then tile = entry end
        end
        local check, was = assert(tile, "party: no Role icon tile").widget, gadapter.Presence(role, "party")
        assert(check:IsMouseEnabled(), "party: the Role icon tile's check has mouse disabled")
        assert(not check._msuf2UseProxyMouse and not check._msuf2LabelHit,
            "party: the Role icon tile's check still delegates mouse to hidden proxy")
        assert(check:GetFrameLevel() > tile.body:GetFrameLevel(),
            "party: the Role icon tile's check is not above its tile button")
        local refresh, refreshed = ui.RefreshSelection, 0
        ui.RefreshSelection = function(...) refreshed = refreshed + 1 return refresh(...) end
        check:Click("LeftButton")
        mw:RunTimers()
        ui.RefreshSelection = refresh
        assert(gadapter.Presence(role, "party") ~= was, "party: the Role icon tile's check did not write")
        assert(refreshed > 0, "party: the Role icon tile's check left the editor unread")
        gadapter.SetPresence(role, "party", was)
        ui:RefreshSelection()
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
-- A reveal selects the requested color behind its section dots.
local function DotsOf(editor, match, where)
    for _, part in ipairs(editor.parts) do
        local s = Setting(part, match)
        if s and editor:Reveal(editor.scope, part.key, s) then
            mw:RunTimers()
            local dots = assert(editor.colorDots[s], where .. ": no dots")
            assert(Visible(dots) and dots:IsEnabled() and dots.dots.offered[s], where .. ": inaccessible picker")
            assert(not (editor.unitEditorWidgets[s.key] and Visible(editor.unitEditorWidgets[s.key])), where .. ": stray color row")
            return dots, s
        end
    end
    error(where .. ": no color row")
end
-- Cancel on a color the group inherits keeps its fields absent and leaves no Undo step.
local function CancelKeepsAbsent(dots, conf, keys, where)
    M.ClearHistory()
    local count = M.GetHistoryState().undoCount
    local picker = OpenPicker(dots)
    local row = assert(dots.dots.ui.inspectedSetting)
    assert(picker.owner and picker.owner._msuf2ColorLabel == row.label, where .. ": wrong initial color")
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
    local dots = DotsOf(ui, function(s) return s.label == "Health bar color" end, "party health color")
    CancelKeepsAbsent(dots, conf, { "gfUnifiedR", "gfUnifiedG", "gfUnifiedB" }, "party health color")
end

-- 16 A color confirmed in the picker repaints its mode's tile at once, with no other refresh.
do
    local conf = db.gf_party
    local dots = DotsOf(ui, function(s) return s.label == "Health bar color" end, "party health color")
    local holder = TileHolder("tiles:Health bar//Color:")
    local tile
    for _, e in ipairs(assert(holder, "party: no health color mode tiles").entries) do
        for _, button in ipairs(e.widget and e.widget.buttons or {}) do
            if type(button._msuf2Value) == "string" and button._msuf2Value:lower() == conf.gfBarMode then tile = button end
        end
    end
    local picker = OpenPicker(dots)
    assert(picker.owner and picker.owner._msuf2ColorLabel == "Health bar color")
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
    local dots = DotsOf(ui, Low, "party gradient low")
    CancelKeepsAbsent(dots, conf, { "healthGradientLowR", "healthGradientLowG", "healthGradientLowB" }, "party gradient low")
    local low, seen = tile.sample.low, nil
    local paint = low.SetGradient
    low.SetGradient = function(self, orientation, a, z) seen = a return paint(self, orientation, a, z) end
    local picker = OpenPicker(dots)
    assert(#picker.owners == 3 and picker.owner._msuf2ColorLabel == "Low", "gradient dots missed the Low stop")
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
    local dots = DotsOf(ui, function(s) return s.label == "Health bar color" end, "party dark color")
    local picker = OpenPicker(dots)
    local r, g, b = picker.owner:GetRGB()
    picker:Finish(true)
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
    local dots = DotsOf(priority, outlineColor, "priority outline color")
    CancelKeepsAbsent(dots, conf, { "barOutlineColor" }, "priority outline color")
    -- Opacity has a separate row. The picker must not offer a fourth channel.
    local picker = OpenPicker(dots)
    assert(not picker.owner._msuf2ColorHasOpacity and not picker.owner._msuf2GetColorOpacity, "Priority offers an unwritable opacity")
    picker:Finish(true)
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
    local button = assert(priority.homeDotButtons[1], "priority: no outline dots")
    assert(button.dots.part.key == "Frame Outline" and Visible(button))
    local picker = OpenPicker(button)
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
        local function CancelAt(part, focus)
            assert(editor.inspectedKey == focus, scope .. ": wrong focus before Colors")
            local button
            for _, b in ipairs(editor.homeDotButtons) do if b.dots.part.key == part then button = b end end
            assert(button and Visible(button) and button:IsEnabled(), scope .. ": missing dots for " .. part)
            local picker = OpenPicker(button)
            picker:Finish(true)
            mw:RunTimers()
            assert(editor.inspectedKey == focus, scope .. ": Colors moved the focus from " .. focus .. " to " .. tostring(editor.inspectedKey))
            checked = checked + 1
        end
        CancelAt("Whole group", "Target Highlight")
        assert(Homes.Open(editor, "Whole group"))
        mw:RunTimers()
        CancelAt("Member frame", "Whole group")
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
    local dots = DotsOf(editor, function(s) return (s.control or ""):find("group%.frame%.color%.health%.gradient%.low$") ~= nil end, "low stop")
    local picker = OpenPicker(dots)
    assert(#picker.owners == 3 and picker.owner._msuf2ColorLabel == "Low", "wrong gradient stop")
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

-- 23 Inherited By health still repaints its sample: following, the tile of the All frames mode is lit (no tile of its own).
do
    db.gf_party.gfBarMode = nil
    db.general.barMode = "gradient"
    mw.core.UF.Config.RefreshSettingsCache()
    mw.core.GF.InvalidateConfCache()
    local party = Rows.Open(mw, "party")
    party:RefreshSelection()
    mw:RunTimers()
    assert(not ModeTile(party, "global"), "party: the inherited mode is a tile")
    local tile = assert(ModeTile(party, "gradient"), "party: no By health sample")
    assert(tile._msuf2Active, "party: the inherited By health is not lit")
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
    local dots = DotsOf(party, function(s) return s.label == "Health bar color" end, "party health color")
    local count = Gradients(tile, function()
        local picker = OpenPicker(dots)
        assert(picker.owner and picker.owner._msuf2ColorLabel == "Health bar color")
        for i = 1, 10 do picker:Apply(i / 10, .5, .5) end
        picker:Finish(false)
    end)
    assert(count == 0, "party: ten One color drags repainted the By health sample " .. count .. " times")
    checked = checked + 1
end

-- Both outline shortcuts sit to the left of the dots, outside the heading switch's hit area.
do
    local party = Rows.Open(mw, "party")
    assert(Homes.Open(party, "Borders and highlights"))
    mw:RunTimers()
    local wanted = { ["Focus highlight"] = true, ["Border around the group"] = true }
    for _, entry in ipairs(party.entries) do
        if wanted[entry.label] then
            local head = assert(party.currentRows.disclosures[entry.heading])
            local dots, switch = assert(entry.dots), assert(head.presence)
            local gear = assert(dots._msuf2OutlineGear)
            assert(Visible(gear) and Visible(switch), entry.label .. ": hidden gear or switch")
            local _, anchor, _, offset = gear:GetPoint(1)
            assert(anchor == dots and offset < 0)
            local left = party.inspectWidth - dots:GetWidth() + offset - gear:GetWidth()
            local right = head:GetWidth() + select(4, switch:GetPoint(1))
            assert(left > right, ("%s: gear overlaps switch by %d px"):format(entry.label, right - left))
            wanted[entry.label] = nil
        end
    end
    assert(not next(wanted), "missing outline headings")
    checked = checked + 1
end

-- A saved Party color has one picker and a separate link for reset, copy and promotion.
local function CheckOverride(label, domain, name)
    local party = Rows.Open(mw, "party")
    local dots, setting = DotsOf(party, function(s) return s.label == label end, label)
    local function Color() return mw.core.GF.GetCompiledSpec("party")[domain] end
    local before = Color()
    local r, g, b = before.r, before.g, before.b
    local picker = OpenPicker(dots)
    assert(picker.owner._msuf2ColorLabel == name, label .. ": wrong picker")
    picker:Apply(.21, .43, .65)
    picker:Finish(false)
    mw:RunTimers()
    local color = Color()
    assert(color.r == .21 and color.g == .43 and color.b == .65, label .. ": wrong compiled color")
    local row = assert(party.currentRows.widgets["own:" .. setting.key], label .. ": missing All frames row")
    assert(Visible(row.styleDefault) and not row.ownWidget:IsShown(), label .. ": hidden link or duplicate picker")
    World.FireScript(row.styleDefault, "OnClick", "RightButton")
    mw:RunTimers()
    assert(Visible(row.styleCopy) and Visible(row.styleApplyAll), label .. ": missing override actions")
    World.FireScript(row.styleDefault, "OnClick", "LeftButton")
    mw:RunTimers()
    color = Color()
    assert(color.r == r and color.g == g and color.b == b and not Visible(row), label .. ": reset failed")
    checked = checked + 1
end
CheckOverride("Frame Outline Color", "border", "Outline color")
CheckOverride("Maximum Health Loss Color", "tempMaxHealth", "Loss color")

-- A Level Text pick, including Cancel, belongs to exactly one raid. A look pins only the group's font color (pinned): the pick
-- stays with the group there too, and never reaches the color of all frames.
local function CheckLevel(scope, other, pinned)
    local conf, sibling = db["gf_" .. scope], db["gf_" .. other]
    for _, group in ipairs({ conf, sibling }) do
        group.enabled, group.levelTextDifficultyColor = true, false
        group.fontOverride, group.useGlobalFontColor = not pinned, false
        group.fontStyle = pinned and { useGlobalFontColor = true } or nil
        group.fontG, group.fontB = .35, .46
    end
    db.general.useCustomFontColor, db.general.fontColorCustomR = true, .9
    conf.fontR, sibling.fontR = .73, .28
    mw.core.GF.InvalidateConfCache()
    mw.core.GF.InvalidateCompiledSpecs()
    local editor = Rows.Open(mw, scope, "Level Text")
    local part = assert(editor.partByKey["Level Text"])
    if not gadapter.Presence(part, scope) then assert(gadapter.SetPresence(part, scope, true)) end
    editor:RefreshSelection()
    mw:RunTimers()
    local picker = OpenPicker(assert(editor.homeStatusDots))
    assert(picker.owner._msuf2ColorLabel == "Group font color" and picker.owner:GetRGB() == .73, scope .. ": wrong Level Text color")
    local function Red(kind) return mw.core.GF.GetCompiledSpec(kind).textColor.r end
    picker:Apply(.51, .62, .83)
    mw:RunTimers()
    assert(Red(scope) == .51 and Red(other) == .28 and sibling.fontR == .28, scope .. ": crossed raid scopes")
    assert(db.general.fontColorCustomR == .9 and conf.fontOverride == not pinned,
        scope .. ": the pick reached all frames or the whole text style")
    sibling.fontR = .19
    mw.core.GF.InvalidateConfCache()
    mw.core.GF.InvalidateCompiledSpecs(other)
    picker:Finish(true)
    mw:RunTimers()
    assert(Red(scope) == .73 and Red(other) == .19 and sibling.fontR == .19, scope .. ": Cancel restored the wrong raid")
    assert(not pinned or conf.fontStyle.useGlobalFontColor and conf.fontStyle.fontR == nil, scope .. ": Cancel kept an own mark")
    checked = checked + 1
end
for _, pinned in ipairs({ false, true }) do
    if mw.world.flavor == "Mainline" then CheckLevel("mythicraid", "raid", pinned) end
    CheckLevel("raid", "mythicraid", pinned)
end

-- The Fonts page and the color lists read and write the same pinned color; a group that follows All frames gets the shared one.
do
    local conf = db.gf_party
    conf.fontOverride, conf.fontStyle, conf.useGlobalFontColor = false, { useGlobalFontColor = true }, false
    conf.fontR, conf.fontG, conf.fontB = .27, .38, .49
    local function Page() return M.ResolveContextColorReferences("font.default.current", { scope = "gf_party" })[1] end
    local function Swatch() return M.GlobalPage.FontTextColorValuesFor("gf_party", "hp")[1].swatchColor()[1] end
    local target = Page()
    assert(target.label == "Group font color" and target.getRGB() == .27 and Swatch() == .27, "party: the pinned font color is not shown")
    local saved = target.captureState()
    target.setRGB(.61, .62, .63)
    assert(conf.fontR == .61 and Swatch() == .61 and db.general.fontColorCustomR == .9 and conf.fontOverride == false,
        "party: the Fonts page pick reached all frames or the whole text style")
    target.restoreState(saved)
    assert(conf.fontR == .27 and conf.fontStyle.fontR == nil and conf.fontStyle.useGlobalFontColor,
        "party: Cancel did not restore the pinned color")
    conf.fontOverride, conf.fontStyle = true, { useGlobalFontColor = false }
    assert(Page().label == "Default font color" and Swatch() ~= .27, "party: a color that follows All frames counts as own")
    conf.fontOverride, conf.fontStyle, conf.useGlobalFontColor = false, nil, true
    mw:RunTimers()
    checked = checked + 1
end

-- Returning to All frames releases the local fixed color in the same history step as the mode.
do
    local conf, general = db.gf_party, db.general
    general.barMode, general.unifiedBarR, general.unifiedBarG, general.unifiedBarB = "unified", .31, .42, .53
    conf.gfBarMode, conf.gfUnifiedR, conf.gfUnifiedG, conf.gfUnifiedB = "unified", .76, .64, .29
    conf.gfDarkR, conf.gfDarkG, conf.gfDarkB = .72, .56, .34
    mw.core.UF.Config.RefreshSettingsCache()
    mw.core.GF.InvalidateConfCache()
    local party = Rows.Open(mw, "party", "Health")
    party:RefreshSelection()
    mw:RunTimers()
    local function CheckHealth(r, g, b)
        local health = mw.core.GF.GetCompiledSpec("party").health
        assert(health.mode == "unified" and health.r == r and health.g == g and health.b == b,
            ("party: expected %.2f %.2f %.2f, compiled %s %.2f %.2f %.2f"):format(r, g, b, health.mode, health.r, health.g, health.b))
    end
    CheckHealth(.76, .64, .29)
    M.ClearHistory()
    -- The mode tiles' group carries the way back: its All frames button (EditorTiles OwnTiles).
    local group = assert(ModeTile(party, "unified"))
    while group and not group.ownBack do group = group:GetParent() end
    local back = assert(group and group.ownBack, "party: the own mode shows no All frames button")
    assert(Visible(back))
    back:Click("LeftButton")
    mw:RunTimers()
    assert(not Visible(back) and db.gf_party.gfBarMode == nil)
    CheckHealth(.31, .42, .53)
    assert(M.GetHistoryState().undoCount == 1 and M.Undo(), "party: inheritance was not one step")
    mw:RunTimers()
    assert(db.gf_party.gfBarMode == "unified")
    CheckHealth(.76, .64, .29)
    assert(M.Redo())
    mw:RunTimers()
    CheckHealth(.31, .42, .53)
    -- Inheritance follows subsequent shared changes, including a change to the other fixed mode.
    general = db.general
    general.barMode, general.darkBarR, general.darkBarG, general.darkBarB = "dark", .11, .13, .15
    mw.core.UF.Config.RefreshSettingsCache()
    mw.core.GF.InvalidateCompiledSpecs()
    local health = mw.core.GF.GetCompiledSpec("party").health
    assert(health.mode == "dark" and health.r == .11 and health.g == .13 and health.b == .15, "party: inherited mode kept local Dark")
    assert(db.gf_party.gfUnifiedR == .76 and db.gf_party.gfDarkR == .72, "party: inheritance lost the local swatches")
    checked = checked + 1
end

print(("PASS group homes review %s: %d checks"):format(client, checked))
