-- Search both directions through the real index and open the one shared switch.
local root, client, locale = ...
local checkAll = not locale
locale = locale or (client == "Forever" and "deDE" or "enUS")
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local w = World.Open(root, client, { page = "home", locale = locale })
assert(w.core.FinalizeLocale() == locale)
local M = w.M
local api, index = M.Search._CoreAPI, M.Search.StaticIndex
local key = "auras3.shared.roundUpDurationText"
local function Drain()
    for _ = 1, 400 do
        if #w.world.widgets.timers == 0 then return end
        w:RunTimers(1000)
    end
    error("search timers did not drain")
end
local function IsRounding(row)
    return row and index.TargetField(row, "settingKey") == key
end
api.GetSearchRecords()
Drain()
local cases = {
    enUS = { "Numbers round up", "Numbers round down", "How do I round down the numbers on player debuffs?",
        "Why are my buff timers rounded up?", "Can I round the remaining seconds up instead of down?" },
    deDE = { "Zahlen aufrunden", "Zahlen abrunden", "Wie runde ich die Zahlen bei meinen Debuffs ab?",
        "Wo kann ich das Aufrunden der Restzeit ausschalten?", "Warum werden die Sekunden abgerundet?" },
    esES = { "redondear números hacia arriba", "redondear números hacia abajo", "¿Cómo redondeo hacia abajo los segundos de mis perjuicios?" },
    frFR = { "arrondir les nombres au supérieur", "arrondir les nombres à l’inférieur", "Comment arrondir la durée des affaiblissements vers le bas ?" },
    itIT = { "arrotondare i numeri per eccesso", "arrotondare i numeri per difetto", "Come arrotondo per difetto i secondi dei debuff?" },
    ptBR = { "arredondar números para cima", "arredondar números para baixo", "Como arredondar a duração dos efeitos para baixo?" },
    ruRU = { "округление чисел вверх", "округление чисел вниз", "Как округлять оставшееся время отрицательных эффектов вниз?" },
    koKR = { "숫자 올림", "숫자 내림", "약화 효과의 남은 시간을 내림하려면 어떻게 하나요?" },
    zhCN = { "数字向上取整", "数字向下取整", "怎么让减益效果的剩余时间向下取整？" },
    zhTW = { "數字無條件進位", "數字無條件捨去", "如何讓減益效果的剩餘時間無條件捨去？" },
}
cases.enGB, cases.esMX = cases.enUS, cases.esES
if client ~= "Mainline" and client ~= "Forever" then
    for _, query in ipairs(cases[locale]) do
        for _, row in ipairs(api.SearchPages(query)) do assert(not IsRounding(row), "unsupported switch on " .. client) end
    end
    print("PASS rounding hidden " .. client)
    return
end
local function Check(query)
    local first = api.SearchPages(query)[1]
    assert(IsRounding(first), query .. " -> " .. tostring(first and first.label))
end
for _, query in ipairs({ "Numbers round up", "Numbers round down", "round up", "round down", "rounddown",
    "round up/down", "numbers round up down", "round numbers down", "round numbers up",
    "Abrunden", "do aura icons round up or down", "round up text on buff icons",
    "I numeri dei timer delle aure vengono arrotondati per eccesso o per difetto?",
    "duration rounding", "rounding cooldown numbers", "How can I stop rounding up my debuff timers?" }) do Check(query) end
if checkAll then
    for lang, words in pairs(cases) do
        if lang ~= "enGB" and lang ~= "esMX" then
            for _, query in ipairs(words) do Check(query) end
        end
    end
else
    for _, query in ipairs(cases[locale]) do Check(query) end
end
for _, query in ipairs({ "round corners", "round frames", "Ecken abrunden", "health numbers", "round up HP numbers",
    "round buffs", "runde Debuffs", "Spielerrahmen abrunden", "Gruppenrahmen abgerundet", "프레임을 위로 올려서",
    "round buff icons", "rounded debuff icons", "Rahmen abrunden", "runde Buff Icons", "버프 내림차순",
    "castbar rounding", "CDM round up", "numbers", "countdown" }) do
    assert(not IsRounding(api.SearchPages(query)[1]), "unrelated query redirected: " .. query)
end
for _, query in ipairs({ "round frames", "Rahmen abrunden" }) do
    local first = api.SearchPages(query)[1]
    assert(first and index.TargetField(first, "settingKey") == "bars.roundedFramesEnabled", query)
end
local question = cases[locale][3]
api.OpenSearchResults(question)
Drain()
local row = assert(M.searchResults and M.searchResults[1])
assert(IsRounding(row), "sliced search lost " .. question)
local opened, anchor, exact = api.OpenSearchTarget(row.key, question, row.label, nil, row.route, row.exactTarget)
Drain()
local ui = M.activeKey == "frame_defaults" and M.cache.frame_defaults.editorUI
assert(opened and anchor and exact and ui and ui.inspectedKey == "Cooldown text" and ui.inspectedSetting.savedKey == key, question)
assert(w.core.MSUF_Auras3.RoundUpDurationText(), "search changed the toggle")
print("PASS rounding search " .. client .. "/" .. locale)
