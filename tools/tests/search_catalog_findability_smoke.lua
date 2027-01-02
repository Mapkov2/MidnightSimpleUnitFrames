-- Every uniquely named cold catalog entry must be visible in the first results.
local root, flavor, locale = assert(arg[1]), arg[2] or "Mainline", arg[3] or "enUS"
local mw = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().Open(root, flavor, { page = "home", locale = locale })
assert(mw.core.FinalizeLocale() == locale)
local M, api = mw.M, mw.M.Search._CoreAPI
-- Refocusing offers another example. Repainting an empty field must leave it still.
local field = assert(M.nav.searchBox)
local placeholder = assert(field._msuf2SearchPlaceholder)
local originalFocus, focused = field.HasFocus, false
function field:HasFocus() return focused end
local last
for _ = 1, 12 do
    focused = true
    M.Search.UpdateSearchPlaceholder(field)
    local example = placeholder:GetText()
    assert(example ~= last and example ~= M.Tr("Search or ask a question"), "focused example did not change")
    M.Search.UpdateSearchPlaceholder(field)
    assert(placeholder:GetText() == example, "example changed during a repaint")
    last, focused = example, false
    M.Search.UpdateSearchPlaceholder(field)
    assert(placeholder:GetText() == M.Tr("Search or ask a question"), "example stayed after focus loss")
end
field.HasFocus = originalFocus
api.GetSearchRecords()
local function Settle()
    for _ = 1, 1000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search did not settle")
end
Settle()
-- The dashboard builds either the setup or its cards. Only controls of the one on screen are offered, and each opens.
do
    local function Check(where)
        api.GetSearchRecords()
        Settle()
        local setup, cards, steps = not M.cache.home.wrapper._msuf2DashboardState, 0, 0
        for _, row in ipairs(api.GetSearchRecords()) do
            local id = row.key == "home" and M.Search.StaticIndex.TargetField(row, "controlId") or ""
            if id:find("^menu2%.home%.first_load_6%.") then steps = steps + 1
            elseif id ~= "" then cards = cards + 1 end
        end
        assert((cards == 0) == setup and (steps > 0) == setup,
            ("%s: setup %s, but %d card and %d setup results"):format(where, tostring(setup), cards, steps))
        return setup
    end
    M.SelectPage("home")
    Settle()
    assert(Check("fresh installation"), "control: a fresh installation opens on the setup")
    assert(M.OpenUnitFrameSetup())
    Settle()
    assert(Check("setup opened again"), "control: the setup stays")
    local function Leave(widget)
        local text = widget.GetText and widget:GetText()
        if widget:IsShown() and (text == M.Tr("Skip") or text == M.Tr("Open full settings")) then return widget end
        for _, child in ipairs({ widget:GetChildren() }) do
            local found = Leave(child)
            if found then return found end
        end
    end
    assert(Leave(M.cache.home.wrapper), "the setup has no way out"):Click()
    Settle()
    assert(not Check("setup left"), "control: the dashboard returns")
end
-- Two independent saved lists can contain the very same spell. A scoped search must
-- keep the requested editor on both the initial lookup and the cached word path.
if flavor == "Mainline" and locale == "enUS" then
    local model = M.AurasParts.Model
    local function Settle()
        for _ = 1, 40 do
            if #mw.world.widgets.timers == 0 then return end
            mw:RunTimers(1000)
        end
        error("pending saved list refresh")
    end
    local function Change(scope, add)
        local change = add and model.AddGroupBlacklistSpell or model.RemoveGroupBlacklistSpell
        assert(change(scope, "buff", "1459"))
        M.AuraGroupSettings.QueueGroupScope(scope, "visual")
        Settle()
        api.GetSearchRecords()
        Settle()
    end
    local function CheckList(scope, checkDetail)
        local hits = 0
        for _, row in ipairs(api.SearchPages(scope .. " 1459")) do
            local t = row.exactTarget
            if row.key == "gf_auras" and t and t.prepareKind == "coreAuraList" then
                assert(t.prepareValue == scope .. ":buff", "wrong blacklist for " .. scope)
                if checkDetail then
                    local crumb = M.Search.FormatBreadcrumb(row)
                    local _, count = crumb:lower():gsub("%f[%a]" .. scope .. "%f[%A]", "")
                    local other = scope == "raid" and "party" or "raid"
                    assert(count == 1 and not crumb:lower():find(other, 1, true) and crumb:find("Buffs", 1, true),
                        "wrong list detail: " .. crumb)
                end
                hits = hits + 1
            end
        end
        assert(hits == 1, "expected one matching list for " .. scope)
    end
    Change("raid", true)
    CheckList("raid")
    Change("party", true)
    CheckList("raid", true)
    CheckList("party", true)
    Change("party", false)
    CheckList("raid")
    Change("raid", false)
end
local names, records, checked, failures = {}, api.GetSearchRecords(), 0, {}
do
    -- A broad question should offer different controls in the actual header.
    -- An explicit frame and control must still go to that one destination.
    local native = {
        deDE = "Wo finde ich die Lebenspunkte?", frFR = "Où sont les points de vie ?",
        esES = "¿Dónde está la salud?", esMX = "¿Dónde encuentro la vida?",
        itIT = "Dove trovo la salute?", ptBR = "Onde encontro a vida?",
        ruRU = "Где найти здоровье?", koKR = "생명력은 어디에 있나요?",
        zhCN = "生命值在哪里？", zhTW = "生命值在哪裡？",
    }
    for _, query in ipairs({ "Where is HP?", "Where can I find my health settings?", "HP", native[locale], M.Tr("Where is HP?") }) do
        field:SetText(query)
        field:GetScript("OnTextChanged")(field, true)
        for pass = 1, 1000 do
            if #mw.world.widgets.timers == 0 then break end
            mw:RunTimers(1000)
        end
        local palette = field._msuf2SearchPalette
        assert(palette:IsShown() and palette.paintedQuery == query and not M.searchResultsPending, query)
        assert(api.GetSearchRecords() == records, "opening search registered a palette button on the underlying page")
        local seen = {}
        for _, hit in ipairs(palette.visibleResults) do
            local key = hit.exactTarget and hit.exactTarget.settingKey
            assert(key and not seen[key] and not hit.noOpen, "expected distinct controls for " .. query)
            seen[key] = hit.kind
        end
        assert(seen["player.showHP"] == "toggle" and seen["player.healthBarColor"] == "color"
            and seen["player.healthBarTexture"] and seen["player.textCenter"], "missing HP choices for " .. query)
    end
    field:SetText("")
    field:GetScript("OnTextChanged")(field, true)
    if native[locale] then
        local timer = api.SearchPages(M.Tr("How do I hide the combat timer?"))[1]
        assert(timer and timer.exactTarget and timer.exactTarget.settingKey == "gameplay.enableCombatTimer",
            "localized combat timer question was redirected to a topic")
        assert(M.Tr("Where is HP?") ~= "Where is HP?", "untranslated search example")
        local hide = ({ frFR = "masquer les buffs de la cible", esES = "ocultar los buffs del objetivo",
            itIT = "nascondere i buff del bersaglio" })[locale]
        local switch = hide and api.SearchPages(hide)[1]
        assert(not hide or switch and switch.exactTarget
            and switch.exactTarget.settingKey == "auras3.perUnit.target.layoutShared.showBuffs", "wrong switch for " .. tostring(hide))
        assert(mw.core.MenuSearchLocale.locale == locale, "wrong search language")
    end
end
if locale == "enUS" or locale == "enGB" then
    -- These are ordinary catalog captions, without hand-picked destinations.
    -- Keep the best match and expose alternatives without dropping the rest.
    for _, topic in ipairs({ "opacity", "portrait", "texture" }) do
        local query = "Where is the " .. topic .. "?"
        local rows = api.SearchPages(query)
        local labels, count = {}, 0
        for i, hit in ipairs(rows) do
            local label = hit.labelNorm
            if i <= 6 and hit.exactTarget and hit.kind ~= "section" and label and label:find(topic, 1, true) and not labels[label] then
                labels[label], count = true, count + 1
            end
        end
        assert(#rows > 6 and count >= 3, "too few different controls for " .. query)
    end
    local scale = api.SearchPages("Where is the scale?")
    for i = 1, math.min(6, #scale) do
        assert(scale[i].kind ~= "button", "a spell or action displaced a scale setting")
    end
    for question, key in pairs({
        ["How do I hide the combat timer?"] = "gameplay.enableCombatTimer",
        ["Show target buffs"] = "auras3.perUnit.target.layoutShared.showBuffs",
        ["Hide target debuffs"] = "auras3.perUnit.target.layoutShared.showDebuffs",
        ["Can you hide pet buffs please now"] = "auras3.perUnit.pet.layoutShared.showBuffs",
    }) do
        local first = api.SearchPages(question)[1]
        assert(first and first.exactTarget and first.exactTarget.settingKey == key, "wrong setting for " .. question)
    end
    -- Classic exposes ownership filters in this lane, without the native group dispel switch.
    local question = "How do I show only dispellable debuffs?"
    local hits = api.SearchPages(question)
    local key = "auras3.perUnit.player.filters.debuffs.includeDispellable"
    local lane = "menu2.uf_player.auras.unit-workspace.lane.debuff.filters."
    if flavor == "Vanilla" or flavor == "TBC" or flavor == "Mists" then
        local dispel, mine = lane .. "includedispellable", lane .. "only-mine"
        local unavailable = flavor .. " exposed " .. key
        local function CheckTarget(row)
            local t = row.exactTarget
            assert(not t or (t.settingKey ~= key and t.controlId ~= dispel), unavailable)
            return t
        end
        local ownership
        for _, row in ipairs(records) do
            local t = CheckTarget(row)
            if t and t.controlId == mine then ownership = t end
        end
        assert(ownership and ownership.settingKey == "auras3.perUnit.player.filters.debuffs.onlyMine"
            and ownership.prepareKind == "unitAuraWorkspace" and ownership.prepareValue == "debuff_filters",
            flavor .. " missing the player debuff ownership filter")
        -- Related suggestions may appear. No other switch answers this exact player-lane request.
        for _, row in ipairs(hits) do
            local t = CheckTarget(row)
            assert(not row.exactQueryHit, "wrong exact answer for " .. question .. " / " .. tostring(t and t.controlId or row.label))
        end
    else
        local t = hits[1] and hits[1].exactTarget
        assert(t and t.settingKey == key and t.controlId == lane .. "includedispellable"
            and t.prepareKind == "unitAuraWorkspace" and t.prepareValue == "debuff_filters", "wrong setting for " .. question)
    end
    if flavor == "Mainline" then
        local function CheckPart(query, value, key)
            local hit = api.SearchPages(query)[1]
            local exact = hit and hit.exactTarget
            assert(exact and exact.prepareValue == value and exact.settingKey == key,
                query .. " led to " .. tostring(hit and hit.label) .. " / " .. tostring(exact and exact.settingKey))
        end
        for _, name in ipairs({ "custom container 2", "second custom container" }) do
            CheckPart("player " .. name .. " sort direction", "custom2_behavior",
                "auras3.customContainers.perUnit.player.items.2.placed.sortReverse")
        end
        for _, name in ipairs({ "texture 2", "second texture", "second texture layer" }) do
            CheckPart("player " .. name .. " width", "2_setup", "player.texLayer2Width")
        end
        -- Stop at the first slice boundary to inspect the parsed request before ranking.
        for _, query in ipairs({ "player 1 second texture width", "player second texture 3 width",
            "player second texture third custom container width", "player second cooldown texture" }) do
            local job = { index = 1, results = {} }
            api.SearchPages(query, job, 0)
            assert(job.context and job.context.normalized == query, "unexpected slot rewrite for " .. query)
        end
    end
    for _, query in ipairs({ "Target Buffs Order", "How do I change Target Buffs Order?", "MSUF Target > Buffs > Order" }) do
        local lead = api.SearchPages(query)[1]
        assert(lead and lead.exactTarget and lead.exactTarget.controlId == "menu2.uf_target.auras.style.lane.buff.auras3-sort-direction",
            query .. " led to " .. tostring(lead and lead.label))
    end
end
-- The cooldown and the stack text of one aura lane have to differ from each other before the click.
if locale == "enUS" then
    for _, query in ipairs({ "target debuff text size", "player buff y", "target buffs anchor" }) do
        local shown = {}
        for i, row in ipairs(api.SearchPages(query)) do
            if i > 6 then break end
            local text = row.label .. " / " .. M.Search.FormatBreadcrumb(row)
            assert(not shown[text], "identical search results for " .. query .. ": " .. text)
            shown[text] = true
        end
        assert(next(shown), "no results for " .. query)
    end
    for query, key in pairs({ ["target debuffs stack text size"] = "layout.debuffStackTextSize",
        ["target debuffs cooldown text size"] = "layout.debuffCooldownTextSize",
        ["target buffs stack anchor"] = "layoutShared.buffStackCountAnchor" }) do
        local hit = api.SearchPages(query)[1]
        assert(hit and hit.exactTarget and hit.exactTarget.settingKey == "auras3.perUnit.target." .. key,
            query .. " led to " .. tostring(hit and hit.label))
    end
end
-- Use the same one-row preview as the cold index without relying on timer order.
if flavor == "Mainline" and locale == "enUS" then
    local recent, query = "combat timer", "move player frame"
    local palette = field._msuf2SearchPalette
    assert(M.SearchBridge.RememberSearchQuery(recent))
    field:SetText(query)
    local preview = M.Search.AddEditResult(query, {}, 1)
    assert(preview[1] and preview[1].editKey == "player" and palette:Refresh(query, true, preview))
    local row = palette.rows[1]
    assert(palette.previewMode and row._msuf2PaletteResult == preview[1])
    field:SetText(query .. "x")
    row:GetScript("OnClick")(row, "LeftButton")
    assert(field:GetText() == query .. "x" and palette:IsShown(), "accepted a stale preview")
    field:SetText(query)
    field:GetScript("OnEscapePressed")(field)
    assert(field:GetText() == "" and palette.recentMode and row._msuf2PaletteResult.recentQuery == recent)
    row:GetScript("OnClick")(row, "LeftButton")
    assert(field:GetText() == recent, "clicking history after Escape lost the query")
    field:SetText("")
    field:GetScript("OnTextChanged")(field, true)
end
if locale == "enUS" and (flavor == "Mainline" or flavor == "Vanilla") then
    local expected = { party = true, raid = true, mythicraid = flavor == "Mainline" or nil }
    local function countScope(row)
        local scope = row.exactTarget.prepareValue:match("^(%a+)_buff_blacklist$")
        assert(expected[scope], "unexpected or repeated Add custom buff scope")
        expected[scope] = nil
    end
    local leader
    for _, row in ipairs(api.SearchPages("Add custom buff")) do
        if row.key == "gf_auras" and row.kind == "button" and row.labelNorm == "add custom buff" then
            assert(not leader, "Add custom buff split across groups")
            leader = row
            countScope(row)
            for _, member in ipairs(row.foldMembers or {}) do countScope(member) end
        end
    end
    assert(leader and not next(expected), "missing Add custom buff group scope")
end
if flavor == "Mainline" and locale == "enUS" then
    local prefix = "menu2.gf_auras.auras.group-workspace.lane."
    local buff, debuff = prefix .. "buff.bars.bar-texture", prefix .. "debuff.bars.bar-texture"
    local function textures(query, scope)
        local found, first = {}
        for _, row in ipairs(api.SearchPages(query)) do
            local target = row.exactTarget
            local id = target and target.controlId
            if row.kind ~= "section" and (id == buff or id == debuff) then
                assert(not found[id] and not row.foldNames and not row.foldMembers, "duplicate texture scope for " .. query)
                if scope then
                    local lane = id == buff and "buff" or "debuff"
                    assert(target.prepareValue == scope .. "_" .. lane .. "_bars", "wrong texture lane for " .. query)
                end
                found[id], first = true, first or id
            end
        end
        assert(found[buff] and found[debuff], "missing separate Buffs and Debuffs textures for " .. query)
        return first
    end
    textures("aura bar texture")
    textures("raid aura bar texture", "raid")
    assert(textures("raid debuff aura bar texture", "raid") == debuff, "explicit Debuffs texture lost priority")
end
if arg[4] == "topics" then
    print("header topics " .. flavor .. " " .. locale .. " PASS")
    return
end
for _, row in ipairs(records) do
    local name = M.Search.Text.NormalizeSearchText(row.label)
    if name ~= "" then names[name] = (names[name] or 0) + 1 end
end
for _, expected in ipairs(records) do
    local name = M.Search.Text.NormalizeSearchText(expected.label)
    if names[name] == 1 and #name >= 2 then
        local found = false
        for rank, row in ipairs(api.SearchPages(expected.label)) do
            if row == expected then found = rank <= 6 break end
        end
        checked = checked + 1
        if not found then failures[#failures + 1] = expected.key .. "/" .. expected.label end
    end
end
assert(checked > 100, "cold catalog audit did not cover the real menu")
for _, message in ipairs(failures) do print("FAIL: exact catalog name " .. message) end
assert(#failures == 0, #failures .. " catalog labels absent from first six results")
assert(not M.cache.uf_player and not M.cache.gf_indicators, "catalog queries built a destination")

-- Opt-in exhaustive setting survey. Each index row is checked with its full
-- breadcrumb and label, then with the common natural-language question form.
-- Collect can collapse a duplicate control when page, saved setting, kind,
-- prepare kind and prepare value all agree; it can also fold equivalent views
-- on other frames. Count those paths separately from a direct identity match.
if arg[4] == "--questions" then
    local settingKinds = {
        toggle = true, checkbox = true, slider = true, dropdown = true,
        segment = true, color = true, textinput = true, editbox = true, input = true,
    }
    local settings, seen = {}, {}
    for _, row in ipairs(records) do
        if settingKinds[row.kind] then
            local exact = row.exactTarget or {}
            local signature = table.concat({ row.key, row.hint or "", row.kind, row.label or "",
                row.searchIdentity or exact.controlId or "", exact.settingKey or "",
                exact.prepareKind or "", exact.prepareValue or "" }, "\031")
            if not seen[signature] then
                seen[signature] = true
                settings[#settings + 1] = row
            end
        end
    end

    local function SameDestination(row, expected)
        local a, b = row.exactTarget, expected.exactTarget
        return a and b and a.settingKey and a.settingKey == b.settingKey and row.key == expected.key
            and row.kind == expected.kind and a.prepareKind == b.prepareKind and a.prepareValue == b.prepareValue
    end

    local function FindCoverage(rows, expected)
        for rank, row in ipairs(rows) do
            if row == expected then return rank, "direct" end
            if SameDestination(row, expected) then return rank, "same-destination" end
            for _, member in ipairs(row.foldMembers or {}) do
                if member == expected then return rank, "folded-member" end
                if SameDestination(member, expected) then return rank, "same-destination" end
            end
        end
    end

    local function Clean(value)
        return tostring(value or ""):gsub("[\t\r\n]", " ")
    end

    for _, shape in ipairs({ "breadcrumb", "how-to" }) do
        local stats = { direct = 0, sameDestination = 0, foldedMember = 0, topSix = 0,
            reachable = 0, unreachable = 0, rankOne = 0 }
        for _, expected in ipairs(settings) do
            local query = (shape == "how-to" and "How do I change " or "")
                .. tostring(expected.hint or "") .. " " .. tostring(expected.label or "")
                .. (shape == "how-to" and "?" or "")
            local rows = api.SearchPages(query)
            local rank, matchKind = FindCoverage(rows, expected)
            if matchKind == "direct" then stats.direct = stats.direct + 1
            elseif matchKind == "same-destination" then stats.sameDestination = stats.sameDestination + 1
            elseif matchKind == "folded-member" then stats.foldedMember = stats.foldedMember + 1
            end
            if rank then
                if rank <= 6 then stats.topSix = stats.topSix + 1 else stats.reachable = stats.reachable + 1 end
                if rank == 1 then stats.rankOne = stats.rankOne + 1 end
            else
                stats.unreachable = stats.unreachable + 1
                local target = expected.exactTarget or {}
                local leadTarget = rows[1] and rows[1].exactTarget or {}
                print("SEARCH_MISS\t" .. shape .. "\t" .. Clean(expected.key) .. "\t" .. Clean(expected.kind)
                    .. "\t" .. Clean(expected.label) .. "\t" .. Clean(expected.hint)
                    .. "\t" .. Clean(target.controlId) .. "\t" .. Clean(target.settingKey)
                    .. "\tlead=" .. Clean(rows[1] and rows[1].searchIdentity)
                    .. "\tleadControl=" .. Clean(leadTarget.controlId)
                    .. "\tleadSetting=" .. Clean(leadTarget.settingKey))
            end

        end
        print("search_setting_question_audit " .. flavor .. " " .. locale .. " " .. shape
            .. ": " .. #settings .. " identities; direct=" .. stats.direct
            .. ", same-destination=" .. stats.sameDestination .. ", folded-member=" .. stats.foldedMember
            .. ", top-six=" .. stats.topSix .. ", reachable-7-to-48=" .. stats.reachable
            .. ", unreachable=" .. stats.unreachable .. ", rank-one=" .. stats.rankOne)
        assert(#settings > 1000 and stats.topSix == #settings, "missing settings in top six")
    end
    assert(not M.cache.uf_player and not M.cache.gf_indicators,
        "question coverage survey built a destination")
end
if flavor == "Mainline" then
    local raid = M.GroupPage.SpellIndicators("raid").specs
    local party = M.GroupPage.SpellIndicators("party").specs
    local spec = "RestorationDruid"
    local function Custom(ids)
        return { ["1459"] = { enabled = true, custom = true, spellID = 1459, spells = ids, display = "Arcane Intellect" } }
    end
    local function Indicators(query)
        field:SetText("")
        field:GetScript("OnTextChanged")(field, true)
        field:SetText(query)
        field:GetScript("OnTextChanged")(field, true)
        for pass = 1, 1000 do
            if #mw.world.widgets.timers == 0 then break end
            mw:RunTimers(1000)
        end
        local palette, hits = field._msuf2SearchPalette, {}
        assert(palette:IsShown() and palette.paintedQuery == query and not M.searchResultsPending, query)
        for _, row in ipairs(palette.visibleResults) do
            local target = row.exactTarget
            if target and target.prepareKind == "groupSpellIndicator" then
                local scope = target.prepareValue:match("^(%a+):RestorationDruid:1459$")
                if scope then
                    assert(not hits[scope], "duplicate custom indicator in " .. scope)
                    hits[scope] = row
                end
            end
        end
        return hits
    end
    raid[spec] = Custom("1459,21562")
    assert(Indicators("21562").raid, "missing Raid-only custom indicator")
    party[spec] = Custom("1459")
    local extra = Indicators("21562")
    assert(extra.raid and not extra.party, "Party hid or inherited the extra Raid spell ID")
    local primary = Indicators("1459")
    assert(primary.raid and primary.party, "same primary ID collapsed distinct group destinations")
    for scope, name in pairs({ party = "Party", raid = "Raid" }) do
        assert(M.Search.FormatBreadcrumb(primary[scope]):find(" > " .. M.Tr(name) .. " > ", 1, true),
            "wrong group in custom indicator breadcrumb: " .. scope)
    end
    party[spec] = nil
    local remaining = Indicators("1459")
    assert(remaining.raid and not remaining.party and Indicators("21562").raid, "stale scope after Party removal")
    field:SetText("")
    field:GetScript("OnTextChanged")(field, true)
end
-- Pet and friendly boss settings of a group have to differ from each other before the click.
if locale == "enUS" then
    for _, query in ipairs({ "party frames enable", "party text size", "raid frame text size" }) do
        local shown = {}
        for i, row in ipairs(api.SearchPages(query)) do
            if i > 6 then break end
            local text = row.label .. " / " .. M.Search.FormatBreadcrumb(row)
            assert(not shown[text], "identical search results for " .. query .. ": " .. text)
            shown[text] = true
        end
        assert(next(shown), "no results for " .. query)
    end
    local pets = api.SearchPages("enable party pets")[1]
    assert(pets and pets.exactTarget and pets.exactTarget.settingKey == "gf_party.petsEnabled", "party pets switch not first")
end
-- The answer names the span Undo all really covers: closing and reopening the menu keeps the history.
do
    local question, undo = M.Tr("How do I undo a change?")
    for _, row in ipairs(api.SearchPages(question)) do undo = undo or row.label == question and row.answer end
    assert(undo and M.Tr(undo):find(locale == "deDE" and "Profilwechsel" or "switched profiles", 1, true),
        "Undo all is explained as " .. tostring(undo))
end
-- A page result of Colors opens the tab that holds the color it was asked for.
if locale == "enUS" then
    local query, page = "rage color"
    for _, row in ipairs(api.SearchPages(query)) do page = page or row.key == "opt_colors" and row.kind == "page" and row end
    assert(page, "no Colors page for " .. query)
    field._msuf2SearchPalette:OpenResult(page, query)
    Settle()
    assert(M.activeKey == "opt_colors" and M.colorsPainterCategory == "resources" and M.cache.opt_colors.sections.colors_power,
        query .. " opened the tab " .. tostring(M.colorsPainterCategory))
end
-- Interrupt the next input with a full, warm catalog. The menu closes on
-- combat entry and must drop the completed index as well as the pending job.
local state, widgets = M.Search._RenderContext.SEARCH_STATE, mw.world.widgets
api.ScheduleSearchInputQuery(nil, "target buffs order", false, function() error("answered after combat entry") end)
widgets:EnterCombat()
assert(not M.frame:IsShown() and not state.request and not state.sliceTask, "search still scheduled in combat")
assert(not state.records and not state.rank and not state.captions and not state.recentQueries
    and not state.queryEquivalents and not state.providerCache, "combat retained a search cache")
local calls = 0
debug.sethook(function()
    if debug.getinfo(2, "S").source:find("MSUF_Menu2_Search", 1, true) then calls = calls + 1 end
end, "c")
for _ = 1, 60 do widgets:RunTimers(50) end
debug.sethook()
assert(calls == 0, "search ran during combat")
widgets:LeaveCombat()
print("search_catalog_findability_smoke " .. flavor .. " " .. locale .. ": " .. checked .. " unique catalog names in first six")
