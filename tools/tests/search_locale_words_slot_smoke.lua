-- search_locale_words_slot_smoke.lua <root> <client>
-- The slot for a language's own setting words (Data.LOCALE_SETTING_IDS and LOCALE_SETTING_WORDS, written by
-- tools/search_words/build_search_words.py from setting_words.<locale>.tsv): a menu keeps only the block of its own
-- language; without a block the search runs on the English words alone; with one its words find their setting, for
-- every unit frame id.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local WORDS = "/MidnightSimpleUnitFrames_Options/Shell/Menu2/Search/MSUF_Menu2_Search_Words.lua"
local function Shipped(locale)
    local shipped = { LOCALE = locale }
    assert(loadfile(root .. WORDS))("Options", shipped)
    local data = shipped.MSUF2.SearchData
    return data.LOCALE_SETTING_WORDS, data.LOCALE_SETTING_WORDS_LOCALE
end
local german, english = Shipped("deDE"), Shipped("enUS")
assert(german and english and german ~= english, "a language block is missing")
local british, name = Shipped("enGB")
assert(british == english and name == "enGB", "British English has no words")
assert(Shipped("frFR") == nil, "a French menu keeps another language's words")

local mw = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().Open(root, flavor, { page = "home", locale = "deDE" })
assert(mw.core.FinalizeLocale() == "deDE", "menu language did not load")
local M = mw.M
-- Menu2 uses these swing timer and castbar labels even without the optional Suite locale addon.
for _, key in ipairs({ "Main hand", "Off hand", "Target name" }) do
    assert(M.Tr(key) ~= key, "Core locale missing " .. key)
end
local api, field = M.Search._CoreAPI, M.Search.StaticIndex.TargetField
local state = M.Search._RenderContext.SEARCH_STATE
local function Drain()
    for _ = 1, 2000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search did not finish")
end
-- Searches a menu built anew with these lists (a new language builds a new word index the same way).
local function Rebuild(locale, ids, words)
    local data = M.SearchData
    data.LOCALE_SETTING_WORDS_LOCALE, data.LOCALE_SETTING_IDS, data.LOCALE_SETTING_WORDS = locale, ids, words
    data.LOCALE_SETTING_DISTINCT = nil
    M.HideSlashMenuAndMinibar(M.frame)
    Drain()
    state.rank = nil
    assert(M.Open("home") ~= false)
    api.GetSearchRecords()
    Drain()
end
local WORD, AREA = "quorbelzank", "menu2.uf_*.auras.*"
local ID = "menu2.uf_*.auras.custom-container.appearance.cooldown-anchor"
-- The setting ids of the first five results; one id stands for every unit frame.
local function Found()
    local ids = {}
    for i, rec in ipairs(api.SearchPages(WORD)) do
        if i > 5 then break end
        ids[i] = tostring(field(rec, "controlId")):gsub("^menu2%.uf_%a+%.", "menu2.uf_*.")
    end
    return " " .. table.concat(ids, " ") .. " ", #ids
end
local function Finds() return Found():find(" " .. ID .. " ", 1, true) ~= nil end

-- 1. No block: the search builds and runs; the made-up word finds nothing.
assert(M.SearchData.LOCALE_SETTING_WORDS == german, "the menu did not load its language's words")
Rebuild(nil, nil)
assert(state.recordsReady and #api.SearchPages("leben text") > 0, "the search does not run without a language block")
assert(not Finds(), "the made-up word already finds the setting")

-- 2. A block for another language changes nothing; one for the menu language adds its words. Several ids share a
-- list; the ids and the words of a list go on in the next line.
Rebuild("frFR", ID, " " .. WORD .. " |")
assert(not Finds(), "another language's block was read")
Rebuild("deDE", "menu2.home.zero\nmenu2.home.one,\n" .. ID .. ",menu2.home.two", " nichts |\n andere worte +\n " .. WORD .. " |")
assert(Finds(), "the menu language's block did not find its setting (continuation line)")

-- 3. A word of a whole area finds settings of that area; one that carries the word itself comes first.
Rebuild("deDE", AREA, " " .. WORD .. " |")
local ids, count = Found()
assert(count == 5 and select(2, ids:gsub(" menu2%.uf_%*%.auras%.", "")) == 5, "an area's word found" .. ids)
Rebuild("deDE", AREA .. "\n" .. ID, " " .. WORD .. " |\n " .. WORD .. " |")
assert(Found():find(" " .. ID .. " ", 1, true) == 1, "an area's word hides the setting that carries it:" .. Found())
-- Forever's search keyboard must clip the preview between UTF-8 characters.
if flavor == "Forever" then
    local keyboard = mw.core.PadNavigation.Keyboard
    local edit = assert(M.nav.searchBox)
    -- The shared menu fixture's cursor methods are no-ops. Use its numeric storage on this field.
    edit.SetCursorPosition, edit.GetCursorPosition = edit.SetValue, edit.GetValue
    local ya = string.char(209, 143)
    local source = string.rep("a", 41) .. "ab" .. ya:rep(5)
    edit:SetText(source)
    edit:SetCursorPosition(41)
    keyboard.Open(edit)
    local function Upvalue(fn, key)
        for i = 1, 60 do
            local name, value = debug.getupvalue(fn, i)
            if name == key then return value end
            if not name then break end
        end
        error("missing keyboard " .. key)
    end
    local line = Upvalue(Upvalue(keyboard.Open, "PaintLine"), "line")
    local function CheckPreview(cursor, suffix)
        assert(edit:GetText() == source and edit:GetCursorPosition() == cursor, "keyboard changed the field or cursor")
        assert(line:GetText():match("|r(.*)$") == suffix, "wrong UTF-8 keyboard preview at byte " .. cursor)
    end
    CheckPreview(41, "ab" .. ya:rep(3))
    keyboard.Press("right")
    CheckPreview(42, "b" .. ya:rep(3))
    keyboard.Press("right")
    CheckPreview(43, ya:rep(4))
    keyboard.Close()
end

print("search_locale_words_slot_smoke " .. flavor .. ": every language keeps its own words, areas give way to settings")
