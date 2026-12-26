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
-- The editor names the HP text switch "HP Text"; the index shows the editor's label.
local showHPText, levelText = M.Tr("HP Text"), M.Tr("Level Text")
local function Find(results, key, label, limit)
    for i = 1, math.min(limit or #results, #results) do
        local row = results[i]
        if row.key == key and row.label == label then return i end
        -- One result stands for the same setting on several frames (folding); its frames count.
        for _, member in ipairs(row.foldMembers or {}) do
            if member.key == key and member.label == label then return i end
        end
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
    { "Wie blende ich meinen Zielrahmen aus?", "target.enabled" },
    { "How do I make my target buffs bigger?", "auras3.perUnit.target.layout.buffGroupIconSize" },
    { "Wie kann ich die Buffs auf meinem Ziel größer machen?", "auras3.perUnit.target.layout.buffGroupIconSize" },
    { "How do I make the debuffs on my pet smaller?", "auras3.perUnit.pet.layout.debuffGroupIconSize" },
    { "How can I hide the mana bar on my target?", "target.showPowerBar" },
    { "Wie blende ich die Manaleiste beim Ziel aus?", "target.showPowerBar" },
    { "Can you please show me how to display health as a percentage on the target?", "target.textCenter" },
    { "Wie zeige ich das Leben meines Ziels in Prozent an?", "target.textCenter" },
    { "Where do I turn off the combat timer?", "gameplay.enableCombatTimer" },
    { "combat time", "gameplay.enableCombatTimer" }, { "Kampfzeit ausschalten", "gameplay.enableCombatTimer" },
    { "Wie schalte ich den Kampftimer aus?", "gameplay.enableCombatTimer" },
    { "How do I change my health bar to class colors?", "player.healthColorMode" },
    { "How do I make my target’s buffs bigger?", "auras3.perUnit.target.layout.buffGroupIconSize" },
    { "How do I hide my target's mana bar?", "target.showPowerBar" },
    { "target hp %", "target.textCenter" },
    { "How can I hide the mana bar on my target of target?", "targettarget.showPowerBar" },
    { "Wie blende ich die Manaleiste beim Ziel des Ziels aus?", "targettarget.showPowerBar" },
    { "How do I turn off the portrait?", "player.portraitMode" },
    { "Can I turn on class colors for my target?", "target.healthColorMode" },
    { "How do I make my name bigger?", "player.nameFontSize" },
    { "Where do I change party frame width?", "gf_party.width" },
    { "Wie ändere ich die Höhe der Raidframes?", "gf_raid.height" },
    { M.Tr("How do I hide the combat timer?"), "gameplay.enableCombatTimer" },
    { "Why can't I see my target frame?", "target.enabled" },
    { "Can I turn off the target castbar?", "general.castbarTargetBackendBeforeHide" },
    { "Custom priority", "general.highlightPrioEnabled" }, { "Dispel priority", "general.highlightPrioEnabled" },
    { "Dispel border thickness", "general.highlightBorderThickness" }, { "Cleanse border", "general.dispelOutlineMode" },
    { "player dispell border", "player.dispelOutlineMode" }, { "Party dispel border", "gf_party.dispelOutlineMode" },
    { "Party custom priority", "gf_party.highlightPrioEnabled" }, { "Raid Dispel-Rahmen", "gf_raid.dispelOutlineMode" },
    { "show only my debuff on target", "auras3.perUnit.target.filters.debuffs.onlyMine" },
    { "Zeige nur meine Debuffs auf dem Ziel", "auras3.perUnit.target.filters.debuffs.onlyMine" },
    { "Wie blende ich die Stufenzahl am Ziel aus?", "target.showLevelIndicator" },
    { "can the party hp bars show missing health instead", "gf_party.textCenter" },
    { "pet buffs are taking up half the screen", "auras3.perUnit.pet.layout.buffGroupIconSize" },
    { "turn off mouseover tooltip combat", "general.unitTooltipMode" },
    { "Can I hide raid names?", "gf_raid.showName" },
    { "Gruppenrahmen untereinander", "gf_party.growth" },
    { "Can I get the raid frames in groups of five?", "gf_raid.unitsPerColumn" },
    { "raid frames in groups of 10", "gf_raid.unitsPerColumn" },
    { "Wie kann ich die Namen über Gruppenmitgliedern kürzen?", "gf_party.nameMaxChars" },
    { "shorten raid names", "gf_raid.nameMaxChars" },
    { "Can I show the spell icon on my target castbar?", "general.castbarTargetShowIcon" },
    { "How do I make enemy castbars show the spell icon?", "general.castbarTargetShowIcon" },
    { "my debuffs are on the wrong side of my frame", "auras3.perUnit.player.layout.debuffAnchor" },
    { "where is the buff anchor for target", "auras3.perUnit.target.layout.buffAnchor" },
    { "my targets health number disappears when fighting", "target.showHP" },
    { "Kann ich die Energieleiste beim Spieler verstecken?", "player.showPowerBar" },
    { "party frames grow sideways", "gf_party.growth" },
    { "party health text as percent pls", "gf_party.textCenter" },
    { "Raid Leben in Prozent", "gf_raid.textCenter" },
    { "castbar timer decimals", "general.castbarPlayerTimeFormat" },
    { "why are my target cast times missing", "general.showTargetCastTime" },
    { "Nachkommastellen der Zielzauberleiste", "general.castbarTargetTimeFormat" },
    { "my buff icons are tiny", "auras3.perUnit.player.layout.buffGroupIconSize" },
    { "show only my debuffs on target", "auras3.perUnit.target.filters.debuffs.onlyMine" },
    { "Nur eigene Buffs auf dem Ziel", "auras3.perUnit.target.filters.buffs.onlyMine" },
    { "buffs on my frame sort by duration", "auras3.perUnit.player.layoutShared.buffSortMethod" },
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

-- A switch word alone finds the settings that name it. One that no row carries ("hiding") ends the search as well.
for _, query in ipairs({ "show", "hiding", "verstecken", "show hiding" }) do
    local results = Sliced(query)
    Check(#results > 0 or not query:find("show", 1, true), query .. " found nothing")
end

for _, query in ipairs({ "class color", "Class colours", "How do I change the class colors?",
    "Wie kann ich die Klassenfarben ändern?", "class cloor", "clss colro" }) do
    local results = Sliced(query)
    Check(results[1] and results[1].key == "opt_colors", query .. " missed Colors: " .. Describe(results))
end

local focus = Sliced("Fokus Zauberleiste zeigt keine Zeit an")[1]
Check((focus and M.Search.StaticIndex.TargetField(focus, "settingKey") == "general.showFocusCastTime" or false)
    == (flavor ~= "Vanilla"), "focus cast time should only be suggested on clients with a focus unit")
local unrelated = Sliced("only buffs on my target")[1]
Check(not unrelated or not unrelated.exactQueryHit, "the owner of a frame is not the caster of its buffs")
local frame = Sliced("How do I change the size of my target frame?")
Check(frame[1] and frame[1].editKey == "target" and Find(frame, "uf_target", M.Tr("Target"), 6),
    "target popup or normal frame editor missing: " .. Describe(frame))
for _, pair in ipairs({
    { "MSUF Edit Mode", "" }, { M.Tr("Edit Mode"), "" }, { "move player", "player" }, { "player sizing", "player" },
    { "Wie kann ich die Größe des Zielrahmens ändern?", "target" },
    { "Wie verschiebe ich den Zielrahmen?", "target" }, { "target of target position", "targettarget" },
    { "Where do I move my target castbar?", "castbar_target" }, { "Größe der Spielerzauberleiste", "castbar_player" },
    { "make my target bar bigger", "target" }, { "Zielbalken breiter machen", "target" },
    { "make my player bars thinner", "player" }, { "move the target frame outta the way", "target" },
    { "move target auras", "aura_target" }, { "move party frames", "gf_party" }, { "Raid positioning", "gf_raid" },
}) do
    local rows = Sliced(pair[1])
    Check(rows[1] and rows[1].editKey == pair[2], pair[1] .. " missed " .. pair[2] .. ": " .. Describe(rows))
end
for _, input in ipairs({ "target name font size", "castbar text position", "class color", "move pet auras", "player target position" }) do
    local rows = Sliced(input)
    Check(not rows[1] or rows[1].editKey == nil, input .. " offered the wrong edit target")
end
local mythic = Sliced("move mythic raid")
Check((mythic[1] and mythic[1].editKey == "gf_mythicraid" or false) == mw.core.Client.SupportsGroupKind("mythicraid"),
    "Mythic Raid shortcut ignored the current client")
local resource = mw.core.EditModeController.Registry.Get("classpower")
if resource and not resource.getFrame() then
    local absent = Sliced("position class resource")
    Check(not absent[1] or not absent[1].editKey, "missing resource frame offered an empty popup")
end
Check(not mw.core.EditMode.IsActive(), "scoring started Edit Mode")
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
    local ui = M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI and M.cache.uf_editor.editorUI.scope == "player" and M.cache.uf_editor.editorUI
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

-- A broad request belongs to the aura workspace, not a random nameplate lane.
for _, query in ipairs({ "How do I configure buffs and debuffs?", "Wie konfiguriere ich Buffs und Debuffs?" }) do
    local results = Sliced(query)
    Check(results[1] and results[1].key == "auras3_styling", query .. " missed Aura Style: " .. Describe(results))
end

-- A switch on the entire plate competes with the much more literal interrupt switch.
M.RegisterSearchProvider("test-plate-switches", function()
    return {
        { pageKey = "opt_bars", label = "Enable", kind = "toggle", hint = "Nameplates > Enemy > Whole nameplate",
            settingKey = "msufsuite.nameplates.enemySkinEnabled" },
        { pageKey = "opt_bars", label = "Player class colors", kind = "dropdown", hint = "Nameplates > Health bar",
            settingKey = "msufsuite.nameplates.classColors" },
    }
end)
for _, example in ipairs({
    { "How do I disable enemy nameplates?", "enemySkinEnabled" },
    { "Wie schalte ich die feindlichen Namensplaketten aus?", "enemySkinEnabled" },
    { "Where is the setting for class colors on nameplates?", "classColors" },
    { "Wie ändere ich die Klassenfarben der Namensplaketten?", "classColors" },
}) do
    local results = Sliced(example[1])
    Check(results[1] and M.Search.StaticIndex.TargetField(results[1], "settingKey") == "msufsuite.nameplates." .. example[2],
        example[1] .. " missed " .. example[2] .. ": " .. Describe(results))
end
M.RegisterSearchProvider("test-plate-switches", nil)

for _, query in ipairs({ "what aggro settings", "Where is aggro?", "What aggro settings do we have?", "Welche Aggro Einstellungen gibt es?" }) do
    local rows = Sliced(query)
    Check(rows[1] and rows[1].answer and rows[1].exactTarget.settingKey == "general.aggroOutlineMode", "missing aggro guide for " .. query)
    Check(#rows >= 3, "missing related aggro controls")
    for _, row in ipairs(rows) do Check(row.key ~= "suite_tooltips" or row.exactTarget.settingKey == "msufsuite.tooltipDetails.unitThreatPercent",
        "unrelated tooltip in threat results") end
end
local guide = Sliced("Where is aggro?")[1]
Check(guide and guide.answer and M.Search._RenderContext.SEARCH_STATE.settingKeys.guides.border.answer == nil, "answer leaked onto a shared row")
Check(M.Search.Text.ScopedTarget("Can I see when an ability becomes usable again?") == "msufsuite.cooldownManager.ess_readyPulse",
    "cooldown editor missed a readiness question")
Check(M.Search.Text.ScopedTarget("Wie kann ich einen Zauber hervorheben wenn er bereit ist") == "msufsuite.cooldownManager.ess_readyGlow",
    "cooldown editor missed a glow question")
-- The keyboard language may differ from the menu. Exercise every script
-- against the same live target registry, including editor-only lookups.
local searchText = M.Search.Text
local cdm = "msufsuite.cooldownManager."
for _, q in ipairs({
    -- enUS
    { "How do I get a big icon in the center of the screen when my cooldown is over?",
        "What aggro settings do we have?", "How do I change party spacing?",
        "How do I hear a sound when my spell is ready?" },
    -- enGB
    { "Can my spell pop up in the centre when it comes off cooldown?",
        "Where is my threat border?", "Where are the gaps between party members?",
        "Can I get a beep when my ability is ready?" },
    -- deDE
    { "Wie bekomme ich ein großes Symbol in der Mitte wenn der Zauber wieder bereit ist?",
        "Welche Aggro Einstellungen gibt es?", "Wie ändere ich den Abstand der Gruppenmitglieder?",
        "Kann ich einen Ton hören wenn mein Zauber bereit ist?" },
    -- esES
    { "¿Cómo puedo hacer que aparezca el icono en el centro cuando termine el tiempo de reutilización?",
        "¿Dónde están los ajustes de amenaza?", "¿Cómo cambiar el espacio entre los marcos de grupo?",
        "Quiero escuchar un sonido cuando mi hechizo esté listo" },
    -- esMX
    { "¿Cómo mostrar el icono en el centro cuando mi habilidad esté lista?",
        "¿Dónde puedo encontrar la amenaza?", "¿Cómo puedo cambiar la separación del grupo?",
        "¿Cómo hacer que suene cuando mi habilidad esté lista?" },
    -- frFR
    { "Comment faire clignoter une icône au milieu de l'écran quand un sort est prêt ?",
        "Où sont les réglages de menace ?", "Comment modifier l'espacement des cadres de groupe ?",
        "Quand mon sort est prêt je veux entendre un son" },
    -- itIT
    { "Come posso far lampeggiare l'icona al centro quando l'abilità è pronta?",
        "Dove trovo le impostazioni della minaccia?", "Come cambiare la distanza tra i riquadri del gruppo?",
        "Come posso sentire un suono quando l'abilità è pronta?" },
    -- ptBR
    { "Como fazer o ícone piscar no centro da tela quando a habilidade estiver pronta?",
        "Onde estão as configurações de ameaça?", "Como mudar o espaçamento entre os quadros do grupo?",
        "Quero ouvir um som quando a habilidade estiver pronta" },
    -- ruRU
    { "Как показать значок в центре экрана, когда способность снова готова?",
        "Где настройки угрозы?", "Как изменить расстояние между рамками группы?",
        "Как включить звук когда умение готово?" },
    -- koKR
    { "스킬 쿨이 끝나면 화면 중앙에 아이콘을 띄우려면 어떻게 하나요?",
        "어그로 설정은 어디에 있나요?", "파티 프레임 간격 설정은 어디에 있나요?",
        "스킬 쿨이 끝나면 소리 설정은 어디에 있나요?" },
    -- zhCN
    { "技能冷却结束时怎么在屏幕中间闪一下图标？",
        "仇恨设置在哪里？", "怎么调整队伍框架间距？",
        "技能冷却好了怎么播放声音？" },
    -- zhTW
    { "技能冷卻結束時怎麼在畫面中央閃一下圖示？",
        "仇恨設定在哪裡？", "怎麼調整隊伍框架間距？",
        "技能冷卻結束後如何播放音效？" },
}) do
    Check(searchText.ScopedTarget(q[1]) == cdm .. "ess_readyPulse", "missed pulse: " .. q[1])
    Check(searchText.ScopedTarget(q[2]) == "general.aggroOutlineMode", "missed threat: " .. q[2])
    local _, _, target = searchText.ScopedQuery(q[3], "party")
    Check(target == "gf_party.spacing", "missed local spacing: " .. q[3])
    local first = api.SearchPages(q[3])[1]
    Check(first and M.Search.StaticIndex.TargetField(first, "settingKey") == target, "global spacing mismatch: " .. q[3])
    Check(searchText.ScopedTarget(q[4]) == "suiteCDMSpell.sound", "missed sound: " .. q[4])
end
for _, pair in ipairs({
    { "DCP", "ess_readyPulse" }, { "Doom_CooldownPulse", "ess_readyPulse" },
    { "Gibt es etwas wie Doom Cooldown Pulse?", "ess_readyPulse" },
    { "DoomCooldownPulse size", "pulseSize" }, { "Show my cooldown pulse only in combat", "pulseCombat" },
    { "How do I show charges on the cooldown pulse?", "pulseCount" },
    { "OmniCC finish effect", "ess_bling" }, { "OmniCC countdown text", "ess_cdText" },
    { "How do I change the cooldown flash color?", "ess_flashColor" },
    { "技能冷却好了怎么让图标发光？", "ess_readyGlow" },
}) do
    Check(searchText.ScopedTarget(pair[1]) == cdm .. pair[2], "wrong intent: " .. pair[1])
end
for _, item in ipairs({ { "Shadowed Unit Frames", "uf_player" }, { "VuhDo", "gf_layout" }, { "HealBot", "gf_layout" } }) do
    local first = Sliced(item[1])[1]
    Check(first and first.key == item[2] and first.kind == "page", "missed addon comparison: " .. item[1])
end
for _, text in ipairs({ "buffs on my frame sort by duration", "Dominos", "Grid2", "WeakAuras import", "mana return pulse" }) do
    local plain = searchText.NormalizeSearchText(text)
    Check(M.SearchData.QuestionWords(plain) == plain, "changed unrelated request " .. text)
end
for _, item in ipairs({
    { "Pet Frame Color", "general.petFrameColor" },
    { "How do I make my target frame transparent?", "target.opacityEnabled" },
    { "How do I show the time left on my cast?", "general.showPlayerCastTime" },
    { "Where do I turn off tooltips while fighting?", "general.unitTooltipMode" },
    { "tooltip only with ctrl in combat", "general.unitTooltipMode" }, { "Tooltip im Kampf nur mit Strg", "general.unitTooltipMode" },
    { "Wo stelle ich die Ausrichtung meiner Gruppenrahmen ein?", "gf_party.growth" },
    { "show missing health", "player.textCenter" }, { "fehlende Gesundheit anzeigen", "player.textCenter" },
    { "Make the player name text larger", "player.nameFontSize" }, { "Where do I hide the target of target?", "targettarget.enabled" },
    { "How do I change the border thickness on frames?", "bars.barOutlineThickness" },
    { "Where can I change the font used in the menus?", "general.menuFontKey" },
    { "Where do I change the cast bar texture?", "general.castbarTexture" },
}) do
    local hit = api.SearchPages(item[1])[1]
    Check(hit and M.Search.StaticIndex.TargetField(hit, "settingKey") == item[2], "wrong destination: " .. item[1])
end
for _, alias in ipairs({ "Quartz", "Gnosis" }) do
    local hit = api.SearchPages(alias)[1]
    Check(hit and M.Search.StaticIndex.TargetField(hit, "controlId") == "menu2.uf_player.unit.castbar.enabled",
        "castbar addon confused with a texture: " .. alias)
end
local bossLayout = api.SearchPages("Can I make the boss frames stack vertically?")[1]
local foundLayout = bossLayout ~= nil and M.Search.StaticIndex.TargetField(bossLayout, "settingKey") == "boss.bossLayoutMode"
Check(foundLayout == (M.SupportsFrameScope("boss") == true), "boss layout disagrees with client availability")
local _, _, groupGrowth = searchText.ScopedQuery("Ausrichtung", "party")
Check(groupGrowth == "gf_party.growth", "party direction did not open growth")
local _, _, bogus = searchText.ScopedQuery("Grow", "player")
Check(bogus == nil, "group growth leaked into the player editor")
local grow, _, forced = searchText.ScopedQuery("Grow", "party")
Check(grow == "grow" and forced == nil, "dispel symbol caption redirected to group layout")
-- "ping" must stay literal for scoped filters (e.g., Suite Minimap latency), while chime/sfx still map to sound.
Check(searchText.ScopedQuery("ping") == "ping" and searchText.ScopedQuery("ping ms") == "ping ms",
    "scoped query turned ping into " .. tostring(searchText.ScopedQuery("ping")))
Check(searchText.ScopedQuery("chime") == "sound" and searchText.ScopedQuery("sfx") == "sound",
    "chime/sfx lost their sound alias")
if locale == "enUS" then
    local pingHit = api.SearchPages("ping")[1]
    Check(pingHit ~= nil, "global ping query returned no result")
end
local below = api.SearchPages("Can I put the power bar below my health?")[1]
Check(below and M.Search.StaticIndex.TargetField(below, "settingKey") == "player.embedPowerBarIntoHealth"
    and below.answer == below.label .. "  >  " .. M.Tr("Off"), "missing placement instruction")
local plainEmbed = api.SearchPages("player.embedPowerBarIntoHealth")[1]
Check(plainEmbed and plainEmbed.answer ~= below.answer, "placement hint leaked onto a generic query")
-- A result about one frame or group opens the Fonts page on that text style, with the row that replaced the hidden switch.
for _, item in ipairs({ { "shorten raid names", "gf_raid" }, { "shorten party names", "gf_party" }, { "raid name format", "gf_raid" },
    { "player shorten names", "player" } }) do
    M.SelectPage("home")
    M.GetGeneralDB()._fontScopeKey = nil
    local hit = Sliced(item[1])[1]
    local opened = api.OpenSearchTarget(hit.key, item[1], hit.label, nil, hit.route, hit.exactTarget)
    Drain()
    Check(opened and M.activeKey == "opt_fonts" and M.GlobalPage.CurrentFontScope() == item[2],
        item[1] .. " opened " .. tostring(M.activeKey) .. " on " .. tostring(M.GlobalPage.CurrentFontScope()))
    local record, widget = M.RuntimeControlCatalog.ResolveExactTarget("opt_fonts", { controlId = hit.exactTarget.controlId })
    Check(record and (record.anchor or widget):IsVisible(), item[1] .. " points at a hidden control")
end
if #failures > 0 then
    error(table.concat(failures, "\n"))
end
print(("search query meaning %s/%s: %d checks"):format(flavor, locale, checked))
