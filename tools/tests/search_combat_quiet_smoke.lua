-- search_combat_quiet_smoke.lua <repoRoot> [flavor]
-- Combat costs the search nothing: with the menu open on another page and the index build half done,
-- no Lua function of the search runs between the combat edges (timers, tickers, per-frame scripts and
-- combat events included). With the menu open in combat the build pauses and the combat-end signal resumes it.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local mw = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().Open(root, flavor, { page = "opt_misc" })
local M, env, widgets = mw.M, mw.env, mw.world.widgets
local api, state = M.Search._CoreAPI, M.Search._RenderContext.SEARCH_STATE
mw:RunTimers()

-- A clock that moves with the work done, so the build runs in its real slices.
local clock = 0
env.debugprofilestop = function() return clock end
_G.debugprofilestop = env.debugprofilestop
local function Tick() clock = clock + 0.001 end
debug.sethook(Tick, "c")
api.ScheduleSearchInputQuery(nil, "health text", false)
for _ = 1, 20 do widgets:RunTimers(1) end
debug.sethook()
assert(not state.recordsReady and (state.indexQueue or state.sliceTask), "the build was not in progress")

local searchCalls = 0
local getinfo = debug.getinfo
local function Count()
    local source = getinfo(2, "S").source
    if source:find("/Search/", 1, true) or source:find("MSUF_Menu2_Search", 1, true) then searchCalls = searchCalls + 1 end
end
local function IsSearch(fn)
    local source = type(fn) == "function" and getinfo(fn, "S").source or ""
    return source:find("/Search/", 1, true) or source:find("MSUF_Menu2_Search", 1, true)
end
-- Per-frame work: every shown frame's OnUpdate script that belongs to the search, and every ticker.
local function Frames(n)
    for _ = 1, n do
        clock = clock + 16
        widgets:RunTimers(50)
        for _, ticker in ipairs(widgets.tickers or {}) do
            if not ticker.cancelled and IsSearch(ticker.callback) then ticker.callback(ticker) end
        end
        for _, frame in ipairs(widgets.frames) do
            local scripts = rawget(frame, "scripts")
            local onUpdate = scripts and scripts.OnUpdate
            if onUpdate and frame:IsShown() and IsSearch(onUpdate) then onUpdate(frame, 0.016) end
        end
    end
end
-- No frame of the search listens to any event (combat events included).
for _, frame in ipairs(widgets.frames) do
    local scripts, events = rawget(frame, "scripts"), rawget(frame, "events")
    if scripts and IsSearch(scripts.OnEvent) and events and next(events) then
        error("a search frame listens to " .. tostring(next(events)))
    end
end

widgets:EnterCombat()
debug.sethook(Count, "c")
Frames(60)
debug.sethook()
widgets:LeaveCombat()
assert(searchCalls == 0, "search code ran " .. searchCalls .. " Lua calls in combat")

-- Combat closed the menu, which drops the half-built index. Open it again and start a fresh build.
if not M.frame:IsShown() then assert(M.Open("opt_misc") ~= false) end
debug.sethook(Tick, "c")
api.ScheduleSearchInputQuery(nil, "health text", false)
for _ = 1, 20 do widgets:RunTimers(1) end
debug.sethook()
assert(not state.recordsReady and (state.indexQueue or state.sliceTask), "the second build was not in progress")

-- With the menu still open in combat the build pauses: the slice already queued does not run.
searchCalls = 0
widgets:SetCombat(true)
debug.sethook(Count, "c")
Frames(60)
debug.sethook()
assert(searchCalls == 0 and not state.recordsReady,
    "the open menu's build did not pause in combat (" .. searchCalls .. " calls)")
widgets:SetCombat(false)
-- The menu's own combat-end signal resumes it; nobody searches again.
local function CombatEnds()
    local resumed
    for _, frame in ipairs(widgets.frames) do
        local scripts, events = rawget(frame, "scripts"), rawget(frame, "events")
        if scripts and scripts.OnEvent and events and events.PLAYER_REGEN_ENABLED and frame == M.frame.status then
            scripts.OnEvent(frame, "PLAYER_REGEN_ENABLED")
            resumed = true
        end
    end
    if not resumed then
        for _, frame in ipairs(widgets.frames) do
            local scripts, events = rawget(frame, "scripts"), rawget(frame, "events")
            local source = scripts and scripts.OnEvent and getinfo(scripts.OnEvent, "S").source or ""
            if events and events.PLAYER_REGEN_ENABLED and source:find("Window_Chrome", 1, true) then
                scripts.OnEvent(frame, "PLAYER_REGEN_ENABLED")
                resumed = true
            end
        end
    end
    assert(resumed, "no menu frame takes the combat-end signal")
    for _ = 1, 100000 do
        if #widgets.timers == 0 then break end
        clock = clock + 16
        widgets:RunTimers(1)
    end
end
CombatEnds()
local function Answered(query)
    return state.recordsReady and M.searchResultsQuery == query and not M.searchResultsPending and #M.searchResults > 0
end
assert(Answered("health text"), "the build and its query did not resume after combat")

-- A query stopped half-way through its rows on the finished index: the same silence, the same answer after.
state.recentQueries = nil
api.ScheduleSearchInputQuery(nil, "helth", false)
debug.sethook(Tick, "c")
for _ = 1, 1000 do
    if state.request and state.request.job then break end
    widgets:RunTimers(1)
end
debug.sethook()
assert(state.request and state.request.job, "the query was not in progress")
searchCalls = 0
widgets:SetCombat(true)
debug.sethook(Count, "c")
Frames(60)
debug.sethook()
assert(searchCalls == 0 and state.request, "the running query did not pause in combat (" .. searchCalls .. " calls)")
widgets:SetCombat(false)
CombatEnds()
assert(Answered("helth"), "the query did not resume after combat")
print("search_combat_quiet_smoke " .. flavor .. ": 0 search calls in combat, open build and query paused and answered after")
