-- menu_editor_part_symbols_smoke.lua <root> <client>
-- The parts list of every frame page shows the symbol of each row's part before its name, the same symbols the All frames steps
-- show (PartSymbols), decided in one place (PartSymbols.PaintListRow):
--  1 every home row of every unit frame and group page with homes (Party, Raid, Mythic raid, Priority frames) shows its own home's
--    symbol at the symbol column; every name of such a list, a symbol or not, starts after the column and gives up its width; the
--    "More parts" fold row shows none, the homes it opens do;
--  2 an off part's symbol is muted like its row and comes back when the part is on again: a plain color piece takes its own grey,
--    an art piece is desaturated, both as faint;
--  3 a scope switch repaints no symbol whose key and off state stayed and moves each name at most once;
--  4 a pooled row never keeps a symbol: search hits that are settings show none (their names under the column too), Pets (a list
--    of parts without homes and without a symbol) and Friendly boss show none and keep their names in place, a part of such a
--    list that has a symbol shows it with every name after the column, and All frames -> Player -> All frames keeps each list's
--    own symbols (a step's after its number);
--  5 another editor's homes list (Swing timers, WoW Forever) shows none.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M = mw.M
assert(M.Open("home"))
mw:RunTimers()
local Symbols = assert(M.PartSymbols)
local Open = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))().Open
local checked = 0
local function Check(ok, message)
    assert(ok, client .. ": " .. message)
    checked = checked + 1
end
-- The symbol column of a frame page: 34 wide after the row's 8 inset, the name 6 after it; a step's comes after its number (20).
local PAGE_X, STEP_X, NAME_X = 25, 45, 48

local function Shown(ui)
    local rows = {}
    for _, row in ipairs(ui.listRows) do
        if row:IsShown() and row.hit and not row.hit.heading then rows[#rows + 1] = row end
    end
    return rows
end
-- A row's drawn symbol: the list's frame of its part (row.symbolHolder) at the row's left, its pieces and text, where they stand
-- and how muted they are.
local function Drawn(row)
    local holder, count, x, alpha = row.symbolHolder, 0, nil, nil
    if not holder then return 0 end
    local point, relative, relativePoint, hx, hy = holder:GetPoint(1)
    assert(holder:IsShown() and holder:GetParent() == row and point == "LEFT" and relative == row and relativePoint == "LEFT"
        and hx == 0 and hy == 0, "a symbol is not at its row's left")
    for _, piece in ipairs(holder._msuf2SymbolPieces or {}) do
        if piece:IsShown() then
            count = count + 1
            local _, on, onPoint, at = piece:GetPoint(1)
            assert(on == holder and onPoint == "LEFT", "a piece of a symbol is not placed on its symbol")
            x, alpha = math.min(x or at, at), select(4, piece:GetVertexColor())
        end
    end
    local text = holder._msuf2SymbolText
    if text and text:IsShown() and (text:GetText() or "") ~= "" then
        local _, _, _, at = text:GetPoint(1)
        count, x, alpha = count + 1, at, text:GetAlpha()
    end
    return count, x, alpha
end
local function HomeRow(row) return row.hit.home and not row.hit.setting and not row.hit.home.fold end
-- The width a list row's name has without a symbol column (EditorShellPanels' LabelRoom): the switch column, a setting's indent.
local function FullRoom(ui, hit)
    return ui.listWidth - (hit.setting and M.Theme.editorRow.indent or 0) - ((hit.switch or not hit.setting) and 44 or 14)
        - (hit.allTextWidth or 0)
end
-- Every row of the list as the open view shows it: a home row its own symbol in the column `at`, a part of `plain` (a list without
-- homes) its part's, every other row none. With the column (at == PAGE_X) every name but a step's and the fold's starts after it
-- and gives up its width; without it, every such name stands at the row's inset with the whole width.
local function CheckList(ui, at, where, plain)
    local homes, indent = 0, at == PAGE_X and NAME_X - 8 or 0
    Check(ui.nameIndent == indent, where .. ": the list keeps a symbol column of " .. tostring(ui.nameIndent))
    -- A part's symbol stands on the one row that shows the part.
    for key, holder in pairs(ui.symbolHolders or {}) do
        local row = holder:GetParent()
        Check(not holder:IsShown() or row.symbolHolder == holder and row._msuf2Symbol == key,
            where .. ": the symbol of " .. key .. " stands on a row that shows " .. tostring(row._msuf2Symbol))
    end
    for _, row in ipairs(Shown(ui)) do
        local count, x = Drawn(row)
        local hit, label = row.hit, row._msuf2Label
        local key = HomeRow(row) and hit.home.key or plain and not hit.setting and plain[hit.part.key] and hit.part.key
        if key then
            Check(row._msuf2Symbol == key and count > 0, where .. ": " .. key .. " shows " .. tostring(row._msuf2Symbol))
            -- Each piece stands around the column's middle.
            Check(x and math.abs(x - at) <= 12, where .. ": " .. key .. "'s symbol stands at " .. tostring(x))
            homes = homes + 1
        else
            Check(row._msuf2Symbol == nil and count == 0, where .. ": a row that shows no home keeps the symbol "
                .. tostring(row._msuf2Symbol))
        end
        if not (hit.home and (hit.home.fold or hit.home.step)) then
            local name = key or hit.part.key
            local point, relative, relativePoint, labelX = label:GetPoint(1)
            Check(point == "LEFT" and relative == row and relativePoint == "LEFT" and labelX == 8 + indent,
                where .. ": " .. name .. "'s name stands at " .. tostring(labelX))
            Check(row.labelRoom == math.max(40, FullRoom(ui, hit) - indent) and label:GetWidth() == row.labelRoom,
                where .. ": " .. name .. "'s name runs into its switch")
        end
    end
    return homes
end
local function OpenFold(ui)
    for _, row in ipairs(Shown(ui)) do
        if row.hit.home and row.hit.home.fold and not ui.morePartsOpen then
            World.FireScript(row, "OnClick", "LeftButton")
            M.Theme.StopAllMenuAnimations()
            mw:RunTimers()
            return
        end
    end
end
local function Tall(ui)
    ui.listScroll:SetHeight(2000)
    ui:Paint()
    mw:RunTimers()
end

------------------------------------------------------------------ 1 every home row of every unit and group frame
local unitScopes, groupScopes = {}, {}
for _, scope in ipairs(M.EditorShell.Module("unitframes").registry.Scopes()) do
    if scope ~= "all frames" and M.SupportsFrameScope(scope) then unitScopes[#unitScopes + 1] = scope end
end
local groups = M.EditorShell.Module("groupframes").adapter
for _, scope in ipairs({ "party", "raid", "mythicraid", "priority" }) do
    if groups.Homes(scope) then groupScopes[#groupScopes + 1] = scope end
end
Check(#unitScopes >= 5 and #groupScopes >= 3, "too few frames: " .. #unitScopes .. " unit, " .. #groupScopes .. " group")
local homeRows = 0
for _, list in ipairs({ unitScopes, groupScopes }) do
    for _, scope in ipairs(list) do
        local ui = Open(mw, scope)
        Tall(ui)
        homeRows = homeRows + CheckList(ui, PAGE_X, scope)
        OpenFold(ui)
        homeRows = homeRows + CheckList(ui, PAGE_X, scope .. " (More parts open)")
    end
end

------------------------------------------------------------------ 2 an off part's symbol is muted like its row
local ui = Open(mw, "player")
Tall(ui)
local function Row(key)
    for _, row in ipairs(Shown(ui)) do
        if HomeRow(row) and row.hit.home.key == key then return row end
    end
    error(key .. ": no list row")
end
for _, key in ipairs({ "Power bar", "Portrait", "Name" }) do
    local row = Row(key)
    local on = ui.mod.adapter.Presence(row.hit.part, ui.scope)
    for click = 1, 2 do
        World.FireScript(row.presence, "OnClick", "LeftButton")
        mw:RunTimers()
        row = Row(key)
        local off = ui.mod.adapter.Presence(row.hit.part, ui.scope) == false
        Check(off == (on == (click == 1)), key .. ": its switch did not write")
        local count, _, alpha = Drawn(row)
        Check(count > 0 and row.off == (off or nil), key .. ": its row does not read " .. (off and "off" or "on"))
        Check(off == (alpha < 1), key .. ": its symbol is " .. (off and "not muted while the part is off" or "muted while on"))
        -- Off: every piece grey and as faint as the others; on: each piece as its symbol draws it. A plain color may ignore
        -- desaturation in the client, so it paints its own grey (luminance); an art piece is desaturated.
        for i, piece in ipairs(row.symbolHolder._msuf2SymbolPieces or {}) do
            if piece:IsShown() then
                local p = Symbols.byKey[key][i]
                Check(select(4, piece:GetVertexColor()) == alpha, key .. ": a piece of its symbol is not as faint as the others")
                if p[1] then
                    Check(piece.texture == p[1] and piece.desaturated == (off or p[8] == true),
                        key .. ": an art piece of its symbol is " .. (off and "not desaturated" or "desaturated"))
                else
                    local c, drawn = p[6] or M.Theme.colors.muted, piece.colorTexture
                    local grey = .299 * c[1] + .587 * c[2] + .114 * c[3]
                    for k = 1, 3 do
                        Check(math.abs(drawn[k] - (off and grey or c[k])) < 1e-6, key .. ": a plain piece of its symbol is "
                            .. (off and "not its grey" or "not its color"))
                    end
                    Check(piece.desaturated == false, key .. ": a plain piece of its symbol counts on desaturation")
                end
            end
        end
    end
end

------------------------------------------------------------------ 3 a scope switch repaints what changed only
-- Target lists most of Player's parts, some on other rows: each of those symbols moves to its row unpainted, and every name moves
-- at most once (its home's).
local Draw, drawn, moves = Symbols.Draw, {}, {}
Symbols.Draw = function(owner, ...)
    drawn[owner] = true
    return Draw(owner, ...)
end
local before, labels = {}, {}
for _, row in ipairs(Shown(ui)) do
    if row._msuf2Symbol then before[row._msuf2Symbol] = row.off or false end
    labels[#labels + 1] = row._msuf2Label
    local label, clear = row._msuf2Label, row._msuf2Label.ClearAllPoints
    label.ClearAllPoints = function(self)
        moves[self] = (moves[self] or 0) + 1
        return clear(self)
    end
end
local target = Open(mw, "target")
Check(target == ui, "Target is not Player's editor")
Tall(ui)
local kept = 0
for _, row in ipairs(Shown(ui)) do
    local key = row._msuf2Symbol
    if key and before[key] == (row.off or false) then
        kept = kept + 1
        Check(not drawn[row.symbolHolder], "target: " .. key .. " painted its symbol again")
    end
    Check((moves[row._msuf2Label] or 0) <= 1, "target: " .. tostring(row._msuf2Symbol) .. "'s name moved "
        .. tostring(moves[row._msuf2Label]) .. " times")
end
Check(kept > 5, "target: only " .. kept .. " rows kept Player's symbol")
Symbols.Draw = Draw
for _, label in ipairs(labels) do label.ClearAllPoints = nil end
ui = Open(mw, "player")
Tall(ui)
CheckList(ui, PAGE_X, "player after Target")

------------------------------------------------------------------ 4 pooled rows: search hits, Pets, All frames and back
ui.search:SetText("health")
World.FireScript(ui.search, "OnTextChanged", true)
mw:RunTimers()
local settings = 0
for _, row in ipairs(Shown(ui)) do if row.hit.setting then settings = settings + 1 end end
Check(settings > 0, "the search lists no setting")
CheckList(ui, PAGE_X, "player search")
World.FireScript(ui.search, "OnEscapePressed")
World.FireScript(ui.search, "OnTextChanged", false)
mw:RunTimers()
CheckList(ui, PAGE_X, "player after the search")

local party = Open(mw, "party")
Tall(party)
Check(CheckList(party, PAGE_X, "party") > 5, "Party lists too few homes")
local pets = assert(M.GroupEditor.Open("pets"), "Pets did not open")
Check(pets == party and pets.scope == "pets" and not pets.homes, "Pets is not the group editor without homes")
Tall(pets)
Check(CheckList(pets, nil, "pets") == 0 and #Shown(pets) > 0, "Pets lists homes or no rows")
-- Friendly boss (where the client has it) is the same kind of list.
local friendly = assert(M.GroupEditor.Open("friendlyBoss"))
if friendly.scope == "friendlyBoss" then
    Tall(friendly)
    Check(not friendly.homes and CheckList(friendly, nil, "friendly boss") == 0 and #Shown(friendly) > 0,
        "Friendly boss lists homes or no rows")
end
assert(M.GroupEditor.Open("pets"))
-- Pets' parts (Party, Raid, Mythic raid) have no symbol of their own; one given one (byKey) shows it, every name after the column.
local petsKey = Shown(pets)[1].hit.part.key
Symbols.byKey[petsKey] = Symbols.byKey["Health bar"]
for _, scope in ipairs({ "party", "pets" }) do assert(M.GroupEditor.Open(scope)) end
Tall(pets)
Check(CheckList(pets, PAGE_X, "pets with a symbol", { [petsKey] = true }) == 1, "pets: " .. petsKey .. " shows no symbol")
Symbols.byKey[petsKey] = nil
for _, scope in ipairs({ "party", "pets" }) do assert(M.GroupEditor.Open(scope)) end
Tall(pets)
CheckList(pets, nil, "pets again")
party = Open(mw, "party")
Tall(party)
CheckList(party, PAGE_X, "party after Pets")

local all = assert(M.EditorPilot.Open("all frames"), "All frames did not open")
Tall(all)
Check(CheckList(all, STEP_X, "all frames") == 10, "All frames lists no ten steps")
ui = Open(mw, "player")
Tall(ui)
CheckList(ui, PAGE_X, "player after All frames")
all = assert(M.EditorPilot.Open("all frames"))
Tall(all)
CheckList(all, STEP_X, "all frames after Player")

------------------------------------------------------------------ 5 another homes list (Swing timers, from its parts) shows none
if mw.core.Client.IsForever and mw.core.SwingTimer then
    assert(M.Open("swingtimers"))
    mw:RunTimers()
    local swing = assert(M.cache.swingtimers.editorUI)
    swing.body:SetSize(1250, 540)
    swing:Layout()
    Tall(swing)
    for _, row in ipairs(Shown(swing)) do
        Check(row._msuf2Symbol == nil and Drawn(row) == 0, "swing timers: " .. row.hit.part.key .. " shows a symbol")
    end
end
print(("menu_editor_part_symbols_smoke %s: ok (%d unit and %d group frames, %d home rows, %d checks)"):format(client, #unitScopes,
    #groupScopes, homeRows, checked))
