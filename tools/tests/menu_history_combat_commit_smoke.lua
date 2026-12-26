-- menu_history_combat_commit_smoke.lua <repoRoot> [flavor]
--
-- A drag that combat cuts off has written its values while every owner's apply refused at the edge.
-- Its commit queues one runtime apply that waits for combat to end; an unchanged bound control and
-- an Edit Mode source queue none.
-- Undo, Redo and a page reset switch the client's aura tooltip options (spell IDs, caster names) as their switches do.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MW.Open(root, flavor, { beforeCore = MW.InstallNativeUnitInputs })
mw:Fire("PLAYER_LOGIN")
local M, env, core, widgets = mw.M, mw.env, mw.core, mw.world.widgets
assert(M.Open("uf_player") ~= false, "the menu did not open")
mw:RunTimers()

local rounded, groups = 0, 0
local pg, gf = core.PublicGlobals, core.GF
local applyRounded, rebuild = pg.MSUF_ApplyRoundedUnitframes, gf.Rebuild
pg.MSUF_ApplyRoundedUnitframes = function(...) rounded = rounded + 1 return applyRounded(...) end
gf.Rebuild = function(...) groups = groups + 1 return rebuild(...) end

-- The edge: the config lock holds while InCombatLockdown() still answers false; the menu quiesces first.
local function CutByCombat(source, announced, write)
    mw:RunTimers()
    rounded, groups = 0, 0
    assert(M.BeginHistoryTransaction("Drag", source, nil, announced), "history refused the transaction")
    if write then write() end
    core.Util.InCombat("PLAYER_REGEN_DISABLED")
    core.ApplyService.Quiesce(true)
    M.CommitHistoryTransaction()
    widgets:SetCombat(true)
    mw:RunTimers()
    local during = rounded + groups
    widgets:SetCombat(false)
    core.Util.InCombat("PLAYER_REGEN_ENABLED")
    widgets:FireEvent("PLAYER_REGEN_ENABLED")
    mw:RunTimers()
    return during, rounded, groups
end

local general = env.MSUF_DB.general
local during, r, g = CutByCombat("menu:drag", nil, function()
    general.barOutlineThickness = (tonumber(general.barOutlineThickness) or 1) + 1
end)
assert(during == 0, "the cut drag applied in combat")
assert(r == 1 and g == 1, "the cut drag applied " .. r .. " bar and " .. g .. " group rebuilds after combat, expected one each")

during, r, g = CutByCombat("menu:control", true)
assert(during + r + g == 0, "an unchanged bound control queued an apply")

during, r, g = CutByCombat("edit_mode:move:player", nil, function()
    env.MSUF_DB.player.offsetX = (tonumber(env.MSUF_DB.player.offsetX) or 0) + 1
end)
assert(during + r + g == 0, "an Edit Mode source queued the menu's apply")

-- The options' owner loads with the Mainline TOC only (Retail and Forever).
assert((core.TooltipSpellIDs ~= nil) == (flavor == "Mainline" or flavor == "Forever"), "the tooltip options' owner moved to another client")
if core.TooltipSpellIDs then
    local ids, names = "tooltipShowAuraSpellIDs", "tooltipShowAuraCasterNames"
    local client, writes = { [ids] = "0", [names] = "0" }, 0
    env.C_CVar = setmetatable({ GetCVar = function(key) return client[key] end,
        SetCVar = function(key, value) client[key], writes = value, writes + 1 end }, { __index = env.C_CVar })
    local factory = assert(core.ProfileFields.CopySnapshot(M.EnsureDB()))
    core.MSUF_CreateFactoryDefaultProfile = function() return assert(core.ProfileFields.CopySnapshot(factory)) end
    assert(M.SelectPage("opt_misc") ~= false, "Miscellaneous did not open")
    mw:RunTimers()
    M.cache.opt_misc.sections.misc_tooltips._msuf2CollapsibleEntry.SetOpenImmediate(true)
    mw:RunTimers()
    local function Expect(want, what)
        mw:RunTimers()
        local g = M.EnsureDB().general
        for _, key in ipairs({ ids, names }) do
            assert((g[key] == true) == want, what .. ": " .. key .. " is saved as " .. tostring(g[key]))
            assert(client[key] == (want and "1" or "0"), what .. ": the client keeps " .. key .. " at " .. client[key])
        end
    end
    M.RunWithHistory("Aura tooltips", "menu:opt_misc", function()
        for _, key in ipairs({ ids, names }) do
            local _, control = M.RuntimeControlCatalog.FindBySettingKey("general." .. key, "opt_misc")
            local _, write = M.ControlSchema.Access(assert(control, key .. " has no switch")._msuf2ControlSchema)
            write(true)
        end
        return true
    end)
    Expect(true, "both switches")
    assert(M.Undo())
    Expect(false, "Undo")
    assert(M.Redo())
    Expect(true, "Redo")
    assert(M.ResetPageToDefaults("opt_misc"), "the page reset was refused")
    Expect(false, "the page reset")
    -- What the player or another addon turned on stays: no switch changes with these steps.
    client[ids], writes = "1", 0
    M.RunWithHistory("Text size", "menu:other", function()
        M.EnsureDB().general.fontSize = (tonumber(M.EnsureDB().general.fontSize) or 14) + 1
        return true
    end)
    assert(M.Undo())
    mw:RunTimers()
    assert(client[ids] == "1" and writes == 0, "Undo of another step wrote an aura tooltip option")
end


-- One Shift-wheel step opens no transaction: combat that closes the menu before the Corner rounding pause ends leaves one
-- apply for the end of the fight, and the reopened row repeats none.
env.MSUF_DB.bars.roundedFramesEnabled = true
local ui = assert(M.EditorPilot.Open("all frames", "Frame shape"))
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
local slider
for _, setting in ipairs(ui.partByKey["Frame shape"].settings) do
    if setting.savedKey == "bars.roundedCornerStrength" then
        assert(ui:Reveal("all frames", "Frame shape", setting), "the Corner rounding row did not open")
        mw:RunTimers()
        slider = ui.unitEditorWidgets[setting.key]
    end
end
assert(slider, "All frames has no Corner rounding slider")
-- The client reports a changed value; the shared stub only stores it.
local Store = slider.SetValue
function slider:SetValue(value)
    if value == self:GetValue() then return end
    Store(self, value)
    MW.FireScript(self, "OnValueChanged", value)
end
rounded = 0
env.IsShiftKeyDown = function() return true end
env.IsControlKeyDown = function() return false end
-- Exercise the value box itself. Custom and standard unit auras share the bind function, groups use the second one.
do
    local host = env.CreateFrame("Frame", nil, env.UIParent)
    host:SetSize(400, 200)
    local duration = M.Widgets.Slider(host, "Maximum duration", 0, 180, 1, 320)
    local edit = duration.editBox
    local function Begin(text)
        MW.FireScript(edit, "OnEditFocusGained")
        edit:SetText(text)
    end
    for _, bind in ipairs({ M.EditorSpecs.AuraRows.MaxDurationFormat, M.AuraControls.ConfigureMaxDurationSlider }) do
        bind(duration)
        local function Submit(text, expected)
            duration:SetValue(34)
            Begin(text)
            MW.FireScript(edit, "OnEnterPressed")
            MW.FireScript(edit, "OnEditFocusLost")
            assert(duration:GetValue() == expected, text .. " changed the duration to " .. tostring(duration:GetValue()))
        end
        Submit("1:30", 90)
        Submit(" 30 s ", 30)
        Submit("3:00", 180)
        Submit("OFF", 0)
        Submit("0", 0)
        for _, invalid in ipairs({ "-30", "0,5", "0.5", "2x", "0:60", "1:5", "3:01", "181" }) do Submit(invalid, 34) end
    end
    -- A wheel step uses the draft once. A rejected edit stays in the box until corrected or cancelled.
    duration:SetValue(30)
    Begin("60")
    MW.FireScript(duration, "OnMouseWheel", 1)
    assert(duration:GetValue() == 61, "the wheel discarded the typed number")
    MW.FireScript(edit, "OnEditFocusLost")
    assert(duration:GetValue() == 61 and edit:GetText() == "61s", "blur overwrote the wheel step")
    Begin("1:30")
    MW.FireScript(duration, "OnMouseWheel", -1)
    MW.FireScript(edit, "OnEditFocusLost")
    assert(duration:GetValue() == 89, "the wheel ignored the duration parser")
    Begin("0,5")
    MW.FireScript(duration, "OnMouseWheel", 1)
    assert(duration:GetValue() == 89 and edit:GetText() == "0,5", "invalid draft let the wheel change the filter")
    MW.FireScript(edit, "OnEscapePressed")
    MW.FireScript(edit, "OnEditFocusLost")
    Begin("60")
    duration:SetValue(41)
    MW.FireScript(duration, "OnMouseWheel", 1)
    MW.FireScript(edit, "OnEditFocusLost")
    assert(duration:GetValue() == 41, "a stale draft changed another value")

    -- A click goes through both the mouse-down and click focus handlers, unlike a wheel step.
    local oldFocus, oldShift = env.GetCurrentKeyBoardFocus, env.IsShiftKeyDown
    local focus, writes, set = nil, 0, duration.SetValue
    env.GetCurrentKeyBoardFocus = function() return focus end
    env.IsShiftKeyDown = function() return false end
    function edit:ClearFocus()
        if focus ~= self then return end
        focus = nil
        MW.FireScript(self, "OnEditFocusLost")
    end
    function duration:SetValue(value)
        writes = writes + 1
        set(self, value)
        MW.FireScript(self, "OnValueChanged", value)
    end
    local function Step(button, text)
        focus, writes = edit, 0
        Begin(text)
        MW.FireScript(button, "OnMouseDown", "LeftButton")
        MW.FireScript(button, "OnClick", "LeftButton")
    end
    Step(duration.plusButton, "0,5")
    assert(writes == 0 and focus == edit and edit:GetText() == "0,5", "Plus discarded an invalid draft")
    MW.FireScript(edit, "OnEscapePressed")
    Step(duration.plusButton, "60")
    assert(writes == 1 and duration:GetValue() == 61 and not focus, "Plus committed an intermediate value")
    Step(duration.minusButton, "1:30")
    assert(writes == 1 and duration:GetValue() == 89 and not focus, "Minus ignored the draft or committed twice")
    -- The value changes under an open draft: the first click drops the draft, the next one steps again.
    focus = edit
    Begin("60")
    duration:SetValue(41)
    MW.FireScript(duration.plusButton, "OnClick", "LeftButton")
    assert(duration:GetValue() == 41 and not focus and edit:GetText() == "41s", "Plus kept or used a stale draft")
    MW.FireScript(duration.plusButton, "OnClick", "LeftButton")
    assert(duration:GetValue() == 42, "a stale draft left Plus without effect")
    local other = M.Widgets.Slider(host, "Other", 0, 180, 1, 320)
    Step(other.plusButton, "37")
    assert(writes == 1 and duration:GetValue() == 37 and not focus, "another slider did not commit the first draft")
    local clicked = false
    local ordinary = M.Theme.Button(host, "Apply", 70, 24)
    ordinary:SetScript("OnClick", function() clicked = not focus and duration:GetValue() == 38 end)
    Step(ordinary, "38")
    assert(writes == 1 and clicked, "a regular button ran before the draft was saved")
    duration:SetValueParser(nil)
    duration:SetValueFormatter(nil)
    for _, invalid in ipairs({ "1e999", "-1e999" }) do
        Step(duration.plusButton, invalid)
        assert(writes == 0 and focus == edit and duration:GetValue() == 38, "Plus accepted " .. invalid)
        MW.FireScript(edit, "OnEnterPressed")
        assert(writes == 0 and not focus and duration:GetValue() == 38, "Enter accepted " .. invalid)
        Step(duration.minusButton, invalid)
        assert(writes == 0 and focus == edit and duration:GetValue() == 38, "Minus accepted " .. invalid)
        edit:ClearFocus()
        assert(writes == 0 and duration:GetValue() == 38, "blur accepted " .. invalid)
    end
    Step(duration.plusButton, "2,5")
    assert(writes == 1 and duration:GetValue() == 4, "comma decimal was rejected")
    env.GetCurrentKeyBoardFocus, env.IsShiftKeyDown = oldFocus, oldShift
end
local strength = slider:GetValue()
MW.FireScript(slider, "OnMouseWheel", 1)
assert(env.MSUF_DB.bars.roundedCornerStrength == strength + 1 and rounded == 0, "the wheel step did not wait for its pause")
core.Util.InCombat("PLAYER_REGEN_DISABLED")
M.HideSlashMenuAndMinibar(mw.win)
MW.FireScript(slider, "OnHide")
widgets:SetCombat(true)
mw:RunTimers()
assert(rounded == 0, "the cut wheel step applied in combat")
widgets:SetCombat(false)
core.Util.InCombat("PLAYER_REGEN_ENABLED")
widgets:FireEvent("PLAYER_REGEN_ENABLED")
mw:RunTimers()
assert(rounded == 1, "the cut wheel step applied " .. rounded .. " times after combat, expected once")
MW.FireScript(slider, "OnShow")
mw:RunTimers()
assert(rounded == 1, "the reopened row applied the step again")
print("menu_history_combat_commit_smoke (" .. flavor .. "): ok")
