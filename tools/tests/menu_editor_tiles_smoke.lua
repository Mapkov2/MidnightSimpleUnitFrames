-- The picture tiles of the settings editor (MSUF_Menu2_EditorTiles.lua): health color tiles and Pick color, Icons/Bars and
-- other picks, Show only chips, status icon tiles and the group buff filter. For every style a client offers: every tile writes
-- the same saved values as its setting's own row setter (Specs.RowAccess), shows the saved state after a refresh, greys with
-- its reason while its gate is off, is undone in one step, holder.widgets covers every setting handed in, and nothing overlaps or
-- leaves the column at 290, 330, 370 and 402 wide.
--   lua menu_editor_tiles_smoke.lua <root> <client>
local root, client = assert(arg[1]), assert(arg[2])
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local mw = World.Open(root, client, { beforeCore = function(world) World.InstallNativeUnitInputs(world) end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true })
local M, core = mw.M, mw.core
local W, Specs, Tiles = M.Widgets, M.EditorSpecs, assert(M.EditorTiles, "EditorTiles is not loaded")
local Copy, Equal = core.ProfileFields.CopySnapshot, core.ProfileFields.Equal
local WIDTHS = { 290, 330, 370, 402 }
local checks = 0
local function DB() return mw.env.MSUF_DB end
local SetFrame, GroupSwitch
local function Snap() local copy = Copy(DB()) return assert(copy) end
-- The first saved paths two snapshots differ in, for a failure message.
local function Differ(a, b)
    local out = {}
    local function Walk(x, y, path)
        if #out >= 6 or Equal(x, y) then return end
        if type(x) == "table" and type(y) == "table" then
            local keys = {}
            for k in pairs(x) do keys[k] = true end
            for k in pairs(y) do keys[k] = true end
            for k in pairs(keys) do Walk(x[k], y[k], path .. "." .. tostring(k)) end
        else
            out[#out + 1] = ("%s: %s -> %s"):format(path, tostring(x), tostring(y))
        end
    end
    Walk(a, b, "")
    return table.concat(out, "; ")
end

local function Open(scope)
    if scope == "all frames" then
        local ui = assert(M.EditorPilot.Open("all frames"))
        if ui.body:GetWidth() < 1250 then
            ui.body:SetSize(1250, 540)
            ui.inspectorPanel:SetSize(380, 470)
            ui:Layout()
        end
        mw:RunTimers()
        return ui
    end
    local ui = Rows.Open(mw, scope)
    -- The test world leaves a group frame off, which greys every row with "Frame disabled".
    if GroupSwitch(ui) then SetFrame(ui, true) end
    return ui
end
-- The settings of the open editor that match, in part order (what the shell hands a section).
local function Collect(ui, match)
    local list, adapter = {}, ui.mod.adapter
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(part.settings) do
            if not setting.editorTwin and (not adapter.IsAvailable or adapter.IsAvailable(setting, ui.scope)) and match(setting, part) then
                list[#list + 1] = setting
            end
        end
    end
    return list
end
local held = {}
local function Build(ui, list, width, style)
    for _, old in ipairs(held) do old:Hide() end
    local holder = Tiles.BuildGroup(ui.inspectorChild, ui, list, width, style)
    holder:SetPoint("TOPLEFT", ui.inspectorChild, "TOPLEFT", 0, 0)
    holder:Show()
    held[#held + 1] = holder
    mw:RunTimers()
    holder:RefreshEditorRow()
    return holder
end

-- Geometry: the frames the group places and the tiles inside a choice stay inside the width and never overlap.
local function Rect(frame, parent)
    local point, relative, relativePoint, x, y = frame:GetPoint(1)
    assert(point == "TOPLEFT" and relative == parent and relativePoint == "TOPLEFT", "a tile frame is not placed in its group")
    return { x = x, y = -y, w = frame:GetWidth(), h = frame:GetHeight() }
end
local function Overlap(a, b)
    return a.x < b.x + b.w - 0.5 and b.x < a.x + a.w - 0.5 and a.y < b.y + b.h - 0.5 and b.y < a.y + a.h - 0.5
end
local function AssertFits(list, width, where)
    for i, a in ipairs(list) do
        assert(a.x >= -0.5 and a.x + a.w <= width + 0.5, ("%s: a frame leaves the width %d (x %.1f, w %.1f)"):format(where, width, a.x, a.w))
        for j = i + 1, #list do
            assert(not Overlap(a, list[j]), ("%s: frames overlap at y %.1f and %.1f"):format(where, a.y, list[j].y))
        end
    end
end
local function Geometry(holder, width, where)
    local placed = {}
    -- The All frames button of an own group stands on the section's heading line above it (EditorTiles OwnTiles), not in the group.
    for _, child in ipairs({ holder:GetChildren() }) do
        if child:IsShown() and child:GetNumPoints() > 0 and select(2, child:GetPoint(1)) == holder and child ~= holder.ownBack then
            placed[#placed + 1] = Rect(child, holder)
        end
    end
    AssertFits(placed, width, where)
    for _, widget in pairs(holder.widgets) do
        if widget.buttons and widget._msuf2TileFace then
            local inner = {}
            for _, tile in ipairs(widget.buttons) do inner[#inner + 1] = Rect(tile, widget) end
            AssertFits(inner, width, where .. " (tiles of one choice)")
        end
    end
    assert(holder:GetHeight() > 1, where .. ": the group has no height")
    checks = checks + 1
end
local function Covers(holder, list, where)
    for _, setting in ipairs(list) do assert(holder.widgets[setting.key], where .. ": no bound control for " .. setting.key) end
end

-- A tile writes what the setting's own row setter writes, in one undo step. act operates the tile; old writes through the row
-- setter (as one recorded step, so it is undone the same way).
local function Access(ui, setting) return assert(Specs.RowAccess(setting, Specs.ScopeOf(ui, setting)), "no row access " .. setting.key) end
local function Same(ui, holder, act, setting, where, ...)
    local args = { n = select("#", ...), ... }
    -- A first write runs the profile's lazy migrations (aura containers), which no undo takes back: settle them first.
    local first = Snap()
    act()
    mw:RunTimers()
    assert(not Equal(first, Snap()), where .. ": the tile wrote nothing")
    assert(M.Undo(), where .. ": the tile recorded no undo step")
    mw:RunTimers()
    holder:RefreshEditorRow()
    local before = Snap()
    act()
    mw:RunTimers()
    local after = Snap()
    assert(not Equal(before, after), where .. ": the tile wrote nothing")
    assert(M.Undo(), where .. ": the tile recorded no undo step")
    mw:RunTimers()
    local undone = Snap()
    assert(Equal(before, undone), where .. ": undo did not restore the tile's write: " .. Differ(before, undone))
    local access = Access(ui, setting)
    M.CaptureHistory("tiles smoke", "tiles-smoke", function() access.set(unpack(args, 1, args.n)) end)
    mw:RunTimers()
    local rowWrite = Snap()
    assert(Equal(after, rowWrite), where .. ": the tile and the row setter wrote different values: " .. Differ(after, rowWrite))
    holder:RefreshEditorRow()
    checks = checks + 1
end
local function Restore(holder)
    assert(M.Undo(), "no undo step to restore")
    mw:RunTimers()
    holder:RefreshEditorRow()
end
-- Greyed with its reason: the hover reason, the row's reason line (the group's one line for tiles) or the frame's cover.
local function HasReason(widget, frame, holder, tile)
    if W.DisabledReasonText(widget) or frame.coverOn then return true end
    local link = frame.needsLine
    return link and link.needs and (link:IsShown() or tile and holder and holder.note and holder.note:IsShown()) and true or false
end
-- Every tile greys as its old row does, and says why wherever the old row says why (a row under its block head names no
-- switch of its own: the head above it is the gate, menu_editor_reason_contract_smoke).
local scratch
local function Gated(ui, holder, where)
    local greyed = 0
    scratch = scratch or mw.env.CreateFrame("Frame", nil, ui.inspectorChild)
    for _, entry in ipairs(holder.entries) do
        if entry.setting and entry.frame:IsShown() then
            local oldWidget, oldFrame = ui.mod.adapter.BuildRow(scratch, entry.setting, ui, 290)
            oldFrame = oldFrame or oldWidget
            if oldFrame.RefreshEditorRow then oldFrame:RefreshEditorRow() end
            local name = where .. " " .. tostring(entry.setting.label)
            -- "Only cast by me" greys on its own while the picked kind has no by-me value, and says so on its line.
            local note = entry.widget._msuf2TileNote
            local own = note and note:GetText() ~= "" and entry.widget._msuf2AppliedEnabled == false
            assert(own or (entry.widget._msuf2AppliedEnabled == false) == (oldWidget._msuf2AppliedEnabled == false),
                name .. ": the tile and its old row grey differently")
            if oldWidget._msuf2AppliedEnabled == false then
                greyed = greyed + 1
                assert(HasReason(entry.widget, entry.frame, holder, entry.tile) or not HasReason(oldWidget, oldFrame),
                    name .. ": greyed without the reason its old row gives")
            end
            oldFrame:Hide()
        end
    end
    checks = checks + 1
    return greyed
end
-- Turns on the switch a section waits for (the aura lane, Show only), as one undo step the caller keeps.
local function TurnOn(ui, pattern)
    for _, part in ipairs(ui.parts) do
        for _, s in ipairs(part.settings) do
            if s.kind == "toggle" and tostring(s.control):find(pattern) then
                local access = Access(ui, s)
                if access.get() ~= true then M.CaptureHistory("tiles smoke", "tiles-smoke", function() access.set(true) end) end
                mw:RunTimers()
                return
            end
        end
    end
end
-- The frame gate: every bound control greys with the frame's reason, and comes back. A group's frame is its Enable switch.
function GroupSwitch(ui)
    for _, part in ipairs(ui.parts) do
        for _, s in ipairs(part.settings) do
            if tostring(s.control):match("group%.field%.enabled$") then return Specs.Access(s, Specs.ScopeOf(ui, s)) end
        end
    end
end
function SetFrame(ui, on)
    local switch = GroupSwitch(ui)
    if switch then
        if switch.get() ~= on then switch.set(on) end
    else
        DB()[ui.scope].enabled = on
    end
    ui.controlRevision = (ui.controlRevision or 0) + 1
    mw:RunTimers()
end
local function FrameGate(ui, holder, where)
    if ui.scope == "all frames" or ui.scope == "priority" or ui.scope == "gf_priority" then return end
    local unit = not GroupSwitch(ui) and DB()[ui.scope]
    local previous = unit and unit.enabled
    SetFrame(ui, false)
    holder:RefreshEditorRow()
    for _, entry in ipairs(holder.entries) do
        if entry.setting and entry.frame:IsShown() then
            assert(entry.widget._msuf2AppliedEnabled == false, where .. " frame off: not greyed " .. entry.setting.key)
        end
    end
    Gated(ui, holder, where .. " frame off")
    SetFrame(ui, true)
    if unit then unit.enabled = previous end
    holder:RefreshEditorRow()
    Gated(ui, holder, where .. " frame on")
    checks = checks + 1
end

-- A lane that is off greys its tiles with the reason the old rows gave; then it is turned on for the rest of the checks.
local function LaneGate(ui, list, style, lane, where)
    Gated(ui, Build(ui, list, 290, style), where .. " lane off")
    TurnOn(ui, "lane%." .. lane .. "%.layout%.visible$")
end

-- ---------------------------------------------------------------------------------------------------------------
local function Lower(value) return type(value) == "string" and value:lower() or value end
-- A cached tile follows the class painted in the editor, including a different preview member.
local function CheckClassSamples(ui, widget, grouped)
    local box = grouped and ui.groupBox or ui.unitBox
    local field = grouped and "_msufGFCellSample" or "_unitSample"
    local sample = box[field]
    local fill, high = widget.buttons[1].sample.fill, widget.buttons[6].sample.high
    local vertex, gradient = fill.SetVertexColor, high.SetGradient
    local r, g, b, preset
    function fill:SetVertexColor(red, green, blue) r, g, b = red, green, blue end
    function high:SetGradient(_, _, last) preset = last end
    for i, token in ipairs({ "MAGE", "PRIEST" }) do
        box[field] = { class = token }
        if i == 1 then
            widget:SetValue(widget:GetValue())
        else
            assert(box._msuf2PaintReady, "the preview has no class-change callback")
            box:_msuf2PaintReady()
        end
        local cr, cg, cb = core.UF.Config.ClassColor(token)
        assert(r == cr and g == cg and b == cb, ui.scope .. ": Class color sample ignores " .. token)
        local palette = core.UFBarTextCommon.HealthBarPalette("classred", token)
        assert(preset and preset.r == palette.gradientHighR and preset.g == palette.gradientHighG
            and preset.b == palette.gradientHighB, ui.scope .. ": Class to red sample ignores " .. token)
        r, preset = nil, nil
        if box._msuf2PaintReady then box:_msuf2PaintReady() end
        assert(not r and not preset, "unchanged class repainted the samples")
    end
    box[field] = sample
    fill.SetVertexColor, high.SetGradient = vertex, gradient
end
local function TextureClass()
    local ui = Open("player")
    local list = Collect(ui, function(s) return s.savedKey == "player.healthBarTexture" end)
    local conf, box = DB().player, ui.unitBox
    local oldMode, oldSample = conf.healthColorMode, box._unitSample
    conf.healthColorMode = "class"
    local holder = Build(ui, list, 290, "texture")
    local field = assert(holder.widgets[list[1].key])
    local fill = assert(field.sample, "no texture sample").fill
    local vertex, r, g, b = fill.SetVertexColor
    function fill:SetVertexColor(red, green, blue) r, g, b = red, green, blue end
    box._unitSample = { class = "MAGE" }
    holder:RefreshEditorRow()
    local cr, cg, cb = core.UF.Config.ClassColor("MAGE")
    assert(r == cr and g == cg and b == cb, "texture field does not show the preview class")
    box._unitSample, r, g, b = { class = "PRIEST" }
    box:_msuf2PaintReady()
    cr, cg, cb = core.UF.Config.ClassColor("PRIEST")
    assert(r == cr and g == cg and b == cb, "texture field did not follow the preview")
    fill.SetVertexColor, conf.healthColorMode, box._unitSample = vertex, oldMode, oldSample
end
local function Color(scope)
    local ui = Open(scope)
    local grouped = ui.mod.id == "groupframes"
    local list = Collect(ui, function(s)
        local key = s.savedKey or ""
        if grouped then return key:find("%.gfBarMode$") or key:find("%.healthColorMode$") end
        return key:find("healthColorMode$") or key:find("%.barMode$") or key:find("unifiedBar") or key:find("darkBarGray$")
            or key:find("healthGradient%a+R$") or key:find("healthBarColor")
    end)
    local mode
    for _, s in ipairs(list) do
        if s.savedKey:find("[bB]arMode$") or not grouped and s.savedKey:find("ColorMode$") then mode = s end
    end
    assert(mode, client .. " " .. scope .. ": no health color mode")
    for _, width in ipairs(WIDTHS) do Geometry(Build(ui, list, width, "color"), width, client .. " " .. scope .. " color " .. width) end
    local holder = Build(ui, list, 290, "color")
    Covers(holder, list, scope .. " color")
    local widget = holder.widgets[mode.key]
    assert(widget._msuf2TileFace and #widget.buttons >= 6, scope .. ": missing health color tiles")
    if scope ~= "all frames" then CheckClassSamples(ui, widget, grouped) end
    for i, key in ipairs({ "healthclassic", "classred" }) do
        local tile = widget.buttons[4 + i]
        assert(Lower(tile._msuf2Value) == key and tile.sample.low:IsShown() and tile.sample.high:IsShown(), scope .. ": " .. key)
    end
    if grouped then
        -- The mode that follows All frames has no tile: the group's All frames button takes it back (FrameDefaultsOwn.Back).
        for _, tile in ipairs(widget.buttons) do
            assert(Lower(tile._msuf2Value) ~= "global" and tile.sample, scope .. ": missing mode sample")
        end
        if Lower(Access(ui, mode).get()) == "global" then
            -- Following, the tile of the mode All frames uses is lit and the group shows no All frames button.
            local inherited, localMode = Lower(core.UF.Config.GetSettingsCache().barMode), nil
            for _, tile in ipairs(widget.buttons) do
                local lit = Lower(tile._msuf2Value) == inherited
                assert((tile._msuf2Active == true) == lit, scope .. ": the lit tile is not the All frames mode")
                localMode = localMode or not lit and tile or nil
            end
            assert(not (holder.ownBack and holder.ownBack:IsShown()), scope .. ": a mode that follows shows the All frames button")
            localMode:Click("LeftButton")
            mw:RunTimers()
            holder:RefreshEditorRow()
            assert(holder.ownBack:IsShown() and holder.ownDot:IsShown(), scope .. ": an own mode shows no All frames button")
            Same(ui, holder, function() holder.ownBack:Click("LeftButton") end, mode, scope .. " inherit", "GLOBAL")
            assert(not holder.ownBack:IsShown() and not holder.ownDot:IsShown(), scope .. ": the All frames button stayed")
            Restore(holder)
            Restore(holder)
        end
        assert(M.UnitEditorHomes.Open(ui, "Health bar"))
        mw:RunTimers()
        local color
        for _, row in ipairs(ui.partByKey.Health.settings) do if row.label == "Health bar color" then color = row end end
        assert(ui:Reveal(scope, "Health", assert(color)))
        local dots = assert(ui.colorDots[color])
        assert(dots:IsVisible() and dots.dots.part == ui.partByKey.Health and not holder.widgets[color.key])
        for _, entry in ipairs(ui.entries) do
            local frame = entry.custom and ui.currentRows.widgets[entry.custom.key]
            if frame and frame.style == "color" then
                assert(frame.widgets[mode.key] and not frame.widgets[color.key], "the mode tiles contain a color control")
            end
        end
    end
    local unifiedRow
    for _, entry in ipairs(holder.entries) do if entry.mode == "unified" then unifiedRow = entry end end
    for _, tile in ipairs(widget.buttons) do
        local value = tile._msuf2Value
        if Lower(value) ~= Lower(Access(ui, mode).get()) then
            local where = client .. " " .. scope .. " color " .. tostring(value)
            Same(ui, holder, function() tile:Click("LeftButton") end, mode, where, value)
            assert(tile._msuf2Active, where .. ": the tile does not show the saved mode")
            if unifiedRow then assert(unifiedRow.frame:IsShown() == (Lower(value) == "unified"), where .. ": Pick color does not follow the mode") end
            Restore(holder)
        end
    end
    -- Pick color: the swatch writes what the color row writes.
    if unifiedRow then
        local first
        for _, tile in ipairs(widget.buttons) do if Lower(tile._msuf2Value) == "unified" then first = tile end end
        first:Click("LeftButton")
        mw:RunTimers()
        holder:RefreshEditorRow()
        assert(unifiedRow.frame:IsShown(), scope .. ": One color shows no Pick color row")
        local swatch = unifiedRow.widget
        Same(ui, holder, function() swatch._msuf2OnColorChanged(0.2, 0.3, 0.4) end, unifiedRow.setting, scope .. " pick color", 0.2, 0.3, 0.4)
        local r, g, b = swatch:GetRGB()
        assert(math.abs(r - 0.2) + math.abs(g - 0.3) + math.abs(b - 0.4) < 0.01, scope .. ": the swatch does not show the saved color")
        Restore(holder)
        M.Undo()
        mw:RunTimers()
    end
    FrameGate(ui, holder, client .. " " .. scope .. " color")
    return true
end

local function Pick(scope, match, label)
    local ui = Open(scope)
    local list = Collect(ui, match)
    if #list == 0 then return end
    LaneGate(ui, list, "pick", "buff", client .. " " .. scope .. " " .. label)
    for _, width in ipairs(WIDTHS) do Geometry(Build(ui, list, width, "pick"), width, client .. " " .. scope .. " " .. label .. " " .. width) end
    local holder = Build(ui, list, 290, "pick")
    Covers(holder, list, scope .. " " .. label)
    local setting = list[1]
    local widget = holder.widgets[setting.key]
    assert(widget._msuf2TileFace and #widget.buttons >= 2, scope .. " " .. label .. ": no tiles")
    for _, tile in ipairs(widget.buttons) do
        local current = Access(ui, setting).get()
        local value = tile._msuf2Value
        if setting.kind == "toggle" then current = current == true end
        if value ~= current and Lower(value) ~= Lower(current) then
            local where = client .. " " .. scope .. " " .. label .. " " .. tostring(value)
            Same(ui, holder, function() tile:Click("LeftButton") end, setting, where, value)
            assert(tile._msuf2Active, where .. ": the tile does not show the saved value")
            Restore(holder)
        end
    end
    FrameGate(ui, holder, client .. " " .. scope .. " " .. label)
    return true
end

local function Chips(scope)
    local ui = Open(scope)
    local list = Collect(ui, function(s, part)
        local control = s.control or ""
        return part.key == "Buffs" and s.kind == "toggle" and control:find("%.lane%.buff%.filters%.")
            and not control:find("hide%-permanent") and not control:find("%.native%.")
    end)
    if #list < 2 then return end
    LaneGate(ui, list, "chips", "buff", client .. " " .. scope .. " chips")
    for _, width in ipairs(WIDTHS) do Geometry(Build(ui, list, width, "chips"), width, client .. " " .. scope .. " chips " .. width) end
    local holder = Build(ui, list, 290, "chips")
    Covers(holder, list, scope .. " chips")
    local master
    for _, s in ipairs(list) do if s.control:find("%.filters%.enabled$") then master = s end end
    if master and Access(ui, master).get() ~= true then
        M.CaptureHistory("tiles smoke", "tiles-smoke", function() Access(ui, master).set(true) end)
        mw:RunTimers()
        holder:RefreshEditorRow()
    end
    for _, entry in ipairs(holder.entries) do
        if entry.tile then
            local where = client .. " " .. scope .. " chip " .. entry.setting.label
            if entry.widget._msuf2AppliedEnabled ~= false then
                local value = Access(ui, entry.setting).get() ~= true
                Same(ui, holder, function() entry.widget:Click("LeftButton") end, entry.setting, where, value)
                assert(entry.widget:GetChecked() == value, where .. ": the chip does not show the saved state")
                Restore(holder)
            end
        end
    end
    -- Show only off: every chip waits for it, greyed with its reason; the group shows the reason line once.
    if master then
        M.CaptureHistory("tiles smoke", "tiles-smoke", function() Access(ui, master).set(false) end)
        mw:RunTimers()
        holder:RefreshEditorRow()
        local greyed = Gated(ui, holder, scope .. " Show only off")
        assert(greyed > 0, scope .. ": no chip waits for Show only")
        Restore(holder)
    end
    FrameGate(ui, holder, client .. " " .. scope .. " chips")
    return true
end

local function UnitFilter(scope, lane)
    local ui = Open(scope)
    local partKey = lane == "buff" and "Buffs" or "Debuffs"
    local where = client .. " " .. scope .. " " .. lane
    local master, durations = nil, {}
    local list = Collect(ui, function(s, part)
        if part.key ~= partKey or not s.control:find("%.lane%." .. lane .. "%.filters%.") then return end
        if s.control:find("%.enabled$") then master = s return end
        if s.control:find("hide%-permanent$") or s.control:find("max%-duration$") then durations[#durations + 1] = s return end
        return s.kind == "toggle"
    end)
    assert(#list > 0, where .. ": no filters")
    LaneGate(ui, list, "unitfilter", lane, where)
    if master then TurnOn(ui, "lane%." .. lane .. "%.filters%.enabled$") end
    for _, width in ipairs(WIDTHS) do Geometry(Build(ui, list, width, "unitfilter"), width, where) end
    local holder = Build(ui, list, 290, "unitfilter")
    Covers(holder, list, where)
    local mine, highlights, all
    for _, child in ipairs({ holder:GetChildren() }) do if child._msuf2TileAll == lane then all = child end end
    for _, entry in ipairs(holder.entries) do
        if entry.value == "Player" then mine = entry end
        if entry.value == "MSUF_GROUP_HIGHLIGHTS_V1" then highlights = entry end
    end
    assert(all and mine and not mine.tile and mine.widget._msuf2TileName, where .. ": All tile or single ownership switch missing")
    assert((highlights ~= nil) == (lane == "buff" and not core.Client.IsClassic), where .. ": wrong Highlights availability")
    if not all._msuf2Active then
        all:Click("LeftButton")
        mw:RunTimers()
        holder:RefreshEditorRow()
    end
    for _, entry in ipairs(holder.entries) do
        if entry.tile then
            local name = where .. " " .. entry.value
            Same(ui, holder, function() entry.widget:Click("LeftButton") end, entry.setting, name, true)
            assert(entry.widget._msuf2Active and not all._msuf2Active, name .. ": wrong tile selected")
            if entry == highlights or entry.value == "NonPlayer" then
                assert(mine.widget._msuf2AppliedEnabled == false and mine.widget._msuf2TileNote:GetText() ~= "", name .. ": ownership is active")
            end
            if entry == highlights then
                for _, s in ipairs(durations) do assert(Access(ui, s).enabled() == false, name .. ": duration is active") end
            end
            Restore(holder)
        end
    end
    assert(all._msuf2Active, where .. ": not back on All")
    local on = mine.access.get()
    Same(ui, holder, function() mine.widget:Click("LeftButton") end, mine.setting, where .. " mine", not on)
    Restore(holder)
    FrameGate(ui, holder, where)
    return true
end

local function Icons(scope)
    local ui = Open(scope)
    local list = Collect(ui, function(s, part) return s.status ~= nil and (part.key == "Status icons" or part.key:find("^status:") ~= nil) end)
    if #list == 0 then return end
    -- Long names (deDE, frFR, ruRU) take two lines of 18 px: they stay under the picture and the check of their tile.
    local tr, long = M.Tr, { ["Leader / Assist"] = "Anführer / Assistent", ["AFK timer"] = "Minuteur d’absence",
        ["Ready check"] = "Bereitschaftscheck", Leader = "Таймер «Нет на месте»" }
    M.Tr = function(text) return long[text] or tr(text) end
    for _, width in ipairs(WIDTHS) do
        local holder = Build(ui, list, width, "icons")
        Geometry(holder, width, client .. " " .. scope .. " icons " .. width)
        for _, entry in ipairs(holder.entries) do
            local tile = entry.body
            if tile then
                local where, label = ("%s %s icons %d %s"):format(client, scope, width, entry.setting.label), tile._msuf2Label
                local _, _, _, _, up = label:GetPoint(1)
                local top = entry.frame:GetHeight() - up - label:GetHeight()
                assert(label:GetHeight() >= 36, where .. ": no room for a second line")
                assert(top >= 34, ("%s: the name starts at %.1f, over the picture"):format(where, top))
                local _, _, _, _, down = entry.widget:GetPoint(1)
                assert(top >= entry.widget:GetHeight() - down, where .. ": the name runs under the check")
                assert(label:GetWidth() <= entry.frame:GetWidth() - 8, where .. ": the name leaves its tile")
            end
        end
    end
    M.Tr = tr
    local holder = Build(ui, list, 290, "icons")
    Covers(holder, list, scope .. " icons")
    local tiles = 0
    for _, entry in ipairs(holder.entries) do
        if entry.body then
            tiles = tiles + 1
            local where = client .. " " .. scope .. " status " .. entry.setting.label
            -- The tile selects: its settings show, the others' hide.
            entry.body:Click("LeftButton")
            mw:RunTimers()
            assert(holder.selected == entry.status and entry.body._msuf2Active, where .. ": the tile does not select")
            for _, other in ipairs(holder.entries) do
                if other.status and not other.body then
                    assert(other.frame:IsShown() == (other.status == entry.status), where .. ": settings of another indicator show")
                end
            end
            Geometry(holder, 290, where)
            if entry.status == "assist" or holder.alias and holder.alias.assist == entry.status then
                local matched = 0
                for _, s in ipairs(list) do
                    if s.status == "assist" and (s.control:find("%.selected%.anchor$") or s.control:find("_status_layer$")) then
                        local row = assert(holder.widgets[s.key]):GetParent()
                        local offset = holder:OffsetOf(s.key)
                        assert(row:IsShown() and offset == Rect(row, holder).y, where .. ": " .. s.label .. " scrolls to " .. offset)
                        matched = matched + 1
                    end
                end
                assert(matched == 2, where .. ": missing Assist anchor or layer")
            end
            if entry.widget._msuf2AppliedEnabled ~= false then
                local value = Access(ui, entry.setting).get() ~= true
                Same(ui, holder, function() entry.widget:Click("LeftButton") end, entry.setting, where, value)
                assert((entry.widget:GetChecked() and true or false) == value, where .. ": the check does not show the saved state")
                Restore(holder)
            end
        end
    end
    assert(tiles > 0, scope .. ": no status tiles")
    -- The detail rows under the heading that names the indicator: no "Leader Icon - Reset selected" bar or "... - Custom icon" label.
    for _, entry in ipairs(holder.entries) do
        local control = entry.status and not entry.body and entry.setting.control or ""
        local reset, icon = control:find("%.selected%.reset$"), control:find("%.selected%.customicon$")
        local text = reset and entry.widget:GetText() or icon and entry.widget._msuf2Title and entry.widget._msuf2Title:GetText()
        if text then
            assert(not text:find(" - ", 1, true), scope .. ": old-style detail label " .. text)
            assert(not reset or entry.widget:GetWidth() < 200, scope .. ": " .. text .. " is a full-width bar")
        end
    end
    -- One saved switch is one tile: two tiles that write one key (a unit's Leader and Assist icon) turn each other on and off.
    local switchOf = {}
    for _, entry in ipairs(holder.entries) do
        local key = entry.body and entry.setting.savedKey
        if key then
            assert(not switchOf[key], scope .. ": duplicate visibility switch " .. key)
            switchOf[key] = entry
        end
    end
    if scope == "player" or scope == "target" then
        local function Widget(marker, field)
            for _, s in ipairs(list) do
                if s.status == marker and s.control:match("%.selected%." .. field .. "$") then return assert(holder.widgets[s.key]) end
            end
            error("missing " .. marker .. " " .. field)
        end
        assert(Widget("leader", "enabled") == Widget("assist", "enabled"), scope .. ": two visibility controls")
        for _, field in ipairs({ "customicon", "reset" }) do
            local leader, assist = Widget("leader", field), Widget("assist", field)
            assert(leader ~= assist, scope .. ": merged " .. field)
            assert((leader._msuf2Title or leader):GetText() ~= (assist._msuf2Title or assist):GetText(), scope .. ": ambiguous " .. field)
        end
    end
    -- A search hit on an indicator's setting selects its tile.
    for _, entry in ipairs(holder.entries) do
        if entry.status and not entry.body and entry.status ~= holder.selected then
            ui.revealSetting = entry.setting.key
            holder:RefreshEditorRow()
            ui.revealSetting = nil
            assert(holder.selected == entry.status and entry.frame:IsShown(), scope .. ": a search hit does not open its indicator")
            break
        end
    end
    FrameGate(ui, holder, client .. " " .. scope .. " icons")
    return true
end

local function Filter(scope, lane)
    local ui = Open(scope)
    local partKey = lane == "buff" and "Buffs" or "Debuffs"
    local list = Collect(ui, function(s, part)
        local control = s.control or ""
        return part.key == partKey and s.kind == "toggle" and (control:find("%.lane%." .. lane .. "%.filters%.native%.")
            or control:find("%.lane%." .. lane .. "%.filters%.only%-mine$") or control:find("%.lane%." .. lane .. "%.filters%.non%-player$"))
    end)
    if #list == 0 then return end
    local where0 = client .. " " .. scope .. " " .. lane .. " filter"
    LaneGate(ui, list, "groupfilter", lane, where0)
    for _, width in ipairs(WIDTHS) do Geometry(Build(ui, list, width, "groupfilter"), width, where0 .. " " .. width) end
    local holder = Build(ui, list, 290, "groupfilter")
    Covers(holder, list, where0)
    local byValue, tiles, switches = {}, {}, {}
    for _, entry in ipairs(holder.entries) do
        if entry.value then
            byValue[entry.value] = entry
            if entry.tile then tiles[#tiles + 1] = entry else switches[#switches + 1] = entry end
        end
    end
    -- Every value is reachable: the tiles and the by-me switches together are the lane's values.
    local values = M.AuraGroupSettings.GroupFilterValues(lane)
    for _, item in ipairs(values) do
        assert(byValue[item.value] or item.value == "ALL", where0 .. ": value " .. item.value .. " has no control")
    end
    local function Token() return M.AuraGroupSettings.CanonicalGroupFilterValue(M.AuraGroupSettings.GFReadGroup(scope, lane).filterToken or "ALL", lane) end
    for _, entry in ipairs(tiles) do
        if Token() ~= entry.value then
            local where = where0 .. " " .. entry.value
            Same(ui, holder, function() entry.widget:Click("LeftButton") end, entry.setting, where, true)
            assert(entry.widget._msuf2Active, where .. ": the tile does not show the saved filter")
            Restore(holder)
        end
    end
    -- Only cast by me: All picked, the switch writes Cast by Me; a kind tile then writes its by-me value; the switch off goes back.
    local all, player = byValue.ALL, byValue.Player
    if all and player and not player.tile then
        if Token() ~= "ALL" then
            all.widget:Click("LeftButton")
            mw:RunTimers()
            holder:RefreshEditorRow()
        end
        assert(player.frame:IsShown(), where0 .. ": All shows no Only cast by me switch")
        Same(ui, holder, function() player.widget:Click("LeftButton") end, player.setting, where0 .. " by me", true)
        assert(player.widget:GetChecked(), where0 .. ": the switch does not show Cast by Me")
        local big, bigMe = byValue.BigDefensive, byValue.BigDefensivePlayer
        if big and bigMe then
            Same(ui, holder, function() big.widget:Click("LeftButton") end, bigMe.setting, where0 .. " big by me", true)
            assert(bigMe.frame:IsShown() and big.widget._msuf2Active, where0 .. ": Big defensive by me is not shown as picked")
            Same(ui, holder, function() bigMe.widget:Click("LeftButton") end, big.setting, where0 .. " by me off", true)
            Restore(holder)
            Restore(holder)
        end
        Restore(holder)
        -- A search hit on a by-me value: with its own kind picked it shows its switch; with another kind picked that has one (All:
        -- Cast by Me) that kind's switch stays, as it reads "Only cast by me", and the searched kind's tile flashes.
        if bigMe then
            local function Hit()
                local flash, flashed = M.Theme.PlayNeonFlash, nil
                M.Theme.PlayNeonFlash = function(frame) flashed = frame end
                holder.flashed = nil
                ui.revealSetting = bigMe.setting.key
                holder:RefreshEditorRow()
                ui.revealSetting = nil
                M.Theme.PlayNeonFlash = flash
                return flashed
            end
            if Token() ~= "ALL" then
                all.widget:Click("LeftButton")
                mw:RunTimers()
            end
            local flashed = Hit()
            assert(player.frame:IsShown() and player.widget._msuf2AppliedEnabled ~= false and not bigMe.frame:IsShown(),
                where0 .. ": a search hit on Big defensive by me replaces All's Only cast by me")
            assert(not big or flashed == big.widget, where0 .. ": a search hit on Big defensive by me does not point at its tile")
            if big then
                Same(ui, holder, function() big.widget:Click("LeftButton") end, big.setting, where0 .. " big", true)
                Hit()
                assert(bigMe.frame:IsShown(), where0 .. ": a search hit does not show its by-me switch")
                Restore(holder)
            end
            holder:RefreshEditorRow()
        end
    end
    -- MSUF Highlights: no by-me value, so the switch greys with the reason; the runtime ignores the duration filters.
    local highlights = byValue.MSUF_GROUP_HIGHLIGHTS_V1
    if highlights then
        if Token() ~= highlights.value then
            highlights.widget:Click("LeftButton")
            mw:RunTimers()
            holder:RefreshEditorRow()
        end
        local shown
        for _, entry in ipairs(switches) do if entry.frame:IsShown() then shown = entry end end
        assert(shown and shown.widget._msuf2AppliedEnabled == false and shown.widget._msuf2TileNote:GetText() ~= "",
            where0 .. ": Only cast by me is not greyed with its reason under MSUF Highlights")
        for _, s in ipairs(Collect(ui, function(s, part)
            return part.key == partKey and (s.control:find("filters%.hide%-permanent$") or s.control:find("filters%.max%-duration$"))
        end)) do
            local access = Access(ui, s)
            assert(access.enabled() == false, where0 .. ": " .. s.label .. " is not greyed under MSUF Highlights")
            assert(access.decl.reason and access.decl.reason(), where0 .. ": " .. s.label .. " has no reason under MSUF Highlights")
        end
    end
    -- Classic: All is the tile that turns the ownership filter off.
    if not byValue.ALL and player then
        if Token() ~= "Player" then
            player.widget:Click("LeftButton")
            mw:RunTimers()
            holder:RefreshEditorRow()
        end
        assert(Token() == "Player", where0 .. ": Only mine did not pick")
        local all
        for _, child in ipairs({ holder:GetChildren() }) do if child._msuf2TileAll == lane then all = child end end
        assert(all and all:IsShown(), where0 .. ": no All tile")
        Same(ui, holder, function() all:Click("LeftButton") end, player.setting, where0 .. " all", false)
        assert(all._msuf2Active and not player.widget._msuf2Active, where0 .. ": All does not show as picked")
        Restore(holder)
        Restore(holder)
    end
    FrameGate(ui, holder, where0)
    return true
end

-- ---------------------------------------------------------------------------------------------------------------
local skipped = {}
local function Run(name, ran) if not ran then skipped[#skipped + 1] = name end end
Run("Color player", Color("player"))
Run("Color target", Color("target"))
Run("Color all frames", Color("all frames"))
Run("Color party", Color("party"))
TextureClass()
Run("Pick player show as", Pick("player", function(s) return (s.control or ""):find("lane%.buff%.layout%.show%-as%-bars$") end, "show as"))
Run("Pick player fill direction", Pick("player", function(s) return (s.control or ""):find("unit%.basics%.fill_direction$") end, "fill direction"))
Run("Pick party show as", Pick("party", function(s) return (s.control or ""):find("lane%.buff%.layout%.show%-as%-bars$") end, "group show as"))
Run("Unit buff tiles", UnitFilter("player", "buff"))
Run("Unit debuff tiles", UnitFilter("target", "debuff"))
Run("Chips player", Chips("player"))
Run("Chips target", Chips("target"))
Run("Icons player", Icons("player"))
Run("Icons target", Icons("target"))
Run("Icons party", Icons("party"))
Run("Filter party buff", Filter("party", "buff"))
Run("Filter party debuff", Filter("party", "debuff"))
Run("Filter raid buff", Filter("raid", "buff"))
print(("menu_editor_tiles_smoke %s ok (%d checks; nothing to test: %s)"):format(client, checks, table.concat(skipped, ", ")))
