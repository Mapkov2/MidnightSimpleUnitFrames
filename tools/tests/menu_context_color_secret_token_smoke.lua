-- The editor resolves the context colours of the live unit it is scoped to. On 12.x that unit's class,
-- power and reaction answers are secret while its identity is restricted: the menu must take its no-unit
-- fallback instead of comparing, indexing or concatenating them.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Secrets = assert(loadfile(root .. "/tools/tests/classpower_secrets.lua"))()
-- Before the world exists: the sandbox copies type/tonumber/tostring when it is created.
Secrets.Install()
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()

local live = {}
local mw = MW.Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world)
        MW.InstallNativeUnitInputs(world)
        local env = world.env
        env.type, env.tonumber, env.tostring, env.issecretvalue = type, tonumber, tostring, Secrets.IsSecret
        env.UnitExists = function(unit) return unit == "player" or unit == "target" end
        env.UnitIsPlayer = function()
            if live.player == nil then return true end
            return live.player
        end
        env.UnitClass = function(unit)
            if unit == "target" then return "Target class", live.class, 4 end
            return "Warrior", "WARRIOR", 1
        end
        env.UnitPowerType = function(unit)
            if unit == "target" then return 3, live.power end
            return 1, "RAGE"
        end
        env.UnitIsDeadOrGhost = function() return live.dead end
        env.UnitReaction = function() return live.reaction end
    end })
local M = mw.M
local menu = mw.world.root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/"
local watched = { menu .. "Model/MSUF_Menu2_Model_Colors_Context.lua", menu .. "Model/MSUF_Menu2_Model_Fonts.lua", menu .. "Public/MSUF_Menu2_Fonts.lua",
    menu .. "MSUF_Menu2_EditorSpecs.lua", menu .. "MSUF_Menu2_EditorSpecRows.lua", menu .. "MSUF_Menu2_UnitEditorRows.lua",
    menu .. "MSUF_Menu2_GroupEditor.lua", menu .. "Specs/MSUF_Menu2_Specs_Text.lua", menu .. "Specs/MSUF_Menu2_Specs_Palettes.lua",
    menu .. "Specs/MSUF_Menu2_Specs_GroupLayout.lua", menu .. "Specs/MSUF_Menu2_Specs_GroupLayoutAdditional.lua" }

-- One read of the menu while the unit answers `state`; returns what it painted as a list.
local function Read(read, state)
    for key in pairs(live) do live[key] = nil end
    for key, value in pairs(state) do live[key] = value end
    local stop = Secrets.Watch(watched, { strict = true })
    local ok, result = pcall(read)
    local violations = stop()
    assert(#violations == 0, "the menu read a restricted unit value:\n" .. table.concat(violations, "\n"))
    assert(ok, "the menu raised: " .. tostring(result))
    return result
end

local function Context(id, context)
    return function()
        local target = assert(M.ResolveContextColorReferences(id, context)[1], id .. " resolved no target")
        local r, g, b = target.getRGB()
        return { target.label, r, g, b }
    end
end

local function FontSwatch(kind, index)
    return function()
        local color = M.GlobalPage.FontTextColorValuesFor("shared", kind)[index].swatchColor()
        return { kind .. index, color[1], color[2], color[3] }
    end
end

local function Same(a, b)
    for i = 1, 4 do
        if a[i] ~= b[i] then return false end
    end
    return true
end

-- A plain answer still drives the colour; a secret one paints what a missing unit paints.
local function CheckFallback(read, plain, secret, what)
    local fallback = Read(read, {})
    assert(not Same(Read(read, plain), fallback), what .. ": a plain unit answer must still drive the colour")
    assert(Same(Read(read, secret), fallback), what .. ": a secret answer differs from the no-unit fallback")
end

do
    local db = M.EnsureDB()
    local g, conf = db.general, db.target
    local mode, scheme, class = g.barMode, conf.healthColorMode, g.npcClassColorBar
    g.barMode, conf.healthColorMode, g.npcClassColorBar = "class", "GLOBAL", false
    local palette = M.EditorSpecs.Palette({ key = "Health" })({ unit = "target", shared = true }).frame
    live.player, live.reaction, live.class = false, 2, "WARRIOR"
    local npc = palette.getTargets()[1]
    assert(npc._msuf2ContextColorId == "unit.npc.enemy", "hostile NPC health resolved to a class")
    live.player = true
    assert(palette.getTargets()[1]._msuf2ContextColorId == "unit.class.current", "player lost class health")
    g.barMode, conf.healthColorMode, g.npcClassColorBar = mode, scheme, class
    live.player, live.reaction, live.class = nil, nil, nil
end
local unit = { unit = "target" }
CheckFallback(Context("health.current", { unit = "target", healthMode = "class" }),
    { class = "ROGUE" }, { class = Secrets.New("string") }, "health class colour")
CheckFallback(Context("unit.class.current", unit), { class = "ROGUE" }, { class = Secrets.New("string") }, "unit class colour")
CheckFallback(Context("unit.npc.current", unit), { reaction = 5 }, { reaction = Secrets.New("number") }, "NPC reaction colour")
CheckFallback(Context("unit.npc.current", unit), { dead = true }, { dead = Secrets.New("boolean") }, "NPC dead colour")
CheckFallback(Context("power.current", unit), { power = "ENERGY" }, { power = Secrets.New("string") }, "power colour")
CheckFallback(FontSwatch("npc", 2), { player = false, reaction = 5 }, { player = false, reaction = Secrets.New("number") },
    "Fonts NPC reaction swatch")
CheckFallback(FontSwatch("npc", 2), { player = false, dead = true }, { player = false, dead = Secrets.New("boolean") },
    "Fonts NPC dead swatch")
-- A buff coverage toggle is named after the buff's spell; a spell name the client holds back shows the English label instead.
local clientSpells = mw.env.C_Spell
mw.env.C_Spell = { GetSpellName = function() return live.spellName end }
local buff = { key = "buffCoverageWild", default = true, label = "Mark of the Wild", spell = 1126 }
CheckFallback(function() return { M.EditorSpecs.GroupLayoutAdditional.BuffLabel(buff) } end,
    { spellName = "Gift of the Wild" }, { spellName = Secrets.New("string") }, "buff coverage label")
mw.env.C_Spell = clientSpells

-- End to end, as the owner met it: scope the editor to the Target and open every part. All frames and the groups hold no unit
-- of their own, and their rows come from the editor specs: they open every part the same way while the Target answers secret.
local restricted = { class = Secrets.New("string"), power = Secrets.New("string"), reaction = Secrets.New("number"), dead = Secrets.New("boolean") }
local function Size(ui)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    return ui
end
local function OpenParts(ui, scope)
    local keys = {}
    for key in pairs(ui.partByKey) do keys[#keys + 1] = key end
    table.sort(keys)
    assert(#keys > 0, "the " .. scope .. " scope has no parts")
    for _, key in ipairs(keys) do
        ui:SelectPart(key, true)
        mw:RunTimers()
    end
end
Read(function()
    local ui = Size(assert(M.EditorPilot.Open("player", "Health")))
    assert(ui:SetScope("target"))
    OpenParts(ui, "target")
end, restricted)
for _, scope in ipairs({ "all frames", "party", "raid", "mythicraid" }) do
    Read(function()
        local ui = assert(scope == "all frames" and M.EditorPilot.Open(scope) or scope ~= "all frames" and M.GroupEditor.Open(scope))
        OpenParts(Size(ui), scope)
    end, restricted)
end
-- Deferred swatches keep the selector's scope, but resolve the live owner of the mode on each paint.
if flavor == "Mainline" then
    local db, gp, parts = M.EnsureDB(), M.GlobalPage, M.GlobalFontsParts
    local raid, mythic = db.gf_raid, db.gf_mythicraid
    raid.fontOverride, raid.fontStyle, raid.nameColorR = false, nil, 0.9
    mythic.fontOverride, mythic.fontStyle = false, { nameColorMode = true }
    mythic.nameColorMode, mythic.nameColorR, mythic.nameColorG, mythic.nameColorB = "CUSTOM", 0.12, 0.36, 0.78
    db.general.nameColorMode, db.general.nameColorR, db.general.nameColorG = "CUSTOM", 0.4, 0.5
    local function Swatch(scope) return gp.FontTextColorValuesFor(scope, "name")[3].swatchColor end
    local function Exact(scope) return M.UnitEditorRows.ScopedInvoker("editorFontScope", scope)(Swatch, scope) end
    local combined, raidOnly, mythicOnly = Swatch("gf_raid"), Exact("gf_raid"), Exact("gf_mythicraid")
    assert(gp.FontTextColorModeGetFor("gf_raid", "name") == "CUSTOM" and not M.editorFontScope)
    assert(Same(combined(), { 0.12, 0.36, 0.78, 1 }), "Raid swatch missed the Mythic mode owner")
    assert(raidOnly()[1] == 0.4 and parts.CustomNameColorRGB("gf_raid") == 0.4, "Raid source read the partner")
    raid.fontStyle, raid.nameColorMode, raid.nameColorG, raid.nameColorB = { nameColorMode = true }, "CUSTOM", nil, 0.2
    assert(Same(combined(), { 0.9, 1, 0.2, 1 }), "first owner must supply all channels, including missing green")
    assert(mythicOnly()[1] == 0.12 and parts.CustomNameColorRGB("gf_mythicraid") == 0.12, "Mythic source changed")
    raid.fontStyle.nameColorMode, mythic.fontStyle.nameColorMode = false, false
    assert(combined()[1] == 0.4, "unowned color did not follow All frames")
    local function Custom(scope) return M.UnitEditorRows.ScopedInvoker("editorFontScope", scope)(gp.FontScopeHasCustom, scope) end
    assert(not Custom("shared") and not Custom("gf_raid") and not gp.FontScopeHasCustom("gf_raid"), "false mask counted")
    local function HealthDefault(scope)
        return M.UnitEditorRows.ScopedInvoker("editorFontScope", scope)(gp.FontTextColorValuesFor, scope, "hp")[1].swatchColor
    end
    local raidHealth, mythicHealth = HealthDefault("gf_raid"), HealthDefault("gf_mythicraid")
    raid.fontStyle.useGlobalFontColor, raid.useGlobalFontColor, raid.fontR = true, false, .17
    mythic.fontStyle.useGlobalFontColor, mythic.useGlobalFontColor, mythic.fontR = true, false, .81
    assert(raidHealth()[1] == .17 and mythicHealth()[1] == .81, "the default health swatch mixed the two raid scopes")
    raid.fontStyle.useGlobalFontColor, mythic.fontStyle.useGlobalFontColor = nil, nil
    mythic.fontStyle.textBackdrop, mythic.textBackdrop = true, false
    assert(Custom("gf_mythicraid") and not Custom("gf_raid") and gp.FontScopeHasCustom("gf_raid"), "saved false lost")
    db.target.fontOverride, db.target.fontStyle, db.target.fontTextAlpha = false, { fontTextAlpha = true }, 0.7
    assert(Custom("target") and not gp.FontOverrideGetFor("target"), "a single alpha must not enable the master switch")
    db.target.fontOverride, db.target.fontStyle = true, nil
    assert(Custom("target"), "whole-style ownership lost")

    -- A group look pins just the mode, even when its RGB differs from All frames.
    local function Pinned(field, prefix, alias)
        local mode = alias or field
        local r, g, b = prefix .. "R", prefix .. "G", prefix .. "B"
        raid.fontStyle, raid[mode], db.general[field] = { [mode] = true }, "CUSTOM", "CUSTOM"
        raid[r], raid[g], raid[b] = .25, nil, .5
        db.general[r], db.general[g], db.general[b] = .25, .75, .5
        local value = M.UnitEditorOverrides.FrameValue
        assert(value("gf_raid", "font", field) == "own", field .. " lost the look's sparse tint")
        db.general[g] = 1
        assert(value("gf_raid", "font", field) == "same", field .. " missing green must render white")
    end
    Pinned("nameColorMode", "nameColor")
    Pinned("nameNpcClassColor", "npcNameColor")
    Pinned("colorHealthTextByHealth", "healthTextColor")
    Pinned("colorPowerTextByType", "powerTextColor")
    Pinned("colorPowerTextByType", "powerTextColor", "powerTextColorByType")
end

-- Reapply the same imported layout after a colour change, including the inline NPC text.
do
    live.player, live.reaction, live.class, live.dead, live.power = false, 2, "WARRIOR", false, 1
    local target = { directTextLayout = true, showName = true, hpTextReverse = true, textRight = "CURRENT", powerTextRight = "CURRENT",
        directHealthRightColor = { .11, .12, .13, .14 }, directPowerRightColor = { .21, .22, .23 },
        fontOverride = true, nameNpcClassColor = "CUSTOM", npcNameColorR = .31,
        colorHealthTextByHealth = "CUSTOM", healthTextColorR = .41, colorPowerTextByType = "CUSTOM", powerTextColorR = .51 }
    local tot = { showToTInTargetName = true, totInlineColorMode = "TARGET_NAME", fontOverride = true,
        nameNpcClassColor = "CUSTOM", npcNameColorR = .61 }
    local profile = { target = target, targettarget = tot, general = {}, bars = {} }
    local frame, text = mw.env.CreateFrame("Frame", nil, mw.env.UIParent), mw.core.UFText
    frame.MSUFUnitKey = "target"
    local function Paint()
        frame.MSUFSpec = mw.core.UF.Config.CompileSpec("target", {}, false, profile)
        text.Apply(frame, frame.MSUFSpec)
        text.ApplyInlineTextColor(frame, "targettarget", frame._msufTextRuntime.inlineToT)
        return frame.totInlineText:GetTextColor()
    end
    assert(Paint() == .31, "inline Target lost its NPC tint")
    assert(frame.hpTextLeft:GetTextColor() == .41 and frame.powerTextRight:GetTextColor() == .51, "imported slot beat Custom")
    target.npcNameColorR, target.colorHealthTextByHealth, target.colorPowerTextByType = .32, false, ""
    assert(Paint() == .32, "inline Target reused a stale NPC tint")
    assert(Same({ frame.hpTextLeft:GetTextColor() }, { .11, .12, .13, .14 }) and frame.powerTextRight:GetTextColor() == .21,
        "clearing Custom lost the reversed health or power slot colour")
    tot.totInlineColorMode = "TOT_NAME"
    assert(Paint() == .61, "inline Target of Target lost its own NPC tint")
    target.nameNpcClassColor, tot.nameNpcClassColor = false, nil
    target.directHealthRightColor, target.directPowerRightColor = {}, { .21 }
    local inline = Paint()
    local base = frame.MSUFSpec.textColor.r
    assert(inline == base and frame.hpTextLeft:GetTextColor() == base and frame.powerTextRight:GetTextColor() == base,
        "cleared or incomplete colours kept a stale tint")
end
print("PASS context colours take the no-unit fallback for restricted unit answers: " .. flavor)
