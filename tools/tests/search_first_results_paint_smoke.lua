-- search_first_results_paint_smoke.lua <root> <client>
-- The first search of a session builds the index over several frames. When that build ends, the suggestion list
-- under the header field shows the matches by itself: no further key press is needed, whenever the typing pause
-- (the debounce timer) ends relative to the build.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()

-- Frame-by-frame clock: zero-delay timers run on the next frame, delayed ones once their time has passed.
local function Run(mw, env, state, frames)
    local timers = mw.world.widgets.timers
    for _ = 1, frames do
        state.now = state.now + 16
        local due, keep = {}, {}
        for _, entry in ipairs(timers) do
            entry.at = entry.at or (state.now + (entry.delay or 0) * 1000)
            if entry.at <= state.now then due[#due + 1] = entry else keep[#keep + 1] = entry end
        end
        for i = #timers, 1, -1 do timers[i] = nil end
        for _, entry in ipairs(keep) do timers[#timers + 1] = entry end
        for _, entry in ipairs(due) do
            if not entry.cancelled then entry.callback() end
        end
        if #timers == 0 then return true end
    end
    return #timers == 0
end

local function FirstSearch(debounceFrames, keyFrames)
    local mw = MenuWorld.Open(root, flavor, { open = false, clientScriptBindings = true, locale = "enUS" })
    local M, env = mw.M, mw.env
    local palettes, create = {}, M.CreateNavSearchPalette
    M.CreateNavSearchPalette = function(...)
        local palette = create(...)
        palettes[#palettes + 1] = palette
        return palette
    end
    M.BuildFirstLoadDashboardScene = function() return false end
    assert(M.Open("home") ~= false)
    mw:RunTimers()
    MenuWorld.FireVisibilityScripts(M.frame)
    local box = M.nav.searchBox
    local palette
    for _, item in ipairs(palettes) do if item.searchBox == box then palette = item end end
    assert(palette, "navigation suggestions were not created")
    local state = { now = 0 }
    -- Each build slice costs a few milliseconds of real time; the build spans many frames.
    env.debugprofilestop = function() state.now = state.now + 0.25 return state.now end
    local focused = true
    function box:HasFocus() return focused end
    env.GetCurrentKeyBoardFocus = function() return box end
    local query = "health text"
    if keyFrames then
        -- Letter by letter, a few frames apart, as a player types.
        for n = 1, #query do
            box:SetText(query:sub(1, n))
            MenuWorld.FireScript(box, "OnTextChanged", true)
            Run(mw, env, state, keyFrames)
        end
    else
        box:SetText(query)
        MenuWorld.FireScript(box, "OnTextChanged", true)
        assert(palette:IsShown() and palette.status:GetText() == M.Tr("Searching settings..."),
            "the first keystroke did not show the pending list")
    end
    -- Hold the typing pause back for a number of frames, then let everything run out.
    local timers = mw.world.widgets.timers
    for _, entry in ipairs(timers) do
        if (entry.delay or 0) > 0 then entry.at = state.now + debounceFrames * 16 end
    end
    assert(Run(mw, env, state, 20000), "the first search never finished")
    assert(M.searchResultsQuery == "health text" and #M.searchResults > 0, "the first search found nothing")
    assert(palette:IsShown() and #palette.visibleResults > 0,
        "debounce after " .. debounceFrames .. " frames: the list kept 'Searching settings...' after the build ended")
    assert(not palette.status:IsShown(), "the pending label stayed beside the results")
end

for _, frames in ipairs({ 0, 1, 3, 10, 40, 200 }) do FirstSearch(frames) end
for _, keyFrames in ipairs({ 1, 2, 5, 12 }) do FirstSearch(3, keyFrames) end

-- A long result path keeps its last place, which tells look-alike rows apart.
local text = MenuWorld.Open(root, flavor, { open = false, locale = "enUS" }).M.Search.Text
local ShortPath, ShortLabel = text.ShortPath, text.ShortLabel
assert(ShortPath("Frames > Unit Frames > All frames > Castbar > Interrupt and latency", 48)
    == "... > Castbar > Interrupt and latency", "a long path lost its last place")
assert(ShortPath("Combat > Swing Timers > Main hand", 48) == "Combat > Swing Timers > Main hand", "a short path changed")
assert(#ShortPath("Frames > " .. string.rep("x", 60), 48) == 48, "an overlong last place was not cut")
-- The limits count letters: Cyrillic takes two bytes a letter, Hangul three bytes and the width of two Latin letters.
local query, long = "дракон элитных и редких", string.rep("ж", 40)
assert(ShortLabel(query, 34) == query, "a short Russian query was cut")
assert(ShortLabel(long, 34) == string.rep("ж", 31) .. "...", "a long Russian query is not cut after its letters")
local path = "Фреймы > Фреймы игроков > Цель"
assert(ShortPath(path, 48) == path, "a short Russian path was cut")
assert(ShortPath("Фреймы > Фреймы игроков > Все фреймы > Полоса применения > Прерывание", 48)
    == "... > Полоса применения > Прерывание", "a long Russian path lost its last place")
assert(ShortPath("프레임 > 유닛 프레임 > 대상", 32) == "프레임 > 유닛 프레임 > 대상", "a short Korean path was cut")
assert(ShortPath("프레임 > 유닛 프레임 > 모든 프레임 > 시전 바", 32) == "... > 모든 프레임 > 시전 바", "a wide Korean path fills more than its row")
print("search_first_results_paint_smoke: ok")
