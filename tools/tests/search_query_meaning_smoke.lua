-- Real navigation search: a FAQ's fixed priority neither outranks the settings
-- a query names nor hides them below the result floor, a word the menu shows
-- as "HP" finds the HP controls, and a word typed without its space finds the
-- known words it joins, in the direct and in the sliced search.
local root, flavor, locale = assert(arg[1]), arg[2] or "Mainline", arg[3] or "enUS"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { page = "home", locale = locale })
local M = mw.M
assert(mw.core.FinalizeLocale() == locale)
local api = M.Search._CoreAPI
local failures, checked = {}, 0
local function Check(ok, message)
    checked = checked + 1
    if not ok then failures[#failures + 1] = message end
end
local function Drain()
    for _ = 1, 400 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search did not finish")
end
api.GetSearchRecords()
Drain()

local textureFAQ = M.Tr("How do I change bar textures, gradients, or outlines?")
local showHPText, levelText = M.Tr("Show HP Text"), M.Tr("Level Text")
local function Find(results, key, label, limit)
    for i = 1, math.min(limit or #results, #results) do
        if results[i].key == key and results[i].label == label then return i end
    end
end
local function Describe(results)
    local out = {}
    for i = 1, math.min(6, #results) do out[i] = tostring(results[i].key) .. ":" .. tostring(results[i].label) end
    return table.concat(out, " | ")
end
-- A sliced search, as the search field and the results page run it.
local function Sliced(query)
    api.OpenSearchResults(query)
    Drain()
    Check(M.searchResultsQuery == query, "sliced search did not finish for " .. query)
    return M.searchResults or {}
end

for _, example in ipairs({
    { "Custom priority", "general.highlightPrioEnabled" }, { "Dispel priority", "general.highlightPrioEnabled" },
    { "Dispel border thickness", "general.highlightBorderThickness" }, { "Cleanse border", "general.dispelOutlineMode" },
    { "player dispell border", "player.dispelOutlineMode" }, { "Party dispel border", "gf_party.dispelOutlineMode" },
    { "Party custom priority", "gf_party.highlightPrioEnabled" }, { "Raid Dispel-Rahmen", "gf_raid.dispelOutlineMode" },
    { "health numbers", "player.showHP" }, { "Lebensanzeige", "player.showHP" },
    { "show percentage", "player.textCenter" }, { "Lebenspunkte in Prozent", "player.textCenter" },
    { "make buffs bigger", "auras3.perUnit.player.layout.buffGroupIconSize" },
    { "Debuffs größer", "auras3.perUnit.player.layout.debuffGroupIconSize" },
    { "make target buffs bigger", "auras3.perUnit.target.layout.buffGroupIconSize" },
    { "Buffs größer machen Ziel", "auras3.perUnit.target.layout.buffGroupIconSize" },
    { "show target health percentage", "target.textCenter" }, { "Ziel Leben in Prozent", "target.textCenter" },
    { "hide combat timer", "gameplay.enableCombatTimer" }, { "Kampfuhr ausblenden", "gameplay.enableCombatTimer" },
    { "remove mana", "player.showPowerBar" }, { "Manaleiste ausblenden", "player.showPowerBar" },
    { "durchsichtig", "player.hpBarAlpha" }, { "remove decimals", "general.frameDefaults.cooldownDecimalSeconds" },
}) do
    local results = Sliced(example[1])
    Check(results[1] and M.Search.StaticIndex.TargetField(results[1], "settingKey") == example[2],
        example[1] .. " missed " .. example[2] .. ": " .. Describe(results))
end

for _, query in ipairs({ "health bar color", "Lebensbalkenfarbe" }) do
    local results = Sliced(query)
    Check(results[1] and results[1].key == "opt_colors", query .. " missed Colors: " .. Describe(results))
end
for _, query in ipairs({ "range indicator", "distance indicator", "Entfernungsanzeige", "Reichweitenanzeige" }) do
    local results = Sliced(query)
    Check(results[1] and results[1].key == "gameplay", query .. " missed the combat crosshair: " .. Describe(results))
end

if locale == "enUS" then
    -- "text" starts "textures" and "health text" starts "health texture": the
    -- texture FAQ's priority must not lift it over the controls those words name.
    for _, query in ipairs({ "text", "health", "health text", "name text", "font" }) do
        local results = api.SearchPages(query)
        Check(Find(results, "opt_bars", textureFAQ, 6) == nil, query .. " still leads with the texture FAQ: " .. Describe(results))
    end
    -- Without the lift, the priority no longer raises the result floor either.
    Check(#api.SearchPages("health text") >= 12, "health text still hides its matches below the FAQ floor")
    Check(#api.SearchPages("name text") >= 12, "name text still hides its matches below the FAQ floor")
    -- A query that names the FAQ's subject keeps the FAQ first, with the settings below it.
    local texture = api.SearchPages("change texture")
    Check(texture[1] and texture[1].label == textureFAQ, "the texture FAQ lost its own question: " .. Describe(texture))
    Check(#texture > 1, "the texture FAQ still hides every texture setting")
    -- Its question names "gradients": the lift keeps it among strong gradient settings.
    Check(Find(api.SearchPages("gradient"), "opt_bars", textureFAQ), "gradient lost the FAQ that names it")

    -- The menu writes health as "HP": "health text" finds the HP text controls.
    local health = api.SearchPages("health text")
    Check(Find(health, "uf_player", showHPText, 6) and Find(health, "uf_target", showHPText, 6),
        "health text does not suggest the HP text of player and target: " .. Describe(health))

    -- Words typed without their space.
    for _, query in ipairs({ "leveltarget", "targetlevel" }) do
        local results = api.SearchPages(query)
        Check(Find(results, "uf_target", levelText, 6), query .. " does not find the target level text: " .. Describe(results))
    end
    local hp = api.SearchPages("hptext")
    Check(Find(hp, "uf_player", showHPText, 6), "hptext does not find the HP text: " .. Describe(hp))
    Check(Find(Sliced("leveltarget"), "uf_target", levelText, 6), "the sliced search does not split leveltarget")
    Check(Find(Sliced("hptext"), "uf_player", showHPText, 6), "the sliced search does not split hptext")
    -- A word that results show by name is a real word and stays as typed.
    for _, query in ipairs({ "mouseover", "tooltip" }) do
        local results = api.SearchPages(query)
        Check(results[1] and results[1].labelNorm:find(query, 1, true), query .. " was split: " .. Describe(results))
    end
    -- A split that matches nothing keeps the query as typed.
    Check(#api.SearchPages("afkempower") == 0, "a split into unrelated words found results")

    -- Short player questions lead with the help or the setting they mean.
    for _, example in ipairs({
        { "undo", "home", "How do I undo a change?" },
        { "breath", "opt_castbar", "How do I change the breath, fatigue, or other timer bars?" },
        { "class color", "opt_colors", "How do I change health, power, or class colors?" },
        { "unlock", "home", "How do I unlock or move frames?" },
    }) do
        local results = api.SearchPages(example[1])
        Check(Find(results, example[2], M.Tr(example[3]), 1), example[1] .. " does not lead with its FAQ: " .. Describe(results))
    end
    -- "hide" and "remove" leave no clause, yet a label that names the verb fits best.
    local hide = api.SearchPages("hide buffs")
    Check(hide[1] and hide[1].labelNorm:find("^hide ") and hide[1].labelNorm:find("buff", 1, true),
        "hide buffs does not lead with a hide switch: " .. Describe(hide))
    local portrait = api.SearchPages("remove portrait")
    Check(portrait[1] and portrait[1].labelNorm == "portrait" and portrait[1].kind == "toggle",
        "remove portrait does not lead with the portrait switch: " .. Describe(portrait))
    -- The timer FAQ opens the Breath timer part, not the general Castbar part. It leaves the Dashboard, so it runs last.
    local breath = api.SearchPages("breath")[1]
    local opened = breath and api.OpenSearchTarget(breath.key, "breath", breath.anchorFallback, nil, breath.route, breath.exactTarget)
    Drain()
    local ui = M.activeKey == "frame_defaults" and M.cache.frame_defaults.editorUI
    Check(opened and ui and ui.inspectedKey == "timer:breath", "the timer FAQ opened " .. tostring(ui and ui.inspectedKey))
elseif locale == "deDE" then
    local target = api.SearchPages("Zielstufe")
    Check(Find(target, "uf_target", levelText, 6), "Zielstufe does not find the target level text: " .. Describe(target))
    -- "Leben" and "Gesundheit" are shown as "HP"; the linking s of "Lebens" is no word.
    for _, query in ipairs({ "Lebenstext", "Gesundheit Text" }) do
        local results = api.SearchPages(query)
        Check(Find(results, "uf_player", showHPText, 6), query .. " does not find the HP text: " .. Describe(results))
    end
    Check(Find(Sliced("Lebenstext"), "uf_player", showHPText, 6), "the sliced search does not split Lebenstext")
    local leben = api.SearchPages("Leben")
    Check(Find(leben, "opt_bars", textureFAQ, 6) == nil, "Leben still leads with the texture FAQ: " .. Describe(leben))
end

if #failures > 0 then
    error(table.concat(failures, "\n"))
end
print(("search query meaning %s/%s: %d checks"):format(flavor, locale, checked))
