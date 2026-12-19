-- menu_editor_frame_off_smoke.lua <repoRoot> <flavor>
--
-- Owner 2026-12-06: "When something is off, like a frame: really everything is greyed out except the on/off button, and apart from
-- on/off you cannot turn anything on. When someone clicks on anything, they are pointed to the on/off button in that menu."
-- A unit scope (Pet Target) and a group scope (Party), each turned off by clicking its Whole frame / Whole group list switch:
-- 1. Every part switch of the list but the whole switch is greyed, and so is every row of every part (the shared-page rows too:
--    bars, fonts, castbar and colors rows, the override switches, tools and buttons), its label in the list reads muted, and so is
--    every action button of the inspector (colors, lists, Turn on) but the Turn on of the frame itself; no part offers a Reset.
-- 2. Nothing writes: the command of every greyed row and a click on every greyed part switch leave the profile as it was.
-- 3. A click on a greyed row, part switch or button reveals the whole switch and flashes it; the hover says why.
-- 4. Turning the whole switch on restores every row and every part switch exactly as they were before.
-- 5. A part that is off greys its own rows and keeps its own switch live.
-- 6. Player's timer bars run without the Player frame (MSUF_TimerBars): with it off, their part switches, section switches, rows, list
--    labels and Reset stay live, out of the column's cover, and their rows and switches write.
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
local M, db = mw.M, mw.env.MSUF_DB
local W, Specs = M.Widgets, M.EditorSpecs
local flashed = {}
M.Theme.PlayNeonFlash = function(frame) flashed[#flashed + 1] = frame end
local tip, said = mw.env.GameTooltip, {}
tip.SetOwner = function() end
tip.AddLine = function(_, text) said[#said + 1] = text end
-- What the hover over a cover says: its frame's reason, which names the switch to turn on.
local function Hover(cover, what)
    said = {}
    World.FireScript(cover, "OnEnter")
    assert(said[1] and said[1]:find("Enable", 1, true), what .. ": the hover does not name the whole switch: " .. tostring(said[1]))
end

local function Editor(page, start)
    assert(M.Open("home"))
    mw:RunTimers()
    assert(M.Open(page))
    mw:RunTimers()
    local ui = assert(M.cache[start].editorUI)
    ui.body:SetSize(1250, 540)
    -- Tall enough that every row of a part and every list entry is painted at once (Show proves it).
    ui.inspectorPanel:SetSize(380, 12000)
    ui:Layout()
    ui.listScroll:SetHeight(4000)
    ui:Layout()
    return ui
end
local function OpenGroups(ui)
    for _ = 1, 3 do
        for _, header in ipairs(ui.listHeaders) do
            if header:IsShown() and header.folded then World.FireScript(header, "OnClick") end
        end
    end
end
-- The painted list row of a part: the pinned first row or a pooled one.
-- A row whose switch is hidden (a home row that shows a count) has no switch to lock.
local function ListRow(ui, part)
    for _, row in ipairs({ ui.pinned or false, unpack(ui.listRows) }) do
        if row and row:IsShown() and row.hit and row.hit.part == part and not row.hit.setting and row.presence and row.presence:IsShown() then
            return row
        end
    end
end
-- The inspector's action buttons as painted: the shell's toolbar, or in the unit editor's homes the action strip of the home shown.
local function Buttons(ui)
    local out = {}
    for _, b in ipairs(ui.homes and ui.homeActionButtons or ui.actionButtons or {}) do
        if b:IsShown() and b.action and (not ui.homes or b:IsVisible()) then
            if ui.homes and b.part and b.part.key:find("^status:") then
                assert(b.part.key == ui.inspectedKey, ui.inspectedKey .. " shows " .. b.part.key .. "'s " .. b.action.label)
            end
            out[#out + 1] = b
        end
    end
    return out
end
-- The full list of a long part starts with its sections closed: the sweep reads every row, so it opens them all.
local function Show(ui, part)
    assert(ui:SelectPart(part.key, true, nil, "all"))
    ui:RefreshSelection()
    World.OpenSections(ui)
    for _, entry in ipairs(ui.entries) do
        assert(not entry.disclosure or entry.expanded, ("the sweep reads %s with its section %s closed"):format(part.key, tostring(entry.heading)))
    end
    mw:RunTimers()
    -- A taller list paints only the rows in view: the ones past it would keep the state of an earlier paint.
    assert(ui.inspectorChild:GetHeight() <= ui.inspectorPanel:GetHeight(), part.key .. " is taller than the inspector the sweep paints")
end
-- A deterministic text of the whole saved profile: a write anywhere shows up.
local function Fingerprint(value, out, depth)
    out = out or {}
    if type(value) == "table" then
        if (depth or 0) > 8 then return out end
        local keys = {}
        for k in pairs(value) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for _, k in ipairs(keys) do
            out[#out + 1] = tostring(k) .. "="
            Fingerprint(value[k], out, (depth or 0) + 1)
        end
        out[#out + 1] = ";"
    else out[#out + 1] = tostring(value) .. "," end
    return out
end
local function Saved() return table.concat(Fingerprint(db)) end

-- What the editor shows now: each part's switch, the list row's switch and every inspector row of every part, as enabled or greyed.
local function Snapshot(ui)
    local adapter, snap = ui.mod.adapter, { switches = {}, rows = {}, listRows = {}, buttons = {}, resets = 0 }
    for _, part in ipairs(ui.parts) do
        if not part.utility then
            if part.presence then snap.switches[part.key] = adapter.CanToggle(part, ui.scope) and true or false end
            local row = ListRow(ui, part)
            if row then snap.listRows[part.key] = row.presence._msuf2AppliedEnabled ~= false end
            Show(ui, part)
            for _, entry in ipairs(ui.entries) do
                local s = entry.setting
                local widget = s and ui.unitEditorWidgets[s.key]
                if widget then
                    snap.rows[part.key .. "/" .. s.key] = widget._msuf2AppliedEnabled ~= false and not ui.currentRows.widgets[s.key].dimmed
                end
            end
            for _, b in ipairs(Buttons(ui)) do
                if b:IsShown() and b.action then snap.buttons[part.key .. "/" .. tostring(b.action.label)] = b._msuf2Enabled ~= false end
            end
            -- A unit home keeps a status indicator's text colors on the dots of its selected tile (UnitEditorHomes' StatusDots).
            local dots = ui.homeStatusDots
            if dots and dots:IsVisible() and dots.dots.part == part then
                for _, source in ipairs(dots.dots.sources) do snap.buttons[part.key .. "/" .. tostring(source.label)] = dots:IsEnabled() end
            end
            if ui.resetPart and ui.resetPart:IsShown() then
                snap.buttons[part.key .. "/Reset"] = true
                snap.resets = snap.resets + 1
            end
            if ui.turnOnButton and ui.turnOnButton:IsShown() then snap.buttons[part.key .. "/Turn on"] = ui.turnOnButton._msuf2Enabled ~= false end
        end
    end
    return snap
end
local function Same(a, b, what)
    for key, value in pairs(a) do assert(b[key] == value, what .. ": " .. tostring(key) .. " is not as it was") end
    for key in pairs(b) do assert(a[key] ~= nil, what .. ": " .. tostring(key) .. " is new") end
end

local sawRows, sawSwitches, sawButtons, sawReset, sawTurnOn = 0, 0, 0, 0, 0
-- The rows that set what the frame does not own stay live (decl.outsideFrame): what Blizzard shows in its place (the castbar provider,
-- Force Blizzard frame on, the group's frame provider with its Use MSUF button and the Blizzard Raid Manager).
-- A string names the one page whose row of that label is outside: the castbar notice's "Use MSUF" greys with its frame.
local OUTSIDE = { ["Castbar provider"] = true, ["Force Blizzard frame on"] = true, ["Frames used in this scope"] = true,
    ["Use MSUF"] = ".gf_layout.", ["Blizzard Raid Manager"] = true }
local outsideSeen = {}
local function Outside(s)
    local where = OUTSIDE[s.label]
    return where == true or (where ~= nil and tostring(s.key):find(where, 1, true) ~= nil)
end
-- Player's timer bars (MSUF_TimerBars) read no frame switch: their parts and rows (general.castbarTimers.*) stay live with Player off.
local function TimerPart(part) return part.key:find("^timer:") ~= nil end
local function Timer(s) return s ~= nil and (s.savedKey or ""):find("^general%.castbarTimers%.") ~= nil end
local sawTimerRows, sawTimerSwitches, sawTimerHeadings, sawTimerLabels, sawTimerResets, sawTimerWrites = 0, 0, 0, 0, 0, 0
-- A turned-off frame's column cover (OffLock.PaintBody) reaches from its top anchor to its foot: the child's foot, or a row's top.
local function UnderColumnCover(ui, frame)
    local cover = ui.offPartCover
    if not (cover and cover:IsShown()) then return false end
    local _, _, _, _, top = cover:GetPoint(1)
    local _, _, foot, _, bottom = cover:GetPoint(2)
    local _, _, _, _, y = frame:GetPoint(1)
    return y <= top and (foot == "BOTTOMRIGHT" or y > bottom)
end
-- The buttons of the part that is open, as painted: locked or not (the switch repaints the open part without a new selection).
local sawOpen = 0
local function OpenButtons(ui, locked, what)
    assert(not (locked and ui.resetPart and ui.resetPart:IsShown()), what .. ": the open part still offers a reset")
    for _, b in ipairs(Buttons(ui)) do
        if b:IsShown() and b.action then
            sawOpen = sawOpen + 1
            local covered = b.frameCover ~= nil and b.frameCover:IsShown()
            if b.action.label == "Reset all groups" then
                assert(not covered and b:IsEnabled(), what .. ": the global reset must stay available")
            else
                assert(covered == locked and (not locked or b._msuf2Enabled == false),
                    what .. ": button " .. tostring(b.action.label) .. (locked and " is not locked" or " is still locked"))
            end
        end
    end
end
-- A button a turned-off frame locks is greyed and covered (what: its name for the failure list).
local function LockedButton(button, what, live)
    sawButtons = sawButtons + 1
    if button._msuf2Enabled ~= false then live[#live + 1] = what
    elseif not (button.frameCover and button.frameCover:IsShown()) then live[#live + 1] = what .. " has no cover" end
end
local function Sweep(name, page, start, scope, whole)
    local ui = Editor(page, start)
    assert(ui:SetScope(scope), name .. ": no scope " .. scope)
    mw:RunTimers()
    local adapter = ui.mod.adapter
    local wholePart = assert(ui.partByKey[whole], name .. ": no " .. whole .. " part")
    local frameKey = wholePart.presence.key
    local scopeName = scope:find("^gf_") and scope or (start == "gf_editor" and "gf_" .. scope or scope)
    OpenGroups(ui)
    local pinned = assert(ListRow(ui, wholePart), name .. ": the whole switch is not on the list")
    -- The profile as the owner plays it: every override on and every part switch on, so the frame is the only gate of its rows.
    if start == "uf_editor" then
        for _, part in ipairs(ui.parts) do
            for _, s in ipairs(part.settings) do
                local at = (not adapter.IsAvailable or adapter.IsAvailable(s, ui.scope)) and Specs.Access(s, Specs.ScopeOf(ui, s))
                if at and at.kind == "toggle" and s ~= wholePart.presence and at.get() ~= true then
                    at.set(true)
                    if not Specs.FrameOn(scopeName) then at.set(not true) end
                end
            end
        end
    end
    if not Specs.FrameOn(scopeName) then World.FireScript(pinned.presence, "OnClick", "LeftButton") end
    mw:RunTimers()
    assert(Specs.FrameOn(scopeName), name .. ": the frame did not turn on")
    -- Rows are inspected from a part the player has open when the frame goes off: the repaint after the switch must reach it.
    local open = assert(ui.partByKey.Health or ui.partByKey.Textures, name .. ": no part to keep open")
    OpenGroups(ui)
    local on = Snapshot(ui)
    if scope == "pettarget" then
        assert(on.buttons["status:statusText/Status text color"], name .. ": missing or disabled status text color (button or dots) before switching off")
    end
    sawReset = sawReset + on.resets
    Show(ui, open)

    World.FireScript(ListRow(ui, wholePart).presence, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(not Specs.FrameOn(scopeName), name .. ": the whole switch did not turn the frame off")
    OpenGroups(ui)
    OpenButtons(ui, true, name .. " open part")

    -- 1. Greyed: every part switch but the whole one, the list switches as painted, every inspector row, every row's cover.
    local live, saved, resetAll = {}, Saved(), nil
    for _, part in ipairs(ui.parts) do
        if not part.utility then
            if part.presence and TimerPart(part) then
                sawTimerSwitches = sawTimerSwitches + 1
                if not adapter.CanToggle(part, ui.scope) then live[#live + 1] = "switch " .. part.key .. " is locked" end
            elseif part.presence and part ~= wholePart then
                sawSwitches = sawSwitches + 1
                if adapter.CanToggle(part, ui.scope) then live[#live + 1] = "switch " .. part.key end
                local row = ListRow(ui, part)
                if row and row.presence._msuf2AppliedEnabled ~= false then live[#live + 1] = "list switch " .. part.key end
                if row and not (row.frameCover and row.frameCover:IsShown()) then live[#live + 1] = "list switch cover " .. part.key end
                if row and not row.off then live[#live + 1] = "list label " .. part.key end
            elseif not part.presence and part ~= wholePart then
                for _, row in ipairs({ ui.pinned or false, unpack(ui.listRows) }) do
                    if row and row:IsShown() and row.hit and row.hit.part == part and not row.hit.setting and not row.off then
                        live[#live + 1] = "list label " .. part.key
                    end
                end
            end
            Show(ui, part)
            for _, b in ipairs(Buttons(ui)) do
                if scope == "party" and b.action.label == "Reset all groups" then
                    assert(b:IsEnabled() and not (b.frameCover and b.frameCover:IsShown()), "Party off locked Reset all groups")
                    if part == wholePart then resetAll = b end
                    local confirm, called = M.ShowPageResetConfirm
                    M.ShowPageResetConfirm = function(page) called = page end
                    World.FireScript(b, "OnClick", "LeftButton")
                    M.ShowPageResetConfirm = confirm
                    assert(called == "gf_editor", "Reset all groups did not open the confirmation")
                elseif b:IsShown() and b.action then
                    LockedButton(b, part.key .. " / button " .. tostring(b.action.label), live)
                end
            end
            local reset = ui.resetPart and ui.resetPart:IsShown() or false
            if TimerPart(part) then
                if reset then sawTimerResets = sawTimerResets + 1 end
                if reset ~= (on.buttons[part.key .. "/Reset"] or false) then
                    live[#live + 1] = part.key .. " / Reset is " .. (reset and "new" or "gone")
                end
            elseif reset then live[#live + 1] = part.key .. " / Reset" end
            local turnOn = ui.turnOnButton
            if turnOn and turnOn:IsShown() then
                if part ~= wholePart then
                    sawTurnOn = sawTurnOn + 1
                    LockedButton(turnOn, part.key .. " / Turn on", live)
                else
                    local covered = turnOn.frameCover and turnOn.frameCover:IsShown()
                    assert(turnOn._msuf2Enabled ~= false and not covered, name .. ": the frame's own Turn on is locked")
                end
            end
            for _, entry in ipairs(ui.entries) do
                local s = entry.setting
                local widget = s and ui.unitEditorWidgets[s.key]
                -- A section heading's switch (the unit editor's homes) is locked like a list switch.
                local heading = entry.switch and entry.section and ui.currentRows.disclosures[entry.heading]
                local check = heading and heading.presence
                if check and check:IsShown() and Timer(entry.switch) then
                    sawTimerHeadings = sawTimerHeadings + 1
                    if check._msuf2AppliedEnabled == false or heading.frameCover and heading.frameCover:IsShown() or heading:GetAlpha() ~= 1
                        or UnderColumnCover(ui, heading) then
                        live[#live + 1] = part.key .. " / section switch " .. tostring(entry.label) .. " is locked"
                    end
                else
                    -- The homes turn a part on from its section heading's switch, the parts list from its Turn on button.
                    if ui.homes and check and check:IsShown() and entry.switch ~= wholePart.presence then sawTurnOn = sawTurnOn + 1 end
                    if check and check:IsShown() and check._msuf2AppliedEnabled ~= false then
                        live[#live + 1] = part.key .. " / section switch " .. tostring(entry.label)
                    end
                    if check and check:IsShown() and not (heading.frameCover and heading.frameCover:IsShown()) then
                        live[#live + 1] = part.key .. " / section switch cover " .. tostring(entry.label)
                    end
                end
                if widget and Timer(s) then
                    -- Live as with the frame on: the same state, no cover or dim of the frame's, out of the column's cover.
                    sawTimerRows = sawTimerRows + 1
                    local holder = ui.currentRows.widgets[s.key]
                    local now = widget._msuf2AppliedEnabled ~= false and not holder.dimmed
                    if now ~= on.rows[part.key .. "/" .. s.key] or holder.frameCover and holder.frameCover:IsShown()
                        or holder:GetAlpha() ~= 1 or UnderColumnCover(ui, holder) then
                        live[#live + 1] = part.key .. " / " .. tostring(s.label) .. " (" .. s.savedKey .. ") is locked"
                    end
                elseif widget and Outside(s) then
                    outsideSeen[s.label] = true
                    local cover = ui.currentRows.widgets[s.key].frameCover
                    if widget._msuf2AppliedEnabled == false or cover and cover:IsShown() then
                        live[#live + 1] = part.key .. " / " .. tostring(s.label) .. " is locked"
                    end
                elseif widget and s ~= wholePart.presence then
                    sawRows = sawRows + 1
                    local holder = ui.currentRows.widgets[s.key]
                    -- A composite control keeps no greyed state of its own: its row fades under the cover instead.
                    local grey = widget._msuf2AppliedEnabled == false or widget._msuf2AppliedEnabled == nil and holder and holder.dimmed
                    if not grey then live[#live + 1] = part.key .. " / " .. tostring(s.label)
                    elseif not (holder and holder.frameCover and holder.frameCover:IsShown()) then
                        live[#live + 1] = part.key .. " / " .. tostring(s.label) .. " has no cover"
                    elseif ui.homes and ui.offPartCover and ui.offPartCover:IsShown() and not UnderColumnCover(ui, holder) then
                        live[#live + 1] = part.key .. " / " .. tostring(s.label) .. " is out of the column cover"
                    end
                end
            end
        end
    end
    -- The unit editor's homes: every home row but the one that holds the frame's switch reads muted, a count row too.
    for _, row in ipairs(ui.homes and ui.listRows or {}) do
        if row:IsShown() and row.hit and row.hit.home and row.hit.part ~= wholePart and not row.off then
            live[#live + 1] = "list label home " .. row.hit.home.key
        end
    end
    -- A search lists rows of the timers and of the frame's parts: only the timers' read live.
    if scope == "player" then
        ui.search:SetText("timer bar")
        World.FireScript(ui.search, "OnTextChanged", true)
        mw:RunTimers()
        for _, row in ipairs({ ui.pinned or false, unpack(ui.listRows) }) do
            local hit = row and row:IsShown() and row.hit
            if hit and hit.part and hit.part ~= wholePart then
                if TimerPart(hit.part) then sawTimerLabels = sawTimerLabels + 1 end
                if TimerPart(hit.part) == (row.off == true) then
                    live[#live + 1] = "search hit " .. hit.part.key .. " / " .. tostring(hit.setting and hit.setting.label) .. (row.off and " reads muted" or " reads live")
                end
            end
        end
        ui.search:SetText("")
        World.FireScript(ui.search, "OnTextChanged", true)
        mw:RunTimers()
        OpenGroups(ui)
    end
    table.sort(live)
    assert(#live == 0, name .. ": " .. #live .. " things stay live with the frame off:\n  " .. table.concat(live, "\n  "))

    -- 2. Nothing writes: the command of every row and a click on every part switch. A timer's rows and section switch do write.
    for _, part in ipairs(ui.parts) do
        if not part.utility then
            Show(ui, part)
            local timer = TimerPart(part) and part.key:match("^timer:(.+)$")
            for _, entry in ipairs(ui.entries) do
                local s = entry.setting
                local widget = s and not Outside(s) and ui.unitEditorWidgets[s.key]
                local action = widget and widget._msuf2CommandAction
                if action and action.get and action.set and Timer(s) then
                    -- Each timer's own switch rows, once: flipped and back.
                    local now = action.get()
                    local field = timer and s.savedKey:match("^general%.castbarTimers%." .. timer .. "%.(%w+)$")
                    if field and type(now) == "boolean" then
                        local raw = db.general.castbarTimers[timer][field]
                        action.set(not now)
                        assert(action.get() == not now and db.general.castbarTimers[timer][field] == not now,
                            name .. ": " .. s.savedKey .. " did not write with the frame off")
                        action.set(now)
                        -- A default the profile left unset (hideBlizzard) is unset again.
                        db.general.castbarTimers[timer][field] = raw
                        sawTimerWrites = sawTimerWrites + 1
                    end
                elseif action and action.get and action.set then
                    local now = action.get()
                    if type(now) == "boolean" then action.set(not now) elseif type(now) == "number" then action.set(now + 1) end
                end
            end
            for _, entry in ipairs(timer and ui.entries or {}) do
                if entry.section and entry.switch == part.presence then
                    local check = ui.currentRows.disclosures[entry.heading].presence
                    local was = db.general.castbarTimers[timer].enabled
                    World.FireScript(check, "OnClick", "LeftButton")
                    mw:RunTimers()
                    assert(db.general.castbarTimers[timer].enabled == not was, name .. ": the " .. part.key .. " section switch did not write")
                    World.FireScript(ui.currentRows.disclosures[entry.heading].presence, "OnClick", "LeftButton")
                    mw:RunTimers()
                    sawTimerWrites = sawTimerWrites + 1
                    break
                end
            end
            local row = ListRow(ui, part)
            if row and part ~= wholePart then World.FireScript(row.presence, "OnClick", "LeftButton") end
            local api = ui.mod.adapter.ResetPart
            if api and not TimerPart(part) then assert(not api.Prompt(ui, part), name .. ": " .. part.key .. " offers a reset") end
        end
    end
    assert(scope ~= "party" or resetAll, "Party off hid Reset all groups")
    assert(Saved() == saved, name .. ": a greyed row or switch wrote to the profile")
    assert(not Specs.FrameOn(scopeName), name .. ": something turned the frame on")

    -- 3. A click on a greyed row or part switch leads to the whole switch; the hover says why.
    local target = assert(ui.partByKey.Power or ui.partByKey.Name or open)
    Show(ui, target)
    local widget, holder
    for _, entry in ipairs(ui.entries) do
        local s = entry.setting
        if s and ui.unitEditorWidgets[s.key] and ui.currentRows.widgets[s.key].frameCover then
            widget, holder = ui.unitEditorWidgets[s.key], ui.currentRows.widgets[s.key]
            break
        end
    end
    assert(widget, name .. ": no greyed row with a cover to click")
    Hover(holder.frameCover, name .. " row")
    flashed = {}
    World.FireScript(holder.frameCover, "OnClick", "LeftButton")
    mw:RunTimers()
    local switch = ui.unitEditorWidgets[frameKey]
    assert(ui.inspectedKey == whole and #flashed == 1 and flashed[1] == switch and switch:IsVisible(),
        name .. ": a click on a greyed row did not lead to the whole switch")
    Show(ui, open)
    local part = assert(ui.partByKey.Power or ui.partByKey.Portrait or ui.partByKey["Focus Highlight"] or ui.partByKey.Buffs, name .. ": no switch part")
    local row = assert(ListRow(ui, part), name .. ": no list row for " .. part.key)
    flashed = {}
    World.FireScript(row.frameCover, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(ui.inspectedKey == whole and #flashed == 1 and flashed[1] == ui.unitEditorWidgets[frameKey],
        name .. ": a click on a greyed part switch did not lead to the whole switch")
    assert(Saved() == saved, name .. ": pointing to the whole switch wrote to the profile")
    Hover(row.frameCover, name .. " part switch")
    Show(ui, target)
    for _, b in ipairs(Buttons(ui)) do
        if b.action.label == "Reset all groups" then
            assert(b:IsEnabled() and not (b.frameCover and b.frameCover:IsShown()), "the global reset has a frame cover")
        elseif b:IsShown() and b.action then
            Hover(b.frameCover, name .. " button " .. tostring(b.action.label))
            flashed = {}
            World.FireScript(b.frameCover, "OnClick", "LeftButton")
            mw:RunTimers()
            assert(ui.inspectedKey == whole and #flashed == 1, name .. ": a click on a greyed button did not lead to the whole switch")
            Show(ui, target)
        end
    end
    assert(Saved() == saved, name .. ": a click on a greyed button wrote to the profile")

    -- 4. On again: everything as it was, no cover left.
    World.FireScript(ListRow(ui, wholePart).presence, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(Specs.FrameOn(scopeName), name .. ": the whole switch did not turn the frame on again")
    OpenGroups(ui)
    OpenButtons(ui, false, name .. " whole part")
    local back = Snapshot(ui)
    Same(on.switches, back.switches, name .. " part switches")
    Same(on.rows, back.rows, name .. " rows")
    Same(on.listRows, back.listRows, name .. " list switches")
    Same(on.buttons, back.buttons, name .. " buttons")
    for _, p in ipairs(ui.parts) do
        local r = not p.utility and ListRow(ui, p)
        if r then
            assert(not (r.frameCover and r.frameCover:IsShown()), name .. ": a cover stayed on " .. p.key)
            assert(r.off == (adapter.Presence(p, ui.scope, r.hit.switch) == false or nil), name .. ": the list label of " .. p.key .. " stayed muted")
        end
        if not p.utility then
            Show(ui, p)
            for _, entry in ipairs(ui.entries) do
                local h = entry.setting and ui.currentRows.widgets[entry.setting.key]
                assert(not (h and h.frameCover and h.frameCover:IsShown()), name .. ": a row cover stayed on " .. p.key)
            end
        end
    end

    -- 5. A part that is off greys its own rows and keeps its own switch live.
    -- In the unit editor's homes a list switch is a home's own part (the others switch on their section heading).
    local off
    for _, p in ipairs(ui.parts) do
        if p.presence and p ~= wholePart and adapter.Presence(p, ui.scope) == true and adapter.CanToggle(p, ui.scope) and #p.settings > 1
            and (not ui.homes or ui.homes.switchOf[p]) then
            off = p
            break
        end
    end
    assert(off, name .. ": no part to switch off")
    World.FireScript(ListRow(ui, off).presence, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(adapter.Presence(off, ui.scope) == false, name .. ": " .. off.key .. " did not turn off")
    assert(adapter.CanToggle(off, ui.scope), name .. ": the switch of the off part " .. off.key .. " is not live")
    OpenGroups(ui)
    assert(ListRow(ui, off).presence._msuf2AppliedEnabled ~= false, name .. ": the list switch of the off part is greyed")
    Show(ui, off)
    local greyed = 0
    for _, entry in ipairs(ui.entries) do
        local s = entry.setting
        local w = s and s ~= off.presence and ui.unitEditorWidgets[s.key]
        if w and w._msuf2AppliedEnabled == false then greyed = greyed + 1 end
    end
    assert(greyed > 0, name .. ": an off part " .. off.key .. " greys none of its rows")
    World.FireScript(ListRow(ui, off).presence, "OnClick", "LeftButton")
    mw:RunTimers()
    return ui
end

local unitScope = "pettarget"
Sweep("Pet Target", "uf_player", "uf_editor", unitScope, "Whole frame")
Sweep("Player", "uf_player", "uf_editor", "player", "Whole frame")
Sweep("Party", "party", "gf_editor", "party", "Whole group")
for label in pairs(OUTSIDE) do assert(outsideSeen[label], "the sweep never met the row " .. label) end
assert(sawTimerRows > 0 and sawTimerSwitches > 0 and sawTimerHeadings > 0 and sawTimerLabels > 0 and sawTimerResets > 0 and sawTimerWrites > 0,
    ("the sweep met too few timer things: %d rows, %d part switches, %d section switches, %d list labels, %d resets, %d writes"):format(
        sawTimerRows, sawTimerSwitches, sawTimerHeadings, sawTimerLabels, sawTimerResets, sawTimerWrites))
assert(sawRows > 100 and sawSwitches > 10 and sawButtons > 3 and sawReset > 0 and sawTurnOn > 0 and sawOpen > 0,
    ("the sweep saw too little: %d rows, %d part switches, %d buttons, %d resets, %d turn ons"):format(sawRows, sawSwitches, sawButtons, sawReset, sawTurnOn))

-- The first greyed row of any part with a cover on it: its holder, for a hover and a click.
local function CoveredRow(ui)
    for _, part in ipairs(ui.parts) do
        if not part.utility and part.key ~= (ui.mod.spec.global) then
            Show(ui, part)
            for _, entry in ipairs(ui.entries) do
                local h = entry.setting and ui.currentRows.widgets[entry.setting.key]
                if h and h.frameCover and h.frameCover:IsShown() then return h, part end
            end
        end
    end
end
-- A click on a cover leads to the frame's own whole switch and flashes it; the hover names the switch.
local function ClickLeadsTo(ui, cover, scope, what)
    Hover(cover, what)
    flashed = {}
    World.FireScript(cover, "OnClick", "LeftButton")
    mw:RunTimers()
    local whole = assert(ui.partByKey[ui.mod.spec.global], what .. ": no whole part")
    assert(ui.scope == scope, what .. ": the click left the editor on " .. tostring(ui.scope) .. ", not " .. scope)
    assert(ui.inspectedKey == ui.mod.spec.global and #flashed == 1 and flashed[1] == ui.unitEditorWidgets[whole.presence.key],
        what .. ": the click did not reach the whole switch of " .. scope)
end

-- A companion tab (Pet Frames, Friendly Boss Frames; the latter only where the client has boss frames) lists rows of its group's scope
-- but has no whole-group part to read the frame from: with Party off, its greyed rows still lead to Party's Whole group switch.
for _, tab in ipairs({ "pets", "friendlyBoss" }) do
    db.gf_party = db.gf_party or {}
    db.gf_party.enabled = false
    local ui = Editor("party", "gf_editor")
    if ui:SetScope(tab) then
        mw:RunTimers()
        assert(not Specs.FrameOn("gf_party"), "Party is on")
        local holder = assert(CoveredRow(ui), tab .. " with Party off: no greyed row with a cover")
        ClickLeadsTo(ui, holder.frameCover, "party", tab .. " row")
        assert(not Specs.FrameOn("gf_party"), "pointing turned Party on")
    else assert(tab ~= "pets", "no Pet Frames tab") end
end

-- Focus Target waits for Focus too: with Focus off and Focus Target on, its covers lead to the Focus switch, not to Focus Target's own.
do
    db.focus, db.focustarget = db.focus or {}, db.focustarget or {}
    db.focus.enabled, db.focustarget.enabled = false, true
    local ui = Editor("uf_player", "uf_editor")
    -- Classic Era has no Focus. The editor must refuse this scope there.
    if client == "Vanilla" then
        assert(not ui:SetScope("focustarget"), "Classic Era offered Focus Target without Focus")
    else
        assert(ui:SetScope("focustarget"), "no Focus Target scope")
        mw:RunTimers()
        assert(ui.partByKey[ui.mod.spec.global], "Focus Target: no " .. ui.mod.spec.global .. " part")
        local holder = assert(CoveredRow(ui), "Focus Target with Focus off: no greyed row with a cover")
        ClickLeadsTo(ui, holder.frameCover, "focus", "Focus Target row")
        assert(db.focus.enabled == false and db.focustarget.enabled == true, "pointing to Focus wrote to the profile")
    end
end

-- The Enable button of the Whole frame part turns the frame on, so it stays live and uncovered with the frame off, also when a search
-- reveals it (it is the duplicate of the part's own switch the editor hides otherwise).
do
    db.pettarget = db.pettarget or {}
    db.pettarget.enabled = false
    local ui = Editor("uf_player", "uf_editor")
    assert(ui:SetScope("pettarget"), "no Pet Target scope")
    mw:RunTimers()
    local whole = assert(ui.partByKey[ui.mod.spec.global], "Pet Target: no whole part")
    local enable
    for _, s in ipairs(whole.settings) do
        if s.control:match("%.enable_now$") then enable = s end
    end
    assert(enable, "the whole part lists no Enable button")
    assert(ui:Reveal("pettarget", whole.key, enable), "the search reveal of the Enable button failed")
    mw:RunTimers()
    local button, holder = ui.unitEditorWidgets[enable.key], ui.currentRows.widgets[enable.key]
    assert(button and holder, "the revealed Enable button is not painted")
    assert(not Specs.FrameOn("pettarget"), "Pet Target is on")
    assert(button._msuf2Enabled ~= false and button._msuf2AppliedEnabled ~= false and not (holder.frameCover and holder.frameCover:IsShown()),
        "the revealed Enable button is greyed or covered with the frame off")
    World.FireScript(button, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(Specs.FrameOn("pettarget") and db.pettarget.enabled == true, "the revealed Enable button did not turn the frame on")
end

-- "/msuf reset" writes a unit's switch without a menu refresh: the rows read the frame's state live, not as the last refresh left it.
do
    db.target = db.target or {}
    db.target.enabled = true
    local ui = Editor("uf_player", "uf_editor")
    assert(ui:SetScope("target"), "no Target scope")
    mw:RunTimers()
    Show(ui, assert(ui.partByKey.Health, "no Health part"))
    assert(Specs.FrameOn("target", ui), "Target is off")
    local row
    for _, entry in ipairs(ui.entries) do
        local s = entry.setting
        local action = s and not Outside(s) and ui.unitEditorWidgets[s.key] and ui.unitEditorWidgets[s.key]._msuf2CommandAction
        if action and action.get and action.set and type(action.get()) == "boolean" then row = action break end
    end
    assert(row, "no switch row in the Health part")
    db.target.enabled = false
    assert(not Specs.FrameOn("target", ui), "the frame state is stale after a write outside the menu")
    local saved = Saved()
    row.set(not row.get())
    assert(Saved() == saved, "a row wrote to the profile after its frame went off outside the menu")
    db.target.enabled = true
    assert(Specs.FrameOn("target", ui), "the frame state is stale after the frame went on outside the menu")
end

-- Target of Target's inline text rows set what the Target frame shows: they wait for the Target frame (decl.frame), not for Target of
-- Target's own. With Target of Target off and Target on they stay live while its other rows are greyed; with Target off they are greyed
-- and covered, their hover gives Target's reason and a click leads to the Target switch, while the other rows still lead to Target of
-- Target's.
do
    db.targettarget, db.target = db.targettarget or {}, db.target or {}
    db.targettarget.enabled, db.target.enabled = false, true
    local ui = Editor("uf_player", "uf_editor")
    assert(ui:SetScope("targettarget"), "no Target of Target scope")
    mw:RunTimers()
    local inline = assert(ui.partByKey["Text settings"], "no Text settings part")
    -- The rows of the Text settings part: the four inline ones and a covered one of Target of Target's own.
    local function Rows()
        Show(ui, inline)
        local mine, own = {}
        for _, entry in ipairs(ui.entries) do
            local s = entry.setting
            local h = s and ui.unitEditorWidgets[s.key] and ui.currentRows.widgets[s.key]
            if h then
                if s.control:find(".inline_text.", 1, true) then mine[#mine + 1] = { s = s, h = h }
                elseif h.frameCover and h.frameCover:IsShown() then own = own or h end
            end
        end
        assert(#mine == 4, "the Target of Target page lists " .. #mine .. " inline text rows, not 4")
        return mine, own
    end
    local mine, own = Rows()
    assert(own, "Target of Target off greys none of its own rows")
    for _, row in ipairs(mine) do
        assert(not (row.h.frameCover and row.h.frameCover:IsShown()), "Target of Target off covers " .. row.s.label)
        if row.s.label:find("Target of Target text inline", 1, true) then
            assert(ui.unitEditorWidgets[row.s.key]._msuf2AppliedEnabled ~= false, "Target of Target off locks the inline text switch")
        end
    end

    db.target.enabled = false
    mine, own = Rows()
    local saved = Saved()
    ClickLeadsTo(ui, own.frameCover, "targettarget", "Target of Target row")
    mine = Rows()
    for _, row in ipairs(mine) do
        assert(ui.unitEditorWidgets[row.s.key]._msuf2AppliedEnabled == false and row.h.frameCover and row.h.frameCover:IsShown(),
            "Target off leaves " .. row.s.label .. " live or uncovered")
    end
    local cover = mine[1].h.frameCover
    Hover(cover, "inline text row")
    assert(said[1] == Specs.FrameReason("target") and said[1] ~= Specs.FrameReason("targettarget"),
        "the inline text row's hover is not Target's reason: " .. tostring(said[1]))
    ClickLeadsTo(ui, cover, "target", "inline text row")
    assert(Saved() == saved and db.target.enabled == false, "pointing to the Target switch wrote to the profile")
end
print(("PASS a turned-off frame greys everything but its own switch and points to it (%d rows, %d part switches, %d buttons; %d live timer rows): %s"):format(
    sawRows, sawSwitches, sawButtons, sawTimerRows, client))
