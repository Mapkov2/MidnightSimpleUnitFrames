-- menu_editor_blocks_smoke.lua <repoRoot> <flavor>
--
-- Feature blocks of the unit editor (MSUF_Menu2_UnitEditorSections.lua, `blocks`): a switch that gates rows leads them with
-- nothing between, "All settings" lists every row once in block order, Basics keeps the short list, and a search hit on any
-- row lands on that row. Entry flags: { block = "head" } on the switch, { block = "row" } on a row it governs.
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
        local meta, units = getmetatable(env), { target=true, player=true }
        local index = meta.__index
        meta.__index = function(t, key)
            if units[key:match("^MSUF_(.+)$")] then return nil end
            return index(t, key)
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M = mw.M
assert(M.Open("home"))
mw:RunTimers()
World.FireScript(assert(M.navButtons.uf_player), "OnClick", "LeftButton")
mw:RunTimers()
local ui = assert(M.cache.uf_editor.editorUI)
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()

local function Name(s) return s.savedKey:match("([^.]+)$") end
-- The gradient arrows may be four rows or one pad row: a saved key ending in "Dir" plus a word is the pad, whatever the word.
local function Token(s) return (Name(s):gsub("Dir%u%l+$", "Dir")) end
-- The entries of a part as { token, block } in list order; a heading is "== name"; neighbouring pad tokens fold into one.
local function Tokens(part, mode)
    assert(ui:SelectPart(part, true, nil, mode), "cannot select " .. part)
    World.OpenSections(ui)
    local list, last = {}, nil
    for _, entry in ipairs(ui.entries) do
        local token = entry.setting and Token(entry.setting) or "== " .. entry.heading
        if token ~= last or not token:find("Dir$") then list[#list + 1] = { token = token, block = entry.block } end
        last = token
    end
    return list
end
local function Flat(list)
    local out = {}
    for _, item in ipairs(list) do out[#out + 1] = item.token .. (item.block and (":" .. item.block) or "") end
    return table.concat(out, " ")
end
local function Expect(list, expected, label)
    local got = Flat(list)
    assert(got == expected, label .. "\n  got      " .. got .. "\n  expected " .. expected)
end

-- Every part of every scope: a governed row has a head or a governed row above it (only the heading of its section may sit
-- between: the detached power bar), parts without blocks carry no flag, and a part whose rows are all blocked (Health, Absorb)
-- has no heading in Basics and lists each row once. Every heading of a full list is a section, which folds when it holds more
-- than one row (owner 2026-12-11; menu_editor_fold_motion_smoke.lua pins the rest); a heading of Basics is a plain label.
local blockParts = { Health = true, Power = true, ["Absorb and heal prediction"] = true, ["Texture layer"] = true,
    ["Texture 2"] = true, ["Texture 3"] = true, ["Name and texts"] = true, Opacity = true, ["Class resource"] = true }
local function CheckStructure(scope)
    for _, part in ipairs(ui.parts) do
        for _, mode in ipairs(part.utility and {} or { "basics", "all" }) do -- a utility part (Aura lists) has no entries
            assert(ui:SelectPart(part.key, true, nil, mode))
            World.OpenSections(ui)
            local where, seen, count, headed, headings = scope .. "/" .. part.key .. " " .. mode, {}, 0, false, {}
            -- Health lists every row in a block on the player; a scope with extra rows (the gradient colors) folds them as before.
            local whole = part.key == "Health" and scope == "player" or part.key == "Absorb and heal prediction"
            for _, entry in ipairs(ui.entries) do
                local s = entry.setting
                assert(entry.block == nil or blockParts[part.key] and (entry.block == "head" or entry.block == "row"),
                    where .. ": unexpected block flag")
                if s then
                    count = count + 1
                    assert(not seen[s], where .. ": a row is listed twice: " .. s.key)
                    seen[s] = true
                    assert(entry.block ~= "row" or headed, where .. ": a governed row has no head above it")
                    headed = entry.block ~= nil
                else
                    assert(not whole or mode == "all", where .. ": a block section sits in Basics")
                    headings[#headings + 1] = entry
                end
            end
            local full = ui.inspectorMode == "all"
            for _, heading in ipairs(headings) do
                assert((heading.section or false) == full and (heading.disclosure or false) == (full and (heading.count or 0) > 1),
                    ("%s: the heading %s %s"):format(where, heading.heading, heading.disclosure and "folds" or heading.section
                    and "is a section" or "is a label"))
            end
            if mode == "all" and whole and ui.allButton:IsShown() then
                local total = tonumber(ui.allButton._msuf2Label:GetText():match("%((%d+)%)$"))
                assert(count == total, ("%s lists %d rows, the tab says %d"):format(where, count, total))
            end
        end
    end
end

local scopes = {}
for _, tab in ipairs(ui.selector.values) do if tab.value ~= "all frames" then scopes[#scopes + 1] = tab.value end end
assert(#scopes > 0)
for _, scope in ipairs(scopes) do
    assert(M.Open("uf_" .. scope))
    mw:RunTimers()
    assert(ui.scope == scope)
    CheckStructure(scope)
end

assert(M.Open("uf_player"))
mw:RunTimers()
local function AfterHead(list, head)
    for i, item in ipairs(list) do
        if item.token == head then
            assert(item.block == "head", head .. " is not a block head")
            local rows = {}
            for j = i + 1, #list do
                if list[j].block ~= "row" then break end
                rows[#rows + 1] = (list[j].token:gsub("%d", ""))
            end
            return table.concat(rows, " ")
        end
    end
    error("missing head " .. head)
end
local function Same(got, expected, label) assert(got == expected, label .. ": " .. got .. " ~= " .. expected) end

-- Player > Health bar, as the look review draws it (section 4).
Expect(Tokens("Health", "basics"),
    "healthColorMode healthBarTexture verticalFillBars healthLossStyle enableGradient:head gradientStrength:row gradientDir:row", "Health Basics")
Expect(Tokens("Health", "all"),
    "== Color and fill healthColorMode healthBarTexture verticalFillBars slantedBarDirection == Health change healthLossStyle"
    .. " healthGainStyle healthEdgeStyle == Gradient and gloss enableGradient:head gradientStrength:row gradientDir:row"
    .. " healthGlossEnabled:head healthGlossStrength:row == Maximum-health loss tempMaxHealthEnabled:head tempMaxHealthTexture:row"
    .. " tempMaxHealthOpacity:row tempMaxHealthBackgroundOpacity:row tempMaxHealthColor:row == Frame Defaults hlOverride", "Health All settings")
-- Power: its gradient and gloss switch lead their rows; the detach switch stays in sight above the three sections of its rows.
-- Basics keeps its rows, with the detach switch as the head that closes the list (the detached rows wait in All settings).
local power = Tokens("Power", "all")
Same(AfterHead(power, "enablePowerGradient"), "powerGradientStrength powerGradientDir", "power gradient block")
Same(AfterHead(power, "powerGlossEnabled"), "powerGlossStrength", "power gloss block")
-- The shape has two rows (one saved key), so its section opens with it twice.
local detached = Flat(power)
assert(detached:find("powerBarDetached:head == Detached bar size detachedPowerBarShape:row detachedPowerBarShape:row"
    .. " detachedPowerBarSyncClassPower:row ", 1, true), "detach switch and its first section: " .. detached)
assert(detached:find(" == Detached bar visibility %S+:row ") and detached:find(" == Detached bar text %S+:row "),
    "the detached sections: " .. detached)
-- The rows of a folded section are not listed, and so not built.
assert(ui:SelectPart("Power", true, nil, "all"))
ui.currentRows.openDetails["Detached bar text"] = false
ui:RefreshSelection()
for _, entry in ipairs(ui.entries) do
    assert(not (entry.setting and Name(entry.setting) == "detachedPowerBarTextOnBar"), "a closed section lists its rows")
end
Expect(Tokens("Power", "basics"), "powerBarHeight playerPowerSource embedPowerBarIntoHealth powerBarDetached:head", "Power Basics")
Same(AfterHead(Tokens("Name and texts", "all"), "nameTextMouseover"), "nameTextMouseoverFadeIn nameTextMouseoverFadeOut", "name fade block")
-- Absorb and heal prediction: three switches, each with its own rows.
local absorb = Tokens("Absorb and heal prediction", "all")
Same(AfterHead(absorb, "absorbTextMode"), "absorbBarTexture absorbBarOpacity absorbAnchorMode absorbBarHeight absorbBarOffsetY"
    .. " overAbsorbOverlay fullHealthAbsorbStripe", "positive absorb block")
Same(AfterHead(absorb, "healAbsorbEnabled"), "healAbsorbBarTexture healAbsorbBarOpacity healAbsorbAnchorMode healAbsorbBarHeight"
    .. " healAbsorbBarOffsetY", "negative absorb block")
Same(AfterHead(absorb, "healPredEnabled"), "healPredAllHealers healPredictionBarTexture healPredictionBarOpacity healPredAnchorMode"
    .. " healPredictionBarHeight healPredictionBarOffsetY", "heal prediction block")
Expect(Tokens("Absorb and heal prediction", "basics"),
    "absorbTextMode:head healAbsorbEnabled:head healPredEnabled:head healPredAllHealers:row", "Absorb Basics")
-- Texture layers: the gradient switch leads its arrows in every slot.
for slot, part in ipairs({ "Texture layer", "Texture 2", "Texture 3" }) do
    if ui.partByKey[part] then
        local head = "texLayer" .. (slot > 1 and slot or "") .. "GradientEnabled"
        Same(AfterHead(Tokens(part, "all"), head), "texLayerGradientDir", part .. " gradient block")
    end
end

-- The left, right and down arrows are stub rows behind the pad's up arrow: hidden, but a reveal by their ids builds them.
for _, name in ipairs({ "Health", "Power", "Texture layer" }) do
    local shown = {}
    for _, item in ipairs(Tokens(name, "all")) do if item.token:find("Dir$") then shown[#shown + 1] = item.token end end
    assert(#shown == 1, name .. ": " .. #shown .. " gradient pad rows listed")
    local arrows = 0
    for _, entry in ipairs(ui.entries) do
        if entry.setting and entry.setting.savedKey:find("Dir%u%l+$") then arrows = arrows + 1 end
    end
    assert(arrows == 1, name .. ": " .. arrows .. " gradient arrow entries, expected the up arrow only")
    for _, s in ipairs(ui.partByKey[name].settings) do
        if s.control:find("gradient", 1, true) and s.control:match("%.(%a+)$") ~= "up" and s.savedKey:find("Dir%u%l+$") then
            assert(s.editorTwin, name .. ": " .. s.savedKey .. " is not a hidden stub")
        end
    end
end
-- Off blocks stay in the list, muted: the rows are the same while the gradient is off and on.
local function Row(part, field)
    for _, s in ipairs(ui.partByKey[part].settings) do if Name(s) == field then return s end end
    error("no row " .. field)
end
local function Write(row, value)
    local access = M.EditorSpecs.RowAccess(row, "player")
    local before = access.get()
    access.set(value)
    mw:RunTimers()
    assert(access.get() == value, "could not write " .. row.savedKey)
    return before
end
local ownLook = Row("Health", "hlOverride")
local ownBefore = Write(ownLook, false)
local gradient = Row("Health", "enableGradient")
local gradientBefore = Write(gradient, false)
local strength = Row("Health", "gradientStrength")
local function Muted()
    assert(ui:SelectPart("Health", true, nil, "basics"))
    ui:RefreshSelection()
    local widget = assert(ui.currentRows.controls[strength.key], "the strength row was not built")
    return widget._msuf2AppliedEnabled == false
end
local off = { Flat(Tokens("Health", "basics")), Flat(Tokens("Health", "all")), Muted() }
Write(gradient, true)
local on = { Flat(Tokens("Health", "basics")), Flat(Tokens("Health", "all")), Muted() }
assert(off[1] == on[1] and off[2] == on[2], "the gradient switch changed the rows of its block")
assert(off[3] and not on[3], "the strength row is not muted while the gradient is off, or stays muted while it is on")
Write(gradient, gradientBefore == true)
Write(ownLook, ownBefore == true)

-- A search hit on any row of a block part lands on that row, whichever tab it sits in.
for _, name in ipairs({ "Health", "Power", "Absorb and heal prediction", "Texture layer" }) do
    local part = assert(ui.partByKey[name])
    for _, s in ipairs(part.settings) do
        -- The part's own switch is the list row of the left pane; geometry and layer rows live in the preview.
        local listed = s ~= part.presence and not (s.layer or s.geometry or s.previewPlacement or s.previewSize)
        if listed and ui.mod.adapter.IsAvailable(s, "player") then
            assert(ui:Reveal("player", name, s), "reveal failed: " .. name .. "/" .. tostring(s.key))
            assert(ui.inspectedKey == name and ui.inspectedSetting == s, "reveal landed elsewhere: " .. tostring(s.key))
            local found
            for _, entry in ipairs(ui.entries) do found = found or entry.setting == s end
            assert(found, "revealed row is not in the list: " .. name .. "/" .. tostring(s.savedKey))
        end
    end
end

print("PASS feature blocks: order, Basics, muted off blocks and search landing: " .. client)
