-- Exercise the reported controls through the recorder, including their gates and the second lookup after a write.
local root, client = ...
local record = assert(loadfile(root .. "/tools/tests/menu_option_effects.lua"))
local main = client == "Mainline"
local classic = not main and client ~= "Forever"
-- All frames can start with different shapes. Undo restores those lanes. A single shape can then round-trip by selection.
local function MixedShapes(mw, pick)
    local db, M = mw.env.MSUF_DB, mw.M
    local before = M.DeepCopy(db)
    M.ClearHistory()
    pick("DIAMOND")
    assert(db.auras3.shared.appearanceIconShapes.playerDefensives == "DIAMOND")
    assert(M.Undo())
    mw:RunTimers()
    assert(mw.core.ProfileFields.Equal(before, db), "undo lost the original mixed shapes")
    pick("RECTANGLE")
    for _, lane in ipairs({ "buff", "debuff", "playerDefensives", "targetDots", "externals" }) do
        assert(db.auras3.shared.appearanceIconShapes[lane] == "RECTANGLE", "rectangle missed " .. lane)
    end
end
local function Cases(scope)
    local cases = {}
    local function Add(id) cases[id] = true end
    if scope == "party" or scope == "raid" or scope == "mythicraid" then
        Add("Absorb (negative)|menu2.opt.bars.global.absorb.negative.texture")
        Add("Absorb (positive)|menu2.opt.bars.global.absorb.positive.texture")
        Add("Assist|menu2.gf_indicators.group.status.selected.iconstyle")
        Add("Auras|menu2.gf_auras.auras.group-style.root.dynamicscale")
        Add("Dispel|menu2.gf_auras.auras.group-style.lane.debuff.dispel-border-mode")
        Add("Leader|menu2.gf_indicators.group.status.selected.iconstyle")
        Add("Member frame|menu2.opt.colors.advanced.group.frame.color.bg")
        Add("Name|menu2.opt.fonts.global.name.shortening.format")
        Add("Name|menu2.opt.fonts.global.scope.override.enabled")
        Add("Power|menu2.gf_layout.group.field.powerbardetached")
        Add("Role Icon|menu2.gf_indicators.group.status.selected.iconstyle")
        Add("Visibility|menu2.gf_layout.group.field.showsolo")
        for label, lane in pairs({ Buffs = "buff", Debuffs = "debuff", Externals = "externals" }) do
            local function Lane(page, fields)
                local prefix = label .. "|menu2.gf_auras.auras.group-" .. page .. ".lane." .. lane .. "."
                for field in fields:gmatch("%S+") do Add(prefix .. field) end
            end
            Lane("style", "cooldown-swipe-direction cooldownanchor cooldowndecimalseconds cooldownsize cooldownx cooldowny iconzoom")
            Lane("style", "showcooldown showcooldownswipe showdurationbar showstacks showtooltip sort-direction sortmethod")
            Lane("style", "stackanchor stacksize stackx stacky")
            Lane("workspace", "layout.anchor layout.growth layout.icon-scale layout.layer layout.max layout.perrow layout.size layout.spacing")
            if lane == "externals" then
                Lane("style", "durationbardirection durationbardisplay durationbarheight durationbarposition")
                Lane("workspace", "auto-blacklist-buffs")
            else
                Lane("workspace", "layout.show-as-bars")
                if lane == "debuff" then
                    Lane("workspace", "filters.hide-permanent filters.max-duration")
                    if main then Lane("workspace", "filters.hide-blizzard-hidden") end
                end
                local filters = lane == "buff"
                    and "all bigdefensive bigdefensiveplayer externaldefensive externaldefensiveplayer "
                        .. "msuf-group-highlights-v1 player raid raidincombat raidplayer"
                    or "crowd-control dispellable nonplayer player raid raid-player-dispellable raidincombat"
                for token in filters:gmatch("%S+") do Lane("workspace", "filters.native." .. token) end
            end
        end
    elseif scope == "all frames" then
        cases["Auras|menu2.auras3_styling.auras.style.lane.buff.auras3-icon-shape"] = MixedShapes
        Add("Bar gradients|menu2.opt.colors.advanced.appearance.gradient.enabled")
        Add("Health|menu2.opt.colors.advanced.appearance.dark.mode.tone")
        Add("Interrupt and latency|menu2.opt.colors.advanced.table.kick.not.ready.color")
        Add("Interrupt and latency|menu2.opt.colors.advanced.table.kick.ready.color")
        Add("Name and texts|menu2.opt.colors.advanced.api.set.global.font.color")
        Add("Outline and borders|menu2.opt.bars.global.highlight.border.mode.dispel.outline.mode")
        Add("Outline and borders|menu2.opt.colors.advanced.highlight.mouseover.color")
        Add("Status icons|menu2.frame.defaults.shared.incoming.res.indicator.layer")
        Add("Status icons|menu2.frame.defaults.shared.incoming.res.indicator.size")
        Add("Status icons|menu2.frame.defaults.shared.leader.icon.layer")
        Add("Status icons|menu2.frame.defaults.shared.leader.icon.size")
        Add("Status icons|menu2.frame.defaults.shared.pvp.indicator.layer")
        Add("Status icons|menu2.frame.defaults.shared.pvp.indicator.size")
        Add("Status icons|menu2.frame.defaults.shared.raid.marker.layer")
        Add("Status icons|menu2.frame.defaults.shared.raid.marker.size")
        Add("Status text|menu2.frame.defaults.shared.level.indicator.size")
        Add("Status text|menu2.frame.defaults.shared.status.afktext.size")
        Add("Status text|menu2.frame.defaults.shared.status.afktimer.size")
        Add("Status text|menu2.frame.defaults.shared.status.dndtext.size")
        Add("Status text|menu2.frame.defaults.shared.status.ghost.text.size")
        Add("Status text|menu2.frame.defaults.shared.status.text.size")
    else
        local prefix = "|menu2.uf_" .. scope .. "."
        if scope ~= "targettarget" then
            for index = 1, 3 do Add("Custom container " .. index .. prefix .. "auras.custom-container.filters.raid") end
            if scope ~= "pet" then
                Add("Castbar text" .. prefix .. "unit.castbar.spell_text_width_mode")
                Add("Buffs" .. prefix .. "auras.style.lane.buff.showdurationbar")
                Add("Debuffs" .. prefix .. "auras.style.lane.debuff.showdurationbar")
            end
        end
        if scope == "player" or scope == "focus" then
            Add("Buffs" .. prefix .. "auras.unit-workspace.lane.buff.layout.visible")
            Add("Debuffs" .. prefix .. "auras.unit-workspace.lane.debuff.layout.visible")
            Add("Dispel Symbol" .. prefix .. "unit.dispel.symbol.enabled")
            Add("Dispel" .. prefix .. "unit.dispel.overlay.enabled")
            Add("Borders and highlights|menu2.opt.bars.global.highlight.border.mode.dispel.outline.mode")
        end
        if scope == "player" or scope == "targettarget" then Add("status:raidgroupname" .. prefix .. "unit.status.selected.anchor") end
        if scope == "boss" then Add("Whole frame" .. prefix .. "unit.boss_layout.mode") end
        if scope == "player" then
            Add("Borders and highlights" .. prefix .. "unit.power.powerbarborderenabled")
            Add("Castbar" .. prefix .. "unit.castbar.utility_anchor")
            Add("Power|menu2.classpower.advanced.detached.power.text.preset")
            for slot = 1, main and 7 or 5 do Add("Class resource|menu2.opt.colors.advanced.class.power.resource.slots.slot." .. slot) end
        end
    end
    return cases
end

-- Dispel keeps the sensor running. Both lanes must remain hidden when it wakes a previously disabled frame.
local function SensorOnly(scope, id, row)
    local lane = id:match("%.layout%.visible$") and row.dispel
    if not (id:find(".unit.dispel.", 1, true) or id:match("%.dispel%.outline%.mode$") or lane) then return false end
    local expected = {}
    local units = client == "Vanilla" and { "player" } or { "focus", "player" }
    for _, unit in ipairs(scope == "all frames" and units or { scope }) do
        expected["DB.auras3.show" .. unit:gsub("^%l", string.upper) .. "=false>true"] = true
        for _, lane in ipairs({ "Buffs", "Debuffs" }) do
            expected["DB.auras3.perUnit." .. unit .. ".layoutShared.show" .. lane .. "=true>false"] = true
        end
    end
    for _, path in ipairs(row.left) do
        if not expected[path] then return false end
        expected[path] = nil
    end
    return not next(expected)
end

local seen, sensors, failed, count, pairsChecked = {}, {}, 0, 0, 0
local function Expect(ok, message)
    if not ok then
        print(message)
        failed = failed + 1
    end
end
local colors = "menu2.opt.colors.advanced."
local function SharedEdits(db, change, M)
    local g = db.general
    local gradient = colors .. "appearance.gradient.enabled"
    g.barMode, g.darkMode, g.useClassColors = "dark", true, false
    -- Player shows Dark Mode under its own key and follows the switch's Gradient; Target's own Class Colors stay (owner
    -- 2026-12-18). A raw write is announced as real writers do.
    db.player.healthColorMode, db.target.healthColorMode = "DARK", "CLASS"
    M.ApplyService.NoteWrite()
    change(gradient, true)
    assert(g.barMode == "gradient" and not db.player.healthColorMode and db.target.healthColorMode == "CLASS")
    db.target.healthColorMode = nil
    M.ApplyService.NoteWrite()
    change(colors .. "appearance.bar.mode", "class")
    change(gradient, true)
    change(gradient, false)
    Expect(g.barMode == "class" and g.useClassColors and not g.darkMode and not db.player.healthColorMode, "gradient revived an old mode")
    change(colors .. "appearance.bar.mode", "gradient")
    g.enableHealthGradient = nil
    change(gradient, false)
    assert(g.enableHealthGradient == false)
    change(gradient, true)
    Expect(g.enableHealthGradient == nil, "gradient switch left an explicit default")

    -- An unsaved slot shows its factory value (none in this world: its fallback or initial one) and is own when that differs
    -- from the All frames value: an edit then leaves it unsaved and only a release makes it follow; one that shows the All
    -- frames value follows and the edit writes it. A raw write is announced as real writers do.
    local Own, rows = M.FrameDefaultsOwn, {}
    for _, part in ipairs(M.EditorShell.Module("framedefaults").adapter.Parts("all frames")) do
        for _, s in ipairs(part.settings) do if s.frameDefault then rows[s.id] = s end end
    end
    local toggle = "menu2.frame.defaults.shared.show.leader.icon"
    db.player.showLeaderIcon, db.gf_party.leaderIcon = nil, nil
    M.ApplyService.NoteWrite()
    local leader = rows.showLeaderIcon
    assert(Own.Value(leader) == true and not Own.Owns(leader, "player.showLeaderIcon") and not Own.Owns(leader, "gf_party.leaderIcon"),
        "unsaved leader icon slots that show the All frames value are own")
    change(toggle, false)
    assert(db.player.showLeaderIcon == false and db.gf_party.leaderIcon == false)
    change(toggle, true)
    Expect(db.player.showLeaderIcon == nil and db.gf_party.leaderIcon == nil and not (g.frameDefaults and g.frameDefaults.showLeaderIcon ~= nil),
        "indicator switch left an explicit default")

    local role, party, row = "menu2.frame.defaults.shared.role.icon", db.gf_party, rows.roleIcon
    local function Unsaved()
        party.roleIcon, party.roleIconShowTank, party.roleIconShowHealer, party.roleIconShowDPS = nil, false, false, false
        if g.frameDefaults then g.frameDefaults.roleIcon = nil end
        M.ApplyService.NoteWrite()
    end
    Unsaved()
    -- Party's unsaved switch shows Off: own where most group frames show the role icon (Mainline), following where not.
    local own = Own.Value(row) ~= false
    assert(Own.Owns(row, "gf_party.roleIcon") == own, "Party's unsaved role icon is " .. (own and "not " or "") .. "own")
    if own then
        -- A release makes it follow (the switch's projection turns its roles on).
        assert(Own.Release({ row }, "party"))
        assert(party.roleIcon and party.roleIconShowTank and party.roleIconShowHealer and party.roleIconShowDPS, "the release did not make Party follow")
        Unsaved()
        assert(Own.Owns(row, "gf_party.roleIcon"), "Party's unsaved role icon is not own again")
        -- An edit leaves it unsaved and takes the frames that follow along (through the row's access: the recorder's change first
        -- switches the part's gates on, Party's role icon among them).
        M.EditorSpecs.RowAccess(row, "all frames").write(false)
        assert(party.roleIcon == nil and not party.roleIconShowTank and db.gf_raid.roleIcon == false, "the edit wrote Party's own role icon")
        -- With the All frames value unsaved again, the switch shows what most group frames use (Off): Party follows.
        Unsaved()
        assert(Own.Value(row) == false and not Own.Owns(row, "gf_party.roleIcon"), "Party does not follow an unsaved Off")
    end
    change(role, true)
    assert(party.roleIcon and party.roleIconShowTank and party.roleIconShowHealer and party.roleIconShowDPS)
    change(role, false)
    Expect(party.roleIcon == nil and party.roleIconShowTank == false and party.roleIconShowHealer == false and party.roleIconShowDPS == false
        and not (g.frameDefaults and g.frameDefaults.roleIcon ~= nil), "role switch left an explicit default or temporary filters")

    local layer = "menu2.frame.defaults.shared.leader.icon.layer"
    g.frameDefaults = { leaderIconLayer = 7 }
    db.gf_party.leaderIconLayer = 7
    M.ApplyService.NoteWrite()
    -- Each other slot as the rule gives it: one that shows 7 (an unsaved unit layer starts there) follows and takes the edit, one
    -- with a layer of its own (Raid's saved 2) keeps it.
    local layers, before, owned = rows.leaderIconLayer, {}, {}
    for _, path in ipairs({ "player.leaderIconLayer", "target.leaderIconLayer", "gf_raid.leaderIconLayer" }) do
        local scope, key = path:match("^(.-)%.(.+)$")
        before[path], owned[path] = db[scope][key], Own.Owns(layers, path)
    end
    assert(before["player.leaderIconLayer"] == nil and not owned["player.leaderIconLayer"], "Player's unsaved layer 7 is own")
    change(layer, 9)
    assert(db.gf_party.leaderIconLayer == 9)
    for path, was in pairs(before) do
        local scope, key = path:match("^(.-)%.(.+)$")
        local want = owned[path] and was or 9
        assert(db[scope][key] == want, path .. " is " .. tostring(db[scope][key]) .. " after the edit, the rule gives " .. tostring(want))
    end
    change(layer, 7)
    Expect(g.frameDefaults and g.frameDefaults.leaderIconLayer == 7 and db.gf_party.leaderIconLayer == 7, "lost saved shared layer")

    local shape = "menu2.auras3_styling.auras.style.lane.buff.auras3-icon-shape"
    local shapes = db.auras3.shared.appearanceIconShapes
    shapes.buff = "CIRCLE"
    change(shape, "DIAMOND")
    assert(shapes.buff == "DIAMOND")
    change(shape, "RECTANGLE")
    Expect(shapes.buff == "RECTANGLE" and shapes.playerDefensives == "RECTANGLE" and shapes.externals == "RECTANGLE",
        "rectangle restored a previous shape")
end
local function PartyEdits(db, change)
    local g, party = db.general, db.gf_party
    local style = "menu2.opt.fonts.global.scope.override.enabled"
    g.nameFormat, g.shortenNameMaxChars, g.shortenNameShowDots = "CUT", 12, false
    party.fontOverride, party.nameMaxChars, party.nameNoEllipsis = nil, 0, false
    change(style, true)
    Expect(party.fontOverride and party.nameMaxChars == 12 and party.nameNoEllipsis, "own style lost inherited shortening")
    change(style, false)
    Expect(party.fontOverride == nil and party.nameMaxChars == 0 and party.nameNoEllipsis == false, "own style left defaults")
    change(style, true)
    change("menu2.opt.fonts.global.name.shortening.max.length", 15)
    change(style, false)
    Expect(party.nameMaxChars == 15 and party.nameNoEllipsis == false, "own style failed to distinguish edited and seeded fields")
    Expect(party.fontStyle and party.fontStyle.nameMaxChars and not party.fontStyle.nameNoEllipsis and not party.fontStyle.nameClipSide,
        "editing length claimed untouched shortening fields")

    local tint = colors .. "group.frame.color.bg"
    g.barBgColorMode, g.classBarBgR, g.classBarBgG, g.classBarBgB = "custom", 0, 0, 0
    change(colors .. "group.frame.background.color.mode", "class")
    assert(party.barBgColorMode == "class")
    change(tint, { .2, .4, .6 })
    change(tint, { 0, 0, 0 })
    Expect(party.barBgColorMode == "custom" and party.barBgColorOverride and party.bgR == 0 and party.bgG == 0 and party.bgB == 0,
        "black restored class background")
end
local function SlotEdits(db, change)
    local slot = colors .. "class.power.resource.slots.slot.3"
    db.bars.classPowerSlotColorModes, db.bars.classPowerComboPointColorMode = nil, "default"
    db.general.classPowerColorOverrides = { COMBO_POINTS = { .3, .4, .5 } }
    change(slot, { .2, .6, .8 })
    change(slot, { 1, 1, 0 })
    local rgb = db.general.classPowerColorOverrides.COMBO_POINTS_3
    Expect(db.bars.classPowerComboPointColorMode == "custom" and rgb and rgb[1] == 1 and rgb[2] == 1 and rgb[3] == 0,
        "resource color mode swallowed yellow")
    change(slot, { .3, .4, .5 })
    Expect(db.bars.classPowerComboPointColorMode == "default" and not db.general.classPowerColorOverrides.COMBO_POINTS_3,
        "slot did not return to resource color")
end
local function Check(scope)
    local cases = Cases(scope)
    local results, db, change, M = record(root, client, scope, cases)
    for id in pairs(cases) do
        local row = results[id]
        if row or not classic then
            if not seen[id] then seen[id], count = true, count + 1 end
            pairsChecked = pairsChecked + 1
            if row and row.left and #row.write > 0 and SensorOnly(scope, id, row) then
                sensors[id] = true
            elseif not row or not row.left or #row.write == 0 or #row.left > 0 then
                print(scope, id, row and tostring(row.to) or "missing", row and row.write and table.concat(row.write, ",") or "",
                    row and row.left and table.concat(row.left, ",") or row and row.gate or "")
                failed = failed + 1
            end
        end
    end
    if scope == "player" and not classic then
        SlotEdits(db, change)
        local prefix = "menu2.uf_player.unit.castbar.spell_text_"
        change(prefix .. "width_mode", "CLIP")
        change(prefix .. "manual_width", 137)
        change(prefix .. "width_mode", "AUTO")
        assert(db.general.castbarPlayerSpellNameMaxWidth == 137, "lost the new manual width")
    elseif scope == "party" and not classic then
        PartyEdits(db, change)
        local prefix = "menu2.gf_auras.auras.group-style.lane."
        local auras = db.gf_party.auras
        local x, y = auras.buff.stackX, auras.debuff.stackY
        change(prefix .. "buff.stackx", x + 1)
        change(prefix .. "debuff.stacky", y + 1)
        change(prefix .. "buff.stackx", x)
        assert(auras.renderer == "CUSTOM" and auras.debuff.stackY == y + 1, "lost the second lane edit")
    elseif scope == "all frames" and not classic then
        SharedEdits(db, change, M)
    end
end
for _, scope in ipairs({ "player", "focus", "boss", "pet", "target", "targettarget", "all frames", "party", "raid" }) do
    Check(scope)
    collectgarbage()
end
if main then Check("arena") Check("mythicraid") end
local kept = 0
for _ in pairs(sensors) do kept = kept + 1 end
print(client, count, "controls", pairsChecked, "checks", kept, "sensor rows", failed, "failed")
assert(classic and count > 0 or count == (main and 194 or 185))
if not classic then assert(pairsChecked == (main and 429 or 302)) end
assert(failed == 0)
