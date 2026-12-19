local _, MSUF = ...
local M = MSUF.MSUF2
local T = M.Theme

-- The small picture a parts list shows before a part's name: what the part is, drawn from the menu's own art (its navigation
-- icons, the dropdown chevron, the raid star, the portrait masks) and plain rectangles, or a short text sample. No image file of
-- its own. The All frames steps paint their ten here; the frame pages' lists and another addon's (the public MSUF2 table:
-- MSUF2.PartSymbols) call the same:
--   M.PartSymbols.Paint(row, key, x)  -> true when key (a part, home or step key) has a symbol
-- centers it x from the row's left. Another key repaints the row's own textures, none hides them. A list adds a key of its own
-- with byKey[key] = pieces or { text = "..." }.
local Symbols = {}
M.PartSymbols = Symbols

-- A piece: { file or false (a plain color), width, height, x, y, color or nil (muted), texture coordinates or nil, grey or nil },
-- placed around a point of its owner. Each piece of a pool keeps its own draw level, so the pieces stack in their order.
local EMPTY, FULL = {}, { 0, 1, 0, 1 }
function Symbols.Draw(owner, pool, pieces, point, x, y)
    for i, p in ipairs(pieces) do
        local tex = pool[i]
        if not tex then
            tex = owner:CreateTexture(nil, "ARTWORK", nil, i - 1)
            pool[i] = tex
        end
        local c, uv = p[6] or T.colors.muted, p[7] or FULL
        if p[1] then
            tex:SetTexture(p[1])
            tex:SetVertexColor(c[1], c[2], c[3], 1)
        else
            tex:SetColorTexture(c[1], c[2], c[3], 1)
            tex:SetVertexColor(1, 1, 1, 1)
        end
        tex:SetTexCoord(uv[1], uv[2], uv[3], uv[4])
        tex:SetDesaturated(p[8] == true)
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
local RED, GREEN = { .85, .27, .27 }, { .25, .6, .29 }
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
    Dispel = { { false, 12, 3, 0, 0 }, { false, 3, 12, 0, 0 } },
    ["Status icons"] = { { "Interface\\TargetingFrame\\UI-RaidTargetingIcons", 14, 14, 0, 0, nil, { 0, .25, 0, .25 }, true } },
    ["Whole frame"] = { Outline(16, 11) },
    ["Whole group"] = { { false, 6, 3, -4, 2.5, GREEN }, { false, 6, 3, 4, 2.5, GREEN }, { false, 6, 3, -4, -2.5, GREEN },
        { false, 6, 3, 4, -2.5, GREEN } },
    Sorting = { { T.media.dropdownChevron, 8, 8, -3.5, 0, nil, { 0, 1, 1, 0 } }, { T.media.dropdownChevron, 8, 8, 3.5, 0 } },
    ["Borders and highlights"] = { Outline(12, 12) },
    ["Member targets"] = { Symbols.Nav(2, 0, 0, 14) },
    -- The All frames steps: what a step sets.
    ["Bar color"] = { { false, 28, 12, 0, 0, { .28, .31, .31 } }, Bar(26, 10, 20, { .05, .07, .07 }, { .11, .17, .16 }) },
    Texture = TEXTURE,
}
byKey.Font, byKey.Texts, byKey["Aura icons"] = byKey.Name, byKey["Health text"], byKey.Buffs
byKey["Border and shape"], byKey["Absorbs and effects"] = byKey["Borders and highlights"], byKey.Dispel
Symbols.byKey = byKey

function Symbols.Paint(row, key, x)
    local symbol = byKey[key]
    local pool, text = row._msuf2SymbolPieces, symbol and symbol.text
    if not (symbol or pool) then return false end
    if not pool then
        pool = {}
        row._msuf2SymbolPieces = pool
    end
    Symbols.Draw(row, pool, not text and symbol or EMPTY, "LEFT", x, 0)
    local label = row._msuf2SymbolText
    if text and not label then
        label = T.Font(row, "GameFontHighlightSmall", "", T.colors.muted, "control")
        row._msuf2SymbolText = label
    end
    if label then
        label:ClearAllPoints()
        label:SetPoint("CENTER", row, "LEFT", x, 0)
        label:SetText(text or "")
        label:SetShown(text ~= nil)
    end
    row._msuf2Symbol = symbol and key or nil
    return symbol ~= nil
end
