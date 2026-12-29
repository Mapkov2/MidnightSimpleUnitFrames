-- Menu Anchor offsets are saved offsets. Edit Mode keeps the live frame's screen coordinates.
local root, client = assert(arg[1]):gsub("\\", "/"), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local mw = World.Open(root, client, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        world.env.C_EncodingUtil = codec.New()
        world.env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel },
            { __index = world.env.Enum })
    end })
local M, core, env = mw.M, mw.core, mw.env
local db = M.EnsureDB()
local function settle() mw:RunTimers(20000) end
local function choose(scope, key, value)
    local button = Rows.Show(mw, scope, function(s) return s.savedKey == key and s.kind == "dropdown" end)
    button:Click()
    assert(M.Widgets.IsDropdownOpen(button), "list not opened")
    for _, row in ipairs(mw.world.widgets.frames) do
        if row._msuf2Owner == button and row._msuf2Value == value and row:IsShown() then row:Click() settle() return button end
    end
    error("missing " .. value)
end
local function typeIn(input, value)
    input:SetFocus()
    input:SetText(tostring(value))
    if input:GetScript("OnTextChanged") then World.FireScript(input, "OnTextChanged", true) end
    World.FireScript(input, "OnEnterPressed")
    settle()
end

-- Build each dropdown once. Renaming a field must leave its selected
-- value visible, and the undo step names the frame, the same field name and the choice the field shows.
do
    -- Exercise both target and point transitions independently of the shipped layout.
    db.player.anchorFrameName, db.player.anchorToUnitframe, db.player.point = nil, "GLOBAL", "CENTER"
    db.gf_raid.anchorPoint = client == "Mainline" and "CENTER" or "TOPLEFT"
    db.player.cooldownAnchorFrameTop, db.target.cooldownAnchorFrameTop = false, false
    local feedback, previous = nil, M.ShowHistoryFeedback
    M.ShowHistoryFeedback = function(label) feedback = label end
    for _, scope in ipairs({ "raid", "player" }) do
        local group = scope == "raid"
        local ui = Rows.Open(mw, scope, group and "Whole group" or "Health")
        ui:SelectPart("Anchor")
        settle()
        local prefix = group and "gf_raid." or "player."
        local function field(key, label, expected)
            local _, row = Rows.Find(ui, function(s) return s.savedKey == prefix .. key and s.kind == "dropdown" end)
            -- A group's Anchor rows sit in the Whole group home's closed Position section: the reveal opens it, as a search pick does.
            assert(ui:Reveal(scope, "Anchor", row))
            settle()
            local button = assert(ui.unitEditorWidgets[row.key])
            assert(button._msuf2Title:GetText() == M.Tr(label) and button._msuf2Label:GetText() == M.Tr(expected),
                scope .. " " .. label .. " lost its initial choice: " .. button._msuf2Label:GetText())
        end
        field(group and "anchorToFrame" or "anchorToUnitframe", "Attach to", group and "Screen" or "Global anchor")
        local topLeft = group and client ~= "Mainline"
        field(group and "anchorPoint" or "point", "Anchor", topLeft and "Top left" or "Center")
        M.ClearHistory()
        local function Named(label, old, button)
            return M.Tr(group and "Raid" or "Player") .. ", " .. M.Tr(label) .. ": " .. M.Tr(old) .. " -> " .. button._msuf2Label:GetText()
        end
        local target = choose(scope, prefix .. (group and "anchorToFrame" or "anchorToUnitframe"), group and "player" or "UIParent")
        assert(feedback == Named("Attach to", group and "Screen" or "Global anchor", target), "wrong target history label: " .. tostring(feedback))
        assert(M.Undo())
        settle()
        local anchor = choose(scope, prefix .. (group and "anchorPoint" or "point"), topLeft and "CENTER" or "TOPLEFT")
        assert(feedback == Named("Anchor", topLeft and "Top left" or "Center", anchor), "wrong anchor history label: " .. tostring(feedback))
        assert(M.Undo())
        settle()
    end
    M.ShowHistoryFeedback = previous
    local header = env.UIParent:CreateFontString()
    local caption = env.UIParent:CreateFontString()
    header:SetText("Header")
    caption:SetText("Show name")
    local toggle = { _msuf2Title = header, _msuf2Label = caption }
    M.UnitEditorRows.PlainSwitchLabel(toggle, { plainLabel = true, kind = "toggle", label = "Name" })
    assert(header:GetText() == "Header" and caption:GetText() == M.Tr("Name"), "renamed the toggle header")
end
Rows.Open(mw, "player")
assert(core.UF.Factory.SpawnAll())
local P = assert(core.UF.GetFrame("player"))
local EM = assert(loadfile(root .. "/tools/tests/namespace_view.lua"))()(mw.world).MSUF_EM2
local popup
do
    -- Supply live edges, which the fake client cannot infer from relative points.
    local cx, cy = env.UIParent:GetCenter()
    local conf = db.player
    conf.width, conf.height, conf.offsetX, conf.offsetY = 209, 33, 0, -0.5
    P.GetLeft = function() return cx - 220 + conf.offsetX - conf.width end
    P.GetRight = function() return cx - 220 + conf.offsetX end
    P.GetTop = function() return cy - 100 + conf.offsetY end
    P.GetBottom = function() return cy - 100 + conf.offsetY - conf.height end
    assert(EM.UnitPopup.Open("player"))
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame:GetName() == "MSUF_EM2_UnitPopup" then popup = frame break end
    end
    assert(popup and tonumber(popup.xBox:GetText()) == -325 and tonumber(popup.yBox:GetText()) == -101)
    typeIn(popup.xBox, -323)
    assert(conf.offsetX == 1.5, "Edit Mode must still translate screen X to the saved offset")
    assert(conf.offsetY == -0.5, "editing screen X rounded untouched anchor Y")
    typeIn(popup.yBox, -108)
    assert(conf.offsetX == 1.5 and conf.offsetY == -8, "editing screen Y rounded untouched anchor X")
    -- A cooldown viewer can change size while the popup is open. An
    -- unchanged field is then a stale screen coordinate, not a second edit.
    cy = cy + 10
    typeIn(popup.xBox, -320)
    assert(conf.offsetX == 4.5 and conf.offsetY == -8, "resolving screen X replayed stale Y")
    cx = cx - 10
    typeIn(popup.yBox, -116)
    assert(conf.offsetX == 4.5 and conf.offsetY == -26, "resolving screen Y replayed stale X")
    EM.UnitPopup.Close()
end

-- The Stack spacing slider and Edit Mode share one signed value per group.
for _, unit in ipairs({ "boss", "arena" }) do
    if core.Client.SupportsUnit(unit) then
        local conf = db[unit]
        local slider = Rows.Show(mw, unit, unit .. ".spacing")
        assert(EM.State.Enter(unit))
        settle()
        assert(EM.UnitPopup.Open(unit .. "1"))
        local box = assert(popup.spacingBox, unit .. " spacing missing from Edit Mode")
        local function checkSpacing(value)
            assert(conf.spacing == value and tonumber(box:GetText()) == value and slider:GetValue() == value,
                unit .. " spacing out of sync at " .. tostring(value))
        end
        assert(popup.spacingRow:IsShown() and popup.detachBtn:IsShown())
        local initial = conf.spacing
        checkSpacing(initial)
        local x, y, w, h = conf.offsetX, conf.offsetY, conf.width, conf.height
        typeIn(box, -72)
        checkSpacing(-72)
        assert(conf.offsetX == x and conf.offsetY == y and conf.width == w and conf.height == h)
        local first = select(5, core.UF.GetFrame(unit .. "1"):GetPoint())
        local second = select(5, core.UF.GetFrame(unit .. "2"):GetPoint())
        assert(second - first == -72, unit .. " stack did not move")
        assert(M.Undo())
        settle()
        checkSpacing(initial)
        assert(M.Redo())
        settle()
        checkSpacing(-72)
        -- Wheel input on a menu slider can leave the popup field focused.
        local hasFocus = box.HasFocus
        box.HasFocus = function() return true end
        slider:SetValue(-87)
        World.FireScript(slider, "OnValueChanged", slider:GetValue())
        settle()
        checkSpacing(-87)
        box.HasFocus = hasFocus
        typeIn(box, -410)
        checkSpacing(-400)
        typeIn(box, 12)
        checkSpacing(0)
        EM.UnitPopup.Close()
        assert(EM.UnitPopup.Open("player"))
        assert(not popup.spacingRow:IsShown(), "stack spacing leaked into the player popup")
        EM.UnitPopup.Close()
        EM.State.Exit()
        settle()
    end
end

local function offset(scope, key, value, expected)
    local input, row, _, part = Rows.Show(mw, scope, key)
    assert(part.key == "Anchor" and row.kind == "textinput" and row.basicRank)
    typeIn(input, value)
    local section, field = key:match("^([^.]+)%.(.+)$")
    assert(db[section][field] == expected, key .. " saved " .. tostring(db[section][field]))
    assert(tonumber(input:GetText()) == expected, key .. " displays " .. input:GetText())
end
local viewer = "EssentialCooldownViewer"
for _, scope in ipairs({ "player", "target" }) do
    local ui = Rows.Open(mw, scope, "Anchor")
    local key = scope .. ".cooldownAnchorFrameTop"
    local _, row = Rows.Find(ui, key)
    if core.Client.HostsCooldownManager then
        assert(row and not ui.mod.adapter.IsAvailable(row, scope), "the first-row option needs the Essential viewer")
        choose(scope, scope .. ".anchorToUnitframe", viewer)
        assert(ui.mod.adapter.IsAvailable(row, scope))
        local input = Rows.Show(mw, scope, key)
        input:Click()
        settle()
        local conf = db[scope]
        assert(conf.anchorFrameName == viewer and conf.anchorToUnitframe == "GLOBAL" and conf.cooldownAnchorFrameTop == true)
        local spec = core.UF.Config.CompileSpec(scope, {})
        local player = scope == "player"
        assert(spec.point == (player and "TOPRIGHT" or "TOPLEFT") and spec.relativePoint == (player and "TOPLEFT" or "TOPRIGHT"))
        assert(M.Undo() and db[scope].anchorToUnitframe == viewer and not db[scope].anchorFrameName and not db[scope].cooldownAnchorFrameTop)
        assert(M.Redo() and db[scope].cooldownAnchorFrameTop)
        settle()
    else
        assert(not row or not ui.mod.adapter.IsAvailable(row, scope), "Classic got a CDM alignment switch")
    end
    local x = scope == "player" and 0 or -1
    offset(scope, scope .. ".offsetX", x, x)
    offset(scope, scope .. ".offsetY", "-0,5", -0.5)
    offset(scope, scope .. ".offsetY", "abc", -0.5)
    assert(db[scope].offsetX == x)
    if core.Client.HostsCooldownManager then
        local spec = core.UF.Config.CompileSpec(scope, {})
        assert(spec.y == -0.5 and spec.x == x + (scope == "player" and -20 or 20))
        choose(scope, scope .. ".anchorToUnitframe", "GLOBAL")
        assert(not ui.mod.adapter.IsAvailable(row, scope))
    end
    choose(scope, scope .. ".anchorToUnitframe", "UIParent")
    local spec = core.UF.Config.CompileSpec(scope, {})
    assert(spec.anchorFrameName == "UIParent" and db[scope].anchorFrameName == "UIParent")
end
do
    -- Modern Raid UI attaches the top-right of Target of Target to the
    -- bottom-right of Target. The other end must also survive independent edits.
    db.targettarget.enabled = true
    choose("targettarget", "targettarget.anchorToUnitframe", "target")
    choose("targettarget", "targettarget.point", "TOPRIGHT")
    choose("targettarget", "targettarget.relativePoint", "BOTTOMRIGHT")
    local spec = core.UF.Config.CompileSpec("targettarget", {})
    assert(spec.point == "TOPRIGHT" and spec.relativePoint == "BOTTOMRIGHT" and spec.anchorToUnitframe == "target")
    choose("targettarget", "targettarget.point", "BOTTOMLEFT")
    assert(db.targettarget.relativePoint == "BOTTOMRIGHT", "changing the first point broke the custom second point")
    assert(M.Undo() and db.targettarget.point == "TOPRIGHT")
end
if core.Client.HostsCooldownManager then
    local text, _, ui = Rows.Show(mw, "player", function(s)
        return s.savedKey == "player.anchorFrameName" and s.kind == "textinput"
    end)
    local _, row = Rows.Find(ui, "player.cooldownAnchorFrameTop")
    local _, point = Rows.Find(ui, "player.point")
    typeIn(text, viewer)
    assert(ui.currentRows.widgets[row.key] and ui.currentRows.widgets[row.key]:IsShown(), "custom anchor did not reveal alignment")
    assert(not ui.mod.adapter.IsAvailable(point, "player"), "Essential Cooldowns ignores custom points")
    typeIn(text, "UIParent")
    assert(not ui.currentRows.widgets[row.key]:IsShown() and ui.mod.adapter.IsAvailable(point, "player"))
end
do
    local conf = db.gf_party
    local function imported(value, canonical)
        conf.anchorToFrame = value
        local ui = Rows.Open(mw, "party", "Anchor")
        ui:RefreshSelection()
        settle()
        local box = Rows.Show(mw, "party", function(s)
            return s.savedKey == "gf_party.anchorToFrame" and s.kind == "dropdown"
        end)
        assert(conf.anchorToFrame == value, "reading the group dropdown rewrote the imported target")
        assert(box:GetValue() == canonical, "imported anchor " .. value .. " was shown as " .. tostring(box:GetValue()))
    end
    imported("MSUF_player", "player")
    imported("UIParent", "FREE")
    imported("UI_Parent", "FREE")
    imported("MSUF_custom", "MSUF_custom")
    conf.anchorToFrame = nil
    -- The Blizzard layout stores only the legacy point on its raid frame.
    -- If the dropdown falsely reports Center, selecting Center does nothing.
    conf.point, conf.anchorPoint = "TOPLEFT", nil
    M.ClearHistory() -- Take the injected imported profile as the undo baseline.
    local point = Rows.Show(mw, "party", "gf_party.anchorPoint")
    assert(point:GetValue() == "TOPLEFT" and conf.anchorPoint == nil, "the menu ignored the runtime anchor point")
    choose("party", "gf_party.anchorPoint", "CENTER")
    assert(core.GF.GetAnchorPoint(conf) == "CENTER")
    assert(M.Undo() and core.GF.GetAnchorPoint(conf) == "TOPLEFT")
    settle()
end
choose("party", "gf_party.anchorToFrame", "player")
choose("party", "gf_party.anchorPoint", "TOPLEFT")
local oldY = db.gf_party.offsetY
offset("party", "gf_party.offsetX", "-193.5", -193.5)
offset("party", "gf_party.offsetY", "205,5", 205.5)
assert(M.Undo() and db.gf_party.offsetY == oldY and db.gf_party.offsetX == -193.5)
assert(M.Redo() and db.gf_party.offsetY == 205.5)
local group = db.gf_party
assert(core.GF.ResolveAnchorFrame(group) == P)
local point, relative = core.GF.ResolveAnchorPoint("party", group, P)
assert(point == "TOPLEFT" and relative == "TOPLEFT")
-- Both editors expose the same anchor picker. Search must reach the two
-- actions beside the input without adding a second copy of either button.
-- Find the renamed field even before opening Anchor, including by its old name.
for _, scope in ipairs({ "target", "raid" }) do
    local ui = Rows.Open(mw, scope)
    for _, term in ipairs({ "Attach to", "Anchor To", "" }) do
        ui.search:SetText(term)
        World.FireScript(ui.search, "OnTextChanged", true)
        settle()
        local found = false
        for _, hit in ipairs(ui.matches) do
            if hit.part.key == "Anchor" and hit.setting and hit.setting.label == "Attach to" then found = true end
        end
        assert(term == "" or found, scope .. " could not find Attach to by " .. term)
    end
end
for _, scope in ipairs({ "party", "player" }) do
    local ui = Rows.Open(mw, scope, "Anchor")
    local part = ui.partByKey.Anchor
    local custom, first, top
    for _, mode in ipairs({ "basics", "all" }) do
        ui:SelectPart("Anchor", true, nil, mode)
        settle()
        first, top = nil, -math.huge
        for _, row in ipairs(part.settings) do
            local holder = ui.currentRows.widgets[row.key]
            if holder and holder:IsVisible() then
                local y = select(5, holder:GetPoint())
                if y > top then first, top = row, y end
                if row.control:match("%.custom%.value$") then custom = ui.unitEditorWidgets[row.key] end
                assert(row.detailGroup ~= "Size", scope .. " has a size heading for anchors")
            end
        end
        assert(first and first.label == "Attach to" and first.kind == "dropdown", scope .. " did not start with Attach to")
        assert(ui.unitEditorWidgets[first.key]._msuf2Title:GetText() == M.Tr(first.label))
        assert(custom and custom:IsVisible() and not ui.previewFootHint:IsShown(), scope .. " missing input or stale position hint")
    end
    local buttons = {}
    for _, action in ipairs({ "pick", "clear" }) do
        local _, row = Rows.Find(ui, function(s, owner) return owner == part and s.control:match("%.custom%." .. action .. "$") end)
        assert(row and ui:Reveal(scope, "Anchor", row))
        settle()
        local button = assert(ui.unitEditorWidgets[row.key])
        assert(button == ui.unitEditorWidgets[row.control] and button:IsVisible() and button:GetParent() == custom:GetParent())
        assert(not ui.currentRows.widgets[row.key], scope .. " still lists a separate " .. action)
        buttons[action] = button
    end
    local attach = ui.unitEditorWidgets[first.key]
    choose(scope, first.savedKey, "target")
    assert(custom:GetText() == "" and attach:GetValue() == "target")
    typeIn(custom, "AnchorTestFrame")
    local isGroup = scope == "party"
    local target = isGroup and "AnchorTestFrame" or "__CUSTOM"
    assert(attach:GetValue() == target and buttons.clear:IsEnabled(), scope .. " kept the old target after typing")
    buttons.clear:Click()
    settle()
    assert(attach:GetValue() == (isGroup and "FREE" or "GLOBAL"), scope .. " kept the old target after Clear")
    assert(custom:GetText() == "" and not buttons.clear:IsEnabled())
    assert(M.Undo())
    settle()
    assert(attach:GetValue() == target and custom:GetText() == "AnchorTestFrame" and buttons.clear:IsEnabled())
    choose(scope, first.savedKey, "target")
    assert(not buttons.clear:IsEnabled(), "Clear would remove a standard anchor from a blank input")
    typeIn(custom, "")
    local owner, field = first.savedKey:match("^([^.]+)%.(.+)$")
    assert(attach:GetValue() == "target" and db[owner][field] == "target")
end
do
    local ui = Rows.Open(mw, "party", "Member frame")
    local bar = ui.groupBox._msuf2SelectionBar
    for _, enabled in ipairs({ false, true }) do
        ui.mod.adapter.SetPresence(ui.partByKey["Whole group"], "party", enabled)
        ui:RefreshSelection()
        ui:SelectPart("Member frame", true)
        settle()
        assert(bar.editW:IsEnabled() == enabled and bar.editH:IsEnabled() == enabled)
        assert(not ui.previewFootHint:IsShown() and bar.axisW:IsShown() and bar.axisH:IsShown(), "member dimensions need no duplicate hint")
    end
end
for _, name in ipairs({ "Texture layer", "Texture 2", "Texture 3" }) do
    local ui = Rows.Open(mw, "player", name)
    ui.mod.adapter.SetPresence(ui.partByKey[name], "player", true)
    ui:RefreshSelection()
    settle()
    -- SetPresence bypasses the switch's selection step. Select the newly
    -- visible texture before testing its fields, as for the member frame above.
    ui:SelectPart(name, true)
    settle()
    local handle = ui.unitBox._selectedHandle
    assert(handle and handle._key == "texLayer" .. (name:match("%d$") or ""), "wrong selection for " .. name)
    assert(ui.mod.adapter.Presence(ui.partByKey[name], "player"))
    local bar = ui.unitBox._msuf2SelectionBar
    assert(not bar.editW:IsEnabled() and not bar.editH:IsEnabled())
    assert(not ui.previewFootHint:IsShown(), name .. " points to disabled W/H fields")
end
do
    local restricted = {
        IsForbidden = function() return false end,
        CanBeAccessedInContext = function() return true end,
        IsAnchoringRestricted = function() return true end,
        IsAnchoringSecret = function() return false end,
        GetNumPoints = function() error("restricted GetNumPoints was reached") end,
        GetPoint = function() error("restricted GetPoint was reached") end,
    }
    local target = core.UF.GetFrame("player")
    assert(core.UF.Factory.AnchorDependsOn(restricted, target), "a restricted anchor chain was accepted")
    assert(not core.EditModeController.Snap.RidesOn(restricted, target, 1), "Snap read a restricted anchor chain")
    local forbidden = {
        IsForbidden = function() return true end,
        CanBeAccessedInContext = function() error("forbidden context probe was reached") end,
        IsAnchoringRestricted = function() error("forbidden restriction probe was reached") end,
        GetNumPoints = function() error("forbidden GetNumPoints was reached") end,
    }
    assert(core.UF.Factory.AnchorDependsOn(forbidden, target), "a forbidden anchor chain was accepted")
    assert(not core.EditModeController.Snap.RidesOn(forbidden, target, 1), "Snap read a forbidden anchor")
    local secret = {
        IsForbidden = function() return false end,
        CanBeAccessedInContext = function() return true end,
        IsAnchoringRestricted = function() return false end,
        IsAnchoringSecret = function() return true end,
        GetNumPoints = function() error("secret GetNumPoints was reached") end,
    }
    assert(core.UF.Factory.AnchorDependsOn(secret, target), "a secret anchor chain was accepted")
    assert(not core.EditModeController.Snap.RidesOn(secret, target, 1), "Snap read a secret anchor")
    local parent = {
        IsForbidden = function() return false end,
        CanBeAccessedInContext = function() return true end,
        IsAnchoringRestricted = function() return false end,
        IsAnchoringSecret = function() return false end,
        GetNumPoints = function() return 1 end,
        GetPoint = function() return "CENTER", restricted end,
        GetParent = function() return nil end,
    }
    assert(core.UF.Factory.AnchorDependsOn(parent, target), "a restricted ancestor was missed")
    assert(not core.EditModeController.Snap.RidesOn(parent, target, 1), "Snap did not refuse a restricted ancestor")
end
if core.Client.HostsCooldownManager then
    local general = db.general
    local oldAnchor, oldPosition = general.anchorToCooldown, general.cooldownAnchorPosition
    local oldPlayerHeight, oldTargetHeight = db.player.height, db.target.height
    local oldPlayerAnchor, oldTargetAnchor = db.player.anchorFrameName, db.target.anchorFrameName
    local oldPlayerUnitAnchor, oldTargetUnitAnchor = db.player.anchorToUnitframe, db.target.anchorToUnitframe
    general.anchorToCooldown, general.cooldownAnchorPosition = true, "TOP"
    db.player.height, db.target.height = 40, 40
    db.player.anchorFrameName, db.target.anchorFrameName = nil, nil
    db.player.anchorToUnitframe, db.target.anchorToUnitframe = "GLOBAL", "GLOBAL"
    local before = core.UF.Config.CompileSpec("target", {}).y
    local factory, calls = core.UF.Factory, 0
    local reanchor = factory.ForceReanchor
    factory.ForceReanchor = function(...) calls = calls + 1; return reanchor(...) end
    assert(M.UnitFrameSize, "missing frame-size editor provider")
    M.UnitFrameSize.Write({ key = "player" }, "h", 160)
    settle()
    factory.ForceReanchor = reanchor
    local after = core.UF.Config.CompileSpec("target", {}).y
    assert(calls > 0, "player height edit did not reanchor the shared cooldown layout")
    assert(before ~= after, "target row did not use the updated shared cooldown edge")
    general.anchorToCooldown, general.cooldownAnchorPosition = oldAnchor, oldPosition
    db.player.height, db.target.height = oldPlayerHeight, oldTargetHeight
    db.player.anchorFrameName, db.target.anchorFrameName = oldPlayerAnchor, oldTargetAnchor
    db.player.anchorToUnitframe, db.target.anchorToUnitframe = oldPlayerUnitAnchor, oldTargetUnitAnchor
end
-- The preview bar and Anchor inspector both edit the saved offset. Resizing
-- from TOPLEFT moves X to keep the same inward edge in Edit Mode.
do
    choose("player", "player.anchorToUnitframe", "UIParent")
    choose("player", "player.point", "TOPLEFT")
    local conf = db.player
    local x, row, ui = Rows.Show(mw, "player", "player.offsetX")
    local bar = ui.unitBox._msuf2SelectionBar
    local function commit(edit, value)
        World.FireScript(edit, "OnEditFocusGained")
        typeIn(edit, value)
    end
    local function check(width, value)
        local inspector, preview = ui.unitEditorWidgets[row.key], bar.place.x.edit
        assert(inspector:IsVisible() and preview:IsVisible(), "missing player anchor fields")
        assert(conf.width == width and conf.offsetX == value, "wrong frame geometry " .. conf.width .. " / " .. conf.offsetX)
        assert(tonumber(preview:GetText()) == value and tonumber(inspector:GetText()) == value,
            "width " .. width .. " saved X " .. value .. ", preview X " .. preview:GetText() .. ", Anchor X " .. inspector:GetText())
    end
    -- Supply only the edges that the fake client cannot infer from TOPLEFT.
    P.GetLeft = function() return conf.offsetX end
    P.GetRight = function() return conf.offsetX + P:GetWidth() end
    local function resize(scale, startX, expected)
        P.GetEffectiveScale = function() return env.UIParent:GetEffectiveScale() * scale end
        commit(bar.editW, 209)
        typeIn(x, startX)
        check(209, startX)
        local y, edge = conf.offsetY, EM.Util.FrameResizeReferenceX(P)
        M.ClearHistory()
        commit(bar.editW, 157)
        check(157, expected)
        assert(EM.Util.FrameResizeReferenceX(P) == edge, "the inward edge moved on resize")
        assert(conf.offsetY == y and #M.historyUndo == 1, "resize changed Y or split the undo step")
        assert(M.Undo()) settle()
        check(209, startX)
        assert(M.Redo()) settle()
        check(157, expected)
        commit(bar.place.x.edit, 70)
        check(157, 70)
        typeIn(x, 68)
        check(157, 68)
    end
    resize(1, 68, 120)
    -- Model a mouse click that leaves the inspector focused until the button
    -- settles it. A draft belongs to the field before the step is evaluated.
    do
        local focus, previous = nil, env.GetCurrentKeyBoardFocus
        local has, clear = x.HasFocus, x.ClearFocus
        env.GetCurrentKeyBoardFocus = function() return focus end
        x.HasFocus = function() return focus == x end
        x.ClearFocus = function()
            if focus then
                focus = nil
                World.FireScript(x, "OnEditFocusLost")
            end
        end
        local function step(button, draft)
            focus = x
            World.FireScript(x, "OnEditFocusGained")
            if draft then x:SetText(draft) end
            button:Click()
            x:ClearFocus()
            settle()
        end
        step(bar.axisW.plusButton)
        check(158, 67)
        step(bar.place.x.minusButton, "75")
        check(158, 74)
        x.HasFocus, x.ClearFocus = has, clear
        -- The bar's own fields: their + and - take the typed number and save it once with the step. Any other press saves it.
        local fields = { w = { bar.editW, bar.axisW, "width" }, x = { bar.place.x.edit, bar.place.x, "offsetX" } }
        for _, field in pairs(fields) do
            local edit = field[1]
            field.has, field.clear = edit.HasFocus, edit.ClearFocus
            edit.HasFocus = function() return focus == edit end
            edit.ClearFocus = function()
                if focus ~= edit then return end
                focus = nil
                World.FireScript(edit, "OnEditFocusLost")
            end
        end
        local function typeInto(field, text)
            focus = field[1]
            World.FireScript(focus, "OnEditFocusGained")
            if text then focus:SetText(text) end
        end
        for _, field in pairs(fields) do
            local saved, steps = conf[field[3]], #M.historyUndo
            typeInto(field, tostring(saved + 20))
            field[2].plusButton:Click()
            settle()
            assert(conf[field[3]] == saved + 21 and tonumber(field[1]:GetText()) == saved + 21 and not focus,
                field[3] .. ": + ignored the typed number or left it in the field")
            assert(#M.historyUndo == steps + 1, field[3] .. ": the typed number and its step were saved one after the other")
            -- A focused field without a new number steps the saved one, and leaving it writes nothing back.
            typeInto(field)
            field[2].minusButton:Click()
            field[1]:ClearFocus()
            settle()
            assert(conf[field[3]] == saved + 20 and tonumber(field[1]:GetText()) == saved + 20, field[3] .. ": the blur took the step back")
            typeInto(field, "-")
            field[2].plusButton:Click()
            assert(conf[field[3]] == saved + 20 and focus == field[1], field[3] .. ": + dropped an unfinished number")
            World.FireScript(field[1], "OnEscapePressed")
            field[1]:ClearFocus()
            typeInto(field, tostring(saved))
            World.FireScript(M.frame.status.seeNewFeaturesButton, "OnMouseDown", "LeftButton")
            settle()
            assert(conf[field[3]] == saved and not focus, field[3] .. ": another button discarded the typed number")
        end
        check(158, 74)
        for _, field in pairs(fields) do field[1].HasFocus, field[1].ClearFocus = field.has, field.clear end
        env.GetCurrentKeyBoardFocus = previous
    end
    -- (68.5 + 209) * .75 rounds to 208. The new offset rounds to 120.
    resize(0.75, 68.5, 120)
    local y = Rows.Show(mw, "player", "player.offsetY")
    commit(bar.place.y.edit, -66.5)
    assert(db.player.offsetY == -66.5 and tonumber(y:GetText()) == -66.5, "Anchor Y missed the preview edit")
    check(157, 68)
end
print("OK: anchor offsets, Edit Mode precision and cooldown alignment (" .. client .. ")")
