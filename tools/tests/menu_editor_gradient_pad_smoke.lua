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

-- The gradient direction pads: the four arrows of the health, power and texture-layer gradients are one cross pad in the unit
-- editor, the group editor and All frames (Specs/MSUF_Menu2_Specs_Bars.lua, Bars.PadRows). The pad lights the saved directions,
-- a click flips exactly one, the last direction stays on, undo and redo restore, the pad greys with its gradient, and a search
-- or reveal on any arrow's control id finds the pad.
local M = mw.M
assert(M.Open("home"))
mw:RunTimers()

-- A page button may record its own change. The automatic checkpoint must keep its result and add no duplicate.
do
    local button = M.Theme.Button(M.scrollChild, "Gradient", 80, 20)
    local general = mw.env.MSUF_DB.general
    M.CheckpointHistory("Setup", "test:setup")
    local before = M.GetHistoryState().undoCount
    button:SetScript("OnClick", function()
        M.RunWithHistory("Own step", "test:own", function() general.darkMode = not general.darkMode end)
        return false, "handled"
    end)
    local result, reason = button:Click()
    assert(result == false and reason == "handled", "the checkpoint lost the click result")
    assert(M.GetHistoryState().undoCount == before + 1, "a button with its own history must record exactly one step")
    button:SetScript("OnClick", function() end)
    button:Click()
    assert(M.GetHistoryState().undoCount == before + 1 and M.Undo(), "an unchanged click added an undo step")
    mw:RunTimers()
end

local function Db() return mw.env.MSUF_DB end
local function Saved(key)
    local owner, field = key:match("^([^.]+)%.(.+)$")
    local record = Db()[owner]
    return record and record[field]
end
local function Write(key, value)
    local owner, field = key:match("^([^.]+)%.(.+)$")
    Db()[owner] = Db()[owner] or {}
    Db()[owner][field] = value
end

-- nil when the client has no such frame (no group frames, no boss frames on Classic).
local function Open(scope)
    local ui
    if scope == "party" or scope == "raid" then
        -- A turned-off group greys every row but its own switch (menu_editor_frame_off_smoke): this test is about the pad.
        Write("gf_" .. scope .. ".enabled", true)
        if not M.Open(scope) then return end
        mw:RunTimers()
        ui = M.cache.gf_editor and M.cache.gf_editor.editorUI
        if not ui then return end
    elseif scope == "all frames" then
        if not M.Open("frame_defaults") then return end
        mw:RunTimers()
        ui = assert(M.cache.frame_defaults.editorUI)
        mw:RunTimers()
    else
        if not M.Open("uf_" .. scope) then return end
        mw:RunTimers()
        ui = assert(M.cache.uf_editor.editorUI)
        if not ui:SetScope(scope) then return end
        mw:RunTimers()
    end
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    return ui
end

-- kind names a Bars gradient (read and written in the pad's own bars scope, as the editor does); the texture layer keeps its
-- directions on the unit's own record.
local FAMILIES = {
    health = { arm = "gradient%.health%.direction", switch = "gradient.enable.gradient", kind = "health", enable = "enableGradient" },
    power = { arm = "gradient%.power%.direction", switch = "gradient.enable.power.gradient", kind = "power", enable = "enablePowerGradient" },
    texture = { arm = "texture_layer%.gradient_direction", switch = "texture_layer.gradientenabled" },
}
local EDGES = { "up", "left", "right", "down" }
local GLYPHS = { up = "^", left = "<", right = ">", down = "v" }
local function Plain(setting) return (setting.control:gsub("^schema:[^:]+:", "")) end
local function Ends(text, tail) return text:sub(-#tail) == tail end

-- The saved directions and the gradient switch of a pad, read and written where the editor row does.
local function Access(ui, pad, family)
    local Specs = M.EditorSpecs
    local GB = M.GlobalBarsParts
    if not family.kind then
        pad.get = function()
            local state = {}
            for _, edge in ipairs(EDGES) do state[edge] = Saved(pad.arms[edge].savedKey) == true end
            return state
        end
        pad.set = function(state) for _, edge in ipairs(EDGES) do Write(pad.arms[edge].savedKey, state[edge] == true) end end
        pad.enable = function(on) Write(pad.switch.savedKey, on) end
        return
    end
    local invoke = Specs.Bars.Invoker(Specs.UnitOf(pad.lead, Specs.ScopeOf(ui, pad.lead)))
    pad.get = function()
        local directions = invoke(GB.CurrentGradientDirectionsForScope, family.kind)
        local state = {}
        for _, edge in ipairs(EDGES) do state[edge] = directions[edge:upper()] == true end
        return state
    end
    pad.set = function(state)
        for _, edge in ipairs(EDGES) do
            invoke(GB.GradientScopeSet, pad.arms[edge].savedKey:match("%.([%w]+)$"), state[edge] == true)
        end
    end
    pad.enable = function(on) invoke(GB.GradientScopeSet, family.enable, on) end
end

-- The part's rows of one gradient: its four arrows and its switch, found by control id.
local function PadOf(ui, partKey, family)
    local part = assert(ui.partByKey[partKey], "missing part " .. partKey)
    local pad = { part = part, arms = {} }
    for _, setting in ipairs(part.settings) do
        local plain = Plain(setting)
        local edge = setting.kind == "button" and plain:match(family.arm .. "%.(%a+)$")
        if edge then pad.arms[edge] = setting end
        if setting.kind == "toggle" and Ends(plain, family.switch) then pad.switch = setting end
    end
    for _, edge in ipairs(EDGES) do assert(pad.arms[edge], partKey .. " lacks the " .. edge .. " arrow") end
    pad.lead = pad.arms.up
    assert(pad.switch, partKey .. " lacks the gradient switch")
    Access(ui, pad, family)
    return pad
end

local function State(pad) return pad.get() end
local function SetState(pad, state) pad.set(state) end
local function Refresh(ui)
    ui:RefreshSelection()
    mw:RunTimers()
end
local function Reveal(ui, setting, part)
    assert(ui:Reveal(ui.scope, part.key, setting), "reveal did not open " .. part.key)
    mw:RunTimers()
    return assert(ui.unitEditorWidgets[setting.key], "the row was not built: " .. setting.control)
end
-- The up row's widget is the pad's up arrow; its parent is the panel that holds the four arrows.
local function PadFrame(ui, pad)
    local lead = Reveal(ui, pad.lead, pad.part)
    assert(lead:IsVisible(), "the pad is not shown")
    local frame = lead:GetParent()
    assert(frame.arms and #frame.buttons == 4 and frame.arms.UP == lead, "the up row is not the up arrow of a pad of four arrows")
    return frame
end
local function Show(state)
    local text = {}
    for _, edge in ipairs(EDGES) do text[#text + 1] = edge .. "=" .. tostring(state[edge] == true) end
    return table.concat(text, " ")
end
local function SameState(a, b, label)
    for _, edge in ipairs(EDGES) do
        assert((a[edge] == true) == (b[edge] == true), label .. ": " .. edge .. " (" .. Show(a) .. " / " .. Show(b) .. ")")
    end
end
local function Lit(frame)
    local lit = {}
    for _, edge in ipairs(EDGES) do
        local arrow = frame.arms[edge:upper()]
        lit[edge] = arrow._msuf2Active == true
        -- A lit arrow carries its dark glyph, an unlit one the theme's own.
        assert((arrow._msuf2LabelColor ~= nil) == lit[edge], edge .. " arrow: the glyph colour does not follow the lit state")
    end
    return lit
end

-- The pad draws one cross of four arrows with their glyphs; every other arrow keeps a row of its own that is no second pad,
-- holds the arrow's declaration and click, and takes no room.
local function CheckShape(ui, pad, label)
    local frame = PadFrame(ui, pad)
    for _, edge in ipairs(EDGES) do
        local button = frame.arms[edge:upper()]
        assert(button and button:GetText() == GLYPHS[edge], label .. ": the " .. edge .. " arrow has the wrong glyph")
        assert(button:GetWidth() == 28 and button:GetHeight() == 24, label .. ": the " .. edge .. " arrow is not 28 x 24")
    end
    local lead = frame.arms.UP
    local schema = assert(lead._msuf2ControlSchema, label .. ": the pad has no declaration")
    assert(schema.owner == lead and schema.setting and type(schema.action) == "function", label .. ": the pad's declaration is incomplete")
    for _, edge in ipairs(EDGES) do
        local arm = pad.arms[edge]
        local widget = Reveal(ui, arm, pad.part)
        if edge ~= "up" then
            local declaration = assert(widget._msuf2ControlSchema, label .. ": the " .. edge .. " row carries no declaration")
            assert(widget ~= lead and widget:GetParent() ~= frame and not widget.arms, label .. ": the " .. edge .. " row is a second pad")
            assert(declaration.owner == widget and declaration.setting and type(declaration.action) == "function",
                label .. ": the " .. edge .. " declaration is incomplete")
            assert(widget:GetParent():GetHeight() <= 2, label .. ": the " .. edge .. " row takes room: " .. widget:GetParent():GetHeight())
            assert(widget:GetAlpha() == 0, label .. ": the " .. edge .. " row shows")
        end
    end
end

-- Search and reveal find each arrow by its control id, with or without its saved key, and open the pad's group. A shared Bars
-- control named without a saved key opens on All frames, as it always did.
local function CheckReveal(ui, pad, label)
    local home = ui.scope
    for _, edge in ipairs(EDGES) do
        local arm = pad.arms[edge]
        -- A texture layer's result also names its layer (prepareKind, prepareValue), as the search index does.
        local kind, view = arm.prepareKind, arm.prepareValue
        for _, exact in ipairs({ { controlId = arm.control, settingKey = arm.savedKey, prepareKind = kind, prepareValue = view },
            { settingKey = arm.savedKey, prepareKind = kind, prepareValue = view },
            { controlId = arm.control, prepareKind = kind, prepareValue = view } }) do
            local shared = not exact.settingKey and arm.page == "opt_bars" and home ~= "all frames"
            local target, partKey = ui, pad.part.key
            if shared then target, partKey = Open("all frames"), "Bar gradients" end
            if ui.scope ~= home or M.activeKey ~= ui.ctx.key then ui = Open(home) end
            assert(ui:SelectPart(pad.part.key, true, nil, "basics"))
            ui.revealSetting = nil
            mw:RunTimers()
            local how = label .. ": reveal of " .. edge .. " by " .. (exact.controlId and "id" or "") .. (exact.settingKey and "key" or "")
            assert(M.EditorPilot.RevealResult(arm.page, exact), how .. " failed")
            mw:RunTimers()
            if shared then target = assert(M.cache.frame_defaults.editorUI) end
            assert(target.inspectedKey == partKey and target.scope == (shared and "all frames" or home), how .. " opened " ..
                tostring(target.inspectedKey) .. "/" .. tostring(target.scope))
            local key, leadKey = arm.key, pad.lead.key
            if shared then
                for _, row in ipairs(target.partByKey[partKey].settings) do
                    if row.control == arm.control then key = row.key end
                    if row.control == pad.lead.control then leadKey = row.key end
                end
            end
            local widget = assert(target.unitEditorWidgets[key], how .. " found no widget")
            assert(widget:IsVisible(), how .. " landed on a hidden row")
            local lead = assert(target.unitEditorWidgets[leadKey], how .. " did not build the pad")
            assert(lead:IsVisible() and lead:GetParent().arms, how .. " did not open the pad")
        end
    end
    if ui.scope ~= home or M.activeKey ~= ui.ctx.key then Open(home) end
    -- A shared control revealed from a group editor opens All frames of the unit editor; the group editor opens again for the
    -- checks that follow, as a user returns to it.
    if M.cache.gf_editor and M.cache.gf_editor.editorUI == ui and M.activeKey ~= "gf_editor" then
        assert(M.Open(home), label .. ": the group editor did not open again")
        mw:RunTimers()
    end
end

-- A refresh of the selection may build the rows again (a group editor does): the pad is looked up again after each one.
local function Now(ui, pad) return assert(ui.unitEditorWidgets[pad.lead.key], "the pad is gone"):GetParent() end
local function Press(ui, pad, edge)
    Now(ui, pad).arms[edge:upper()]:Click("LeftButton")
    mw:RunTimers()
end

local function CheckClicks(ui, pad, label)
    PadFrame(ui, pad)
    -- The pad shows the saved directions.
    for _, state in ipairs({ { up = true, right = true }, { left = true, down = true }, { up = true, left = true, right = true, down = true } }) do
        SetState(pad, state)
        Refresh(ui)
        SameState(Lit(Now(ui, pad)), state, label .. ": the pad shows other directions than the saved ones")
    end
    -- One click flips exactly one direction, and the pad follows.
    local before = { up = true, right = true }
    for _, edge in ipairs(EDGES) do
        SetState(pad, before)
        Refresh(ui)
        local expected = { up = before.up, left = before.left, right = before.right, down = before.down }
        expected[edge] = not expected[edge]
        Press(ui, pad, edge)
        SameState(State(pad), expected, label .. ": a click on " .. edge .. " did not flip exactly that direction")
        SameState(Lit(Now(ui, pad)), expected, label .. ": the pad did not light the new directions after " .. edge)
    end
    -- The last direction cannot be turned off.
    SetState(pad, { right = true })
    Refresh(ui)
    Press(ui, pad, "right")
    SameState(State(pad), { right = true }, label .. ": the last direction was turned off")
    SameState(Lit(Now(ui, pad)), { right = true }, label .. ": the last direction went dark")
    Press(ui, pad, "left")
    Press(ui, pad, "right")
    SameState(State(pad), { left = true }, label .. ": a second direction could not replace the first")
    -- A script click on an arrow's own row (the row a search hit opens) flips the same direction.
    SetState(pad, { up = true })
    Refresh(ui)
    for _, edge in ipairs({ "left", "down" }) do
        World.FireScript(Reveal(ui, pad.arms[edge], pad.part), "OnClick", "LeftButton")
        mw:RunTimers()
        assert(State(pad)[edge] == true and State(pad).up == true, label .. ": a click on the " .. edge .. " row did not turn it on")
        -- A group part lists the hidden stub away from the pad, so its reveal can scroll the pad out of the painted rows; the
        -- pad is read where the user sees it.
        SameState(Lit(PadFrame(ui, pad)), State(pad), label .. ": the pad did not follow the " .. edge .. " row")
    end
    -- The pad's own row is its up arrow.
    SetState(pad, { right = true })
    Refresh(ui)
    World.FireScript(Reveal(ui, pad.lead, pad.part), "OnClick", "LeftButton")
    mw:RunTimers()
    assert(State(pad).up == true and State(pad).right == true, label .. ": a click on the up row did not turn it on")
    SameState(Lit(Now(ui, pad)), State(pad), label .. ": the pad did not follow the up row")
end

local function CheckUndo(ui, pad, label, history)
    PadFrame(ui, pad)
    SetState(pad, { up = true })
    -- The directions above were written behind the history's back; this step makes them the state undo returns to.
    M.CheckpointHistory("Gradient pad smoke setup", "smoke:gradient-pad")
    Refresh(ui)
    local opacity
    if label == "player/Health/health" then
        local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
        local slider = Rows.Show(mw, "player", "player.hpBarAlpha")
        local before = M.GetHistoryState().undoCount
        opacity = slider:GetValue() == 0.6 and 0.8 or 0.6
        World.FireScript(slider, "OnMouseDown", "LeftButton")
        slider:SetValue(opacity)
        World.FireScript(slider, "OnValueChanged", opacity, true)
        World.FireScript(slider, "OnMouseUp", "LeftButton")
        mw:RunTimers()
        assert(Db().player.hpBarAlpha == opacity and M.GetHistoryState().undoCount == before + 1, "missing slider step")
        PadFrame(ui, pad)
    end
    local undos = M.GetHistoryState().undoCount
    Press(ui, pad, "left")
    local after = State(pad)
    assert(after.left and after.up, label .. ": the click did not turn left on")
    if not history then return end
    assert(M.GetHistoryState().undoCount == undos + 1, label .. ": the click is not one undo step")
    assert(M.historyUndo[#M.historyUndo].label == "<", label .. ": the undo step is not named by the glyph")
    assert(M.Undo(), label .. ": nothing to undo")
    mw:RunTimers()
    if opacity then assert(Db().player.hpBarAlpha == opacity, "undoing the arrow reverted the earlier slider") end
    SameState(State(pad), { up = true }, label .. ": undo did not restore the directions")
    SameState(Lit(Now(ui, pad)), { up = true }, label .. ": the pad did not follow the undo")
    assert(M.Redo(), label .. ": nothing to redo")
    mw:RunTimers()
    SameState(State(pad), after, label .. ": redo did not restore the directions")
    SameState(Lit(Now(ui, pad)), after, label .. ": the pad did not follow the redo")
end

local function CheckGate(ui, pad, label, reason)
    PadFrame(ui, pad)
    SetState(pad, { up = true })
    pad.enable(true)
    Refresh(ui)
    local frame = Now(ui, pad)
    for _, button in ipairs(frame.buttons) do
        assert(button._msuf2AppliedEnabled ~= false and button:IsEnabled(), label .. ": an arrow is grey while its gradient is on")
    end
    assert(frame:GetAlpha() == 1, label .. ": the pad is dim while its gradient is on")
    pad.enable(false)
    Refresh(ui)
    frame = Now(ui, pad)
    assert(frame:GetAlpha() < 1, label .. ": the pad is not dim while its gradient is off")
    for _, button in ipairs(frame.buttons) do
        assert(button._msuf2AppliedEnabled == false and not button:IsEnabled(), label .. ": an arrow is live while the gradient is off")
    end
    assert(frame.arms.UP._msuf2Title and frame.arms.UP._msuf2Title:GetText() == "Gradient direction", label .. ": the pad has no title")
    SameState(Lit(frame), { up = true }, label .. ": the grey pad lost its directions")
    Press(ui, pad, "left")
    SameState(State(pad), { up = true }, label .. ": a grey pad changed a direction")
    local holder = frame:GetParent()
    if reason then
        -- A pad listed under its own gradient switch (entry.block "row", the part's block table) prints no reason: the switch right
        -- above says it.
        local underHead
        for _, entry in ipairs(ui.entries or {}) do
            if entry.setting == pad.lead then underHead = entry.block == "row" end
        end
        if underHead then
            assert(not (holder.needsLine and holder.needsLine:IsShown()), label .. ": a pad under its own switch repeats that switch")
        else
            assert(holder.needsLine and holder.needsLine:IsShown() and holder.needsLine.needs:find(reason, 1, true),
                label .. ": the grey pad names no reason, got " .. tostring(holder.needsLine and holder.needsLine.needs))
        end
        -- Every arrow says why on hover, as the 7.0 page's four buttons do.
        for _, button in ipairs(frame.buttons) do
            assert(M.Widgets.DisabledReasonText(button), label .. ": a grey arrow speaks no hover reason")
        end
    end
    pad.enable(true)
    Refresh(ui)
    frame = Now(ui, pad)
    for _, button in ipairs(frame.buttons) do
        assert(button._msuf2AppliedEnabled ~= false and button:IsEnabled(), label .. ": an arrow stayed grey after its gradient came on")
    end
    assert(frame:GetAlpha() == 1, label .. ": the pad stayed dim after its gradient came on")
end

local function Prepare(ui, pad)
    local part = pad.part
    for _, setting in ipairs(part.settings) do
        if Plain(setting):find("scope.override.enabled", 1, true) then Write(setting.savedKey, true) end
    end
    if part.textureSlot and part.presence then Write(part.presence.savedKey, true) end
    pad.enable(true)
    Refresh(ui)
end

-- optional: a client without the part (no group frames, no texture layers) skips it; the unit editor's health pad is required.
local ran = {}
local function Run(scope, partKey, familyName, optional, history, reason)
    local ui = Open(scope)
    if not ui or optional and not ui.partByKey[partKey] then
        assert(optional, "the required gradient pad is missing: " .. scope .. "/" .. partKey)
        return
    end
    local pad = PadOf(ui, partKey, FAMILIES[familyName])
    local label = scope .. "/" .. partKey .. "/" .. familyName
    Prepare(ui, pad)
    CheckShape(ui, pad, label)
    CheckReveal(ui, pad, label)
    CheckClicks(ui, pad, label)
    CheckUndo(ui, pad, label, history)
    CheckGate(ui, pad, label, reason)
    ran[#ran + 1] = label
end
Run("player", "Health", "health", false, true, "Health gradient")
Run("player", "Power", "power", true, true, "Power gradient")
Run("target", "Health", "health", true, true, "Health gradient")
for _, group in ipairs({ "party", "raid" }) do
    Run(group, "Health", "health", true, true, "Health gradient")
    Run(group, "Power", "power", true, true, "Power gradient")
end
Run("all frames", "Bar gradients", "health", true, true, "Health gradient")
Run("all frames", "Bar gradients", "power", true, true, "Power gradient")
for _, layer in ipairs({ "Texture layer", "Texture 2", "Texture 3" }) do Run("player", layer, "texture", true, false) end
assert(#ran >= 1, "no gradient pad was exercised")
print(("menu_editor_gradient_pad_smoke ok (%s): %d pads (%s)"):format(tostring(client), #ran, table.concat(ran, ", ")))
