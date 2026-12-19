local _, MSUF = ...
local M = MSUF.MSUF2
local T = M.Theme

-- The small picture a parts list shows before a part's name: what the part is, drawn from the menu's own art (its navigation
-- icons, the dropdown chevron, the raid star, the portrait masks) and plain rectangles, or a short text sample. No image file of
-- its own. The frame pages' parts lists and the All frames steps get theirs from PaintListRow (below); another addon's list (the
-- public MSUF2 table: MSUF2.PartSymbols) calls the same:
--   M.PartSymbols.Paint(row, key, x, off)  -> true when key (a part, home or step key) has a symbol
-- centers it x from the row's left, muted when off. Another key repaints the row's own textures, none hides them. A list adds a
-- key of its own with byKey[key] = pieces or { text = "..." }.
local Symbols = {}
M.PartSymbols = Symbols
-- The symbol's column in a list row; the name stands 6 after it.
Symbols.COLUMN = 34

-- A piece: { file or false (a plain color), width, height, x, y, color or nil (muted), texture coordinates or nil, grey or nil },
-- placed around a point of its owner. Each piece of a pool keeps its own draw level, so the pieces stack in their order. Off: grey
-- and faint, as a disabled control.
local EMPTY, FULL, OFF_ALPHA = {}, { 0, 1, 0, 1 }, 0.42
function Symbols.Draw(owner, pool, pieces, point, x, y, off)
    local alpha = off and OFF_ALPHA or 1
    for i, p in ipairs(pieces) do
        local tex = pool[i]
        if not tex then
            tex = owner:CreateTexture(nil, "ARTWORK", nil, i - 1)
            pool[i] = tex
        end
        local c, uv = p[6] or T.colors.muted, p[7] or FULL
        if p[1] then
            tex:SetTexture(p[1])
            tex:SetVertexColor(c[1], c[2], c[3], alpha)
            tex:SetDesaturated(off or p[8] == true)
        else
            -- A plain color may ignore desaturation in the client: off paints its grey (luminance) instead.
            local r, g, b = c[1], c[2], c[3]
            if off then
                r = .299 * r + .587 * g + .114 * b
                g, b = r, r
            end
            tex:SetColorTexture(r, g, b, 1)
            tex:SetVertexColor(1, 1, 1, alpha)
            tex:SetDesaturated(false)
        end
        tex:SetTexCoord(uv[1], uv[2], uv[3], uv[4])
        tex:SetSize(p[2], p[3])
        tex:ClearAllPoints()
        tex:SetPoint("CENTER", owner, point, x + p[4], y + p[5])
        tex:Show()
    end
    for i = #pieces + 1, #pool do pool[i]:Hide() end
end
-- A cell of the navigation icon atlas (8 x 8).
function Symbols.Nav(col, row, x, size)
    size = size or 16
    return { T.media.navIcons, size, size, x or 0, 0, nil, { col / 8, (col + 1) / 8, row / 8, (row + 1) / 8 } }
end

local function Outline(w, h, color)
    local x, y = (w - 2) / 2, (h - 2) / 2
    return { false, w, 2, 0, y, color }, { false, w, 2, 0, -y, color }, { false, 2, h, -x, 0, color }, { false, 2, h, x, 0, color }
end
-- A bar: its back, and its fill from the left.
local function Bar(w, h, fill, back, color)
    return { false, w, h, 0, 0, back }, { false, fill, h, (fill - w) / 2, 0, color }
end
local RED, GREEN, ROSE = { .85, .27, .27 }, { .25, .6, .29 }, { .88, .24, .42 }
local function Icon(color)
    local pieces = { Outline(12, 12, color) }
    pieces[5] = { false, 4, 4, 0, 0, color }
    return pieces
end
local masks = MSUF.UFVisuals and MSUF.UFVisuals.PORTRAIT_MASKS or EMPTY
local DIAMOND = masks.DIAMOND or "Interface\\Buttons\\WHITE8x8"
local TEXTURE = { { false, 28, 12, 0, 0, { .23, .44, .42 } } }
for i = 0, 4 do TEXTURE[#TEXTURE + 1] = { false, 3, 12, 5.5 * i - 11, 0, { .30, .54, .52 } } end
local byKey = {
    ["Health bar"] = { Bar(20, 9, 13, { .04, .05, .05 }, GREEN) },
    ["Power bar"] = { { false, 16, 5, 0, 0, { .2, .42, .9 } } },
    Castbar = { Bar(22, 8, 14, { .14, .13, .17 }, { .62, .55, .96 }) },
    ["Class resource"] = { { DIAMOND, 8, 8, -4.5, 0 }, { DIAMOND, 8, 8, 4.5, 0 } },
    Portrait = { Symbols.Nav(1, 0, 0, 14) },
    Name = { text = "Aa" },
    ["Health text"] = { text = "72%" },
    ["Power text"] = { text = "52" },
    Buffs = Icon(),
    Debuffs = Icon(RED),
    ["My dots"] = Icon(ROSE),
    Dispel = { { false, 12, 3, 0, 0 }, { false, 3, 12, 0, 0 } },
    ["Status icons"] = { { "Interface\\TargetingFrame\\UI-RaidTargetingIcons", 14, 14, 0, 0, nil, { 0, .25, 0, .25 }, true } },
    ["Whole frame"] = { Outline(16, 11) },
    ["Whole group"] = { { false, 6, 3, -4, 2.5, GREEN }, { false, 6, 3, 4, 2.5, GREEN }, { false, 6, 3, -4, -2.5, GREEN },
        { false, 6, 3, 4, -2.5, GREEN } },
    Sorting = { { T.media.dropdownChevron, 8, 8, -3.5, 0, nil, { 0, 1, 1, 0 } }, { T.media.dropdownChevron, 8, 8, 3.5, 0 } },
    ["Borders and highlights"] = { Outline(12, 12) },
    ["Member targets"] = { Symbols.Nav(2, 0, 0, 14) },
    -- Your own artwork, in layers.
    ["Extra textures"] = { Symbols.Nav(5, 1, 0, 14) },
    -- The All frames steps: what a step sets.
    ["Bar color"] = { { false, 28, 12, 0, 0, { .28, .31, .31 } }, Bar(26, 10, 20, { .05, .07, .07 }, { .11, .17, .16 }) },
    Texture = TEXTURE,
}
byKey.Font, byKey.Texts, byKey["Aura icons"] = byKey.Name, byKey["Health text"], byKey.Buffs
byKey["Border and shape"], byKey["Absorbs and effects"] = byKey["Borders and highlights"], byKey.Dispel
Symbols.byKey = byKey

function Symbols.Paint(row, key, x, off)
    local symbol = byKey[key]
    local pool, text = row._msuf2SymbolPieces, symbol and symbol.text
    if not (symbol or pool) then return false end
    if not pool then
        pool = {}
        row._msuf2SymbolPieces = pool
    end
    Symbols.Draw(row, pool, not text and symbol or EMPTY, "LEFT", x, 0, off)
    local label = row._msuf2SymbolText
    if text and not label then
        label = T.Font(row, "GameFontHighlightSmall", "", T.colors.muted, "control")
        row._msuf2SymbolText = label
    end
    if label then
        label:ClearAllPoints()
        label:SetPoint("CENTER", row, "LEFT", x, 0)
        label:SetText(text or "")
        label:SetAlpha(off and OFF_ALPHA or 1)
        label:SetShown(text ~= nil)
    end
    row._msuf2Symbol = symbol and key or nil
    return symbol ~= nil
end

-- The one place that decides a parts list row's symbol (EditorShellPanels' PaintListRow, after the home painters). The frame pages
-- show them (PAGES), another editor's list (Swing timers) none. A row shows the symbol of its home, or in the column below of its
-- part (a list without homes, a search hit no home holds); a step's stands after the step's number (FrameDefaultsSteps places that
-- name). A setting, the fold and a key without a symbol show none. An off part's symbol is muted like its row (row.off, set by the
-- painters before).
-- A frame whose parts have symbols keeps their column on every row of its list (Indent): each name, a setting's too, starts that
-- much further right and is that much narrower, with or without a symbol; a frame with none (Pets) keeps its names in place. The
-- frame decides it, not the rows in view, so a search or a fold never moves the names.
-- A part's symbol is one small frame of the list (ui.symbolHolders, Paint draws into it once) that moves to the row showing the
-- part: another frame whose list shifts by a part moves the symbols along and paints none again, a symbol is painted again only
-- when its part's off state changes.
local PAGES = { unitframes = true, groupframes = true, framedefaults = true }
local PAGE_X, INDENT = 8 + Symbols.COLUMN / 2, Symbols.COLUMN + 6
-- Read by EditorShellPanels' List.Layout before a list is measured; the painters read ui.nameIndent.
function Symbols.Indent(ui)
    local list = ui.homes or ui.parts
    if ui.symbolList ~= list then
        ui.symbolList, ui.nameIndent = list, 0
        for _, item in ipairs(PAGES[ui.mod.id] and list or EMPTY) do
            if byKey[item.key] and not item.step then
                ui.nameIndent = INDENT
                break
            end
        end
    end
    return ui.nameIndent
end
local function Holder(ui, key, row)
    local holders = ui.symbolHolders
    if not holders then
        holders = {}
        ui.symbolHolders = holders
    end
    local holder = holders[key]
    if not holder then
        holder = CreateFrame("Frame", nil, row)
        holder:SetSize(1, 1)
        holders[key] = holder
    end
    return holder
end
function Symbols.PaintListRow(ui, row, hit)
    local off = row.off
    -- An unchanged row (a refresh, a reopen) keeps all of it.
    if row.symbolHit == hit and row.symbolOff == off then return end
    local home, indent = hit.home, ui.nameIndent
    local key = PAGES[ui.mod.id] and not hit.setting and (home and home.key or indent > 0 and hit.part.key)
    key = byKey[key] and key or nil
    -- Another entry of the same part in the same state (another frame's list) keeps its symbol and name as they stand.
    local same = key == row._msuf2Symbol and off == row.symbolOff
    row.symbolHit, row.symbolOff = hit, off
    if same and (home or (row.nameX or 8) == 8 + indent) then return end
    local holders = ui.symbolHolders
    local holder, shown = key and (holders and holders[key] or Holder(ui, key, row)), row.symbolHolder
    if shown ~= holder then
        if shown and shown.row == row then
            shown:Hide()
            shown.row = nil
        end
        if holder then
            -- The row it leaves paints its own entry again. It shows while it has a row (holder.row); it moves only from another
            -- row (a list that shifted back finds it where it stood).
            local left = holder.row
            if left then left.symbolHolder, left._msuf2Symbol, left.symbolHit = nil, nil, nil end
            if holder.on ~= row then
                holder:SetParent(row)
                holder:ClearAllPoints()
                holder:SetPoint("LEFT", row, "LEFT", 0, 0)
                holder.on = row
            end
            if not left then holder:Show() end
            holder.row = row
        end
        row.symbolHolder, row._msuf2Symbol = holder, key
    end
    if holder and (holder._msuf2Symbol ~= key or holder.symbolOff ~= off) then
        holder.symbolOff = off
        Symbols.Paint(holder, key, indent > 0 and PAGE_X or M.FrameDefaultsSteps.SYMBOL_X, off)
    end
    -- A home's name UnitEditorHomes' PaintHomeRow places after the column; another row's (a part, a setting) moves here.
    if not home and (row.nameX or 8) ~= 8 + indent then
        local label = row._msuf2Label
        label:ClearAllPoints()
        label:SetPoint("LEFT", row, "LEFT", 8 + indent, 0)
        row.nameX = 8 + indent
    end
end
