-- menu_all_frames_steps_smoke.lua <root> <client>
-- All frames is ten steps (FrameDefaultsStepsData, listed as homes). Nothing gets lost: every All frames setting, twins and
-- unavailable rows included, sits in one step section, the one tools/fixtures/menu-all-frames-steps/expected.tsv names, and no row
-- falls into "More settings". The rows that left the page (the Focus interrupt icon, Player's Blizzard buff and debuff frames and
-- weapon enchants, the Essential Cooldowns anchor) are found on their frame page with the same saved key, by a reveal, by a search
-- result and by EditorRoutes.ResultHome; the Group Frames aura link stays in Aura icons. The steps: in order, the foot leads to the step before
-- and after, a step left by its foot or by a list click is checked in the character's menu state (never the profile), and its row
-- shows the check. The six column orders and the stacked layout keep the open step. Opening the page reads no status indicator.
-- "Change only one frame…" of the Font step leads to the rows of that step on a unit's and on a group's page.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        world.env.GetCurrentKeyBoardFocus = function() return nil end
        if client == "Mainline" then
            -- Retail's native GCD capability: the GCD bar part, which other worlds never build, sits in the Castbar step too.
            world.env.C_Spell = setmetatable({ GetSpellCooldownDuration = function() end }, { __index = world.env.C_Spell })
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M = mw.M
assert(M.Open("home"))
mw:RunTimers()
local Homes, Steps, Routes = assert(M.UnitEditorHomes), assert(M.FrameDefaultsSteps), assert(M.EditorRoutes)
local adapter = M.EditorShell.Module("framedefaults").adapter
local ALL = "all frames"
local STEPS = { "Bar color", "Texture", "Font", "Border and shape", "Texts", "Portrait", "Aura icons", "Castbar", "Status icons",
    "Absorbs and effects" }

------------------------------------------------------------------ the page opens on step 1, reading no status indicator
local statusParts = {}
for _, part in ipairs(adapter.Parts(ALL)) do
    if part.key == "Status icons" or part.key == "Status text" then statusParts[#statusParts + 1] = part end
end
assert(#statusParts == 2, "All frames has no deferred Status icons and Status text parts")
for _, part in ipairs(statusParts) do assert(rawget(part, "settings") == nil, part.key .. " was read before the page opened") end
local ui = assert(M.EditorPilot.Open(ALL), "All frames did not open")
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui.listScroll:SetHeight(2000)
ui:Layout()
for _, part in ipairs(statusParts) do assert(rawget(part, "settings") == nil, "opening All frames read " .. part.key) end
-- The timers learn the steps' own values (FrameDefaultsSteps.Warm): that pass, after the open, reads the status catalog for the
-- Status icons count.
mw:RunTimers()
assert(ui.homes and ui.homes == adapter.Homes(ALL), "All frames lists no steps")
assert(#ui.homes == #STEPS, "All frames lists " .. #ui.homes .. " steps")
for index, key in ipairs(STEPS) do
    assert(ui.homes[index].key == key and ui.homes[index].step == index, "step " .. index .. " is " .. tostring(ui.homes[index].key))
end
assert(not ui.homes.byKey["More settings"], "All frames lists More settings")
assert(ui.homeKey == "Bar color", "All frames opened on " .. tostring(ui.homeKey))
assert(not ui.allFilter:IsShown() and not ui.onFilter:IsShown(), "All frames keeps the All and On filters")
assert(not (ui.basicButton and ui.basicButton:IsVisible()) and not (ui.allButton and ui.allButton:IsVisible()),
    "All frames keeps Basics and Customize")

------------------------------------------------------------------ nothing lost: every row in the checked step section
local function Clean(text) return (tostring(text == nil and "" or text):gsub("[\t\r\n\031]", " ")) end
local want, wanted = {}, 0
do
    local fixture, clients = assert(io.open(root .. "/tools/fixtures/menu-all-frames-steps/expected.tsv", "rb")), {}
    for line in fixture:lines() do
        line = line:gsub("\r$", "")
        if line:sub(1, 8) == "clients\t" then
            for name in line:sub(9):gmatch("%S+") do clients[#clients + 1] = name end
        elseif line ~= "" and line:sub(1, 1) ~= "#" then
            local home, section, part, saved, control, ids = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
            assert(home, "bad fixture line " .. line)
            for id in ids:gmatch("%d+") do
                if clients[tonumber(id)] == client then
                    want[part .. "\t" .. saved .. "\t" .. control], wanted = home .. "/" .. section, wanted + 1
                end
            end
        end
    end
    fixture:close()
end
assert(wanted > 300, client .. ": the checked step list has " .. wanted .. " rows")
local shown, seen, checked = {}, {}, 0
for _, home in ipairs(ui.homes) do
    for _, item in ipairs(Homes.Settings(ui, home)) do
        shown[item.setting] = (shown[item.setting] or 0) + 1
        assert(item.section.home == home, tostring(item.setting.savedKey) .. " is listed by a step it is not in")
    end
end
for _, part in ipairs(adapter.Parts(ALL)) do
    for _, s in ipairs(part.settings) do
        local id = part.key .. "\t" .. Clean(s.savedKey) .. "\t" .. Clean(s.control)
        local name = id:gsub("\t", " | ")
        local section = Homes.SectionOf(ui.homes, part, s)
        assert(section and section.home.step, client .. ": " .. name .. " is in no step")
        local where = section.home.key .. "/" .. section.name
        assert(want[id], client .. ": " .. name .. " (" .. where .. ") is not in the checked step list")
        assert(where == want[id], client .. ": " .. name .. " is in " .. where .. ", the step list says " .. want[id])
        assert(not seen[id], client .. ": two settings are " .. name)
        if not s.editorTwin and adapter.IsAvailable(s, ALL) then
            assert(shown[s] == 1, client .. ": " .. name .. " is shown " .. tostring(shown[s]) .. " times")
        end
        seen[id], checked = true, checked + 1
    end
end
for id, place in pairs(want) do assert(seen[id], client .. ": " .. id:gsub("\t", " | ") .. " (" .. place .. ") is not offered any more") end

------------------------------------------------------------------ the moved rows: on their frame page, same saved key
local FOCUS_KICK = "menu2.opt.castbar.global.focus.kick."
local APPEARANCE = "menu2.auras3_styling.auras.style.appearance."
local moved = {
    { FOCUS_KICK .. "enable.focus.kick.icon", "general.enableFocusKickIcon", "focus" },
    { FOCUS_KICK .. "focus.kick.icon.height", "general.focusKickIconHeight", "focus" },
    { FOCUS_KICK .. "focus.kick.icon.width", "general.focusKickIconWidth", "focus" },
    { FOCUS_KICK .. "focus.kick.icon.offset.x", "general.focusKickIconOffsetX", "focus" },
    { FOCUS_KICK .. "focus.kick.icon.offset.y", "general.focusKickIconOffsetY", "focus" },
    { FOCUS_KICK .. "focus.kick.show.castbar", "general.focusKickShowCastbar", "focus" },
    { FOCUS_KICK .. "reset.position", "general.focusKickIconOffsetX", "focus" },
    { FOCUS_KICK .. "text", "general.focusKickTextSize", "focus" },
    { APPEARANCE .. "native-flow.weapon-enchants", "auras3.shared.showWeaponEnchants", "player", "Buffs/Set up" },
    { APPEARANCE .. "blizzard-aura-frames.hide-buffs", "auras3.shared.hideBlizzardBuffFrame", "player", "Buffs/Set up" },
    { APPEARANCE .. "blizzard-aura-frames.hide-debuffs", "auras3.shared.hideBlizzardDebuffFrame", "player", "Debuffs/Set up" },
}
local cooldown = M.UnitPage.CooldownAnchorSupported()
if cooldown then
    for _, scope in ipairs(M.EditorShell.Module("unitframes").registry.Scopes()) do
        if scope ~= ALL and M.SupportsFrameScope(scope) then
            moved[#moved + 1] = { "menu2.uf_" .. scope .. ".unit.anchoring.cooldown_manager", "general.anchorToCooldown", scope,
                "Whole frame/Position" }
        end
    end
end
local unitUI, landed = nil, 0
local function Find(editor, control)
    for _, part in ipairs(editor.parts) do
        for _, s in ipairs(part.settings) do
            if s.control == control then return part, s end
        end
    end
end
for _, row in ipairs(moved) do
    local control, saved, scope, place = row[1], row[2], row[3], row[4]
    if M.SupportsFrameScope(scope) then
        unitUI = assert(M.EditorPilot.Open(scope), scope .. " did not open")
        mw:RunTimers()
        local part, s = Find(unitUI, control)
        assert(s, client .. " " .. scope .. ": " .. control .. " is not on its new page")
        assert(s.savedKey == saved, scope .. ": " .. control .. " writes " .. tostring(s.savedKey) .. ", not " .. saved)
        if place then
            local section = assert(Homes.SectionOf(unitUI.homes, part, s), scope .. ": " .. control .. " is in no home")
            assert(section.home.key .. "/" .. section.name == place, scope .. ": " .. control .. " is in " .. section.home.key .. "/"
                .. section.name .. ", not " .. place)
        end
        assert(unitUI:Reveal(scope, part.key, s), scope .. ": " .. control .. " cannot be revealed")
        mw:RunTimers()
        landed = landed + 1
    end
end
assert(landed >= 3, client .. ": only " .. landed .. " moved rows were found")

------------------------------------------------------------------ search results land on the new page; ResultHome names it
local function Lands(page, exact, scope, home)
    assert(Routes.ResultHome(page, exact) == home, exact.controlId .. ": ResultHome says " .. tostring(Routes.ResultHome(page, exact)))
    assert(M.EditorPilot.RevealResult(page, exact), exact.controlId .. ": the search result did not land")
    mw:RunTimers()
    local editor = M.cache.uf_editor.editorUI
    assert(M.activeKey == "uf_editor" and editor.scope == scope, exact.controlId .. ": the search result landed on "
        .. tostring(M.activeKey) .. " " .. tostring(editor.scope))
    assert(editor.inspectedSetting and editor.inspectedSetting.savedKey == exact.settingKey,
        exact.controlId .. ": the search result shows " .. tostring(editor.inspectedSetting and editor.inspectedSetting.savedKey))
end
if M.SupportsFrameScope("focus") then
    Lands("opt_castbar", { controlId = FOCUS_KICK .. "enable.focus.kick.icon", settingKey = "general.enableFocusKickIcon" },
        "focus", "focus")
    Lands("opt_castbar", { controlId = FOCUS_KICK .. "text", settingKey = "general.focusKickTextSize" }, "focus", "focus")
    -- The tracker's preview and text buttons went with its settings: Focus's Focus kick part offers them, All frames none.
    local function Labels(editor, part)
        local found = {}
        for _, action in ipairs(editor.mod.adapter.Actions(assert(editor.partByKey[part], part), editor.scope, editor, "Castbar") or {}) do
            found[action.control or action.label] = true
        end
        return found
    end
    local focus = Labels(M.EditorPilot.Open("focus"), "Focus kick")
    assert(focus[FOCUS_KICK .. "preview"] and focus["Focus interrupt tracker text"], "Focus kick lost its preview or text button")
    local shared = Labels(assert(M.EditorPilot.Open(ALL)), "Interrupt and latency")
    assert(not shared[FOCUS_KICK .. "preview"] and not shared["Focus interrupt tracker text"], "All frames keeps a Focus kick button")
    -- This test window has no width, so the button strip waits for a layout (search routing counts "layout" as revealed).
    local revealed, why = M.EditorPilot.RevealResult("opt_castbar", { controlId = FOCUS_KICK .. "preview" })
    assert(revealed or why == "layout", "the preview's result did not land")
    mw:RunTimers()
    assert(M.cache.uf_editor.editorUI.scope == "focus" and M.cache.uf_editor.editorUI.inspectedKey == "Focus kick",
        "the preview's result did not open Focus kick")
else
    assert(Routes.ResultHome("opt_castbar", { controlId = FOCUS_KICK .. "text" }) == nil, "ResultHome names a frame this client lacks")
end
Lands("auras3_styling", { controlId = APPEARANCE .. "blizzard-aura-frames.hide-buffs", settingKey = "auras3.shared.hideBlizzardBuffFrame" },
    "player", "player")
Lands("auras3_styling", { controlId = APPEARANCE .. "native-flow.weapon-enchants", settingKey = "auras3.shared.showWeaponEnchants" },
    "player", "player")
Lands("auras3_debuffs", { controlId = "menu2.auras3_debuffs.auras.style.appearance.blizzard-aura-frames.hide-debuffs",
    settingKey = "auras3.shared.hideBlizzardDebuffFrame" }, "player", "player")
-- The Cooldown Manager anchor is on every unit frame, no one page: ResultHome names none. A result of the catalog's alias pages, or one
-- that names no frame, opens Player's Whole frame > Position; from that frame's own page it stays there; a frame's own row stays.
local function Anchor(exact)
    return exact.controlId .. ": the result is not in Whole frame > Position"
end
for _, unit in ipairs({ "arena", "boss", "pet" }) do
    local exact = { controlId = "menu2.uf_" .. unit .. ".unit.anchoring.cooldown_manager", settingKey = "general.anchorToCooldown" }
    assert(Routes.ResultHome("uf_" .. unit, exact) == nil, exact.controlId .. ": ResultHome names one frame")
    if cooldown and M.SupportsFrameScope(unit) then
        assert(M.Open("home"))
        Lands("uf_" .. unit, exact, "player", nil)
        assert(M.cache.uf_editor.editorUI.homeKey == "Whole frame", Anchor(exact))
        assert(M.EditorPilot.Open(unit))
        mw:RunTimers()
        Lands("uf_" .. unit, exact, unit, nil)
        assert(M.cache.uf_editor.editorUI.homeKey == "Whole frame", Anchor(exact))
    end
end
if cooldown then
    assert(M.Open("home"))
    Lands("uf_target", { controlId = "menu2.uf_target.unit.anchoring.cooldown_manager", settingKey = "general.anchorToCooldown" },
        "target", nil)
    local exact = { controlId = "", settingKey = "general.anchorToCooldown" }
    Lands("frame_defaults", exact, "player", nil)
    assert(M.cache.uf_editor.editorUI.homeKey == "Whole frame", "a result with no frame is not in Player's Whole frame")
end
-- The timer bars are Player's; a row that stays on All frames has no frame.
assert(Routes.ResultHome("opt_castbar", { controlId = "menu2.opt.castbar.global.timers.breath.enabled" }) == "player",
    "ResultHome does not send a timer to Player")
assert(Routes.ResultHome("opt_castbar", { controlId = "", settingKey = "general.castbarTimers.breath.enabled" }) == "player",
    "ResultHome does not send a timer's saved key to Player")
local stays = { controlId = "menu2.opt.bars.global.absorb.positive.anchor", settingKey = "general.absorbAnchorMode" }
assert(Routes.ResultHome("opt_bars", stays) == nil, "ResultHome moves an All frames row")

------------------------------------------------------------------ the steps: foot, list click, done marks
ui = assert(M.EditorPilot.Open(ALL))
-- Tall enough that one paint builds every row of a step, its foot included.
ui.inspectorPanel:SetSize(380, 60000)
mw:RunTimers()
assert(ui.homeKey == "Bar color", "All frames came back on " .. tostring(ui.homeKey))
-- The shared colors of the former Whole frame palette are on the Bar color step's dots: the class color and bar background tint with
-- the Color section's, the power color with the Power bar section's (its power background is a row there, the default font color one
-- in Font).
do
    ui:Paint()
    mw:RunTimers()
    local function Offers(partKey, refs)
        local want = M.ResolveContextColorReferences(refs, { healthMode = "GLOBAL", scope = "shared" })
        assert(want[1], partKey .. ": no shared color to look for")
        for _, button in ipairs(ui.homeDotButtons or {}) do
            if button:IsVisible() and button.dots.part.key == partKey then
                local ids = {}
                for _, source in ipairs(button.dots.sources) do
                    for _, target in ipairs(source.targets and source.targets() or {}) do ids[target._msuf2ContextColorId or ""] = true end
                end
                for _, target in ipairs(want) do if not ids[target._msuf2ContextColorId] then return false end end
                return true
            end
        end
    end
    assert(Offers("Health", { "health.current", "health.background.current" }), "the Bar color dots lost the class color or bar tint")
    assert(Offers("Power", { "power.current" }), "the Power bar dots lost the power color")
end
local function Foot(key)
    ui:Paint()
    mw:RunTimers()
    local last = ui.entries[#ui.entries]
    assert(last and last.custom and last.custom.key == "steps:" .. key, key .. ": the step does not end with its foot")
    return assert(ui.currentRows.widgets["steps:" .. key], key .. ": the foot was not built")
end
local function ListRow(key)
    for _, row in ipairs(ui.listRows) do
        if row:IsShown() and row.hit and row.hit.home == ui.homes.byKey[key] and not row.hit.setting then return row end
    end
    error(key .. ": no list row")
end
local function Click(button)
    assert(button and button:IsVisible(), "the button is not shown")
    World.FireScript(button, "OnClick", "LeftButton")
    mw:RunTimers()
end
for _, key in ipairs(STEPS) do assert(not Steps.IsDone(key), key .. " is done before it was opened") end
local foot = Foot("Bar color")
assert(not foot.back and foot.ahead:GetText() == "Texture ›", "step 1's foot reads " .. tostring(foot.ahead and foot.ahead:GetText()))
Click(foot.ahead)
assert(ui.homeKey == "Texture" and Steps.IsDone("Bar color") and not Steps.IsDone("Texture"), "next did not check step 1: on "
    .. tostring(ui.homeKey))
Click(ListRow("Font"))
assert(ui.homeKey == "Font" and Steps.IsDone("Texture") and not Steps.IsDone("Font"), "a list click did not check step 2")
foot = Foot("Font")
assert(foot.back:GetText() == "‹ Texture" and foot.ahead:GetText() == "Border and shape ›", "step 3's foot is wrong")
Click(foot.back)
assert(ui.homeKey == "Texture" and Steps.IsDone("Font"), "back did not check step 3")
assert(Homes.Open(ui, "Absorbs and effects"))
mw:RunTimers()
foot = Foot("Absorbs and effects")
-- Absorbs, the step's open section, leads with its one enable row as its switch (Positive absorbs); the switch writes that row's key.
local absorbs
for _, entry in ipairs(ui.entries) do
    if entry.section and entry.homeSection.name == "Absorbs" then absorbs = entry end
end
assert(absorbs and absorbs.expanded and absorbs.switch and absorbs.switch.savedKey == "general.absorbTextMode", "Absorbs has no switch")
local check = (ui.currentRows.disclosures[absorbs.heading] or {}).presence
assert(check and check:IsShown() and check:IsEnabled(), "the Absorbs switch is not shown")
local read, spec = M.UnitEditorRows.ReadPresence, M.EditorSpecs.ScopeOf(ui, absorbs.switch)
local before = read(absorbs.switch, spec)
World.FireScript(check, "OnClick", "LeftButton")
mw:RunTimers()
assert(read(absorbs.switch, spec) == not before, "the Absorbs switch did not write")
assert(M.UnitEditorRows.SetPresence(absorbs.switch, spec, before) and read(absorbs.switch, spec) == before)
mw:RunTimers()
assert(foot.back:GetText() == "‹ Status icons" and not foot.ahead, "the last step's foot is wrong")
assert(Steps.IsDone("Texture") and not Steps.IsDone("Absorbs and effects"))
ui:Paint()
for index, key in ipairs(STEPS) do
    local row, done = ListRow(key), Steps.IsDone(key)
    assert((row.stepCheck and row.stepCheck:IsShown() or false) == done and row.stepNumber:IsShown() == not done,
        key .. ": its row does not show " .. (done and "the check" or "its number"))
    -- The name stands after the number (8 + 20 wide) and the step's symbol (34 wide), so the names stand in line; it ends 36 before
    -- the row's end, where the step's own count goes.
    local point, relative, relativePoint, x = row._msuf2Label:GetPoint(1)
    assert(point == "LEFT" and relative == row and relativePoint == "LEFT" and x == 68, key .. ": its name has no symbol place")
    assert(x + row._msuf2Label:GetWidth() <= ui.listWidth - 36 + 0.01, key .. ": its name runs into the count's place")
    assert(row.stepNumber:GetText() == tostring(index), key .. ": its row reads " .. tostring(row.stepNumber:GetText()))
end
-- What was done is the character's menu state, never the profile.
local state, mine = M.SavePersistentMenuState(), false
for _, charDB in pairs(mw.env.MSUF_GlobalDB.char) do mine = mine or charDB.menu2State == state end
assert(mine and state.allFramesSteps and state.allFramesSteps["Bar color"] == true, "the done steps are not in the character's menu state")
local function InProfile(t, visited)
    if visited[t] then return false end
    visited[t] = true
    for key, value in pairs(t) do
        if key == "allFramesSteps" or type(value) == "table" and InProfile(value, visited) then return true end
    end
    return false
end
assert(not InProfile(mw.env.MSUF_DB, {}), "the done steps were written to the profile")
-- The menu state checks it like its other tables: a saved value that is no table comes back as one.
local done = state.allFramesSteps
state.allFramesSteps = "broken"
assert(type(M.EnsurePersistentMenuState().allFramesSteps) == "table" and M.allFramesSteps == state.allFramesSteps,
    "the menu state does not check allFramesSteps")
state.allFramesSteps, M.allFramesSteps = done, done

-- What the blocks below open and leave is checked; the steps keep the done marks they had (the column orders check Castbar).
local wasDone = {}
for _, key in ipairs(STEPS) do wasDone[key] = Steps.IsDone(key) end
local flashed, flash = nil, M.Theme.PlayNeonFlash
M.Theme.PlayNeonFlash = function(widget) flashed = widget end
local function Refresh()
    M.ApplyService.NoteWrite()
    ui:RefreshSelection()
    mw:RunTimers()
end
-- The test world's IsVisible is the frame's own shown flag: shown means shown up to the top.
local function Seen(frame)
    while frame do
        if not frame:IsShown() then return false end
        frame = frame:GetParent()
    end
    return true
end

------------------------------------------------------------------ every step row shows its symbol between its number and its name
-- One symbol set for every parts list (PartSymbols): the steps', the frame pages', another addon's through the public MSUF2 table.
local Symbols = M.PartSymbols
assert(Symbols and mw.env.MSUF2 == M, "the part symbols are not on the public menu table")
do
    local scratch = mw.env.CreateFrame("Frame", nil, mw.env.UIParent)
    local function Drawn()
        local count = 0
        for _, piece in ipairs(scratch._msuf2SymbolPieces or {}) do
            if piece:IsShown() then
                count = count + 1
                local _, relative, relativePoint, x = piece:GetPoint(1)
                assert(relative == scratch and relativePoint == "LEFT" and x > 0 and x < 40, "a piece of a symbol is out of place")
            end
        end
        local text = scratch._msuf2SymbolText
        return count, text and text:IsShown() and (text:GetText() or "") ~= "" or false
    end
    for _, key in ipairs({ "Health bar", "Power bar", "Portrait", "Name", "Health text", "Power text", "Buffs", "Debuffs", "Dispel",
        "Castbar", "Class resource", "Status icons", "Whole frame", "Whole group", "Sorting", "Borders and highlights", "Member targets" }) do
        assert(Symbols.Paint(scratch, key, 20) == true and scratch._msuf2Symbol == key, key .. " has no symbol")
        local count, written = Drawn()
        assert((count > 0) ~= written, key .. ": its symbol is not drawn")
    end
    -- A row keeps its textures: another key repaints them, none hides them.
    assert(#scratch._msuf2SymbolPieces <= 6, "the symbols made " .. #scratch._msuf2SymbolPieces .. " textures on one row")
    assert(Symbols.Paint(scratch, "No such part", 20) == false and scratch._msuf2Symbol == nil, "an unknown part has a symbol")
    local count, written = Drawn()
    assert(count == 0 and not written, "an unknown part keeps the symbol before it")
end
ui:Paint()
for _, key in ipairs(STEPS) do
    -- The step's symbol is the list's frame of that step (PartSymbols.PaintListRow), on its row at the row's left.
    local row, drawn = ListRow(key), 0
    local holder = row.symbolHolder
    assert(holder and holder:IsShown() and holder:GetParent() == row and select(2, holder:GetPoint(1)) == row,
        key .. ": its symbol is not on its row")
    for _, piece in ipairs(holder._msuf2SymbolPieces or {}) do
        if piece:IsShown() then
            drawn = drawn + 1
            local _, relative, relativePoint, x = piece:GetPoint(1)
            assert(relative == holder and relativePoint == "LEFT" and x > 28 and x < 62, key .. ": a piece of its symbol is out of place")
        end
    end
    local text = holder._msuf2SymbolText
    local written = text and text:IsShown() and (text:GetText() or "") ~= "" or false
    assert(row._msuf2Symbol == key and holder._msuf2Symbol == key and (drawn > 0) ~= written, key .. ": its row shows no symbol")
    -- A pooled row that shows no step drops the symbol and gives its name the room back; the step brings both back. The list paints
    -- a row's home and then its symbol (EditorShellPanels' PaintListRow).
    local label, room, hit = row._msuf2Label, row.labelRoom, row.hit
    local function Paint(entry)
        Homes.PaintListRow(ui, row, entry)
        Symbols.PaintListRow(ui, row, entry)
    end
    Paint({ part = hit.part })
    assert(row.symbolHolder == nil and row._msuf2Symbol == nil and not holder:IsShown(), key .. ": a row without a step keeps a symbol")
    assert(label:GetWidth() == room, key .. ": a row without a step keeps the symbol's place")
    Paint(hit)
    assert(row.symbolHolder == holder and holder:IsShown() and row._msuf2Symbol == key and label:GetWidth() == room - 60,
        key .. ": the step did not come back on its row")
end

------------------------------------------------------------------ the sections drawn as tiles (PLAN-B section 1)
local function Group(home, name, style)
    assert(Homes.Open(ui, home))
    mw:RunTimers()
    ui:Paint()
    mw:RunTimers()
    local section = ui.homes.byKey[home].byName[name]
    assert(section and section.style == style, home .. "/" .. name .. " is not drawn as " .. style .. " tiles")
    for _, entry in ipairs(ui.entries) do
        local custom = entry.custom
        if custom and custom.key:find("tiles:" .. section.id .. ":", 1, true) == 1 then
            local holder = assert(ui.currentRows.widgets[custom.key], home .. "/" .. name .. ": its tiles were not built")
            assert(holder.style == style and Seen(holder), home .. "/" .. name .. ": its tiles are not shown")
            return holder
        end
    end
    error(home .. "/" .. name .. " lists its settings as rows")
end
local function Widget(control, what)
    local widget = ui.unitEditorWidgets and ui.unitEditorWidgets[control]
    assert(widget and widget._msuf2TileFace and Seen(widget), what .. " is no tile")
    return widget
end
-- Bar color: the bar modes as the six picture tiles; the dark tone only for Dark. The tiles have no title: a frame's own mode puts
-- no words on them (owner, 2026-12-18: the modes count as own values).
do
    Group("Bar color", "Color", "color")
    local modes = Widget("menu2.opt.colors.advanced.appearance.bar.mode", "Bar mode")
    local names = {}
    for i, tile in ipairs(modes.buttons) do names[i] = tile:GetText() end
    assert(table.concat(names, ", ") == "Class color, One color, Dark, By health, Green to red, Class to red",
        "the bar mode tiles are " .. table.concat(names, ", "))
    local tone = ui.unitEditorWidgets["menu2.opt.colors.advanced.appearance.dark.mode.tone"]
    assert(tone and (Seen(tone) == (modes:GetValue() == "dark")), "the dark tone does not follow the Dark tile")
    -- A frame whose own mode is Dark uses the shared tone: it stays under another shared mode (Model_Colors_Frames' DarkToneUsed).
    local db = M.EnsureDB()
    local shared, own = db.general.barMode, db.target.healthColorMode
    db.general.barMode = "class"
    Refresh()
    assert(modes:GetValue() == "class" and not Seen(tone), "the dark tone shows under Class color")
    db.target.healthColorMode = "DARK"
    Refresh()
    assert(Seen(tone) and tone:IsEnabled(), "the dark tone a Dark frame uses is hidden")
    assert(modes._msuf2Title and not Seen(modes._msuf2Title), "the bar mode tiles show a title")
    db.general.barMode, db.target.healthColorMode = shared, own
    Refresh()
    assert(Seen(tone) == (modes:GetValue() == "dark"), "the dark tone stays without a Dark frame")
end
-- Texture: the bar texture as its tall field, drawn with the shared texture All frames sets.
do
    Group("Texture", "Health bar", "texture")
    local field = ui.unitEditorWidgets["menu2.opt.bars.global.textures.foreground"]
    local bars = field and Seen(field) and field._msuf2TileBars
    assert(bars and bars.fill:GetTexture() == mw.core.Media.GetBarTexture(), "the bar texture field does not show the shared texture")
end
-- Texts: the three switches as chips.
do
    Group("Texts", "Show", "chips")
    for _, control in ipairs({ "show.name", "show.hp", "show.power.text" }) do
        local chip = Widget("menu2.frame.defaults.shared." .. control, control)
        assert(chip._msuf2ControlKind == "toggle", control .. " is no switch chip")
    end
end
-- Castbar: the frames the interrupt-ready mark shows on as chips (the section opens where a search lands).
do
    local part = ui.partByKey["Interrupt and latency"]
    local target
    for _, s in ipairs(part.settings) do if s.savedKey == "general.kickReadyShowTarget" then target = s end end
    assert(ui:Reveal(ALL, part.key, target))
    mw:RunTimers()
    ui:Paint()
    mw:RunTimers()
    Group("Castbar", "Interrupt ready on", "chips")
    local chips = 0
    for _, s in ipairs(part.settings) do
        if (s.savedKey or ""):find("^general%.kickReadyShow") and adapter.IsAvailable(s, ALL) then
            assert(Widget(s.control, s.savedKey)._msuf2ControlKind == "toggle")
            chips = chips + 1
        end
    end
    assert(chips >= 1, "Interrupt ready on has no chips")
end

------------------------------------------------------------------ Portrait: Off / 2D / 3D / Class as one tile row, the shapes as pictures
local portrait = ui.partByKey.Portrait
local fields = {}
for _, s in ipairs(portrait.settings) do fields[s.id or s.control] = s end
local pick, mode, render, shape = fields.portraitPick, fields.portraitMode, fields.portraitRender, fields.portraitShape
assert(pick and pick.control == "menu2.frame.defaults.shared.portrait.pick" and not pick.editorTwin, "Portrait has no tile row")
-- Show portrait and Portrait type stay settings (search, reasons, routes, the part reset), shown as the tiles.
assert(mode.editorTwin == pick and mode.revealAs == pick and render.editorTwin == pick and render.revealAs == pick,
    "the portrait switch and type do not stand for the tiles")
local picture = Group("Portrait", "Picture", "pick")
local tiles = Widget(pick.key, "The portrait")
local byValue, names = {}, {}
for i, tile in ipairs(tiles.buttons) do byValue[tile._msuf2Value], names[i] = tile, tile:GetText() end
assert(table.concat(names, ", ") == "Off, 2D, 3D, Class", "the portrait tiles are " .. table.concat(names, ", "))
assert(byValue["2D"].portraitPieces[1]:IsShown() and #byValue.OFF.portraitPieces < #byValue["2D"].portraitPieces,
    "the portrait tiles show no frame, or Off shows a portrait")
assert(ui.unitEditorWidgets[mode.key] == tiles and ui.unitEditorWidgets[render.key] == tiles, "the old rows do not lead to the tiles")
for _, entry in ipairs(ui.entries) do
    local keys = entry.custom and entry.custom.keys or {}
    assert(entry.setting ~= mode and entry.setting ~= render and not keys[mode.key] and not keys[render.key],
        "the old portrait rows are still listed")
end
local size = picture.widgets[fields.portraitSizeOverride.key]
assert(size and Seen(size) and not size._msuf2TileFace, "the portrait size is no row under the tiles")
-- The tile marked is the saved state: a hidden portrait whatever its type, a shown one by its type, an unknown type as 2D.
local db = M.EnsureDB()
local savedDefaults, savedTarget = db.general.frameDefaults, db.target.portraitMode
local function Marked(want, what)
    Refresh()
    for value, tile in pairs(byValue) do
        assert((tile._msuf2Active == true) == (value == want), what .. ": the " .. value .. " tile is "
            .. (tile._msuf2Active and "" or "not ") .. "marked")
    end
end
db.general.frameDefaults = nil
Marked("OFF", "a fresh profile")
db.general.frameDefaults = { portraitMode = false, portraitRender = "3D" }
Marked("OFF", "a hidden 3D portrait")
db.general.frameDefaults = { portraitMode = true, portraitRender = "CLASS" }
Marked("CLASS", "a class portrait")
db.general.frameDefaults = { portraitMode = true, portraitRender = "WHATEVER" }
Marked("2D", "an unknown portrait type")
-- Frames that differ: the tile is the shared value, the section's own chips name the frames that differ (no line under the tiles).
db.general.frameDefaults, db.target.portraitMode = { portraitMode = true, portraitRender = "3D" }, "OFF"
Marked("3D", "a 3D portrait that Target hides")
local note = tiles:GetParent().needsLine
assert(not (note and Seen(note)), "the portrait tiles keep a line under them")
local own, named = ui.currentRows.widgets["ownframes:Portrait//Picture"], {}
for _, chip in ipairs(own and own.chips or {}) do if Seen(chip) then named[chip.scope] = true end end
assert(own and Seen(own) and named.target, "the portrait's own chips do not name Target, which hides its portrait")
-- Each tile writes both saved settings in one undo step.
db.general.frameDefaults, db.target.portraitMode = { portraitMode = false, portraitRender = "2D" }, savedTarget
Refresh()
M.SyncExternalHistoryState()
local undo = M.GetHistoryState().undoCount
byValue["3D"]:Click("LeftButton")
mw:RunTimers()
local values = M.EnsureDB().general.frameDefaults
assert(values.portraitMode == true and values.portraitRender == "3D", "the 3D tile did not show a 3D portrait")
assert(M.GetHistoryState().undoCount == undo + 1, "the 3D tile took " .. (M.GetHistoryState().undoCount - undo) .. " undo steps")
assert(M.Undo())
mw:RunTimers()
values = M.EnsureDB().general.frameDefaults
assert(values.portraitMode == false and values.portraitRender == "2D", "one undo did not bring the portrait back")
for _, case in ipairs({ { "CLASS", true, "CLASS" }, { "2D", true, "2D" }, { "OFF", false, "2D" } }) do
    byValue[case[1]]:Click("LeftButton")
    mw:RunTimers()
    values = M.EnsureDB().general.frameDefaults
    assert(values.portraitMode == case[2] and values.portraitRender == case[3] and byValue[case[1]]._msuf2Active,
        "the " .. case[1] .. " tile wrote " .. tostring(values.portraitMode) .. " " .. tostring(values.portraitRender))
end
-- The shapes: four pictures, the saved one marked, their names as the tiles' tips.
do
    local holder = Group("Portrait", "Shape", "pick")
    local shapes = Widget(shape.key, "The portrait shape")
    local masks = mw.core.UFVisuals.PORTRAIT_MASKS
    names = {}
    for i, tile in ipairs(shapes.buttons) do
        local art = tile.shapePieces and tile.shapePieces[1]
        names[i] = tile._msuf2Value
        assert(art and art:IsShown() and art:GetTexture() == masks[tile._msuf2Value] and not tile._msuf2Label:IsShown(),
            tostring(tile._msuf2Value) .. ": the shape tile is no picture")
        assert((tile._msuf2Active == true) == (tile._msuf2Value == (values.portraitShape or "SQUARE")), "the saved shape is not marked")
    end
    assert(holder and table.concat(names, " ") == "SQUARE CIRCLE ROUNDED DIAMOND", "the shapes are " .. table.concat(names, " "))
end
db = M.EnsureDB()
db.general.frameDefaults, db.target.portraitMode = savedDefaults, savedTarget
Refresh()

------------------------------------------------------------------ a search result or a route to the old portrait rows lands on the tiles
for _, field in ipairs({ mode, render }) do
    local exact = { controlId = field.control, settingKey = field.savedKey }
    assert(Routes.ResultHome("frame_defaults", exact) == nil, field.control .. ": ResultHome sends it off All frames")
    assert(Homes.Open(ui, "Bar color"))
    mw:RunTimers()
    flashed = nil
    assert(M.EditorPilot.RevealResult("frame_defaults", exact), field.control .. ": the search result did not land")
    mw:RunTimers()
    assert(M.activeKey == "frame_defaults" and ui.scope == ALL and ui.homeKey == "Portrait" and ui.inspectedSetting == pick,
        field.control .. ": the search result landed on " .. tostring(ui.homeKey) .. " " .. tostring(ui.inspectedSetting and ui.inspectedSetting.control))
    tiles = ui.unitEditorWidgets[pick.key]
    assert(tiles and Seen(tiles) and flashed == tiles, field.control .. ": the search result did not flash the tiles")
    assert(Homes.Open(ui, "Bar color"))
    mw:RunTimers()
    assert(ui:Reveal(ALL, "Portrait", field), field.control .. ": cannot be revealed")
    mw:RunTimers()
    assert(ui.homeKey == "Portrait" and ui.unitEditorWidgets[field.key] == ui.unitEditorWidgets[pick.key]
        and Seen(ui.unitEditorWidgets[field.key]), field.control .. ": a route does not land on the tiles")
end
M.Theme.PlayNeonFlash = flash
local doneNow = Homes.StateTable("allFramesSteps")
for _, key in ipairs(STEPS) do doneNow[key] = wasDone[key] or nil end

------------------------------------------------------------------ the six column orders and the stacked layout keep the step
local view = M.GetPersistentMenuStateTable("editorView")
local savedOrder = view.order
assert(Homes.Open(ui, "Castbar"))
mw:RunTimers()
ui.inspectorPanel:SetSize(380, 300)
-- The test world has no scroll range of its own: the real one is what the settings column holds beyond its height.
function ui.inspectorPanel:GetVerticalScrollRange() return math.max(0, ui.inspectorChild:GetHeight() - self:GetHeight()) end
ui:Paint()
ui.inspectorPanel:_msuf2RefreshScrollBar()
ui.inspectorPanel:SetVerticalScroll(40)
assert(ui.inspectorPanel:GetVerticalScroll() == 40, "the Castbar step cannot scroll")
local function Shown(what)
    assert(ui.homeKey == "Castbar", what .. ": the Castbar step was left")
    assert(ui.elementPanel:IsShown() and ui.inspector:IsShown() and ui.previewColumn:IsShown(), what .. ": a column is hidden")
    -- The foot is the step's last row: a tall column builds it, then the short one and its scroll come back.
    local panel = ui.inspectorPanel
    local width, height, at = panel:GetWidth(), panel:GetHeight(), panel:GetVerticalScroll()
    -- The client re-reads the scroll range on each resize (OnSizeChanged); the test world sends none.
    panel:SetSize(width, 60000)
    World.FireScript(panel, "OnSizeChanged", width, 60000)
    assert(Foot("Castbar"):GetWidth() == ui.inspectWidth, what .. ": the foot is not as wide as the settings column")
    panel:SetSize(width, height)
    World.FireScript(panel, "OnSizeChanged", width, height)
    panel:SetVerticalScroll(at)
    ui:Paint()
end
local layouts = 0
for _, order in ipairs({ "right", "center", "first", "settingsPreviewParts", "previewPartsSettings", "previewSettingsParts" }) do
    view.order = order
    ui:Layout()
    mw:RunTimers()
    assert(ui.columns.order == order and not ui.columns.stacked, "the order " .. order .. " was not laid out")
    assert(ui.inspectorPanel:GetVerticalScroll() == 40, "the order " .. order .. " lost the scroll")
    Shown(order)
    layouts = layouts + 1
end
local width, height = ui.body:GetWidth(), ui.body:GetHeight()
ui.body:SetSize(600, 900)
ui:Layout()
mw:RunTimers()
assert(ui.columns.stacked, "the narrow window is not stacked")
Shown("stacked")
ui.body:SetSize(width, height)
view.order = savedOrder
ui:Layout()
mw:RunTimers()
assert(not Steps.IsDone("Castbar"), "a layout change checked the open step")
-- Leaving the page with a step open checks it: for another page, and with the menu closed. The fixture sends the body's inherited
-- hide itself.
assert(mw:Select("home") and not M.cache.frame_defaults.wrapper:IsShown())
World.FireScript(ui.body, "OnHide")
assert(Steps.IsDone("Castbar"), "leaving the page did not check the open step")
ui = assert(M.EditorPilot.Open(ALL))
assert(Homes.Open(ui, "Border and shape"))
mw:RunTimers()
assert(not Steps.IsDone("Border and shape"))
M.frame:Hide()
World.FireScript(ui.body, "OnHide")
assert(Steps.IsDone("Border and shape"), "closing the menu did not check the open step")

------------------------------------------------------------------ the way to one frame opens the step's section there
assert(M.Open("home"))
local openDropdown, pick = M.Widgets.OpenDropdown
M.Widgets.OpenDropdown = function(_, _, _, onSelect) pick = onSelect return true end
for scope, page in pairs({ target = "uf_editor", party = "gf_editor" }) do
    ui = assert(M.EditorPilot.Open(ALL))
    assert(Homes.Open(ui, "Font"))
    mw:RunTimers()
    World.FireScript(ui.oneFrame, "OnClick", "LeftButton")
    pick(scope)
    mw:RunTimers()
    local one, open = M.cache[page].editorUI, {}
    assert(M.activeKey == page and one.scope == scope, "the Font step did not open " .. scope)
    one.body:SetSize(1250, 540)
    one.inspectorPanel:SetSize(380, 470)
    one:Layout()
    mw:RunTimers()
    for _, entry in ipairs(one.entries) do if entry.setting then open[entry.setting.control] = true end end
    for _, control in ipairs({ "font.family", "text.style.outline", "text.style.shadow.enabled" }) do
        assert(open["menu2.opt.fonts.global." .. control], "the Font step opened " .. scope .. ", " .. one.homeKey .. ", without " .. control)
    end
end
M.Widgets.OpenDropdown = openDropdown

print(("PASS all frames steps %s: %d steps, %d rows in their checked step, %d moved rows on their frame page, search and ResultHome,"
    .. " foot, list click and done marks in the menu state, step symbols, tile sections, portrait tiles (marks, writes, one undo,"
    .. " search and routes), %d column orders and the stacked layout"):format(client, #STEPS, checked, landed, layouts))
