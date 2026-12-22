-- search_locale_words_slot_smoke.lua <root> <client>
-- The slot for a language's own setting words (Data.LOCALE_SETTING_WORDS, written by
-- tools/search_words/build_search_words.py from setting_words.<locale>.tsv): without a block the search runs on the
-- English words alone; with a block for the menu language its words find their setting, for every unit frame id.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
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
local WORD, ID = "quorbelzank", "menu2.uf_*.auras.custom-container.appearance.cooldown-anchor"
local function Finds()
    for i, rec in ipairs(api.SearchPages(WORD)) do
        local id = field(rec, "controlId")
        if i <= 5 and id and (id:gsub("^menu2%.uf_%a+%.", "menu2.uf_*.")) == ID then return true end
    end
    return false
end

-- 1. No block (as shipped tonight): the search builds and runs; the made-up word finds nothing.
assert(M.SearchData.LOCALE_SETTING_WORDS == nil, "a language block shipped")
api.GetSearchRecords()
Drain()
assert(state.recordsReady and #api.SearchPages("leben text") > 0, "the search does not run without a language block")
assert(not Finds(), "the made-up word already finds the setting")

-- 2. A block for another language changes nothing; one for the menu language adds its words.
M.SearchData.LOCALE_SETTING_WORDS_LOCALE, M.SearchData.LOCALE_SETTING_WORDS = "frFR", ID .. "\t" .. WORD
M.HideSlashMenuAndMinibar(M.frame)
Drain()
state.rank = nil -- a new language builds a new word index (Rank.Reattach refuses another locale)
assert(M.Open("home") ~= false)
api.GetSearchRecords()
Drain()
assert(not Finds(), "another language's block was read")
M.SearchData.LOCALE_SETTING_WORDS_LOCALE = "deDE"
M.SearchData.LOCALE_SETTING_WORDS = ID .. "\tandere worte\n\t" .. WORD
M.HideSlashMenuAndMinibar(M.frame)
Drain()
state.rank = nil
assert(M.Open("home") ~= false)
api.GetSearchRecords()
Drain()
assert(Finds(), "the menu language's block did not find its setting (continuation line)")
print("search_locale_words_slot_smoke " .. flavor .. ": no block runs on English words, the menu language's block counts")
